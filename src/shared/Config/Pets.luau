--[[
	Pets (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Pets

	Pets are companions that follow a hero and grant combat bonuses. For now
	they do not fight themselves ("pets as combatants" is on the roadmap), so
	their bonuses are deliberately small: the balance headroom is kept for
	stronger pets later. Ownership is PERMANENT (Permanent.Pets); levels and
	levels, pet XP and the equipped pet also carry across seasons (Permanent.PetLevels / PetXP / ActivePet). Levels go to 50 and are slow: a long account goal.

	Each pet:
	  Rarity       Common / Rare / Epic (Config/Rarities colours)
	  UnlockStage  you receive it the first time you clear this stage
	  Look         { Shape = "Ball"|"Cat"|"Wisp", Color = {r,g,b}, Size }
	  Power        optional multiplier on every stat line (season prize pets use 1.7-2.0 so they out-stat every wishable pet)
	  Bonus        { Stat, Mode = "Add"|"Mul", Base, PerLevel }
	               value at level L = Base + PerLevel * (L - 1)
	               (Mul adds a fraction: 0.05 = +5%; Add adds the raw number)

	Every number is a PLACEHOLDER to be tuned.
]]

return {
	MaxLevel = 120, -- the same as the player's cap; a pet can never be above the player's CURRENT level though (Pets.LevelCap)
	-- Pets level from combat: every won fight gives the active pet PetXPShare of the XP the hero earned, and a pet level costs
	-- XPFactor of what the same hero level costs, so a pet climbs faster than its owner until it meets the owner's level.
	XPFactor = 0.5,
	PetXPShare = 1.0,
	-- The active pet's level opens the pet gear slots (see Config/PetGear): slot n opens at GearSlotLevels[n]
	GearSlotLevels = { 5, 10, 18, 28 },
	-- Duplicates are banked as copies (Permanent.PetCopies). The player spends RankCost[rank] copies to rank the
	-- pet up by hand (Permanent.PetRanks), up to MaxRank. A rank adds RankBonus (a fraction) of the pet's stats and
	-- raises its skill level by one. Pets level separately from food/fighting.
	MaxRank = 6,
	RankCost = { 1, 1, 2, 2, 3 }, -- copies to go from rank r to r+1 (9 copies for a max rank pet)
	RankBonus = 0.4, -- (old: linear +40% stats per rank; replaced by RankGrowth 2026-12-15, kept for old callers)
	-- 2026-12-15 (owner): ranks are the long pet goal. Each rank multiplies the pet's stats AND its strike + skill power by
	-- (1 + RankGrowth[rarity]) (Pets.RankMult), and still adds +1 skill level. Owner rule: a rank 1 Legendary beats every
	-- Epic below max rank, a max-rank Epic beats a rank 1 Legendary; Legendaries are the endgame (huge at max rank).
	-- Measured with tools/sim/runners/petladder.luau (BALANCE.md "Pet ladder").
	RankGrowth = { Common = 0.25, Rare = 0.25, Epic = 0.2, Legendary = 0.2 },
	DupFallbackXP = 80, -- (old) pet XP for a duplicate of a maxed pet; duplicates past what ranking needs are now shards
	-- Pet shards: once a pet has all the copies it needs to reach max rank, every further duplicate becomes one shard of
	-- its rarity. PetCost shards of a rarity buy a pet of that rarity (a copy, or the pet itself if not owned yet).
	-- CondenseCost shards of one rarity make one shard of the next rarity up.
	Shards = { PetCost = 30, CondenseCost = 10, Order = { "Common", "Rare", "Epic", "Legendary" } },
	-- Pet food fed to a pet already at its owner's level is not wasted (2026-11-22): its XP fills a bar that pays one pet
	-- shard of that pet's rarity per XPPerShard (16,000 = 10 Pet Snacks or 1.6 Pet Feasts).
	FoodOverflow = { XPPerShard = 16000 },
	-- Collecting counts: every owned pet adds points (more for rarer pets, times its rank) and each point is a small permanent
	-- bonus to Attack and Max Health, whether or not that pet is equipped.
	Collection = { Points = { Common = 1, Rare = 2, Epic = 4, Legendary = 8 }, PerPoint = 0.002, Stats = { "Attack", "MaxHealth" } },
	-- Every pet hit (its strike and its skill) is multiplied by this; Beastmaster paths add the PetDamage stat on top.
	DamageScale = 6,
	-- Pet roles (owner 2026-12-19): Damage pets hit, Tank pets guard, Support pets heal / shield / buff. Beastmaster skills
	-- do different things for each role (IfPetRole effects). Damage pets' strike and skill use only this share of their
	-- Power (owner 2026-12-19: one rank 1 damage Legendary dealt 53-60% of a whole party's damage; BALANCE.md
	-- "Pet damage in a party"). Their stats keep the full Power.
	DamageRolePower = 0.45,
	-- Damage pets' stats get this much more than their Power (2026-12-23): it gives back part of the solo worth their hits
	-- lost, through the hero's own numbers, so the pet's share of a party's damage stays low (BALANCE.md "Pet ladder after
	-- the damage pet cut")
	DamageRoleStatPower = 1.5,
	-- Every pet's plain strike uses this share of its Power (tank and support pets too: their job is their skill, which
	-- keeps full power; a Thornback's strike out-hit an Ember Drake's once damage pets were cut). An explicit SkillPower
	-- (Colossling, set by the owner 2026-12-17) is used as it is.
	StrikePower = 0.45,
	-- Every equipped pet also strikes on its own (ability Pet_Strike_<Rarity>, level = rank).
	Strike = { Cooldown = 3.5 },
	-- Stat sizes at Share 1 for a Common pet; Share splits them (a one-stat pet gets 1.25, a two-stat pet 0.7 + 0.5,
	-- so the single-stat pet is better at its stat). Mul = +fraction, Add = raw number.
	StatUnits = {
		MaxHealth = { Mode = "Mul", Base = 0.09, PerLevel = 0.0024 },
		Attack = { Mode = "Mul", Base = 0.09, PerLevel = 0.0024 },
		Defense = { Mode = "Mul", Base = 0.09, PerLevel = 0.0024 },
		AttackSpeed = { Mode = "Mul", Base = 0.08, PerLevel = 0.0021 },
		CritChance = { Mode = "Add", Base = 0.06, PerLevel = 0.0015 },
		CritMultiplier = { Mode = "Add", Base = 0.3, PerLevel = 0.006 },
		Haste = { Mode = "Add", Base = 0.05, PerLevel = 0.0012 },
	},
	RarityMult = { Common = 1, Rare = 1.5, Epic = 2.2, Legendary = 3.2 },

	-- Slimey is a gift for clearing stage 1; Foxling for stage 5. Every other pet comes from the Wishing Tree
	-- (Wish = true). Each one has its own look and its own stat, so no two feel alike.
	Order = {
		"Slimey", "Foxling", "Mossback", "Pebbles", "Cottonpuff", "Chirpy",
		"Wisp", "Emberkit", "Shellby", "Zephyr",
		"Frostwing", "Starbun", "Thornback",
		"EmberDrake", "Aurora", "Moonlynx", "Stormhorn", "Colossling",
		"Hearthhound", "Bannerling", "Vaultmimic", "Wardenowl", "Charterfox", "Hearthdrake", "Oathgriffin", -- guild pets (Guild = true)
		"Crownling", "Laurelwing", "Bannerhound", "Haloette", "Arcanix", "Skyhawk", "Shadowcat", "Spiritling", -- season prizes (Reward = true): never from the Wishing Tree
	},

	Defs = {
		Slimey = {
			Id = "Slimey", Role = "Support", DisplayName = "Slimey", Rarity = "Common", UnlockStage = 1,
			Look = { Shape = "Ball", Color = { 110, 205, 120 }, Size = 1.1 },
			Stats = { { Stat = "MaxHealth", Share = 1.25 } },
			Skill = { Name = "Goo Bubble", Text = "Wraps the most hurt ally in a shield." },
		},
		Foxling = {
			Id = "Foxling", Role = "Damage", DisplayName = "Foxling", Rarity = "Common", UnlockStage = 5,
			Look = { Shape = "Cat", Color = { 240, 150, 70 }, Size = 1.1 },
			Stats = { { Stat = "Attack", Share = 1.25 } },
			Skill = { Name = "Fox Fire", Text = "Burns an enemy with a flicker of flame." },
		},
		Mossback = {
			Id = "Mossback", Role = "Tank", DisplayName = "Mossback", Rarity = "Common", Wish = true,
			Look = { Shape = "Turtle", Color = { 90, 150, 110 }, Size = 1.3 },
			Stats = { { Stat = "Defense", Share = 0.7 }, { Stat = "MaxHealth", Share = 0.5 } },
			Skill = { Name = "Mossy Guard", Text = "Raises the whole party's defense." },
		},
		Pebbles = {
			Id = "Pebbles", Role = "Tank", DisplayName = "Pebbles", Rarity = "Common", Wish = true,
			Look = { Shape = "Ball", Color = { 150, 150, 160 }, Size = 1.0, Material = "Slate" },
			Stats = { { Stat = "MaxHealth", Share = 1.25 } },
			Skill = { Name = "Rockfall", Text = "Drops rocks on every enemy when two or more are up." },
		},
		Cottonpuff = {
			Id = "Cottonpuff", Role = "Support", DisplayName = "Cottonpuff", Rarity = "Common", Wish = true,
			Look = { Shape = "Bunny", Color = { 245, 240, 235 }, Size = 1.0 },
			Stats = { { Stat = "AttackSpeed", Share = 0.7 }, { Stat = "Attack", Share = 0.5 } },
			Skill = { Name = "Soft Landing", Text = "Heals the most hurt ally." },
		},
		Chirpy = {
			Id = "Chirpy", Role = "Support", DisplayName = "Chirpy", Rarity = "Common", Wish = true,
			Look = { Shape = "Bird", Color = { 255, 214, 90 }, Size = 0.9 },
			Stats = { { Stat = "CritChance", Share = 1.25 } },
			Skill = { Name = "Cheerful Song", Text = "Boosts the whole party's attack." },
		},
		Wisp = {
			Id = "Wisp", Role = "Damage", DisplayName = "Spark Wisp", Rarity = "Rare", Wish = true,
			Look = { Shape = "Wisp", Color = { 150, 210, 255 }, Size = 1 },
			Stats = { { Stat = "CritChance", Share = 0.7 }, { Stat = "Haste", Share = 0.5 } },
			Skill = { Name = "Spark", Text = "Zaps an enemy with magic." },
		},
		Emberkit = {
			Id = "Emberkit", Role = "Damage", DisplayName = "Emberkit", Rarity = "Rare", Wish = true,
			Look = { Shape = "Cat", Color = { 235, 90, 50 }, Size = 1.15, Glow = true },
			Stats = { { Stat = "Attack", Share = 0.7 }, { Stat = "CritChance", Share = 0.5 } },
			Skill = { Name = "Ember Claw", Text = "A heavy fiery swipe at one enemy." },
		},
		Shellby = {
			Id = "Shellby", Role = "Tank", DisplayName = "Shellby", Rarity = "Rare", Wish = true,
			Look = { Shape = "Turtle", Color = { 80, 170, 200 }, Size = 1.25 },
			Stats = { { Stat = "MaxHealth", Share = 1.25 } },
			Skill = { Name = "Tidal Shell", Text = "Shields the whole party." },
		},
		Zephyr = {
			Id = "Zephyr", Role = "Support", DisplayName = "Zephyr", Rarity = "Rare", Wish = true,
			Look = { Shape = "Bird", Color = { 130, 200, 235 }, Size = 1.1 },
			Stats = { { Stat = "AttackSpeed", Share = 0.7 }, { Stat = "Haste", Share = 0.5 } },
			Skill = { Name = "Tailwind", Text = "Speeds up the whole party's attacks for a while." },
		},
		Frostwing = {
			Id = "Frostwing", Role = "Damage", DisplayName = "Frostwing", Rarity = "Epic", Power = 1.32, Wish = true, -- petladder 2026-12-15: Power 1.32 (stats AND strike/skill)
			Look = { Shape = "Bird", Color = { 190, 230, 255 }, Size = 1.35, Glow = true },
			Stats = { { Stat = "CritMultiplier", Share = 0.7 }, { Stat = "AttackSpeed", Share = 0.5 } },
			Skill = { Name = "Cold Snap", Text = "Freezing wind hits every enemy." },
		},
		Starbun = {
			Id = "Starbun", Role = "Support", DisplayName = "Starbun", Rarity = "Epic", Power = 0.86, Wish = true, -- petladder 2026-12-15: Power 0.86 (stats AND strike/skill)
			Look = { Shape = "Bunny", Color = { 200, 160, 255 }, Size = 1.2, Glow = true },
			Stats = { { Stat = "Attack", Share = 1.25 } },
			Skill = { Name = "Star Wish", Text = "Heals the whole party." },
		},
		Thornback = {
			Id = "Thornback", Role = "Tank", DisplayName = "Thornback", Rarity = "Epic", Power = 1.68, Wish = true, -- petladder 2026-12-15: Power 1.68 (stats AND strike/skill)
			Look = { Shape = "Turtle", Color = { 70, 120, 70 }, Size = 1.5, Spikes = true },
			Stats = { { Stat = "Defense", Share = 0.7 }, { Stat = "MaxHealth", Share = 0.5 } },
			Skill = { Name = "Thorn Armor", Text = "Toughens its owner against hits." },
		},
		EmberDrake = {
			Id = "EmberDrake", Role = "Damage", DisplayName = "Ember Drake", Rarity = "Legendary", Power = 2.18, Wish = true, -- petladder 2026-12-16: Power 2.18 (stats AND strike/skill)
			Look = { Shape = "Drake", Color = { 230, 70, 40 }, Size = 1.6, Glow = true },
			Stats = { { Stat = "Attack", Share = 0.7 }, { Stat = "CritMultiplier", Share = 0.5 } },
			Skill = { Name = "Dragonfire", Text = "Breathes fire on every enemy." },
		},
		Colossling = {
			Id = "Colossling", Role = "Tank", DisplayName = "Colossling", Rarity = "Legendary", Power = 3.00, SkillPower = 1.0, Boss = true, -- petladder 2026-12-16: Power 3.00; owner 2026-12-17: a TANK pet, its strike/skill at SkillPower 1.0 (was 3.00: ~58% of a party's damage)
			Look = { Shape = "Golem", Color = { 80, 150, 95 }, Size = 1.5 },
			Stats = { { Stat = "MaxHealth", Share = 0.7 }, { Stat = "Defense", Share = 0.5 } },
			Skill = { Name = "Colossal Stomp", Text = "Stomps every enemy, shields its owner from its health and braces them." },
		},
		Aurora = {
			Id = "Aurora", Role = "Support", DisplayName = "Aurora", Rarity = "Legendary", Wish = true, Power = 1.15, -- petladder 2026-12-16: Power 1.15 (stats AND strike/skill)
			Look = { Shape = "Aurora", Color = { 120, 255, 200 }, Size = 1.4 }, -- its own shape since 2026-12-01 (was a plain Wisp)
			Stats = { { Stat = "MaxHealth", Share = 0.6 }, { Stat = "Haste", Share = 0.6 } }, -- was Haste 0.7 + Crit 0.5 (2026-11-26: worth +41% to a Mage, +17% to a Warrior)
			Skill = { Name = "Aurora Veil", Text = "Heals and shields the whole party." },
		},
		-- Banner Legendaries (owner 2026-12-01): each Wishing Tree banner features two (Config/Wishing Featured)
		Moonlynx = {
			Id = "Moonlynx", Role = "Damage", DisplayName = "Moonlynx", Rarity = "Legendary", Wish = true, Power = 1.73, -- petladder 2026-12-16: Power 1.73 (stats AND strike/skill)
			Look = { Shape = "Lynx", Color = { 58, 46, 104 }, Size = 2.2, Accent = { 150, 100, 255 } },
			Stats = { { Stat = "CritChance", Share = 0.4 }, { Stat = "CritMultiplier", Share = 0.4 } }, -- 2026-12-23: was CritChance 0.7 + Haste 0.5: the crit chance sat at the cap (more stats did nothing)
			Skill = { Name = "Eclipse Pounce", Text = "Pounces on your target: a heavy blow, far harder on a weakened foe, that leaves it Exposed." },
		},
		Stormhorn = {
			Id = "Stormhorn", Role = "Damage", DisplayName = "Stormhorn", Rarity = "Legendary", Wish = true, Power = 2.96, -- petladder 2026-12-16: Power 2.96 (stats AND strike/skill)
			Look = { Shape = "Stag", Color = { 238, 226, 196 }, Size = 2.0, Accent = { 110, 200, 255 } },
			Stats = { { Stat = "AttackSpeed", Share = 0.7 }, { Stat = "MaxHealth", Share = 0.5 } },
			Skill = { Name = "Thunder Stampede", Text = "Charges through every enemy on a crack of lightning and stuns your target." },
		},
		-- Guild pets (Guild = true): only from the Guild Wish (see Config/Guilds.Wish), never the Wishing Tree or shards
		Hearthhound = {
			Id = "Hearthhound", Role = "Tank", DisplayName = "Hearthhound", Rarity = "Rare", Guild = true,
			Look = { Shape = "Cat", Color = { 230, 150, 80 }, Size = 1.15 },
			Stats = { { Stat = "Defense", Share = 0.7 }, { Stat = "MaxHealth", Share = 0.5 } },
			Skill = { Name = "Hearth Ward", Text = "Shields the whole party." },
		},
		Bannerling = {
			Id = "Bannerling", Role = "Damage", DisplayName = "Bannerling", Rarity = "Rare", Guild = true,
			Look = { Shape = "Wisp", Color = { 220, 70, 70 }, Size = 1.1 },
			Stats = { { Stat = "Attack", Share = 0.7 }, { Stat = "Haste", Share = 0.5 } },
			Skill = { Name = "Rallying Bolt", Text = "A bolt of banner-light hits one enemy." },
		},
		Vaultmimic = {
			Id = "Vaultmimic", Role = "Damage", DisplayName = "Vaultmimic", Rarity = "Rare", Guild = true,
			Look = { Shape = "Ball", Color = { 200, 160, 60 }, Size = 1.2 },
			Stats = { { Stat = "CritChance", Share = 0.7 }, { Stat = "Attack", Share = 0.5 } },
			Skill = { Name = "Mimic Bite", Text = "A snapping bite on one enemy." },
		},
		Wardenowl = {
			Id = "Wardenowl", Role = "Support", DisplayName = "Warden Owl", Rarity = "Epic", Guild = true, Power = 0.93, -- petladder 2026-12-15: Power 0.93 (stats AND strike/skill)
			Look = { Shape = "Bird", Color = { 120, 150, 200 }, Size = 1.35, Glow = true },
			Stats = { { Stat = "MaxHealth", Share = 0.8 }, { Stat = "Defense", Share = 0.4 } },
			Skill = { Name = "Watchful Mend", Text = "Heals every ally." },
		},
		Charterfox = {
			Id = "Charterfox", Role = "Damage", DisplayName = "Charterfox", Rarity = "Epic", Power = 1.10, Guild = true, -- petladder 2026-12-15: Power 1.10 (stats AND strike/skill)
			Look = { Shape = "Cat", Color = { 250, 120, 50 }, Size = 1.3 },
			Stats = { { Stat = "Attack", Share = 0.8 }, { Stat = "CritMultiplier", Share = 0.4 } },
			Skill = { Name = "Charter Flame", Text = "Fire sweeps over every enemy." },
		},
		Hearthdrake = {
			Id = "Hearthdrake", Role = "Damage", DisplayName = "Hearthdrake", Rarity = "Legendary", Power = 1.96, Guild = true, -- petladder 2026-12-16: Power 1.96 (stats AND strike/skill)
			Look = { Shape = "Drake", Color = { 255, 120, 60 }, Size = 1.6, Glow = true },
			Stats = { { Stat = "Attack", Share = 0.7 }, { Stat = "MaxHealth", Share = 0.5 } },
			Skill = { Name = "Hearthstorm", Text = "Scorches every enemy." },
		},
		Oathgriffin = {
			Id = "Oathgriffin", Role = "Support", DisplayName = "Oathkeeper Griffin", Rarity = "Legendary", Guild = true, Power = 1.86, -- petladder 2026-12-16: Power 1.86 (stats AND strike/skill)
			Look = { Shape = "Bird", Color = { 240, 210, 120 }, Size = 1.6, Glow = true },
			Stats = { { Stat = "Defense", Share = 0.6 }, { Stat = "CritChance", Share = 0.5 } },
			Skill = { Name = "Oath Mantle", Text = "Heals and shields the whole party." },
		},
		-- Season prizes (see Config/SeasonRewards): not wishable, only earned by placing at the end of a season.
		Crownling = {
			Id = "Crownling", Role = "Damage", DisplayName = "Crownling", Rarity = "Legendary", Reward = true, Power = 1.77, -- petladder 2026-12-16: Power 1.77 (stats AND strike/skill)
			Look = { Shape = "Drake", Color = { 255, 205, 70 }, Size = 1.6, Glow = true },
			Stats = { { Stat = "Attack", Share = 0.8 }, { Stat = "CritChance", Share = 0.5 } },
			Skill = { Name = "Royal Decree", Text = "Strikes every enemy and shields the party." },
		},
		Laurelwing = {
			Id = "Laurelwing", Role = "Support", DisplayName = "Laurelwing", Rarity = "Legendary", Reward = true, Power = 3.08, -- petladder 2026-12-16: Power 3.08; 2026-12-19: a SUPPORT pet (Victory March buffs; its strike dealt 42% of a party's damage before StrikePower)
			Look = { Shape = "Wisp", Color = { 160, 220, 110 }, Size = 1.4 },
			Stats = { { Stat = "AttackSpeed", Share = 0.7 }, { Stat = "Attack", Share = 0.5 } },
			Skill = { Name = "Victory March", Text = "Whips the whole party into a frenzy: attack and attack speed up." },
		},
		Bannerhound = {
			Id = "Bannerhound", Role = "Tank", DisplayName = "Bannerhound", Rarity = "Epic", Reward = true, Power = 0.96, -- petladder 2026-12-16: Power 0.96 (stats AND strike/skill)
			Look = { Shape = "Cat", Color = { 200, 80, 70 }, Size = 1.3 },
			Stats = { { Stat = "Defense", Share = 0.7 }, { Stat = "MaxHealth", Share = 0.5 } },
			Skill = { Name = "Banner Guard", Text = "Raises the whole party's defense and shields it." },
		},
		Haloette = {
			Id = "Haloette", Role = "Support", DisplayName = "Haloette", Rarity = "Epic", Reward = true, Power = 0.50, -- petladder 2026-12-16: Power 0.50 (stats AND strike/skill)
			Look = { Shape = "Wisp", Color = { 255, 240, 170 }, Size = 1.3, Glow = true },
			Stats = { { Stat = "MaxHealth", Share = 0.8 }, { Stat = "CritMultiplier", Share = 0.4 } },
			Skill = { Name = "Halo Mend", Text = "Heals the most hurt ally a lot and the rest a little." },
		},
		Arcanix = {
			Id = "Arcanix", Role = "Damage", DisplayName = "Arcanix", Rarity = "Epic", Reward = true, Power = 1.12, -- petladder 2026-12-16: Power 1.12 (stats AND strike/skill)
			Look = { Shape = "Wisp", Color = { 170, 120, 255 }, Size = 1.3, Glow = true },
			Stats = { { Stat = "Attack", Share = 0.8 }, { Stat = "CritMultiplier", Share = 0.4 } },
			Skill = { Name = "Arcane Echo", Text = "A wave of arcane energy hits every enemy." },
		},
		Skyhawk = {
			Id = "Skyhawk", Role = "Damage", DisplayName = "Skyhawk", Rarity = "Epic", Reward = true, Power = 1.26, -- petladder 2026-12-16: Power 1.18, raised to 1.26 so its rank 6 beats a rank 1 Legendary (stats AND strike/skill)
			Look = { Shape = "Bird", Color = { 120, 190, 240 }, Size = 1.3 },
			Stats = { { Stat = "AttackSpeed", Share = 0.7 }, { Stat = "Haste", Share = 0.5 } },
			Skill = { Name = "Hawk Strike", Text = "Dives on an enemy and marks it to take more damage." },
		},
		Shadowcat = {
			Id = "Shadowcat", Role = "Damage", DisplayName = "Shadowcat", Rarity = "Epic", Reward = true, Power = 0.91, -- petladder 2026-12-16: Power 0.91 (stats AND strike/skill)
			Look = { Shape = "Cat", Color = { 80, 70, 110 }, Size = 1.3 },
			Stats = { { Stat = "Attack", Share = 0.7 }, { Stat = "CritChance", Share = 0.5 } },
			Skill = { Name = "Shadow Pounce", Text = "Pounces on an enemy; its owner attacks faster for a moment." },
		},
		Spiritling = {
			Id = "Spiritling", Role = "Support", DisplayName = "Spiritling", Rarity = "Epic", Reward = true, Power = 0.35, -- petladder 2026-12-16: Power 0.35 (stats AND strike/skill)
			Look = { Shape = "Wisp", Color = { 120, 230, 210 }, Size = 1.3, Glow = true },
			Stats = { { Stat = "MaxHealth", Share = 0.7 }, { Stat = "Attack", Share = 0.5 } },
			Skill = { Name = "Spirit Link", Text = "Heals the most hurt ally and shields them." },
		},
	},
}
