--[[
	SkillProgress (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > SkillProgress

	How a skill grows. Every owned skill has
	  Tier   its rarity as YOU hold it (Common < Rare < Epic < Legendary). A skill starts at its own base rarity.
	         Pulling a higher-tier copy at the Wishing Tree does NOT change it by itself: it waits as an upgrade the
	         player applies by hand (Skills page > Upgrade).
	  Rank   1..MaxRank, raised by hand with XP. Duplicate copies of a skill turn into XP.

	The skill fights at level  Rank + (TierBonus[Tier] - TierBonus[its base rarity])  (a Common skill held at Legendary
	maxes at 10 + 10 = 20, the old slot-level cap), so each tier above its own is worth several ranks.

	  RankXP[r]   XP to go from rank r to r+1
	  DupXP       XP a spare copy of that rarity gives (any copy that is not an upgrade)

	PACING (placeholder; simulated with Bright-tier skill wishes, a class has ~12 skills incl. its subclass):
	  a Bright wish drops ~23 XP on average, spread over every skill of the class
	  100 wishes -> the best four skills are around level 12-13 (no skill maxed yet)
	  200 wishes -> about 2 skills at max rank, the best four around level 15
	  300 wishes -> about 5 skills at max rank, the best four around level 16
	A full season of play is roughly 250-350 skill wishes (Wishstones from stages, daily quests, the pass and
	the daily login), so an engaged player maxes a few skills and a spender (extra wishes) maxes more.
]]

return {
	-- 2026-12-16 (owner): a skill's level goes up to the HERO's level (MaxRank = the level cap, 120). Gold levels it one level
	-- at a time (Gold below); a spare copy of that skill or a Skill Tome (any skill) gives a level at once, but only below the
	-- hero's level. Copies of a skill at 120 pay Skill Shards. The Skill Trainer's slot levels are gone (gold refunded).
	MaxRank = 120,
	-- gold for level L -> L+1 = Wins(L) wins' gold at stage StagePerLevel * L (Progression.GoldCurve, like merc prices), so the
	-- price follows the gold a hero of that level earns: Wins = Base + PerLevel * L
	Gold = { Base = 2, PerLevel = 0.5, StagePerLevel = 1.5 },
	CopyLevels = 1, -- levels a spare copy gives
	TomeLevels = 1, -- levels a Skill Tome gives (any skill)
	-- a skill's COMBAT level (what its numbers use, Config/Abilities PerLevel) = 1 + (level - 1) * CombatPerLevel: level 120
	-- fights like the old level 40 (rank 20 + slot 20), so the skills' own per-level numbers did not need retuning
	CombatPerLevel = 39 / 119,
	-- each level above 1 also adds this to the skill's damage, heals and shields (StatCalc; on top of its own PerLevel numbers)
	PowerPerLevel = 0.01, -- 2026-12-17: +1% a level (sim: skills 7-11% of a Mage/Warrior at L90, pace in range)
	-- the skill's COMBAT level = rank + tier head start + (the level of the SLOT it sits in - 1); the slot is leveled with gold at the Skill Trainer
	MaxLevel = 40, -- the top COMBAT level
	-- slow at the top: each rank costs ~24 percent more than the one before (3663 XP from rank 1 to 20)
	RankXP = { 15, 19, 23, 29, 35, 44, 55, 68, 84, 104, 129, 160, 198, 246, 305, 378, 469, 581, 721 },
	TierBonus = { Common = 0, Rare = 2, Epic = 5, Legendary = 9 }, -- a higher TIER is a head start of several ranks (each rank adds to the skill's numbers)
	DupXP = { Common = 10, Rare = 25, Epic = 60, Legendary = 150 },
	-- a copy that can no longer raise the skill's rank (max rank) pays Skill Shards instead (Go Go Muffin / Ulala style compensation)
	DupShards = { Common = 2, Rare = 5, Epic = 12, Legendary = 30 },
	TierOrder = { "Common", "Rare", "Epic", "Legendary" },
	-- unowned skills are this much more likely to be picked than owned ones (so new skills turn up early)
	-- (2026-12-13: 1 = every skill of the class is equally likely, owner: "everything can just have an equal roll")
	NewSkillWeight = 1,

	-- 2026-12-13 (owner): no skill rarity. A skill is just "Level N" (= Rank); every spare copy is the same, and ONE button,
	-- Level up, spends CopyCost[rank] copies for one level. RankXP / CopyXP (about the old average copy) gives the cost.
	-- Old saves (Tier, XP, Copies by rarity) are turned into rank + copy count by SkillProgress on first read.
	CopyXP = 25,
	CopyShards = 250, -- (old wish path) a copy of a skill with every star pays this many Skill Shards
	-- 2026-12-15 (owner: skills should matter like gear and pets): SKILL COLLECTION. Every level above 1 of every skill the
	-- hero owns (worn or not) adds PerLevel to these stats, like the pet collection. Skill levels used to add damage to the
	-- worn skills only (~0-6% of a hero's strength at L60 in the sim bot's SHARE lines); this makes every copy count.
	-- 2026-12-16: levels now go to 120 by gold, so a level is worth far less here (25 skills at 120 = +45%)
	Collection = { PerLevel = 0.00015, Stats = { "Attack", "MaxHealth" } },
	-- Skill Tomes (consumable "SkillTome" in Season.Stash): from stage bosses (every BossEvery-th frontier stage), dungeon full clears and
	-- the daily quest bonus
	Tomes = { Boss = 1, Dungeon = 1, DailyBonus = 2 },

	-- 2026-12-28 (owner): SKILL STARS. Gold levels a skill (to the hero's level); Skill Shards give it stars, which gold
	-- cannot buy. Star n costs Shards[n] Skill Shards (press Star up on the Skills page). Each star adds its Boost
	-- (Combat/SkillBoost fields: Power, Cooldown, Duration, Strength); they add up.
	-- Shard income from the sim bot: ~2.5K at L40, ~41K at L60, ~93K at L70 (stages pay more shards the further you are):
	-- a 5-skill bar at 5 stars (115K) lands around L75.
	Stars = {
		Max = 5,
		Shards = { 2000, 3000, 4000, 6000, 8000 }, -- 23K shards from 0 to 5 stars
		Boosts = {
			{ Power = 0.06 }, -- ★1 +6% damage, heals, shields
			{ Power = 0.06 }, -- ★2 +6%
			{ Cooldown = 0.1 }, -- ★3 cooldown -10%
			{ Power = 0.08 }, -- ★4 +8%
			{ Power = 0.1, Duration = 1, Strength = 0.1 }, -- ★5 AWAKENED: +10%, its effects last 1 s longer and are 10% stronger
		},
	},
	-- Old saves (skill wishes gave copies until 2026-12-28): each spare copy becomes this many shards, once
	CopyToShards = 1000,

	-- 2026-12-28 (owner): SKILLS ARE NOT WISHED ANY MORE, they unlock with progress (Shared/SkillUnlocks).
	-- A new hero owns its class's DefaultLoadout (role skill + interrupt). The other class skills open one per stage boss
	-- (ClassStages[i] = the frontier stage for the i-th, in ClassOrder[class] or else AbilityPool order).
	-- A path opens PathAtPick of its skills when picked, then one per PathEvery stages from max(PathFrom, the frontier at
	-- the pick). Advanced paths the same, counted from their own pick.
	Unlocks = {
		ClassStages = { 10, 20, 30, 40, 50, 60 },
		PathAtPick = 2,
		PathFrom = 40,
		PathEvery = 10,
		-- 2026-12-30 (owner): stronger skills unlock LATER, so nobody gets the best one early and keeps it forever.
		-- Weakest first, from tools/sim/runners/skillorder.luau (damage + healing + shields + status value per second, the
		-- skill alone in the bar). Survival skills (revive, escape, emergency shields) measure ~0 (situational, not
		-- what a player keeps forever): they come SECOND, so the stage 10 boss still gives a skill that does something. Missing ids fall back to AbilityPool / path order.
		ClassOrder = {
			Warrior = { "ShieldWall", "LastStand", "CrushingBlow", "RallyingCry" },
			Cleric = { "GroupHeal", "Resurrection", "Judgment", "DivineShield", "Purify", "GuardianAngel" },
			Mage = { "ArcaneBlast", "ManaShield", "ChainLightning", "Meteor" },
			Ranger = { "RapidFire", "Evasion", "HuntersMark", "ExplosiveArrow" },
			Rogue = { "Shadowstep", "Smokescreen", "Vanish", "Flurry" },
			Summoner = { "Devour", "BoneArmor", "CallTitan", "WraithSwarm" },
		},
		-- [pathId] = weakest first; the first PathAtPick come with the pick. Beastmaster is set by hand: the measure does
		-- not see pet damage (its pet commands read ~0), so Beast Command + Sic 'Em come at the pick (the path's idea)
		-- and the two skills that measured strongest even without pets (Rend, Pack Howl) come last.
		PathOrder = {
			Beastmaster = { "GuardianBeast", "SicEm", "CallOfTheWild", "AlphaCall", "PackTakedown", "FeralBond", "NaturesBond", "Stampede", "Rend", "PackHowl" },
			Berserker = { "BerserkersRage", "Recklessness", "SkullSplitter", "BloodFrenzy", "Bloodthirst", "ExecutionerStrike", "Rampage", "RagingStrike", "Cleave" },
			Guardian = { "Provoke", "HoldTheLine", "UnbreakableVow", "Intervene", "LastBastion", "Bulwark", "ShieldCharge", "Retribution", "ShieldSlam" },
			Priest = { "Rebuke", "HolyWard", "HolyAegis", "CleansingLight", "PrayerOfHealing", "Beacon", "DivineHymn", "Sanctuary", "Mend", "Renewal" },
			Templar = { "RighteousFury", "HammerOfJustice", "SealOfLight", "DivineSmite", "DivineStorm", "CrusaderStrike", "Verdict", "Consecration", "HolyWrath" },
			FrostWeaver = { "ColdSnap", "IceBarrier", "DeepFreeze", "FrostArmor", "FrostNova", "Glacier", "Shatter", "FrozenOrb", "Avalanche", "IceLance", "Frostbolt" },
			Pyromancer = { "Combustion", "Firestorm", "Inferno", "Pyroblast", "PhoenixFire", "FlameWave", "LivingBomb", "Ignite", "Scorch" },
			Sharpshooter = { "CalledShot", "TrickShot", "Quickdraw", "SnipersNest", "Kneecap", "DeadEye", "AimedShot", "Headshot", "Barrage" },
			Duelist = { "EnGarde", "Feint", "Parry", "CoupDeGrace", "Fleche", "Disarm", "Lunge", "Riposte", "BladeDance" },
			Assassin = { "KidneyShot", "ColdBlood", "Assassinate", "Envenom", "Ambush", "Garrote", "Execute", "DeathMark", "ShadowStrike" },
			Necromancer = { "UnholyFrenzy", "DeathGrip", "BoneWall", "CorpseExplosion", "BoneSpear", "Plague", "ArmyOfTheDead", "DeathCoil", "RaiseDead" },
			SpiritCaller = { "SpiritWalk", "AncestralWard", "SpiritLink", "SpiritStorm", "GuardianSpirit", "SpiritBolt", "AncestralCall", "TotemOfVigor", "Hex" },
		},
	},
	-- Retired 2026-12-28 with skill wishes: held SkillWish tickets become PetWish (x1), held skill picks PetWish (x2)
	Retired = { SkillWishToPetWish = 1, SkillPickToPetWish = 2 },
}
