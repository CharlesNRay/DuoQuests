--[[
	Economy (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Economy

	Every progression and spending number in one place. PLACEHOLDERS: the
	pacing goal is that a normal player owns every skill for their class after
	about a week, with slot levels nowhere near max.
]]

return {
	-- Player level --------------------------------------------------------
	-- NumberScale makes every health / attack / defense number this many times bigger (heroes, enemies, gear, bosses) without
	-- changing the balance: defense is scaled with it (see Simulation) and percentages stay percentages.
	NumberScale = 1, -- 100 from 2026-11-25; 10 on 2026-12-09; 1 on 2026-12-12 (owner: millions at stage 112 are too big). Balance-neutral: Warrior/Mage L40 in the same hours and stages at 10 and at 1 (6 seeds each, BALANCE.md "Smaller numbers")
	-- XPNumber does the same for experience (needed to level, earned per fight) so levels fly by in bigger numbers.
	XPNumber = 20,
	MaxLevel = 120,
	-- XP to go from level L to L+1 = XPBase + XPCurve * L ^ XPPower (then times XPNumber). A power curve like most RPGs / idle games:
	-- the first levels fly by, the later ones take far longer.
	XPBase = 30,
	XPCurve = 0.9,
	XPPower = 1.8,
	-- Pace per level band (2026-11-25, owner: L20 ~4 h, L40 ~10 h, L60 ~30-34 h, then much slower so a season lasts):
	-- the XP a level costs is multiplied by Mult, read off these points (straight lines between them, flat past the ends).
	-- (2026-12-03, owner: slow XP from level 30 on) the points from 35 up are 1.8x the old ones (old: 50 2.9, 70 4.4, 90 5.8,
	-- 110 7); levels up to 30 are untouched. Sims with the 12-win loss hold: L40 5-6.9 h -> 6.9-8.3 h.
	-- 2026-12-09 (heroes stay forever, owner: level 120 in 3 months is too fast): from 50 on levels cost far more (old: 70 7.92,
	-- 90 10.44, 110 12.6); target L120 after ~5 months at 2 h a day (BALANCE.md "Long-term numbers").
	LevelPace = { { Level = 10, Mult = 1.7 }, { Level = 30, Mult = 0.75 }, { Level = 35, Mult = 2.32 }, { Level = 50, Mult = 5.22 }, { Level = 70, Mult = 11 }, { Level = 90, Mult = 20 }, { Level = 110, Mult = 30 } },
	-- Low-level heroes are weaker: Health, Attack and Defense from the class are multiplied by Start at level 1, rising in a straight
	-- line to full strength at FullLevel. So the first stages cannot be skipped at a low level; you have to grow into them.
	-- Gear carries progression: each level adds only LevelGrowth of a class's per-level stats, and flat gear stats (attack, health, defense)
	-- are GearPower times bigger, so a hero that never changes gear stalls while a geared one keeps climbing.
	LevelGrowth = 0.25, -- 0.25 since 2026-12-15 (owner: levels alone did too much; was 0.35)
	MinionHealthScale = 0.4, -- a Summoner's minions take this share of their health (more than MinionScale so tanks can hold aggro)
	MinionScale = 0.27, -- a Summoner's minions take this share of their attack (their power rides on the summoner's gear, so it is trimmed to keep pace with the other classes)
	GearPower = 9,
	DefenseScaleExp = 0.5, -- Defense is measured against 1000 x (attacking enemy scale ^ this), not a flat 1000, so it cannot run away late (see Simulation)
	EarlyWeak = { Start = 0.55, FullLevel = 60 },
	-- Past the level cap, XP fills Paragon levels (Season.Paragon, Shared/Paragon). 2026-12-06 (owner: progression past
	-- level 120): no cap (Max nil), every level is a point to spend: PerPoint to one stat; a point left unspent gives
	-- Unspent to Attack, Health and Defense each (the old automatic bonus). A level costs XPFactor x a level-119 level,
	-- XPGrowth more each level (was 3x, +3%, capped at 100).
	-- OpenLevel (owner 2026-12-06): Paragon opens at level 90 with the advanced subclass; from there every XP point
	-- fills the level bar AND the Paragon bar, and past the cap it all goes to Paragon. A level costs XPFactor x the
	-- XP of a level at OpenLevel.
	-- Damage taken floors (owner 2026-12-06: "hopefully there's a cap on damage taken"): permanent sources (gear, runes,
	-- talents, passives, pets, path, Ascension) can take a hero down to DamageTakenMin at most (-40%); with buffs in a
	-- fight (Iron Skin, auras...) the total stops at DamageTakenFightMin (-75%). Before: L117 Duelists reached 0.55.
	StatCaps = { DamageTakenMin = 0.6, DamageTakenFightMin = 0.25 },
	Paragon = { OpenLevel = 90, Max = nil, XPFactor = 1, XPGrowth = 0.01, PerPoint = 0.014, Unspent = 0.004 },

	-- Stage clear rewards (earned at the frontier) --------------------------
	RewardScale = 0.1, -- one dial that scales gold and XP income (shards have their own numbers below)
	-- Gold per clear: Base * Growth^stage + PerStage * stage. It climbs fast on purpose: thousands early, millions later.
	-- Past SlowFrom the growth per stage drops to LateGrowth (2026-11-27, owner OK): with 1.065 all the way, gold grew
	-- ~250x from level 20 to 80 while everything gold buys has a fixed price, so late gold piled up (bot GOLD lines).
	-- 2026-12-09 (heroes stay forever, owner: no insane numbers): past FlatFrom gold grows in a straight line, FlatRate of
	-- the stage-100 value a stage (stage 300 pays 5x stage 100, was 1,000x). Everything gold buys has a near-fixed price.
	GoldCurve = { Base = 60, Growth = 1.065, PerStage = 8, SlowFrom = 40, LateGrowth = 1.035, FlatFrom = 100, FlatRate = 0.02 },
	-- Gold, XP and shards per win are this much bigger since fights last longer (Config/Stages FightLength, 2026-11-25):
	-- fewer fights an hour, the same pace per hour.
	FightPay = 4.3, -- was 1.4; 2026-11-26 fights ~3.5x longer (about 3x fewer an hour)
	XPScale = 1.0, -- multiplies XP only (the level pacing dial): lv10 ~12 min, lv20 ~27 min, lv30 ~1 h
	-- Early game (up to the first boss, stage 10) pays extra XP (levels only, no gold) so the opening is quick; the bonus fades out over the next few stages.
	EarlyGame = { LastFullStage = 10, FadeStages = 8, XP = 4, LevelCost = 1, LastCheapLevel = 9, LevelFade = 6 },
	XPRewardBase = 10,
	XPRewardPerStage = 3,
	PetXPPerClear = 240, -- XP the active pet earns from every won fight
	ShardsPerClear = 1, -- plus one extra per ShardStageStep stages
	ShardStageStep = 10,
	BossShardBonus = 5, -- extra shards for clearing a boss stage

	-- Wishstones: the one currency for the Wishing Tree (pet and skill wishes). Every first (frontier) clear pays
	-- WishstonesFrontier, boss stages add WishstonesBoss, and every WishstonesReplayEvery-th replay pays one.
	WishstonesFrontier = 2,
	WishstonesBoss = 4,
	WishstonesReplayEvery = 4,

	-- Replaying a stage you already cleared pays this fraction, so the
	-- frontier is always the best place to be (no farming old content).
	ReplayFactor = 0.5,

	-- Boss stages (every BossEvery) grant this many free skill picks the FIRST
	-- time the player clears them.
	MilestoneSkillPicks = 0, -- (retired 2026-12-28: stage bosses unlock skills, Shared/SkillUnlocks)

	-- Unlocking skills (Skill Shards) ------------------------------------------
	UnlockCost = { Common = 180, Rare = 360, Epic = 630 },

	-- Levelling a slot (Gold): cost to go from level L to L+1 is SlotCostPerLevel * L
	SlotCostPerLevel = 5400,

	-- Levelling a passive slot (Gold): cost to go from level L to L+1 is
	-- PassiveCostPerLevel * L. Passives are unlocked by reaching stages.
	PassiveCostPerLevel = 6600,
}
