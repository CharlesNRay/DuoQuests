--[[
	PetGear (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > PetGear

	Four pet gear slots, one per Kind. They open as the ACTIVE pet levels up (Config/Pets GearSlotLevels). Pet gear
	is worn by the pet but helps the PLAYER: extra damage, crit, crit damage, attack speed, shorter cooldowns...

	Each piece: { Id, Kind, Rarity, Stat, Value }   Value = StatUnits[Stat].Base * RarityMult[Rarity]

	Sources are few on purpose: the Pet Store in the plaza (crates) and a chance from bosses.
	Every number is a PLACEHOLDER to be tuned.
]]

return {
	Slots = 4,
	Kinds = { "Collar", "Charm", "Saddle", "Toy" }, -- slot n takes Kinds[n]
	KindGlyph = { Collar = "📿", Charm = "🔮", Saddle = "🐴", Toy = "🧸" },
	BagSize = 30,
	-- the bag grows at the Pet Store (owner 2026-12-13): +BagStep slots per upgrade, each upgrade costs the next price
	BagStep = 10,
	BagUpgradePrices = { 40000, 80000, 160000, 320000, 640000, 1200000 },
	Rarities = { "Common", "Rare", "Epic", "Legendary" },
	RarityMult = { Common = 1, Rare = 1.6, Epic = 2.5, Legendary = 4 },

	-- what a piece can roll (owner 2026-12-13: pet gear works for the PET): "Mul" = +fraction, "Add" = raw number.
	--   PetDamage      every hit of the pet (its strike and its skill)
	--   PetHaste       the pet strikes (and uses its skill) sooner: attack speed
	--   PetSkillHaste  only the pet's skill comes back sooner: its cooldown
	--   PetSkillPower  only the pet's skill hits harder: skill effectiveness
	StatUnits = {
		PetDamage = { Mode = "Mul", Base = 0.06, Label = "Pet Damage" },
		PetHaste = { Mode = "Add", Base = 0.05, Label = "Pet Attack Speed" },
		PetSkillHaste = { Mode = "Add", Base = 0.06, Label = "Pet Skill Cooldown" },
		PetSkillPower = { Mode = "Mul", Base = 0.08, Label = "Pet Skill Power" },
	},
	StatOrder = { "PetDamage", "PetHaste", "PetSkillHaste", "PetSkillPower" },
	-- pieces made before 2026-12-13 rolled player stats; they turn into the nearest pet stat (same worth) when first read
	LegacyStats = { DamageDealt = "PetDamage", Attack = "PetDamage", CritChance = "PetSkillPower", CritMultiplier = "PetSkillPower", AttackSpeed = "PetHaste", Haste = "PetSkillHaste" },
	LegacyBase = { DamageDealt = 0.03, Attack = 0.03, CritChance = 0.015, CritMultiplier = 0.06, AttackSpeed = 0.025, Haste = 0.02 },

	-- Crates sold at the Pet Store: a fixed gold price. Odds are weights per rarity.
	Crates = {
		PetCrate = { DisplayName = "Pet Gear Crate", Glyph = "📦", Price = { Base = 24000, PerStage = 0 }, Odds = { Common = 60, Rare = 30, Epic = 9, Legendary = 1 } },
		GrandCrate = { DisplayName = "Grand Gear Crate", Glyph = "🎁", Price = { Base = 96000, PerStage = 0 }, Odds = { Common = 10, Rare = 45, Epic = 38, Legendary = 7 } },
	},
	CrateOrder = { "PetCrate", "GrandCrate" },

	-- Pet Eggs (a Pet Wish ticket, hatched at the Wishing Tree) are sold too, a few a day
	Egg = { Price = { Base = 80000, PerStage = 0 }, PerDay = 3 },

	-- bosses sometimes drop a piece
	BossDropChance = 0.35,
	BossOdds = { Common = 40, Rare = 40, Epic = 17, Legendary = 3 },

	-- selling a piece back (gold = SellBase * rarity multiplier)
	SellBase = 1500,
}
