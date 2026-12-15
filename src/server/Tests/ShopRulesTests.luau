--[[
	ShopRulesTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > ShopRulesTests

	  require(game.ServerScriptService.Server.Tests.ShopRulesTests)()

	The 2026-12-15 shop rules (owner): auto-sell new drops by rarity (gear and pet gear; upgrades, set pieces, lucky finds,
	worn and favorite pieces never sold), runes and upgrades belong to the worn GEAR SLOT (Blacksmith and Rune Carver work on
	worn pieces only; a new piece worn in the slot keeps them; an emptied slot keeps them for the next piece), rune rolls
	(roll again replaces the waiting roll, Exchange swaps, roll quality inside the rarity), and no timed boosts for sale.
]]

local function loadModules(override)
	if override then
		return override
	end
	local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	return {
		Gear = require(Shared.Gear), PetGear = require(Shared.PetGear), Runes = require(Shared.Runes), ProfileTemplate = require(Shared.ProfileTemplate),
		Consumables = require(Shared.Consumables), Market = require(Shared.Market), DataSafety = require(Shared.Util.DataSafety),
	}
end

return function(modulesOverride)
	local m = loadModules(modulesOverride)
	local Gear, PetGear, Runes, ProfileTemplate, Consumables, Market, DataSafety = m.Gear, m.PetGear, m.Runes, m.ProfileTemplate, m.Consumables, m.Market, m.DataSafety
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
	local function fresh()
		local p = ProfileTemplate.New()
		p.Season.Level, p.Season.HighestStage = 40, 40
		p.Season.Currencies.Gold = 1e9
		return p
	end
	local function wornIn(p, slot)
		return p.Season.Equipment.Equipped[slot]
	end

	------------------------------------------------------------ gear auto-sell
	local p = fresh()
	local weapon = Gear.Grant(p, 40, { Slot = "Weapon", Rarity = "Epic", Roll = 1 })
	Gear.WearIfEmpty(p, weapon)
	p.Permanent.AutoSell = { Gear = "Rare" }
	local bagBefore, goldBefore = #p.Season.Equipment.Inventory, p.Season.Currencies.Gold
	local weak, sold = Gear.Grant(p, 10, { Slot = "Weapon", Rarity = "Common", Roll = 0.5 })
	check("A weaker Common drop under 'Rare and below' sells at once", sold and sold > 0 and weak.AutoSold and #p.Season.Equipment.Inventory == bagBefore and p.Season.Currencies.Gold == goldBefore + sold)
	local strong, soldStrong = Gear.Grant(p, 400, { Slot = "Weapon", Rarity = "Rare", Roll = 1 })
	check("...but an upgrade over the worn piece is kept", soldStrong == nil and not strong.AutoSold)
	local _, soldSet = Gear.Grant(p, 5, { Slot = "Weapon", Rarity = "Rare", Roll = 0.5, SetId = "Crypt" })
	check("...and a set piece is kept", soldSet == nil)
	local _, soldKeep = Gear.Grant(p, 5, { Slot = "Weapon", Rarity = "Common", Roll = 0.5, Keep = true })
	check("...and a lucky find (Keep) is kept", soldKeep == nil)
	local _, soldEpic = Gear.Grant(p, 5, { Slot = "Weapon", Rarity = "Epic", Roll = 0.5 })
	check("...and a rarity above the line is kept", soldEpic == nil)
	local _, soldEmpty = Gear.Grant(p, 5, { Slot = "Helmet", Rarity = "Common", Roll = 0.5 })
	check("...and a piece for an EMPTY slot is kept (it is an upgrade)", soldEmpty == nil)
	p.Permanent.AutoSell = nil
	local _, soldOff = Gear.Grant(p, 5, { Slot = "Weapon", Rarity = "Common", Roll = 0.5 })
	check("Auto-sell off: nothing sells by itself", soldOff == nil)

	------------------------------------------------------------ pet gear auto-sell
	local q = fresh()
	PetGear.Give(q, { Kind = "Collar", Rarity = "Rare", Stat = "PetDamage", Value = 0.05 })
	local store = q.Permanent.PetGear
	local first = table.remove(store.Bag, 1) -- worn (by hand: no pet here to open the slot)
	store.Equipped.Collar = first
	q.Permanent.AutoSell = { PetGear = "Rare" }
	local gold0 = q.Season.Currencies.Gold
	local ok1, low = PetGear.Give(q, { Kind = "Collar", Rarity = "Common", Stat = "PetDamage", Value = 0.01 })
	check("A weaker Common collar under 'Rare and below' sells at once", ok1 and low.AutoSold and q.Season.Currencies.Gold > gold0)
	local _, better = PetGear.Give(q, { Kind = "Collar", Rarity = "Common", Stat = "PetDamage", Value = 0.5 })
	check("...a better one of the worn stat is kept", not better.AutoSold)
	local _, emptySlot = PetGear.Give(q, { Kind = "Toy", Rarity = "Common", Stat = "PetHaste", Value = 0.01 })
	check("...a piece for an empty pet slot is kept", not emptySlot.AutoSold)
	check("Worn pet gear is never in the bag (so never sold)", (function()
		for _, piece in ipairs(store.Bag) do
			if piece.Id == first.Id then return false end
		end
		return true
	end)())

	------------------------------------------------------------ runes and upgrades belong to the slot
	local r = fresh()
	local a = Gear.Grant(r, 40, { Slot = "Weapon", Rarity = "Rare", Roll = 1 })
	Gear.WearIfEmpty(r, a)
	local b = Gear.Grant(r, 41, { Slot = "Weapon", Rarity = "Rare", Roll = 1 })
	check("The Blacksmith refuses a piece in the bag", select(2, Gear.Upgrade(r, b.Id)) == "NotWorn")
	check("...and upgrades the worn one", Gear.Upgrade(r, a.Id) == true and (a.Upgrade or 0) == 1)
	check("The Rune Carver refuses a piece in the bag", select(2, Runes.RollOnItem(r, b.Id, function() return 0.5 end)) == "NotWorn")
	local okRoll, data = Runes.RollOnItem(r, a.Id, function() return 0.99 end)
	check("...rolls on the worn one (it waits as the new roll)", okRoll and data.Pending ~= nil and a.Rune == nil)
	local firstRoll = a.RunePending
	Runes.RollOnItem(r, a.Id, function() return 0.01 end)
	check("Rolling again replaces the waiting roll, not the rune", a.RunePending ~= firstRoll and a.Rune == nil)
	local second = a.RunePending
	Runes.ChooseRoll(r, a.Id, true)
	check("Exchange puts the new roll on", a.Rune == second and a.RunePending == nil)
	Runes.RollOnItem(r, a.Id, function() return 0.5 end)
	local third = a.RunePending
	Runes.ChooseRoll(r, a.Id, true)
	check("Exchange again: the old rune waits in its place (swap back possible)", a.Rune == third and a.RunePending == second)
	Runes.ChooseRoll(r, a.Id, true)
	check("...and swapping back works", a.Rune == second and a.RunePending == third)
	local rune = a.Rune
	Gear.Equip(r, b.Id, "Weapon")
	check("A new piece worn in the slot takes its rune and upgrade", b.Rune == rune and (b.Upgrade or 0) == 1 and a.Rune == nil and (a.Upgrade or 0) == 0)
	check("...and the waiting roll is gone from the old piece", a.RunePending == nil)
	Gear.Unequip(r, "Weapon")
	check("Taking it off: the slot keeps them", b.Rune == nil and (b.Upgrade or 0) == 0 and r.Season.Equipment.SlotKeep and r.Season.Equipment.SlotKeep.Weapon.Rune == rune)
	Gear.Equip(r, a.Id, "Weapon")
	check("...and the next piece worn there gets them", a.Rune == rune and (a.Upgrade or 0) == 1 and r.Season.Equipment.SlotKeep == nil)
	check("The profile still saves cleanly", #DataSafety.Problems(r) == 0)

	------------------------------------------------------------ roll quality
	local lo = Runes.RollQuality({ Stat = "Attack", Tier = "Epic", Value = 0.12 * 6 / 12 })
	local hi = Runes.RollQuality({ Stat = "Attack", Tier = "Epic", Value = 0.12 * 9 / 12 })
	check("Roll quality: bottom of the band 0%, top 100%", math.abs(lo) < 1e-6 and math.abs(hi - 1) < 1e-6)
	check("Old rune stones have no roll quality", Runes.RollQuality({ Stat = "Attack", Tier = "Epic" }) == nil)
	local all = true
	for i = 1, 200 do
		local x = (i % 97) / 97
		local rolled = Runes.RollRune("Warrior", function() return x end)
		local qq = Runes.RollQuality(rolled)
		all = all and qq ~= nil and qq >= 0 and qq <= 1
	end
	check("Every roll has a quality between 0 and 1", all)

	------------------------------------------------------------ no timed boosts for sale
	local shop = fresh()
	check("The Merchant no longer sells XP Tonics", select(1, Consumables.Buy(shop, "XPTonic", 1)) == false)
	local market = Market.Of(shop, os.time(), 1)
	local boosts = false
	for _, row in ipairs(market) do
		boosts = boosts or row.Id == "XPTonic" or row.Id == "PowerElixir"
	end
	check("The Daily Store (Market) sells no boosts", not boosts)
	Consumables.Grant(shop, "XPTonic", 1)
	check("A boost already in the stash still works", Consumables.Use(shop, "XPTonic", 0) == true)

	print(("ShopRulesTests done: %d passed, %d failed"):format(passed, failed))
end
