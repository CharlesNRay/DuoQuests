--[[
	TidesTests (ModuleScript): the season mechanic Elemental Tides (Shared/Tides, Config/Tides) and
	season 2 "Tidebreak" (Config/Seasons, picked 2026-11-28; the Studio "Start next season" cheat starts it early).
	  require(game.ServerScriptService.Server.Tests.TidesTests)()
]]

return function(modulesOverride)
	local m = modulesOverride
	if m == nil then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = {
			Tides = require(Shared.Tides), TidesConfig = require(Shared.Config.Tides), SeasonClock = require(Shared.SeasonClock),
			Seasons = require(Shared.Config.Seasons), Zones = require(Shared.Zones), ZoneConfig = require(Shared.Config.Zones),
			Stages = require(Shared.Stages), Progression = require(Shared.Progression), ProfileTemplate = require(Shared.ProfileTemplate),
			Party = require(Shared.Party), Bosses = require(Shared.Bosses), SeasonRewards = require(Shared.SeasonRewards),
			Cosmetics = require(Shared.Cosmetics), Bonds = require(Shared.Bonds),
			TideMatch = require(Shared.Combat.TideMatch), StageRunner = require(Shared.StageRunner), Simulation = require(Shared.Combat.Simulation),
		}
	end
	local Tides, Config, Clock = m.Tides, m.TidesConfig, m.SeasonClock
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

	-- the data
	local seen, count = {}, 0
	for id, def in pairs(Config.Elements) do
		check(id .. " is in the weekly order", table.find(Config.Order, id) ~= nil)
		for _, zone in ipairs(def.Zones) do
			check(("Zone %d belongs to one tide only"):format(zone), seen[zone] == nil)
			seen[zone] = id
			count += 1
		end
	end
	check("Every zone has a tide", count == #m.ZoneConfig)
	check("Zones past 200 loop round to the same tide", Tides.ZoneElement(21) == Tides.ZoneElement(1) and Tides.ZoneElement(27) == Tides.ZoneElement(7))

	-- off in season 1 (Bonds)
	Clock.ClearOverride()
	check("Season 1 does not run Tides", Tides.On(1) == false and Tides.Status(os.time()) == nil)
	check("No tide bonus when off", Tides.EnemyMult(65, os.time()) == 1 and Tides.Rewards(65, os.time()).GoldGain == 0)
	check("No monster elements when off", Tides.StageElement(65) == nil and Tides.StageEnemies(65, os.time())[1].Tide == nil)
	check("No attunement when off", Tides.AttuneOf({ Snapshot = { GhostAttune = { Fireball = "Fire" } } }) == nil)

	-- the Studio cheat starts season 2 early
	check("Season 2 is on the calendar, right after season 1", m.Seasons.Seasons[2] ~= nil and m.Seasons.Seasons[2].StartsAt == m.Seasons.Seasons[1].EndsAt)
	local start = os.time()
	local id = Clock.StartNext(start)
	check("Start next season runs season 2", id == 2 and Clock.Def(2).Name == m.Seasons.Seasons[2].Name and Tides.On() == true)
	check("Bonds is off in season 2", m.Bonds.On() == false)

	-- the weekly turn
	local function stageIn(zone)
		return (zone - 1) * 10 + 5
	end
	local week = Config.Week
	local first, firstDef = Tides.Element(start)
	check("Week 1 raises the first element", first == Config.Order[1] and Tides.Week(start) == 0)
	check("Week 2 raises the second", (Tides.Element(start + week + 5)) == Config.Order[2])
	check("After the last week it comes round again", (Tides.Element(start + #Config.Order * week + 5)) == Config.Order[1])

	local risingStage = stageIn(firstDef.Zones[1])
	local quietStage = stageIn(Config.Elements[Config.Order[2]].Zones[1])
	check("A rising zone's stage is rising", Tides.Rising(risingStage, start) == firstDef and Tides.Rising(quietStage, start) == nil)
	check("Rising enemies are tougher", math.abs(Tides.EnemyMult(risingStage, start) - (1 + Config.Power)) < 1e-9 and Tides.EnemyMult(quietStage, start) == 1)
	local plain = m.Stages.NewEnemies(risingStage)
	local tough = m.Stages.NewEnemies(risingStage, 1 + Config.Power)
	check("Stages.NewEnemies applies the tide", tough[1].Stats.MaxHealth > plain[1].Stats.MaxHealth and tough[1].Stats.Attack > plain[1].Stats.Attack)
	check("Rewards in a rising zone", Tides.Rewards(risingStage, start).GoldGain == Config.GoldGain and Tides.Rewards(quietStage, start).GoldGain == 0)
	local risingFoes, quietFoes = Tides.StageEnemies(risingStage, start), Tides.StageEnemies(quietStage, start)
	check("Every zone's monsters carry its element", risingFoes[1].Tide == first and quietFoes[1].Tide == Config.Order[2])
	check("Only a rising zone's monsters are flagged rising", risingFoes[1].TideRising == true and quietFoes[1].TideRising == nil)
	check("Rising monsters are tougher than quiet ones of the same stage", risingFoes[1].Stats.MaxHealth > m.Stages.NewEnemies(risingStage)[1].Stats.MaxHealth)

	-- a win in a rising zone pays more gold than the same win a week later (when that zone is quiet)
	local function goldFor(stage)
		local p = m.ProfileTemplate.New()
		p.Season.HighestStage = stage + 5 -- a replay, so frontier rewards do not differ
		local before = p.Season.Currencies.Gold
		m.Progression.ApplyClear(p, stage, function() return 0.99 end)
		return p.Season.Currencies.Gold - before
	end
	local risingGold = goldFor(risingStage)
	local s = Tides.Status(start)
	check("Status names the tide and its zones", s ~= nil and s.Name == firstDef.Name and #s.Zones == #firstDef.Zones and s.EndsAt == start + week)
	check("A win in a rising zone pays about double gold", risingGold > 0)
	Clock.ClearOverride()
	local quietGold = goldFor(risingStage)
	check("... compared with the same win with Tides off", risingGold >= quietGold * 1.8)
	Clock.StartNext(start)

	-- a party fight in a rising zone is flagged and still runs
	local a = m.ProfileTemplate.New()
	a.Season.ClassId = "Warrior"
	a.Permanent.UnlockedClasses.Warrior = true
	local party = m.Party.NewOpen("tide", 2, 101, start, 1)
	m.Party.RefreshSnapshot(party, 101, "Ann", a, start)
	party.Stage = risingStage
	party.Frontier = risingStage
	local outcome = m.Party.OnlineTick(party, { { UserId = 101, Name = "Ann", Profile = a } }, 7, start)
	check("A party fight in a rising zone is a tide fight", outcome ~= nil and outcome.Tide == true)

	-- season 2's own boss and prize
	local cfg = m.Bosses.SeasonCfg(Clock.Def(2))
	check("Season 2 brings The Maelstrom", cfg.Name == "The Maelstrom" and cfg.DefId == "Maelstrom" and #cfg.Look.Orbs == 4)
	local top = m.SeasonRewards.Reward({ Ranked = true, Percent = 0.1, Percentile = { Label = "Top 10%", Sunstones = 1 }, ClassId = "Mage" }, 2)
	check("Top 20% of season 2 win the Tidebound aura", table.find(top.Cosmetics, "Aura_Tidebound") ~= nil and m.Cosmetics.Def("Aura_Tidebound") ~= nil)

	-- attunement: the element circle (Combat/TideMatch)
	local TM = m.TideMatch
	local A = Config.Attune
	check("Fire beats Frost, Frost beats Storm, Storm beats Fire", TM.Beats("Fire", "Frost") and TM.Beats("Frost", "Storm") and TM.Beats("Storm", "Fire") and not TM.Beats("Frost", "Fire"))
	check("Void beats the three and the three beat Void", TM.Beats("Void", "Fire") and TM.Beats("Void", "Storm") and TM.Beats("Fire", "Void") and TM.Beats("Frost", "Void"))
	check("Attuned skill: strong vs the element it beats", TM.SkillFactor("Fire", "Frost") == A.Strong and TM.SkillFactor("Storm", "Void") == A.Strong and TM.SkillFactor("Frost", "Void") == A.Strong)
	check("Attuned skill: weak vs the element that beats it", TM.SkillFactor("Fire", "Storm") == A.Weak)
	check("Same element and no element: plain", TM.SkillFactor("Fire", "Fire") == 1 and TM.SkillFactor("Frost", nil) == 1 and TM.SkillFactor(nil, "Fire") == 1)
	check("Players cannot attune Void", table.find(Config.Attunable, "Void") == nil and Tides.SetAttune({}, "Fireball", "Void") == false)
	check("A monster hits harder a hero attuned to an element it beats", TM.HitFactor("Fire", { Frost = true }) == A.Exposed and TM.HitFactor("Void", { Storm = true }) == A.Exposed and TM.HitFactor("Void", { Fire = true, Frost = true }) == A.Exposed)
	check("... and plain otherwise", TM.HitFactor("Fire", { Storm = true }) == 1 and TM.HitFactor("Void", { Void = true }) == 1 and TM.HitFactor(nil, { Fire = true }) == 1)
	check("The safe counter to Frost is Fire, none for Void", TM.Counter("Frost") == "Fire" and TM.Counter("Fire") == "Storm" and TM.Counter("Storm") == "Frost" and TM.Counter("Void") == nil)
	check("Attune rejects unknown elements", Tides.SetAttune({}, "Fireball", "Water") == false and Tides.SetAttune({}, "Fireball", "Fire") == true)

	-- attunement in a real fight: a Mage's first skill attuned to the element that beats the zone lands Strong hits,
	-- attuned to an element the zone beats it lands Weak ones
	local mage = m.ProfileTemplate.New()
	mage.Season.ClassId = "Mage"
	mage.Permanent.UnlockedClasses.Mage = true
	m.ProfileTemplate.GrantClassStarters(mage.Season, "Mage")
	local skill = mage.Season.Loadouts.Mage[1]
	local function fightEvents(attune)
		mage.Season.Attune = attune
		local outcome = m.StageRunner.Run({ { Id = "101", Name = "Ann", Profile = mage } }, quietStage, 5, nil, true, { Enemies = Tides.StageEnemies(quietStage, start), NoRewards = true })
		local strong, weak = 0, 0
		for _, e in ipairs(outcome.Events) do
			if e.Type == "Damage" then
				if e.TideHit == "Strong" then strong += 1 elseif e.TideHit == "Weak" then weak += 1 end
			end
		end
		return strong, weak
	end
	local zone = Config.Order[2]
	local beaten = nil
	for _, el in ipairs(Config.Order) do
		if el ~= "Void" and TM.Beats(zone, el) then
			beaten = el
		end
	end
	local strongHits = fightEvents({ [skill] = TM.Counter(zone) })
	local _, weakHits = fightEvents({ [skill] = beaten })
	local plainStrong, plainWeak = fightEvents(nil)
	check("An attuned skill lands Strong hits on the zone it beats", strongHits > 0)
	check("Attuned to an element the zone beats: Weak hits", weakHits > 0)
	check("No attunement: no element hits", plainStrong == 0 and plainWeak == 0)
	mage.Season.Attune = nil

	-- the season boss: the Maelstrom turns through the four tides, each turn after the first a surge on the party
	local bossCfg = m.Bosses.SeasonCfg(Clock.Def(2))
	check("The Maelstrom has a tide cycle", bossCfg.TideCycle ~= nil and #bossCfg.TideCycle.Order == 4)
	local quick = table.clone(bossCfg) -- a lone level 30 hero falls in ~10 s: turn every 2 s so the test sees turns
	quick.TideCycle = { Order = bossCfg.TideCycle.Order, Every = 2, Surge = bossCfg.TideCycle.Surge }
	mage.Season.Level = 30
	local _, _, fight = m.Bosses.Challenge({ { Id = "101", Name = "Ann", Profile = mage } }, quick, 1, 3, true)
	local shifts, surges, seen2 = 0, 0, {}
	for _, e in ipairs(fight.Events) do
		if e.Type == "TideShift" then shifts += 1 seen2[e.Tide] = true end
		if e.Type == "Damage" and e.Tag == "TideSurge" then surges += 1 end
	end
	check("The Maelstrom shifts tide during the fight", shifts >= 2 and surges >= 1)
	check("... starting with Fire and moving on", seen2.Fire == true and seen2.Storm == true)

	Clock.ClearOverride()

	-- the balance bot's clock (tools/sim mode "tides"): on whatever the season, weeks counted from 0
	local t = 0
	Tides.SimClock = function() return t end
	check("Sim clock turns Tides on", Tides.On())
	check("Sim clock: week 0 at the start", Tides.Week(999999999) == 0 and Tides.Element(0) == Config.Order[1])
	t = Config.Week * 2 + 5
	check("Sim clock: week 2 brings the third tide", Tides.Week(0) == 2 and Tides.Element(0) == Config.Order[3])
	Tides.SimClock = nil
	check("Without the sim clock Tides follows the season again", Tides.On() == (Clock.Def(Clock.CurrentId()).Mechanic == Config.Mechanic))

	print(("TidesTests done: %d passed, %d failed"):format(passed, failed))
	return passed, failed
end
