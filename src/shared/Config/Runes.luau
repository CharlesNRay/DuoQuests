--[[
	Config/Runes (ModuleScript): rune stones that are carved onto gear.

	One rune per gear piece; a new rune replaces the old one (the client asks first when the old one is a
	higher tier). A rune is { Stat, Tier }; its bonus comes from Stats[Stat].Values[tier index].
	Values are per piece and stack across the 8 worn pieces, so they are kept small.
	Mode "Mul" multiplies the stat (0.05 = +5%), "Add" adds to it (CritChance 0.02 = +2 points).
]]
return {
	Tiers = { "Common", "Rare", "Epic", "Legendary" },

	-- display order in the rune list
	Order = { "Attack", "MaxHealth", "Defense", "DamageDealt", "DamageTaken", "CritChance", "CritMultiplier", "CritResist", "Haste", "AttackSpeed", "HealingDealt" },

	Stats = {
		Attack = { Name = "Might", Glyph = "♈", Label = "Attack", Mode = "Mul", Values = { 0.02, 0.03, 0.045, 0.06 } },
		MaxHealth = { Name = "Vitality", Glyph = "♉", Label = "Health", Mode = "Mul", Values = { 0.03, 0.045, 0.065, 0.09 } },
		Defense = { Name = "Stone", Glyph = "♑", Label = "Defense", Mode = "Mul", Values = { 0.03, 0.045, 0.065, 0.09 } },
		DamageDealt = { Name = "Fury", Glyph = "♌", Label = "Damage dealt", Mode = "Mul", Values = { 0.02, 0.03, 0.045, 0.06 } },
		DamageTaken = { Name = "Warding", Glyph = "♋", Label = "Damage taken", Mode = "Mul", Values = { -0.015, -0.025, -0.035, -0.05 } },
		CritChance = { Name = "Precision", Glyph = "♐", Label = "Crit chance", Mode = "Add", Values = { 0.01, 0.015, 0.02, 0.03 } },
		CritMultiplier = { Name = "Ruin", Glyph = "♏", Label = "Crit damage", Mode = "Add", Values = { 0.04, 0.07, 0.1, 0.15 } },
		CritResist = { Name = "Steadfast", Glyph = "♒", Label = "Crit resistance", Mode = "Add", Values = { 0.01, 0.02, 0.03, 0.04 } },
		Haste = { Name = "Swiftness", Glyph = "♊", Label = "Cooldowns", Mode = "Add", Values = { 0.015, 0.025, 0.035, 0.05 } },
		AttackSpeed = { Name = "Alacrity", Glyph = "♍", Label = "Attack speed", Mode = "Mul", Values = { 0.015, 0.025, 0.035, 0.05 } },
		HealingDealt = { Name = "Mercy", Glyph = "♓", Label = "Healing", Mode = "Mul", Values = { 0.03, 0.05, 0.07, 0.1 } },
	},

	-- Drops. Tier weights by stage, blended between the anchors (like gear rarity).
	Drop = {
		FrontierChance = 0, -- rune stones no longer drop (2026-12-01: gold rolls at the Rune Carver); was 0.03
		BossChance = 0, -- was 1 (every frontier boss)
		Anchors = {
			{ Stage = 1, Weights = { Common = 100, Rare = 0, Epic = 0, Legendary = 0 } },
			{ Stage = 30, Weights = { Common = 70, Rare = 30, Epic = 0, Legendary = 0 } },
			{ Stage = 60, Weights = { Common = 45, Rare = 40, Epic = 15, Legendary = 0 } },
			{ Stage = 100, Weights = { Common = 25, Rare = 40, Epic = 28, Legendary = 7 } },
		},
	},

	-- Rune rolls (owner 2026-12-01): at the Rune Carver, pay gold to roll a random rune onto a gear piece. The rarity is
	-- rolled, then the stat (from what your class can use), then the value inside that rarity's band. You then keep the
	-- new rune or the old one. Values are per piece. Each stat's Max is the top of a Legendary roll; the bands are
	-- fractions of it (damage: Common 0-1%, Uncommon 1-3%, Rare 3-5%, Epic 6-9%, Legendary 10-12%).
	Roll = {
		Rarities = { "Common", "Uncommon", "Rare", "Epic", "Legendary" },
		Weights = { Common = 46, Uncommon = 28, Rare = 16, Epic = 8, Legendary = 2 },
		Bands = {
			Common = { 0, 1 / 12 }, Uncommon = { 1 / 12, 3 / 12 }, Rare = { 3 / 12, 5 / 12 }, Epic = { 6 / 12, 9 / 12 }, Legendary = { 10 / 12, 1 },
		},
		-- one roll costs what 6 frontier stage clears pay (2026-12-15, owner: 25 was so dear a hooked player went broke)
		CostClears = 6,
		MinCost = 2000,
		-- Classes = only these classes can roll it (everyone can roll pet stats; Beastmasters gain the most)
		Stats = {
			DamageDealt = { Name = "Fury", Label = "Damage", Mode = "Mul", Max = 0.12 },
			Attack = { Name = "Might", Label = "Attack", Mode = "Mul", Max = 0.12 },
			MaxHealth = { Name = "Vitality", Label = "Health", Mode = "Mul", Max = 0.15 },
			Defense = { Name = "Stone", Label = "Defense", Mode = "Mul", Max = 0.15 },
			DamageTaken = { Name = "Warding", Label = "Damage taken", Mode = "Mul", Max = -0.08 },
			CritChance = { Name = "Precision", Label = "Crit chance", Mode = "Add", Max = 0.05 },
			CritMultiplier = { Name = "Ruin", Label = "Crit damage", Mode = "Add", Max = 0.25 },
			CritResist = { Name = "Steadfast", Label = "Crit resistance", Mode = "Add", Max = 0.06 },
			Haste = { Name = "Swiftness", Label = "Cooldowns", Mode = "Add", Max = 0.08 },
			AttackSpeed = { Name = "Alacrity", Label = "Attack speed", Mode = "Mul", Max = 0.08 },
			Lifesteal = { Name = "Thirst", Label = "Lifesteal", Mode = "Add", Max = 0.04 },
			PetDamage = { Name = "Wildheart", Label = "Pet damage", Mode = "Mul", Max = 0.2 },
			HealingDealt = { Name = "Mercy", Label = "Healing", Mode = "Mul", Max = 0.15, Classes = { Cleric = true, Summoner = true } },
			MinionPower = { Name = "Dominion", Label = "Minion power", Mode = "Add", Max = 0.15, Classes = { Summoner = true } },
		},
		Order = { "DamageDealt", "Attack", "MaxHealth", "Defense", "DamageTaken", "CritChance", "CritMultiplier", "CritResist", "Haste", "AttackSpeed", "Lifesteal", "PetDamage", "HealingDealt", "MinionPower" },
	},

	-- (before 2026-12-01) the Blacksmith sold a pouch with one random rune; rune stones no longer drop or sell (gold rolls
	-- replace them), stones a player already has can still be carved
	Pouch = { Gold = 25000, Weights = { Common = 80, Rare = 18, Epic = 2, Legendary = 0 } },
	-- a full dungeon clear drops one rune, rolled as if the stage were this much further
	DungeonStageBonus = 20,
}
