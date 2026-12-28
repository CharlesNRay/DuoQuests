--[[
	SkillProgress (ModuleScript)
	Location: ReplicatedStorage > Shared > SkillProgress

	Level, stars and spare copies of the skills a player owns (Season.SkillState[abilityId] = { Rank, Copies, Stars }); no
	rarity since 2026-12-13. A skill with no entry is level 1, no stars. Data: Config/SkillProgress.
	Pure functions; each action returns true, or false plus a reason, and changes NOTHING when it fails.

	LEVEL (1..120, never above the hero's level): gold (LevelUpGold) or a Skill Tome (UseTome).
	STARS (0..5, 2026-12-28): spare copies of THAT skill (StarUp); each star boosts the skill in fights (StarBoost,
	  Boosts -> StageRunner / ghost snapshots, merged with the talent upgrades). Copies won at 5 stars pay Skill Shards.
	SHARDS: BuyCopy(profile, id) buys a copy of any skill in the wish pool (ShopPool); Salvage(profile, id, n|"All") turns
	  spare copies into shards.

	  SkillProgress.Get(season, id)              -> { Level, Cap, Copies, Stars, StarCost, CanStar, CanGold, CanTome, ... }
	  SkillProgress.LevelMap(season)             -> { [id] = combat level } for every owned skill
	  SkillProgress.Receive(season, id)          a copy was won: "New" | "Copy" | "Excess" (Skill Shards paid), amount
	  SkillProgress.StarUp / BuyCopy / Salvage / LevelUpGold / UseTome   (UseCopy, LevelUp, RankUp = StarUp, old names)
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
		s.Stars = math.clamp(math.floor(tonumber(s.Stars) or 0), 0, Config.Stars.Max)
	end
	return s
end

-- Skill stars (2026-12-28) ---------------------------------------------------------------------------------------------
-- copies for the NEXT star (stars -> stars + 1), nil at max
function SkillProgress.StarCost(stars)
	stars = stars or 0
	if stars >= Config.Stars.Max then
		return nil
	end
	return Config.Stars.Copies[stars + 1]
end

-- the summed boost of a skill with this many stars: { Power, Cooldown, Duration, Strength } (empty table at 0)
function SkillProgress.StarBoost(stars)
	local out = {}
	for i = 1, math.min(stars or 0, Config.Stars.Max) do
		for k, v in pairs(Config.Stars.Boosts[i] or {}) do
			out[k] = (out[k] or 0) + v
		end
	end
	return out
end

function SkillProgress.Stars(season, id)
	local s = stateOf(season, id, false)
	return if s then s.Stars else 0
end

-- { [id] = boost } for every owned skill with a star (StageRunner / ghost snapshots merge it with the talent upgrades)
function SkillProgress.Boosts(season)
	local boosts = {}
	for id in pairs(season and season.OwnedAbilities or {}) do
		local stars = SkillProgress.Stars(season, id)
		if stars > 0 then
			boosts[id] = SkillProgress.StarBoost(stars)
		end
	end
	return boosts
end

-- a + b per skill and field (neither input is changed)
function SkillProgress.MergeBoosts(a, b)
	local out = {}
	for _, src in ipairs({ a or {}, b or {} }) do
		for id, boost in pairs(src) do
			local o = out[id] or {}
			out[id] = o
			for k, v in pairs(boost) do
				o[k] = (o[k] or 0) + v
			end
		end
	end
	return out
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
	local starCost = SkillProgress.StarCost(s.Stars or 0)
	return {
		Stars = s.Stars or 0, MaxStars = Config.Stars.Max, StarCost = starCost,
		CanStar = owned and starCost ~= nil and s.Copies >= starCost,
		CanSalvage = owned and s.Copies > 0, SalvageShards = Config.ShardShop.SalvageShards,
		Rank = rank, MaxRank = Config.MaxRank, Level = rank, Cap = cap, Copies = s.Copies, Cost = if below then 1 else nil,
		GoldCost = gold, Tomes = tomes, CombatLevel = SkillProgress.CombatLevel(rank),
		CanGold = below and gold ~= nil and (season.Currencies and season.Currencies.Gold or 0) >= gold,
		CanCopy = false, -- (copies give stars now, not levels)
		CanTome = below and tomes > 0,
		CanLevel = owned and starCost ~= nil and s.Copies >= starCost, -- (the red dot: a star is ready)
		CanRank = owned and starCost ~= nil and s.Copies >= starCost, -- (old name)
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
-- banked until the player spends it on a star. "Excess": the skill has every star, the copy pays Skill Shards (amount).
function SkillProgress.Receive(season, id, _rarity)
	if season.OwnedAbilities[id] == nil then
		season.OwnedAbilities[id] = true
		stateOf(season, id, true)
		return "New"
	end
	local s = stateOf(season, id, true)
	if s.Stars >= Config.Stars.Max then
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

-- Old call (the Consume button is gone): copies of a skill with every star become shards.
function SkillProgress.Consume(profile, id, _rarity)
	local season = profile.Season
	if not owned(profile, id) then
		return false, "NotOwned"
	end
	local s = stateOf(season, id, true)
	if s.Stars >= Config.Stars.Max then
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

-- Spend spare copies of the skill on its next star (StarCost). -> true, stars | false, "NotOwned" | "MaxStars" | "NoCopies"
function SkillProgress.StarUp(profile, id)
	if not owned(profile, id) then
		return false, "NotOwned"
	end
	local s = stateOf(profile.Season, id, true)
	local cost = SkillProgress.StarCost(s.Stars)
	if cost == nil then
		return false, "MaxStars"
	end
	if s.Copies < cost then
		return false, "NoCopies"
	end
	s.Copies -= cost
	s.Stars += 1
	return true, s.Stars
end
-- (2026-12-28: copies give stars, no longer levels; the old names spend copies the new way)
SkillProgress.UseCopy = SkillProgress.StarUp
SkillProgress.LevelUp = SkillProgress.StarUp
SkillProgress.RankUp = SkillProgress.StarUp

-- the skills Skill Shards can buy a copy of: the hero's wish pool (class skills + the path's, minus what the path closes)
function SkillProgress.ShopPool(profile)
	local season = profile.Season
	local Skills = require(script.Parent.Skills)
	local Subclasses = require(script.Parent.Subclasses)
	local out = {}
	for _, id in ipairs(Skills.Pool(season.ClassId, Subclasses.Current(profile, season.ClassId))) do
		if Abilities[id] then
			table.insert(out, id)
		end
	end
	return out
end

-- Buy one copy of a chosen skill with Skill Shards (Config.ShardShop.CopyCost). A skill not owned yet is unlocked by it.
-- -> true, "New" | "Copy" | false, "NotInPool" | "MaxStars" | "NotEnough"
function SkillProgress.BuyCopy(profile, id)
	local season = profile.Season
	if type(id) ~= "string" or table.find(SkillProgress.ShopPool(profile), id) == nil then
		return false, "NotInPool"
	end
	if season.OwnedAbilities[id] and SkillProgress.Stars(season, id) >= Config.Stars.Max then
		return false, "MaxStars"
	end
	local cost = Config.ShardShop.CopyCost
	local currencies = season.Currencies
	if type(currencies.Shards) ~= "number" or not (currencies.Shards >= cost) then
		return false, "NotEnough"
	end
	currencies.Shards -= cost
	local got = SkillProgress.Receive(season, id, nil)
	return true, got
end

-- Salvage n spare copies of a skill into Skill Shards (Config.ShardShop.SalvageShards each).
-- -> true, shards | false, "NotOwned" | "NoCopies" | "BadCount"
function SkillProgress.Salvage(profile, id, n)
	if not owned(profile, id) then
		return false, "NotOwned"
	end
	local s = stateOf(profile.Season, id, true)
	if n == "All" then
		n = s.Copies
	end
	n = tonumber(n)
	if n == nil or n ~= n or n < 1 or n ~= math.floor(n) then
		return false, "BadCount"
	end
	if s.Copies < n then
		return false, "NoCopies"
	end
	s.Copies -= n
	local shards = n * Config.ShardShop.SalvageShards
	local currencies = profile.Season.Currencies
	currencies.Shards = (currencies.Shards or 0) + shards
	return true, shards
end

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
			if info.CanStar then
				return true
			end
		end
	end
	return false
end

return SkillProgress
