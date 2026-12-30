--[[
	Gear (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Gear

	Equipment drops from stages. Seven item types (worn in eight slots), three rarities (same ones as skills,
	see Config/Rarities). An item remembers the stage it dropped at (its Power),
	so a drop from stage 40 beats the same rarity from stage 5. Gear
	belongs to the hero: it lives in Season.Equipment.

	  Slots        display order; each gives one flat stat bonus
	  Names        item names by slot and rarity
	  RarityMult   how much stronger rarer items are
	  Drop         chances (every number is a PLACEHOLDER to be tuned)

	Stat at drop stage S for an item of a slot:  (Base + PerStage * S) * RarityMult
]]

local Economy = require(script.Parent.Economy)

local Gear = {
	-- Blacksmith upgrades: each level adds ValuePerLevel of the item's base stat. The cost grows
	-- with the level and with the stage the item dropped at. Gold is the only cost.
-- Upgrades (Blacksmith, gold). +1..+10 add ValuePerLevel each and are open from the start. Past that the cap
	-- grows with the hero (2026-11-27, owner: gear keeps growing with gold as you level): one more level every
	-- LevelCap.Every hero levels past LevelCap.From, up to LevelCap.Max. Levels past LateFrom add LateValuePerLevel
	-- and their cost grows by LateCostGrowth per level (Gear.MaxUpgrade, Gear.UpgradeCost).
	Upgrade = {
		MaxLevel = 10, ValuePerLevel = 0.05, BaseCost = 1200, CostGrowth = 1.42, PowerCost = 72,
		LevelCap = { From = 40, Every = 4, Max = 30 },
		LateFrom = 10, LateValuePerLevel = 0.015, LateCostGrowth = 1.18,
	},

	-- every drop rolls its stat between Min and Max of the base value (a 'good roll' shows as a percentage on the item)
	Roll = { Min = 0.85, Max = 1.15 },
	InventoryCap = 30, -- starting bag size; a full bag sells new drops automatically
	BagStep = 5, -- slots added by each bag upgrade (bought at the Merchant)
	BagMaxUpgrades = 14, -- 30 -> 100 slots
	BagCost = { Base = 9000, Growth = 1.32 }, -- gold for upgrade n (0-based): Base * Growth^n

	-- Item TYPES. Each gives one stat: (Base + PerStage * stage) * rarity * upgrades.
	Slots = {
		Weapon = { Stat = "Attack", Base = 0.3, PerStage = 0.05 },
		Helmet = { Stat = "Defense", Base = 0.1, PerStage = 0.0175 },
		Armor = { Stat = "MaxHealth", Base = 3, PerStage = 0.5 },
		Pants = { Stat = "Haste", Base = 0.003, PerStage = 0.0004 }, -- Haste: shorter skill cooldowns
		Boots = { Stat = "AttackSpeed", Base = 0.008, PerStage = 0.0015 },
		Ring = { Stat = "CritChance", Base = 0.003, PerStage = 0.0005 },
		Amulet = { Stat = "DamageDealt", Base = 0.004, PerStage = 0.0008 },
	},
	Types = { "Weapon", "Helmet", "Armor", "Pants", "Boots", "Ring", "Amulet" },
	-- what stages, bosses, chests and the pity can drop: no weapons since 2026-12-30 (the account weapon, Config/Weapon)
	DropTypes = { "Helmet", "Armor", "Pants", "Boots", "Ring", "Amulet" },
	-- Where things are WORN. Two rings, so a type can have more than one worn slot.
	SlotOrder = { "Helmet", "Amulet", "Armor", "Weapon", "Pants", "Ring1", "Ring2", "Boots" },
	WornType = { Helmet = "Helmet", Amulet = "Amulet", Armor = "Armor", Weapon = "Weapon", Pants = "Pants", Ring1 = "Ring", Ring2 = "Ring", Boots = "Boots" },
	-- pieces of one set worn together that switch a bonus on (Bonus2, Bonus4). 2026-12-30: sets are 4 pieces (the weapon
	-- is the account weapon); the old 5-piece bonus joined the 4-piece one (Bonus4 = old Bonus4 + Bonus5)
	SetThresholds = { 2, 4 },
	-- Set pieces fit these four slots only; rings and amulets are always normal gear
	SetSlots = { "Helmet", "Armor", "Pants", "Boots" },
	-- a set piece's SECOND stat (fixed per set and slot, Sets[i].Second) is worth this share of a normal item of
	-- that stat at the same power: same Item Power as normal gear, but more stats (docs/SETS_PLAN.md)
	SecondShare = 0.5,

	Names = {
		Weapon = { Common = "Iron Sword", Uncommon = "Hunter's Blade", Rare = "Steel Blade", Epic = "Dragonfang", Legendary = "Moonsteel Saber" },
		Helmet = { Common = "Leather Cap", Uncommon = "Hardened Helm", Rare = "Iron Helm", Epic = "Crown of Valor", Legendary = "Halo of Ages" },
		Armor = { Common = "Leather Vest", Uncommon = "Studded Armor", Rare = "Chain Mail", Epic = "Aegis Plate", Legendary = "Mythic Bulwark" },
		Pants = { Common = "Cloth Pants", Uncommon = "Reinforced Pants", Rare = "Mail Leggings", Epic = "Titan Greaves", Legendary = "Giantstride Greaves" },
		Boots = { Common = "Worn Boots", Uncommon = "Trailblazer Boots", Rare = "Swift Boots", Epic = "Windrunners", Legendary = "Skystep Treads" },
		Ring = { Common = "Copper Ring", Uncommon = "Bronze Signet", Rare = "Silver Ring", Epic = "Ring of Fate", Legendary = "Ring of Eternity" },
		Amulet = { Common = "Lucky Charm", Uncommon = "Fox Talisman", Rare = "Jade Amulet", Epic = "Star Pendant", Legendary = "Heart of the World" },
	},

	-- Item names by CLASS (the bag shows what suits the class you play). Rings and amulets are shared.
	ClassNames = {
		Warrior = {
			Weapon = { Common = "Iron Sword", Uncommon = "Hunter's Blade", Rare = "Steel Blade", Epic = "Dragonfang", Legendary = "Moonsteel Saber" },
			Helmet = { Common = "Leather Cap", Uncommon = "Hardened Helm", Rare = "Iron Helm", Epic = "Crown of Valor", Legendary = "Halo of Ages" },
			Armor = { Common = "Leather Vest", Uncommon = "Studded Armor", Rare = "Chain Mail", Epic = "Aegis Plate", Legendary = "Mythic Bulwark" },
			Pants = { Common = "Cloth Pants", Uncommon = "Reinforced Pants", Rare = "Mail Leggings", Epic = "Titan Greaves", Legendary = "Giantstride Greaves" },
			Boots = { Common = "Worn Boots", Uncommon = "Trailblazer Boots", Rare = "Swift Boots", Epic = "Windrunners", Legendary = "Skystep Treads" },
		},
		Ranger = {
			Weapon = { Common = "Short Bow", Uncommon = "Hunter's Bow", Rare = "Longbow", Epic = "Stormstring Bow", Legendary = "Windpiercer" },
			Helmet = { Common = "Hunter's Hood", Uncommon = "Scout's Cowl", Rare = "Ranger's Hood", Epic = "Eagle-eye Cowl", Legendary = "Crown of the Wild" },
			Armor = { Common = "Hide Jerkin", Uncommon = "Scout's Leathers", Rare = "Ranger's Cloak", Epic = "Stalker's Mantle", Legendary = "Mantle of the Wild" },
			Pants = { Common = "Hide Leggings", Uncommon = "Scout's Breeches", Rare = "Ranger's Trousers", Epic = "Stalker's Leggings", Legendary = "Wildstride Leggings" },
			Boots = { Common = "Soft Boots", Uncommon = "Trailwalker Boots", Rare = "Quiet Boots", Epic = "Fleetfoot Boots", Legendary = "Skystep Treads" },
		},
		Mage = {
			Weapon = { Common = "Oak Staff", Uncommon = "Apprentice Staff", Rare = "Crystal Staff", Epic = "Arcane Scepter", Legendary = "Staff of Stars" },
			Helmet = { Common = "Cloth Hat", Uncommon = "Apprentice Hat", Rare = "Wizard Hat", Epic = "Archmage Circlet", Legendary = "Crown of Stars" },
			Armor = { Common = "Cloth Robe", Uncommon = "Apprentice Robe", Rare = "Silk Robe", Epic = "Archmage Robe", Legendary = "Starweave Vestments" },
			Pants = { Common = "Cloth Skirt", Uncommon = "Apprentice Legwraps", Rare = "Silk Leggings", Epic = "Archmage Leggings", Legendary = "Starweave Leggings" },
			Boots = { Common = "Cloth Slippers", Uncommon = "Apprentice Shoes", Rare = "Silk Slippers", Epic = "Stormwalkers", Legendary = "Cloudstep Slippers" },
		},
		Cleric = {
			Weapon = { Common = "Wooden Mace", Uncommon = "Blessed Mace", Rare = "Silver Mace", Epic = "Dawnbringer", Legendary = "Scepter of Light" },
			Helmet = { Common = "Cloth Coif", Uncommon = "Blessed Coif", Rare = "Silver Circlet", Epic = "Seraph's Circlet", Legendary = "Halo of Ages" },
			Armor = { Common = "Linen Vestment", Uncommon = "Blessed Vestment", Rare = "Temple Mail", Epic = "Seraph's Vestment", Legendary = "Mantle of Grace" },
			Pants = { Common = "Linen Skirt", Uncommon = "Blessed Leggings", Rare = "Temple Greaves", Epic = "Seraph's Greaves", Legendary = "Graceful Greaves" },
			Boots = { Common = "Pilgrim Sandals", Uncommon = "Blessed Sandals", Rare = "Temple Boots", Epic = "Seraph's Boots", Legendary = "Lightstep Boots" },
		},
		Rogue = {
			Weapon = { Common = "Rusty Daggers", Uncommon = "Alley Daggers", Rare = "Steel Daggers", Epic = "Nightfang Daggers", Legendary = "Shadowbite Daggers" },
			Helmet = { Common = "Rag Mask", Uncommon = "Alley Hood", Rare = "Shadow Mask", Epic = "Nightveil Mask", Legendary = "Mask of a Thousand Faces" },
			Armor = { Common = "Dark Vest", Uncommon = "Alley Leathers", Rare = "Shadow Leathers", Epic = "Nightveil Garb", Legendary = "Mantle of Shadows" },
			Pants = { Common = "Dark Trousers", Uncommon = "Alley Breeches", Rare = "Shadow Trousers", Epic = "Nightveil Leggings", Legendary = "Shadowstep Leggings" },
			Boots = { Common = "Soft Soles", Uncommon = "Alley Boots", Rare = "Silent Boots", Epic = "Nightstalkers", Legendary = "Voidstep Boots" },
		},
		Summoner = {
			Weapon = { Common = "Bone Wand", Uncommon = "Grave Wand", Rare = "Skull Scepter", Epic = "Soulbinder Grimoire", Legendary = "Grimoire of the Dead" },
			Helmet = { Common = "Bone Circlet", Uncommon = "Grave Hood", Rare = "Skull Crown", Epic = "Soulbinder Crown", Legendary = "Crown of the Dead" },
			Armor = { Common = "Gravecloth Robe", Uncommon = "Tattered Shroud", Rare = "Necro Robe", Epic = "Soulbinder Robe", Legendary = "Shroud of the Dead" },
			Pants = { Common = "Gravecloth Wraps", Uncommon = "Tattered Leggings", Rare = "Necro Leggings", Epic = "Soulbinder Leggings", Legendary = "Deathwalk Leggings" },
			Boots = { Common = "Bone Sandals", Uncommon = "Grave Boots", Rare = "Necro Boots", Epic = "Soulbinder Boots", Legendary = "Deathwalk Boots" },
		},
	},
	-- the weapon noun used for a zone SET weapon, per class ("Meadow Warden Longbow")
	ClassWeaponNoun = { Warrior = "Blade", Ranger = "Longbow", Mage = "Staff", Cleric = "Mace", Rogue = "Daggers", Summoner = "Grimoire" },

	RarityMult = { Common = 1, Uncommon = 1.25, Rare = 1.55, Epic = 2.2, Legendary = 3.2, Set = 3.2 }, -- Set: really Gear.SetMult(power) = the best rarity that drops at that power
	SellValue = { Common = 50, Uncommon = 100, Rare = 200, Epic = 450, Legendary = 1100, Set = 700 }, -- gold per item (before stage scaling)
	SellPerStage = 5, -- extra gold per stage of Power

	-- SET GEAR (2026-12-02, docs/SETS_PLAN.md): every dungeon drops its own set (Activities.Dungeons SetId). A piece
	-- fits Weapon/Helmet/Armor/Pants/Boots, its main stat matches the best rarity that drops at its power (Gear.SetMult) and it has a
	-- second stat (Sets[i].Second, SecondShare); 2, 4 and 5 pieces of one set add bonuses ({ Stat, Mode, Value } mods).
	-- "Equip best" counts a set piece's main stat x SetEquipEdge (for its second stat).
	SetEquipEdge = 1.25,
	-- (2026-12-02) sets only come from dungeons now (Activities.Dungeons SetId); stage drops never roll them
	SetDropChance = 0, -- was 0.22
	SetBossChance = 0, -- was 0.6
	Sets = {
		{ Name = "Meadow Warden", Pieces = { Weapon = "Warden's Blade", Armor = "Warden's Vest", Trinket = "Warden's Charm" },
			Bonus2 = { { Stat = "MaxHealth", Mode = "Mul", Value = 0.04 } }, Bonus4 = { { Stat = "Attack", Mode = "Mul", Value = 0.05 }, { Stat = "Defense", Mode = "Mul", Value = 0.05 } } },
		{ Name = "Forest Stalker", Pieces = { Weapon = "Stalker's Bow", Armor = "Stalker's Cloak", Trinket = "Stalker's Fang" },
			Bonus2 = { { Stat = "CritChance", Mode = "Add", Value = 0.02 } }, Bonus4 = { { Stat = "Attack", Mode = "Mul", Value = 0.06 }, { Stat = "AttackSpeed", Mode = "Mul", Value = 0.04 } } },
		{ Name = "Stonebreak Plate", Pieces = { Weapon = "Stonebreaker", Armor = "Stonebreak Plate", Trinket = "Granite Sigil" },
			Bonus2 = { { Stat = "Defense", Mode = "Mul", Value = 0.06 } }, Bonus4 = { { Stat = "MaxHealth", Mode = "Mul", Value = 0.08 }, { Stat = "DamageTaken", Mode = "Mul", Value = -0.03 } } },
		{ Name = "Glimmer Regalia", Pieces = { Weapon = "Glimmer Staff", Armor = "Glimmer Robe", Trinket = "Geode Pendant" },
			Bonus2 = { { Stat = "HealingDealt", Mode = "Mul", Value = 0.05 } }, Bonus4 = { { Stat = "Attack", Mode = "Mul", Value = 0.06 }, { Stat = "CritChance", Mode = "Add", Value = 0.03 } } },
		{ Name = "Dune Wanderer", Pieces = { Weapon = "Scimitar of Dunes", Armor = "Wanderer's Wraps", Trinket = "Sun Amulet" },
			Bonus2 = { { Stat = "AttackSpeed", Mode = "Mul", Value = 0.04 } }, Bonus4 = { { Stat = "DamageDealt", Mode = "Mul", Value = 0.06 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0.05 } } },
		{ Name = "Frostguard", Pieces = { Weapon = "Rimeblade", Armor = "Frostguard Mail", Trinket = "Icicle Charm" },
			Bonus2 = { { Stat = "MaxHealth", Mode = "Mul", Value = 0.06 } }, Bonus4 = { { Stat = "Defense", Mode = "Mul", Value = 0.08 }, { Stat = "DamageTaken", Mode = "Mul", Value = -0.04 } } },
		{ Name = "Emberforged", Pieces = { Weapon = "Cinder Axe", Armor = "Emberforged Plate", Trinket = "Magma Core" },
			Bonus2 = { { Stat = "Attack", Mode = "Mul", Value = 0.05 } }, Bonus4 = { { Stat = "DamageDealt", Mode = "Mul", Value = 0.08 }, { Stat = "CritChance", Mode = "Add", Value = 0.03 } } },
		{ Name = "Mire Hunter", Pieces = { Weapon = "Bog Spear", Armor = "Mire Hide", Trinket = "Swamp Totem" },
			Bonus2 = { { Stat = "CritChance", Mode = "Add", Value = 0.03 } }, Bonus4 = { { Stat = "HealingDealt", Mode = "Mul", Value = 0.06 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0.06 } } },
		{ Name = "Tidebound Relics", Pieces = { Weapon = "Tidal Trident", Armor = "Coral Armor", Trinket = "Sunken Coin" },
			Bonus2 = { { Stat = "Defense", Mode = "Mul", Value = 0.07 } }, Bonus4 = { { Stat = "Attack", Mode = "Mul", Value = 0.07 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0.07 } } },
		{ Name = "Skyborn", Pieces = { Weapon = "Cloudpiercer", Armor = "Skyborn Raiment", Trinket = "Wind Feather" },
			Bonus2 = { { Stat = "AttackSpeed", Mode = "Mul", Value = 0.05 } }, Bonus4 = { { Stat = "DamageDealt", Mode = "Mul", Value = 0.08 }, { Stat = "Attack", Mode = "Mul", Value = 0.06 } } },
	},

	Drop = {
		Chance = 0.2, -- per won fight at the frontier
		ReplayChance = 0.1, -- replaying a cleared stage
		BossChance = 1, -- boss stages always drop
		-- weights for the rarity roll
		-- Rarity depends on how far you have got (the frontier stage), blended smoothly between these anchors:
		-- ~stages 1-20 Common/Uncommon, 20-40 Uncommon/Rare (a little Epic), 40-60 Rare/Epic, 60+ Epic/Legendary.
		-- (Stage numbers roughly match player levels; tune freely.)
		Order = { "Common", "Uncommon", "Rare", "Epic", "Legendary" },
		Anchors = {
			{ Stage = 10, Weights = { Common = 60, Uncommon = 40 } },
			{ Stage = 30, Weights = { Uncommon = 45, Rare = 50, Epic = 5 } },
			{ Stage = 50, Weights = { Rare = 30, Epic = 65, Legendary = 5 } },
			-- 2026-12-09 (owner: rarer things, long-term goals): Legendary is a find, not the norm (was 25% at 70, 50% from 100)
			{ Stage = 70, Weights = { Rare = 10, Epic = 85, Legendary = 5 } },
			{ Stage = 100, Weights = { Epic = 92, Legendary = 8 } },
			{ Stage = 200, Weights = { Epic = 85, Legendary = 15 } },
			{ Stage = 300, Weights = { Epic = 80, Legendary = 20 } },
		},
		-- each 0.1 of the ItemRarity passive bonus moves this much weight from Common
		BonusShift = 60,
	},
	-- bad-luck protection (catch-up only): after this many won fights (replays count) with no gear upgrade,
	-- if your weakest worn piece is below BelowPar of a "par" item (your best cleared stage, that stage's most
	-- common rarity, average roll), the next win drops that par item for that slot. Gear at par or better
	-- never triggers it, so lucky players gain nothing. Any natural upgrade resets the count.
	Pity = { After = 10, BelowPar = 0.85 },
	-- Drops lean toward slots that have gone without an upgrade (owner 2026-12-02): each item type's weight is
	-- 1 + PerDrop x (gear drops since that type last brought an upgrade), at most 1 + Max (Gear.SlotWeights, Season.SlotDry)
	SlotLean = { PerDrop = 0.15, Max = 4 },
	-- Percentage stats (Haste, AttackSpeed, CritChance, DamageDealt) stop growing linearly past stage From: the
	-- item counts as stage From * (S / From) ^ Exp. They multiply together, so linear growth outran the enemy
	-- curve (stage ^ 1.6) past stage ~80 and runs went from stage 80 to 266 in two hours (BALANCE.md "Late game runaway").
	PercentSoft = { From = 60, Exp = 0.3 },
}

-- Dungeon sets (2026-12-02): each set's second stat per slot and its 5-piece bonus, by the set's theme
local SECOND = {
	{ Weapon = "MaxHealth", Helmet = "MaxHealth", Armor = "Defense", Pants = "Haste", Boots = "AttackSpeed" }, -- Meadow Warden
	{ Weapon = "CritChance", Helmet = "AttackSpeed", Armor = "Attack", Pants = "CritChance", Boots = "Haste" }, -- Forest Stalker
	{ Weapon = "Defense", Helmet = "MaxHealth", Armor = "Defense", Pants = "MaxHealth", Boots = "Defense" }, -- Stonebreak Plate
	{ Weapon = "Haste", Helmet = "DamageDealt", Armor = "Haste", Pants = "CritChance", Boots = "Haste" }, -- Glimmer Regalia
	{ Weapon = "AttackSpeed", Helmet = "CritChance", Armor = "MaxHealth", Pants = "AttackSpeed", Boots = "DamageDealt" }, -- Dune Wanderer
	{ Weapon = "MaxHealth", Helmet = "Defense", Armor = "MaxHealth", Pants = "Defense", Boots = "Haste" }, -- Frostguard
	{ Weapon = "DamageDealt", Helmet = "Attack", Armor = "CritChance", Pants = "DamageDealt", Boots = "AttackSpeed" }, -- Emberforged
	{ Weapon = "CritChance", Helmet = "Haste", Armor = "MaxHealth", Pants = "Haste", Boots = "CritChance" }, -- Mire Hunter
	{ Weapon = "Attack", Helmet = "MaxHealth", Armor = "Attack", Pants = "Defense", Boots = "MaxHealth" }, -- Tidebound Relics
	{ Weapon = "DamageDealt", Helmet = "AttackSpeed", Armor = "DamageDealt", Pants = "AttackSpeed", Boots = "DamageDealt" }, -- Skyborn
}
local FIVE = {
	{ { Stat = "MaxHealth", Mode = "Mul", Value = 0.08 }, { Stat = "DamageTaken", Mode = "Mul", Value = -0.05 } },
	{ { Stat = "CritMultiplier", Mode = "Add", Value = 0.25 }, { Stat = "AttackSpeed", Mode = "Mul", Value = 0.05 } },
	{ { Stat = "DamageTaken", Mode = "Mul", Value = -0.08 }, { Stat = "Defense", Mode = "Mul", Value = 0.1 } },
	{ { Stat = "Haste", Mode = "Add", Value = 0.06 }, { Stat = "HealingDealt", Mode = "Mul", Value = 0.1 } },
	{ { Stat = "DamageDealt", Mode = "Mul", Value = 0.08 }, { Stat = "AttackSpeed", Mode = "Mul", Value = 0.05 } },
	{ { Stat = "MaxHealth", Mode = "Mul", Value = 0.1 }, { Stat = "Defense", Mode = "Mul", Value = 0.1 } },
	{ { Stat = "DamageDealt", Mode = "Mul", Value = 0.1 }, { Stat = "CritChance", Mode = "Add", Value = 0.04 } },
	{ { Stat = "Lifesteal", Mode = "Add", Value = 0.04 }, { Stat = "CritChance", Mode = "Add", Value = 0.04 } },
	{ { Stat = "Attack", Mode = "Mul", Value = 0.1 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0.1 } },
	{ { Stat = "DamageDealt", Mode = "Mul", Value = 0.12 }, { Stat = "Haste", Mode = "Add", Value = 0.05 } },
}
local NOUNS = { Helmet = "Helm", Armor = "Mail", Pants = "Greaves", Boots = "Boots" }
for index, set in ipairs(Gear.Sets) do
	set.Second = SECOND[index]
	for _, mod in ipairs(FIVE[index]) do -- (2026-12-30) the old 5-piece bonus now comes with 4 pieces
		table.insert(set.Bonus4, mod)
	end
	for slot, noun in pairs(NOUNS) do
		set.Pieces[slot] = set.Pieces[slot] or (set.Name .. " " .. noun)
	end
	set.Pieces.Trinket = nil
end

-- flat health / attack / defense on items is NumberScale times bigger, like the heroes it is worn by (Config/Economy)
for _, stat in pairs(Gear.Slots) do
	if stat.Stat == "MaxHealth" or stat.Stat == "Attack" or stat.Stat == "Defense" then
		stat.Base *= Economy.NumberScale * (Economy.GearPower or 1)
		stat.PerStage *= Economy.NumberScale * (Economy.GearPower or 1)
	else
		stat.Percent = true
	end
end

return Gear
