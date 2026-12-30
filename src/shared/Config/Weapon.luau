--[[
	Config/Weapon: the account weapon (owner 2026-12-28 "one weapon that changes form", built 2026-12-30;
	docs/ACCOUNT_WEAPON.md "As built").

	One weapon per ACCOUNT (Permanent.Weapon). It sits in every hero's Weapon slot, cannot be taken off and takes the form
	of the hero's class (Heirloom Blade, Heirloom Longbow, ...). Weapons no longer drop. It levels with Weapon Ore (a stash
	item: new stages, stage bosses, dungeon floors, the dungeon daily bonus), up to the level of the hero you play; a hero
	uses min(weapon level, hero level), so a new alt's weapon grows with the alt by itself.
	The Weapon slot keeps its rune and Blacksmith upgrades like every other worn slot (they belong to the hero).

	Strength: a Weapon item with Power = Power(level) and rarity multiplier Mult(level), about the most common weapon a
	frontier of that level drops (Common at level 1, Epic by level 45, past Epic from 100).
	Imprints: each class form has four, open at weapon levels 20 / 40 / 60 / 80 (one weapon level opens them for every
	class at once).
]]

return {
	NamePrefix = "Heirloom", -- "Heirloom" .. Config/Gear ClassWeaponNoun

	-- { level, value } anchors, straight lines between them (past the last: the last step's slope)
	PowerAnchors = { { 1, 1 }, { 40, 52 }, { 60, 95 }, { 100, 155 }, { 120, 185 }, { 200, 300 } }, -- stage-equivalent item power
	MultAnchors = { { 1, 1.0 }, { 10, 1.15 }, { 20, 1.35 }, { 30, 1.6 }, { 45, 2.0 }, { 60, 2.2 }, { 100, 2.35 }, { 150, 2.75 }, { 200, 3.2 } },
	-- the rarity the weapon shows (colour, 3D look) from this weapon level
	Rarity = { { 1, "Common" }, { 10, "Uncommon" }, { 20, "Rare" }, { 45, "Epic" }, { 120, "Legendary" } },

	-- ore to go from level n to n + 1: Base + n // Every
	Cost = { Base = 1, Every = 10 },
	-- ore income: level ups + new stages + stage bosses pay ~90% of the cost of the hero's levels (sim 2026-12-30:
	-- heroes level faster than they push stages early, L30 at stage ~18), dungeons make up the rest
	Ore = {
		LevelUp = { Base = 1, Every = 25 }, -- each hero level reached: Base + level // Every
		NewStage = { Base = 1 }, -- each new frontier stage
		Boss = { Base = 2, Every = 20 }, -- a stage boss's first clear, on top: Base + stage // Every
		Floor = { Base = 1, Every = 25 }, -- each dungeon floor won (party run or the old one-fight dungeon): Base + dungeon Stage // Every
		Daily = 5, -- the dungeon daily bonus (first full clear of each dungeon a day)
	},

	Imprints = {
		Warrior = {
			{ Level = 20, Name = "Guarding Edge", Icon = "🛡", Mods = { { Stat = "DamageTaken", Mode = "Mul", Value = -0.04 } } },
			{ Level = 40, Name = "Thorned Hilt", Icon = "🌵", Mods = { { Stat = "Reflect", Mode = "Add", Value = 0.06 } } },
			{ Level = 60, Name = "Oathsteel", Icon = "⛓", Mods = { { Stat = "MaxHealth", Mode = "Mul", Value = 0.06 } } },
			{ Level = 80, Name = "Last Rampart", Icon = "🏰", Mods = { { Stat = "WoundedAttack", Mode = "Add", Value = 0.15 } } },
		},
		Ranger = {
			{ Level = 20, Name = "First Arrow", Icon = "🏹", Mods = { { Stat = "OpeningStrike", Mode = "Add", Value = 0.25 } } },
			{ Level = 40, Name = "Keen Sight", Icon = "🦅", Mods = { { Stat = "CritChance", Mode = "Add", Value = 0.03 } } },
			{ Level = 60, Name = "Wind String", Icon = "🌬", Mods = { { Stat = "AttackSpeed", Mode = "Mul", Value = 0.05 } } },
			{ Level = 80, Name = "Hunter's End", Icon = "🎯", Mods = { { Stat = "ExecuteDamage", Mode = "Add", Value = 0.15 } } },
		},
		Mage = {
			{ Level = 20, Name = "Ember Core", Icon = "🔥", Mods = { { Stat = "MagicalDamageDealt", Mode = "Mul", Value = 0.04 } } },
			{ Level = 40, Name = "Quickened Runes", Icon = "⏳", Mods = { { Stat = "Haste", Mode = "Add", Value = 0.04 } } },
			{ Level = 60, Name = "Binding Glyph", Icon = "❄", Mods = { { Stat = "ControlDamage", Mode = "Add", Value = 0.12 } } },
			{ Level = 80, Name = "Starfire", Icon = "🌟", Mods = { { Stat = "CritMultiplier", Mode = "Add", Value = 0.2 } } },
		},
		Cleric = {
			{ Level = 20, Name = "Blessed Head", Icon = "✨", Mods = { { Stat = "HealingDealt", Mode = "Mul", Value = 0.05 } } },
			{ Level = 40, Name = "Sanctified Grip", Icon = "🙏", Mods = { { Stat = "DamageTaken", Mode = "Mul", Value = -0.03 } } },
			{ Level = 60, Name = "Radiance", Icon = "☀", Mods = { { Stat = "HealingDealt", Mode = "Mul", Value = 0.06 } } },
			{ Level = 80, Name = "Halo", Icon = "😇", Mods = { { Stat = "MaxHealth", Mode = "Mul", Value = 0.04 }, { Stat = "Haste", Mode = "Add", Value = 0.03 } } },
		},
		Rogue = {
			{ Level = 20, Name = "Serrated Edge", Icon = "🩸", Mods = { { Stat = "DotDamage", Mode = "Mul", Value = 0.08 } } },
			{ Level = 40, Name = "Twin Fangs", Icon = "🐍", Mods = { { Stat = "CritChance", Mode = "Add", Value = 0.03 } } },
			{ Level = 60, Name = "Cruel Twist", Icon = "🌀", Mods = { { Stat = "DebuffedDamage", Mode = "Add", Value = 0.1 } } },
			{ Level = 80, Name = "Shadow Kiss", Icon = "🌑", Mods = { { Stat = "CritMultiplier", Mode = "Add", Value = 0.25 } } },
		},
		Summoner = {
			{ Level = 20, Name = "Bound Pages", Icon = "📜", Mods = { { Stat = "MinionPower", Mode = "Add", Value = 0.08 } } },
			{ Level = 40, Name = "Bone Ink", Icon = "🦴", Mods = { { Stat = "DotDamage", Mode = "Mul", Value = 0.08 } } },
			{ Level = 60, Name = "Lich Script", Icon = "💀", Mods = { { Stat = "Lifesteal", Mode = "Add", Value = 0.03 } } },
			{ Level = 80, Name = "Grand Grimoire", Icon = "📖", Mods = { { Stat = "MinionPower", Mode = "Add", Value = 0.12 } } },
		},
	},
}
