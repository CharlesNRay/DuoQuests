--[[
	Subclasses (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Subclasses

	At player level UnlockLevel a player picks ONE path for their class. A path is a
	big, permanent (for the season) power spike: large stat bonuses plus new
	class skills only that path can use. Every class has 2 paths. A path may also carry PetBoost = { Stats, SkillLevels } (Beastmaster).

	Each subclass:
	  Class        the class it belongs to
	  Parent       what it branches from: the class id (tier 1) or another
	               subclass id (deeper tiers, NOT used yet)
	  UnlockLevel  reach this PLAYER LEVEL to be able to pick it
	  Mods         { Stat, Mode = "Add"|"Mul", Value } applied on top of the class
	               stats (Mul adds a fraction: 0.4 = +40%). DamageDealt,
	               HealingDealt and DamageTaken are multipliers that start at 1.
	  Skills       the new skills, in display order. The FIRST is granted free
	               when you choose the path; the rest are unlocked with shards
	               like any other skill (see Config/Abilities, Subclass = id).

	MORE BRANCHES LATER: to add a third path, add another entry with the same
	Parent. To split a path further, add entries whose Parent is that subclass
	and set a higher UnlockLevel; Subclasses.Chain() already walks Parent links,
	so stats and skills of every tier stack with no code change.

	Every number is a PLACEHOLDER to be tuned (see docs/PROGRESSION.md).
]]

local Subclasses = {
	Defs = {
		Berserker = {
			Id = "Berserker",
			DisplayName = "Berserker",
			Class = "Warrior",
			Parent = "Warrior",
			UnlockLevel = 30,
			Description = "All-out offense. Huge attack, attack speed and crits, and every blow heals: a tank that outlasts by hitting hard.",
			Mods = {
				{ Stat = "Attack", Mode = "Mul", Value = 0.08 }, -- owner 2026-11-26 (was 0.25, 0.2, 0.18, 0.15): L100 stage 140-177 (2026-11-25: Warrior paths led at L100)
				-- no DamageDealt penalty since 2026-11-23 (was -0.313, then -0.15): Guardian out-damaged it
				{ Stat = "AttackSpeed", Mode = "Mul", Value = 0.08 },
				{ Stat = "CritChance", Mode = "Add", Value = 0.02 }, -- owner 2026-11-27 (was 0.05): L100 stage 133-175 vs the roster ~100; crits are what run away late
				{ Stat = "MaxHealth", Mode = "Mul", Value = -0.18 }, -- was -0.240, then -0.12, -0.14, -0.16 (2026-11-26 long fights; partner check L100 170-200)
				-- the squad's tank either way: its damage heals it (2026-11-23; with the Guardian trim, Berserker ~50 -> ~60 vs Guardian ~62 at L40)
				{ Stat = "Lifesteal", Mode = "Add", Value = 0.04 }, -- was 0.25, then 0.15, 0.13, 0.11, 0.09, 0.08, 0.07, 0.06, 0.05 (2026-11-25: Warrior paths led at L100, 171)
			},
			Skills = { "BloodFrenzy", "Cleave", "ExecutionerStrike" },
		},
		Guardian = {
			Id = "Guardian",
			DisplayName = "Guardian",
			Class = "Warrior",
			Parent = "Warrior",
			UnlockLevel = 30,
			Description = "An immovable wall. Enormous health and defense, damage reduction and party-wide shields.",
			Mods = {
				{ Stat = "MaxHealth", Mode = "Mul", Value = 0.05 }, -- was 0.093, then 0.07 (2026-11-26: Guardian L100 stage 175-182 with partners)
				{ Stat = "Defense", Mode = "Mul", Value = 0.12 }, -- owner 2026-11-26 (was 0.3, 0.2, 0.18, 0.15): L100 stage 146-152 (2026-11-25: led at L100)
				{ Stat = "DamageTaken", Mode = "Mul", Value = -0.05 }, -- was -0.1, then -0.08 (2026-11-26 long fights: Guardian L100 stage 140-155)
				{ Stat = "Attack", Mode = "Mul", Value = 0.15 } }, -- DamageDealt +0.142 removed 2026-11-23 (it out-damaged the Berserker)
			Skills = { "Bulwark", "Retribution", "UnbreakableVow" },
		},
		Priest = {
			Id = "Priest",
			DisplayName = "Priest",
			Class = "Cleric",
			Parent = "Cleric",
			UnlockLevel = 30,
			Description = "A true healer. Much stronger healing, more health, and party-wide heals and wards.",
			Mods = {
				{ Stat = "HealingDealt", Mode = "Mul", Value = 0.45 }, -- was 0.3 (2026-11-25: roles: the Templar out-healed it)
				{ Stat = "MaxHealth", Mode = "Mul", Value = -0.188 },
				{ Stat = "Defense", Mode = "Mul", Value = 0.12 },
				{ Stat = "Attack", Mode = "Mul", Value = 0.1 }, { Stat = "DamageDealt", Mode = "Mul", Value = -0.25 }, { Stat = "Haste", Mode = "Add", Value = 0.08 } }, -- was Attack 0.2, DamageDealt -0.12: a healer, not a Mage
			Skills = { "Sanctuary", "Renewal", "HolyAegis" },
		},
		Templar = {
			Id = "Templar",
			DisplayName = "Templar",
			Class = "Cleric",
			Parent = "Cleric",
			UnlockLevel = 30,
			Description = "A holy warrior. Big attack and holy damage; smites enemies and blesses the party.",
			Mods = {
				{ Stat = "Attack", Mode = "Mul", Value = 0.28 },
				{ Stat = "DamageDealt", Mode = "Mul", Value = -0.12 }, -- was -0.300 (2026-11-25 roles: damage first)
				{ Stat = "HealingDealt", Mode = "Mul", Value = -0.6 }, -- (was -0.35, -0.5; partner check L100 180-200) heals grow with attack: it out-healed the Priest
				{ Stat = "CritChance", Mode = "Add", Value = 0.04 },
				{ Stat = "MaxHealth", Mode = "Mul", Value = -0.200 },
			},
			Skills = { "HolyWrath", "Verdict", "DivineSmite" },
		},
		Pyromancer = {
			Id = "Pyromancer",
			DisplayName = "Pyromancer",
			Class = "Mage",
			Parent = "Mage",
			UnlockLevel = 30,
			Description = "Fire and fury. Big attack and damage, with burning that keeps hurting; hits hard but stays fragile.",
			Mods = {
				{ Stat = "Attack", Mode = "Mul", Value = 0.24 },
				{ Stat = "DamageDealt", Mode = "Mul", Value = 0 }, -- was -0.504, then -0.36, -0.30, -0.24, -0.16, -0.08 (3-run partner check L100 127) (2026-11-25: AoE damage path trailed every damage dealer)
				{ Stat = "CritChance", Mode = "Add", Value = 0.04 },
				{ Stat = "MaxHealth", Mode = "Mul", Value = 0.20 }, { Stat = "Haste", Mode = "Add", Value = 0.06 } }, -- health was -0.24, then -0.15 (2026-11-26 long fights), -0.10 until 2026-12-03 (talent trees: party wiped at stage 101-106 on every seed; +0.15 -> 101-145, +0.30 -> 104-123)
			Skills = { "Ignite", "Inferno", "PhoenixFire" },
		},
		FrostWeaver = {
			Id = "FrostWeaver",
			DisplayName = "Frost Weaver",
			Class = "Mage",
			Parent = "Mage",
			UnlockLevel = 30,
			Description = "Control from the back row. Freezes and chills enemies, shields the party, and stacks Frost Charges with fast skills: skill speed is its best stat.",
			-- owner 2026-12-01: was a tank (Defense +25%, DamageTaken -8%); now the speed and Frost Charge mage
			Mods = {
				{ Stat = "MaxHealth", Mode = "Mul", Value = -0.096 },
				{ Stat = "Attack", Mode = "Mul", Value = 0.15 }, { Stat = "DamageDealt", Mode = "Mul", Value = -0.10 }, { Stat = "Haste", Mode = "Add", Value = 0.12 } },
			Skills = { "DeepFreeze", "FrostArmor", "Glacier" },
		},
		Sharpshooter = {
			Id = "Sharpshooter",
			DisplayName = "Sharpshooter",
			Class = "Ranger",
			Parent = "Ranger",
			UnlockLevel = 30,
			Description = "Deadly aim. Huge crit chance and crit damage; single targets and bosses melt.",
			Mods = {
				{ Stat = "Attack", Mode = "Mul", Value = 0.25 },
				{ Stat = "CritChance", Mode = "Add", Value = 0.1 },
				{ Stat = "CritMultiplier", Mode = "Add", Value = 0.3 },
				{ Stat = "DamageDealt", Mode = "Mul", Value = 0.10 }, --[[ was -0.03 until 2026-12-02 (lowest at L80: 102/101/103 vs median ~123; its party wiped at the stage 100 boss), before that -0.500, then -0.40, -0.35, -0.30, -0.22, -0.10 (2026-11-26 lowest two after the skill pass): lowest two 3-run checks in a row (118, 114) ]] { Stat = "MaxHealth", Mode = "Mul", Value = 0.2 } }, -- 2026-12-02: +0.2 with DamageDealt +0.10 -> L80 126/109/103 (damage +0.25 alone: 104/112/105); health was 0, -0.30, -0.15, -0.05; health was -0.30, then -0.20 (2026-11-26: long fights punish fragile damage dealers)
			Skills = { "DeadEye", "Headshot", "Barrage" },
		},
		Beastmaster = {
			Id = "Beastmaster",
			DisplayName = "Beastmaster",
			Class = "Ranger",
			Parent = "Ranger",
			UnlockLevel = 30,
			Description = "Fights beside the wild. Far stronger pets: their hits, heals, shields and buffs, both pets fight, and skills that command each kind of pet (damage, tank or support). Levelling your skills makes your pets stronger.",
			Mods = {
				{ Stat = "MaxHealth", Mode = "Mul", Value = -0.15 }, -- was -0.236 (2026-11-26 long fights)
				{ Stat = "Defense", Mode = "Mul", Value = 0.2 },
				{ Stat = "Attack", Mode = "Mul", Value = 0.15 },
				-- PetDamage +1.1 removed 2026-12-19 (pet roles): with an Epic / Legendary pet the stack (this, +8 pet skill levels, x2.25 pet stats, passives, Call of the Wild) made the party 2-4x faster than with a Sharpshooter holding the same pet (runners/bmroles.luau). Was 1.7, 1.3, 1.2, 1.1.
				{ Stat = "DamageDealt", Mode = "Mul", Value = -0.3 }, -- 2026-12-19 -0.3 (bot L60: -0.15 put it at 130-135, -0.3 at 104-122, others 100-110); was -0.35, -0.500, then -0.42 (2026-11-26: lowest at L100)
			},
			PetBoost = { Stats = 0, SkillLevels = 3 }, -- 2026-12-19 (pet roles): no stat boost (x2.25 on a flat stat like Ember Drake's crit damage made crit damage x5.5); was 1.25 / 8, before that 0.75 / 4 (owner 2026-11-26)
			PetPowerFromSkills = 0.4, -- 2026-12-19: 40% of the bar's average skill-level power is added to pet power (Subclasses.PetPowerFromSkills)
			SecondPetFights = true, -- owner 2026-11-29: a Beastmaster's second pet fights too (and the 2nd slot is free for them)
			Skills = { "PackHowl", "Stampede", "NaturesBond" },
		},
		Assassin = {
			Id = "Assassin",
			DisplayName = "Assassin",
			Class = "Rogue",
			Parent = "Rogue",
			UnlockLevel = 30,
			Description = "Kills from the shadows. Huge crits and big single-target hits.",
			Mods = {
				{ Stat = "Attack", Mode = "Mul", Value = 0.28 },
				{ Stat = "DamageDealt", Mode = "Mul", Value = 0.30 }, -- 0.20 -> 0.30 2026-11-28 (lowest at L100 with talented companions: 123-132) (then 0.06, 0.10, 0.15) was -0.600, then -0.45, -0.36, -0.30, -0.24, -0.15, -0.08, 0 (owner: buff more; partner check L100 123-133) (2026-11-25: lowest at L100, BALANCE.md "Class report")
				{ Stat = "CritChance", Mode = "Add", Value = 0.05 },
				{ Stat = "CritMultiplier", Mode = "Add", Value = 0.3 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0 } }, -- health was -0.30, then -0.22, -0.15, -0.08 (partner check L100 103-108) (2026-11-26: with a Guardian partner 131 vs Sharpshooter 162)
			Skills = { "DeathMark", "Execute", "ShadowStrike" },
		},
		Duelist = {
			Id = "Duelist",
			DisplayName = "Duelist",
			Class = "Rogue",
			Parent = "Rogue",
			UnlockLevel = 30,
			Description = "A blade-master who cannot be hit. More health and defense, less damage taken, faster attacks, and ripostes that heal.",
			Mods = {
				{ Stat = "MaxHealth", Mode = "Mul", Value = 0.12 }, -- was -0.028, then 0.06 (2026-11-26 roles: tankier; lowest in every partner check)
				{ Stat = "Defense", Mode = "Mul", Value = 0.25 },
				{ Stat = "DamageTaken", Mode = "Mul", Value = -0.14 }, -- was -0.1 (2026-11-26: lowest at L100, tankier)
				{ Stat = "Attack", Mode = "Mul", Value = 0.32 }, -- was 0.12, 0.18, 0.24 (2026-11-26 partner checks: lowest, again after the skill pass; 2026-11-28 lowest at L100 again, 123-126)
				{ Stat = "AttackSpeed", Mode = "Mul", Value = 0.08 }, { Stat = "DamageDealt", Mode = "Mul", Value = 0 } }, -- was -0.264, then -0.20, -0.14, -0.08 (partner check L100 109-139); not raised further: the tanky Rogue should not out-damage the Assassin
			Skills = { "Riposte", "Parry", "BladeDance" },
		},
		Necromancer = {
			Id = "Necromancer",
			DisplayName = "Necromancer",
			Class = "Summoner",
			Parent = "Summoner",
			UnlockLevel = 30,
			Description = "Commands the dead. Stronger minions, ghouls that feed you life, plague and death magic; drains life from its victims.",
			Mods = {
				{ Stat = "Attack", Mode = "Mul", Value = 0.2 },
				{ Stat = "DamageDealt", Mode = "Mul", Value = -0.600 },
				{ Stat = "MaxHealth", Mode = "Mul", Value = -0.300 },
				{ Stat = "MinionPower", Mode = "Add", Value = 0.15 },
				{ Stat = "Lifesteal", Mode = "Add", Value = 0.05 }, { Stat = "Haste", Mode = "Add", Value = 0.05 } },
			Skills = { "RaiseDead", "DeathCoil", "Plague" },
		},
		SpiritCaller = {
			Id = "SpiritCaller",
			DisplayName = "Spirit Caller",
			Class = "Summoner",
			Parent = "Summoner",
			UnlockLevel = 30,
			Description = "Calls guardian spirits. Much stronger healing, more health, a spirit that mends allies, and party-wide shields.",
			Mods = {
				{ Stat = "HealingDealt", Mode = "Mul", Value = 0.80 }, -- was 0.25, then 1.0, 0.85, 0.75, 0.70 (dropped to 136) (partner check L100 159-191, 191) (2026-11-25 roles: healed a quarter of a Cleric)
				{ Stat = "MaxHealth", Mode = "Mul", Value = -0.090 },
				{ Stat = "Defense", Mode = "Mul", Value = 0.12 },
				{ Stat = "Attack", Mode = "Mul", Value = 0.1 }, { Stat = "DamageDealt", Mode = "Mul", Value = -0.5 }, --[[ was -0.405: a healer first ]] { Stat = "Haste", Mode = "Add", Value = 0.08 } },
			Skills = { "GuardianSpirit", "AncestralCall", "SpiritStorm" },
		},
		Warlord = {
			Id = "Warlord",
			DisplayName = "Warlord",
			Class = "Warrior",
			Parent = "Berserker",
			UnlockLevel = 90,
			Description = "The final form of the Berserker: a roaring war leader whose blows shake the whole battlefield.",
			Mods = { { Stat = "Attack", Mode = "Mul", Value = 0.2 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0.06 }, { Stat = "CritChance", Mode = "Add", Value = 0.04 } }, -- DamageDealt +0.1 -> MaxHealth +0.06 (2026-11-25: a tank first)
			Skills = { "WarlordsRoar" },
		},
		Paragon = {
			Id = "Paragon",
			DisplayName = "Paragon",
			Class = "Warrior",
			Parent = "Guardian",
			UnlockLevel = 90,
			Description = "The final form of the Guardian: a living fortress that shields every ally.",
			Mods = { { Stat = "MaxHealth", Mode = "Mul", Value = 0.25 }, { Stat = "Defense", Mode = "Mul", Value = 0.2 }, { Stat = "DamageTaken", Mode = "Mul", Value = -0.06 } },
			Skills = { "AegisOfAges" },
		},
		Archon = {
			Id = "Archon",
			DisplayName = "Archon",
			Class = "Cleric",
			Parent = "Priest",
			UnlockLevel = 90,
			Description = "The final form of the Priest: healing that overflows and shields that last.",
			Mods = { { Stat = "HealingDealt", Mode = "Mul", Value = 0.3 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0.15 }, { Stat = "Defense", Mode = "Mul", Value = 0.1 } },
			Skills = { "Resurgence" },
		},
		Crusader = {
			Id = "Crusader",
			DisplayName = "Crusader",
			Class = "Cleric",
			Parent = "Templar",
			UnlockLevel = 90,
			Description = "The final form of the Templar: holy fire that burns the unworthy.",
			Mods = { { Stat = "Attack", Mode = "Mul", Value = 0.2 }, { Stat = "DamageDealt", Mode = "Mul", Value = 0.1 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0.1 } },
			Skills = { "HolyCrusade" },
		},
		Cataclysm = {
			Id = "Cataclysm",
			DisplayName = "Cataclysmist",
			Class = "Mage",
			Parent = "Pyromancer",
			UnlockLevel = 90,
			Description = "The final form of the Pyromancer: ruin on a world scale.",
			Mods = { { Stat = "Attack", Mode = "Mul", Value = 0.2 }, { Stat = "DamageDealt", Mode = "Mul", Value = 0.12 }, { Stat = "CritChance", Mode = "Add", Value = 0.04 } },
			Skills = { "Cataclysm" },
		},
		Glacialist = {
			Id = "Glacialist",
			DisplayName = "Glacialist",
			Class = "Mage",
			Parent = "FrostWeaver",
			UnlockLevel = 90,
			Description = "The final form of the Frost Weaver: the world slows and breaks.",
			Mods = { { Stat = "Attack", Mode = "Mul", Value = 0.15 }, { Stat = "DamageDealt", Mode = "Mul", Value = 0.1 }, { Stat = "Defense", Mode = "Mul", Value = 0.12 } },
			Skills = { "AbsoluteZero" },
		},
		Marshal = {
			Id = "Marshal",
			DisplayName = "Deadeye Marshal",
			Class = "Ranger",
			Parent = "Sharpshooter",
			UnlockLevel = 90,
			Description = "The final form of the Sharpshooter: arrows that darken the sky.",
			Mods = { { Stat = "Attack", Mode = "Mul", Value = 0.2 }, { Stat = "CritChance", Mode = "Add", Value = 0.06 }, { Stat = "DamageDealt", Mode = "Mul", Value = 0.08 } },
			Skills = { "RainOfArrows" },
		},
		Wildlord = {
			Id = "Wildlord",
			DisplayName = "Wildlord",
			Class = "Ranger",
			Parent = "Beastmaster",
			UnlockLevel = 90,
			Description = "The final form of the Beastmaster: the wild answers every call.",
			Mods = { { Stat = "MaxHealth", Mode = "Mul", Value = 0.15 }, { Stat = "Attack", Mode = "Mul", Value = 0.12 }, { Stat = "DamageDealt", Mode = "Mul", Value = 0.08 }, { Stat = "PetDamage", Mode = "Mul", Value = 0.25 } }, -- PetDamage 0.25 since 2026-12-19 (Beastmaster pet stack cut); was 0.8, 0.5
			Skills = { "PrimalSurge" },
		},
		Nightblade = {
			Id = "Nightblade",
			DisplayName = "Nightblade",
			Class = "Rogue",
			Parent = "Assassin",
			UnlockLevel = 90,
			Description = "The final form of the Assassin: seen only when the blow lands.",
			Mods = { { Stat = "Attack", Mode = "Mul", Value = 0.2 }, { Stat = "CritChance", Mode = "Add", Value = 0.07 }, { Stat = "DamageDealt", Mode = "Mul", Value = 0.1 } },
			Skills = { "VanishingStrike" },
		},
		Swordsaint = {
			Id = "Swordsaint",
			DisplayName = "Swordsaint",
			Class = "Rogue",
			Parent = "Duelist",
			UnlockLevel = 90,
			Description = "The final form of the Duelist: a thousand cuts in a breath.",
			Mods = { { Stat = "AttackSpeed", Mode = "Mul", Value = 0.1 }, { Stat = "Attack", Mode = "Mul", Value = 0.12 }, { Stat = "Defense", Mode = "Mul", Value = 0.15 }, { Stat = "DamageTaken", Mode = "Mul", Value = -0.05 } }, -- was all offense (2026-11-25: the tanky Rogue)
			Skills = { "ThousandCuts" },
		},
		Lich = {
			Id = "Lich",
			DisplayName = "Lich",
			Class = "Summoner",
			Parent = "Necromancer",
			UnlockLevel = 90,
			Description = "The final form of the Necromancer: death itself feeds you.",
			Mods = { { Stat = "Attack", Mode = "Mul", Value = 0.15 }, { Stat = "DamageDealt", Mode = "Mul", Value = 0.1 }, { Stat = "MinionPower", Mode = "Add", Value = 0.2 } },
			Skills = { "SoulHarvest" },
		},
		AncestralSage = {
			Id = "AncestralSage",
			DisplayName = "Ancestral Sage",
			Class = "Summoner",
			Parent = "SpiritCaller",
			UnlockLevel = 90,
			Description = "The final form of the Spirit Caller: the ancestors fight beside you.",
			Mods = { { Stat = "HealingDealt", Mode = "Mul", Value = 0.2 }, { Stat = "MaxHealth", Mode = "Mul", Value = 0.15 }, { Stat = "Attack", Mode = "Mul", Value = 0.12 } },
			Skills = { "AncestralWrath" },
		},
	},

	-- display order of the options offered to a class
	Order = { "Berserker", "Guardian", "Priest", "Templar", "Pyromancer", "FrostWeaver", "Sharpshooter", "Beastmaster", "Assassin", "Duelist", "Necromancer", "SpiritCaller",
		-- tier 2 (level 90): the final form of the path you chose
		"Warlord", "Paragon", "Archon", "Crusader", "Cataclysm", "Glacialist", "Marshal", "Wildlord", "Nightblade", "Swordsaint", "Lich", "AncestralSage" },
	-- How a path changes the stats you gain each level AFTER you choose it: multipliers on the class's per-level growth.
	-- Offensive paths grow Attack faster and Health / Defense slower, protective paths the other way round.
	Growth = {
		Berserker = { Attack = 1.6, Defense = 0.6, MaxHealth = 0.8 },
		Guardian = { Attack = 0.6, Defense = 1.6, MaxHealth = 1.5 },
		Priest = { Attack = 0.7, Defense = 0.9, MaxHealth = 1.2 },
		Templar = { Attack = 1.8, Defense = 1.4, MaxHealth = 1.2 },
		Pyromancer = { Attack = 1.7, Defense = 0.6, MaxHealth = 0.7 },
		FrostWeaver = { Attack = 1.1, Defense = 1.4, MaxHealth = 1.1 },
		Sharpshooter = { Attack = 1.7, Defense = 0.7, MaxHealth = 0.7 },
		Beastmaster = { Attack = 0.9, Defense = 1.2, MaxHealth = 1.3 },
		Assassin = { Attack = 1.7, Defense = 0.6, MaxHealth = 0.7 },
		Duelist = { Attack = 1.3, Defense = 1.3, MaxHealth = 1.0 },
		Necromancer = { Attack = 1.1, Defense = 0.9, MaxHealth = 1.3 },
		SpiritCaller = { Attack = 0.8, Defense = 1.2, MaxHealth = 1.4 },
	},
}
-- the path split (Config/PathContent, 2026-11-29): closed skills/passives, the path's own passives, more path skills
for pathId, extra in pairs(require(script.Parent.PathContent).Paths) do
	local def = Subclasses.Defs[pathId]
	assert(def ~= nil, "unknown path " .. pathId)
	def.Closes = extra.Closes
	def.ClosesPassives = extra.ClosesPassives
	def.Passives = extra.Passives
	for _, skillId in ipairs(extra.Skills or {}) do
		table.insert(def.Skills, skillId)
	end
end
return Subclasses
