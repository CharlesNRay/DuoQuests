--[[
	StatCalc (ModuleScript)
	Location: ReplicatedStorage > Shared > Combat > StatCalc

	Builds combatants from config. Equipment, pets, Legacy bonuses and season
	modifiers will add their contributions here later, so the rest of combat
	never needs to know where a stat came from.
]]

local Classes = require(script.Parent.Parent.Config.Classes)
local Enemies = require(script.Parent.Parent.Config.Enemies)
local Skills = require(script.Parent.Parent.Skills)
local Passives = require(script.Parent.Parent.Passives)
local Pets = require(script.Parent.Parent.Pets)
local Gear = require(script.Parent.Parent.Gear)
local Subclasses = require(script.Parent.Parent.Subclasses)
local SubclassConfig = require(script.Parent.Parent.Config.Subclasses)
local Minions = require(script.Parent.Parent.Config.Minions)
local Entity = require(script.Parent.Entity)
local SkillBoost = require(script.Parent.SkillBoost)
local AbilityDefs = require(script.Parent.Parent.Config.Abilities)
local EconomyConfig = require(script.Parent.Parent.Config.Economy)
local SkillLevelConfig = require(script.Parent.Parent.Config.SkillProgress)

local StatCalc = {}

-- Base class stats plus per-level growth.
function StatCalc.ClassStats(classId, level, subclassId)
	local class = Classes[classId]
	assert(class ~= nil, "Unknown class: " .. tostring(classId))

	local stats = {}
	for statName, baseValue in pairs(class.BaseStats) do
		local growth = class.GrowthPerLevel[statName] or 0
		stats[statName] = baseValue + growth * (level - 1) * (EconomyConfig.LevelGrowth or 1)
	end
	-- a path changes what each level after choosing it gives (offence paths: more Attack, less Health and Defense, and so on)
	for _, def in ipairs(Subclasses.Chain(subclassId)) do
		local mults = SubclassConfig.Growth[def.Id]
		if mults then
			local levels = math.max(0, level - def.UnlockLevel)
			for statName, mult in pairs(mults) do
				local growth = class.GrowthPerLevel[statName] or 0
				stats[statName] = (stats[statName] or 0) + growth * (mult - 1) * levels * (EconomyConfig.LevelGrowth or 1)
			end
		end
	end
	-- low-level heroes are weaker (see Economy.EarlyWeak)
	local weak = EconomyConfig.EarlyWeak
	if weak then
		local factor = weak.Start + (1 - weak.Start) * math.clamp((level - 1) / math.max(weak.FullLevel - 1, 1), 0, 1)
		for _, statName in ipairs({ "MaxHealth", "Attack", "Defense" }) do
			if stats[statName] then
				stats[statName] *= factor
			end
		end
	end
	return stats
end

-- The skill slots a combatant fights with, in priority order.
--   abilityIds     ordered list of up to four ability ids; defaults to the
--                  class's DefaultLoadout. The server passes the player's
--                  validated Season.Loadouts[classId].
--   slotLevels     optional list of levels BY SLOT POSITION (the player's
--                  Season.SlotLevels[classId]); clamped to 1..MAX_SLOT_LEVEL.
--                  Levels belong to the slot, not the skill in it.
function StatCalc.ClassAbilities(classId, abilityIds, slotLevels)
	local class = Classes[classId]
	assert(class ~= nil, "Unknown class: " .. tostring(classId))

	local slots = {}
	for index, abilityId in ipairs(abilityIds or class.DefaultLoadout) do
		local level = if slotLevels then slotLevels[index] else nil
		table.insert(slots, { Id = abilityId, Level = Skills.ClampSkillLevel(level or 1) })
	end
	return slots
end

-- A pet's own skill is cast by its owner as one more ability (after the equipped skills, so it never
-- takes priority); its level is the pet's rank.
function StatCalc.WithPetSkill(slots, petId, rank)
	local skillId = petId and Pets.SkillId(petId)
	-- 2026-12-15: the pet's power and rank multiply its strike and skill numbers (Pets.SkillPower); the slot fights with that copy
	local function boostOf(power)
		return if math.abs(power - 1) > 1e-6 then { Power = power - 1 } else nil
	end
	if skillId then
		table.insert(slots, { Id = skillId, Level = Skills.ClampSkillLevel(rank or 1), Def = SkillBoost.Apply(AbilityDefs[skillId], boostOf(Pets.SkillPower(petId, rank))) })
	end
	local def = petId and Pets.Defs[petId]
	if def then -- every pet also fights: a steady strike scaled by its rarity and rank (Pets.StrikePower, 2026-12-19)
		local strikeId = "Pet_Strike_" .. def.Rarity
		table.insert(slots, { Id = strikeId, Level = Skills.ClampSkillLevel(rank or 1), Timer = 1.5, Def = SkillBoost.Apply(AbilityDefs[strikeId], boostOf(Pets.StrikePower(petId, rank))) })
	end
	return slots
end

-- What a stat is when a class does not list it: the same as Simulation's STAT_DEFAULTS (PassiveUltimateTests checks).
-- Missing ones start at 0, so a "Mult" mod on them stayed 0: until 2026-11-30 HealingTaken, MagicalDamageDealt,
-- PhysicalDamageDealt and PetDamageTaken were missing here, so Guardian's Oath stopped every heal on its Guardian and
-- Kindling turned a Pyromancer's magical damage off (both since the path split, 2026-11-29).
local STAT_DEFAULTS = {
	AttackSpeed = 1, CritMultiplier = 1.5, DamageDealt = 1, PetDamage = 1, PetSkillPower = 1, DotDamage = 1, DebuffPower = 1, MagicalDamageDealt = 1, PhysicalDamageDealt = 1,
	DamageTaken = 1, PetDamageTaken = 1, HealingDealt = 1, HealingTaken = 1,
}
StatCalc.STAT_DEFAULTS = STAT_DEFAULTS

-- Folds modifiers (passives, pets) into base stats before the fight starts.
local function applyMods(stats, mods)
	for _, mod in ipairs(mods) do
		local current = stats[mod.Stat]
		if current == nil then
			current = STAT_DEFAULTS[mod.Stat] or 0
		end
		if mod.Mode == "Add" then
			stats[mod.Stat] = current + mod.Value
		else
			stats[mod.Stat] = current * (1 + mod.Value)
		end
	end
end

local function applyPassives(stats, classId, passiveIds, passiveLevels)
	applyMods(stats, Passives.Resolve(classId, passiveIds, passiveLevels).Combat)
end

-- options (all optional): AbilityIds, SlotLevels, PassiveIds, PassiveLevels, PetId, PetLevel, Pet2Id, Pet2Rank (Beastmaster), SkillBoosts (talents),
-- Equipped (gear: { [slot] = item }), SubclassId, ExtraMods (list of { Stat, Mode, Value })
function StatCalc.NewPartyMember(id, name, classId, level, options)
	local class = Classes[classId]
	assert(class ~= nil, "Unknown class: " .. tostring(classId))
	options = options or {}

	local stats = StatCalc.ClassStats(classId, level, options.SubclassId)
	applyPassives(stats, classId, options.PassiveIds, options.PassiveLevels)
	if options.SubclassId then
		applyMods(stats, Subclasses.Mods(options.SubclassId))
	end
	if options.Equipped then
		local mods = Gear.Mods(options.Equipped)
		local scale = options.GearScale
		if scale and scale ~= 1 then -- a mercenary's gear counts at its quality (every gear stat, rune and set bonus)
			for _, mod in ipairs(mods) do
				mod.Value *= scale
			end
		end
		applyMods(stats, mods)
	end
	if options.PetId then
		applyMods(stats, Pets.Mods(options.PetId, options.PetLevel, options.PetRank))
		local boost = if options.SubclassId then Subclasses.PetBoost(options.SubclassId) else nil
		if boost and boost.Stats > 0 then -- Beastmaster: the pet's stat bonuses are worth more
			local extra = {}
			for _, mod in ipairs(Pets.Mods(options.PetId, options.PetLevel, options.PetRank)) do
				table.insert(extra, { Stat = mod.Stat, Mode = mod.Mode, Value = mod.Value * boost.Stats })
			end
			applyMods(stats, extra)
		end
	end
	if options.ExtraMods then
		applyMods(stats, options.ExtraMods) -- timed boosts from consumables
	end
	-- the permanent damage taken floor (Economy.StatCaps): stacked reductions stop at -40%
	local caps = EconomyConfig.StatCaps
	if caps and caps.DamageTakenMin and (stats.DamageTaken or 1) < caps.DamageTakenMin then
		stats.DamageTaken = caps.DamageTakenMin
	end

	local abilities = StatCalc.WithPetSkill(StatCalc.ClassAbilities(classId, options.AbilityIds, options.SlotLevels), options.PetId, (options.PetRank or 1) + (if options.SubclassId then Subclasses.PetBoost(options.SubclassId).SkillLevels else 0))
	-- Beastmaster: the second pet fights too (its own strike and skill; its stat bonuses already ride in ExtraMods)
	local pet2Id = nil
	if options.Pet2Id and options.Pet2Id ~= options.PetId and options.SubclassId and Subclasses.SecondPetFights(options.SubclassId) then
		local before = #abilities
		StatCalc.WithPetSkill(abilities, options.Pet2Id, (options.Pet2Rank or 1) + Subclasses.PetBoost(options.SubclassId).SkillLevels)
		for i = before + 1, #abilities do
			abilities[i].Pet2 = true -- Simulation tags its Cast events PetSlot 2 (Replay animates the second pet)
			if abilities[i].Timer then
				abilities[i].Timer += 0.75 -- the two strikes take turns instead of landing together
			end
		end
		pet2Id = if #abilities > before then options.Pet2Id else nil
	end

	-- talent skill upgrades (Talents.Boosts): the slot fights with a boosted copy of its ability (Combat/SkillBoost).
	-- 2026-12-16: a skill's level also adds Config/SkillProgress PowerPerLevel per level above 1 to its damage, heals and
	-- shields (the level is read back from the combat level; pet slots carry their own power already)
	local perLevel = SkillLevelConfig.PowerPerLevel or 0
	local fromSkills = if options.SubclassId then Subclasses.PetPowerFromSkills(options.SubclassId) else 0
	local levelSum, levelCount = 0, 0
	for _, slot in ipairs(abilities) do
		if not slot.Pet2 and type(slot.Id) == "string" and slot.Id:sub(1, 4) ~= "Pet_" then
			local boost = options.SkillBoosts and options.SkillBoosts[slot.Id]
			local levelPower = perLevel * math.max(0, ((slot.Level or 1) - 1) / SkillLevelConfig.CombatPerLevel)
			levelSum += levelPower
			levelCount += 1
			if levelPower > 0 then
				boost = table.clone(boost or {})
				boost.Power = (boost.Power or 0) + levelPower
			end
			if boost and next(boost) ~= nil then
				slot.Def = SkillBoost.Apply(AbilityDefs[slot.Id], boost)
			end
		end
	end
	-- Beastmaster (2026-12-19): the skill levels of the bar feed pet power too (pet hits, heals, shields, buffs), so
	-- levelling skills matters to a class whose damage is mostly its pets'
	if fromSkills > 0 and levelCount > 0 then
		stats.PetDamage = (stats.PetDamage or 1) * (1 + fromSkills * levelSum / levelCount)
	end
	local entity = Entity.new({
		Id = id,
		Name = name,
		Team = "Party",
		DefId = classId,
		PetId = options.PetId,
		DamageType = class.DamageType,
		BasicAttack = class.BasicAttack,
		Stats = stats,
		Abilities = abilities,
	})
	entity.Pet2Id = pet2Id
	-- season mechanic Tides: options.Attune = { [abilityId] = element }; only equipped skills count (Combat/TideMatch)
	if options.Attune then
		local attune, set = {}, {}
		for _, abilityId in ipairs(options.AbilityIds or {}) do
			local element = options.Attune[abilityId]
			if element then
				attune[abilityId] = element
				set[element] = true
			end
		end
		if next(attune) then
			entity.Attune, entity.AttunedSet = attune, set
		end
	end
	return entity
end

-- `scale` multiplies MaxHealth and Attack (stage difficulty comes later).
-- extraAbilities (optional): more ability slots after the enemy's own (Stages.BossMoves: interruptible boss moves).
function StatCalc.NewEnemy(id, enemyId, scale, healthMult, attackMult, extraAbilities)
	local enemy = Enemies[enemyId]
	assert(enemy ~= nil, "Unknown enemy: " .. tostring(enemyId))
	scale = scale or 1

	local stats = table.clone(enemy.BaseStats)
	stats.MaxHealth = math.floor(stats.MaxHealth * scale * (healthMult or 1))
	stats.Attack = stats.Attack * scale * (attackMult or 1)

	local entity = Entity.new({
		Id = id,
		Name = enemy.DisplayName,
		Team = "Enemy",
		DefId = enemyId,
		DamageType = enemy.DamageType,
		Stats = stats,
		Abilities = if extraAbilities and #extraAbilities > 0 then table.move(extraAbilities, 1, #extraAbilities, #(enemy.Abilities or {}) + 1, table.clone(enemy.Abilities or {})) else enemy.Abilities,
	})
	entity.Flags.StunImmune = enemy.IsBoss == true
	entity.Scale = scale -- summons copy their summoner's scale
	entity.AttackMult = attackMult -- and its fight-length attack factor (Config/Stages FightLength)
	return entity
end

-- A creature raised by `owner` (a living Entity). `statOf(entity, name)` reads current stats (Simulation.GetStat); power multiplies it all.
function StatCalc.NewMinion(id, minionId, owner, statOf, power)
	local def = Minions[minionId]
	assert(def ~= nil, "Unknown minion: " .. tostring(minionId))
	power = power or 1
	local healthPower = power * (EconomyConfig.MinionHealthScale or 1)
	local attackPower = power * (EconomyConfig.MinionScale or 1) -- MinionScale trims damage; MinionHealthScale trims health less, so summons live long enough to tank
	local entity = Entity.new({
		Id = id,
		Name = def.DisplayName,
		Team = owner.Team,
		DefId = minionId,
		DamageType = def.DamageType,
		Stats = {
			MaxHealth = math.max(8, math.floor(statOf(owner, "MaxHealth") * def.HealthFrac * healthPower + 0.5)),
			Attack = math.max(1, statOf(owner, "Attack") * def.AttackFrac * attackPower),
			Defense = statOf(owner, "Defense") * def.DefenseFrac,
			AttackSpeed = def.AttackSpeed,
			CritChance = 0,
		},
		Abilities = def.Abilities,
	})
	entity.Minion = true
	entity.OwnerId = owner.Id
	entity.Leech = def.Leech
	entity.Lifetime = def.Lifetime or 20
	return entity
end

return StatCalc
