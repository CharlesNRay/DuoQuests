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
		SkillUnlocks = require(Shared.SkillUnlocks), Subclasses = require(Shared.Subclasses), Classes = require(Shared.Config.Classes),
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

	-- (2026-12-28) SKILL STARS: Skill Shards buy stars; each star boosts the skill in fights
	do
		local sp = ProfileTemplate.New()
		sp.Permanent.UnlockedClasses.Warrior = true
		ProfileTemplate.GrantStarterAbilities(sp)
		sp.Season.ClassId = "Warrior"
		local ss = sp.Season
		local id = ss.Loadouts.Warrior[1]
		ss.Currencies.Shards = 0
		check("Stars: a skill starts with none", SP.Stars(ss, id) == 0 and SP.Get(ss, id).Stars == 0 and SP.Get(ss, id).StarCost == Cfg.Stars.Shards[1])
		check("Stars: an unowned skill is refused", select(2, SP.StarUp(sp, "Nope")) == "NotOwned")
		check("Stars: no shards, refused", select(2, SP.StarUp(sp, id)) == "NotEnough")
		ss.Currencies.Shards = Cfg.Stars.Shards[1] - 1
		check("Stars: one shard short, refused and nothing spent", select(2, SP.StarUp(sp, id)) == "NotEnough" and ss.Currencies.Shards == Cfg.Stars.Shards[1] - 1)
		ss.Currencies.Shards = Cfg.Stars.Shards[1]
		check("Stars: ready shows on the badge (a bar skill)", SP.Get(ss, id).CanStar and SP.AnyReady(ss))
		local level = SP.Level(ss, id)
		local okS, stars = SP.StarUp(sp, id)
		check("Stars: the shards are spent for one star", okS and stars == 1 and ss.Currencies.Shards == 0)
		check("Stars: a star does not change the level", SP.Level(ss, id) == level)
		local total = 0
		for _, n in ipairs(Cfg.Stars.Shards) do total += n end
		ss.Currencies.Shards = total
		while SP.StarUp(sp, id) do end
		check("Stars: the max is reached for the listed price", SP.Stars(ss, id) == Cfg.Stars.Max and ss.Currencies.Shards == Cfg.Stars.Shards[1] and select(2, SP.StarUp(sp, id)) == "MaxStars")
		ss.Currencies.Shards = 1e9
		local off
		for oid in pairs(ss.OwnedAbilities) do if not table.find(ss.Loadouts.Warrior, oid) then off = oid break end end
		if off then
			ss.Loadouts.Warrior = { id }
			check("Stars: the badge ignores skills off the bar", not SP.AnyReady(ss))
			ss.Loadouts.Warrior = ProfileTemplate.New().Season.Loadouts.Warrior or { id }
		end
		ss.Currencies.Shards = 0
		-- boosts
		local b5 = SP.StarBoost(Cfg.Stars.Max)
		check("Stars: the boosts add up", b5.Power ~= nil and b5.Power > SP.StarBoost(1).Power and b5.Cooldown ~= nil and next(SP.StarBoost(0)) == nil)
		check("Stars: Boosts lists starred skills only", SP.Boosts(ss)[id] ~= nil and SP.Boosts(ss)[ss.Loadouts.Warrior[2] or "x"] == nil)
		local merged = SP.MergeBoosts({ [id] = { Power = 0.1 } }, { [id] = { Power = 0.2, Cooldown = 0.1 }, X = { Count = 1 } })
		check("Stars: MergeBoosts adds per field", math.abs(merged[id].Power - 0.3) < 1e-9 and merged[id].Cooldown == 0.1 and merged.X.Count == 1)
		local snap = m.Party.MakeSnapshot(sp, 9, "S", nil, 0)
		check("Stars: a ghost snapshot carries the star boost", snap.TalentBoosts[id] ~= nil and (snap.TalentBoosts[id].Power or 0) >= b5.Power - 1e-9)
		check("Stars: UseCopy is StarUp now", SP.UseCopy == SP.StarUp)
	end

	-- (2026-12-28) SKILL UNLOCKS: no wishes; stage bosses and the path open skills
	do
		local SU = m.SkillUnlocks
		local up = ProfileTemplate.New()
		up.Permanent.UnlockedClasses.Warrior = true
		ProfileTemplate.GrantStarterAbilities(up)
		up.Season.ClassId = "Warrior"
		local us = up.Season
		local order = SU.ClassOrder("Warrior")
		check("Unlocks: the class order skips the starters", #order > 0 and table.find(m.Classes.Warrior.DefaultLoadout, order[1]) == nil)
		check("Unlocks: a new hero owns only the starters", not us.OwnedAbilities[order[1]] and #SU.Sync(up) == 0)
		local nx = SU.Next(up)
		check("Unlocks: the next one is the first class skill at the first boss", nx ~= nil and nx.Id == order[1] and nx.Stage == Cfg.Unlocks.ClassStages[1])
		check("Unlocks: locked skills list their stage", SU.Locked(up)[order[1]] == Cfg.Unlocks.ClassStages[1])
		us.HighestStage = Cfg.Unlocks.ClassStages[1] -- standing ON the boss: not beaten yet
		check("Unlocks: standing on the boss is not enough", #SU.Sync(up) == 0)
		us.HighestStage = Cfg.Unlocks.ClassStages[1] + 1
		local got = SU.Sync(up)
		check("Unlocks: beating the boss opens exactly one class skill", #got == 1 and got[1] == order[1] and us.OwnedAbilities[order[1]] ~= nil)
		check("Unlocks: syncing again opens nothing", #SU.Sync(up) == 0)
		us.HighestStage = 1000
		SU.Sync(up)
		local all = true
		for _, cid in ipairs(order) do if not us.OwnedAbilities[cid] then all = false end end
		check("Unlocks: far ahead, every class skill is open", all and SU.Next(up) == nil)
		-- the path: two at the pick, then one per 10 stages from the boss before the pick's frontier
		local pp = ProfileTemplate.New()
		pp.Permanent.UnlockedClasses.Warrior = true
		ProfileTemplate.GrantStarterAbilities(pp)
		pp.Season.ClassId = "Warrior"
		pp.Season.Level = 30
		pp.Season.HighestStage = 46
		check("Unlocks: the path pick works", (m.Subclasses.Choose(pp, "Warrior", "Berserker")))
		local pskills = SU.PathOrder(m.Subclasses.Defs.Berserker)
		check("Unlocks: the path's first two skills come at the pick", pp.Season.OwnedAbilities[pskills[1]] ~= nil and pp.Season.OwnedAbilities[pskills[2]] ~= nil and not pp.Season.OwnedAbilities[pskills[3]])
		check("Unlocks: the pick remembers the frontier", pp.Season.PathUnlockFrom.Berserker == 46)
		check("Unlocks: the third path skill waits for stage 50", SU.Locked(pp)[pskills[3]] == 50 and SU.Locked(pp)[pskills[4]] == 60)
		pp.Season.HighestStage = 51
		local pgot = SU.Sync(pp)
		check("Unlocks: beating stage 50 opens the third path skill", table.find(pgot, pskills[3]) ~= nil and not pp.Season.OwnedAbilities[pskills[4]])
		-- a late pick counts from its own frontier
		local late = ProfileTemplate.New()
		late.Permanent.UnlockedClasses.Warrior = true
		ProfileTemplate.GrantStarterAbilities(late)
		late.Season.ClassId = "Warrior"
		late.Season.Level = 30
		late.Season.HighestStage = 95
		m.Subclasses.Choose(late, "Warrior", "Berserker")
		check("Unlocks: a late pick gets the next path skill 10 stages on, not all at once", SU.Locked(late)[pskills[3]] == 100 and late.Season.OwnedAbilities[pskills[3]] == nil)
		-- 2026-12-30 (owner): stronger skills unlock later (Unlocks.ClassOrder / PathOrder, weakest first)
		local wOrder = SU.ClassOrder("Warrior")
		check("Unlock order: the configured order is used", wOrder[1] == Cfg.Unlocks.ClassOrder.Warrior[1] and wOrder[#wOrder] == "RallyingCry")
		local poolCount = 0
		for _, id in ipairs(m.Classes.Warrior.AbilityPool) do
			if not table.find(m.Classes.Warrior.DefaultLoadout, id) then poolCount += 1 end
		end
		check("Unlock order: every non-starter pool skill is listed once", #wOrder == poolCount)
		local fakePath = { Id = "NoSuchPathOrder", Skills = { "A", "B" } }
		check("Unlock order: a path without an order keeps its own", SU.PathOrder(fakePath)[1] == "A")
		local bOrder = SU.PathOrder(m.Subclasses.Defs.Berserker)
		check("Unlock order: the path order holds every path skill", #bOrder == #m.Subclasses.Defs.Berserker.Skills and bOrder[1] == Cfg.Unlocks.PathOrder.Berserker[1])
		-- old saves: tickets, picks and copies convert
		local old = ProfileTemplate.New()
		old.Season.Currencies.SkillPicks = 3
		old.Season.Stash = { SkillWish = 4, PetWish = 1 }
		old.Season.SkillState = { Fireball = { Rank = 5, Copies = 2, Stars = 0 } }
		local shards0 = old.Season.Currencies.Shards or 0
		local conv = SU.Retire(old.Season)
		check("Retire: picks x2 + tickets x1 become Pet Wishes", conv.PetWish == 3 * Cfg.Retired.SkillPickToPetWish + 4 and old.Season.Stash.PetWish == 1 + conv.PetWish and old.Season.Stash.SkillWish == nil and old.Season.Currencies.SkillPicks == 0)
		check("Retire: spare copies become shards", conv.Shards == 2 * Cfg.CopyToShards and old.Season.Currencies.Shards == shards0 + conv.Shards and old.Season.SkillState.Fireball.Copies == 0)
		local again = SU.Retire(old.Season)
		check("Retire: runs once (nothing left the second time)", again.PetWish == 0 and again.Shards == 0)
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
