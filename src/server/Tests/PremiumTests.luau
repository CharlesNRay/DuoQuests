--[[
	PremiumTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > PremiumTests

	  require(game.ServerScriptService.Server.Tests.PremiumTests)()
]]

local function loadModules(override)
	if override then
		return override
	end
	local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	return {
		Premium = require(Shared.Premium), PremiumConfig = require(Shared.Config.Premium), ProfileTemplate = require(Shared.ProfileTemplate),
		Quests = require(Shared.Quests), Consumables = require(Shared.Consumables), Gear = require(Shared.Gear),
		QuestConfig = require(Shared.Config.Quests), Characters = require(Shared.Characters), SeasonRollover = require(Shared.SeasonRollover),
	}
end

return function(modulesOverride)
	local m = loadModules(modulesOverride)
	local Premium, Config, ProfileTemplate, Quests, Consumables, Gear = m.Premium, m.PremiumConfig, m.ProfileTemplate, m.Quests, m.Consumables, m.Gear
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

	local p = ProfileTemplate.New()
	check("Sunstones start at 0", Premium.Sunstones(p) == 0)
	check("Wishstones and Sunstones are separate balances", (p.Season.Currencies.Wishstones or 0) == 0 and Premium.AddSunstones(p, 50) == 50 and (p.Season.Currencies.Wishstones or 0) == 0)

	-- packs: the first purchase of each pack doubles it
	local q = ProfileTemplate.New()
	local ok1, r1 = Premium.AddPack(q, "Sun1")
	check("A pack adds its Sunstones plus a first-time bonus", ok1 and r1.Bonus == Config.Packs[1].FirstBonus and Premium.Sunstones(q) == Config.Packs[1].Sunstones + Config.Packs[1].FirstBonus)
	local before = Premium.Sunstones(q)
	local _, r2 = Premium.AddPack(q, "Sun1")
	check("The second purchase of the same pack has no bonus", r2.Bonus == 0 and Premium.Sunstones(q) == before + Config.Packs[1].Sunstones)
	local _, r3 = Premium.AddPack(q, "Sun2")
	check("Another pack still has its own first-time bonus", r3.Bonus == Config.Packs[2].FirstBonus)
	check("An unknown pack is refused", select(2, Premium.AddPack(q, "Nope")) == "BadPack")
	check("The pack list shows what the next purchase would add", Premium.Packs(q)[1].Bonus == 0 and Premium.Packs(q)[4].Bonus == Config.Packs[4].FirstBonus)

	-- nothing in the shop sells random rewards, Wishstones or tickets
	local clean = true
	for _, item in ipairs(Config.Items) do
		local g = item.Grants
		if g.Wishstones or g.Tickets then clean = false end
		for id in pairs(g.Items or {}) do
			if (id == "PetWish" or id == "SkillWish") and not item.Odds then clean = false end
		end
	end
	check("No shop item grants Wishstones, wish tickets only with their odds shown", clean)

	-- buying
	local s = ProfileTemplate.New()
	check("Buying without Sunstones is refused", select(2, Premium.Buy(s, "StarterPack")) == "NotEnough")
	check("An unknown item is refused", select(2, Premium.Buy(s, "Nope")) == "BadItem")
	Premium.AddSunstones(s, 5000)
	local tomesBefore, bagBefore = Consumables.Count(s, "SkillTome"), Gear.Cap(s)
	local ok, res = Premium.Buy(s, "StarterPack")
	check("The Starter Pack grants tomes, consumables and a bag upgrade", ok and Consumables.Count(s, "SkillTome") == tomesBefore + 5 and Consumables.Count(s, "GrandPetFood") >= 6 and Gear.Cap(s) > bagBefore)
	check("Buying spends Sunstones", Premium.Sunstones(s) == 5000 - res.Cost and res.Cost == 120)
	check("The Starter Pack is once per account", select(2, Premium.Buy(s, "StarterPack")) == "LimitReached")

	-- the enhanced starter pack is bigger than the first and costs more, also once per account
	local starter, enhanced
	for _, item in ipairs(Config.Items) do
		if item.Id == "StarterPack" then starter = item end
		if item.Id == "EnhancedStarter" then enhanced = item end
	end
	check("The Enhanced Starter Pack gives more and costs more", enhanced and enhanced.Cost > starter.Cost and enhanced.Grants.Items.SkillTome > starter.Grants.Items.SkillTome and enhanced.Grants.BagUpgrades > starter.Grants.BagUpgrades)
	local tomesE = Consumables.Count(s, "SkillTome")
	check("The Enhanced Starter Pack grants its tomes", select(1, Premium.Buy(s, "EnhancedStarter")) and Consumables.Count(s, "SkillTome") == tomesE + enhanced.Grants.Items.SkillTome)
	check("The Enhanced Starter Pack is once per account", select(2, Premium.Buy(s, "EnhancedStarter")) == "LimitReached")
	local hasLevelPack = false
	for _, item in ipairs(Config.Items) do if item.Id == "LevelPack" or item.Id == "PassBoost" then hasLevelPack = true end end
	check("The level-up pack and the +5 pass boost are gone", not hasLevelPack)

	-- the subclass pack waits for the subclass level, pops up once, then is listed in the shop
	local sub = ProfileTemplate.New()
	Premium.AddSunstones(sub, 5000)
	local function listed(profile, id)
		for _, row in ipairs(Premium.List(profile)) do
			if row.Id == id and not row.Hidden then return true end
		end
		return false
	end
	check("No subclass offer before the subclass level", Premium.Offer(sub) == nil and not listed(sub, "SubclassPack") and select(2, Premium.Buy(sub, "SubclassPack")) == "LimitReached")
	sub.Season.Level = 30
	local offer = Premium.Offer(sub)
	check("The subclass level pops the Subclass Pack up", offer ~= nil and offer.Id == "SubclassPack" and offer.Cost == 180)
	check("It is not in the shop list until the pop-up is closed", not listed(sub, "SubclassPack"))
	Premium.DismissOffer(sub, "SubclassPack")
	check("Closing the pop-up lists it in the shop", Premium.Offer(sub) == nil and listed(sub, "SubclassPack"))
	check("The Subclass Pack gives Skill Tomes", select(1, Premium.Buy(sub, "SubclassPack")) and Consumables.Count(sub, "SkillTome") == 10)
	check("The Subclass Pack is once per season", select(2, Premium.Buy(sub, "SubclassPack")) == "LimitReached")
	local buyFirst = ProfileTemplate.New()
	buyFirst.Season.Level = 30
	Premium.AddSunstones(buyFirst, 500)
	check("Buying from the pop-up needs no earlier close", select(1, Premium.Buy(buyFirst, "SubclassPack")) and Premium.Offer(buyFirst) == nil)
	-- the level 90 Advanced Class Pack
	check("No Advanced Class Pack before level 90", not listed(sub, "AdvancedClassPack") and select(2, Premium.Buy(sub, "AdvancedClassPack")) == "LimitReached")
	sub.Season.Level = 90
	local adv = Premium.Offer(sub)
	check("Level 90 pops the Advanced Class Pack up with its own title", adv ~= nil and adv.Id == "AdvancedClassPack" and adv.Title == "Level 90 reached!")
	Premium.AddSunstones(sub, 400)
	local tomesA = Consumables.Count(sub, "SkillTome")
	check("The Advanced Class Pack gives 15 Skill Tomes, once a season", select(1, Premium.Buy(sub, "AdvancedClassPack")) and Consumables.Count(sub, "SkillTome") == tomesA + 15 and select(2, Premium.Buy(sub, "AdvancedClassPack")) == "LimitReached")

	-- pass: premium, max-out, and the cheaper bundle
	local function cost(id)
		for _, item in ipairs(Config.Items) do if item.Id == id then return item.Cost end end
	end
	check("The bundle is cheaper than buying the pass and the max-out separately", cost("PassBundle") < cost("PremiumPass") + cost("PassMax") and cost("PassMax") > cost("PremiumPass"))
	local b1 = ProfileTemplate.New()
	Premium.AddSunstones(b1, 5000)
	check("Max-out lists before it is bought", listed(b1, "PassMax") and listed(b1, "PassBundle") and listed(b1, "PremiumPass"))
	local ok2 = Premium.Buy(b1, "PassBundle")
	local passB = Quests.Pass(b1)
	check("The bundle unlocks premium and maxes the pass", ok2 and passB.Premium and passB.Level == passB.MaxLevel)
	check("The bundle spent its price", Premium.Sunstones(b1) == 5000 - cost("PassBundle"))
	check("Nothing pass-related is sold afterwards", not listed(b1, "PassMax") and not listed(b1, "PassBundle") and not listed(b1, "PremiumPass"))
	local b2 = ProfileTemplate.New()
	Premium.AddSunstones(b2, 5000)
	Premium.Buy(b2, "PassMax")
	check("Max-out takes the pass to the top level without premium", Quests.Pass(b2).Level == Quests.Pass(b2).MaxLevel and not Quests.Pass(b2).Premium)
	check("The bundle is gone once the pass is maxed", not listed(b2, "PassBundle") and select(2, Premium.Buy(b2, "PassBundle")) == "LimitReached")
	check("The Premium Pass can still be bought alone afterwards", listed(b2, "PremiumPass") and select(1, Premium.Buy(b2, "PremiumPass")) and Quests.Pass(b2).Premium)
	local b3 = ProfileTemplate.New()
	Premium.AddSunstones(b3, 5000)
	Premium.Buy(b3, "PremiumPass")
	check("The bundle is gone once premium is owned, max-out stays", not listed(b3, "PassBundle") and listed(b3, "PassMax"))

	-- the Premium Pass covers the whole account; pass levels and claims stay per character
	local Characters = m.Characters
	b3 = ProfileTemplate.New()
	Premium.AddSunstones(b3, 5000)
	Characters.Create(b3, "Warrior")
	Characters.Create(b3, "Cleric")
	Characters.Select(b3, 1)
	Premium.Buy(b3, "PremiumPass")
	Quests.AddPassXP(b3, m.QuestConfig.Pass.XPPerLevel * 2)
	check("The buyer claims a premium level", (Quests.ClaimPass(b3, 1, "Premium")))
	Characters.Select(b3, 2)
	check("Another character has the Premium Pass too, and is not sold it again", Quests.Pass(b3).Premium and not listed(b3, "PremiumPass") and not listed(b3, "PassBundle") and select(2, Premium.Buy(b3, "PremiumPass")) == "LimitReached")
	check("...with its own pass level and claims", Quests.Pass(b3).Level == 0 and not Quests.Pass(b3).Rows[1].PremiumClaimed and select(2, Quests.ClaimPass(b3, 1, "Premium")) == "NotReached")
	check("...and can max out its own pass", listed(b3, "PassMax"))
	check("Deleting the character that bought it keeps the pass", Characters.Delete(b3, 1) and Quests.Pass(b3).Premium)
	m.SeasonRollover.Apply(b3, b3.Season.SeasonId + 1, 1)
	check("A new season needs a new Premium Pass", not Quests.Pass(b3).Premium and listed(b3, "PremiumPass"))
	-- the premium track's Sunstones pay once per account each season
	local sun = ProfileTemplate.New()
	Characters.Create(sun, "Warrior")
	Characters.Create(sun, "Cleric")
	Characters.Select(sun, 1)
	Quests.SetPremium(sun, true)
	local full = m.QuestConfig.Pass.MaxLevel * m.QuestConfig.Pass.XPPerLevel
	Quests.AddPassXP(sun, full)
	Quests.ClaimPass(sun, 10, "Premium")
	check("The first character gets the premium Sunstones", Premium.Sunstones(sun) == 15 and Quests.Pass(sun).Rows[10].PremiumReward.Sunstones == 15)
	Characters.Select(sun, 2)
	Quests.AddPassXP(sun, full)
	local row10, row20 = Quests.Pass(sun).Rows[10], Quests.Pass(sun).Rows[20]
	check("Another character is only shown the ones still unpaid", row10.PremiumReward.Sunstones == nil and not row10.PremiumClaimed and row20.PremiumReward.Sunstones == 20)
	local stones = sun.Season.Currencies.Wishstones or 0
	local okSun, got = Quests.ClaimPass(sun, 10, "Premium")
	check("...and still gets the rest of that level", okSun and got.Sunstones == 0 and Premium.Sunstones(sun) == 15 and sun.Season.Currencies.Wishstones > stones)
	Quests.ClaimAllPass(sun)
	check("...the unpaid ones and its own free track's 50", Premium.Sunstones(sun) == 75 + 50)
	Characters.Delete(sun, 1)
	Characters.Create(sun, "Warrior")
	Characters.Select(sun, 2)
	Quests.AddPassXP(sun, full)
	Quests.ClaimAllPass(sun)
	check("A remade character gets no premium Sunstones again", Premium.Sunstones(sun) == 125 + 50)
	sun.Permanent.Premium.PassSunstones = nil -- a save from before the ledger, with levels already claimed
	check("An older save's claims count as paid", Quests.Pass(sun).Premium and sun.Permanent.Premium.PassSunstones.Paid["30"] == true and sun.Permanent.Premium.PassSunstones.Paid["9"] == nil)
	m.SeasonRollover.Apply(sun, sun.Season.SeasonId + 1, 1)
	Quests.SetPremium(sun, true)
	Quests.AddPassXP(sun, full)
	Quests.ClaimAllPass(sun)
	check("A new season pays them again", Premium.Sunstones(sun) == 175 + 125)

	-- players Roblox restricts from paid random items: nothing that brings wishes is sold
	local region = ProfileTemplate.New()
	Premium.AddSunstones(region, 5000)
	Premium.RestrictRandom(region, true)
	check("Restricted players are not offered the pass items", not listed(region, "PremiumPass") and not listed(region, "PassMax") and not listed(region, "PassBundle") and listed(region, "BoostBundle"))
	check("...and cannot buy them", select(2, Premium.Buy(region, "PremiumPass")) == "NotInRegion" and select(2, Premium.Buy(region, "PassBundle")) == "NotInRegion" and Premium.Sunstones(region) == 5000)
	check("Restricted players are not offered wish tickets", not listed(region, "PetWish10") and not listed(region, "PetWish1"))
	check("...and cannot buy them", select(2, Premium.Buy(region, "PetWish1")) == "NotInRegion" and Premium.Sunstones(region) == 5000)
	for _, item in ipairs(Config.Items) do
		local items = item.Grants.Items or {}
		if items.PetWish or items.SkillWish then
			check(item.Id .. " brings wishes, so it shows odds and counts as random", item.Odds ~= nil and Premium.IsRandom(item))
		end
	end
	Premium.RestrictRandom(region, false)
	check("...allowed again once Roblox says so", (Premium.Buy(region, "PremiumPass")))

	-- wish tickets (2026-12-09): odds shown before purchase, tickets land in the stash
	local buyer = ProfileTemplate.New()
	Premium.AddSunstones(buyer, 1000)
	local rows = {}
	for _, row in ipairs(Premium.List(buyer)) do
		rows[row.Id] = row
	end
	check("Wish rows show the odds", rows.PetWish10.OddsText ~= nil and rows.PetWish10.OddsText:find("Legendary 4%%", 1) ~= nil and rows.SkillWish1 == nil and rows.BoostBundle.OddsText == nil) -- (skill wishes retired 2026-12-28)
	check("Pet odds name the Legendary pity", rows.PetWish1.OddsText:find("Legendary every 90", 1, true) ~= nil)
	local before = buyer.Season.Stash.PetWish or 0
	check("10 Pet Wishes can be bought", (Premium.Buy(buyer, "PetWish10")))
	check("...and give 10 tickets for 540", (buyer.Season.Stash.PetWish or 0) == before + 10 and Premium.Sunstones(buyer) == 460)
	check("...again and again (no limit)", (Premium.Buy(buyer, "PetWish1")) and Premium.Sunstones(buyer) == 400 and select(2, Premium.Buy(buyer, "PetWish10")) == "NotEnough")

	-- older saves: the flag sat on the character that bought it
	local old = ProfileTemplate.New()
	local other = ProfileTemplate.New().Season
	other.Pass = { XP = 0, Claimed = {}, PremiumClaimed = {}, Premium = true }
	old.Permanent.Slots = { { ClassId = "Warrior", Key = 1, Season = other } }
	check("An older save's pass on another character covers the account", Quests.Pass(old).Premium and other.Pass.Premium == nil)
	Quests.SetPremium(old, false)
	check("...and can be turned off (test cheat)", not Quests.Pass(old).Premium)
	local stale = ProfileTemplate.New()
	local past = ProfileTemplate.New().Season
	past.SeasonId = stale.Season.SeasonId - 1
	past.Pass = { XP = 0, Premium = true }
	stale.Permanent.Slots = { { ClassId = "Warrior", Key = 1, Season = past } }
	check("A pass from an earlier season does not count", not Quests.Pass(stale).Premium)

	local counts = Consumables.Count(s, "PetFood")
	Premium.Buy(s, "BoostBundle")
	Premium.Buy(s, "BoostBundle")
	check("The Boost Bundle can be bought again and again", Consumables.Count(s, "PetFood") == counts + 20)

	-- season limits reset with the season; the account-wide purchase and Sunstones stay
	local fresh = ProfileTemplate.NewSeasonData(2)
	s.Season = fresh
	local subRow
	for _, row in ipairs(Premium.List(s)) do if row.Id == "BagPack" then subRow = row end end
	check("Season-limited items are available again next season", subRow ~= nil and subRow.Left == subRow.Max)
	check("Sunstones and account purchases survive the season reset", Premium.Sunstones(s) > 0 and select(2, Premium.Buy(s, "StarterPack")) == "LimitReached")

	local rows = Premium.List(ProfileTemplate.New())
	check("The shop lists every item with its price", #rows == #Config.Items and rows[1].Cost == Config.Items[1].Cost)

	print(("PremiumTests done: %d passed, %d failed"):format(passed, failed))
end
