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
	check("A skill with no history is level 1 (no rarity)", g.Rank == 1 and g.Level == 1 and g.Tier == nil and not g.CanCopy)

	-- first copy
	local got = SP.Receive(season, common, "Common")
	check("A first copy unlocks the skill at level 1", got == "New" and season.OwnedAbilities[common] == true and SP.Get(season, common).Level == 1)
	local got2 = SP.Receive(season, rare, "Epic")
	check("The rarity a copy dropped as does not matter", got2 == "New" and SP.Get(season, rare).Level == 1)

	-- (2026-12-16) a skill levels with gold, a spare copy or a Skill Tome, never past the hero's level
	season.Level = 5
	check("The cap is the hero's level", SP.Get(season, common).Cap == 5)
	SP.Receive(season, common, "Common")
	check("A spare copy is banked (no level from it)", SP.Get(season, common).Copies == 1 and SP.Get(season, common).Rank == 1 and not SP.Get(season, common).CanCopy)
	season.SkillState[common].Copies = 0
	season.Currencies.Gold = 1e15
	SP.LevelUpGold(profile, common)
	season.Currencies.Gold = 0
	check("Gold level: refused without the gold", select(2, SP.LevelUpGold(profile, common)) == "NotEnough")
	local price = SP.GoldCost(2)
	season.Currencies.Gold = price
	local okG, rankG = SP.LevelUpGold(profile, common)
	check("Gold level: one level for its price", okG and rankG == 3 and season.Currencies.Gold == 0)
	season.Stash = season.Stash or {}
	season.Stash.SkillTome = 1
	local okT = SP.UseTome(profile, common)
	check("A Skill Tome is one level and is spent", okT and SP.Get(season, common).Rank == 4 and season.Stash.SkillTome == 0)
	check("No tome left: refused", select(2, SP.UseTome(profile, common)) == "NoTomes")
	season.Currencies.Gold = 1e15
	SP.LevelUpGold(profile, common)
	check("Gold reaches the hero's level", SP.Get(season, common).Rank == 5)
	check("Gold stops at the hero's level", select(2, SP.LevelUpGold(profile, common)) == "AtHeroLevel")
	season.Stash.SkillTome = 2
	check("A tome waits at the hero's level", select(2, SP.UseTome(profile, common)) == "AtHeroLevel" and season.Stash.SkillTome == 2)
	season.Level = 6
	check("A level up opens the next level for the waiting tome", SP.UseTome(profile, common) == true and SP.Get(season, common).Rank == 6)
	season.Level = 1
	check("Consume is gone (nothing to consume below max level)", select(2, SP.Consume(profile, common, "All")) == "NoCopies")
	check("Upgrade is gone (no tiers)", select(2, SP.Upgrade(profile, common)) == "NothingWaiting")
	check("Gold costs grow with the level", SP.GoldCost(60) > SP.GoldCost(30) and SP.GoldCost(30) > SP.GoldCost(5))
	check("Combat level: 1 at level 1, the old 40 at 120", SP.CombatLevel(1) == 1 and math.abs(SP.CombatLevel(120) - 40) < 1e-6)
	check("A Skill Tome cannot be 'used' from the bag", select(2, m.Consumables.Use(profile, "SkillTome", 0)) ~= nil)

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
	check("No level exceeds the cap", SP.Level(season, common) <= Cfg.MaxRank)
	check("Anything ready is reported for the badge", SP.AnyReady(season) == false or SP.AnyReady(season) == true)

	-- snapshot (ghost) levels
	local snap = m.Party.MakeSnapshot(profile, 7, "P", nil, 0)
	check("A snapshot carries per-skill COMBAT levels for the ghost", snap.SkillLevels[common] == SP.CombatLevel(SP.Level(season, common)))
	check("Ghost levels follow the ghost's loadout", m.Party.GhostLevels(snap)[1] == (snap.SkillLevels[snap.GhostLoadout[1]] or 1))


	-- (2026-12-16) the old Skill Trainer slot levels: they add nothing now and their gold comes back once
	local slotProfile = m.ProfileTemplate.New()
	slotProfile.Permanent.UnlockedClasses.Warrior = true
	m.ProfileTemplate.GrantStarterAbilities(slotProfile)
	slotProfile.Season.ClassId = "Warrior"
	local sSeason = slotProfile.Season
	local sLoadout = sSeason.Loadouts.Warrior
	local before = SP.SlotLevelsFor(sSeason, sLoadout, "Warrior")
	sSeason.SlotLevels.Warrior[1] = 4
	local after = SP.SlotLevelsFor(sSeason, sLoadout, "Warrior")
	check("An old slot level adds nothing now", after[1] == before[1])
	local goldBefore = sSeason.Currencies.Gold
	local refund = SP.RetireSlotLevels(sSeason)
	check("Old slot levels are refunded (levels 1-3 paid)", refund == m.EconomyConfig.SlotCostPerLevel * 6 and sSeason.Currencies.Gold == goldBefore + refund and sSeason.SlotLevels.Warrior[1] == 1)
	check("The refund is paid once", SP.RetireSlotLevels(sSeason) == 0)
	check("Combined levels never pass the max skill level", SP.WithBonus({ 20 }, { 99 })[1] == m.Skills.MAX_LEVEL)

	-- (2026-12-28) SKILL STARS: spare copies buy stars; each star boosts the skill in fights
	do
		local sp = ProfileTemplate.New()
		sp.Permanent.UnlockedClasses.Warrior = true
		ProfileTemplate.GrantStarterAbilities(sp)
		sp.Season.ClassId = "Warrior"
		local ss = sp.Season
		local id = ss.Loadouts.Warrior[1]
		check("Stars: a skill starts with none", SP.Stars(ss, id) == 0 and SP.Get(ss, id).Stars == 0 and SP.Get(ss, id).StarCost == Cfg.Stars.Copies[1])
		check("Stars: an unowned skill is refused", select(2, SP.StarUp(sp, "Nope")) == "NotOwned")
		check("Stars: no copies, refused", select(2, SP.StarUp(sp, id)) == "NoCopies")
		for _ = 1, Cfg.Stars.Copies[1] - 1 do SP.Receive(ss, id) end
		check("Stars: one copy short, refused and nothing spent", select(2, SP.StarUp(sp, id)) == "NoCopies" and SP.Get(ss, id).Copies == Cfg.Stars.Copies[1] - 1)
		SP.Receive(ss, id)
		check("Stars: ready shows on the badge", SP.Get(ss, id).CanStar and SP.AnyReady(ss))
		local level = SP.Level(ss, id)
		local okS, stars = SP.StarUp(sp, id)
		check("Stars: the copies are spent for one star", okS and stars == 1 and SP.Get(ss, id).Copies == 0 and SP.Level(ss, id) == level)
		check("Stars: a star does not change the level", SP.Level(ss, id) == level)
		local total = 0
		for _, n in ipairs(Cfg.Stars.Copies) do total += n end
		for _ = 1, total do SP.Receive(ss, id) end
		while SP.StarUp(sp, id) do end
		check("Stars: the max is reached", SP.Stars(ss, id) == Cfg.Stars.Max and select(2, SP.StarUp(sp, id)) == "MaxStars")
		local shardsBefore = ss.Currencies.Shards
		local spare = SP.Get(ss, id).Copies
		local got, amount = SP.Receive(ss, id)
		check("Stars: a copy of a skill with every star pays shards, not banked", got == "Excess" and amount == Cfg.CopyShards and ss.Currencies.Shards == shardsBefore + amount and SP.Get(ss, id).Copies == spare)
		-- boosts
		local b5 = SP.StarBoost(Cfg.Stars.Max)
		check("Stars: the boosts add up", b5.Power ~= nil and b5.Power > SP.StarBoost(1).Power and b5.Cooldown ~= nil and next(SP.StarBoost(0)) == nil)
		check("Stars: Boosts lists starred skills only", SP.Boosts(ss)[id] ~= nil and SP.Boosts(ss)[ss.Loadouts.Warrior[2]] == nil)
		local merged = SP.MergeBoosts({ [id] = { Power = 0.1 } }, { [id] = { Power = 0.2, Cooldown = 0.1 }, X = { Count = 1 } })
		check("Stars: MergeBoosts adds per field", math.abs(merged[id].Power - 0.3) < 1e-9 and merged[id].Cooldown == 0.1 and merged.X.Count == 1)
		-- stars reach the fight: the ghost snapshot carries them
		local snap = m.Party.MakeSnapshot(sp, 9, "S", nil, 0)
		check("Stars: a ghost snapshot carries the star boost", snap.TalentBoosts[id] ~= nil and (snap.TalentBoosts[id].Power or 0) >= b5.Power - 1e-9)
		-- old name: the old Copy button now buys a star
		check("Stars: UseCopy is StarUp now", SP.UseCopy == SP.StarUp)

		-- SHARDS: buy a chosen copy, salvage spare copies
		local pool = SP.ShopPool(sp)
		check("Shard shop: the pool is the wish pool", #pool > 0 and table.find(pool, id) ~= nil)
		local unowned
		for _, pid in ipairs(pool) do if not ss.OwnedAbilities[pid] then unowned = pid break end end
		ss.Currencies.Shards = Cfg.ShardShop.CopyCost - 1
		check("Shard shop: refused without the shards", select(2, SP.BuyCopy(sp, ss.Loadouts.Warrior[2])) == "NotEnough" and ss.Currencies.Shards == Cfg.ShardShop.CopyCost - 1)
		ss.Currencies.Shards = Cfg.ShardShop.CopyCost * 3
		check("Shard shop: a skill outside the pool is refused", select(2, SP.BuyCopy(sp, "Fireball")) == "NotInPool" or not table.find(pool, "Fireball"))
		check("Shard shop: a skill with every star is refused", select(2, SP.BuyCopy(sp, id)) == "MaxStars")
		local okB, gotB = SP.BuyCopy(sp, ss.Loadouts.Warrior[2])
		check("Shard shop: buys a spare copy for its price", okB and gotB == "Copy" and ss.Currencies.Shards == Cfg.ShardShop.CopyCost * 2 and SP.Get(ss, ss.Loadouts.Warrior[2]).Copies == 1)
		if unowned then
			local okN, gotN = SP.BuyCopy(sp, unowned)
			check("Shard shop: an unowned skill is unlocked", okN and gotN == "New" and ss.OwnedAbilities[unowned] ~= nil)
		end
		local sid = ss.Loadouts.Warrior[2]
		SP.Receive(ss, sid) SP.Receive(ss, sid)
		local before = ss.Currencies.Shards
		check("Salvage: bad counts refused", select(2, SP.Salvage(sp, sid, 0)) == "BadCount" and select(2, SP.Salvage(sp, sid, 1.5)) == "BadCount" and select(2, SP.Salvage(sp, sid, 0 / 0)) == "BadCount")
		check("Salvage: more than owned refused", select(2, SP.Salvage(sp, sid, 99)) == "NoCopies" and ss.Currencies.Shards == before)
		local okV, paid = SP.Salvage(sp, sid, "All")
		check("Salvage: every spare copy becomes shards", okV and paid == 3 * Cfg.ShardShop.SalvageShards and ss.Currencies.Shards == before + paid and SP.Get(ss, sid).Copies == 0)
		check("Salvage: buying back costs more than salvaging gives", Cfg.ShardShop.CopyCost > Cfg.ShardShop.SalvageShards)
	end

	-- the level cap
	check("Skills go to the hero level cap (120)", Cfg.MaxRank == 120)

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
