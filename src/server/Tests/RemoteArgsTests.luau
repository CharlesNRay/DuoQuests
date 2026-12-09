--[[
	RemoteArgsTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > RemoteArgsTests

	What a client sends is checked before a handler sees it (Util/RemoteArgs): NaN and infinite numbers anywhere,
	huge strings and deep or huge tables are refused. A NaN count once made Gold NaN (Consumables.Buy), after which
	every price check passed.
	require(...RemoteArgsTests)()
]]
return function(modulesOverride)
	local m = modulesOverride
	if m == nil then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = {
			RemoteArgs = require(Shared.Util.RemoteArgs),
			Consumables = require(Shared.Consumables),
			ProfileTemplate = require(Shared.ProfileTemplate),
		}
	end
	local RemoteArgs = m.RemoteArgs
	local passed, failed = 0, 0
	local function check(name, condition)
		if condition then
			passed += 1
		else
			failed += 1
			;(warn or print)("  FAIL  " .. name)
		end
	end
	print("RemoteArgsTests")

	local nan = 0 / 0
	check("plain arguments pass", RemoteArgs.Safe("Potion", 3, true, nil, { "a", "b" }, { Music = 0.5 }) == true)
	check("no arguments pass", RemoteArgs.Safe() == true)
	check("NaN is refused", RemoteArgs.Safe("Potion", nan) == false)
	check("infinity is refused", RemoteArgs.Safe(math.huge) == false)
	check("minus infinity is refused", RemoteArgs.Safe(-math.huge) == false)
	check("NaN inside a table is refused", RemoteArgs.Safe({ MinLevel = nan }) == false)
	check("NaN as a table key is refused", RemoteArgs.Safe({ [1] = 1, [2] = { x = math.huge } }) == false)
	check("a NaN after a nil is still seen", RemoteArgs.Safe(nil, nil, nan) == false)
	check("a huge string is refused", RemoteArgs.Safe(string.rep("x", RemoteArgs.MAX_STRING + 1)) == false)
	local deep = { { { { 1 } } } }
	check("deep tables are refused", RemoteArgs.Safe(deep) == false)
	local big = {}
	for i = 1, RemoteArgs.MAX_KEYS + 1 do
		big[i] = i
	end
	check("huge tables are refused", RemoteArgs.Safe(big) == false)
	check("accents and emoji pass", RemoteArgs.Safe("héllo 🎁") == true)
	check("broken text is refused", RemoteArgs.Safe("abc\255") == false and RemoteArgs.Safe({ Desc = "\195" }) == false)

	-- defence in depth: the shop itself never turns Gold into NaN
	local profile = m.ProfileTemplate.New()
	profile.Season.Currencies.Gold = 1e12
	local id
	for _, cid in ipairs(m.Consumables.Order or {}) do
		if m.Consumables.Price(m.Consumables.Defs[cid], 1) then
			id = cid
			break
		end
	end
	if id then
		m.Consumables.Buy(profile, id, nan)
		local gold = profile.Season.Currencies.Gold
		check("a NaN count cannot make Gold NaN", gold == gold)
	else
		check("found a consumable for sale", false)
	end

	print(("RemoteArgsTests done: %d passed, %d failed"):format(passed, failed))
	return failed == 0
end
