--[[
	Premium (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Premium

	TWO CURRENCIES
	  Wishstones (blue)  the wishing currency. EARNED ONLY (stage clears, quests, pass, daily). Never sold for Robux.
	  Sunstones  (orange) the premium currency. Bought with Robux (Packs below) and spent in the Premium shop (Items below).

	WHY THIS SPLIT: Roblox treats random rewards bought directly OR INDIRECTLY with Robux (gems, tickets, keys...) as "paid
	random items", which are restricted in some regions and need odds shown. Sunstones therefore never buy wishes, tickets,
	Wishstones or anything random. Every shop item below has FIXED contents, so it is the same for every player and region.
	The season pass tracks do pay Wishstones and wish tickets, so the pass items (Premium, PassMax) are not sold to players
	Roblox flags as restricted (PremiumService.SyncPolicy -> Premium.RestrictRandom).

	  Packs    Robux -> Sunstones. ProductId is the Developer Product id (0 until it exists in the creator dashboard).
	           FirstBonus: the first time a player buys that pack they get this many extra Sunstones.
	  Items    the Premium shop. { Id, Name, Text, Cost (Sunstones), Limit, Grants }
	           Tag    optional label on the row ("BEST VALUE", "SAVE 10%")
	           Offer  "Subclass" = hidden until the player reaches the subclass level and has seen the pop-up for it;
	                  "Level" = the same at OfferLevel (the Advanced Class Pack at 90). Title = the pop-up's heading
	           Limit  nil = unlimited | { Per = "Account" | "Season", Count = n }
	           Grants any of: SkillPicks = n, Items = { [consumableId] = n }, PassMax = true (season pass straight to the top level),
	                  BagUpgrades = n, Premium = true (the premium pass track)

	Every number is a PLACEHOLDER to be tuned.
]]

return {
	-- One-time Robux purchases (Game Passes). GamePassId is 0 until the pass exists in the creator dashboard.
	-- Perks are permanent and checked with Passes.Perks(profile). Every number is a PLACEHOLDER to be tuned.
	Passes = {
		VIP = {
			Id = "VIP", Name = "VIP Pass", Robux = 499, GamePassId = 2101996470,
			Text = "A second pet slot (its stat bonuses count too), +25% gold, 20 more bag slots and 2 more dungeon keys a day.",
			Perks = { GoldGain = 0.25, BagSlots = 20, DungeonKeys = 2, PetSlots = 1 }, -- no XP bonus (owner, 2026-11-24): the pet slot is the selling point
		},
		-- sold on the main menu (a locked third card) and in the Store
		CharacterSlots = {
			Id = "CharacterSlots", Name = "Extra Character Slots", Robux = 149, GamePassId = 2102236400,
			Text = "2 more character slots (4 in all): play two more classes, each with its own level, gear and progress.",
			Perks = { CharacterSlots = 2 },
		},
		-- owner 2026-12-01: more slots for more Robux. Sold after the first slot pass (the menu offers the next one you lack);
		-- GamePassId 0 = "coming soon" until the owner makes the pass in the Creator Dashboard
		CharacterSlots2 = {
			Id = "CharacterSlots2", Name = "Even More Character Slots", Robux = 299, GamePassId = 0,
			Text = "2 more character slots (6 in all, one for every class), each with its own level, gear and progress.",
			Perks = { CharacterSlots = 2 },
		},
	},

	-- PLAYTEST (owner 2026-11-28): Sunstones live in the save, and the saves are wiped at launch (Config/DataStores
	-- Prefix), so a tester's bought Sunstones would be lost. false = the packs show "not during the playtest" and cannot
	-- be bought (a purchase already made is still granted). Set true at launch.
	PacksForSale = false,
	Packs = {
		{ Id = "Sun1", Name = "Handful of Sunstones", Sunstones = 80, Robux = 79, FirstBonus = 80, ProductId = 3735896385 },
		{ Id = "Sun2", Name = "Pouch of Sunstones", Sunstones = 420, Robux = 399, FirstBonus = 420, ProductId = 3735896525 },
		{ Id = "Sun3", Name = "Chest of Sunstones", Sunstones = 900, Robux = 799, FirstBonus = 900, ProductId = 3735896614 },
		{ Id = "Sun4", Name = "Vault of Sunstones", Sunstones = 2000, Robux = 1699, FirstBonus = 2000, ProductId = 3735896758 },
	},

	Items = {
		{
			Id = "StarterPack", Name = "Starter Pack", Limit = { Per = "Account", Count = 1 }, Cost = 120,
			Text = "2 free skill picks, 5 XP Tonics, 3 Power Elixirs, 3 Grand Pet Foods and a bigger bag.",
			Grants = { SkillPicks = 2, BagUpgrades = 1, Items = { XPTonic = 5, PowerElixir = 3, GrandPetFood = 3 } },
		},
		{
			Id = "EnhancedStarter", Name = "Enhanced Starter Pack", Tag = "BEST VALUE", Limit = { Per = "Account", Count = 1 }, Cost = 450,
			Text = "4 free skill picks, 15 XP Tonics, 10 Power Elixirs, 10 Grand Pet Foods, 5 Iron Tonics, 5 Haste Draughts and 3 bag upgrades.",
			Grants = { SkillPicks = 4, BagUpgrades = 3, Items = { XPTonic = 15, PowerElixir = 10, GrandPetFood = 10, IronTonic = 5, HasteDraught = 5 } },
		},
		{
			-- shown on screen as a pop-up when the player reaches the subclass level; listed here once they close it
			Id = "SubclassPack", Name = "Subclass Pack", Offer = "Subclass", Limit = { Per = "Season", Count = 1 }, Cost = 180,
			Text = "4 free skill picks to unlock the skills you want (including subclass skills), plus defense and speed boosts.",
			Grants = { SkillPicks = 4, Items = { IronTonic = 3, HasteDraught = 3 } },
			Title = "Subclass unlocked!",
		},
		{
			-- owner 2026-11-28: a level 90 pack, offered by pop-up like the Subclass Pack (Mastery talents open at 81)
			Id = "AdvancedClassPack", Name = "Advanced Class Pack", Offer = "Level", OfferLevel = 90, Limit = { Per = "Season", Count = 1 }, Cost = 360,
			Text = "For the endgame push: 6 free skill picks, 8 Power Elixirs, 5 Iron Tonics, 5 Haste Draughts and 5 Pet Feasts.",
			Grants = { SkillPicks = 6, Items = { PowerElixir = 8, IronTonic = 5, HasteDraught = 5, GrandPetFood = 5 } },
			Title = "Level 90 reached!",
		},
		{
			Id = "PremiumPass", Name = "Premium Season Pass", Limit = { Per = "Season", Count = 1 }, Cost = 400,
			Text = "Unlocks the Premium rewards on this season's pass for ALL your characters. Each one levels its own pass; the Premium Sunstones pay once per account.",
			Grants = { Premium = true },
		},
		{
			Id = "PassMax", Name = "Pass Max-out", Limit = { Per = "Season", Count = 1 }, Cost = 700,
			Text = "Instantly takes this character's Season Pass to level 30, ready to claim (premium rewards need the Premium Pass).",
			Grants = { PassMax = true },
		},
		{
			-- cheaper than PremiumPass (400) + PassMax (700) = 1100; gone once the player owns either half
			Id = "PassBundle", Name = "Premium Pass + Max-out Deal", Tag = "SAVE 10%", Limit = { Per = "Season", Count = 1 }, Cost = 990,
			Text = "The Premium Season Pass for all your characters, plus the Pass Max-out for this one: all its rewards, ready to claim.",
			Grants = { Premium = true, PassMax = true },
		},
		{
			Id = "BagPack", Name = "Bag Expansion", Limit = { Per = "Season", Count = 4 }, Cost = 60,
			Text = "Two more bag upgrades (10 slots).",
			Grants = { BagUpgrades = 2 },
		},
		{
			Id = "BoostBundle", Name = "Boost Bundle", Limit = nil, Cost = 80,
			Text = "5 XP Tonics, 5 Power Elixirs, 5 Haste Draughts and 10 Pet Foods.",
			Grants = { Items = { XPTonic = 5, PowerElixir = 5, HasteDraught = 5, PetFood = 10 } },
		},
	},
}
