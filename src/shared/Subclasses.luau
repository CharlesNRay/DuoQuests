--[[
	Subclasses (ModuleScript)
	Location: ReplicatedStorage > Shared > Subclasses

	Rules for choosing a subclass and what it gives. Pure functions; the data is
	in Config/Subclasses. The choice is stored per class and per season:
	Season.Subclasses[classId] = subclassId   (the deepest tier chosen)

	  Subclasses.Chain(subclassId)            -> list of defs from the first tier down to this one
	  Subclasses.Choices(classId, currentId)  -> defs that could be chosen next (any stage)
	  Subclasses.Available(profile, classId)  -> choices already unlocked by the frontier
	  Subclasses.Mods(subclassId)             -> combined list of stat mods for the whole chain
	  Subclasses.SkillIds(subclassId)         -> skills of the whole chain, in order
	  Subclasses.AllSkillIds(classId)         -> every subclass skill of a class (any path)
	  Subclasses.Current(profile, classId)    -> the chosen subclass id or nil
	  Subclasses.Choose(profile, classId, subclassId)
	      -> true, or false + reason: "UnknownSubclass", "WrongClass", "ClassLocked",
	         "NotAvailable" (not a next step from where you are), "Locked" (stage too low)
	  Subclasses.Describe(subclassId)         -> one line of the biggest bonuses for UI
	  Subclasses.Closed(subclassId)           -> set of class skills the path closes (ClosedPassives: passives)
	  Subclasses.PassiveIds(subclassId)       -> the path's own passives (AllPassiveIds(classId): any path)
	  Subclasses.CleanLoadouts(profile, classId)  drops closed skills/passives from the loadouts, refills skills

	Choosing grants the first skill of the new tier for free. There is no respec
	yet (a decision for later): the pick lasts for the season.
]]

local Config = require(script.Parent.Config.Subclasses)
local Classes = require(script.Parent.Config.Classes)
local SkillProgress = require(script.Parent.SkillProgress)

local Subclasses = {}

Subclasses.Defs = Config.Defs
Subclasses.Order = Config.Order

function Subclasses.Chain(subclassId)
	local chain = {}
	local guard = 0
	local id = subclassId
	while id ~= nil and Config.Defs[id] ~= nil and guard < 10 do
		table.insert(chain, 1, Config.Defs[id])
		id = Config.Defs[id].Parent
		guard += 1
	end
	return chain
end

function Subclasses.Choices(classId, currentId)
	local parent = currentId or classId
	local list = {}
	for _, id in ipairs(Config.Order) do
		local def = Config.Defs[id]
		if def.Class == classId and def.Parent == parent then
			table.insert(list, def)
		end
	end
	return list
end

function Subclasses.Current(profile, classId)
	local chosen = profile.Season.Subclasses
	return chosen and chosen[classId] or nil
end

function Subclasses.Available(profile, classId)
	local list = {}
	for _, def in ipairs(Subclasses.Choices(classId, Subclasses.Current(profile, classId))) do
		if profile.Season.Level >= def.UnlockLevel then
			table.insert(list, def)
		end
	end
	return list
end

function Subclasses.Mods(subclassId)
	local mods = {}
	for _, def in ipairs(Subclasses.Chain(subclassId)) do
		for _, mod in ipairs(def.Mods) do
			table.insert(mods, mod)
		end
	end
	return mods
end

-- Beastmaster style bonuses: { Stats = extra share of the pet's stat bonuses, SkillLevels = extra levels on its skill }
function Subclasses.PetBoost(subclassId)
	local total = { Stats = 0, SkillLevels = 0 }
	for _, def in ipairs(Subclasses.Chain(subclassId)) do
		if def.PetBoost then
			total.Stats += def.PetBoost.Stats or 0
			total.SkillLevels += def.PetBoost.SkillLevels or 0
		end
	end
	return total
end

-- Beastmaster: share of the bar's skill-level power (SkillProgress PowerPerLevel) added to pet power
function Subclasses.PetPowerFromSkills(subclassId)
	local total = 0
	for _, def in ipairs(Subclasses.Chain(subclassId)) do
		total += def.PetPowerFromSkills or 0
	end
	return total
end

-- Beastmaster: the second pet slot is open (no VIP needed) and that pet fights beside the main one
function Subclasses.SecondPetFights(subclassId)
	for _, def in ipairs(Subclasses.Chain(subclassId)) do
		if def.SecondPetFights then
			return true
		end
	end
	return false
end

function Subclasses.SkillIds(subclassId)
	local ids = {}
	for _, def in ipairs(Subclasses.Chain(subclassId)) do
		for _, id in ipairs(def.Skills) do
			table.insert(ids, id)
		end
	end
	return ids
end

function Subclasses.AllSkillIds(classId)
	local ids = {}
	for _, id in ipairs(Config.Order) do
		local def = Config.Defs[id]
		if def.Class == classId then
			for _, skillId in ipairs(def.Skills) do
				table.insert(ids, skillId)
			end
		end
	end
	return ids
end

-- Path split (owner 2026-11-29): a path closes the class skills and passives of the other style (Config Closes /
-- ClosesPassives) and brings its own passives (Config Passives). The whole chain counts (an advanced path keeps its
-- parent's rules). Closed things stay owned: they are just not usable while on this path.
local function chainSet(subclassId, field)
	local set = {}
	for _, def in ipairs(Subclasses.Chain(subclassId)) do
		for _, id in ipairs(def[field] or {}) do
			set[id] = true
		end
	end
	return set
end

function Subclasses.Closed(subclassId)
	return chainSet(subclassId, "Closes")
end

function Subclasses.ClosedPassives(subclassId)
	return chainSet(subclassId, "ClosesPassives")
end

function Subclasses.PassiveIds(subclassId)
	local ids = {}
	for _, def in ipairs(Subclasses.Chain(subclassId)) do
		for _, id in ipairs(def.Passives or {}) do
			table.insert(ids, id)
		end
	end
	return ids
end

function Subclasses.AllPassiveIds(classId)
	local ids = {}
	for _, id in ipairs(Config.Order) do
		local def = Config.Defs[id]
		if def.Class == classId then
			for _, passiveId in ipairs(def.Passives or {}) do
				table.insert(ids, passiveId)
			end
		end
	end
	return ids
end

-- After a path pick: closed skills and passives leave the loadouts; free skill slots are refilled with owned
-- skills the path can use, so the hero never fights with an empty bar.
function Subclasses.CleanLoadouts(profile, classId)
	local season = profile.Season
	local subclassId = Subclasses.Current(profile, classId)
	if subclassId == nil then
		return
	end
	local Skills = require(script.Parent.Skills)
	local pool = Skills.Pool(classId, subclassId)
	local usable = {}
	for _, id in ipairs(pool) do
		usable[id] = true
	end
	local loadout = season.Loadouts and season.Loadouts[classId]
	if type(loadout) == "table" then
		local kept, seen = {}, {}
		for _, id in ipairs(loadout) do
			if usable[id] and not seen[id] then
				table.insert(kept, id)
				seen[id] = true
			end
		end
		for _, id in ipairs(pool) do
			if #kept >= Skills.SLOTS then
				break
			end
			if not seen[id] and season.OwnedAbilities and season.OwnedAbilities[id] then
				table.insert(kept, id)
				seen[id] = true
			end
		end
		season.Loadouts[classId] = kept
	end
	local passives = season.PassiveLoadouts and season.PassiveLoadouts[classId]
	if type(passives) == "table" then
		local closed = Subclasses.ClosedPassives(subclassId)
		local kept = {}
		for _, id in ipairs(passives) do
			if not closed[id] then
				table.insert(kept, id)
			end
		end
		season.PassiveLoadouts[classId] = kept
	end
end

function Subclasses.Choose(profile, classId, subclassId)
	local def = type(subclassId) == "string" and Config.Defs[subclassId] or nil
	if def == nil then
		return false, "UnknownSubclass"
	end
	if type(classId) ~= "string" or Classes[classId] == nil or def.Class ~= classId then
		return false, "WrongClass"
	end
	if not profile.Permanent.UnlockedClasses[classId] then
		return false, "ClassLocked"
	end
	local current = Subclasses.Current(profile, classId)
	if def.Parent ~= (current or classId) then
		return false, "NotAvailable"
	end
	if profile.Season.Level < def.UnlockLevel then
		return false, "Locked"
	end
	profile.Season.Subclasses = profile.Season.Subclasses or {}
	profile.Season.Subclasses[classId] = subclassId
	profile.Season.OwnedAbilities = profile.Season.OwnedAbilities or {}
	local granted = def.Skills[1]
	if granted then
		SkillProgress.Receive(profile.Season, granted, "Legendary") -- the path's signature skill comes as Legendary
	end
	Subclasses.CleanLoadouts(profile, classId)
	return true
end

local STAT_LABELS = { Attack = "Attack", MaxHealth = "Health", Defense = "Defense", AttackSpeed = "Attack speed", CritChance = "Crit", DamageDealt = "Damage", HealingDealt = "Healing", DamageTaken = "Damage taken", CritMultiplier = "Crit damage", Lifesteal = "Lifesteal" }

function Subclasses.Describe(subclassId)
	local def = Config.Defs[subclassId]
	if def == nil then
		return ""
	end
	local parts = {}
	for _, mod in ipairs(def.Mods) do
		local sign = if mod.Value >= 0 then "+" else ""
		table.insert(parts, ("%s%d%% %s"):format(sign, math.floor(mod.Value * 100 + 0.5), STAT_LABELS[mod.Stat] or mod.Stat))
	end
	if def.PetBoost then
		table.insert(parts, ("pet bonuses +%d%%"):format(math.floor((def.PetBoost.Stats or 0) * 100 + 0.5)))
	end
	return table.concat(parts, ", ")
end

return Subclasses
