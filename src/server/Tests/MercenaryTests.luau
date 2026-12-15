--[[
	MercenaryTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > MercenaryTests

	  require(game.ServerScriptService.Server.Tests.MercenaryTests)()

	Mercenaries (docs/MERCENARIES.md): the board, hiring, the roster, feeding gear, quality, skill ranks, starters from
	old companions, who fills the party seats, edit rights, gear quality in fights, and the exploit checklist.
]]

local function loadModules(override)
	if override then
		return override
	end
	local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	return {
		Mercenaries = require(Shared.Mercenaries), MercConfig = require(Shared.Config.Mercenaries), Party = require(Shared.Party),
		ProfileTemplate = require(Shared.ProfileTemplate), Gear = require(Shared.Gear), StatCalc = require(Shared.Combat.StatCalc),
		DataSafety = require(Shared.Util.DataSafety), Bonds = require(Shared.Bonds),
	}
end

return function(modulesOverride)
	local m = loadModules(modulesOverride)
	local Mercs, Config, Party, ProfileTemplate, Gear, StatCalc, DataSafety, Bonds =
		m.Mercenaries, m.MercConfig, m.Party, m.ProfileTemplate, m.Gear, m.StatCalc, m.DataSafety, m.Bonds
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

	local DAY = 86400
	local now = 20000 * DAY + 3600
	local function hero(level, stage)
		local p = ProfileTemplate.New()
		p.Season.Level = level or 20
		p.Season.HighestStage = stage or 30
		p.Season.Currencies.Gold = 0
		Mercs.State(p).Salt = 12345
		return p
	end

	------------------------------------------------------------ board
	local p = hero()
	local board = Mercs.Board(p, now)
	check("The board has BoardSize offers", #board.Offers == Config.BoardSize)
	local classes, distinct = {}, true
	for _, offer in ipairs(board.Offers) do
		distinct = distinct and not classes[offer.ClassId]
		classes[offer.ClassId] = true
	end
	check("Offers on one board are different classes", distinct)
	local firstName, firstClass = board.Offers[1].Name, board.Offers[1].ClassId
	check("Looking again the same day shows the same board", Mercs.Board(p, now + 3000) == board)
	Mercs.State(p).Board = nil -- as if the board were lost: it is rebuilt the same (no reroll by rejoining)
	local again = Mercs.Board(p, now)
	check("The same hero, day and refresh count roll the same offers", again.Offers[1].Name == firstName and again.Offers[1].ClassId == firstClass)
	check("The first refresh of the day is free", Mercs.RefreshPrice(p, now) == 0 and Mercs.Refresh(p, now) == true)
	local price2 = Mercs.RefreshPrice(p, now)
	check("The second costs gold", price2 > 0)
	local before = Mercs.Board(p, now).Offers[1].Name
	check("...refused without it (board kept)", select(2, Mercs.Refresh(p, now)) == "NotEnoughGold" and Mercs.Board(p, now).Offers[1].Name == before)
	check("A new day gives a new free board", Mercs.Board(p, now + DAY).Day == (now + DAY) // DAY and Mercs.RefreshPrice(p, now + DAY) == 0)
	local t = now + DAY

	------------------------------------------------------------ hiring
	check("Hiring without gold is refused and keeps the offer", select(2, Mercs.Hire(p, 1, t)) == "NotEnoughGold" and #Mercs.Board(p, t).Offers == Config.BoardSize)
	p.Season.Currencies.Gold = 0 / 0
	check("NaN gold buys nothing", select(2, Mercs.Hire(p, 1, t)) == "NotEnoughGold")
	p.Season.Currencies.Gold = 1e12
	check("Bad offer numbers are refused", select(2, Mercs.Hire(p, 99, t)) == "BadOffer" and select(2, Mercs.Hire(p, "1", t)) == "BadOffer" and select(2, Mercs.Hire(p, 0 / 0, t)) == "BadOffer")
	local offer = Mercs.Board(p, t).Offers[1]
	local cost = Mercs.HirePrice(p, offer)
	local ok, merc = Mercs.Hire(p, 1, t)
	check("Hiring pays the price, takes the offer off the board", ok and p.Season.Currencies.Gold == 1e12 - cost and #Mercs.Board(p, t).Offers == Config.BoardSize - 1)
	check("The merc is the offer (class, quality, pet) with a fresh id", merc.ClassId == offer.ClassId and merc.Quality == offer.Quality and merc.PetId == offer.PetId and merc.Id == "m1")
	check("A hired merc joins the party when there is room", table.find(Mercs.State(p).Party, merc.Id) ~= nil)
	check("Its bond key is its id (names can repeat)", merc.BondKey == "m:m1")
	check("Quality starts inside its rarity's range", merc.Quality >= Config.Rarities[merc.Rarity].Quality[1] - 1e-9 and merc.Quality <= Config.Rarities[merc.Rarity].Quality[2] + 1e-9)
	for _ = 1, Config.RosterSize - 1 do
		if #Mercs.Board(p, t).Offers == 0 then
			Mercs.Refresh(p, t)
		end
		Mercs.Hire(p, 1, t)
	end
	if #Mercs.Board(p, t).Offers == 0 then
		Mercs.Refresh(p, t)
	end
	check("The roster stops at RosterSize", #Mercs.State(p).Order == Config.RosterSize and select(2, Mercs.Hire(p, 1, t)) == "RosterFull")
	check("The party holds at most PartySize", #Mercs.State(p).Party == Config.PartySize)
	check("Ids are never reused after a dismiss", Mercs.Dismiss(p, "m2") and Mercs.Get(p, "m2") == nil)
	Mercs.Refresh(p, t)
	local _, hired = Mercs.Hire(p, 1, t)
	check("...the next hire gets a new id", hired and hired.Id ~= "m2")
	check("Dismissing an unknown merc is refused", select(2, Mercs.Dismiss(p, "m999")) == "NoMerc" and select(2, Mercs.Dismiss(p, 5)) == "NoMerc")

	------------------------------------------------------------ party list
	local ids = Mercs.State(p).Order
	check("Party list: duplicates refused", select(2, Mercs.SetParty(p, { ids[1], ids[1] })) == "BadList")
	check("Party list: unknown ids refused", select(2, Mercs.SetParty(p, { "m999" })) == "BadList")
	check("Party list: too many refused", select(2, Mercs.SetParty(p, { ids[1], ids[2], ids[3], ids[4] })) == "BadList")
	check("Party list: non-strings refused", select(2, Mercs.SetParty(p, { 1 })) == "BadList" and select(2, Mercs.SetParty(p, "m1")) == "BadList")
	check("Party list: empty is allowed (fewer heroes)", Mercs.SetParty(p, {}) and #Mercs.PartyList(p) == 0)
	Mercs.SetParty(p, { ids[1], ids[2] })

	------------------------------------------------------------ skills
	local mm = Mercs.Get(p, ids[1])
	local own = {}
	for id in pairs(mm.Owned) do
		table.insert(own, id)
	end
	table.sort(own)
	check("A bar needs 4 skills", select(2, Mercs.SetLoadout(p, mm.Id, { own[1] })) == "NeedFullLoadout")
	check("Skills it does not own are refused", select(1, Mercs.SetLoadout(p, mm.Id, { "Fireball", "Smite", "Taunt", "Snare" })) == false)
	check("Its own skills make a bar", Mercs.SetLoadout(p, mm.Id, { own[1], own[2], own[3], own[4] }) == true)
	check("Ranking a skill it does not own is refused", select(2, Mercs.RankSkill(p, mm.Id, "NotASkill")) == "NotOwned")
	for _ = 1, Config.MaxSkillRank do
		Mercs.RankSkill(p, mm.Id, own[1])
	end
	check("Skill ranks stop at MaxSkillRank", mm.Ranks[own[1]] == Config.MaxSkillRank and select(2, Mercs.RankSkill(p, mm.Id, own[1])) == "MaxRank")

	------------------------------------------------------------ quality and feeding
	local q0 = mm.Quality
	check("Raising quality adds a step", Mercs.RaiseQuality(p, mm.Id) == true and math.abs(mm.Quality - math.min(Mercs.Cap(mm), q0 + Config.QualityStep)) < 1e-6)
	for _ = 1, 200 do
		Mercs.RaiseQuality(p, mm.Id)
	end
	check("Quality stops at its rarity's cap", mm.Quality == Mercs.Cap(mm) and select(2, Mercs.RaiseQuality(p, mm.Id)) == "AtCap")
	local other = Mercs.Get(p, ids[2])
	other.Quality = 0.5
	local stage = p.Season.HighestStage
	Gear.Grant(p, stage, { Slot = "Weapon", Rarity = "Rare", Roll = 1 })
	Gear.Grant(p, stage, { Slot = "Helmet", Rarity = "Rare", Roll = 1 })
	local bagItems = p.Season.Equipment.Inventory
	local lockedId, freeId = bagItems[#bagItems - 1].Id, bagItems[#bagItems].Id
	Gear.SetLocked(p, lockedId, true)
	local goldBefore = p.Season.Currencies.Gold
	check("Locked gear cannot be fed", select(2, Mercs.Feed(p, other.Id, { lockedId })) == "NothingFed" and other.Quality == 0.5)
	local okFeed, fedInfo = Mercs.Feed(p, other.Id, { freeId, freeId, "nope" })
	check("Feeding takes the piece once, adds quality, pays no gold", okFeed and fedInfo.Fed == 1 and other.Quality > 0.5 and p.Season.Currencies.Gold == goldBefore)
	local stillThere = false
	for _, item in ipairs(bagItems) do
		stillThere = stillThere or item.Id == freeId
	end
	check("...the piece is gone from the bag (cannot be sold after)", not stillThere and select(2, Gear.Sell(p, freeId)) == "NotFound")
	p.Season.Equipment.Equipped.Weapon = { Id = "worn1", Slot = "Weapon", Rarity = "Rare", Power = stage, Roll = 1 }
	check("Worn gear cannot be fed", select(2, Mercs.Feed(p, other.Id, { "worn1" })) == "NothingFed" and p.Season.Equipment.Equipped.Weapon ~= nil)
	check("Feeding a junk list is refused", select(2, Mercs.Feed(p, other.Id, {})) == "BadList" and select(2, Mercs.Feed(p, other.Id, "g1")) == "BadList")
	for _ = 1, 60 do
		Gear.Grant(p, stage + 200, { Slot = "Armor", Rarity = "Legendary", Roll = 1 })
	end
	local feedIds = {}
	for _, item in ipairs(bagItems) do
		if not item.Locked then
			table.insert(feedIds, item.Id)
		end
	end
	Mercs.Feed(p, other.Id, feedIds)
	check("Feeding never goes past the cap (the rest stays in the bag)", other.Quality <= Mercs.Cap(other) + 1e-9 and #bagItems > 1)

	------------------------------------------------------------ prices
	local early, late = hero(20, 10), hero(100, 200)
	check("Prices grow with the hero's furthest stage", Mercs.Price(late, 10) > Mercs.Price(early, 10) * 5)

	------------------------------------------------------------ starters from old companions
	local old = hero(35, 40)
	old.Season.ClassId = "Warrior"
	local seed = {
		{ ClassId = "Cleric", Name = "Mira", GhostLoadout = { "Heal", "Blessing", "Smite", "Purify" }, History = { {} }, Owned = { Heal = true, Blessing = true, Smite = true, Purify = true } },
		{ ClassId = "Mage", Name = "Ilsa", GhostLoadout = {}, History = {} },
	}
	Mercs.Ensure(old, seed)
	local starters = Mercs.PartyList(old)
	check("Old companions become starter mercs (names kept)", #starters == 2 and starters[1].Name == "Mira" and starters[2].Name == "Ilsa" and starters[1].Starter == true)
	check("...with their bond keys (Season 1 bonds kept)", starters[1].BondKey == "c:Mira" and Bonds.KeyOf({ Id = "-1001", Name = "x", Snapshot = { BondKey = "c:Mira" } }) == "c:Mira")
	check("...and a bar the player had edited", starters[1].Loadout and starters[1].Loadout[1] == "Heal")
	check("Starters are made once", Mercs.Ensure(old, seed) and #Mercs.State(old).Order == 2)
	local fresh = hero(5, 3)
	Mercs.Ensure(fresh)
	local freshClasses = {}
	for _, s in ipairs(Mercs.PartyList(fresh)) do
		freshClasses[s.ClassId] = true
	end
	check("A new hero gets 3 starters of other classes", #Mercs.PartyList(fresh) == 3 and not freshClasses[fresh.Season.ClassId])

	------------------------------------------------------------ party seats
	local A, B = 501, 502
	local pa, pb = hero(40, 50), hero(8, 9)
	pa.Season.Currencies.Gold, pb.Season.Currencies.Gold = 1e12, 1e12
	local party = Party.NewOpen("pm", 1, A, 0)
	Party.RefreshSnapshot(party, A, "A", pa, 0)
	Party.OnlineTick(party, { { UserId = A, Name = "A", Profile = pa } }, 1, 10)
	check("A solo hero's mercs fill the 3 seats", party.Companions and #party.Companions == 3 and party.Companions[1].MercId ~= nil and party.MercOwner == tostring(A))
	check("The seat fights at the merc's quality", party.Companions[1].GearScale == Mercs.PartyList(pa)[1].Quality)
	check("Seats are at the hero's level", party.Companions[1].Level == 40)
	Party.AddMember(party, B, "B", pb, 20)
	check("A friend takes a merc's seat", #party.Companions == 2)
	Party.OnlineTick(party, { { UserId = A, Name = "A", Profile = pa }, { UserId = B, Name = "B", Profile = pb } }, 2, 30)
	check("The first owner's mercs stay until someone else presses the button", party.MercOwner == tostring(A) and #party.Companions == 2 and party.Companions[1].Level == 40)
	check("Use my mercenaries: B's mercs take the seats", Party.UseMercs(party, B, pb, 40) == true and party.MercOwner == tostring(B))
	check("...at B's level, not the party's best (no boosting a weak hero)", party.Companions[1].Level == 8)
	check("...a quick switch back waits for the cooldown", select(2, Party.UseMercs(party, A, pa, 50)) == "Cooldown")
	check("...and pressing it again for yourself does nothing", select(2, Party.UseMercs(party, B, pb, 200)) == "AlreadyYours")
	check("A stranger cannot press it", select(2, Party.UseMercs(party, 999, pa, 200)) == "NotMember")
	local bar = table.clone(party.Companions[1].GhostLoadout)
	check("A cannot edit B's merc", select(2, Party.SetGhostLoadout(party, A, party.Companions[1].UserId, bar, 60)) == "NotYourMerc")
	check("A cannot attune B's merc", select(2, Party.SetGhostAttune(party, A, party.Companions[1].UserId, bar[1], "Fire")) == "NotYourMerc")
	bar[1], bar[2] = bar[2], bar[1]
	check("B can edit their own merc", Party.SetGhostLoadout(party, B, party.Companions[1].UserId, bar, 60) == true)
	local editedId = party.Companions[1].MercId
	Party.OnlineTick(party, { { UserId = A, Name = "A", Profile = pa }, { UserId = B, Name = "B", Profile = pb } }, 3, 70)
	check("...and the edit is kept on B's merc record", Mercs.Get(pb, editedId).Loadout and Mercs.Get(pb, editedId).Loadout[1] == bar[1])
	-- B goes offline: B's mercs keep their seats as snapshots (A does not rebuild them from A's roster)
	Party.OnlineTick(party, { { UserId = A, Name = "A", Profile = pa } }, 4, 80)
	check("An offline owner's mercs keep the seats", party.MercOwner == tostring(B) and party.Companions[1].Level == 8)
	Party.Claim(party, B, pb)
	Party.RemoveMember(party, B)
	check("When the owner leaves, their mercs leave too", party.MercOwner == nil and party.Companions == nil)
	Party.OnlineTick(party, { { UserId = A, Name = "A", Profile = pa } }, 5, 90)
	check("...and the next online member's mercs fill in", party.MercOwner == tostring(A) and #party.Companions == 3 and party.Companions[1].Level == 40)

	------------------------------------------------------------ second pet (2026-12-15)
	local everyHasTwo = true
	for _, merc in pairs(Mercs.State(pa).Roster) do
		everyHasTwo = everyHasTwo and merc.Pet2Id ~= nil and merc.Pet2Id ~= merc.PetId
	end
	check("Every merc has a second pet, not the same as its first", everyHasTwo)
	check("Without a second pet slot the seat has no second pet", party.Companions[1].Pet2Id == nil and Mercs.Rows(pa, 90).Pet2Slot == false)
	pa.Permanent.Passes = { VIP = true }
	Party.OnlineTick(party, { { UserId = A, Name = "A", Profile = pa } }, 6, 100)
	check("With the slot (VIP) the seat brings its second pet", party.Companions[1].Pet2Id ~= nil and party.Companions[1].Pet2Id == Mercs.Get(pa, party.Companions[1].MercId).Pet2Id and Mercs.Rows(pa, 100).Pet2Slot == true)
	pa.Permanent.Passes = {}
	Party.OnlineTick(party, { { UserId = A, Name = "A", Profile = pa } }, 7, 110)
	check("Losing the slot takes it away again (kept on the merc, shown locked)", party.Companions[1].Pet2Id == nil and Mercs.Get(pa, party.Companions[1].MercId).Pet2Id ~= nil)

	------------------------------------------------------------ gear quality in fights
	local gear = { Weapon = { Id = "w", Slot = "Weapon", Rarity = "Epic", Power = 60, Roll = 1 }, Armor = { Id = "a", Slot = "Armor", Rarity = "Epic", Power = 60, Roll = 1 } }
	local full = StatCalc.NewPartyMember("x", "X", "Warrior", 40, { Equipped = gear })
	local half = StatCalc.NewPartyMember("y", "Y", "Warrior", 40, { Equipped = gear, GearScale = 0.5 })
	local none = StatCalc.NewPartyMember("z", "Z", "Warrior", 40, {})
	check("Gear at quality 0.5 gives about half its stats", half.Stats.Attack < full.Stats.Attack and math.abs((half.Stats.Attack - none.Stats.Attack) - 0.5 * (full.Stats.Attack - none.Stats.Attack)) < 1e-6 * full.Stats.Attack + 1e-6)
	check("Quality does not change the gear item itself", gear.Weapon.Power == 60 and gear.Weapon.Roll == 1)

	------------------------------------------------------------ lists with holes (a remote can deliver them)
	local holey = {}
	holey[2], holey[3], holey[4] = own[2], own[3], own[4]
	check("A merc bar with a hole is refused", select(1, Mercs.SetLoadout(p, mm.Id, holey)) == false)
	local extraKey = { own[1], own[2], own[3], own[4], x = "y" }
	Mercs.SetLoadout(p, mm.Id, extraKey)
	check("A merc bar with extra keys is saved without them", mm.Loadout.x == nil and #DataSafety.Problems(mm) == 0)
	local ghostParty = Party.NewOpen("ph", 1, 701, 0)
	local gp = hero(12, 10)
	Party.RefreshSnapshot(ghostParty, 701, "G", gp, 0)
	local gh = {}
	local starters = gp.Season.Loadouts[gp.Season.ClassId]
	gh[2], gh[3], gh[4] = starters[2], starters[3], starters[4]
	check("A ghost bar with a hole is refused (party record stays savable)", select(1, Party.SetGhostLoadout(ghostParty, 701, 701, gh, 5)) == false and #DataSafety.Problems(ghostParty) == 0)

	------------------------------------------------------------ saving
	check("A hero with a full roster saves cleanly", #DataSafety.Problems(p) == 0)
	check("A hero with starters saves cleanly", #DataSafety.Problems(old) == 0)
	check("A party record with merc seats saves cleanly", #DataSafety.Problems(party) == 0)

	print(("MercenaryTests done: %d passed, %d failed"):format(passed, failed))
end
