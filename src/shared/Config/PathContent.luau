--[[
	PathContent (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > PathContent

	The path split (owner 2026-11-29): at level 30 a hero picks a path. The path CLOSES the class skills and passives
	of the other style and OPENS its own. Merged at require time into:
	  Abilities  (Config/Abilities)        new path skills (Class + Subclass set)
	  Statuses   (Config/Statuses)         statuses those skills use
	  Passives   (Config/Passives .Defs)   new path passives (Class + Subclass set; not in the class PassivePool)
	  Paths[subclassId] = { Closes, ClosesPassives, Passives, Skills }   merged into Config/Subclasses (Skills appended)

	Closed things stay owned; they are only unusable on that path (Skills.Pool / Passives.Pool).
	Pet skills (Effect PetHit = true) are hits the pets carry out: PetDamage and the target's PetDamageTaken count,
	not Config/Pets DamageScale (the multipliers here are already sized for that).
]]

local Abilities = {
	-- Ranger: Beastmaster -------------------------------------------------------------------------------------------
	SicEm = {
		Id = "SicEm", DisplayName = "Sic 'Em", Class = "Ranger", Subclass = "Beastmaster", Rarity = "Common", Reach = "Any",
		Description = "Both your pets strike the target at once. Combo: adds a layer of Savaged.",
		Cooldown = 5, CooldownPerLevel = -0.2, MinCooldown = 3,
		Effects = {
			{ Type = "Damage", Target = "Primary", PetHit = true, Multiplier = 0.7, PerLevel = { Multiplier = 0.05 } },
			{ Type = "ApplyStatus", Target = "Primary", Status = "Savaged", Duration = 10, PerLevel = { Duration = 0.2 } },
		},
	},
	AlphaCall = {
		Id = "AlphaCall", DisplayName = "Alpha Call", Class = "Ranger", Subclass = "Beastmaster", Rarity = "Rare",
		Description = "Your pets strike much more often for a while.",
		Cooldown = 18, CooldownPerLevel = -0.2, MinCooldown = 10,
		Conditions = { SelfLacksStatus = "AlphaCalled" },
		Effects = {
			{ Type = "ApplyStatus", Target = "Self", Status = "AlphaCalled", Duration = 8, PerLevel = { Duration = 0.2, Strength = 0.03 } },
		},
	},
	FeralBond = {
		Id = "FeralBond", DisplayName = "Feral Bond", Class = "Ranger", Subclass = "Beastmaster", Rarity = "Rare",
		Description = "For a while, a share of your pets' damage heals you.",
		Cooldown = 18, CooldownPerLevel = -0.2, MinCooldown = 10,
		Conditions = { SelfLacksStatus = "FeralBonded", SelfHealthBelow = 0.85 },
		Effects = {
			{ Type = "ApplyStatus", Target = "Self", Status = "FeralBonded", Duration = 8, PerLevel = { Duration = 0.2, Strength = 0.03 } },
		},
	},
	Rend = {
		Id = "Rend", DisplayName = "Rend", Class = "Ranger", Subclass = "Beastmaster", Rarity = "Rare", Reach = "Any",
		Description = "Your pets maul the target and leave a deep bleed. Combo: adds a layer of Savaged.",
		Cooldown = 9, CooldownPerLevel = -0.2, MinCooldown = 5,
		Effects = {
			{ Type = "Damage", Target = "Primary", PetHit = true, Multiplier = 0.45, PerLevel = { Multiplier = 0.035 } },
			{ Type = "ApplyStatus", Target = "Primary", Status = "Bleeding", Duration = 8, Stacks = 3, PerLevel = { Duration = 0.2 } },
			{ Type = "ApplyStatus", Target = "Primary", Status = "Savaged", Duration = 10, PerLevel = { Duration = 0.2 } },
		},
	},
	GuardianBeast = {
		Id = "GuardianBeast", DisplayName = "Guardian Beast", Class = "Ranger", Subclass = "Beastmaster", Rarity = "Epic",
		Description = "Your main pet stands over the most wounded ally and shields them.",
		Cooldown = 16, CooldownPerLevel = -0.2, MinCooldown = 9,
		Conditions = { AllyHealthBelow = 0.65 },
		Effects = {
			{ Type = "Shield", Target = "LowestAlly", PercentMaxHealth = 0.2, Duration = 6, PerLevel = { PercentMaxHealth = 0.008, Duration = 0.2 } },
			{ Type = "ApplyStatus", Target = "LowestAlly", Status = "Fortified", Duration = 6, PerLevel = { Duration = 0.2 } },
		},
	},
	PackTakedown = {
		Id = "PackTakedown", DisplayName = "Pack Takedown", Class = "Ranger", Subclass = "Beastmaster", Rarity = "Epic", Reach = "Any",
		Description = "All your beasts pounce on one enemy. Combo finisher: +30% damage per layer of Savaged, then the layers are used up.",
		Cooldown = 14, CooldownPerLevel = -0.2, MinCooldown = 8,
		Effects = {
			{ Type = "Damage", Target = "Primary", PetHit = true, Consume = { Status = "Savaged", PerStack = 0.3 }, Multiplier = 1.1, PerLevel = { Multiplier = 0.08 } },
		},
	},
	CallOfTheWild = {
		Id = "CallOfTheWild", DisplayName = "Call of the Wild", Class = "Ranger", Subclass = "Beastmaster", Rarity = "Epic",
		Description = "The wild answers: your pets strike far more often and hit harder for a while.",
		Cooldown = 28, CooldownPerLevel = -0.3, MinCooldown = 16,
		Conditions = { SelfLacksStatus = "WildCall" },
		Effects = {
			{ Type = "ApplyStatus", Target = "Self", Status = "WildCall", Duration = 10, PerLevel = { Duration = 0.2, Strength = 0.03 } },
		},
	},

	-- Ranger: Sharpshooter ------------------------------------------------------------------------------------------
	AimedShot = {
		Id = "AimedShot", DisplayName = "Aimed Shot", Class = "Ranger", Subclass = "Sharpshooter", Rarity = "Common", Reach = "Any",
		Description = "A slow, careful shot for heavy damage. Combo: adds a layer of Tracked.",
		Cooldown = 7, CooldownPerLevel = -0.2, MinCooldown = 4,
		Effects = {
			{ Type = "Damage", Target = "Primary", Multiplier = 2.6, PerLevel = { Multiplier = 0.18 } },
			{ Type = "ApplyStatus", Target = "Primary", Status = "Tracked", Duration = 10, PerLevel = { Duration = 0.2 } },
		},
	},
	CalledShot = {
		Id = "CalledShot", DisplayName = "Called Shot", Class = "Ranger", Subclass = "Sharpshooter", Rarity = "Rare",
		Description = "Calls the shot: for a few seconds every hit is a crit.",
		Cooldown = 20, CooldownPerLevel = -0.2, MinCooldown = 12,
		Conditions = { SelfLacksStatus = "CalledShot" },
		Effects = {
			{ Type = "ApplyStatus", Target = "Self", Status = "CalledShot", Duration = 4, PerLevel = { Duration = 0.1 } },
		},
	},
	TrickShot = {
		Id = "TrickShot", DisplayName = "Trick Shot", Class = "Ranger", Subclass = "Sharpshooter", Rarity = "Rare", Reach = "Any",
		Description = "An arrow that ricochets: a hard hit on one enemy and a glancing hit on all the others.",
		Cooldown = 10, CooldownPerLevel = -0.2, MinCooldown = 6,
		Conditions = { MinEnemies = 2 },
		Effects = {
			{ Type = "Damage", Target = "Primary", Multiplier = 1.4, PerLevel = { Multiplier = 0.1 } },
			{ Type = "Damage", Target = "AllEnemies", Multiplier = 0.8, PerLevel = { Multiplier = 0.06 } },
		},
	},
	Kneecap = {
		Id = "Kneecap", DisplayName = "Kneecap", Class = "Ranger", Subclass = "Sharpshooter", Rarity = "Rare", Reach = "Any",
		Description = "A low shot: the target bleeds and attacks much slower.",
		Cooldown = 12, CooldownPerLevel = -0.2, MinCooldown = 7,
		Effects = {
			{ Type = "Damage", Target = "Primary", Multiplier = 1.5, PerLevel = { Multiplier = 0.11 } },
			{ Type = "ApplyStatus", Target = "Primary", Status = "Bleeding", Duration = 7, Stacks = 2, PerLevel = { Duration = 0.2 } },
			{ Type = "ApplyStatus", Target = "Primary", Status = "Snared", Duration = 5, PerLevel = { Duration = 0.2 } },
		},
	},
	SnipersNest = {
		Id = "SnipersNest", DisplayName = "Sniper's Nest", Class = "Ranger", Subclass = "Sharpshooter", Rarity = "Epic",
		Description = "Settles in: more attack and much harder crits for a while.",
		Cooldown = 22, CooldownPerLevel = -0.3, MinCooldown = 12,
		Conditions = { SelfLacksStatus = "Nested" },
		Effects = {
			{ Type = "ApplyStatus", Target = "Self", Status = "Nested", Duration = 10, PerLevel = { Duration = 0.2, Strength = 0.03 } },
		},
	},
	Quickdraw = {
		Id = "Quickdraw", DisplayName = "Quickdraw", Class = "Ranger", Subclass = "Sharpshooter", Rarity = "Epic", Reach = "Any",
		Description = "Three shots in a heartbeat. Combo finisher: +20% damage per layer of Tracked, then the layers are used up.",
		Cooldown = 14, CooldownPerLevel = -0.2, MinCooldown = 8,
		Effects = {
			{ Type = "Damage", Target = "Primary", Consume = { Status = "Tracked", PerStack = 0.2 }, Multiplier = 3.0, PerLevel = { Multiplier = 0.2 } },
		},
	},
}

local Statuses = {
	Savaged = {
		Id = "Savaged", DisplayName = "Savaged",
		Description = "Combo layers: Pack Takedown hits 30% harder per layer and uses them up (up to 5).",
		Stacks = { Max = 5 }, Combo = true,
	},
	AlphaCalled = { Id = "AlphaCalled", DisplayName = "Alpha Call", Description = "Pets strike 40% more often.", Mods = { { Stat = "PetHaste", Mode = "Add", Value = 0.4 } } },
	FeralBonded = { Id = "FeralBonded", DisplayName = "Feral Bond", Description = "30% of pet damage heals you.", Mods = { { Stat = "PetLifesteal", Mode = "Add", Value = 0.3 } } },
	WildCall = {
		Id = "WildCall", DisplayName = "Call of the Wild", Description = "Pets strike 80% more often and hit 30% harder.",
		Mods = { { Stat = "PetHaste", Mode = "Add", Value = 0.8 }, { Stat = "PetDamage", Mode = "Mult", Value = 1.3 } },
	},
	CalledShot = { Id = "CalledShot", DisplayName = "Called Shot", Description = "Every hit is a crit.", Mods = { { Stat = "CritChance", Mode = "Add", Value = 1 } } },
	Nested = {
		Id = "Nested", DisplayName = "Sniper's Nest", Description = "+30% attack and +40% crit damage.",
		Mods = { { Stat = "Attack", Mode = "Mult", Value = 1.3 }, { Stat = "CritMultiplier", Mode = "Add", Value = 0.4 } },
	},
}

local function passive(id, name, classId, path, category, text, stat, mode, base, perLevel)
	return {
		Id = id, DisplayName = name, Description = text, Class = classId, Subclass = path, Category = category,
		UnlockStage = 1, Mods = { { Stat = stat, Mode = mode, Base = base, PerLevel = perLevel } },
	}
end

local Passives = {
	-- Ranger (class): pet lore, closed for Sharpshooters
	BeastLore = passive("BeastLore", "Beast Lore", "Ranger", nil, "Damage", "Your pets hit harder.", "PetDamage", "Mult", 0.04, 0.004),
	-- Beastmaster
	PackLeader = passive("PackLeader", "Pack Leader", "Ranger", "Beastmaster", "Damage", "Your pets hit much harder.", "PetDamage", "Mult", 0.08, 0.008),
	Bloodhound = passive("Bloodhound", "Bloodhound", "Ranger", "Beastmaster", "Damage", "Pet hits may leave a bleed.", "PetBleed", "Add", 0.12, 0.01),
	SharedSpirit = passive("SharedSpirit", "Shared Spirit", "Ranger", "Beastmaster", "Healing", "A share of your pets' damage heals you.", "PetLifesteal", "Add", 0.02, 0.002),
	WildInstinct = passive("WildInstinct", "Wild Instinct", "Ranger", "Beastmaster", "Damage", "Your pets strike more often.", "PetHaste", "Add", 0.05, 0.005),
	-- Sharpshooter
	EagleEye = passive("EagleEye", "Eagle Eye", "Ranger", "Sharpshooter", "Damage", "Crits hit harder.", "CritMultiplier", "Add", 0.08, 0.008),
	OpeningShot = passive("OpeningShot", "Opening Shot", "Ranger", "Sharpshooter", "Damage", "Your first hit on each enemy deals much more.", "OpeningStrike", "Add", 0.3, 0.02),
	LongRange = passive("LongRange", "Long Range", "Ranger", "Sharpshooter", "Damage", "More damage to enemies in the back row.", "BackRowDamage", "Add", 0.08, 0.008),
	QuickHands = passive("QuickHands", "Quick Hands", "Ranger", "Sharpshooter", "Damage", "Skills recharge faster.", "Haste", "Add", 0.03, 0.003),
}

local Paths = {
	Beastmaster = {
		Closes = { "PowerShot", "Volley", "PiercingArrow", "RapidFire", "ExplosiveArrow" },
		ClosesPassives = { "Fletching" },
		Skills = { "SicEm", "AlphaCall", "FeralBond", "Rend", "GuardianBeast", "PackTakedown", "CallOfTheWild" },
		Passives = { "PackLeader", "Bloodhound", "SharedSpirit", "WildInstinct" },
	},
	Sharpshooter = {
		Closes = { "HuntersMark" },
		ClosesPassives = { "BeastLore" },
		Skills = { "AimedShot", "CalledShot", "TrickShot", "Kneecap", "SnipersNest", "Quickdraw" },
		Passives = { "EagleEye", "OpeningShot", "LongRange", "QuickHands" },
	},
}

-- class passives added to a class PassivePool (Config/Classes reads this)
local ClassPassives = {
	Ranger = { "BeastLore" },
}

return { Abilities = Abilities, Statuses = Statuses, Passives = Passives, Paths = Paths, ClassPassives = ClassPassives }
