--[[
	Config/DungeonRuns: party dungeon runs (roguelite, docs/DUNGEON_RUNS.md, owner 2026-12-28).

	A run is Floors fights in a row (monster floors, the last one the dungeon boss). After every won floor but the last,
	each player picks ONE of three cards: a BOON (helps their own hero for the rest of the run) or a LOOT card (paid when
	the run ends, kept even if a later floor is lost). Health does not carry over between floors.
]]

return {
	Floors = 5, -- 4 monster floors + the boss floor
	ChoiceSeconds = 30, -- then a random card is taken for the player
	Cards = 3,
	LootChance = 0.4, -- each card slot: a loot card this often, else a boon (at least one boon in every offer)

	-- Boons: Mods are { Stat, Mode, Value } (StatCalc applyMods: Add or Mul). A boon can be taken more than once.
	Boons = {
		{ Id = "Fury", Name = "Fury", Icon = "🔥", Text = "+12% damage", Mods = { { Stat = "DamageDealt", Mode = "Mul", Value = 0.12 } } },
		{ Id = "Stoneskin", Name = "Stoneskin", Icon = "🪨", Text = "-10% damage taken", Mods = { { Stat = "DamageTaken", Mode = "Mul", Value = -0.10 } } },
		{ Id = "Vigor", Name = "Vigor", Icon = "💗", Text = "+15% health", Mods = { { Stat = "MaxHealth", Mode = "Mul", Value = 0.15 } } },
		{ Id = "Swift", Name = "Swift Hands", Icon = "💨", Text = "+12% attack speed", Mods = { { Stat = "AttackSpeed", Mode = "Mul", Value = 0.12 } } },
		{ Id = "Focus", Name = "Focus", Icon = "⏳", Text = "+10% skill speed", Mods = { { Stat = "Haste", Mode = "Add", Value = 0.10 } } },
		{ Id = "Keen", Name = "Keen Eye", Icon = "🎯", Text = "+8% crit chance", Mods = { { Stat = "CritChance", Mode = "Add", Value = 0.08 } } },
		{ Id = "Brutal", Name = "Brutality", Icon = "💥", Text = "+25% crit damage", Mods = { { Stat = "CritMultiplier", Mode = "Add", Value = 0.25 } } },
		{ Id = "Mender", Name = "Mender", Icon = "✨", Text = "+15% healing done", Mods = { { Stat = "HealingDealt", Mode = "Mul", Value = 0.15 } } },
		{ Id = "Packbond", Name = "Pack Bond", Icon = "🐾", Text = "+20% pet power", Mods = { { Stat = "PetDamage", Mode = "Mul", Value = 0.20 } } },
		{ Id = "Might", Name = "Giant's Might", Icon = "💪", Text = "+8% attack, +8% health", Mods = { { Stat = "Attack", Mode = "Mul", Value = 0.08 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0.08 } } },
	},

	-- Loot cards: paid at the end of the run. Gold is in "floor golds" (one floor's gold, Activities.GoldPerFloor clears).
	Loot = {
		{ Id = "Purse", Name = "Gold Purse", Icon = "💰", Text = "2 floors' worth of gold", Gold = 2 },
		{ Id = "Shards", Name = "Shard Cache", Icon = "💠", Text = "600 Skill Shards", Shards = 600 },
		{ Id = "Feast", Name = "Pet Treats", Icon = "🍖", Text = "4 Pet Food", Items = { PetFood = 4 } },
		{ Id = "Tome", Name = "Old Tome", Icon = "📘", Text = "1 Skill Tome", Items = { SkillTome = 1 } },
		{ Id = "Armory", Name = "Armory Crate", Icon = "🛡", Text = "an Epic gear piece", Gear = { Rarity = "Epic", Bonus = 2 } },
		{ Id = "Ore", Name = "Ore Cache", Icon = "⛏", Text = "8 Weapon Ore", Items = { WeaponOre = 8 } }, -- 2026-12-30: the account weapon
	},
}
