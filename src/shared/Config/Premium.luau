--[[
	Premium (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Premium

	TWO CURRENCIES
	  Wishstones (blue)  the wishing currency. EARNED ONLY (stage clears, quests, pass, daily). Never sold for Robux.
	  Sunstones  (orange) the premium currency. Bought with Robux (Packs below) and spent in the Premium shop (Items below).

	PAID RANDOM ITEMS: Roblox treats random rewards bought directly OR INDIRECTLY with Robux (gems, tickets, keys...) as
	"paid random items": they need their odds shown before purchase and are not allowed for players in some regions.
	Since 2026-12-09 (owner: sell wishes, a main earner) the shop sells wish tickets (Odds = "Pet" | "Skill": the row
	shows the odds and pity from Config/Wishing). Anything that brings wishes (wish tickets, and the season pass items:
	their tracks pay Wishstones and tickets) is hidden from and refused to players Roblox flags as restricted
	(PremiumService.SyncPolicy -> Premium.RestrictRandom; restricted until Roblox answers). Wishstones are never sold.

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
			Id = "CharacterSlots2", Name = "Even More Character Slots", Robux = 299, GamePassId = 2122342542,
			Text = "2 more character slots (6 in all, one for every class), each with its own level, gear and progress.",
			Perks = { CharacterSlots = 2 },
		},
	},

	-- EARLY ACCESS (owner 2026-12-12): the run that starts 2026-12-13 resets at the official launch (Config/DataStores Prefix),
	-- but Robux purchases are kept in a ledger (Shared/EarlyAccess, Services/EarlyAccessService) and given back then.
	--   Record: write every Sunstone pack bought with Robux, and the Premium Season Pass bought with Sunstones, to the ledger.
	--   Redeem: at the OFFICIAL launch set this true (with the new Prefix): each player's first load pays the ledger out once.
	-- If a pack is bought while Record is false it is NOT remembered: keep Record true for as long as packs are on sale.
	EarlyAccess = {
		Record = true,
		Redeem = false,
		Notice = "EARLY ACCESS: heroes, wishes and progress reset at launch (Jan 10). Sunstones you buy now, and a Season Pass bought with them, are given back at launch.",
	},
	PacksForSale = true,
	Packs = {
		{ Id = "Sun1", Name = "Handful of Sunstones", Sunstones = 80, Robux = 79, FirstBonus = 80, ProductId = 3735896385 },
		{ Id = "Sun2", Name = "Pouch of Sunstones", Sunstones = 420, Robux = 399, FirstBonus = 420, ProductId = 3735896525 },
		{ Id = "Sun3", Name = "Chest of Sunstones", Sunstones = 900, Robux = 799, FirstBonus = 900, ProductId = 3735896614 },
		{ Id = "Sun4", Name = "Vault of Sunstones", Sunstones = 2000, Robux = 1699, FirstBonus = 2000, ProductId = 3735896758 },
	},

	Items = {
		-- Wish tickets (2026-12-09), listed first (owner: a main earner). PRICES SET (owner 2026-12-12; ~1 Robux a Sunstone): a pet wish 60, a skill wish 45;
		-- 10 at once saves 10%, 50 at once saves 20%. Odds = which wish's odds the row shows (Shared/Premium oddsText).
		{
			Id = "PetWish50", Name = "50 Pet Wishes", Tag = "SAVE 20%", Limit = nil, Cost = 2400, Odds = "Pet",
			Text = "50 Pet Wish tickets for either pet banner at the Wishing Tree.",
			Grants = { Items = { PetWish = 50 } },
		},
		{
			Id = "PetWish10", Name = "10 Pet Wishes", Tag = "SAVE 10%", Limit = nil, Cost = 540, Odds = "Pet",
			Text = "10 Pet Wish tickets for either pet banner at the Wishing Tree.",
			Grants = { Items = { PetWish = 10 } },
		},
		{
			Id = "PetWish1", Name = "Pet Wish", Limit = nil, Cost = 60, Odds = "Pet",
			Text = "1 Pet Wish ticket for either pet banner at the Wishing Tree.",
			Grants = { Items = { PetWish = 1 } },
		},
		{
			Id = "SkillWish50", Name = "50 Skill Wishes", Tag = "SAVE 20%", Limit = nil, Cost = 1800, Odds = "Skill",
			Text = "50 Skill Wish tickets for the Arcane Wish at the Wishing Tree.",
			Grants = { Items = { SkillWish = 50 } },
		},
		{
			Id = "SkillWish10", Name = "10 Skill Wishes", Tag = "SAVE 10%", Limit = nil, Cost = 405, Odds = "Skill",
			Text = "10 Skill Wish tickets for the Arcane Wish at the Wishing Tree.",
			Grants = { Items = { SkillWish = 10 } },
		},
		{
			Id = "SkillWish1", Name = "Skill Wish", Limit = nil, Cost = 45, Odds = "Skill",
			Text = "1 Skill Wish ticket for the Arcane Wish at the Wishing Tree.",
			Grants = { Items = { SkillWish = 1 } },
		},
		{
			Id = "StarterPack", Name = "Starter Pack", Limit = { Per = "Account", Count = 1 }, Cost = 120,
			Text = "2 free skill picks, 5 XP Tonics, 3 Power Elixirs, 3 Pet Feasts and a bigger bag.",
			Grants = { SkillPicks = 2, BagUpgrades = 1, Items = { XPTonic = 5, PowerElixir = 3, GrandPetFood = 3 } },
		},
		{
			Id = "EnhancedStarter", Name = "Enhanced Starter Pack", Tag = "BEST VALUE", Limit = { Per = "Account", Count = 1 }, Cost = 450,
			Text = "4 free skill picks, 15 XP Tonics, 10 Power Elixirs, 10 Pet Feasts, 5 Iron Tonics, 5 Haste Draughts and 3 bag upgrades.",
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
