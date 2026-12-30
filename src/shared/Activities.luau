--[[
	Activities (ModuleScript): dungeons and expeditions, the two repeatable activities beside the stage climb.

	DUNGEONS  one long fight at a fixed difficulty (Stage) with a recommended level: 2-3 waves of monsters, then a boss.
	  Each wave walks in when the last one falls, and nothing resets in between (no healing, no cooldown reset), so the
	  party must last until it is fully cleared. Each run costs one key (the keys refill every day). Every wave beaten
	  pays; beating the boss pays a bonus chest. Fought on a copy of the profile, so it never pays the normal stage rewards.
	EXPEDITIONS  send the party away for a while, then collect. One expedition at a time, paid by its length.

	  Activities.Dungeons / Activities.Expeditions       data lists
	  Activities.Of(profile, now)                        -> { Keys, MaxKeys, Daily = { [dungeonId] = true }, Expedition = { Id, EndsAt, Ready } | nil }
	                                                        (rolls the day over; Daily = dungeons whose daily bonus was taken today)
	DAILY BONUS  the first full clear of each dungeon each day also pays Activities.DailyBonus (resets with the keys).
	  Activities.Unlocked(profile, dungeon)              -> bool
	  Activities.BuildDungeon(dungeon)                   -> first wave, later waves (the boss is the last), time limit
	  Activities.FightDungeon(members, dungeon, seed, record) -> waves beaten, outcome (no keys, no rewards; for tests/sims)
	  Activities.RunDungeon(profile, members, id, seed, now, record) -> ok, result | false, reason
	        result = { Name, Floors, Cleared, Full, Lines, Fight? } (Floors = waves including the boss; Fight = the replay)
	  Activities.StartExpedition(profile, id, now)       -> ok | false, reason
	  Activities.CollectExpedition(profile, now)         -> ok, lines | false, reason
]]
local TableUtil = require(script.Parent.Util.TableUtil)
local Simulation = require(script.Parent.Combat.Simulation)
local StatCalc = require(script.Parent.Combat.StatCalc)
local StageRunner = require(script.Parent.StageRunner)
local Stages = require(script.Parent.Stages)
local Bosses = require(script.Parent.Bosses)
local Quests = require(script.Parent.Quests)
local Progression = require(script.Parent.Progression)
local Runes = require(script.Parent.Runes)
local RunesConfig = require(script.Parent.Config.Runes)
local ClassMastery = require(script.Parent.ClassMastery)
local Bestiary = require(script.Parent.Bestiary)

local Activities = {}

Activities.MaxKeys = 3

-- Stage = how hard its monsters are (as that map stage), Level = the recommended hero level, Waves = monster waves before
-- the boss, Unlock = highest stage needed to enter, SetId = the gear set (Config/Gear Sets) a full clear drops
-- (2026-12-02: sets only come from dungeons; a full clear drops one set piece at about the dungeon's stage, the
-- first full clear of the day a second one)
Activities.Dungeons = {
	{ Id = "Crypt", Name = "Forgotten Crypt", Unlock = 5, Stage = 6, Level = 8, Waves = 2, SetId = 1, Blurb = "Bones and old curses. A good first dungeon." },
	{ Id = "Foundry", Name = "Ember Foundry", Unlock = 15, Stage = 17, Level = 20, Waves = 3, SetId = 7, Blurb = "Molten halls guarded by constructs." },
	{ Id = "Abyss", Name = "Sunken Abyss", Unlock = 25, Stage = 25, Level = 31, Waves = 3, SetId = 9, Blurb = "Deep water and deeper things." },
	{ Id = "Spire", Name = "Frostbound Spire", Unlock = 35, Stage = 35, Level = 40, Waves = 3, SetId = 6, Blurb = "A frozen tower that never stops climbing." },
	{ Id = "Thicket", Name = "Stalker's Thicket", Unlock = 45, Stage = 45, Level = 50, Waves = 3, SetId = 2, Blurb = "Something in the brambles hunts the hunters." },
	{ Id = "Quarry", Name = "Stonebreak Quarry", Unlock = 55, Stage = 55, Level = 60, Waves = 3, SetId = 3, Blurb = "Living rock does not like being mined." },
	{ Id = "Vault", Name = "Glimmering Vault", Unlock = 65, Stage = 65, Level = 70, Waves = 3, SetId = 4, Blurb = "A sealed treasury, still guarded." },
	{ Id = "Oasis", Name = "Buried Oasis", Unlock = 75, Stage = 75, Level = 80, Waves = 3, SetId = 5, Blurb = "Under the dunes, the water remembers." },
	{ Id = "Mire", Name = "Drowned Mire", Unlock = 85, Stage = 85, Level = 90, Waves = 3, SetId = 8, Blurb = "Fog, rot and eyes in the reeds." },
	{ Id = "Citadel", Name = "Skyborn Citadel", Unlock = 95, Stage = 95, Level = 100, Waves = 3, SetId = 10, Blurb = "A fortress above the storm." },
}

-- Difficulty steps (2026-12-02): past stage 100 no dungeon kept up with the frontier, so every dungeon has harder
-- tiers TierStep stages further on (tier II = stages 106-195, tier III = 206-295). A tier is its own dungeon entry
-- (own id "Crypt2", own daily bonus) and drops the SAME set at its higher power, so pieces of all tiers count together.
Activities.TierStep = 100
Activities.MaxTier = 3
local TIER_NAMES = { "", " II", " III", " IV", " V" }
do
	local base = table.clone(Activities.Dungeons)
	for _, d in ipairs(base) do
		d.Tier, d.Base = 1, d.Id
	end
	for tier = 2, Activities.MaxTier do
		for _, d in ipairs(base) do
			local add = Activities.TierStep * (tier - 1)
			local stage = d.Stage + add
			table.insert(Activities.Dungeons, {
				Id = d.Id .. tier, Base = d.Id, Tier = tier, Name = d.Name .. TIER_NAMES[tier], Unlock = d.Unlock + add, Stage = stage,
				-- hero level for a stage past 100 (sims 2026-12-02: L100 reaches stage ~160-190); levels stop at 120
				Level = math.min(120, 70 + math.floor((stage - 100) * 0.5)),
				Waves = d.Waves, SetId = d.SetId, Blurb = d.Blurb,
			})
		end
	end
end

-- The dungeon list a player sees: one row per dungeon at its highest open tier (tier I while none is open), plus the
-- next tier of that dungeon (or nil). Lower tiers can still be run by id.
function Activities.ListFor(frontier)
	local best, nextOf, order = {}, {}, {}
	for _, d in ipairs(Activities.Dungeons) do
		local key = d.Base or d.Id
		if best[key] == nil then
			table.insert(order, key)
			best[key] = d
		elseif frontier >= d.Unlock then
			best[key] = d
		end
	end
	for _, d in ipairs(Activities.Dungeons) do
		local key = d.Base or d.Id
		if (d.Tier or 1) == (best[key].Tier or 1) + 1 then
			nextOf[key] = d
		end
	end
	local rows = {}
	for _, key in ipairs(order) do
		table.insert(rows, { Dungeon = best[key], Next = nextOf[key] })
	end
	return rows
end

Activities.Expeditions = {
	{ Id = "Scout", Name = "Short Scout", Seconds = 30 * 60, Power = 1 },
	{ Id = "Patrol", Name = "Long Patrol", Seconds = 2 * 3600, Power = 3.4 },
	{ Id = "Voyage", Name = "Grand Voyage", Seconds = 8 * 3600, Power = 11 },
}

local function dungeonOf(id)
	for _, d in ipairs(Activities.Dungeons) do
		if d.Id == id then
			return d
		end
	end
end

local function expeditionOf(id)
	for _, e in ipairs(Activities.Expeditions) do
		if e.Id == id then
			return e
		end
	end
end

local function maxKeys(profile)
	return Activities.MaxKeys + require(script.Parent.Passes).Perks(profile).DungeonKeys
end

local function row(profile)
	local permanent = profile.Permanent
	if type(permanent.Activities) ~= "table" then
		permanent.Activities = { Day = 0, Keys = Activities.MaxKeys }
	end
	return permanent.Activities
end

-- The running expedition belongs to the character who sent it (Season.Expedition; profile.Season is the active
-- character). It used to sit on the account (Permanent.Activities.Expedition), so any character could collect it:
-- an old one moves to whichever character reads it first.
local function expedition(profile)
	local a = row(profile)
	if a.Expedition ~= nil then
		if profile.Season.Expedition == nil then
			profile.Season.Expedition = a.Expedition
		end
		a.Expedition = nil
	end
	return profile.Season.Expedition
end

function Activities.Of(profile, now)
	local a = row(profile)
	local day = math.floor((now or os.time()) / 86400)
	if a.Day ~= day then
		a.Day = day
		a.Keys = maxKeys(profile)
		a.Daily = {}
	end
	if type(a.Daily) ~= "table" then
		a.Daily = {}
	end
	local e = expedition(profile)
	return {
		Keys = a.Keys, MaxKeys = maxKeys(profile), Daily = table.clone(a.Daily),
		Expedition = if e then { Id = e.Id, EndsAt = e.EndsAt, Ready = (now or os.time()) >= e.EndsAt } else nil,
	}
end

function Activities.Unlocked(profile, dungeon)
	return profile.Season.HighestStage >= dungeon.Unlock
end

local StagesConfig = require(script.Parent.Config.Stages)

-- waves of the dungeon's stage (a step harder each wave), then a boss scaled to the stage after the last wave
function Activities.BuildDungeon(dungeon)
	local waves = {}
	for w = 1, dungeon.Waves do
		local stage = dungeon.Stage + w - 1
		if Stages.IsBoss(stage) then
			stage -= 1
		end
		local list = {}
		for _, entry in ipairs(Stages.Build(stage).Enemies) do
			local enemy = StatCalc.NewEnemy(("w%d%s"):format(w, entry.Id), entry.EnemyId, entry.Scale, entry.HealthMult, Stages.AttackMult())
			enemy.DefenseScale = entry.Scale * Stages.DefenseScale(stage) / Stages.Scale(stage)
			table.insert(list, enemy)
		end
		table.insert(waves, list)
	end
	local bossAt = dungeon.Stage + dungeon.Waves
	local bossStage = math.max(1, math.ceil(bossAt / StagesConfig.BossEvery)) * StagesConfig.BossEvery
	local bossEntry = Stages.Build(bossStage).Enemies[1]
	local scale = Stages.Scale(bossAt) * (StagesConfig.BossScaleMult or 1)
	local boss = StatCalc.NewEnemy("boss", bossEntry.EnemyId, scale, Stages.HealthMult(bossStage) * (Activities.BossHealth or 1), Stages.AttackMult(), bossEntry.Moves)
	boss.DefenseScale = scale * Stages.DefenseScale(bossAt) / Stages.Scale(bossAt)
	table.insert(waves, { boss })
	local first = table.remove(waves, 1)
	local seconds = StagesConfig.TimeLimit * dungeon.Waves + StagesConfig.BossTimeLimit
	return first, waves, seconds
end

Activities.BossHealth = 1

-- Party dungeon runs (Shared/DungeonRun, 2026-12-28): one floor = one fight. Floors 1..floors-1 are monster floors a stage
-- harder each, the last is the dungeon boss (as the old waves + boss, but every floor starts at full health).
function Activities.FloorEnemies(dungeon, floor, floors)
	if floor < floors then
		local stage = dungeon.Stage + floor - 1
		if Stages.IsBoss(stage) then
			stage -= 1
		end
		local list = {}
		for _, entry in ipairs(Stages.Build(stage).Enemies) do
			local enemy = StatCalc.NewEnemy(("f%d%s"):format(floor, entry.Id), entry.EnemyId, entry.Scale, entry.HealthMult, Stages.AttackMult())
			enemy.DefenseScale = entry.Scale * Stages.DefenseScale(stage) / Stages.Scale(stage)
			table.insert(list, enemy)
		end
		return list, StagesConfig.TimeLimit, stage
	end
	local bossAt = dungeon.Stage + floors - 1
	local bossStage = math.max(1, math.ceil(bossAt / StagesConfig.BossEvery)) * StagesConfig.BossEvery
	local bossEntry = Stages.Build(bossStage).Enemies[1]
	local scale = Stages.Scale(bossAt) * (StagesConfig.BossScaleMult or 1)
	local boss = StatCalc.NewEnemy("boss", bossEntry.EnemyId, scale, Stages.HealthMult(bossStage) * (Activities.BossHealth or 1), Stages.AttackMult(), bossEntry.Moves)
	boss.DefenseScale = scale * Stages.DefenseScale(bossAt) / Stages.Scale(bossAt)
	return { boss }, StagesConfig.BossTimeLimit, bossAt
end

function Activities.Dungeon(id)
	return dungeonOf(id)
end

-- a dungeon key for a run (false when none is left today)
function Activities.SpendKey(profile, now)
	if Activities.Of(profile, now).Keys <= 0 then
		return false
	end
	row(profile).Keys -= 1
	return true
end

-- gives back a key spent on a run that never started (a server error on its first floor)
function Activities.RefundKey(profile)
	local a = row(profile)
	a.Keys = math.min((a.Keys or 0) + 1, maxKeys(profile))
end

-- paid once a day per dungeon, on its first full clear (gold in stage clears of the dungeon's stage)
Activities.DailyBonus = { GoldClears = 40, Items = { SkillTome = 2, PetWish = 2, PetFood = 2, WeaponOre = require(script.Parent.Config.Weapon).Ore.Daily } }

local function countWaves(events)
	local n = 0
	for _, e in ipairs(events) do
		if e.Type == "Wave" then
			n = e.Wave - 1
		end
	end
	return n
end

function Activities.FightDungeon(members, dungeon, seed, record, ultimateId)
	local first, waves, seconds = Activities.BuildDungeon(dungeon)
	local frontier = 0
	for _, m in ipairs(members) do
		frontier = math.max(frontier, if m.Profile then m.Profile.Season.HighestStage else 0)
	end
	local ultimate = StageRunner.UltimateFor(members, math.max(frontier, dungeon.Stage), ultimateId)
	local outcome = StageRunner.Run(members, dungeon.Stage, seed, ultimate, true, { Enemies = first, Waves = waves, MaxSeconds = seconds })
	local beaten = countWaves(outcome.Events)
	if outcome.Won then
		beaten = dungeon.Waves + 1
	end
	if not record then
		outcome.Events, outcome.Roster = nil, nil
	end
	return beaten, outcome
end

-- gold is paid in "clears": what one frontier stage clear pays right now
local function clearGold(frontier)
	return Progression.ClearRewards(math.max(1, frontier), true, nil).Gold
end

-- gold per floor beaten, in stage clears (was 18 until 2026-12-02: a full Frostbound Spire clear paid less than a
-- 30 minute Short Scout; owner: a dungeon must out-earn an expedition of similar time)
Activities.GoldPerFloor = 25 -- 40 sped L100 up ~+25 stages with the new sets (sims 2026-12-02); 25 keeps a full
-- clear plus its daily bonus above a 30 minute Short Scout

-- a set piece's item power = dungeon Stage + SetPowerBonus: about the frontier of a party that clears the dungeon
-- (a pair wins a dungeon ~8 stages past its Stage), so pieces are "same IP as your gear, more stats"; with Stage + Waves
-- they were ~10 stages behind and the sim bots never wore them (item stats grow ~linearly with power)
Activities.SetPowerBonus = 5 -- 10 made sets too strong (L100 frontier ~193 vs ~143 before); 5 -> ~152

local function setPiece(dungeon)
	return { Rarity = "Set", SetId = dungeon.SetId, Bonus = Activities.SetPowerBonus }
end

-- one floor's gold of a dungeon (loot cards of a party run pay in these)
function Activities.FloorGold(dungeon)
	return math.floor(clearGold(dungeon.Stage) * Activities.GoldPerFloor)
end

local function chestFor(dungeon, floors, full)
	local rewards = { Gold = math.floor(clearGold(dungeon.Stage) * Activities.GoldPerFloor * floors), Items = { PetFood = floors } }
	local ore = require(script.Parent.Weapon).OreForFloors(dungeon.Stage, floors) -- 2026-12-30: account weapon ore
	if ore > 0 then
		rewards.Items.WeaponOre = ore
	end
	if floors >= 2 then
		rewards.Items.PetFood = (rewards.Items.PetFood or 0) + 2
	end
	if full then
		rewards.Items.SkillTome = 1
		rewards.Items.PetWish = 1
		rewards.Items.SkillTome = 1 -- 2026-12-16 (Config/SkillProgress Tomes.Dungeon)
		rewards.Gear = if dungeon.SetId then setPiece(dungeon) else { Rarity = "Epic", Bonus = 4 }
	end
	return rewards
end

-- What an activity pays, shown BEFORE it is started (owner 2026-12-01). The real payouts use the same numbers.
function Activities.DungeonRewards(dungeon)
	return chestFor(dungeon, dungeon.Waves + 1, true)
end

function Activities.DailyBonusRewards(dungeon)
	local bonus = Activities.DailyBonus
	return { Gold = math.floor(clearGold(dungeon.Stage) * bonus.GoldClears), Items = table.clone(bonus.Items), Gear = if dungeon.SetId then setPiece(dungeon) else nil }
end

function Activities.ExpeditionRewards(def, frontier)
	local rewards = {
		Gold = math.floor(clearGold(frontier) * 120 * def.Power),
		Items = { PetFood = math.max(1, math.floor(def.Power * 3)) },
	}
	if def.Power >= 3 then
		rewards.Items.PetWish = 1
	end
	if def.Power >= 10 then
		rewards.Items.SkillTome = 2
		rewards.Gear = { Rarity = "Epic", Bonus = 6 }
	end
	return rewards
end

-- one line of text for a rewards table: "12.3K gold, 2 Pet Food, XP Tonic, Epic gear"
function Activities.RewardText(rewards)
	local Consumables = require(script.Parent.Config.Consumables)
	local NumberFormat = require(script.Parent.Util.NumberFormat)
	local parts = {}
	if rewards.Gold and rewards.Gold > 0 then
		table.insert(parts, NumberFormat.Short(rewards.Gold) .. " gold")
	end
	local order = Consumables.Order or {}
	local seen = {}
	local function add(id, count)
		local def = Consumables.Defs and Consumables.Defs[id] or Consumables[id]
		local name = (type(def) == "table" and def.DisplayName) or id
		table.insert(parts, if count > 1 then ("%d %s"):format(count, name) else name)
	end
	for _, id in ipairs(order) do
		if rewards.Items and rewards.Items[id] then
			seen[id] = true
			add(id, rewards.Items[id])
		end
	end
	for id, count in pairs(rewards.Items or {}) do
		if not seen[id] then
			add(id, count)
		end
	end
	if rewards.Gear then
		if rewards.Gear.SetId then
			local sets = require(script.Parent.Config.Gear).Sets
			table.insert(parts, "a " .. sets[(rewards.Gear.SetId - 1) % #sets + 1].Name .. " set piece")
		else
			table.insert(parts, rewards.Gear.Rarity .. " gear")
		end
	end
	return table.concat(parts, ", ")
end

-- ultimateId: the ultimate the party picked (nil: the first one its classes have)
function Activities.RunDungeon(profile, members, id, seed, now, record, ultimateId)
	local dungeon = dungeonOf(id)
	if not dungeon then
		return false, "BadArgs"
	end
	if not Activities.Unlocked(profile, dungeon) then
		return false, "Locked"
	end
	local state = Activities.Of(profile, now)
	if state.Keys <= 0 then
		return false, "NoKeys"
	end
	row(profile).Keys -= 1
	-- fought on copies so it never pays the normal stage rewards
	local copies = {}
	for _, member in ipairs(members) do
		table.insert(copies, if member.Profile then { Id = member.Id, Name = member.Name, Profile = TableUtil.DeepCopy(member.Profile) } else member)
	end
	local cleared, outcome = Activities.FightDungeon(copies, dungeon, seed, record, ultimateId)
	local fight = if record then { Roster = outcome.Roster, Events = outcome.Events, Duration = outcome.Duration, Won = outcome.Won } else nil
	local floors = dungeon.Waves + 1
	local full = cleared == floors
	local lines = {}
	if cleared > 0 then
		lines = Bosses.GrantRewards(profile, chestFor(dungeon, cleared, full), dungeon.Stage)
		Quests.Record(profile, "Strike", 1, now)
		Quests.Record(profile, "Dungeon", 1, now) -- guild weekly mission (nothing counted it until 2026-12-08)
	end
	-- (a full clear dropped a rune stone until 2026-12-01; runes are gold rolls at the Rune Carver now)
	if fight and fight.Events then -- the bestiary counts dungeon kills too
		Bestiary.Record(profile, Bestiary.CountKills(fight.Events, fight.Roster), os.time())
	end
	local daily = false
	if full and not row(profile).Daily[dungeon.Id] then
		row(profile).Daily[dungeon.Id] = true
		daily = true
		ClassMastery.Add(profile, profile.Season.ClassId, require(script.Parent.Config.ClassMastery).XP.Dungeon)
		local extra = Bosses.GrantRewards(profile, Activities.DailyBonusRewards(dungeon), dungeon.Stage)
		table.insert(lines, "Daily bonus:")
		for _, line in ipairs(extra) do
			table.insert(lines, line)
		end
	end
	return true, { Name = dungeon.Name, Floors = floors, Cleared = cleared, Full = full, Lines = lines, Fight = fight, Keys = row(profile).Keys, Level = dungeon.Level, Daily = daily }
end

-- What a party run pays one player who used a key (Shared/DungeonRun): the floor gold and items of the old chest for
-- `won` of `floors` floors (gold kept equal to the old 4-fight dungeon), the set piece on a full clear, the daily bonus on
-- the first full clear of the day. Returns lines, daily.
function Activities.PayRun(profile, dungeon, won, floors, now)
	local full = won >= floors
	local old = dungeon.Waves + 1
	local lines = {}
	if won > 0 then
		local chest = chestFor(dungeon, math.max(1, math.floor(won * old / floors + 0.5)), full)
		lines = Bosses.GrantRewards(profile, chest, dungeon.Stage)
		Quests.Record(profile, "Strike", 1, now)
		Quests.Record(profile, "Dungeon", 1, now)
	end
	local daily = false
	Activities.Of(profile, now) -- a new day resets the daily bonuses
	if full and not row(profile).Daily[dungeon.Id] then
		row(profile).Daily[dungeon.Id] = true
		daily = true
		ClassMastery.Add(profile, profile.Season.ClassId, require(script.Parent.Config.ClassMastery).XP.Dungeon)
		table.insert(lines, "Daily bonus:")
		for _, line in ipairs(Bosses.GrantRewards(profile, Activities.DailyBonusRewards(dungeon), dungeon.Stage)) do
			table.insert(lines, line)
		end
	end
	return lines, daily
end

function Activities.StartExpedition(profile, id, now)
	local def = expeditionOf(id)
	if not def then
		return false, "BadArgs"
	end
	if expedition(profile) then
		return false, "Busy"
	end
	profile.Season.Expedition = { Id = id, EndsAt = (now or os.time()) + def.Seconds }
	return true
end

function Activities.CollectExpedition(profile, now)
	local e = expedition(profile)
	if not e then
		return false, "None"
	end
	if (now or os.time()) < e.EndsAt then
		return false, "NotReady"
	end
	local def = expeditionOf(e.Id)
	profile.Season.Expedition = nil
	Quests.Record(profile, "Dungeon", 1, now)
	local frontier = profile.Season.HighestStage
	return true, Bosses.GrantRewards(profile, Activities.ExpeditionRewards(def, frontier), frontier)
end

return Activities
