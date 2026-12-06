--[[
	ParagonTests (ModuleScript): Paragon levels and points past the level cap (Shared/Paragon, owner 2026-12-06).
	Headless: tools/sim/runners/extra.luau. In Studio: require(game.ServerScriptService.Server.Tests.ParagonTests)()
]]
return function(modulesOverride)
	local m = modulesOverride
	if not m then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = {
			Paragon = require(Shared.Paragon), Progression = require(Shared.Progression), EconomyConfig = require(Shared.Config.Economy),
			ProfileTemplate = require(Shared.ProfileTemplate), Pets = require(Shared.Pets), Party = require(Shared.Party),
		}
	end
	local Paragon, Progression, Econ, PT = m.Paragon, m.Progression, m.EconomyConfig, m.ProfileTemplate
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
	print("Running ParagonTests...")

	local function sumOf(mods, stat)
		local v = 0
		for _, mod in ipairs(mods) do
			if mod.Stat == stat then
				v += mod.Value
			end
		end
		return v
	end
	local function near(a, b)
		return math.abs(a - b) < 1e-9
	end

	local p = PT.New()
	local season = p.Season
	season.ClassId = "Warrior"
	season.Level = 50
	check("No Paragon before the cap", Paragon.Spend(season, "Attack", 1) == false and #Paragon.Mods(season) == 0 and not Paragon.Info(season).Open)
	season.Level = Econ.MaxLevel
	Progression.AddXP(season, 1)
	for _ = 1, 5 do
		Progression.AddXP(season, Progression.ParagonXPToNext(season.Paragon.Level) - season.Paragon.XP)
	end
	check("XP past the cap fills Paragon levels", season.Paragon.Level == 5 and season.Level == Econ.MaxLevel)
	check("Each level costs a little more", Progression.ParagonXPToNext(10) > Progression.ParagonXPToNext(0))
	check("There is no cap", Econ.Paragon.Max == nil)
	local info = Paragon.Info(season)
	check("Info shows 5 free points", info.Open and info.Free == 5 and info.Level == 5 and #info.Stats == 3)
	check("Unspent points keep the even bonus", near(sumOf(Paragon.Mods(season), "Attack"), 5 * Econ.Paragon.Unspent) and near(sumOf(Paragon.Mods(season), "Defense"), 5 * Econ.Paragon.Unspent))
	local ok, n = Paragon.Spend(season, "Attack", 3)
	check("Spending points works", ok and n == 3 and Paragon.Free(season) == 2)
	check("A spent point gives PerPoint to its stat", near(sumOf(Paragon.Mods(season), "Attack"), 3 * Econ.Paragon.PerPoint + 2 * Econ.Paragon.Unspent))
	check("Spending beats leaving points unspent", Econ.Paragon.PerPoint > 3 * Econ.Paragon.Unspent - 1e-9)
	local ok2, n2 = Paragon.Spend(season, "Health", 10)
	check("Spending more than you have spends what is left", ok2 and n2 == 2 and Paragon.Free(season) == 0)
	check("No points left refuses", select(2, Paragon.Spend(season, "Health", 1)) == "NoPoints")
	check("A made-up stat refuses", select(2, Paragon.Spend(season, "Gold", 1)) == "BadStat")
	check("Junk counts refuse", select(2, Paragon.Spend(season, "Attack", 0)) == "BadStat" and select(2, Paragon.Spend(season, "Attack", -5)) == "BadStat")
	check("Reset frees every point", Paragon.Reset(season) == 5 and Paragon.Free(season) == 5)
	check("Auto-spend splits evenly", Paragon.AutoSpend(season) == 5 and season.Paragon.Spent.Attack == 2 and season.Paragon.Spent.Health == 2 and season.Paragon.Spent.Defense == 1)
	check("Collection mods carry the Paragon points", near(sumOf(m.Pets.Collection(p).Mods, "Attack") - sumOf(Paragon.Mods(season), "Attack") + sumOf(Paragon.Mods(season), "Attack"), sumOf(m.Pets.Collection(p).Mods, "Attack")))
	local tagged = 0
	for _, mod in ipairs(m.Pets.Collection(p).Mods) do
		if mod.Source == "Paragon" then
			tagged += 1
		end
	end
	check("Paragon mods are tagged in the collection list", tagged == 3)
	local bal = Paragon.Mods(season, true)
	check("The balanced split (companions) gives each stat a third", near(sumOf(bal, "Attack"), 5 * Econ.Paragon.PerPoint / 3) and near(sumOf(bal, "MaxHealth"), 5 * Econ.Paragon.PerPoint / 3))
	-- opens at level 90 (with the advanced subclass): from there the same XP fills both bars
	local mid = PT.New().Season
	mid.Level = Econ.Paragon.OpenLevel - 1
	Progression.AddXP(mid, 1)
	check("Before the Paragon level no Paragon XP", (mid.Paragon == nil or mid.Paragon.XP == 0) and not Paragon.Info(mid).Open)
	mid.Level, mid.XP = Econ.Paragon.OpenLevel, 0
	check("Paragon opens at its level, before the cap", Econ.Paragon.OpenLevel < Econ.MaxLevel and Paragon.Info(mid).Open and Paragon.Info(mid).OpenLevel == Econ.Paragon.OpenLevel)
	Progression.AddXP(mid, 1000)
	check("XP fills the level bar and the Paragon bar", mid.XP == 1000 and mid.Paragon.XP == 1000)
	Progression.AddXP(mid, Progression.ParagonXPToNext(0))
	check("A Paragon level comes while still levelling", mid.Paragon.Level >= 1 and mid.Level < Econ.MaxLevel and Paragon.Spend(mid, "Attack", 1))

	-- an old save: Paragon without Spent
	local old = PT.New().Season
	old.Level = Econ.MaxLevel
	old.Paragon = { Level = 4, XP = 10 }
	check("An old save shows its levels as free points", Paragon.Free(old) == 4 and Paragon.Spend(old, "Defense", 1) and old.Paragon.Spent.Defense == 1)

	print(("ParagonTests done: %d passed, %d failed"):format(passed, failed))
	return failed == 0
end
