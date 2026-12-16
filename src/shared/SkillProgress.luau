--[[
	SkillProgress (ModuleScript)
	Location: ReplicatedStorage > Shared > SkillProgress

	Level and spare copies of the skills a player owns (Season.SkillState[abilityId] = { Rank, Copies }); no rarity since
	2026-12-13. A skill with no entry is level 1. Level up spends Copies for one level. Data: Config/SkillProgress.
	Pure functions; each action returns true, or false plus a reason, and changes NOTHING when it fails.

	  SkillProgress.Get(season, id)              -> { Tier, Rank, XP, Pending?, XPNeeded?, CanRank, CanUpgrade, Level }
	  SkillProgress.Level(season, id)            -> effective combat level (Rank + tier bonus), 1..20; the slot level adds on top (SlotLevelsFor)
	  SkillProgress.LevelMap(season)             -> { [id] = level } for every owned skill
	  SkillProgress.LevelsFor(loadout, map)      -> list of levels by slot
	  SkillProgress.Receive(season, id, rarity)  a skill copy was won: returns "New" | "Upgrade" | "Copy" | "Excess" (Skill Shards paid), amount?
	  SkillProgress.Consume(profile, id, rarity|"All")  spend banked copies (same or lower rarity) as XP
	  SkillProgress.RankUp(profile, id)          spend XP for the next rank  (reasons: "NotOwned", "MaxRank", "NotEnoughXP")
	  SkillProgress.Upgrade(profile, id)         apply a waiting higher tier   (reasons: "NotOwned", "NothingWaiting")
	  SkillProgress.Rows(season, classId, ids)   -> rows for the UI
]]

local Abilities = require(script.Parent.Config.Abilities)
local Config = require(script.Parent.Config.SkillProgress)
local Rarities = require(script.Parent.Config.Rarities)
local SubclassConfig = require(script.Parent.Config.Subclasses)

local SkillProgress = {}
SkillProgress.Config = Config

local TIER_RANK = {}
for index, name in ipairs(Config.TierOrder) do
	TIER_RANK[name] = index
end
SkillProgress.TierRank = TIER_RANK

-- rarities outside the four tiers (Uncommon) count as the tier below them
local function tierName(rarity)
	if TIER_RANK[rarity] then
		return rarity
	end
	local order = Rarities[rarity] and Rarities[rarity].Order or 1
	return if order >= 3 then "Epic" elseif order >= 2 then "Rare" else "Common"
end

local function baseTier(id)
	local def = Abilities[id]
	return tierName(def and def.Rarity or "Common")
end
SkillProgress.BaseTier = baseTier

-- A subclass path's signature skills arrive as Legendary the first time you wish one up.
local subclassSkills
function SkillProgress.IsSubclassSkill(id)
	if subclassSkills == nil then
		subclassSkills = {}
		for _, def in pairs(SubclassConfig.Defs) do
			for _, skillId in ipairs(def.Skills or {}) do
				subclassSkills[skillId] = true
			end
		end
	end
	return subclassSkills[id] == true
end

-- 2026-12-13 (owner): skills have no rarity. Season.SkillState[id] = { Rank, Copies }: Rank 1..20, Copies = spare copies
-- (a number). The one button, Level up, spends CopyCost(rank) copies for one level. Old saves held { Tier, Rank, XP,
-- Pending, Copies = { [rarity] = n } }: migrate() turns them into the same level (the tier head start is added to the
-- rank) and the same worth in copies, once, when the entry is first read.
local function migrate(s, id)
	if s.Tier == nil and s.Pending == nil and s.XP == nil and type(s.Copies) ~= "table" then
		return s
	end
	local base = baseTier(id)
	local head = 0
	if s.Tier then
		head = math.max(0, Config.TierBonus[s.Tier] - Config.TierBonus[base])
	end
	local xp = s.XP or 0
	local count = 0
	if type(s.Copies) == "table" then
		for rarity, n in pairs(s.Copies) do
			xp += n * (Config.DupXP[rarity] or 0)
		end
	elseif type(s.Copies) == "number" then
		count = s.Copies
	end
	if s.Pending then
		xp += Config.DupXP[s.Pending] or 0
	end
	s.Rank = math.clamp((s.Rank or 1) + head, 1, Config.MaxRank)
	s.Copies = count + math.floor(xp / Config.CopyXP)
	s.Tier, s.XP, s.Pending = nil, nil, nil
	return s
end

local function stateOf(season, id, create)
	season.SkillState = season.SkillState or {}
	local s = season.SkillState[id]
	if s == nil and create then
		s = { Rank = 1, Copies = 0 }
		season.SkillState[id] = s
	end
	if s then
		migrate(s, id)
		s.Rank = math.clamp(s.Rank or 1, 1, Config.MaxRank)
		s.Copies = math.max(0, math.floor(s.Copies or 0))
	end
	return s
end

-- (old) copies one level cost before 2026-12-16; a copy is now one level (Config.CopyLevels)
function SkillProgress.CopyCost(rank)
	return if (rank or 1) < Config.MaxRank then 1 else nil
end

function SkillProgress.XPNeeded(rank) -- kept for old callers
	return SkillProgress.CopyCost(rank)
end

-- the highest level a skill can be raised to now: the hero's level (never above MaxRank)
function SkillProgress.Cap(season)
	return math.clamp(math.floor(season and season.Level or 1), 1, Config.MaxRank)
end

-- gold for level -> level + 1 (Config.Gold): the gold of Wins(level) wins at the stage a hero of that level fights
local Progression -- (required late: Progression requires modules that require this one)
function SkillProgress.GoldCost(level)
	Progression = Progression or require(script.Parent.Progression)
	local Economy = require(script.Parent.Config.Economy)
	local g = Config.Gold
	local stage = math.max(1, math.floor(g.StagePerLevel * level + 0.5))
	local perWin = Progression.GoldCurve(stage) * (Economy.RewardScale or 1) * (Economy.FightPay or 1)
	return math.max(1, math.floor((g.Base + g.PerLevel * level) * perWin + 0.5))
end

-- the level a skill's numbers use (Config/Abilities PerLevel): level 120 = combat level 40
function SkillProgress.CombatLevel(level)
	return math.clamp(1 + (math.max(1, level or 1) - 1) * Config.CombatPerLevel, 1, Config.MaxLevel)
end

function SkillProgress.Get(season, id)
	local s = stateOf(season, id, false) or { Rank = 1, Copies = 0 }
	local rank = s.Rank
	local cap = SkillProgress.Cap(season)
	local owned = season.OwnedAbilities[id] ~= nil
	local below = owned and rank < cap
	local gold = if rank < Config.MaxRank then SkillProgress.GoldCost(rank) else nil
	local tomes = season.Stash and season.Stash.SkillTome or 0
	return {
		Rank = rank, MaxRank = Config.MaxRank, Level = rank, Cap = cap, Copies = s.Copies, Cost = if below then 1 else nil,
		GoldCost = gold, Tomes = tomes, CombatLevel = SkillProgress.CombatLevel(rank),
		CanGold = below and gold ~= nil and (season.Currencies and season.Currencies.Gold or 0) >= gold,
		CanCopy = below and s.Copies > 0,
		CanTome = below and tomes > 0,
		CanLevel = below and s.Copies > 0, -- (the red dot: a spare copy can be used)
		CanRank = below and s.Copies > 0, -- (old name)
		CanUpgrade = false, CanConsume = false,
	}
end

-- the skill's level (1..120, what the player sees)
function SkillProgress.Level(season, id)
	return math.clamp(SkillProgress.Get(season, id).Level, 1, Config.MaxRank)
end

-- { [id] = COMBAT level } for every owned skill (what fights and ghost snapshots use)
function SkillProgress.LevelMap(season)
	local map = {}
	for id in pairs(season.OwnedAbilities) do
		if Abilities[id] then
			map[id] = SkillProgress.CombatLevel(SkillProgress.Level(season, id))
		end
	end
	return map
end

function SkillProgress.LevelsFor(loadout, map)
	local levels = {}
	for index, id in ipairs(loadout or {}) do
		levels[index] = (map and map[id]) or 1
	end
	return levels
end

-- Skill collection (2026-12-15): every level above 1 of every owned skill adds Config.Collection.PerLevel to its stats.
-- -> { Levels = n, Percent = n * PerLevel * 100, Mods = { { Stat, Mode = "Mul", Value } } }
function SkillProgress.Collection(season)
	local levels = 0
	for id in pairs(season and season.OwnedAbilities or {}) do
		if Abilities[id] then
			levels += SkillProgress.Level(season, id) - 1
		end
	end
	local cfg = Config.Collection or { PerLevel = 0, Stats = {} }
	local value = levels * cfg.PerLevel
	local mods = {}
	if value > 0 then
		for _, stat in ipairs(cfg.Stats) do
			table.insert(mods, { Stat = stat, Mode = "Mul", Value = value, Source = "SkillCollection" })
		end
	end
	return { Levels = levels, Percent = value * 100, Mods = mods }
end

-- (old) Skill Trainer slot levels: gone 2026-12-16 (they add nothing now; RetireSlotLevels refunds them)
function SkillProgress.SlotBonus(_season, _classId, count)
	local bonus = {}
	for index = 1, count do
		bonus[index] = 0
	end
	return bonus
end

-- Gold the old slot levels cost (Economy.SlotLevelCost / PassiveSlotLevelCost are not touched: passive slots stay)
function SkillProgress.RetireSlotLevels(season)
	if season.SlotLevelsRefunded then
		return 0
	end
	local EconomyConfig = require(script.Parent.Config.Economy)
	local gold = 0
	for _, levels in pairs(season.SlotLevels or {}) do
		if type(levels) == "table" then
			for index, level in pairs(levels) do
				level = math.floor(tonumber(level) or 1)
				for l = 1, level - 1 do
					gold += (EconomyConfig.SlotCostPerLevel or 0) * l
				end
				levels[index] = 1
			end
		end
	end
	season.SlotLevelsRefunded = true
	if gold > 0 and season.Currencies then
		season.Currencies.Gold = (season.Currencies.Gold or 0) + gold
	end
	return gold
end

-- levels (by slot) plus the slot bonus, capped at the max skill level
function SkillProgress.WithBonus(levels, bonus)
	local out = {}
	for index, level in ipairs(levels or {}) do
		out[index] = math.clamp(level + ((bonus and bonus[index]) or 0), 1, Config.MaxLevel)
	end
	return out
end

function SkillProgress.SlotLevelsFor(season, loadout, classId)
	local base = SkillProgress.LevelsFor(loadout, SkillProgress.LevelMap(season))
	return SkillProgress.WithBonus(base, SkillProgress.SlotBonus(season, classId, #(loadout or {})))
end

-- { [id] = Get(...) } for every owned skill (what the client shows)
function SkillProgress.Info(season)
	local info = {}
	for id in pairs(season.OwnedAbilities) do
		if Abilities[id] then
			info[id] = SkillProgress.Get(season, id)
		end
	end
	return info
end

-- A copy of a skill was won (the rarity argument is ignored since 2026-12-13). "New": the first copy. "Copy": a spare copy,
-- banked until the player uses it (one level, below the hero's level). "Excess": the skill is at 120, the copy pays Skill
-- Shards (amount).
function SkillProgress.Receive(season, id, _rarity)
	if season.OwnedAbilities[id] == nil then
		season.OwnedAbilities[id] = true
		stateOf(season, id, true)
		return "New"
	end
	local s = stateOf(season, id, true)
	if s.Rank >= Config.MaxRank then
		season.Currencies.Shards = (season.Currencies.Shards or 0) + Config.CopyShards
		return "Excess", Config.CopyShards
	end
	s.Copies += 1
	return "Copy", 1
end

local function owned(profile, id)
	local season = profile.Season
	return type(id) == "string" and Abilities[id] ~= nil and season.OwnedAbilities[id] ~= nil
end

-- Old call (the Consume button is gone): copies of a skill at 120 become shards.
function SkillProgress.Consume(profile, id, _rarity)
	local season = profile.Season
	if not owned(profile, id) then
		return false, "NotOwned"
	end
	local s = stateOf(season, id, true)
	if s.Rank >= Config.MaxRank then
		local shards = s.Copies * Config.CopyShards
		if shards > 0 then
			s.Copies = 0
			season.Currencies.Shards = (season.Currencies.Shards or 0) + shards
			return true, shards, "Shards"
		end
		return false, "MaxRank"
	end
	return false, "NoCopies"
end

-- shared checks: owned, and below the hero's level. -> state or nil, reason
local function raisable(profile, id)
	if not owned(profile, id) then
		return nil, "NotOwned"
	end
	local s = stateOf(profile.Season, id, true)
	if s.Rank >= Config.MaxRank then
		return nil, "MaxRank"
	end
	if s.Rank >= SkillProgress.Cap(profile.Season) then
		return nil, "AtHeroLevel"
	end
	return s
end

-- Level up with gold (one level). Reasons: "NotOwned", "MaxRank", "AtHeroLevel", "NotEnough"
function SkillProgress.LevelUpGold(profile, id)
	local s, reason = raisable(profile, id)
	if not s then
		return false, reason
	end
	local cost = SkillProgress.GoldCost(s.Rank)
	local currencies = profile.Season.Currencies
	if type(currencies.Gold) ~= "number" or not (currencies.Gold >= cost) then
		return false, "NotEnough"
	end
	currencies.Gold -= cost
	s.Rank += 1
	return true, s.Rank
end

-- Use a spare copy of the skill: CopyLevels levels at once (never past the hero's level). Reasons: as above, "NoCopies"
function SkillProgress.UseCopy(profile, id)
	local s, reason = raisable(profile, id)
	if not s then
		return false, reason
	end
	if s.Copies < 1 then
		return false, "NoCopies"
	end
	s.Copies -= 1
	s.Rank = math.min(s.Rank + Config.CopyLevels, SkillProgress.Cap(profile.Season))
	return true, s.Rank
end
SkillProgress.LevelUp = SkillProgress.UseCopy -- (old name: the button that spent copies)
SkillProgress.RankUp = SkillProgress.UseCopy -- old name

-- Use a Skill Tome on any owned skill: TomeLevels levels at once (never past the hero's level). Reasons: as above, "NoTomes"
function SkillProgress.UseTome(profile, id)
	local s, reason = raisable(profile, id)
	if not s then
		return false, reason
	end
	local stash = profile.Season.Stash
	if type(stash) ~= "table" or (stash.SkillTome or 0) < 1 then
		return false, "NoTomes"
	end
	stash.SkillTome -= 1
	s.Rank = math.min(s.Rank + Config.TomeLevels, SkillProgress.Cap(profile.Season))
	return true, s.Rank
end

-- Skill Tomes won (stage bosses, dungeons, daily quests): the consumable "SkillTome" in Season.Stash
function SkillProgress.GrantTomes(season, n)
	n = math.max(0, math.floor(n or 0))
	if n > 0 then
		season.Stash = season.Stash or {}
		season.Stash.SkillTome = (season.Stash.SkillTome or 0) + n
	end
	return n
end

function SkillProgress.Upgrade(_profile, _id) -- tiers are gone
	return false, "NothingWaiting"
end

-- Is anything on the Skills page ready to be pressed? (a badge for the dock)
function SkillProgress.AnyReady(season)
	for id in pairs(season.OwnedAbilities) do
		if Abilities[id] then
			local info = SkillProgress.Get(season, id)
			if info.CanCopy then
				return true
			end
		end
	end
	return false
end

return SkillProgress
