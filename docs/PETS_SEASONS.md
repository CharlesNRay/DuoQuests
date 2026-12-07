# Pets across seasons (2026-12-06)

Owner questions: can a Legendary be maxed in one season, what are the odds, how many could be maxed, should every
season bring new Legendaries, and would a maxed Ember Drake be beaten by next season's pet?

## The rules today

- Max rank 6 = 10 copies of the same pet (1 to own it + `RankCost` 1,1,2,2,3). Each rank adds 40% of the pet's stats,
  so a maxed pet has **3x** the stats of a rank-1 copy (`Config/Pets` RankBonus 0.4).
- Pet banners: `Blaze` (Ember Drake + Moonlynx), `Lights` (Aurora + Stormhorn). Legendary 4% a pull, a Legendary at
  the latest on pull 90 (pity, per season, shared by both banners). A Legendary pull is one of the banner's two.
  That is ~24 pulls per Legendary, so **~49 pulls per copy of one chosen pet**.
- Pets, ranks and copies are Permanent: they carry into every later season.

## Pulls in a season

Sim bot (`balance90.luau` PETSEASON line, Guardian + companions, 28 days, `ONLINEH` = hours played a day). The bot
spends most Wishstones on skills, so "could pull" = tickets + all Wishstones earned / 6:

| Player | Tickets | Wishstones earned | Could pull on pets | Legendaries the bot got |
|---|---|---|---|---|
| 30 min a day | 156 | 605 | ~260 | Aurora r2, Stormhorn r2 |
| 6 h a day | 95 | 2,482 | ~510 | Aurora r4, Stormhorn r3 |
| 24/7 (anti-AFK) | 200 | 5,751 | ~1,160 | Aurora r4 (+1), Stormhorn r2 |

Skill wishes compete for the same Wishstones, so a real player puts maybe half to two thirds of them into pets.

## Odds of maxing (Monte Carlo, 200k runs, one banner)

| Pulls on one banner | That one pet maxed | Either of the two maxed | Both maxed |
|---|---|---|---|
| 200 | 0.7% | 1.4% | ~0% |
| 300 | 9% | 16% | ~0% |
| 400 | 30% | 51% | 8% |
| 500 | 58% | 83% | 31% |
| 600 | 80% | | 62% |
| 800 | 97% | | 94% |

So, for one chosen Legendary in one season:
- 30 min a day (~160-260 pulls): **~1-5%**. Most end at rank 2-3.
- 6 h a day, everything into one banner (~400-500 pulls): **~30-60%** for the pet they want, ~50-80% for one of the two.
- 24/7 (~1,000+ pulls): **both** featured pets of a banner maxed (~95%+), plus a good start on a second banner.

So yes, a heavy player can max Legendaries inside one season, and at most about two (one banner) or three to four
with a 24/7 bot. That is the case for slowing Wishstone income at the top end, or making later ranks cost more
(e.g. RankCost 1,1,2,3,4 = 11 copies), if the owner wants maxing to take two seasons.

## Will a maxed Ember Drake be beaten by next season's pet?

Not by a rank-1 copy: maxed = 3x rank 1, and the house rule is that a maxed Rare beats a rank-1 Epic. A new
Legendary only overtakes once it reaches rank ~4-5 (5-7 copies, ~250-350 pulls), i.e. one to two seasons later.
That is the healthy shape: old investment keeps its worth, new pets are a target, not an instant reset.

**Recommendation (not built):**

1. Each season one new pet banner with **two new featured Legendaries**; the old featured pets move to a
   "Classic" banner (same odds, its own pity) so players can still finish ranks they started.
2. New Legendaries are **sideways, not bigger**: same total power budget (Share ~1.2 at rank 1), new stat mixes or
   mechanics. No power creep, so a maxed Ember Drake stays good, but a new pet can be better *for a class or role*.
3. Optional later: a shard exchange (e.g. 30 Legendary shards = 1 copy of any Classic Legendary) as bad-luck catch-up.

## Draft pets (on the back burner, `Config/PetDrafts.luau`)

Not in any banner, shop or reward. Models are built (`Models.Pet` reads drafts too) and checked from four sides
(`tools/sim/petview/check.py`, 0 loose parts).

| Draft | Idea | Stats | Code needed to ship |
|---|---|---|---|
| Kitsune (three-tailed fox) | one stat, higher than normal | Attack 1.6 | none (normal pet) |
| Cinderwing (phoenix) | three stats | Attack 0.5, Health 0.4, Haste 0.4 | none (normal pet) |
| Packmaster (wolf pup, glowing collar) | class stat | Health 0.5 + PetDamage 0.9 for a Beastmaster, else Attack 0.7 | `Mechanic.ForPaths` in Pets.Collection |
| Glimmerjelly (jellyfish) | buffs the party | Health 0.5 + Haste 0.35 to every hero in the fight | `Mechanic.Party` in StageRunner.NewParty (like Party Spirit) |

Notes: a party pet must not stack (four jellies in a party = one bonus), and its party share is about a third of a
personal stat so a team of four gets ~1.3x the value of a normal pet, not 4x. The skills in the drafts are text only.
