--[[
	EarlyAccessTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > EarlyAccessTests

	  require(game.ServerScriptService.Server.Tests.EarlyAccessTests)()
]]

local function loadModules(override)
	if override then
		return override
	end
	local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	return { EarlyAccess = require(Shared.EarlyAccess), ProfileTemplate = require(Shared.ProfileTemplate), Premium = require(Shared.Premium), PremiumConfig = require(Shared.Config.Premium), Quests = require(Shared.Quests) }
end

return function(modulesOverride)
	local m = loadModules(modulesOverride)
	local EarlyAccess, ProfileTemplate, Premium, Config, Quests = m.EarlyAccess, m.ProfileTemplate, m.Premium, m.PremiumConfig, m.Quests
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
	local function pack(id)
		for _, p in ipairs(Config.Packs) do
			if p.Id == id then
				return p
			end
		end
	end

	local ledger = EarlyAccess.New()
	check("A new ledger is empty and owes nothing", #ledger.Purchases == 0 and EarlyAccess.Owed(ledger) == 0)
	check("A purchase is recorded", EarlyAccess.AddPurchase(ledger, "A1", pack("Sun1"), 80) and #ledger.Purchases == 1)
	check("The same purchase id never counts twice", EarlyAccess.AddPurchase(ledger, "A1", pack("Sun1"), 80) == false and #ledger.Purchases == 1)
	EarlyAccess.AddPurchase(ledger, "A2", pack("Sun2"), 0)
	check("Owed = what each pack gave plus the first-purchase bonus", EarlyAccess.Owed(ledger) == 80 + 80 + 420)

	-- a price change only ever adds
	local before = pack("Sun1").Sunstones
	pack("Sun1").Sunstones = 100 -- the same 79 Robux now buys more
	check("A better price at launch pays the difference", EarlyAccess.Owed(ledger) == 100 + 80 + 420)
	pack("Sun1").Sunstones = 60 -- the same 79 Robux now buys less
	check("A worse price never takes anything away", EarlyAccess.Owed(ledger) == 80 + 80 + 420)
	pack("Sun1").Sunstones = before

	-- full ledger
	local full = EarlyAccess.New()
	for i = 1, EarlyAccess.MAX_PURCHASES do
		EarlyAccess.AddPurchase(full, "P" .. i, pack("Sun1"), 0)
	end
	check("A full ledger refuses more instead of erroring", EarlyAccess.AddPurchase(full, "extra", pack("Sun1"), 0) == false)

	-- redeem
	local profile = ProfileTemplate.New()
	local ok, info = EarlyAccess.Redeem(profile, ledger)
	check("Redeem pays the Sunstones back", ok == true and Premium.Sunstones(profile) == 580 and info.Owed == 580 and info.Pass == false)
	check("...once: the save remembers it", select(2, EarlyAccess.Redeem(profile, ledger)) == "AlreadyClaimed" and Premium.Sunstones(profile) == 580)
	local other = ProfileTemplate.New()
	ledger.Claimed = true
	check("...and the ledger remembers it too (another save)", select(2, EarlyAccess.Redeem(other, ledger)) == "AlreadyClaimed" and Premium.Sunstones(other) == 0)
	check("An empty ledger pays nothing", select(2, EarlyAccess.Redeem(ProfileTemplate.New(), EarlyAccess.New())) == "Empty")

	-- the season pass comes back, its price out of the refund
	local passCost
	for _, item in ipairs(Config.Items) do
		if item.Id == "PremiumPass" then
			passCost = item.Cost
		end
	end
	local withPass = EarlyAccess.New()
	EarlyAccess.AddPurchase(withPass, "B1", pack("Sun3"), 900) -- 900 + 900 = 1800
	EarlyAccess.AddPass(withPass)
	local pp = ProfileTemplate.New()
	local ok2, info2 = EarlyAccess.Redeem(pp, withPass)
	check("A bought season pass is given back", ok2 and info2.Pass == true and Quests.Pass(pp).Premium == true)
	check("...and its price comes out of the refund (nothing paid twice)", Premium.Sunstones(pp) == 1800 - passCost)
	check("...so the pass is not for sale again this season", select(2, Premium.Buy(pp, "PremiumPass")) == "LimitReached")

	-- a small refund still gets the pass (nothing is ever lost)
	local small = EarlyAccess.New()
	EarlyAccess.AddPurchase(small, "C1", pack("Sun1"), 0) -- 80 Sunstones
	EarlyAccess.AddPass(small)
	local ps = ProfileTemplate.New()
	local ok3, info3 = EarlyAccess.Redeem(ps, small)
	check("A refund smaller than the pass price still returns the pass", ok3 and info3.Pass == true and Quests.Pass(ps).Premium == true and Premium.Sunstones(ps) == 0)

	-- only the pass was bought
	local only = EarlyAccess.New()
	EarlyAccess.AddPass(only)
	local po = ProfileTemplate.New()
	check("A ledger with only the pass still gives the pass", select(1, EarlyAccess.Redeem(po, only)) == true and Quests.Pass(po).Premium == true)

	-- shape survives a DataStore round trip
	local E = EarlyAccess.New()
	EarlyAccess.AddPurchase(E, "D1", pack("Sun4"), 2000)
	local DataSafety = m.DataSafety
	if DataSafety then
		check("The ledger is DataStore safe", #DataSafety.Problems(E, 5) == 0)
	end

	print(("EarlyAccessTests done: %d passed, %d failed"):format(passed, failed))
	return failed == 0
end
