--[[
	WishingTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > WishingTests
	  require(game.ServerScriptService.Server.Tests.WishingTests)()
]]

local function loadModules(override)
	if override then
		return override
	end
	local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	return {
		Wishing = require(Shared.Wishing), Consumables = require(Shared.Consumables), ProfileTemplate = require(Shared.ProfileTemplate),
		Pets = require(Shared.Pets), PetConfig = require(Shared.Config.Pets), Abilities = require(Shared.Config.Abilities),
	}
end

return function(modulesOverride)
	local m = loadModules(modulesOverride)
	local Wishing, Consumables, ProfileTemplate, Pets, PetConfig = m.Wishing, m.Consumables, m.ProfileTemplate, m.Pets, m.PetConfig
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
	local function seeded(seed)
		local state = seed
		return function()
			state = (state * 1103515245 + 12345) % 2147483648
			return state / 2147483648
		end
	end

	local profile = ProfileTemplate.New()
	local ok, reason = Wishing.Wish(profile, "Pet", "Blaze", "Currency", 1, seeded(1))
	check("A wish you cannot afford fails and spends nothing", ok == false and reason == "NotEnough" and (profile.Season.Currencies.Wishstones or 0) == 0)
	check("An unknown banner is refused", select(2, Wishing.Wish(profile, "Pet", "Starlit", "Currency", 1, seeded(1))) == "UnknownTier")
	check("Bad arguments are refused", select(2, Wishing.Wish(profile, "Pet", "Blaze", "Currency", 3, seeded(1))) == "BadArgs" and select(2, Wishing.Wish(profile, "Nope", "Meadow", "Ticket", 1)) == "BadArgs")

	profile.Season.Currencies.Wishstones = 10
	ok, reason = Wishing.Wish(profile, "Pet", "Blaze", "Currency", 1, seeded(2))
	check("A Wishstone pet wish works and charges Wishstones", ok == true and profile.Season.Currencies.Wishstones == 4 and #reason.Results == 1)
	check("The pet is owned afterwards", profile.Permanent.Pets[reason.Results[1].Id] == true)

	Consumables.Grant(profile, "PetWish", 12)
	ok, reason = Wishing.Wish(profile, "Pet", "Blaze", "Ticket", 10, seeded(3))
	check("A ten-pull with tickets spends ten tickets", ok == true and Consumables.Count(profile, "PetWish") == 2 and #reason.Results == 10)
	local best = 0
	for _, row in ipairs(reason.Results) do
		best = math.max(best, ({ Common = 1, Rare = 2, Epic = 3, Legendary = 4 })[row.Rarity])
	end
	check("A ten-pull always has a Rare or better (pity)", best >= 2)

	-- hard pity: with terrible luck (always rolls the top of the table = Epic odds at the end) pity still bites
	local p2 = ProfileTemplate.New()
	p2.Season.HighestStage = 100
	Consumables.Grant(p2, "PetWish", 200)
	local sinceRare, worstGap, gap = 0, 0, 0
	local rareOrBetter = 0
	for i = 1, 200 do
		local good, data = Wishing.Wish(p2, "Pet", "Blaze", "Ticket", 1, function() return 0.0 end) -- rolls Common first
		local row = data.Results[1]
		if row.Rarity ~= "Common" then
			rareOrBetter += 1
			worstGap = math.max(worstGap, gap)
			gap = 0
		else
			gap += 1
		end
	end
	check("Pity: never more than 9 wishes in a row without a Rare+", worstGap <= 9 and rareOrBetter >= 15)

	-- banners: a Legendary pull is one of the banner's two featured pets
	local bp = ProfileTemplate.New()
	Consumables.Grant(bp, "PetWish", 400)
	local legends, offBanner = {}, 0
	for i = 1, 400 do
		local _, bd = Wishing.Wish(bp, "Pet", "Lights", "Ticket", 1, seeded(500 + i))
		local row = bd.Results[1]
		if row.Rarity == "Legendary" then
			legends[row.Id] = (legends[row.Id] or 0) + 1
			if row.Id ~= "Aurora" and row.Id ~= "Stormhorn" then offBanner += 1 end
		end
	end
	check("A banner's Legendary pulls are only its two featured pets, and both come up", offBanner == 0 and (legends.Aurora or 0) > 0 and (legends.Stormhorn or 0) > 0)
	local banners = Wishing.Info(bp, "Pet").Tiers
	check("Pet wishes are two banners with two featured Legendary pets each", #banners == 2 and #banners[1].Featured == 2 and #banners[2].Featured == 2)
	local allLegendary = true
	for _, b in ipairs(banners) do
		for _, id in ipairs(b.Featured) do
			allLegendary = allLegendary and PetConfig.Defs[id] ~= nil and PetConfig.Defs[id].Rarity == "Legendary" and PetConfig.Defs[id].Wish == true
		end
	end
	check("Every featured pet is a wishable Legendary", allLegendary)

	-- duplicates become pet XP
	local p3 = ProfileTemplate.New()
	p3.Season.HighestStage = 100
	for id, def in pairs(PetConfig.Defs) do
		if def.Wish then
			p3.Permanent.Pets = p3.Permanent.Pets or {}
			p3.Permanent.Pets[id] = true
		end
	end
	Consumables.Grant(p3, "PetWish", 3)
	local _, d = Wishing.Wish(p3, "Pet", "Blaze", "Ticket", 1, seeded(9))
	check("A duplicate pet is banked as a copy", d.Results[1].New == false and (d.Results[1].Copies or 0) >= 1 and Pets.Rank(p3, d.Results[1].Id) == 1)

	-- skills: retired 2026-12-28 (they unlock with progress, SkillUnlocks)
	local sp = ProfileTemplate.New()
	sp.Season.Currencies.Wishstones = 500
	Consumables.Grant(sp, "SkillWish", 3)
	local sok, sreason = Wishing.Wish(sp, "Skill", "Arcane", "Currency", 1, seeded(5))
	check("Skill wishes are refused and spend nothing", sok == false and sreason == "BadArgs" and sp.Season.Currencies.Wishstones == 500)
	check("Skill wishes are refused with tickets too", select(1, Wishing.Wish(sp, "Skill", "Arcane", "Ticket", 1, seeded(5))) == false)

	print(("WishingTests done: %d passed, %d failed"):format(passed, failed))
end
