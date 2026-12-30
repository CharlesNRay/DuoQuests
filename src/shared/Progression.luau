--[[
	Progression (ModuleScript)
	Location: ReplicatedStorage > Shared > Progression

	XP, levels and stage-clear rewards. Pure functions on a profile table.
	The server calls ApplyClear exactly once per won fight.

	Season.HighestStage is the FRONTIER: the furthest stage the player has
	unlocked (it starts at 1). Clearing the frontier stage pays full rewards and
	moves it up by one. Replaying an older stage pays Economy.ReplayFactor of the
	rewards, so pushing forward is always the best thing to do.

	The first clear of each boss stage grants a free skill pick, guarded by the
	Season.StageRewardsClaimed ledger so it can never be paid twice.

	  Progression.XPToNext(level)
	  Progression.AddXP(season, amount)            -> levels gained
	  Progression.ClearRewards(stage, isFrontier, bonuses)  -> { Gold, XP, Shards }
	      bonuses is optional { GoldGain, XPGain } (fractions from passives);
	      shards are not affected
	  Progression.ApplyClear(profile, stage, rand?) -> summary table (rand() in [0,1) is for tests)
]]

local Economy = require(script.Parent.Config.Economy)
local Stages = require(script.Parent.Stages)
local Passives = require(script.Parent.Passives)
local Pets = require(script.Parent.Pets)
local PetGear = require(script.Parent.PetGear)
local Runes = require(script.Parent.Runes)
local Tutorial = require(script.Parent.Tutorial)
local PetsConfig = require(script.Parent.Config.Pets)
local Gear = require(script.Parent.Gear)
local GearConfig = require(script.Parent.Config.Gear)
local Consumables = require(script.Parent.Consumables)
local Quests = require(script.Parent.Quests)
local Passes = require(script.Parent.Passes)
local Talents = require(script.Parent.Talents)
local Tides = require(script.Parent.Tides)
local ClassMastery = require(script.Parent.ClassMastery)

local Progression = {}

-- Config/Economy.LevelPace: how much more (or less) a level costs, by level band
function Progression.LevelPace(level)
	local points = Economy.LevelPace
	if not points or #points == 0 then
		return 1
	end
	if level <= points[1].Level then
		return points[1].Mult
	end
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		if level <= b.Level then
			return a.Mult + (b.Mult - a.Mult) * (level - a.Level) / (b.Level - a.Level)
		end
	end
	return points[#points].Mult
end

function Progression.XPToNext(level)
	local need = (Economy.XPBase + Economy.XPCurve * level ^ Economy.XPPower) * (Economy.XPNumber or 1) * Progression.LevelPace(level)
	local early = Economy.EarlyGame
	if early and early.LevelCost then
		-- the first levels are cheaper, fading back to the full cost a few levels later
		local fade = math.clamp((early.LastCheapLevel + early.LevelFade - level) / early.LevelFade, 0, 1)
		need *= 1 - (1 - early.LevelCost) * fade
	end
	return math.max(1, math.floor(need))
end

-- XP for the next Paragon level (a little more each level)
function Progression.ParagonXPToNext(paragonLevel)
	local c = Economy.Paragon
	return math.floor(Progression.XPToNext(c.OpenLevel or Economy.MaxLevel) * c.XPFactor * (1 + (c.XPGrowth or 0.03) * paragonLevel))
end

function Progression.AddXP(season, amount)
	local gained = 0
	-- from the Paragon level (90) the same XP also fills the Paragon bar; past the cap it is the only bar
	if season.Level >= (Economy.Paragon.OpenLevel or Economy.MaxLevel) then
		season.Paragon = season.Paragon or { Level = 0, XP = 0 }
		local para = season.Paragon
		local max = Economy.Paragon.Max or math.huge
		if para.Level < max then
			para.XP += amount
			while para.Level < max and para.XP >= Progression.ParagonXPToNext(para.Level) do
				para.XP -= Progression.ParagonXPToNext(para.Level)
				para.Level += 1
			end
			if para.Level >= max then
				para.XP = 0
			end
		end
	end
	if season.Level >= Economy.MaxLevel then
		season.XP = 0
		return 0
	end
	season.XP += amount
	while season.Level < Economy.MaxLevel and season.XP >= Progression.XPToNext(season.Level) do
		season.XP -= Progression.XPToNext(season.Level)
		season.Level += 1
		local Weapon = require(script.Parent.Weapon) -- 2026-12-30: every level up brings Weapon Ore (Config/Weapon Ore.LevelUp)
		Weapon.GrantOre(season, Weapon.OreForLevel(season.Level))
		gained += 1
	end
	if season.Level >= Economy.MaxLevel then
		season.XP = 0
	end
	return gained
end

-- Gold per clear before bonuses: Base * Growth^stage + PerStage * stage, growing at LateGrowth past SlowFrom
function Progression.GoldCurve(stage)
	local c = Economy.GoldCurve
	local early = math.min(stage, c.SlowFrom or stage)
	local flatFrom = math.max(early, c.FlatFrom or math.huge)
	local late = math.min(stage, flatFrom) - early
	local gold = c.Base * c.Growth ^ early * (c.LateGrowth or c.Growth) ^ late
	-- past FlatFrom it grows in a straight line, FlatRate of the FlatFrom value a stage (long-term numbers stay readable)
	if stage > flatFrom then
		gold *= 1 + (c.FlatRate or 0) * (stage - flatFrom)
	end
	return gold + c.PerStage * stage
end

function Progression.ClearRewards(stage, isFrontier, bonuses)
	local goldFactor = 1 + (if bonuses then bonuses.GoldGain or 0 else 0)
	local xpFactor = 1 + (if bonuses then bonuses.XPGain or 0 else 0)
	local replay = if isFrontier then 1 else Economy.ReplayFactor
	-- the opening (up to the first boss) pays extra, fading to normal over a few stages
	local early = Economy.EarlyGame
	local fade = if early then math.clamp((early.LastFullStage + early.FadeStages - stage) / early.FadeStages, 0, 1) else 0
	xpFactor *= 1 + ((early and early.XP or 1) - 1) * fade
	local pay = Economy.FightPay or 1 -- fights last longer since 2026-11-25: each win pays more
	local factor = Economy.RewardScale * replay * pay -- gold and XP
	goldFactor *= pay
	local shards = (Economy.ShardsPerClear + stage // Economy.ShardStageStep) * pay
	if Stages.IsBoss(stage) then
		shards += Economy.BossShardBonus
	end
	return {
		Gold = math.max(1, math.floor(Progression.GoldCurve(stage) * replay * goldFactor)),
		XP = math.max(1, math.floor((Economy.XPRewardBase + Economy.XPRewardPerStage * stage) * factor * xpFactor * (Economy.XPScale or 1) * (Economy.XPNumber or 1))),
		Shards = math.max(1, math.floor(shards * replay)), -- shards ignore RewardScale: unlock costs are tuned for them
	}
end

function Progression.ApplyClear(profile, stage, rand)
	local season = profile.Season
	local isFrontier = stage >= season.HighestStage
	local classId = season.ClassId
	local bonuses = Passives.Rewards(classId, season.PassiveLoadouts[classId], season.PassiveSlotLevels[classId])
	local boost = Consumables.Rewards(profile, os.time())
	local guildBuffs = profile.Permanent and profile.Permanent.GuildBuffs or {} -- from the guild's upgrades
	local perks = Passes.Perks(profile)
	local fortune = Talents.Rewards(profile) -- the Fortune Mastery talent
	local tide = Tides.Rewards(stage, os.time()) -- season mechanic Tides: a rising zone pays more
	bonuses = { GoldGain = (bonuses.GoldGain or 0) + boost.GoldGain + (guildBuffs.GoldGain or 0) + perks.GoldGain + fortune.GoldGain + tide.GoldGain, XPGain = (bonuses.XPGain or 0) + boost.XPGain + (guildBuffs.XPGain or 0) + perks.XPGain + fortune.XPGain + tide.XPGain, ItemRarity = bonuses.ItemRarity }
	local rewards = Progression.ClearRewards(stage, isFrontier, bonuses)

	season.Currencies.Gold += rewards.Gold
	season.Currencies.Shards += rewards.Shards
	-- Wishstones: a frontier clear pays, boss stages pay extra, every few replays pay one
	local wishstones = 0
	if isFrontier then
		wishstones = Economy.WishstonesFrontier + (if Stages.IsBoss(stage) then Economy.WishstonesBoss else 0)
	else
		season.ReplayClears = (season.ReplayClears or 0) + 1
		if season.ReplayClears % Economy.WishstonesReplayEvery == 0 then
			wishstones = 1
		end
	end
	season.Currencies.Wishstones = (season.Currencies.Wishstones or 0) + wishstones
	local levelsGained = Progression.AddXP(season, rewards.XP)

	local skillPicks, skillTomes = 0, 0 -- (skill picks retired 2026-12-28: boss clears unlock skills, SkillUnlocks)
	-- string keys: a DataStore cannot hold a table keyed by stage numbers with gaps (10, 20, ...)
	if Stages.IsBoss(stage) and not season.StageRewardsClaimed[tostring(stage)] then
		season.StageRewardsClaimed[tostring(stage)] = true
		-- 2026-12-16: a stage boss's first clear also gives Skill Tomes (one level for any skill below your level)
		skillTomes = require(script.Parent.SkillProgress).GrantTomes(season, require(script.Parent.Config.SkillProgress).Tomes.Boss)
	end

	-- 2026-12-30: each new frontier stage gives Weapon Ore for the account weapon, a stage boss more (Config/Weapon Ore)
	local Weapon = require(script.Parent.Weapon)
	local weaponOre = 0
	if stage >= season.HighestStage then
		weaponOre = Weapon.GrantOre(season, Weapon.OreForStage(stage, Stages.IsBoss(stage)))
	end

	-- class mastery (kept every season): new frontier stages and first boss kills of the season
	local masteryGained = ClassMastery.OnClear(profile, isFrontier, Stages.IsBoss(stage))

	-- quests and the season pass count every won fight
	Quests.Record(profile, "Clear", 1)
	if isFrontier then
		Quests.Record(profile, "Frontier", 1)
	end
	if Stages.IsBoss(stage) then
		Quests.Record(profile, "Boss", 1)
	end

	local petsGained = Pets.GrantForClear(profile, stage)
	-- drops lean toward item types that have gone longest without an upgrade (Config/Gear SlotLean)
	local dropped = Gear.RollDrop(stage, isFrontier, bonuses.ItemRarity, rand or math.random, Gear.SlotWeights(season.SlotDry))
	local equipped = (season.Equipment and season.Equipment.Equipped) or {}
	local dropStage, pity = stage, false
	local upgraded = dropped ~= nil and Gear.IsUpgrade(equipped, { Slot = dropped.Slot, Rarity = dropped.Rarity, Power = stage, Roll = dropped.Roll })
	if dropped then
		Gear.NoteSlotDrop(season, dropped.Slot, upgraded)
	end
	if upgraded then
		season.GearDry = 0
	else
		-- bad-luck protection (Config/Gear Pity): a long dry spell with gear below par brings a par item
		season.GearDry = (season.GearDry or 0) + 1
		if season.GearDry >= GearConfig.Pity.After then
			local best = math.max(stage, season.HighestStage - 1)
			local lucky = Gear.PityDrop(equipped, best)
			if lucky then
				dropped, dropStage, pity = lucky, best, true
				season.SlotDry = season.SlotDry or {}
				season.SlotDry[lucky.Slot] = 0 -- the pity item is an upgrade for its type
			end
			season.GearDry = 0
		end
	end
	local item, itemSoldFor
	if dropped then
		item, itemSoldFor = Gear.Grant(profile, dropStage, dropped)
		if item and not itemSoldFor then
			Gear.WearIfEmpty(profile, item) -- an empty slot takes the drop at once
		end
	end

	if item or itemSoldFor then
		Quests.Record(profile, "Gear", 1)
	end

	-- runes: every frontier boss drops one, other frontier wins sometimes (Config/Runes Drop)
	local runeStat, runeTier = Runes.RollDrop(stage, isFrontier, Stages.IsBoss(stage), rand or math.random)
	local runeDrop = nil
	if runeStat then
		Runes.Grant(profile, runeStat, runeTier, 1)
		runeDrop = Runes.Label({ Stat = runeStat, Tier = runeTier })
	end
	for _ = 1, tide.RuneRolls do -- a rising zone rolls again (the shown drop is the first one)
		local extraStat, extraTier = Runes.RollDrop(stage, isFrontier, false, rand or math.random)
		if extraStat then
			Runes.Grant(profile, extraStat, extraTier, 1)
			runeDrop = runeDrop or Runes.Label({ Stat = extraStat, Tier = extraTier })
		end
	end

	local consumableId = Consumables.RollDrop(Stages.IsBoss(stage), rand or math.random)
	if consumableId then
		Consumables.Grant(profile, consumableId, 1)
	end

	-- bosses sometimes drop a piece of pet gear
	local petGearDrop = nil
	if Stages.IsBoss(stage) then
		local gotGear, piece = PetGear.BossDrop(profile, rand)
		if gotGear then
			petGearDrop = piece
		end
	end

	-- the active pet levels up from fighting too
	local petId = Pets.Active(profile)
	local petLevelsGained = 0
	if petId then
		local okPet, gained = Pets.AddXP(profile, petId, math.floor((rewards.XP or 0) * (PetsConfig.PetXPShare or 1)))
		petLevelsGained = if okPet then gained else 0
	end

	if isFrontier then
		-- a character switched into a party far ahead of it (Party.SwitchCharacter) jumps there with its first win: the
		-- stages it never cleared leave no map rewards (2026-12-08: one win at stage 100 paid ~100 stages of them, wishes
		-- included, again for every new character)
		if stage > season.HighestStage then
			season.StageClaims = season.StageClaims or {}
			for skipped = season.HighestStage, stage - 1 do
				season.StageClaims[tostring(skipped)] = true
			end
		end
		season.HighestStage = stage + 1
	end
	-- 2026-12-28: skills unlock with the frontier (stage bosses, the path's pace)
	local newSkills = require(script.Parent.SkillUnlocks).Sync(profile)
	local tutorialReward = Tutorial.PayIfSkipped(profile) -- a skipped tutorial still pays when the first boss falls
	Weapon.Sync(profile) -- a level up raises the account weapon's level this hero uses

	return {
		Stage = stage,
		FrontierClear = isFrontier,
		Gold = rewards.Gold,
		XP = rewards.XP,
		Shards = rewards.Shards,
		Wishstones = wishstones,
		SkillPicks = skillPicks,
		NewSkills = if #newSkills > 0 then newSkills else nil,
		SkillTomes = if skillTomes > 0 then skillTomes else nil,
		WeaponOre = if weaponOre > 0 then weaponOre else nil,
		PetsGained = petsGained,
		Item = item,
		ItemSoldFor = itemSoldFor,
		LuckyFind = pity or nil,
		Consumable = consumableId,
		PetGearDrop = petGearDrop,
		Rune = runeDrop,
		TutorialReward = tutorialReward,
		MasteryUp = if masteryGained > 0 then { Class = classId, Level = ClassMastery.Of(profile, classId).Level } else nil,
		PetLevelsGained = petLevelsGained,
		LevelsGained = levelsGained,
		Level = season.Level,
	}
end

return Progression
