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
		Description = "Your pets act much more often for a while: strikes, and their own skills (heals, shields, buffs) too.",
		Cooldown = 18, CooldownPerLevel = -0.2, MinCooldown = 10,
		Conditions = { SelfLacksStatus = "AlphaCalled" },
		Effects = {
			{ Type = "ApplyStatus", Target = "Self", Status = "AlphaCalled", Duration = 8, PerLevel = { Duration = 0.2, Strength = 0.03 } },
		},
	},
	FeralBond = {
		Id = "FeralBond", DisplayName = "Feral Bond", Class = "Ranger", Subclass = "Beastmaster", Rarity = "Rare",
		Description = "For a while, a share of your pets' damage heals you. Tank pet: you are Fortified too. Support pet: it mends you at once.",
		Cooldown = 18, CooldownPerLevel = -0.2, MinCooldown = 10,
		Conditions = { SelfLacksStatus = "FeralBonded", SelfHealthBelow = 0.85 },
		Effects = {
			{ Type = "ApplyStatus", Target = "Self", Status = "FeralBonded", Duration = 8, PerLevel = { Duration = 0.2, Strength = 0.03 } },
			{ Type = "ApplyStatus", Target = "Self", Status = "Fortified", Duration = 8, IfPetRole = "Tank", PerLevel = { Duration = 0.2 } },
			{ Type = "Heal", Target = "Self", Multiplier = 1.2, IfPetRole = "Support", PerLevel = { Multiplier = 0.08 } },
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
	-- 2026-12-19 (owner: Beastmaster skills work with every kind of pet): was "Guardian Beast" (a plain shield). Id kept for saves.
	GuardianBeast = {
		Id = "GuardianBeast", DisplayName = "Beast Command", Class = "Ranger", Subclass = "Beastmaster", Rarity = "Epic", Reach = "Any",
		Description = "Your pets use their own skills at once, then act on their nature. Damage pet: a savage pounce on the target. Tank pet: shields and fortifies the most hurt ally. Support pet: heals every ally.",
		Cooldown = 14, CooldownPerLevel = -0.2, MinCooldown = 8,
		Effects = {
			{ Type = "PetCommand", Target = "Self" },
			{ Type = "Damage", Target = "Primary", PetHit = true, IfPetRole = "Damage", Multiplier = 1.4, PerLevel = { Multiplier = 0.1 } },
			{ Type = "Shield", Target = "LowestAlly", IfPetRole = "Tank", PercentMaxHealth = 0.18, Duration = 6, PerLevel = { PercentMaxHealth = 0.008, Duration = 0.2 } },
			{ Type = "ApplyStatus", Target = "LowestAlly", Status = "Fortified", IfPetRole = "Tank", Duration = 6, PerLevel = { Duration = 0.2 } },
			{ Type = "Heal", Target = "AllAllies", IfPetRole = "Support", Multiplier = 0.8, PerLevel = { Multiplier = 0.06 } },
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
		Description = "The wild answers: your pets use their own skills at once, then act far more often with more power for a while.",
		Cooldown = 28, CooldownPerLevel = -0.3, MinCooldown = 16,
		Conditions = { SelfLacksStatus = "WildCall" },
		Effects = {
			{ Type = "PetCommand", Target = "Self" },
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

-- the other classes use a compact form: skill(id, name, class, path, rarity, cooldown, minCooldown, text, effects, extra)
local function skill(id, name, classId, path, rarity, cooldown, minCooldown, text, effects, extra)
	local def = {
		Id = id, DisplayName = name, Class = classId, Subclass = path, Rarity = rarity, Description = text,
		Cooldown = cooldown, CooldownPerLevel = -0.2, MinCooldown = minCooldown, Effects = effects,
	}
	for key, value in pairs(extra or {}) do
		def[key] = value
	end
	return def
end
local function hit(target, mult, per, more)
	local e = { Type = "Damage", Target = target, Multiplier = mult, PerLevel = { Multiplier = per } }
	for key, value in pairs(more or {}) do
		e[key] = value
	end
	return e
end
local function status(target, id, duration, more)
	local e = { Type = "ApplyStatus", Target = target, Status = id, Duration = duration, PerLevel = { Duration = 0.2 } }
	for key, value in pairs(more or {}) do
		e[key] = value
	end
	return e
end
local function heal(target, mult, per, pct)
	return { Type = "Heal", Target = target, Multiplier = mult, PercentMaxHealth = pct, PerLevel = { Multiplier = per, PercentMaxHealth = if pct then pct / 15 else nil } }
end
local function shield(target, pct, duration)
	return { Type = "Shield", Target = target, PercentMaxHealth = pct, Duration = duration, PerLevel = { PercentMaxHealth = pct / 25, Duration = 0.2 } }
end
local function add(list)
	for _, def in ipairs(list) do
		assert(Abilities[def.Id] == nil, "duplicate path skill " .. def.Id)
		Abilities[def.Id] = def
	end
end

-- Warrior: Berserker (rage, bleeds, lifesteal) / Guardian (protection) -------------------------------------------------
add({
	skill("RagingStrike", "Raging Strike", "Warrior", "Berserker", "Common", 5, 3, "A furious blow that leaves a bleed. Combo: adds a layer of Sundered.",
		{ hit("Primary", 1.7, 0.12), status("Primary", "Bleeding", 7), status("Primary", "Sundered", 10) }), -- 2.0 / 0.14 before pass 3 (Berserker L100 173)
	skill("Bloodthirst", "Bloodthirst", "Warrior", "Berserker", "Rare", 9, 5, "Strikes and drinks in the wound: heals for a share of max health.",
		{ hit("Primary", 1.8, 0.13), heal("Self", 0, 0, 0.04) }), -- heal 0.06 -> 0.04: Berserker L100 171-173 after pass 1
	skill("Rampage", "Rampage", "Warrior", "Berserker", "Rare", 11, 6, "Tears through every enemy and leaves them all bleeding.",
		{ hit("AllEnemies", 1.3, 0.1), status("AllEnemies", "Bleeding", 6) }, { Conditions = { MinEnemies = 2 } }), -- 1.5 / 0.11 before pass 2
	skill("Recklessness", "Recklessness", "Warrior", "Berserker", "Rare", 18, 10, "Throws caution away: much more attack, but takes more damage.",
		{ status("Self", "Reckless", 8, { PerLevel = { Duration = 0.2, Strength = 0.03 } }) }, { Conditions = { SelfLacksStatus = "Reckless" } }),
	skill("BerserkersRage", "Berserker's Rage", "Warrior", "Berserker", "Epic", 20, 12, "Below half health the rage takes over: attack, speed and lifesteal soar.",
		{ status("Self", "Raging", 8, { PerLevel = { Duration = 0.2, Strength = 0.03 } }) }, { Conditions = { SelfLacksStatus = "Raging", SelfHealthBelow = 0.5 } }),
	skill("SkullSplitter", "Skull Splitter", "Warrior", "Berserker", "Epic", 14, 8, "A crushing overhead blow, far harder on a weakened foe. Combo finisher: +20% per layer of Sundered.",
		{ hit("Primary", 2.5, 0.18, { Execute = { Below = 0.35, Mult = 1.5 }, Consume = { Status = "Sundered", PerStack = 0.2 } }) }), -- 2.8 / 0.2 before pass 2

	skill("ShieldSlam", "Shield Slam", "Warrior", "Guardian", "Common", 5, 3, "Slams the shield into an enemy and braces. Combo: adds a layer of Sundered.",
		{ hit("Primary", 2.0, 0.14), status("Self", "Fortified", 4), status("Primary", "Sundered", 10) }), -- 1.6: Guardian L100 107-131
	skill("Intervene", "Intervene", "Warrior", "Guardian", "Rare", 14, 8, "Leaps in front of the most wounded ally and shields them.",
		{ shield("LowestAlly", 0.18, 6), status("LowestAlly", "Fortified", 6) }, { Conditions = { AllyHealthBelow = 0.6 } }),
	skill("Provoke", "Provoke", "Warrior", "Guardian", "Rare", 12, 7, "Bellows a challenge: every enemy turns on the Guardian and attacks slower.",
		{ status("Self", "Taunting", 5), status("AllEnemies", "Snared", 4) }, { Conditions = { SelfLacksStatus = "Taunting" } }),
	skill("LastBastion", "Last Bastion", "Warrior", "Guardian", "Epic", 22, 12, "Plants its feet: takes far less damage and gains a shield.",
		{ status("Self", "Bastioned", 7, { PerLevel = { Duration = 0.2, Strength = 0.02 } }), shield("Self", 0.2, 7) }, { Conditions = { SelfLacksStatus = "Bastioned", SelfHealthBelow = 0.75 } }),
	skill("HoldTheLine", "Hold the Line", "Warrior", "Guardian", "Rare", 18, 10, "Calls the party to brace: everyone's defense rises.",
		{ status("AllAllies", "Fortified", 6) }, { Conditions = { AllyHealthBelow = 0.8 } }),
	skill("ShieldCharge", "Shield Charge", "Warrior", "Guardian", "Epic", 14, 8, "Charges through every enemy and knocks them down.",
		{ hit("AllEnemies", 1.8, 0.13), status("AllEnemies", "Stunned", 1, { PerLevel = { Duration = 0.05 } }) }, { Conditions = { MinEnemies = 2 } }), -- 1.4 before the first balance run
})

-- Cleric: Priest (healing) / Templar (holy fighting) ------------------------------------------------------------------
add({
	skill("Mend", "Mend", "Cleric", "Priest", "Common", 4, 2, "A quick heal on the most wounded ally.",
		{ heal("LowestAlly", 1.8, 0.14) }, { Conditions = { AllyHealthBelow = 0.85 } }),
	skill("PrayerOfHealing", "Prayer of Healing", "Cleric", "Priest", "Rare", 11, 6, "A prayer that heals the whole party.",
		{ heal("AllAllies", 1.0, 0.08) }, { Conditions = { AllyHealthBelow = 0.75 } }),
	skill("HolyWard", "Holy Ward", "Cleric", "Priest", "Rare", 13, 7, "Wraps the most wounded ally in a ward of light.",
		{ shield("LowestAlly", 0.18, 6) }, { Conditions = { AllyHealthBelow = 0.6 } }),
	skill("CleansingLight", "Cleansing Light", "Cleric", "Priest", "Rare", 15, 8, "Washes every ally clean of harmful effects and heals a little.",
		{ { Type = "Cleanse", Target = "AllAllies", PerLevel = {} }, heal("AllAllies", 0.6, 0.05) }, { Conditions = { AllyHealthBelow = 0.9 } }),
	skill("DivineHymn", "Divine Hymn", "Cleric", "Priest", "Epic", 24, 14, "A hymn that heals the whole party a lot and shields them.",
		{ heal("AllAllies", 2.0, 0.15), shield("AllAllies", 0.1, 6) }, { Conditions = { AllyHealthBelow = 0.5 } }),
	skill("Beacon", "Beacon of Light", "Cleric", "Priest", "Epic", 20, 12, "Lights a beacon: every ally takes more healing for a while, and the weakest is healed now.",
		{ status("AllAllies", "Beacon", 8), heal("LowestAlly", 1.5, 0.11) }, { Conditions = { AllyHealthBelow = 0.7 } }),
	-- 2026-12-30 (owner): the Priest closes Smite, so it gets its own interrupt (comes with the path pick)
	skill("Rebuke", "Rebuke", "Cleric", "Priest", "Common", 10, 6, "A sharp holy word at one enemy: light damage. Interrupts a boss wind-up.",
		{ hit("Primary", 1.0, 0.07, { DamageType = "Magical" }) }, { Interrupts = true, Reach = "Any", Element = "Holy" }),

	skill("CrusaderStrike", "Crusader Strike", "Cleric", "Templar", "Common", 5, 3, "A holy strike. Combo: adds a layer of Judged.",
		{ hit("Primary", 2.0, 0.14), status("Primary", "Judged", 10) }),
	skill("Consecration", "Consecration", "Cleric", "Templar", "Rare", 11, 6, "Hallows the ground under every enemy: damage, and they take more damage.",
		{ hit("AllEnemies", 1.2, 0.09), status("AllEnemies", "Consecrated", 6) }, { Conditions = { MinEnemies = 2 } }),
	skill("RighteousFury", "Righteous Fury", "Cleric", "Templar", "Rare", 18, 10, "Fury of the faithful: more attack, and its blows heal.",
		{ status("Self", "RighteousFury", 8, { PerLevel = { Duration = 0.2, Strength = 0.03 } }) }, { Conditions = { SelfLacksStatus = "RighteousFury" } }),
	skill("HammerOfJustice", "Hammer of Justice", "Cleric", "Templar", "Rare", 14, 8, "A hammer of light that stuns an enemy.",
		{ hit("Primary", 2.2, 0.16), status("Primary", "Stunned", 1.5, { PerLevel = { Duration = 0.05 } }) }),
	skill("SealOfLight", "Seal of Light", "Cleric", "Templar", "Epic", 15, 8, "A blinding strike; the light mends the most wounded ally.",
		{ hit("Primary", 2.4, 0.17), heal("LowestAlly", 1.2, 0.09) }),
	skill("DivineStorm", "Divine Storm", "Cleric", "Templar", "Epic", 16, 9, "Holy light on every enemy that also heals the party. Combo finisher: +20% per layer of Judged.",
		{ hit("AllEnemies", 2.0, 0.14, { Consume = { Status = "Judged", PerStack = 0.2 } }), heal("AllAllies", 0.5, 0.04) }, { Conditions = { MinEnemies = 2 } }),
})

-- Mage: Pyromancer (fire) / FrostWeaver (frost) ------------------------------------------------------------------------
add({
	skill("Scorch", "Scorch", "Mage", "Pyromancer", "Common", 4, 2, "A lick of flame that sets the target burning. Combo: adds a layer of Arcane Charge.",
		{ hit("Primary", 1.6, 0.11), status("Primary", "Burning", 6, { Stacks = 1 }), status("Primary", "ArcaneCharge", 10) }, { Reach = "Any", DamageType = "Magical", Element = "Fire" }),
	skill("FlameWave", "Flame Wave", "Mage", "Pyromancer", "Rare", 10, 6, "A wave of fire over every enemy; burns stack.",
		{ hit("AllEnemies", 1.3, 0.1), status("AllEnemies", "Burning", 7, { Stacks = 2 }) }, { Conditions = { MinEnemies = 2 }, DamageType = "Magical", Element = "Fire" }),
	skill("Combustion", "Combustion", "Mage", "Pyromancer", "Rare", 18, 10, "The mage catches fire inside: much more magical damage for a while.",
		{ status("Self", "Combusting", 8, { PerLevel = { Duration = 0.2, Strength = 0.03 } }) }, { Conditions = { SelfLacksStatus = "Combusting" } }),
	skill("Pyroblast", "Pyroblast", "Mage", "Pyromancer", "Epic", 14, 8, "A huge ball of fire on one enemy that keeps it burning.",
		{ hit("Primary", 3.6, 0.24), status("Primary", "Burning", 8, { Stacks = 3 }) }, { Reach = "Any", DamageType = "Magical", Element = "Fire" }), -- 3.2 / 0.22 before the first balance run
	skill("LivingBomb", "Living Bomb", "Mage", "Pyromancer", "Rare", 12, 7, "Plants a fire in an enemy that burns long and hot.",
		{ hit("Primary", 1.0, 0.07), status("Primary", "Burning", 10, { Stacks = 4 }) }, { Reach = "Any", DamageType = "Magical", Element = "Fire" }),
	skill("Firestorm", "Firestorm", "Mage", "Pyromancer", "Epic", 18, 10, "Fire rains on every enemy. Combo finisher: +15% per layer of Arcane Charge.",
		{ hit("AllEnemies", 2.1, 0.15, { Consume = { Status = "ArcaneCharge", PerStack = 0.15 } }), status("AllEnemies", "Burning", 7, { Stacks = 2 }) }, { Conditions = { MinEnemies = 2 }, DamageType = "Magical", Element = "Fire" }),

	-- FrostWeaver (owner 2026-12-01): Frost Charges are its own combo. Fast, cheap builders stack them (so skill speed and
	-- cast speed matter most to this path), Shatter and Avalanche spend them.
	skill("Frostbolt", "Frostbolt", "Mage", "FrostWeaver", "Common", 4, 2, "A bolt of ice that chills. Combo: adds a Frost Charge.",
		{ hit("Primary", 1.7, 0.12), status("Primary", "Chilled", 5), status("Primary", "FrostCharge", 10) }, { Reach = "Any", DamageType = "Magical", Element = "Frost" }),
	skill("IceLance", "Ice Lance", "Mage", "FrostWeaver", "Rare", 7, 4, "A lance of ice for heavy single-target damage. Combo: adds a Frost Charge.",
		{ hit("Primary", 2.4, 0.17), status("Primary", "FrostCharge", 10) }, { Reach = "Any", DamageType = "Magical", Element = "Frost" }),
	skill("FrostNova", "Frost Nova", "Mage", "FrostWeaver", "Rare", 12, 6, "A ring of frost hurts and chills every enemy. Combo: adds a Frost Charge to each.",
		{ hit("AllEnemies", 1.0, 0.08), status("AllEnemies", "Chilled", 5), status("AllEnemies", "FrostCharge", 10) }, { Conditions = { MinEnemies = 2 }, DamageType = "Magical", Element = "Frost" }),
	skill("FrozenOrb", "Frozen Orb", "Mage", "FrostWeaver", "Rare", 6, 3, "An orb of ice rolls through every enemy. Combo: adds a Frost Charge to each.",
		{ hit("AllEnemies", 0.8, 0.06), status("AllEnemies", "FrostCharge", 10) }, { DamageType = "Magical", Element = "Frost" }),
	skill("Avalanche", "Avalanche", "Mage", "FrostWeaver", "Epic", 16, 9, "Ice crashes down on every enemy. Combo finisher: +20% per Frost Charge on each.",
		{ hit("AllEnemies", 2.0, 0.14, { Consume = { Status = "FrostCharge", PerStack = 0.2 } }), status("AllEnemies", "Chilled", 5) }, { Conditions = { MinEnemies = 2 }, DamageType = "Magical", Element = "Frost" }),
	skill("IceBarrier", "Ice Barrier", "Mage", "FrostWeaver", "Rare", 18, 10, "A barrier of ice shields the mage and hardens it.",
		{ shield("Self", 0.22, 8), status("Self", "Fortified", 6) }, { Conditions = { SelfHealthBelow = 0.8 } }),
	skill("ColdSnap", "Cold Snap", "Mage", "FrostWeaver", "Epic", 22, 12, "A snap of cold shields the party and chills every enemy.",
		{ shield("AllAllies", 0.1, 6), status("AllEnemies", "Chilled", 6) }, { Conditions = { AllyHealthBelow = 0.75 }, Element = "Frost" }),
	skill("Shatter", "Shatter", "Mage", "FrostWeaver", "Epic", 12, 7, "Shatters the ice in an enemy. Combo finisher: +30% per Frost Charge.",
		{ hit("Primary", 2.8, 0.2, { Consume = { Status = "FrostCharge", PerStack = 0.3 } }) }, { Reach = "Any", DamageType = "Magical", Element = "Frost" }),
})

-- Rogue: Assassin (burst) / Duelist (dueling) --------------------------------------------------------------------------
add({
	skill("Ambush", "Ambush", "Rogue", "Assassin", "Common", 6, 3, "Strikes from hiding for heavy damage. Combo: adds a layer of Opened.",
		{ hit("Primary", 2.2, 0.15), status("Primary", "Opened", 10) }),
	skill("Garrote", "Garrote", "Rogue", "Assassin", "Rare", 10, 6, "A wire round the throat: a deep, lasting bleed.",
		{ hit("Primary", 1.2, 0.09), status("Primary", "Bleeding", 9, { Stacks = 3 }) }),
	skill("Envenom", "Envenom", "Rogue", "Assassin", "Rare", 12, 7, "A dose of strong poison.",
		{ hit("Primary", 1.4, 0.1), status("Primary", "Poisoned", 9, { Stacks = 3 }) }),
	skill("ColdBlood", "Cold Blood", "Rogue", "Assassin", "Epic", 20, 12, "Ice in the veins: for a few seconds almost every hit is a crit.",
		{ status("Self", "ColdBlood", 4, { PerLevel = { Duration = 0.1 } }) }, { Conditions = { SelfLacksStatus = "ColdBlood" } }),
	skill("KidneyShot", "Kidney Shot", "Rogue", "Assassin", "Rare", 14, 8, "A low blow that stuns an enemy.",
		{ hit("Primary", 1.6, 0.11), status("Primary", "Stunned", 1.5, { PerLevel = { Duration = 0.05 } }) }),
	skill("Assassinate", "Assassinate", "Rogue", "Assassin", "Epic", 16, 9, "A killing stroke, far harder on a weakened foe. Combo finisher: +20% per layer of Opened.",
		{ hit("Primary", 3.2, 0.22, { Execute = { Below = 0.3, Mult = 1.6 }, Consume = { Status = "Opened", PerStack = 0.2 } }) }),

	skill("Lunge", "Lunge", "Rogue", "Duelist", "Common", 5, 3, "A fast lunge. Combo: adds a layer of Opened.",
		{ hit("Primary", 2.0, 0.14), status("Primary", "Opened", 10) }),
	skill("Feint", "Feint", "Rogue", "Duelist", "Rare", 14, 8, "A false attack: slips aside and cuts.",
		{ status("Self", "Evasive", 4), hit("Primary", 1.2, 0.09) }, { Conditions = { SelfLacksStatus = "Evasive" } }),
	skill("EnGarde", "En Garde", "Rogue", "Duelist", "Rare", 18, 10, "Takes a duelist's stance: tougher and quicker.",
		{ status("Self", "EnGarde", 8, { PerLevel = { Duration = 0.2, Strength = 0.03 } }) }, { Conditions = { SelfLacksStatus = "EnGarde" } }),
	skill("Fleche", "Fleche", "Rogue", "Duelist", "Rare", 10, 6, "A running thrust that leaves the duelist quicker for a moment.",
		{ hit("Primary", 1.6, 0.12), status("Self", "Hasted", 3) }),
	skill("Disarm", "Disarm", "Rogue", "Duelist", "Rare", 15, 8, "Knocks the weapon aside: the enemy hits weaker and takes more damage.",
		{ hit("Primary", 1.2, 0.09), status("Primary", "Cursed", 6) }),
	skill("CoupDeGrace", "Coup de Grace", "Rogue", "Duelist", "Epic", 15, 8, "The final touch. Combo finisher: +25% per layer of Opened.",
		{ hit("Primary", 2.9, 0.2, { Consume = { Status = "Opened", PerStack = 0.25 } }) }),
})

-- Summoner: Necromancer (undead) / SpiritCaller (spirits) ---------------------------------------------------------------
add({
	skill("BoneSpear", "Bone Spear", "Summoner", "Necromancer", "Common", 5, 3, "A spear of bone that rots the wound. Combo: adds a layer of Soul Rot.",
		{ hit("Primary", 1.8, 0.13), status("Primary", "SoulRot", 10, { Stacks = 1 }) }, { Reach = "Any" }),
	skill("CorpseExplosion", "Corpse Explosion", "Summoner", "Necromancer", "Rare", 12, 7, "Bursts the dead among the enemies.",
		{ hit("AllEnemies", 1.6, 0.12) }, { Conditions = { MinEnemies = 2 } }),
	skill("BoneWall", "Bone Wall", "Summoner", "Necromancer", "Rare", 18, 10, "Raises a wall of bone: a shield and more defense.",
		{ shield("Self", 0.2, 8), status("Self", "Fortified", 6) }, { Conditions = { SelfHealthBelow = 0.8 } }),
	skill("DeathGrip", "Death Grip", "Summoner", "Necromancer", "Rare", 14, 8, "Cold hands drag at an enemy: damage and much slower attacks.",
		{ hit("Primary", 1.6, 0.12), status("Primary", "Snared", 5) }, { Reach = "Any" }),
	skill("UnholyFrenzy", "Unholy Frenzy", "Summoner", "Necromancer", "Epic", 20, 12, "Dark power floods in: more attack, and hits drain life.",
		{ status("Self", "Unholy", 8, { PerLevel = { Duration = 0.2, Strength = 0.03 } }) }, { Conditions = { SelfLacksStatus = "Unholy" } }),
	skill("ArmyOfTheDead", "Army of the Dead", "Summoner", "Necromancer", "Epic", 28, 16, "Spend health to raise two skeletons at once (up to 3).",
		{ { Type = "SpendHealth", Fraction = 0.1 }, { Type = "Raise", MinionId = "Skeleton", Count = 2, Max = 3, Power = 1, PerLevel = { Power = 0.07 } } },
		{ Conditions = { SelfHealthAbove = 0.45, MinionsBelow = { Id = "Skeleton", Max = 2 } } }),

	skill("SpiritBolt", "Spirit Bolt", "Summoner", "SpiritCaller", "Common", 4, 2, "A bolt of spirit light; the spirits mend the most wounded ally a little.",
		{ hit("Primary", 1.6, 0.11), heal("LowestAlly", 0.4, 0.03) }, { Reach = "Any", DamageType = "Magical" }),
	skill("AncestralWard", "Ancestral Ward", "Summoner", "SpiritCaller", "Rare", 14, 8, "The ancestors shield every ally.",
		{ shield("AllAllies", 0.08, 6) }, { Conditions = { AllyHealthBelow = 0.75 } }),
	skill("TotemOfVigor", "Totem of Vigor", "Summoner", "SpiritCaller", "Rare", 18, 10, "Plants a totem: every ally fights harder and faster.",
		{ status("AllAllies", "Emboldened", 6) }, { Conditions = { SelfLacksStatus = "Emboldened" } }),
	skill("SpiritLink", "Spirit Link", "Summoner", "SpiritCaller", "Epic", 20, 12, "Links every ally's spirit: a big heal for the whole party.",
		{ heal("AllAllies", 1.6, 0.12) }, { Conditions = { AllyHealthBelow = 0.55 } }),
	skill("Hex", "Hex", "Summoner", "SpiritCaller", "Rare", 12, 7, "A hex: the enemy hits weaker and takes more damage. Combo: adds a layer of Soul Rot.",
		{ hit("Primary", 1.0, 0.07), status("Primary", "Cursed", 6), status("Primary", "SoulRot", 10, { Stacks = 1 }) }, { Reach = "Any" }),
	skill("SpiritWalk", "Spirit Walk", "Summoner", "SpiritCaller", "Epic", 22, 12, "Walks half in the spirit world: hard to hit, and the party moves quicker.",
		{ status("Self", "Evasive", 5), status("AllAllies", "Hasted", 4) }, { Conditions = { SelfLacksStatus = "Evasive" } }),
})

local Statuses = {
	Savaged = {
		Id = "Savaged", DisplayName = "Savaged",
		Description = "Combo layers: Pack Takedown hits 30% harder per layer and uses them up (up to 5).",
		Stacks = { Max = 5 }, Combo = true,
	},
	AlphaCalled = { Id = "AlphaCalled", DisplayName = "Alpha Call", Description = "Pets act 40% more often.", Mods = { { Stat = "PetHaste", Mode = "Add", Value = 0.4 } } },
	FeralBonded = { Id = "FeralBonded", DisplayName = "Feral Bond", Description = "30% of pet damage heals you.", Mods = { { Stat = "PetLifesteal", Mode = "Add", Value = 0.3 } } },
	WildCall = {
		Id = "WildCall", DisplayName = "Call of the Wild", Description = "Pets act 80% more often with 30% more power.",
		Mods = { { Stat = "PetHaste", Mode = "Add", Value = 0.8 }, { Stat = "PetDamage", Mode = "Mult", Value = 1.3 } },
	},
	CalledShot = { Id = "CalledShot", DisplayName = "Called Shot", Description = "Every hit is a crit.", Mods = { { Stat = "CritChance", Mode = "Add", Value = 1 } } },
	Nested = {
		Id = "Nested", DisplayName = "Sniper's Nest", Description = "+30% attack and +40% crit damage.",
		Mods = { { Stat = "Attack", Mode = "Mult", Value = 1.3 }, { Stat = "CritMultiplier", Mode = "Add", Value = 0.4 } },
	},
	Reckless = {
		Id = "Reckless", DisplayName = "Reckless", Description = "+25% attack, but takes 15% more damage.",
		Mods = { { Stat = "Attack", Mode = "Mult", Value = 1.25 }, { Stat = "DamageTaken", Mode = "Mult", Value = 1.15 } }, -- was 1.35
	},
	Raging = {
		Id = "Raging", DisplayName = "Berserker's Rage", Description = "+30% attack, +20% attack speed, 5% lifesteal.",
		Mods = { { Stat = "Attack", Mode = "Mult", Value = 1.3 }, { Stat = "AttackSpeed", Mode = "Mult", Value = 1.2 }, { Stat = "Lifesteal", Mode = "Add", Value = 0.05 } }, -- 1.4 / 1.25 / 0.08: Berserker L100 174-176 (2026-11-29)
	},
	Bastioned = { Id = "Bastioned", DisplayName = "Last Bastion", Description = "Takes 30% less damage.", Mods = { { Stat = "DamageTaken", Mode = "Mult", Value = 0.7 } } },
	Beacon = { Id = "Beacon", DisplayName = "Beacon of Light", Description = "Takes 25% more healing.", Mods = { { Stat = "HealingTaken", Mode = "Mult", Value = 1.25 } } },
	RighteousFury = {
		Id = "RighteousFury", DisplayName = "Righteous Fury", Description = "+25% attack and 5% lifesteal.",
		Mods = { { Stat = "Attack", Mode = "Mult", Value = 1.25 }, { Stat = "Lifesteal", Mode = "Add", Value = 0.05 } },
	},
	FrostCharge = {
		Id = "FrostCharge", DisplayName = "Frost Charge",
		Description = "Combo layers: Shatter and Avalanche hit harder per charge and use them up (up to 5).",
		Stacks = { Max = 5 }, Combo = true,
	},
	Combusting = { Id = "Combusting", DisplayName = "Combustion", Description = "+40% magical damage.", Mods = { { Stat = "MagicalDamageDealt", Mode = "Mult", Value = 1.4 } } }, -- was 1.3: Pyromancer L100 107-121
	ColdBlood = { Id = "ColdBlood", DisplayName = "Cold Blood", Description = "+60% crit chance.", Mods = { { Stat = "CritChance", Mode = "Add", Value = 0.6 } } },
	EnGarde = {
		Id = "EnGarde", DisplayName = "En Garde", Description = "+30% defense and +20% attack speed.",
		Mods = { { Stat = "Defense", Mode = "Mult", Value = 1.3 }, { Stat = "AttackSpeed", Mode = "Mult", Value = 1.2 } },
	},
	Unholy = {
		Id = "Unholy", DisplayName = "Unholy Frenzy", Description = "+25% attack and 6% lifesteal.",
		Mods = { { Stat = "Attack", Mode = "Mult", Value = 1.25 }, { Stat = "Lifesteal", Mode = "Add", Value = 0.06 } },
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
	-- Warrior
	Bloodlust = passive("Bloodlust", "Bloodlust", "Warrior", "Berserker", "Healing", "Heal for a share of the damage you deal.", "Lifesteal", "Add", 0.01, 0.001),
	Fury = passive("Fury", "Fury", "Warrior", "Berserker", "Damage", "Attack faster.", "AttackSpeed", "Mult", 0.03, 0.003),
	Savagery = passive("Savagery", "Savagery", "Warrior", "Berserker", "Damage", "Crits hit harder.", "CritMultiplier", "Add", 0.04, 0.004), -- 0.06 / 0.006 before pass 3
	Wrath = passive("Wrath", "Wrath", "Warrior", "Berserker", "Damage", "More attack.", "Attack", "Mult", 0.02, 0.002), -- 0.03 / 0.003 before pass 3
	Stalwart = passive("Stalwart", "Stalwart", "Warrior", "Guardian", "Defense", "More defense.", "Defense", "Mult", 0.03, 0.003),
	ThickPlate = passive("ThickPlate", "Thick Plate", "Warrior", "Guardian", "Defense", "More maximum health.", "MaxHealth", "Mult", 0.03, 0.003),
	GuardiansOath = passive("GuardiansOath", "Guardian's Oath", "Warrior", "Guardian", "Defense", "Take more healing.", "HealingTaken", "Mult", 0.04, 0.004),
	Unshakable = passive("Unshakable", "Unshakable", "Warrior", "Guardian", "Defense", "Harder to crit.", "CritResist", "Add", 0.02, 0.002),
	-- Cleric
	Benediction = passive("Benediction", "Benediction", "Cleric", "Priest", "Healing", "Stronger healing.", "HealingDealt", "Mult", 0.03, 0.003),
	Serenity = passive("Serenity", "Serenity", "Cleric", "Priest", "Healing", "Skills recharge faster.", "Haste", "Add", 0.02, 0.002),
	Grace = passive("Grace", "Grace", "Cleric", "Priest", "Defense", "More maximum health.", "MaxHealth", "Mult", 0.025, 0.0025),
	Faith = passive("Faith", "Faith", "Cleric", "Priest", "Defense", "Take less damage.", "DamageTaken", "Mult", -0.02, -0.002),
	Zeal = passive("Zeal", "Zeal", "Cleric", "Templar", "Damage", "More attack.", "Attack", "Mult", 0.03, 0.003),
	Conviction = passive("Conviction", "Conviction", "Cleric", "Templar", "Damage", "Higher crit chance.", "CritChance", "Add", 0.015, 0.0015),
	Sanctity = passive("Sanctity", "Sanctity", "Cleric", "Templar", "Defense", "Take less damage.", "DamageTaken", "Mult", -0.02, -0.002),
	Purity = passive("Purity", "Purity", "Cleric", "Templar", "Healing", "Heal for a share of the damage you deal.", "Lifesteal", "Add", 0.01, 0.001),
	-- Mage
	Kindling = passive("Kindling", "Kindling", "Mage", "Pyromancer", "Damage", "More magical damage.", "MagicalDamageDealt", "Mult", 0.03, 0.003),
	Ignition = passive("Ignition", "Ignition", "Mage", "Pyromancer", "Damage", "Higher crit chance.", "CritChance", "Add", 0.015, 0.0015),
	Wildfire = passive("Wildfire", "Wildfire", "Mage", "Pyromancer", "Damage", "Cast faster.", "AttackSpeed", "Mult", 0.03, 0.003),
	Heatwave = passive("Heatwave", "Heatwave", "Mage", "Pyromancer", "Damage", "More damage to enemies in the back row.", "BackRowDamage", "Add", 0.06, 0.006),
	Permafrost = passive("Permafrost", "Permafrost", "Mage", "FrostWeaver", "Damage", "Cast faster.", "AttackSpeed", "Mult", 0.03, 0.003), -- was "More defense" (owner 2026-12-01: a back-row mage, not a tank)
	Frostbite = passive("Frostbite", "Frostbite", "Mage", "FrostWeaver", "Damage", "More damage dealt.", "DamageDealt", "Mult", 0.025, 0.0025),
	GlacialFocus = passive("GlacialFocus", "Glacial Focus", "Mage", "FrostWeaver", "Damage", "Skills recharge faster.", "Haste", "Add", 0.02, 0.002),
	WintersGrasp = passive("WintersGrasp", "Winter's Grasp", "Mage", "FrostWeaver", "Defense", "Take less damage.", "DamageTaken", "Mult", -0.02, -0.002),
	-- Rogue
	Ruthless = passive("Ruthless", "Ruthless", "Rogue", "Assassin", "Damage", "Crits hit harder.", "CritMultiplier", "Add", 0.06, 0.006),
	FirstBlood = passive("FirstBlood", "First Blood", "Rogue", "Assassin", "Damage", "Your first hit on each enemy deals much more.", "OpeningStrike", "Add", 0.3, 0.02),
	Toxicology = passive("Toxicology", "Toxicology", "Rogue", "Assassin", "Damage", "More damage dealt.", "DamageDealt", "Mult", 0.025, 0.0025),
	ShadowArts = passive("ShadowArts", "Shadow Arts", "Rogue", "Assassin", "Damage", "Higher crit chance.", "CritChance", "Add", 0.015, 0.0015),
	Footwork = passive("Footwork", "Footwork", "Rogue", "Duelist", "Defense", "Take less damage.", "DamageTaken", "Mult", -0.02, -0.002),
	Finesse = passive("Finesse", "Finesse", "Rogue", "Duelist", "Damage", "Higher crit chance.", "CritChance", "Add", 0.015, 0.0015),
	Tempo = passive("Tempo", "Tempo", "Rogue", "Duelist", "Damage", "Attack faster.", "AttackSpeed", "Mult", 0.03, 0.003),
	Poise = passive("Poise", "Poise", "Rogue", "Duelist", "Defense", "More defense.", "Defense", "Mult", 0.03, 0.003),
	-- Summoner
	GravePact = passive("GravePact", "Grave Pact", "Summoner", "Necromancer", "Healing", "Heal for a share of the damage you deal.", "Lifesteal", "Add", 0.01, 0.001),
	DarkRitual = passive("DarkRitual", "Dark Ritual", "Summoner", "Necromancer", "Damage", "More attack.", "Attack", "Mult", 0.03, 0.003),
	Ossify = passive("Ossify", "Ossify", "Summoner", "Necromancer", "Defense", "More defense.", "Defense", "Mult", 0.03, 0.003),
	NecroticTouch = passive("NecroticTouch", "Necrotic Touch", "Summoner", "Necromancer", "Damage", "More damage dealt.", "DamageDealt", "Mult", 0.025, 0.0025),
	AncestralWisdom = passive("AncestralWisdom", "Ancestral Wisdom", "Summoner", "SpiritCaller", "Healing", "Stronger healing.", "HealingDealt", "Mult", 0.04, 0.004),
	SpiritHaste = passive("SpiritHaste", "Spirit Haste", "Summoner", "SpiritCaller", "Damage", "Skills recharge faster.", "Haste", "Add", 0.02, 0.002),
	Ethereal = passive("Ethereal", "Ethereal", "Summoner", "SpiritCaller", "Defense", "Take less damage.", "DamageTaken", "Mult", -0.02, -0.002),
	GuidingSpirits = passive("GuidingSpirits", "Guiding Spirits", "Summoner", "SpiritCaller", "Damage", "More attack.", "Attack", "Mult", 0.03, 0.003),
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
	Berserker = {
		Closes = { "ShieldBash", "ShieldWall", "Taunt" },
		ClosesPassives = { "IronHide" },
		Skills = { "RagingStrike", "Bloodthirst", "Rampage", "Recklessness", "BerserkersRage", "SkullSplitter" },
		Passives = { "Bloodlust", "Fury", "Savagery", "Wrath" },
	},
	Guardian = {
		Closes = { "CrushingBlow", "LastStand" },
		ClosesPassives = { "BruteForce" },
		Skills = { "ShieldSlam", "Intervene", "Provoke", "LastBastion", "HoldTheLine", "ShieldCharge" },
		Passives = { "Stalwart", "ThickPlate", "GuardiansOath", "Unshakable" },
	},
	Priest = {
		Closes = { "Judgment", "Smite" },
		ClosesPassives = { "Devotion" },
		Skills = { "Mend", "PrayerOfHealing", "HolyWard", "CleansingLight", "DivineHymn", "Beacon", "Rebuke" },
		Passives = { "Benediction", "Serenity", "Grace", "Faith" },
	},
	Templar = {
		Closes = { "GroupHeal", "Resurrection" },
		ClosesPassives = { "HolyLight" },
		Skills = { "CrusaderStrike", "Consecration", "RighteousFury", "HammerOfJustice", "SealOfLight", "DivineStorm" },
		Passives = { "Zeal", "Conviction", "Sanctity", "Purity" },
	},
	Pyromancer = {
		Closes = { "Blizzard" },
		ClosesPassives = { "WardedRobes" },
		Skills = { "Scorch", "FlameWave", "Combustion", "Pyroblast", "LivingBomb", "Firestorm" },
		Passives = { "Kindling", "Ignition", "Wildfire", "Heatwave" },
	},
	FrostWeaver = {
		Closes = { "Fireball", "Meteor" },
		ClosesPassives = { "Focus" },
		Skills = { "Frostbolt", "IceLance", "FrostNova", "IceBarrier", "ColdSnap", "Shatter", "FrozenOrb", "Avalanche" },
		Passives = { "Permafrost", "Frostbite", "GlacialFocus", "WintersGrasp" },
	},
	Assassin = {
		Closes = { "Flurry", "Smokescreen" },
		ClosesPassives = { "Nimble" },
		Skills = { "Ambush", "Garrote", "Envenom", "ColdBlood", "KidneyShot", "Assassinate" },
		Passives = { "Ruthless", "FirstBlood", "Toxicology", "ShadowArts" },
	},
	Duelist = {
		Closes = { "Vanish", "Shadowstep" },
		ClosesPassives = { "Lethality" },
		Skills = { "Lunge", "Feint", "EnGarde", "Fleche", "Disarm", "CoupDeGrace" },
		Passives = { "Footwork", "Finesse", "Tempo", "Poise" },
	},
	Necromancer = {
		Closes = { "WraithSwarm", "Haunt" },
		ClosesPassives = {},
		Skills = { "BoneSpear", "CorpseExplosion", "BoneWall", "DeathGrip", "UnholyFrenzy", "ArmyOfTheDead" },
		Passives = { "GravePact", "DarkRitual", "Ossify", "NecroticTouch" },
	},
	SpiritCaller = {
		Closes = { "RaiseSkeleton", "CallTitan", "Devour" },
		ClosesPassives = { "Vampirism" },
		Skills = { "SpiritBolt", "AncestralWard", "TotemOfVigor", "SpiritLink", "Hex", "SpiritWalk" },
		Passives = { "AncestralWisdom", "SpiritHaste", "Ethereal", "GuidingSpirits" },
	},
}

-- class passives added to a class PassivePool (Config/Classes reads this)
local ClassPassives = {
	Ranger = { "BeastLore" },
}

return { Abilities = Abilities, Statuses = Statuses, Passives = Passives, Paths = Paths, ClassPassives = ClassPassives }
