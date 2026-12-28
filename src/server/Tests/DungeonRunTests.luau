--[[
	DungeonRunTests (ModuleScript): party dungeon runs (Shared/DungeonRun, docs/DUNGEON_RUNS.md).
	  require(game.ServerScriptService.Server.Tests.DungeonRunTests)()
]]

return function(modulesOverride)
	local m = modulesOverride
	if m == nil then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = { DungeonRun = require(Shared.DungeonRun), Activities = require(Shared.Activities), ProfileTemplate = require(Shared.ProfileTemplate) }
	end
	local DungeonRun, Activities, ProfileTemplate = m.DungeonRun, m.Activities, m.ProfileTemplate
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
	print("Running DungeonRunTests...")

	local now = 1000000 * 86400 / 1000
	check("An unknown dungeon is refused", select(2, DungeonRun.New("Nope", { { Key = "1", Paid = true } }, 1)) == "BadArgs")
	local run = DungeonRun.New("Crypt", { { Key = "1", Paid = true }, { Key = "2", Paid = false } }, 42)
	check("A run starts on floor 1, fighting", run and run.Floor == 1 and run.State == "Fight" and run.Floors == DungeonRun.Config.Floors)
	local enemies, seconds, stage = DungeonRun.FloorSetup(run)
	check("Floor 1 is monsters at the dungeon's stage", #enemies >= 1 and seconds > 0 and stage == Activities.Dungeon("Crypt").Stage)
	run.Floor = run.Floors
	local bossList = DungeonRun.FloorSetup(run)
	check("The last floor is the boss alone", #bossList == 1 and bossList[1].Id == "boss")
	run.Floor = 1

	-- choices
	check("No choice while fighting", select(2, DungeonRun.Choose(run, "1", 1)) == "NotNow")
	check("A won floor opens the card pick", DungeonRun.AfterFloor(run, true) == "Choose" and run.Won == 1)
	local offer = run.Players["1"].Offer
	local boons = 0
	for _, card in ipairs(offer) do
		if card.Kind == "Boon" then
			boons += 1
		end
	end
	check("Three cards, at least one boon", #offer == 3 and boons >= 1)
	local again = DungeonRun.New("Crypt", { { Key = "1", Paid = true } }, 42)
	DungeonRun.AfterFloor(again, true)
	check("Same seed and floor -> same offer", again.Players["1"].Offer[1].Id == offer[1].Id and again.Players["1"].Offer[3].Id == offer[3].Id)
	local boonIndex
	for i, card in ipairs(offer) do
		if card.Kind == "Boon" then
			boonIndex = i
		end
	end
	check("Picking a boon works once", DungeonRun.Choose(run, "1", boonIndex) == true and select(2, DungeonRun.Choose(run, "1", 1)) == "Already")
	check("A bad index is refused", select(2, DungeonRun.Choose(run, "2", 9)) == "BadArgs")
	check("Not everyone has chosen yet", not DungeonRun.AllChosen(run))
	DungeonRun.AutoChoose(run)
	check("The timeout picks for the slow player", DungeonRun.AllChosen(run) and run.Players["2"].Chosen == 1)
	check("The boon gives its mods", #DungeonRun.Mods(run, "1") >= 1 and #DungeonRun.Mods(run, "nobody") == 0)
	check("Next floor", DungeonRun.NextFloor(run) and run.Floor == 2 and run.State == "Fight" and run.Players["1"].Offer == nil)
	local view = DungeonRun.View(run, "1")
	check("The view shows the floor and the boon", view.Floor == 2 and view.Floors == run.Floors and #view.Boons == 1 and view.Name == "Forgotten Crypt")

	-- a real floor fight with a strong hero and the boon applied
	local p = ProfileTemplate.New()
	p.Season.Level = 40
	p.Season.HighestStage = 30
	local outcome = DungeonRun.Fight(run, { { Id = "1", Name = "Tester", Profile = p, RunKey = "1" } }, 7, true)
	check("A floor fight runs and is recorded", outcome ~= nil and outcome.Events ~= nil and #outcome.Events > 0)
	check("The floor fight has an outcome", type(outcome.Won) == "boolean" and outcome.Duration > 0)

	-- payout
	check("No payout while the run goes on", #DungeonRun.Payout(p, run, "1", now) == 0)
	DungeonRun.AfterFloor(run, false)
	check("A lost floor ends the run, floors won kept", run.State == "Lost" and run.Won == 1)
	run.Players["1"].Loot = { "Purse", "Shards" }
	local gold, shards = p.Season.Currencies.Gold, p.Season.Currencies.Shards or 0
	local lines = DungeonRun.Payout(p, run, "1", now)
	check("A key holder gets floor gold and the loot cards", #lines >= 2 and p.Season.Currencies.Gold > gold and (p.Season.Currencies.Shards or 0) == shards + 600)
	check("Paid only once", #DungeonRun.Payout(p, run, "1", now) == 0)
	local helper = ProfileTemplate.New()
	local hg = helper.Season.Currencies.Gold
	local hl = DungeonRun.Payout(helper, run, "2", now)
	check("A helper without a key gets nothing", #hl == 1 and helper.Season.Currencies.Gold == hg)

	-- a full clear pays the set piece and the daily bonus once
	local full = DungeonRun.New("Crypt", { { Key = "1", Paid = true } }, 3)
	for _ = 1, full.Floors - 1 do
		DungeonRun.AfterFloor(full, true)
		DungeonRun.AutoChoose(full)
		DungeonRun.NextFloor(full)
	end
	check("Winning the last floor clears the run", DungeonRun.AfterFloor(full, true) == "Cleared" and full.Won == full.Floors)
	local q = ProfileTemplate.New()
	q.Season.HighestStage = 10
	local bag = #q.Season.Equipment.Inventory
	local clearLines = DungeonRun.Payout(q, full, "1", now)
	local daily = false
	for _, line in ipairs(clearLines) do
		if line == "Daily bonus:" then
			daily = true
		end
	end
	check("A full clear pays a set piece and the daily bonus", daily and #q.Season.Equipment.Inventory > bag)
	check("Keys: a run costs one", Activities.SpendKey(q, now) and Activities.Of(q, now).Keys == Activities.MaxKeys - 1)

	print(("DungeonRunTests done: %d passed, %d failed"):format(passed, failed))
	return passed, failed
end
