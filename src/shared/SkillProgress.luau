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

-- spare copies one level up from `rank` costs (nil at the top)
function SkillProgress.CopyCost(rank)
	local xp = Config.RankXP[rank]
	return xp and math.max(1, math.ceil(xp / Config.CopyXP)) or nil
end

function SkillProgress.XPNeeded(rank) -- kept for old callers: the cost in copies
	return SkillProgress.CopyCost(rank)
end

function SkillProgress.Get(season, id)
	local s = stateOf(season, id, false) or { Rank = 1, Copies = 0 }
	local rank = s.Rank
	local cost = SkillProgress.CopyCost(rank)
	local owned = season.OwnedAbilities[id] ~= nil
	return {
		Rank = rank, MaxRank = Config.MaxRank, Level = rank, Copies = s.Copies, Cost = cost,
		CanLevel = owned and cost ~= nil and s.Copies >= cost,
		CanRank = owned and cost ~= nil and s.Copies >= cost, -- (old name)
		CanUpgrade = false, CanConsume = false,
	}
end

function SkillProgress.Level(season, id)
	return math.clamp(SkillProgress.Get(season, id).Level, 1, Config.MaxRank) -- capped at 20 (slot levels add on top)
end

function SkillProgress.LevelMap(season)
	local map = {}
	for id in pairs(season.OwnedAbilities) do
		if Abilities[id] then
			map[id] = SkillProgress.Level(season, id)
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

-- The extra levels each slot adds (slot level - 1), leveled with gold at the Skill Trainer
function SkillProgress.SlotBonus(season, classId, count)
	local levels = season.SlotLevels and season.SlotLevels[classId or season.ClassId] or {}
	local bonus = {}
	for index = 1, count do
		bonus[index] = math.max(0, math.floor((levels[index] or 1) - 1))
	end
	return bonus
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
-- banked until the player presses Level up. "Excess": the skill is at max level, the copy pays Skill Shards (amount).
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

-- Old call (the Consume button is gone): copies at max level become shards, anything else does nothing.
function SkillProgress.Consume(profile, id, _rarity)
	local season = profile.Season
	if type(id) ~= "string" or Abilities[id] == nil or season.OwnedAbilities[id] == nil then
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

-- Level up: spend the copies this level costs, one level at a time. Reasons: "NotOwned", "MaxRank", "NotEnoughCopies"
function SkillProgress.LevelUp(profile, id)
	local season = profile.Season
	if type(id) ~= "string" or Abilities[id] == nil or season.OwnedAbilities[id] == nil then
		return false, "NotOwned"
	end
	local s = stateOf(season, id, true)
	if s.Rank >= Config.MaxRank then
		return false, "MaxRank"
	end
	local cost = SkillProgress.CopyCost(s.Rank)
	if s.Copies < cost then
		return false, "NotEnoughCopies"
	end
	s.Copies -= cost
	s.Rank += 1
	return true, s.Rank
end
SkillProgress.RankUp = SkillProgress.LevelUp -- old name

function SkillProgress.Upgrade(_profile, _id) -- tiers are gone
	return false, "NothingWaiting"
end

-- Is anything on the Skills page ready to be pressed? (a badge for the dock)
function SkillProgress.AnyReady(season)
	for id in pairs(season.OwnedAbilities) do
		if Abilities[id] then
			if SkillProgress.Get(season, id).CanLevel then
				return true
			end
		end
	end
	return false
end

return SkillProgress
