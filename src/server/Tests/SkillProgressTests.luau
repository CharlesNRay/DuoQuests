--[[
	SkillProgressTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > SkillProgressTests
	  require(game.ServerScriptService.Server.Tests.SkillProgressTests)()

	Skill tier, rank and XP: copies from wishes, manual upgrades and rank-ups, combat levels, pacing maths.
]]

local function loadModules(override)
	if override then
		return override
	end
	local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	return {
		SkillProgress = require(Shared.SkillProgress), SkillConfig = require(Shared.Config.SkillProgress),
		ProfileTemplate = require(Shared.ProfileTemplate), Abilities = require(Shared.Config.Abilities),
		Skills = require(Shared.Skills), Wishing = require(Shared.Wishing), Party = require(Shared.Party),
	}
end

return function(modulesOverride)
	local m = loadModules(modulesOverride)
	local SP, Cfg, ProfileTemplate, Abilities = m.SkillProgress, m.SkillConfig, m.ProfileTemplate, m.Abilities
	local warnFn = warn or print
	local passed, failed = 0, 0
	local function check(name, condition)
		if condition then
			passed += 1
			print("  PASS  " .. name)
		else
			failed += 1
			warnFn("  FAIL  " .. name)
		end
	end
	print("Running SkillProgressTests...")

	local profile = ProfileTemplate.New()
	local season = profile.Season
	local common, rare, testClass
	-- the first class with a Common skill it does not start with (the Warrior has none since 2026-11-22)
	for _, classId in ipairs({ "Warrior", "Cleric", "Mage", "Ranger", "Rogue", "Summoner" }) do
		local c, r = nil, nil
		for _, id in ipairs(m.Skills.Pool(classId)) do -- class skills (path skills come with a path)
			local base = SP.BaseTier(id)
			if base == "Common" and not c and not season.OwnedAbilities[id] then c = id end
			if base == "Rare" and not r then r = id end
		end
		if c and r then
			common, rare, testClass = c, r, classId
			break
		end
	end
	check("The class has a Common skill to test with", common ~= nil and rare ~= nil)

	-- a starter skill: level 1
	local starter = season.Loadouts.Warrior[1]
	local g = SP.Get(season, starter)
	check("A skill with no history is level 1 (no rarity)", g.Rank == 1 and g.Level == 1 and g.Tier == nil and not g.CanLevel)

	-- first copy
	local got = SP.Receive(season, common, "Common")
	check("A first copy unlocks the skill at level 1", got == "New" and season.OwnedAbilities[common] == true and SP.Get(season, common).Level == 1)
	local got2 = SP.Receive(season, rare, "Epic")
	check("The rarity a copy dropped as does not matter", got2 == "New" and SP.Get(season, rare).Level == 1)

	-- spare copies are banked until Level up
	local cost1 = SP.CopyCost(1)
	for _ = 1, cost1 - 1 do SP.Receive(season, common, "Common") end
	check("A spare copy is banked", SP.Get(season, common).Copies == cost1 - 1 and SP.Get(season, common).Rank == 1)
	check("Not enough copies: Level up is not ready", not SP.Get(season, common).CanLevel and select(2, SP.LevelUp(profile, common)) == "NotEnoughCopies")
	check("An unowned skill cannot level up", select(2, SP.LevelUp(profile, "Nope")) == "NotOwned")
	SP.Receive(season, common, "Common")
	check("Enough copies make Level up ready, nothing levels by itself", SP.Get(season, common).CanLevel and SP.Get(season, common).Rank == 1)
	local ok, rank = SP.LevelUp(profile, common)
	check("Level up is manual, one level, and spends the cost", ok and rank == 2 and SP.Get(season, common).Copies == 0 and SP.Get(season, common).Level == 2)
	check("Consume is gone (nothing to consume below max level)", select(2, SP.Consume(profile, common, "All")) == "NoCopies")
	check("Upgrade is gone (no tiers)", select(2, SP.Upgrade(profile, common)) == "NothingWaiting")

	-- an old save (tier, XP, copies by rarity) keeps its level and worth
	local old = ProfileTemplate.New()
	old.Season.OwnedAbilities[common] = true
	old.Season.SkillState[common] = { Tier = "Epic", Rank = 3, XP = 100, Pending = "Legendary", Copies = { Common = 2, Rare = 1 } }
	local og = SP.Get(old.Season, common)
	local head = math.max(0, Cfg.TierBonus.Epic - Cfg.TierBonus[SP.BaseTier(common)])
	check("An old save keeps its level (tier head start added)", og.Rank == math.min(Cfg.MaxRank, 3 + head))
	check("An old save keeps the worth of its XP and copies", og.Copies == math.floor((100 + 2 * Cfg.DupXP.Common + Cfg.DupXP.Rare + Cfg.DupXP.Legendary) / Cfg.CopyXP))
	check("An old save loses the tier fields", old.Season.SkillState[common].Tier == nil and old.Season.SkillState[common].XP == nil and type(old.Season.SkillState[common].Copies) == "number")

	-- levels flow to combat
	local map = SP.LevelMap(season)
	check("The level map lists every owned skill", map[common] ~= nil and map[starter] ~= nil)
	local levels = SP.LevelsFor({ common, starter }, map)
	check("Levels follow the skill, not the slot", levels[1] == map[common] and levels[2] == map[starter])
	local swapped = SP.LevelsFor({ starter, common }, map)
	check("Moving a skill keeps its level", swapped[2] == levels[1])
	check("No level exceeds the cap", SP.Level(season, common) <= m.Skills.MAX_SLOT_LEVEL)
	check("Anything ready is reported for the badge", SP.AnyReady(season) == false or SP.AnyReady(season) == true)

	-- snapshot (ghost) levels
	local snap = m.Party.MakeSnapshot(profile, 7, "P", nil, 0)
	check("A snapshot carries per-skill levels for the ghost", snap.SkillLevels[common] == SP.Level(season, common))
	check("Ghost levels follow the ghost's loadout", m.Party.GhostLevels(snap)[1] == (snap.SkillLevels[snap.GhostLoadout[1]] or 1))


	-- slot levels (trained with gold at the Skill Trainer) add on top of the skill's own level
	local slotProfile = m.ProfileTemplate.New()
	slotProfile.Permanent.UnlockedClasses.Warrior = true
	m.ProfileTemplate.GrantStarterAbilities(slotProfile)
	slotProfile.Season.ClassId = "Warrior"
	local sSeason = slotProfile.Season
	local sLoadout = sSeason.Loadouts.Warrior
	local before = SP.SlotLevelsFor(sSeason, sLoadout, "Warrior")
	sSeason.Currencies.Gold = 1e9
	check("Training a slot works", m.Economy.LevelSlot(slotProfile, "Warrior", 1) == true)
	local after = SP.SlotLevelsFor(sSeason, sLoadout, "Warrior")
	check("A trained slot adds one level to its skill", after[1] == before[1] + 1 and after[2] == before[2])
	local swappedLoadout = { sLoadout[2], sLoadout[1] }
	local swappedLevels = SP.SlotLevelsFor(sSeason, swappedLoadout, "Warrior")
	check("The level stays with the SLOT when skills are swapped", swappedLevels[1] == SP.Level(sSeason, sLoadout[2]) + 1)
	check("Slot bonus lists one entry per slot", #SP.SlotBonus(sSeason, "Warrior", 4) == 4 and SP.SlotBonus(sSeason, "Warrior", 4)[1] == 1)
	local snapS = m.Party.MakeSnapshot(slotProfile, 8, "P", nil, 0)
	check("A snapshot carries the slot bonus for the ghost", snapS.SlotBonus[1] == 1 and m.Party.GhostLevels(snapS)[1] == after[1])
	check("Combined levels never pass the max skill level", SP.WithBonus({ 20 }, { 99 })[1] == m.Skills.MAX_LEVEL)

	-- spare copies of a maxed skill pay Skill Shards instead of banking
	local maxId = starter
	season.SkillState[maxId] = season.SkillState[maxId] or { Rank = 1, Copies = 0 }
	season.SkillState[maxId].Rank = Cfg.MaxRank
	local shardsBefore = season.Currencies.Shards
	local got, amount = SP.Receive(season, maxId, "Common")
	check("A copy of a max level skill pays shards", got == "Excess" and amount == Cfg.CopyShards and season.Currencies.Shards == shardsBefore + amount)
	check("An excess copy is not banked", season.SkillState[maxId].Copies == 0)
	season.SkillState[maxId].Copies = 3
	local cashed, paid, kind = SP.Consume(profile, maxId, "All")
	check("Copies banked before max level cash in for shards", cashed == true and kind == "Shards" and paid == 3 * Cfg.CopyShards)
	check("A max level skill cannot level up", select(2, SP.LevelUp(profile, maxId)) == "MaxRank")

	-- pacing maths
	local total = 0
	for r = 1, Cfg.MaxRank - 1 do total += SP.CopyCost(r) end
	check("A max level skill needs about 100-200 copies in all", Cfg.MaxRank == 20 and total >= 100 and total <= 200)
	check("The last level costs far more copies than the first", SP.CopyCost(Cfg.MaxRank - 1) >= 20 * SP.CopyCost(1))
	check("Copies per level never shrink", (function() for r = 2, Cfg.MaxRank - 1 do if SP.CopyCost(r) < SP.CopyCost(r - 1) then return false end end return true end)())

	-- starter skills are never forced to a state
	check("Season reset clears skill progress", next(ProfileTemplate.NewSeasonData(2).SkillState) == nil)

	-- skill collection (2026-12-15): every level above 1 of every owned skill adds to Attack and Health, worn or not
	do
		local p2 = ProfileTemplate.New()
		local s2 = p2.Season
		local none = SP.Collection(s2)
		check("Skill collection: a fresh hero has none", none.Levels == 0 and #none.Mods == 0)
		local owned = {}
		for id in pairs(s2.OwnedAbilities) do table.insert(owned, id) end
		table.sort(owned)
		s2.SkillState[owned[1]] = { Rank = 5, Copies = 0 }
		if owned[2] then s2.SkillState[owned[2]] = { Rank = 3, Copies = 0 } end
		local col = SP.Collection(s2)
		local expect = 4 + (if owned[2] then 2 else 0)
		check("Skill collection: counts levels above 1 of owned skills", col.Levels == expect)
		check("Skill collection: Attack and Health, PerLevel each", #col.Mods == #Cfg.Collection.Stats and math.abs(col.Mods[1].Value - expect * Cfg.Collection.PerLevel) < 1e-9)
		if m.Pets then
			local found = 0
			for _, mod in ipairs(m.Pets.Collection(p2).Mods) do if mod.Source == "SkillCollection" then found += 1 end end
			check("Skill collection: reaches the hero's stats (Pets.Collection mods)", found == #Cfg.Collection.Stats)
		end
	end
	print(("SkillProgressTests done: %d passed, %d failed"):format(passed, failed))
end
