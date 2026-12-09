--[[
	LeaderboardTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > LeaderboardTests

	Not run automatically. In Studio's Command Bar (View > Command Bar), run:

	  require(game.ServerScriptService.Server.Tests.LeaderboardTests)()
]]

local function loadModules(override)
	if override then
		return override
	end
	local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	return {
		Leaderboards = require(Shared.Leaderboards),
		ProfileTemplate = require(Shared.ProfileTemplate),
		SeasonPoints = require(Shared.SeasonPoints),
		Quests = require(Shared.Quests),
	}
end

return function(modulesOverride)
	local m = loadModules(modulesOverride)
	local Leaderboards, ProfileTemplate, SeasonPoints, Quests = m.Leaderboards, m.ProfileTemplate, m.SeasonPoints, m.Quests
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

	local rows = Leaderboards.Rank({
		{ UserId = 3, Name = "Cy", Value = 10 },
		{ UserId = 1, Name = "Al", Value = 25 },
		{ UserId = 2, Name = "Bo", Value = 25 },
		{ UserId = 4, Name = "Di", Value = 7 },
	})
	check("Highest value is first", rows[1].Value == 25 and rows[#rows].Value == 7)
	check("Ties are broken by name", rows[1].Name == "Al" and rows[2].Name == "Bo")
	check("Ranks are the list positions", rows[1].Rank == 1 and rows[4].Rank == 4)
	check("The limit cuts the list", #Leaderboards.Rank({ { UserId = 1, Name = "A", Value = 1 }, { UserId = 2, Name = "B", Value = 2 } }, 1) == 1)
	check("Bad entries are skipped", #Leaderboards.Rank({ { UserId = 1, Name = "A", Value = "x" }, { Name = "B", Value = 3 } }) == 0)
	check("PositionOf finds a player", Leaderboards.PositionOf(rows, 3) == 3 and Leaderboards.PositionOf(rows, 99) == nil)

	local profile = ProfileTemplate.New()
	profile.Season.HighestStage = 17
	profile.Season.Level = 9
	check("Stage score is the frontier (all time)", Leaderboards.ScoreFor("Stage", profile) == 17 and Leaderboards.Category("Stage").AllTime == true)
	check("The season board ranks season points, not the stage", Leaderboards.ScoreFor("Points", profile) == 0 and not Leaderboards.Category("Points").AllTime)
	check("Level score is the season level", Leaderboards.ScoreFor("Level", profile) == 9)
	check("Unknown categories are not valid", not Leaderboards.IsCategory("Gold") and Leaderboards.IsCategory("Stage"))
	check("Values are formatted for display", Leaderboards.Format("Stage", 42) == "Stage 42")

	-- class boards
	local classBoards = {}
	for _, category in ipairs(Leaderboards.Categories) do
		if category.Class then
			classBoards[category.Class] = category.Id
		end
	end
	check("Every playable class has a board", classBoards.Warrior == "Class_Warrior" and classBoards.Cleric == "Class_Cleric" and classBoards.Mage == "Class_Mage" and classBoards.Ranger == "Class_Ranger" and classBoards.Rogue == "Class_Rogue" and classBoards.Summoner == "Class_Summoner")
	local warrior = ProfileTemplate.New()
	warrior.Season.HighestStage = 120
	warrior.Season.ClassId = "Warrior"
	local day0 = 20000 * 86400 + 3600 -- a Thursday
	SeasonPoints.Add(warrior, "Quest", 1, day0)
	check("A class board scores the points earned as that class", Leaderboards.ScoreFor("Class_Warrior", warrior) == 40 and Leaderboards.ScoreFor("Class_Cleric", warrior) == 0)
	warrior.Season.ClassId = "Cleric"
	SeasonPoints.Add(warrior, "Quest", 1, day0)
	check("Points earned as another class go to that class's board", Leaderboards.ScoreFor("Class_Warrior", warrior) == 40 and Leaderboards.ScoreFor("Class_Cleric", warrior) == 40 and Leaderboards.ScoreFor("Points", warrior) == 80)
	check("Class boards are valid categories and format as points", Leaderboards.IsCategory("Class_Warrior") and Leaderboards.Format("Class_Cleric", 5) == "5 points")

	-- season points (2026-12-09): daily cap, weekly cap, a new season starts at 0
	local p = ProfileTemplate.New()
	local cap = SeasonPoints.Today(p, day0)
	check("Nothing counted today yet", cap == 0)
	for _ = 1, 30 do
		SeasonPoints.Add(p, "SeasonBoss", 1, day0)
	end
	local today, dailyCap = SeasonPoints.Today(p, day0)
	check("Points stop at the daily cap", today == dailyCap and SeasonPoints.Get(p, p.Season.SeasonId) == dailyCap)
	check("A new day counts again", SeasonPoints.Add(p, "Quest", 1, day0 + 86400) == 40)
	for _ = 1, 10 do
		SeasonPoints.Add(p, "Weekly", 1, day0 + 86400)
	end
	local afterWeekly = SeasonPoints.Get(p, p.Season.SeasonId)
	check("Weekly quests stop at the weekly cap (alts cannot add up)", afterWeekly == dailyCap + 40 + 730)
	check("...and do not use up the daily cap", SeasonPoints.Add(p, "Quest", 1, day0 + 86400) == 40)
	check("Unknown sources pay nothing", SeasonPoints.Add(p, "PassMax", 1, day0) == 0)
	local id = p.Season.SeasonId
	p.Season.SeasonId = id + 1
	check("A new season starts at 0", SeasonPoints.Get(p, id + 1) == 0 and Leaderboards.ScoreFor("Points", p) == 0)
	local q = ProfileTemplate.New()
	Quests.Record(q, "Frontier", 2, day0)
	check("New stages pay season points", SeasonPoints.Get(q, q.Season.SeasonId) == 6)

	print(("LeaderboardTests done: %d passed, %d failed"):format(passed, failed))
end
