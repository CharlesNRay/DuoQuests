--[[
	Consumables (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Consumables

	Things that live in the STASH (Season.Stash = { [id] = count }), not in the gear bag.

	  Kind      "Buff"    use it to start a timed boost (Season.Buffs[id] = expiry time)
	            "PetFood" use it on a pet to give it XP
	            "Ticket"  a wish ticket, spent at the Wishing Tree in the plaza
	            "Tome"    a Skill Tome: one level for any skill below your level (Hero > Skills; SkillProgress.UseTome)
	            "Ore"     Weapon Ore: levels the account weapon (Hero > Gear; Weapon.LevelUp)
	  Effects   Buff only: { Stat, Mode = "Mul"|"Add", Value }. Stats XPGain / GoldGain change rewards,
	            the rest are combat stats (StatCalc).
	  Duration  seconds a Buff lasts (using another one extends it, up to MaxStack seconds)
	  Price     { Base, PerStage }: gold at the Merchant (nil = not sold)
	  Drop      weight in the stage-clear drop table (nil = never drops)

	Every number is a PLACEHOLDER to be tuned.
]]

return {
	MaxStack = 7200,
	DropChance = 0.1, -- per won fight
	BossDropChance = 0.6,

	Order = { "XPTonic", "PowerElixir", "IronTonic", "HasteDraught", "PetFood", "GrandPetFood", "PetWish", "SkillTome", "WeaponOre" }, -- (SkillWish retired 2026-12-28: old tickets become Pet Wishes)

	Defs = {
		XPTonic = {
			Id = "XPTonic", DisplayName = "XP Tonic", Kind = "Buff", Glyph = "🍹", Rarity = "Common", Duration = 900,
			Description = "+50% XP from fights for 15 minutes.",
			Effects = { { Stat = "XPGain", Mode = "Add", Value = 0.5 } },
			-- (2026-12-15, owner) timed boosts are no longer sold or dropped; ones already in a stash still work
		},
		PowerElixir = {
			Id = "PowerElixir", DisplayName = "Power Elixir", Kind = "Buff", Glyph = "🧪", Rarity = "Rare", Duration = 600,
			Description = "+25% damage dealt for 10 minutes.",
			Effects = { { Stat = "DamageDealt", Mode = "Mul", Value = 0.25 } },
			-- (2026-12-15, owner) timed boosts are no longer sold or dropped; ones already in a stash still work
		},
		IronTonic = {
			Id = "IronTonic", DisplayName = "Iron Tonic", Kind = "Buff", Glyph = "🍵", Rarity = "Rare", Duration = 600,
			Description = "-20% damage taken for 10 minutes.",
			Effects = { { Stat = "DamageTaken", Mode = "Mul", Value = -0.2 } },
			-- (2026-12-15, owner) timed boosts are no longer sold or dropped; ones already in a stash still work
		},
		HasteDraught = {
			Id = "HasteDraught", DisplayName = "Haste Draught", Kind = "Buff", Glyph = "🥤", Rarity = "Rare", Duration = 600,
			Description = "+20% attack speed for 10 minutes.",
			Effects = { { Stat = "AttackSpeed", Mode = "Mul", Value = 0.2 } },
			-- (2026-12-15, owner) timed boosts are no longer sold or dropped; ones already in a stash still work
		},
		PetFood = {
			Id = "PetFood", DisplayName = "Pet Snack", Kind = "PetFood", Glyph = "🍖", Rarity = "Common", PetXP = 1600,
			Description = "Feed it to a pet for 1600 pet XP. A pet at your level turns it into pet shard progress instead.",
			Price = { Base = 6900, PerStage = 0 }, Drop = 40,
		},
		GrandPetFood = {
			Id = "GrandPetFood", DisplayName = "Pet Feast", Kind = "PetFood", Glyph = "🍗", Rarity = "Rare", PetXP = 10000,
			Description = "10000 pet XP (shard progress if the pet is at your level).",
			Price = { Base = 34200, PerStage = 0 }, Drop = 6,
		},
		PetWish = {
			Id = "PetWish", DisplayName = "Pet Wish", Kind = "Ticket", Glyph = "🥚", Rarity = "Epic",
			Description = "One wish for a pet egg. Spend it at the Wishing Tree in the plaza.",
		},
		SkillWish = {
			Id = "SkillWish", DisplayName = "Skill Wish", Kind = "Ticket", Glyph = "📖", Rarity = "Epic",
			Description = "Retired: skills unlock with progress now. Old tickets turn into Pet Wishes.",
		},
		-- 2026-12-16 (owner): skills level with gold up to your level; a tome (or a spare copy of the skill) is a level at once
		SkillTome = {
			Id = "SkillTome", DisplayName = "Skill Tome", Kind = "Tome", Glyph = "📘", Rarity = "Rare",
			Description = "One level for any skill below your level. Use it on the skill in Hero > Skills.",
		},
		-- 2026-12-30: the account weapon levels with ore (Shared/Weapon, Config/Weapon Ore)
		WeaponOre = {
			Id = "WeaponOre", DisplayName = "Weapon Ore", Kind = "Ore", Glyph = "⛏", Rarity = "Uncommon",
			Description = "Levels your account weapon. New stages, stage bosses and dungeon floors give it. Spend it in Hero > Gear.",
		},
	},
}
