# Balance pass - 2026-11-15

Method: `BalanceTool` auto-player (see `server/Tests/BalanceTool.luau`), seed 42. Options: `Solo`, `Pets`, `Gear`, `Subclass`. Target frontier = `30*(h/2)^0.435`. The auto-player plays near-optimally, so it runs ahead of the target; compare scenarios against each other, not against the target.

Frontier stage reached at 0.25h / 1h / 2h / 6h / 14h:

| Scenario | 0.25h | 1h | 2h | 6h | 14h |
|---|---|---|---|---|---|
| Target | 12 | 22 | 30 | 48 | 70 |
| 2P baseline | 10 | 22 | 30 | 60 | 90 |
| 2P + pets | 10 | 22 | 30 | 60 | 80 |
| 2P + pets + gear | 20 | 30 | 40 | 70 | 100 |
| 2P + pets + gear + subclass | 20 | 40 | 50 | 100 | 180 |
| Solo baseline | 6 | 7 | 10 | 10 | 30 |
| Solo + pets + gear + subclass | 6 | 10 | 10 | 10 | 40 |

## Changes
- **Gear was ~5x too strong** (a stage-10 sword was ~+60% attack; pets+gear party hit stage 68 at 15 min and stage 2198 at 14h). Stat numbers cut ~4x, sell values cut ~2.5x. Now gear is worth roughly +10-30% progress.
- **Pets** are about neutral (gold spent on levels offsets the bonus) - left as is, headroom for stronger pets.
- **Subclasses** were ~3x progress at 14h; mods cut ~40% (e.g. Berserker Attack +45% -> +25%). Stage 30 is now a visible spike (+40-80%) without wrecking the curve.
- **BalanceTool bug fixed**: the gear step looped forever (always swapping), which is why earlier runs timed out.

## Still open
- Solo (no partner) is far behind the target. The starter companion fixes this in play but the sim's Solo mode has no companion; add a companion mode.
- Baseline 2P runs ahead of target from 6h; consider steepening `ScalePower` once real players are measured.
- Gear gating at boss stages (every 10) makes frontier jumpy in the sim.


---

# Pacing and bosses - 2026-11-15 (second pass, supersedes the table above)

Design goals from the owner:
- Level 10 at ~12 min, level 20 about 15 min later (~27 min), level 30 about 30 min after that (~1 h).
- Subclasses unlock at **player level 30** (was stage 30). They are a growth milestone (new skills and mechanics), not a way to blow through content, so enemies **step up right after floor 30** (`Config/Stages.Tiers`: x1.1 from floor 31 and again from 61).
- Regular stages: tough but beatable. **Every 10th floor is a boss** that is a real hurdle and rewards smart skill choices.

## What changed
- `Economy.XPScale` = 14 (XP only). `Stages`: ScalePerStage 0.045, ScalePower 1.35, BossScaleMult 1.1, Tiers as above.
- **Boss mechanics** (new): scheduled attacks on fixed timers with a 1.5s `Telegraph` warning, `Summon` effect (capped by `MaxAllies`), `Enrage` below 50% health. Skills fire in slot order as cooldowns come up, so a Warrior can time a shield before the hit and a Cleric a heal after it.
  - Floor 10 Slime King: splits off 2 slimelets at 5s, 19s, 33s... (area skills help).
  - Floor 20 Goblin Warlord: Crushing Blow (3x attack on one target) at 8s, 19s, 30s... (shield before, heal after).
  - Floor 30 Spore Mother: Spore Call minions at 5s, Spore Burst (whole party) at 10s, 22s... plus enrage.
  - Bosses cycle (40 = Slime King again, stronger).
- Simulator (`BalanceTool`) now reports level milestones and boss attempts. `PacingTests` checks them.

## Simulated results (efficient 2-player auto-player, pets+gear+subclass)
| Milestone | Goal | Simulated |
|---|---|---|
| Level 10 | ~12 min | 7-8 min |
| Level 20 | ~27 min | 20-21 min |
| Level 30 | ~57 min | 47-51 min |
| Boss 10 failed attempts | a few | 2 |
| Boss 20 failed attempts | some | 6-8 |
| Boss 30 failed attempts | some | 7-13 |
| Boss 40 failed attempts | a hurdle | ~40 (too high; see below) |

The auto-player is more efficient than a real player at spending, so it runs ahead of the goals on purpose.

## Caveats
- The auto-player equips the most recently unlocked skills and cannot plan around boss timings or pick area skills on purpose, so it over-penalises mechanic bosses. Real players should do better. **Floor 40 (Slime King again) is a ~40-attempt wall for the bot; check it by hand.**
- Solo play with no partner is still much slower; the starter companion helps in the real game but the simulator has no companion mode yet.
- XP is tied to stage progress, so levels past 30 depend on beating the stage 30-40 bosses.

# Pair balance - 2026-11-16 (supersedes the solo-tuned numbers above)
The game is always played by two fighters: a partner, or the companion a lone player gets (it mirrors the owner's
gear, pet and average skill-slot level). The 2026-11-15/16 tuning had been measured with a hero fighting alone, so in a
pair every class reached level 40 in 1-2 hours at stage ~250 (the older pair tool showed the same: level 30 in ~50 min).

Cause: Defense was measured against a flat 1000 (`damage x 1000 / (1000 + Defense)`). Health and Defense both grow with
gear stage after stage, so toughness grew about stage^2 while enemy attack grew stage^1.35: once a party got ahead it
could never be stopped (runs either stalled ~60 or exploded past 150). Warrior + Cleric pairs (a lone Warrior gets the
Priest companion, a lone Cleric the Guardian one) have the most Defense and ran away first; that was the "Guardian" issue.

Changes:
- `Config/Economy.DefenseScaleExp = 0.5`: the 1000 becomes 1000 x (attacking enemy scale ^ 0.5) (Simulation:DealDamage).
- `Config/Stages.ScalePower` 1.35 -> 1.6: steeper enemy growth.
- New, off: `Config/Stages.HealthScalePower` (enemy health on its own curve). Tried and rejected (it made pairs faster).

Simulated with `tools/sim` (companion unless noted, goal level 40, 2 seeds):
| Check | Result | Target |
|---|---|---|
| All 12 paths | L40 in 8.5-12.3h at stage 40-81; L30 in 4.8-6.6h | L40 in 9-11h at stage 40-90; L30 in 4-10h |
| Real duo (Cleric Priest partner) | L40 in 9.2-13.4h at stage 37-50 | same |
| Levels at stage 10 / 30 | 3-8 / 23-31 | 5-8 / 23-28 |
| Upgrade nothing (lazy) | stalls at stage 19-20 | the stage 20 boss |
| No gear | stalls at 19-28 | ~16 |
| No skills | reaches 34-42 | ~30 |
| No pets | 20-30% slower | ~45% slower |
Sweeps that led here (8 sample builds): steeper curve alone left Warrior/Cleric pairs at stage 130-200; split health
curves made it worse; defense scaling on the old curve was far too easy (L40 in 1-3h); curve 1.6 + defense 0.5 fit.
Open: no-skills and no-pets slow a pair a little less than intended; stage 40 is where most builds sit at level 40.

## Early ease - 2026-11-16
Play-testing showed a fresh pair walled at stage 11 right after the tutorial (level 4, 20 wishes unspent). Two fixes:
the tutorial now ends with "make your wishes" and "watch your battle" steps, and `Config/Stages.EarlyEase =
{ From = 1, To = 40, Mult = 0.8 }` softens enemies (x0.8 at the start, easing back to full strength by stage 40; it started at 11
at first, but stages 2-10 had also got ~20% tougher and a level-2 pair lost stage 8 in the tutorial). No farm hold before
the first boss: a loss there just steps back and the party tries again (new players do not know the Advance button yet).
Simulated (companion, 2 seeds): level 30 unchanged at 5.1-6.1h (the subclass stays a 5-6h goal); level at stage 30 24-27;
L40 9.2-12.3h; a player who upgrades nothing reaches stage 15 by level 15-16 (was 20-22) and still stalls at stage 20-25.
PacingTests' old Warrior+Cleric bot spends no gold and levels no pets; its boss check now only asks that boss 20 is reached.

## Four-hero balance (2026-11-18)

Parties hold up to 4 players and every fight has 4 heroes: members (or their ghosts while offline) plus companions in the
empty seats (`Party.SyncCompanions`, classes the party lacks: Cleric, Warrior, Mage, Ranger, ...). Enemies scale with
`Config/Stages.PartyScale` = 2.2 on top of `Stages.Scale`. `abl.sh ... companion` now fills all three seats.
Results at 2.2 (full mode, companions): L30 4.8-6h, L40 8.6-11.5h at stage 41-62 (target 40-90 in 9-12h); lazy mode reaches
stage 20-23 only after 15h+ (walls at boss 20). Dungeon stages were lowered to match (Crypt 6, Foundry 17, Abyss 27, Spire 38).
Open: Mage lags (stage 40-51 at L40, ~100 losses at boss 20, loses dungeons at the recommended level) while Summoner leads (58-73).
Mage check (2026-11-18): Mage is NOT low on damage. In four-hero stage fights it deals the most damage, and +stats (Attack 19,
speed 0.9) did not move its frontier (40-49) while making it the top boss dps, so that was reverted (only MaxHealth 110 -> 120 kept).
The gap is survival: the Warrior companion (the only tank in a Mage team) dies in every fight (gearless probe, level 30, stage 14),
while a Summoner team also has taunting skeletons. Next lever: tank survival (Warrior/Guardian companion, or tank aggro/defense).
Tank buff (2026-11-18): Warrior MaxHealth 200 -> 260 (+35/level, was 25), Defense 10 -> 14 (+3/level, was 2). Probe
(`tools/sim/runners/partyprobe.luau`): the Warrior now survives every won fight (0/30 deaths, was 30/30). Sims (companion, full):
Mage fr 42-47 at L40 in 9.4-10.2h (boss 20 now 0 losses, dungeons won at the recommended level), Warrior fr 55-61, Summoner 62-86;
L30 4.9-5.3h for all. All inside the targets; Summoner is the high outlier (next: trim MinionHealthScale if it stays ahead).
Summoner trim (2026-11-18): `Economy.MinionHealthScale` 0.5 -> 0.4. Summoner (2 seeds x 2 paths): fr 45-62 at L40 in 8.8-12.4h (was 62-86).

Bosses for four heroes (2026-11-18): `abl.sh` now prints `BOSSDMG` lines (world/season boss damage as a multiple of
`Bosses.DamageScale`; the world tiers are 1/3/6/10/16/20x). Before the change a geared four-hero party dealt 4-7x at L10,
9-13x at L20-30, 15-137x at L40, i.e. most tiers mid-game. `Bosses.DamageScale` base 260 -> 520 halves those (typical mid-game
fight = tier 3-4, the top tier a stretch); guild raid health is built from DamageScale so it doubled too; season boss MaxHealth
30M -> 60M (a guess: it depends on how many players join, tune with live data). L40 still overshoots because DamageScale grows
linearly with frontier while power grows faster.
Late boss scale (2026-11-19): fresh runs (3 classes x 2 paths x 2 seeds, companions, full) at base 520 gave world-boss
damage of L10 1.4-3.2x, L20 2.9-6x, L30 4.6-10.7x (on target) but L40 2.8-34x (median ~14.5, 4/12 reach the 20x top tier).
`Bosses.DamageScale` now also grows 2% per stage past stage 35 (x1.32 at 51, x2.1 at 92): L40 median ~8.5x (tier 3-4,
1/12 reach the top tier), L30 almost unchanged. Guild raid health follows DamageScale, so it grows the same way late.

Class roster check (2026-11-19, companion, full, 2 paths x 2 seeds, frontier at L40 / hours):
| Class | frontier at L40 | hours | note |
|---|---|---|---|
| Mage | 45-52 (median ~50) | 8.9-12.0 | tightest spread, mid-pack: no change needed |
| Warrior | 40-92 (~51) | 7.8-11.8 | Guardian seed 1 ran away to 92 |
| Summoner | 57-81 (~61) | 8.8-10.5 | highest |
| Ranger | 40-64 (~54) | 8.8-11.1 | |
| Rogue | 40-62 (~51) | 8.6-11.6 | |
| Cleric | 39-45 (~40) | 10.6-11.7 | lowest: Templar 39 sits at the bottom of the 40-90 target |

Cleric buff (2026-11-19). Cause found with a loadout dump: the bot's Cleric wears sensible skills (Judgment, Radiant Burst,
Heal, Blessing). The gap is structural. A lone player's skill upgrades go into their own hero. A Mage owner turns them into damage, but a
Cleric owner turns them into healing that a party that never dies does not need, while its companion damage dealers stay on
starter skills. Raw Attack barely helps (14/2.5 -> 16/2.9 gave +3 stages; 18/3.2 no more). Changes kept:
- Cleric Attack 14 -> 16, growth 2.5 -> 2.9.
- Purify reworked: still cleanses and heals, now also applies `Consecrated` to every enemy (takes x1.15 damage, deals x0.9,
  Strength +0.04/level, 7 s), no longer waits for a debuff, cooldown 18 -> 14 (min 8).
- Blessing (party Attack buff) x1.2 -> x1.25 and Strength per level 0.03 -> 0.05, so a high-level Blessing is the healer's damage.
Result (2 paths x 2 seeds): fr 39-48 at L40 (median ~45, was ~40) in 9.3-11.6h. The stage 40 boss is reached at 365-486 min (was 470-600).
Mage check after the Blessing change: fr 51-52 (companion Clerics' Blessing is low level, so other teams gain little).

## Skill rework: combos, team aura, support skills that add damage (2026-11-19)
Ideas borrowed from idle RPGs like Ulala (combo skill sets, a full-team aura, support classes that add damage by
weakening enemies); names and numbers are ours.
- Combos (`Consume` on a Damage effect, layer statuses with `Combo = true`, up to 5 layers, 10 s): builders add a layer of the
  class mark, the finisher deals +X% per layer and removes them. Mage Fireball/Lightning Bolt -> Arcane Charge -> Arcane Blast
  (+30%); Ranger Power Shot/Piercing Arrow -> Tracked -> Explosive Arrow (+25%); Rogue Backstab/Poison Blade -> Opened ->
  Eviscerate (+30%); Warrior Shield Bash/Whirlwind -> Sundered -> Crushing Blow (+25%); Cleric Smite/Radiant Burst -> Judged ->
  Judgment (+30%); Summoner Haunt -> Soul Rot -> Soul Leech (+20%; Haunt gave 2 layers at first, Summoner ran ahead).
- Team aura (`Config/TeamAura`): 1 tank + 1 healer + 2 damage heroes in a fight = x1.06 health, attack and defense for all.
- Support skills: Taunt also Exposes every enemy (x1.1 damage taken, +3%/level); Last Stand adds Frenzied; Rallied also
  gives x1.1 Attack; Guardian Angel casts on cooldown (20 s) and Emboldens the party; plus the Cleric changes above.
- Everything together made L40 come in 4.9-9.9h at frontier 45-117, so `Config/Stages.PartyScale` 2.2 -> 2.6.
Result (companion, full, 2 paths x 2 seeds):
| Class | frontier at L40 | hours to L40 | L30 |
|---|---|---|---|
| Mage | 41-45 | 9.0-10.5 | 4.9-5.5h |
| Warrior | 42-56 | 9.0-10.4 | 4.9-5.5h |
| Summoner | 44-62 | 8.6-11.6 | 4.9-6.1h |
| Ranger | 41-48 | 9.1-10.8 | 4.9-5.3h |
| Rogue | 48-61 | 7.9-9.6 | 4.6-5.3h |
| Cleric | 42-45 | 10.0-11.1 | 5.0-5.7h |
Caveat: the bot equips skills by level, so it does not plan combos (it may wear a finisher without its builders). Real
players who build a combo should do better. Not checked after the change: lazy/nogear walls, dungeons, boss tiers.
Follow-up checks after the rework (2026-11-19):
- Dungeons: the Spire (stage 38, recommended L40) failed for most L40 parties (frontier 41-46), the Abyss was mixed, so
  Abyss Stage 27 -> 25 and Spire 38 -> 35. Now won 5/5 at the recommended level unless the party is behind (Spire fails at fr <= 41).
- Boss tiers: damage went up with combos and the aura (L40 median ~12x), so `Bosses.DamageScale` base 520 -> 600 and the
  late growth past stage 35 0.02 -> 0.03 per stage. Now L10 ~2.3x, L20 ~5x, L30 ~7.5x, L40 ~10x (tier 4; top tier 20x a stretch).
- Lazy (upgrades nothing): stage 20-25 after 16-17h, ~1000 losses at boss 20 (walls there). No gear: stage 23-30 at L40 in 11-13h.
Combo bot (2026-11-19): `balance90.luau` now wears an owned finisher with its owned builders (builders first, then the
finisher, then the best remaining skill); cfg entry 7 = false brings back the level-only bot. Results (2 paths x 2 seeds):
Mage fr 40-65 (8.1-10.8h), Warrior 39-56 (9.0-10.2h), Summoner 40-54 (8.9-11.3h), Ranger 43-52 (9.2-10.1h), Rogue 40-54
(8.9-10.8h), Cleric 37-53 (10.2-11.2h); L30 4.4-6.0h. Same pace as the level-only bot, classes closer together
(medians ~45-52), so no retune.

## Pets in the sim (2026-11-19)
`balance90.luau` now also spends wish tickets (tutorial, bosses, eggs; it ignored them before), wears the best pet gear in
every open slot and sells spare pieces, feeds all pet food to the active pet, and spends up to a fifth of its gold at the
Pet Store (eggs 3/day, gear crates once a slot is open). Pet levels from fights and boss pet gear drops were already in.
Each run prints a `PET` line (pet level, worn gear). Results (companion, full, 2 paths x 2 seeds):
L40 in 8.0-10.8h (median ~9.1h, was ~10h without the pet habits), frontier 40-66, L30 4.6-5.8h; by L40 the pet wears 3-4
pieces, mostly Epic with some Legendary. No pets (nopet, Mage and Warrior): L40 in 12.6-14.4h at frontier 34-45, so pets
are clearly worth it. No retune (inside 9-12h at the fast edge; PartyScale 2.6 -> 2.7 if it should be slower).
Finding: pet food piles up (10-95 left at L40) because a pet cannot level past its owner; food is only useful while the pet
lags behind (e.g. a new pet). Fixed 2026-11-22: food fed to a capped pet fills a bar that pays 1 pet shard of its rarity per 16,000 XP (`Config/Pets.FoodOverflow`, `Pets.OverflowFood`).

## Replay Wishstone income (checked 2026-11-22, no change)
`STONES30` lines (Mage, companion, full): 321-332 Wishstones earned by L30 (~5h, ~1950 fights, frontier 36-40).
First clears pay ~76 (2 each) and the stage 10/20/30 bosses ~12 more; the rest, ~240 (~75%), comes from replays
(1 per `Economy.WishstonesReplayEvery` = 4 replay wins). That is one wish (3-8 stones) every ~4 minutes of play.
Kept as is: replaying is the idle loop, and every balance target above was tuned with this income included. To make wishes
scarcer, raise WishstonesReplayEvery (5 = -20% of the total) and re-run abl.sh (skills and pets would slow down).


## Roster check and Berserker buff (2026-11-22)
Fresh roster (companion, full, 2 paths x 2 seeds, frontier at L40): Mage 48-61, Cleric 45-51, Ranger 45-53, Rogue 45-61,
Summoner 58-66 (highest, inside the 40-90 target, left alone), Warrior Guardian 61-69 but **Berserker 37-40** (only path
below target). Cause: the Warrior is still the party's tank, and the Berserker mods took -24% health and -31% damage dealt
on top of its attack bonus, so the front line fell and the extra attack did not make up for it.
Change: Berserker DamageDealt -0.313 -> -0.15, MaxHealth -0.240 -> -0.12.
Result (3 seeds): fr 42-61 (median 57) at L40 in 8.3-10.3h, L30 in 4.6-5.5h: mid-pack.

## Runes (2026-11-22)
Per-piece values are small (Config/Runes) because 8 worn pieces stack. The bot buys rune pouches with up to 10% of its gold
and carves its best rune onto worn pieces with none or a lower tier (`runeCare`; prints a `RUNES` line).
Roster with runes (companion, full, 2 paths x 2 seeds, frontier at L40): Mage 51-68, Cleric 42-61, Ranger 40-55, Rogue 40-57,
Summoner 55-62, Warrior Berserker 40-49 / Guardian 56-79 - inside the noise of the run without runes, all in the 40-90 target.
At L40 the bot wears only 1-3 runes: they are lost whenever a piece is replaced (gear changes often while levelling) and drops
are a boss per 10 stages + 3% of frontier wins + dungeons + pouches. Runes are a mild boost now; the dials if they should matter
more: drop rate, pouch price, or letting a rune move to the piece that replaces it.
Rune moves with the slot (2026-11-22): equipping a replacement (Equip or Equip best) moves the old piece's rune onto the new
one unless the new piece already has an equal or better rune. Now the bot wears 3-8 runes at L40 (was 1-3). Roster
(companion, full, 2 paths x 2 seeds, frontier at L40 / hours): Mage 51-67, Cleric 42-61, Ranger 50-81, Rogue 42-61,
Summoner 45-68, Warrior Berserker 65-66 (6.4-7.6h) / Guardian 48-63. All inside the 40-90 target. Watch Berserker: both
seeds were fast (L40 in 6.4-7.6h vs 8.3-10.3h before runes); run SEEDS=3+ before trimming it.

## Gear bad-luck protection and what really spreads the roster (2026-11-22)
- `Config/Gear.Pity` (catch-up only): after 10 won fights (replays count) with no gear upgrade, if the weakest worn
  piece is below 85% of a "par" item (best cleared stage, that stage's most common rarity, roll 1), the next win drops
  that par item for that slot ("lucky find" in the fight toast; never auto-sold). Gear at par never triggers it.
- A first version always gave an upgrade (and stepped rarity up to beat strong gear): every class got far stronger
  (mean stage at L40 55 -> 81, L40 in ~6h instead of ~9h, one run reached stage 180). Dropped.
- The catch-up version leaves the roster where it was (3 seeds: mean stage 53, range 39-88, L40 in 9.5h).
- Lesson: gear score and stage line up (corr 0.85) because items drop at the stage you reach, not because gear luck
  drives the stage. The spread comes from boss walls: a run that has not beaten the stage 40 boss when it reaches L40
  sits at 40 (all six 40-ish runs), one that broke it climbs to 55-88. Class still matters: Mage 66, Summoner 58,
  Warrior 52, Ranger 51, Cleric 47, Rogue 45 (3 seeds each, 2 paths).

## Stage 40 boss wall: Dire Wolf trimmed (2026-11-22)
Losses per boss over 84 runs (before): 10: 1, 20: 21, 30: 2, **40: 65** (8 runs never beat it by L40), 50: 9, 60: 0.
The stage curve itself is smooth there (x1.05 per stage); the wall was the Dire Wolf: the fastest base attack of any
boss (1.0/s) plus Howl putting Enraged (x1.5 attack, x1.25 speed) on it ~37% of the time even at full health.
Changes: Dire Wolf Attack 12 -> 10.5, AttackSpeed 1.0 -> 0.85; Howl cooldown 16 -> 22 s, 5 s instead of 6 (Snow Wolf
uses Howl too). Feral Pounce is shared with Wolf/Boar/Magma Hound, so it was left alone.
Roster (6 classes x 2 paths x 3 seeds, companion, full), before -> after:
| | before | after |
|---|---|---|
| time stuck at the stage 40 boss | avg 1.34 h, 18/35 runs over 1 h | avg 0.47 h, 5/36 over 1 h |
| boss 40 beaten first try | 8 | 18 |
| stage at L40 | 53 (sd 11.5, 39-88) | 54 (sd 7.3, 40-68) |
| hours to L40 | 9.5 | 9.3 |
Still slow at it: Rangers (4 of the 7 runs with 50+ losses). Boss 20 (Goblin Warlord, also Stagger) averages ~25 losses: the
intended "doing nothing walls at stage 20" check. Class means now: Mage 62, Summoner 57, Warrior 57, Cleric 50, Rogue 50, Ranger 48.

## Ranger/Cleric buff, two hidden combo finishers, finisher priority (2026-11-22)
Bugs found while buffing:
- **Duplicate ability keys.** The Templar's "Judgment" and the bosses' "CrushingBlow" reused the keys of the Cleric and
  Warrior combo finishers in Config/Abilities, so the later entries silently replaced them: neither class has ever had its
  finisher (Judged/Sundered layers were never used up). Renamed to `Verdict` (Templar) and `BossCrush` (enemy, still shown
  as "Crushing Blow"). `SkillIdTests` now checks every combo mark has a finisher and no class pool holds an enemy skill.
  Side effect: a Warrior's Common skills are now just its 4 starters (Meadow skill wishes give copies).
- **Finishers almost never fired.** One cast per ~1.6 s (cast time + AfterCastDelay) in slot order, and a fast builder in an
  earlier slot (Smite, cd 1.5-3) was ready every cycle. `Simulation.FINISHER_MIN_LAYERS` (2): a ready finisher now goes first
  once an enemy carries that many layers of its mark.
Balance changes: Sharpshooter and Beastmaster DamageDealt -0.60 -> -0.50; Templar -0.45 -> -0.30; Priest -0.18 -> -0.12.
Bot changes (balance90): keeps Heal + Blessing (Cleric) and Taunt (Warrior) before the combo; logs `LOADOUT` lines.
Why Clerics lagged: in every other squad the companion Cleric wears Blessing (+25% party attack); a player Cleric who equips
by level drops it. Forced kits, 6 seeds: Heal/Blessing/RadiantBurst/Smite -> stage 62 at L40 (8.6 h); Heal/RadiantBurst/
Smite/Judgment -> 46 (10.6 h). A Judgment that also blessed the party did not help (its level trails the starter Blessing).
Roster at L40 (3 seeds; Cleric 6 seeds), before -> after: Cleric 50.5 -> 53.2, Ranger 47.5 -> 56.0, Rogue 49.8 -> 56.7,
Mage 62.2 -> 66.3, Summoner 57.2 -> 60.5, Warrior 56.7 -> 51.5 (now wears Taunt + Crushing Blow); hours to L40 ~9.1.
Open: Judgment is still a weaker 4th skill than Smite or Radiant Burst for a Blessing Cleric; real players may also drop
Blessing (a UI hint, or making Blessing harder to drop, would help); Warrior is now the lowest damage-side squad.

## Warrior: keep Iron Skin; Berserker halving actually applied (2026-11-23)
Forced Warrior kits (6 seeds x 2 paths, companion, full, stage at L40): Taunt/ShieldBash/Whirlwind/CrushingBlow 50.8;
no Taunt (ShieldBash/Whirlwind/CrushingBlow/IronSkin) 50.2; starter kit Taunt/IronSkin/ShieldBash/Whirlwind 56.7;
Taunt/IronSkin/ShieldBash/CrushingBlow 55.8. Iron Skin (a starter, so high level) is what the squad needs; the restored
Crushing Blow is fine as the 4th skill but not instead of Iron Skin. A self shield on Crushing Blow (20% max health) only
gave +1.4 and was dropped. The bot now keeps Taunt + Iron Skin (like Heal + Blessing for Clerics).
The 2026-11-22 "Berserker penalties halved" commit only changed this file: Config/Subclasses still had -0.313 damage and
-0.24 health. Now -0.15 / -0.12. Real bot, 6 seeds: Warrior 58.2 and 53.8 in two runs (Guardian 65/58, Berserker 51/49);
was 51.5. Path means swing ~±4 at 6 seeds. Berserker stays ~10 stages behind Guardian in every kit: still open.

## Berserker: lifesteal instead of a damage penalty; Guardian loses its damage bonus (2026-11-23)
Both Warrior paths wear the same skills in the sim (Taunt, Iron Skin + two starters; path skills start low), so only the
path mods differ, and the Guardian's (+15% attack, +14.2% damage dealt) out-damaged the Berserker's (+25% attack, -15%
damage dealt) on top of all its tankiness. The Warrior is the squad's tank on either path, so Berserker damage barely
moved the squad: no damage penalty +4, Blood Frenzy kits 55-57 (6 seeds, noise ±4). What helped is sustain.
Changes: Berserker DamageDealt -0.15 -> 0, new Lifesteal +0.25 (15% gave 55 at 12 seeds); Guardian DamageDealt +0.142 -> 0.
12 seeds, stage at L40: Berserker ~50 -> 59.8 (40-92), Guardian 64.8 -> 62.2 (47-94), ~8.8 h. Gap ~10 -> ~2.

## Talents (2026-11-23)
Level-up talent points (`Config/Talents`, 1 per level, 39 at L40, 8 talents x 10 ranks, the bot auto-spends by role).
`abl.sh ... 40 full <Class> companion`, 2 seeds x 2 paths each (12 runs per side):

| | no talents | talents |
|---|---|---|
| all | stage 60.8 at L40, 8.4 h | stage 67.6, 8.3 h |
| Warrior | 55.8 | 73.2 |
| Mage | 62.5 | 68.0 |
| Cleric | 64.2 | 61.5 -> 68.0 after the healer build led with Might (Mending first did not push stages) |

About +7 stages at L40, inside the 40-90 target; L40 time unchanged (~8 h). Warrior gains most (Vitality/Bulwark keep the
tank up, which carries the party). `abl.sh` mode `notalent` turns talents off for comparison.

## Judgment at equal rank (2026-11-24)
`tools/sim/runners/judgeprobe.luau`: the same 4-hero gearless L35 party, Cleric kit Heal/Blessing/Smite/Judgment vs
Heal/Blessing/RadiantBurst/Smite, every skill at rank 1, 30 seeds. Cleric damage per fight, Judgment vs Radiant:
stage 14 6210 vs 4907, stage 17 6277 vs 6162, stage 20 (boss, lost) 8781 vs 6715; wins equal. So Judgment is not weak in
itself: it trails in real play because it is Epic and ranks up slower than the Common/Rare starters (and Smite feeds it).
No stat change. If players still skip it, the lever is its rank (copies from wishes), not its numbers.

## Late game runaway (2026-11-25)
Runs to L75-100 (never tried before: the bot used to stop at L40) found that past stage ~80 the party ran away: stage
80 -> 266 in two game hours (L43 -> L62). The enemy curve `1 + 0.045 x (stage-1)^1.6` flattens in relative terms (stage
150 is only ~1% harder than 149) while every new stage drops gear that is a bit better (flat stats grow linearly with
the stage, and percent stats multiply together: crit chance, crit damage, attack speed, damage dealt). Any power spike
then turned into dozens of free stages.
- `Config/Gear.PercentSoft { From = 60, Exp = 0.3 }`: percent stats on gear count the item as stage
  `60 x (S/60)^0.3` past stage 60 (a Legendary +10 ring at stage 200: 0.66 crit chance before, 0.28 now).
- `Config/Stages.LateGrowth { From = 80, Rate = 0.008 }`: each stage past 80 is 0.8% harder on top (compounding).
  Tried From 60 with Rate 0.006 / 0.009 / 0.015 / 0.025 / 0.035 (all walled stage ~95 for 20+ levels; 1.5%+ walls
  everything at ~90) and From 80 / 0.008 (kept). Without it (only PercentSoft) runs still jumped 102 -> 172 by L58.
- Stage 100 used to be a long wall: rarity stops improving at stage 100 (Gear.Drop anchors end there), so past it only
  levels and upgrades push.

## Fight length (2026-11-25)
`Simulation` metrics (balance tools, `setup.Metrics`) showed fights at the frontier lasted 3-5 s at L50+ and the tested
hero died in nearly every one; healing done was ~0 from L50 on (a Cleric's Heal never fired), so roles only mattered
through burst. `Config/Stages.FightLength { Health = 2.4, Attack = 0.7 }`: stage monsters (and dungeon waves, and
monster adds) get 2.4x health and 0.7x attack. Frontier fights now last ~6-12 s.
- 1.8 / 0.55 kept the same "who wins" maths but made heroes far stronger (L40 frontier 65-91): longer fights let heals,
  shields and cooldown skills work. 2.4 / 0.7 puts L40 back at ~50-65 (Warrior Berserker high, see below).
- Fewer fights an hour: `Config/Economy.FightPay = 1.4` (gold, XP and shards per win) keeps the per-hour pace.
- Tested: 2.6 / 0.85 (L40 ~41-55, too hard) and 3.0 / 0.95 (L40 ~38-48, 15-23 h to L45).
- Late fights got short again (L50+ frontier fights 4-7 s): `LateGrowth.AttackShare = 0.5` gives attack half of the
  late growth and health the rest (health x attack still grows (1+Rate)^2 a stage).

## Zone 10 (2026-11-25)
Half the paths sat at stage 91-100 for 20-30 levels (Pyromancer 91-94 from L60 to L90). Zone 10's monsters hit ~40%
harder than zone 9's at the same scale (Sky Harpy 9 attack x 1.2 speed with a bleeding Swoop every 7 s, Storm Sprite
1.1 speed with an all-heroes Thunderclap). Sky Harpy Attack 9 -> 8, AttackSpeed 1.2 -> 1.05; Storm Sprite AttackSpeed
1.1 -> 1.0.
- Zone 11 copies of those monsters (Thunder Hawk, Volt Wisp) softened the same way: Mage and Summoner paths sat at
  stage ~100 from L60 to L100.
- `Stages.DefenseScale`: hero Defense is measured against the monster scale with ALL of the late growth (`Scale` only
  carries AttackShare of it). Measured against `Scale`, a Guardian ran from stage 110 to 167 in ten levels.

## Class report (2026-11-25)
Bot METRIC lines (every 10 levels, 12 fights at the best cleared stage with Simulation metrics) and
`tools/sim/classreport.py` build the class report (stage, hours, damage, pet share, buff/debuff damage, healing,
shields, mitigation per path). Roster to L100, 3 seeds per path, companion party, talents on:
| path | L100 stage before tweaks | after |
|---|---|---|
| Berserker | 171 | 151 (Lifesteal 0.25 -> 0.15) |
| Guardian | 159 | 131 (Defense +0.3 -> +0.2) |
| Priest | 140 | |
| Necromancer | 130 | |
| Beastmaster, Duelist | 127 | |
| Templar | 126 | |
| FrostWeaver | 121 | |
| SpiritCaller | 118 | |
| Pyromancer | 117 | |
| Sharpshooter | 111 | 118 (DamageDealt -0.5 -> -0.4) |
| Assassin | 109 | 119 (DamageDealt -0.6 -> -0.45) |
L40 (2 seeds): every path 44-65 (mean ~53) in 9-13 h. L100 in ~37-45 game hours of active play.
Supports carry their party late: at L90 a Priest's Blessing added ~412K/s of party damage on top of its own 92K, and
Taunt's Exposed made Warriors worth 74-171K/s more party damage. Pets do 20-60% of a hero's damage.

## Talents doubled (2026-11-25)
3 seeds per path at L60, talents on vs off: Berserker 100/95, Priest 101/99, Pyromancer 80/84, Beastmaster 89/72,
Duelist 96/94, Necromancer 95/94 (about +4 stages for 59 points). Per-rank values about doubled (Might 0.015 -> 0.03,
Vitality/Bulwark 0.02 -> 0.035, Precision 0.005 -> 0.008, Ferocity 0.03 -> 0.05, Swiftness 0.01 -> 0.018, Focus
0.008 -> 0.012, Mending 0.025 -> 0.04, Onslaught 0.015 -> 0.025, Fortitude -0.012 -> -0.02, Party Spirit 0.005 ->
0.008). Now at L60: Berserker 126, Priest 101, Pyromancer 97, Beastmaster 100, Duelist 95, Necromancer 98 (+13 on
average; the stage ~100 wall caps several). L40 roster unchanged (40-61, 2 seeds).

## Final roster (2026-11-25, talents doubled)
3 seeds per path to L100 (companion party): Pyromancer 141, Beastmaster 138, Priest 137, Templar 134, FrostWeaver 126,
Necromancer 123, Assassin 120, Sharpshooter 117, SpiritCaller 117, Duelist 116; Warriors still lead: Berserker 170,
Guardian 156 (after Bulwark 0.035 -> 0.025, Berserker Attack +0.25 -> +0.2, Warrior growth MaxHealth 35 -> 30 and
Defense 3 -> 2.5; before those 172 / 165). L40: every path ~46-62. L100 in 31-45 game hours.
Why Warriors lead with a companion party: the player's own hero gets all the gear, pets and talents; when it is the
tank the party holds, when the tank is the (ungeared) companion it falls first. A real party of four geared players
does not have that gap, so Warriors were not cut further. Watch it in playtests.

## Boss walls (2026-11-25, slow pacing)
Time from reaching stage N-1 to beating boss N (14 runs to L90-100): boss 70 avg 5.7 h (max 39 h, ~570 losses), boss 90
avg 27.6 h (max 93 h, ~1,860 losses, 2 runs never beat it); others under 2 h. Both are 12-attack bosses (Inferno Lord,
Goblin Warlord) with Stagger and Enrage; with longer fights the enraged second half wiped parties.
Enraged Attack x1.5 -> x1.3 and AttackSpeed x1.25 -> x1.15 (every boss); Goblin Warlord and Inferno Lord Attack 12 -> 11;
Crushing Blow (Goblin Warlord) 3x -> 2.5x.

## Slow progression and the upgrade loop (2026-11-25, owner request)
Owner's loop: log in, upgrade (gear, levels, talents, skills, wishes), push a few stages, wait for more upgrades. Not
big pushes. The bot prints `LOOP` lines per level band: stages cleared, the most new stages in any game hour, and
the longest wait between two new stages.
- Leveling: `Economy.LevelPace` multiplies a level's XP cost by band (1.7 around L10, 0.75 around L30, 2.9 at L50,
  4.4 at L70, 5.8 at L90, 7 at L110).
- Stages: `LateGrowth.Bands` 1.8% a stage from stage 25, 0.5% from stage 70 (1% left L60-90 runs ~6 stages in
  120 h); the old x1.1 step at stage 61 removed (on top of the growth it was a 20-50 h wall).
- Roster (one run per path, before the boss fix): L20 3-4 h, L40 13-16 h (stage 40-51), L60 42-57 h (55-84),
  L80 97-138 h, L100 188-278 h (stage 70-97, Berserker 141). Hours are active play with fights back to back; away
  earnings make real players faster.
- `NumberScale` 10 -> 100 (owner: bigger numbers); balance-neutral (defense and bosses scale with it).

## Roles (2026-11-26, owner rule)
Each path is judged by its role first; its other parts must never beat its primary role.
- Tanks (Guardian; Berserker = a tank that sustains by hitting; Duelist = the tanky Rogue) take the hits and survive.
- Healers (Priest; Spirit Caller = the Summoner's healer path) heal the most. A healer class's damage path (Templar) is a
  damage dealer first: heals grow with attack, so the Templar has HealingDealt -0.5 (it out-healed the Priest before).
- Damage paths deal the most damage, both single target and area (no "AoE dps" vs "single dps" split).
Check: `py -3 tools/sim/roles.py <prefix>` (share of party damage / healing / damage taken per level band). A share is
only meaningful with another healer in the party: the companions often have none, so for healer vs damage path use a
controlled fight (same party, same stage). Controlled check 2026-11-26: Priest heals 2-2.5x the Templar, the Templar deals ~2x the Priest.
Changes: Priest healing +45%, less damage; Templar healing -50%, damage penalty -0.12; Spirit Caller healing +100%;
Duelist and Swordsaint tankier instead of more damage; Warlord's damage bonus -> health; small Berserker/Guardian trims.

## Skills: one job each, and a second purpose (2026-11-26, owner rule)
Skills are measured in their own category (`tools/sim/runners/skillrank.luau`: each skill alone in the loadout, per second
of fight): Single (damage on a boss), AoE (damage on a pack), Heal, Shield (soaked), Buff/Debuff (what its statuses added or
kept off), Summon (its minions' damage). Within a class and category the best skill may do just that; every other one has a
second purpose (stun, execute, combo layer, self-heal, debuff, cleanse...). `skillaudit.luau` lists purposes and flags PURE.
- New mechanic: Damage `Execute = { Below, Mult }` (Executioner Strike, Execute).
- Stacking damage-over-time commons (Fireball, Ignite, Power Shot, Backstab, Fan of Knives, Meteor) lead their categories
  by far in long fights; the Epic/Legendary damage skills of Mage, Ranger and Rogue were 25-45% of them and were raised
  x1.35-1.6 (now 45-90%, each with a purpose the top one lacks).
- Not measured well by the probe: attack-speed buffs (Hasted) and conditional skills (cast only when hurt).

## Longer fights (2026-11-26, owner: 3-4x longer so skills cycle)
`Config/Stages.FightLength` Health 8.4 (was 2.4), Attack 0.45 (was 0.7); time limits 200 s / 300 s boss (were 60/90);
`Economy.FightPay` 4.3 (was 1.4: ~3x fewer fights an hour). Regular fights 7-13 s -> 25-60 s. Attack 0.3 was tried first:
long fights favour heals and shields, L60 stages jumped to 81-115. At 0.45 (8 paths, 1 seed): L30 4.2-4.7 h, L60 32-48 h,
stage at L60 52-87 (before: 38-65 h, 55-85). Boss 20 first beaten after 1-2.3 h (unchanged).

## Long-fight class passes (2026-11-26, overnight)
12 paths x 2 seeds to L100 per pass (`abl.sh <tag> 100 full <Path> companion`). Stage at L100, first -> latest pass:
tanks led by far (Berserker 177, Guardian 146) and fragile damage dealers trailed (Assassin 81, Pyromancer 84, Beastmaster 77).
Changes: Berserker attack +8% (owner), lifesteal 0.07, health -0.16; Guardian defense +12% (owner), health +0.07, damage
taken -0.05; damage paths' health penalties softened (long fights punish fragility: Pyromancer -0.10, Sharpshooter/Assassin
-0.15, Beastmaster -0.15); Assassin damage penalty 0; Pyromancer -0.16; Beastmaster pets: PetDamage 2.0, PetBoost 1.25 / +8
skill levels (owner: pets much stronger). Latest: most paths 86-116; Berserker swings 112-200 between passes (seed luck).
Caveat: in companion mode the tested hero's own upgrades decide how far the whole party survives, which favours tanks;
roles (roles.py) hold: damage paths 44-69% of party damage, tanks take 59-86% of hits, healers heal most.
Partner check (2026-11-26): with a second auto-played hero (`abl.sh tag 100 full <Path> <Class> <Path>`) the cross-role gap
goes away: Sharpshooter+Guardian 144-180 = Guardian+Sharpshooter 151-156, Priest+Guardian 151-171. Companion-mode gaps
between roles come from the weak companions (a damage dealer has no real tank beside it). Compare classes with partners
from now on: Warrior paths with a Ranger Sharpshooter, everything else with a Warrior Guardian.

## Pet pass (2026-11-26)
`tools/sim/runners/petrank.luau` (each pet at level 60 / rank 1 on one hero, party score near where it starts losing, vs no pet;
edit CLASS for a Warrior run). Mage: Common +9-23%, Rare +16-29%, Epic +16-60%, Legendary +30-109%. Fixed the outliers:
Crownling (season prize) +109% -> +86% (Power 1.3 kept: season prizes must out-stat every wishable pet; Royal Decree damage 3.4x, party shield halved: damage + party shield
together was the outlier), Spiritling Power 1.6 (was 2.0), Oathgriffin 1.6 / Aurora 1.25 / Wardenowl 1.2 (were below their
rarity). Defensive pets rank higher on a Warrior (Bannerhound, Thornback +25-29%), as they should.

## Partner checks, converged (2026-11-26)
3 seeds per path, levelled partner (Warrior paths: Ranger Sharpshooter; others: Warrior Guardian), stage at L100 over the
last passes: every path lands in ~120-185, most 140-175, and the same path moves +-20-35 stages between identical passes
(Assassin 154 -> 118 with no change), so differences inside that band are noise. Stop tuning classes from these numbers;
re-check only after a real change. Roles hold (roles.py): damage paths 42-67% of party damage, tanks take 54-70% of hits,
Priest/Templar 76-90% of healing. Boss waits average 0-5 h; boss 90/100 still trap the odd run for ~60 h (1 in 36).
Duelist fix that mattered: its own skills (Riposte 2.8x, Blade Dance 3.8x, Parry taunts), not more stats (105-108 -> 120-147).

## Boss traps (2026-11-26)
Problem: 1 run in 36 sat at boss 90 (Goblin Warlord) or 100 (Spore Mother) for 50-60 h, mostly healer pairs at 100 and
Guardian pairs at 90; 130/140/180 trapped some runs for 15-30 h. The bot now prints `BOSSWHY` lines (boss stages 60+:
lost fights split into timeout / wipe, boss health left, seconds, heroes alive). Every lost boss fight was a WIPE 30-60 s
in with the boss at 20-40% (its enraged half), shorter than a normal frontier fight: bosses hit too hard for their health.

Change: `Config/Stages.BossFightLength = { Health = 1.3, Attack = 0.8 }` on stage bosses only (dungeon, world and season
bosses unchanged; a boss's summons inherit its attack factor). About the same damage race, more time for heals and shields.

| 12 paths x 3 seeds, L100 | before (X2) | after (Z1) |
|---|---|---|
| mean frontier | 151 | 151 |
| boss 90 wait avg / max | 3.4 h / 59.7 h | 0.2 h / 2.5 h |
| boss 100 wait avg / max | 3.5 h / 59.2 h | 0.2 h / 2.2 h |
| worst wait at any boss | 59.7 h | 4.5 h (boss 110) |
| boss first-clear fight (60+) | 66 s | 87 s |

Frontiers after: Berserker 188, Templar 167, Beastmaster 165, FrostWeaver 165, Necromancer 160, Guardian 157, Priest 148,
SpiritCaller 144, Sharpshooter 141, Duelist 132, Pyromancer 130, Assassin 118 (within the +-20-35 noise of earlier runs).
The progress time moved from boss walls into the normal stages; bosses still stop a party briefly (avg 0-0.5 h).

## Skills and pets pass (2026-11-26, after the boss fix)
Skills (`runners/skillrank.luau`): every skill had its second purpose; the gap was rarity. Legendary damage skills sat at
51-69% of the best skill of their class + category (often a Common), raised to 75-84% (their second job on top):
Cataclysm 4.76 -> 5.85, Absolute Zero 4.2 -> 5.6, Vanishing Strike 11.16 -> 15.1, Thousand Cuts 4 x 2.33 -> 4 x 3.6,
Ancestral Wrath 3.0 -> 4.05, Soul Harvest 2.8 -> 4.2 (PerLevel scaled the same); Epic Phoenix Fire 7.04 -> 9.85 (49% -> 59%).

Pets (`runners/petrank.luau`, Mage and Warrior; `RANK` setting added): Aurora (Legendary) was +41% Mage / +17% Warrior
(below six Epics): stats Haste + Crit -> MaxHealth 0.6 + Haste 0.6, heal + shield partly on max health -> +47% / +31%,
still under the prize Crownling (Power unchanged). Zephyr's Tailwind now hastes the whole party; Mossback buff 6 -> 8 s.
Owner rule: pets below Epic are meant to go obsolete; only check that a max-rank Rare beats a rank-1 Epic. It does:
maxed Rares avg +40% Mage / +37% Warrior vs rank-1 Epics avg +31% / +21%.

Roster (12 paths x 3 seeds, L100): mean frontier 151 -> 156, spread 118-188 -> 124-183. Assassin 118 -> 170, Necromancer
160 -> 183, SpiritCaller 144 -> 180, Priest 148 -> 165; Duelist 124 and Sharpshooter 130 lowest (noise is +-20-35).
Worst boss wait 6 h.

## Duelist + Sharpshooter lift (2026-11-26)
The two lowest paths after the skills pass, judged on 6 seeds each (abl.sh `SEEDOFF` runs more seeds of one path as
parallel jobs; 3 seeds were too noisy): Duelist Attack 0.18 -> 0.24: 124 -> 141 (108-177). Sharpshooter DamageDealt
-0.10 -> -0.03 did nothing (130 -> 125); its own skill was the gap: Dead Eye's crit part is mostly wasted on a path that
already crits a lot, so the DeadEye status attack x1.15 -> x1.3 and 8 -> 10 s (skillrank 17% -> 30% of the best Ranger
buff; Pack Howl buffs the whole party): 125 -> 154 (123-192). Every path's average is now inside ~124-183.

## Gold sinks and income (2026-11-27)
Bot `GOLD` lines (per 20-level band: gold per game hour, where it went, gold held). Before: income grew ~250x from
L20 to L80 (`GoldCurve` Growth 1.065 every stage) while everything gold buys has a fixed price; past L40 gear and
skill slots were maxed and nearly all gold went to 24K Pet Store crates (L80-99: 1.5-28M/h).
Changes (owner OK, "gear keeps growing with gold as you level"):
- `Economy.GoldCurve` SlowFrom 40, LateGrowth 1.035 (`Progression.GoldCurve`); everything priced in "clears" follows.
- Gear upgrade cap grows with the hero: +10, then one more every 4 levels past 40, up to +30 (`Gear.MaxUpgrade`,
  `Config/Gear.Upgrade.LevelCap`). Levels past +10 add 3% each (not 10%) and cost x1.18 per level.
- The bot now upgrades worn gear first and saves for the next upgrade; the Pet Store gets half of what is above that.
- Season 1 mechanic Bonds is in these runs (+0.5% Attack/Health per bond level, the hero bonds with its companions).
Result (one seed, companion): L100 frontier Priest 98 (was 98), Pyromancer 101 (was 88), Berserker 175 (was 133);
L100 in 132-143 h (was 113-191 h). Gear takes 40-65% of gold at L40-79; at L80-99 gold per hour is 1.1-5M and
rune pouches / pet crates take most of it again (gear caps out between level steps). Berserker is the outlier.
More seeds (same build): Berserker 175 / 152 / 133 (mean ~153), Guardian 126, Sharpshooter 98, Beastmaster 105.
Warrior paths lead the roster by ~30-50% in frontier at L100 (they led before this change too: 133 vs 88-98).

## Upgrades carry over + Berserker trim (2026-11-27, owner)
- Upgrade levels now move to the piece that replaces a worn one (`Gear.MoveUpgrade`, with the rune); pieces are compared
  on their base stat (`Gear.BaseStat`). With full value this ran away (Berserker L100 stage 231-300, gear score x2), so
  upgrade value is halved: +5% per level to +10, +1.5% per level after (`Config/Gear.Upgrade`).
- Berserker CritChance +0.05 -> +0.02 (crits are what run away late; cutting Attack or AttackSpeed broke the L30
  Berserker + Templar check in SubclassTests).
- Result (one seed, companion, L100): Berserker 141, Priest 136, Pyromancer 102 (before today 133-175 / 98 / 88).
- Gear now takes less of the gold (12-25% at L60-79): each upgrade level is paid once and kept. Late gold goes to rune
  pouches and pet crates.

## Companion talents (2026-11-28)
Problem: the 12-path check (`abl.sh ... companion`, 2 seeds, to L100) had Warriors far ahead: Berserker stage 178-183 and
Guardian 155-191 at level 100, every other path 101-139, and Warriors pulled away between L40 and L60 (stage 83-90 vs
56-66). Cause: companions (`Party.followOwner`) copied the owner's level, gear, pet and skill levels but got NO talents
(talents came after companions), so a Warrior player had a fully talented tank while every other class leaned on an
untalented companion tank.

Fix: companions spend their owner's talent points by their own role (`Talents.AutoSpend` on a stand-in profile) and
share the owner's bestiary bonus. They add no Party Spirit ranks (that talent rewards playing with real people; with
companions counted it gave a 4-hero party up to +20% Attack and Health). Party save fix the same day (PartyCore never
saved Companions) means away fights now use companions too.

That sped everyone up late (L100 stage ~205, ~25% fewer hours), so `Config/Stages.LateGrowth` past stage 70 went
0.5% -> 0.9% a stage. One seed per path to L100 with companions:

| path | L60 | L80 | L100 stage | hours |
|---|---|---|---|---|
| Priest | 92 | 104 | 147 | 166 |
| Templar | 68 | 102 | 154 | 106 |
| FrostWeaver | 85 | 102 | 139 | 190 |
| Pyromancer | 84 | 101 | 133 | 142 |
| Beastmaster | 69 | 101 | 126 | 132 |
| Sharpshooter | 68 | 87 | 126 | 136 |
| Assassin | 88 | 121 | 132 | 189 |
| Duelist | 79 | 101 | 126 | 181 |
| Necromancer | 77 | 104 | 133 | 163 |
| SpiritCaller | 91 | 105 | 139 | 163 |
| Berserker | 88 | 111 | 136 | 102 |
| Guardian | 83 | 115 | 176 | 167 |

Before: Warriors 155-191, the rest 101-139, mean hours ~165. After: 126-154 except one Guardian seed (176), mean
hours ~153. Single seeds are noisy (the earlier Guardian seeds were 155 and 191); re-check Guardian with SEEDS=3.

Confirmation on new seeds (2026-11-28, 2 seeds per path, L100 stage / hours): Priest 151,151 / 119-129; Templar
149,151; FrostWeaver 139,139 / 180-229 h; Pyromancer 143,109; Beastmaster 136,137; Sharpshooter 139,131; Assassin
126,123; Duelist 126,123; Necromancer 136,168; SpiritCaller 158,146; Berserker 137,139; Guardian 143,152 (+147).
Both Rogue paths were lowest on every seed, so: Assassin DamageDealt +0.20 -> +0.30, Duelist Attack +0.24 -> +0.32.
After (4 seeds): Assassin 142,146,126,132 (mean 137), Duelist 143,126,126,145 (mean 135); pack mean ~141.
Open: FrostWeaver reaches a normal stage but levels slowest (180-229 h to L100 vs ~105-185): its control fights
last longer, so fewer wins an hour. Left as is (control is its job); a question for the owner.

## FrostWeaver, Judgment, Tidebreak (2026-11-28, owner: buff FrostWeaver, fix the Cleric skill, work on season 2)
**FrostWeaver**: same fight count as other paths but slower from L60 (lost fights at walls). DamageDealt -0.41 -> -0.20
(-0.30 split the seeds). 4 seeds: L100 stage 141,134,141,138 (was ~139), hours 183,145,215,185 (mean ~182, was ~205).
Still the slowest leveller; the rest of its gap is its control kit.
**Judgment** (Cleric, Epic finisher) was the weakest Cleric single-target skill (skillaudit dmg/s 0.23 vs Smite 0.50,
Divine Smite 0.31) with only the finisher as its extra. Now x3.8 (was 3.2), cd 12 (was 14), and a second purpose: it
Condemns the target (new status: Attack x0.85 for 6 s +0.15/level), so the big hit on a boss also protects the party.
dmg/s 0.32. x4.2 + Attack x0.8 put Priest at 149,191,191,151 (mean 170). Final, 4 seeds: Priest 152,151,149,189,
Templar 151,151,149,151 (were 151,151 / 149,151).
**Tidebreak** (season 2 draft, Elemental Tides): balance bot mode `tides` (`abl.sh <tag> 100 tides <Path> companion`,
`Tides.SimClock`, a tide week = `TIDEWEEK` game hours of fighting, default 35 so L100 sees ~4-5 weeks); `TIDE` lines
compare fights in rising zones with the rest. At Power 0.2: rising zones took 24-58% of the time, won ~45% vs ~55%,
gold/h mostly below calm (double gold only pays on wins; Clerics won 28-38% there), L100 stage ~-8. Power 0.2 -> 0.1:
win ~47% vs ~53%, gold/h median ~1.2x calm, L100 stages no lower than full runs (noise ±15).

## Tidebreak attunement (2026-11-28, owner: drop the spotlight, elemental attunement instead)

Bot mode `tides` attunes every equipped skill of every hero (`TIDEATTUNE`): `best` = the safe counter to the zone
(none in Void zones), `none`, `void` = always Void. One seed per path (noise +-15 stages), L100 frontier / hours:

| path | best | none | void |
|---|---|---|---|
| Priest | 153 / 141 | 151 / 121 | 141 / 105 |
| Pyromancer | 123 / 137 | 129 / 153 | 115 / 112 |
| Assassin | 123 / 146 | 123 / 137 | 115 / 124 |
| Necromancer | 133 / 153 | 129 / 151 | 123 / 144 |
| Guardian | 179 / 106 | 141 / 101 | 130 / 103 |
| mean | ~142 | ~135 | ~125 |

Swapping to the right element pays ~+5% stages; staying Void everywhere costs ~-7% (its +30% damage does not make up
for the +20% hits from every non-Void zone). Void is a trap for idle play as tuned: if the owner wants it to be a real
gamble, lower `Config/Tides.Attune.Exposed` or let Void take it only from its own beaters. Maelstrom surge (1.0 x attack
every 15 s) not balance-simmed (the bot does not fight season bosses).

Softened Void (owner, same day): a Void-attuned hero now takes `Attune.VoidExposed` from its beaters instead of
`Exposed` 1.2. Bot `TIDEATTUNE=void`, L100 frontier:

| path | VoidExposed 1.08 (2 seeds) | 1.0 (1 seed) |
|---|---|---|
| Priest | 149, 146 | 191 |
| Pyromancer | 109, 124 | 123 |
| Assassin | 123, 123 | 135 |
| Necromancer | 126, 126 | 152 |
| Guardian | 145, 155 | 157 |
| mean | ~133 | ~152 |

At 1.0 Void-everywhere beats careful swapping (~142), so nobody would swap. Picked 1.08: Void on everything lands about
level with no attunement (~135): bigger hits, harder hits back, no swapping needed; swapping to the zone's counter stays
the best play (~+7%).

Void is monster-only (owner, same day; replaces the softened Void above): players attune Fire, Storm or Frost
(`Config/Tides.Attunable`). Void monsters take x1.3 from every attuned skill and hit every attuned hero x1.2. In a Void
zone the bot either unattunes (`best`) or stays on Fire (`any`), L100 frontier:

| path | best (unattune, 1 new seed) | any (Fire, 2 seeds) |
|---|---|---|
| Priest | 147 | 139, 139 |
| Pyromancer | 129 | 130, 130 |
| Assassin | 121 | 123, 132 |
| Necromancer | 144 | 141, 136 |
| Guardian | 139 | 133, 153 |
| mean | ~136 | ~136 |

The same: in a Void zone attuning is a real choice (more damage, harder hits back), not a must. With the first `best`
seed the swap-to-counter play averages ~139 vs ~135 for no attunement.

## Party ultimates (2026-11-28, owner: "did we ever balance party ultimates?" - no, first pass)

Probe `tools/sim/runners/ultprobe.luau -a <hero level> <seeds> <stage> [ult level]`: a level 20 Warrior/Cleric/Mage/Ranger
party in Epic gear fights one stage with no ultimate and with each of the 17 forced in. Stage 12 = every fight won
(fight time = damage value); stages 15-17 = every fight lost without one (wins / enemy health left = survival value).
Outcomes are nearly all-or-nothing per stage, so read the two together.

Before (ult level 10): DuelOfSteel best at both (-46% fight time, 100% wins at 15, 75% at 17 even at ult level 1);
BulwarkOfDawn (unlock 40) won 95% of a fight nobody else won at ult level 1; WarbandVolley, ShadowLegion, Shadowflame,
SanctifiedCharge, HolyCataclysm weak at both (-16..-29% time, no wins, most health left).

Changes: DuelOfSteel x4.5 -> 3.5, Frenzied 9 -> 5 s, per-level growth halved; BulwarkOfDawn shield 30% -> 24%, Chilled
6 -> 4 s, growth halved; SpectralTempest Cursed 8 -> 6 s, growth halved; the four shield ults x4.5 -> 5.0; BlessedBarrage
x5.0; WarbandVolley x5.5 + an 18% party shield, Fortified 12 s; Shadowflame / ShadowLegion x6.5; HolyCataclysm x5.5 and
SanctifiedCharge x5.0, heals 20/25% -> 40%.

After (ult level 10): every ult has a job. Damage ones (DuelOfSteel, ArcaneArrowstorm, WildHunt, HailOfBlades,
SpectralTempest, Shadowflame, BlessedBarrage, ShadowLegion): fights -28..-39%. Shield ones (GraveGuard, SpiritChoir,
RunicSmash, SacredBlades, WarbandVolley): -18% but win 35% of the stage 15 fight. Heals last the longest in the hardest
fight at ult level 1. BulwarkOfDawn stays the survival pick (75% at 15, 60% at 16; only -9% time). Not seen in Studio.
Progression (abl full, 2 seeds, hours to L60): Warrior 29.9 -> 31.2, Mage 38.7 -> 33.3, Rogue 31.1 -> 35.4 (DuelOfSteel
is the Rogue+Warrior ult), Cleric 29.2 -> 28.8: within the usual noise.

## Path split (2026-11-29)

Each path now closes the other style's class skills and one passive and opens 6 skills + 4 passives (Config/PathContent).
The bot equips passives now (the path's own first, then the class's combat ones) and skips skills its path closes.
2 seeds per path to L100 with a companion party (frontier / hours):

| path | seed 1 | seed 2 | mean |
|---|---|---|---|
| Berserker | 174 / 129 h | 176 / 149 h | 175 |
| Assassin | 171 / 148 h | 145 / 142 h | 158 |
| Duelist | 140 / 194 h | 177 / 196 h | 158 |
| Priest | 151 / 117 h | 151 / 125 h | 151 |
| Templar | 151 / 115 h | 151 / 127 h | 151 |
| Beastmaster (PetDamage 1.7) | 130 / 114 h | 141 / 121 h | 136 |
| Necromancer | 141 / 181 h | 121 / 191 h | 131 |
| SpiritCaller | 129 / 173 h | 126 / 156 h | 128 |
| Sharpshooter | 127 / 142 h | 123 / 118 h | 125 |
| FrostWeaver | 112 / 177 h | 138 / 179 h | 125 |
| Guardian | 107 / 123 h | 131 / 171 h | 119 |
| Pyromancer | 107 / 215 h | 121 / 177 h | 114 |

Before (2026-11-28 confirmation): 109-168. Changes after this run: Berserker's Rage 1.4/1.25/8% -> 1.3/1.2/5%,
Recklessness attack 1.35 -> 1.25; Combustion 1.3 -> 1.4, Pyroblast 3.2 -> 3.6; Shield Slam 1.6 -> 2.0, Shield Charge
1.4 -> 1.8. Beastmaster PetDamage 2.0 -> 1.7 before this run (first run with two fighting pets: 179 / 141 in 78-109 h).
Fight probe (`tools/sim/runners/petprobe.luau`): a second fighting pet ~doubles the Beastmaster's own damage.

## Roster check after dungeon sets (2026-12-02)
L40 (2 seeds, companion): every path 45-69 (Sharpshooter 45-48, Templar 45-52 lowest; Guardian 57-69, Priest 64-65 highest).
L80 (1-3 seeds): median ~123; Sharpshooter 102/101/103 every seed, Templar 106/116/116, FrostWeaver 101/146/129 and
Beastmaster 139/126/123 (pet luck). Sharpshooter's party dealt the most damage (2x the Mage companion) yet wiped in
~10 s at its frontier and stalled at the stage 100 boss (6-21% left): a survival problem, not damage. Tried at L80:
damage +0.25 -> 104/112/105; damage +0.10 and health +0.2 -> 126/109/103 (taken). L40 with damage +0.10: 54/51/48.
Boss walls at L80 (BOSSWHY, same runs): differ by build and seed, not one fixed stage. Worst: a Beastmaster seed lost 275
times at the stage 90 boss (34% left), a Duelist 68 at 90, a Necromancer 41 at 100, Sharpshooter (before the change) up
to 375 at 100; most paths < 30 at any boss. Not changed (owner wants the slow loop); flagged for the owner.

## Worn-down bosses (2026-12-02, owner: soften the worst boss walls; cap lowered 30% -> 15% by the owner)
Each loss to the party's frontier boss takes 1% off its health and attack, up to 15% (`Config/Stages.BossWear`,
`Party.BossWearMult/NoteBossResult`, party record `BossWear`, saved by PartyCore; reset when it is beaten; replays and
normal stages never wear). The fight toast says how worn it is. Same seeds at L80: Beastmaster stage 90 boss 275 -> 15
losses (frontier 153), Duelist's stage 90 wall (68) gone; a Necromancer seed still lost 178 times at the stage 100 boss
(34% left, 34 h wait): a Necromancer gap, not a boss one. L100 FrostWeaver 152/177/168 (mean ~166, was ~152).

## Loss hold in the bot, slower XP from 30, away loot (2026-12-03)
- The sim bot now holds 12 wins after a loss like Party.OnlineTick (it used to retry a boss after every single farm win,
  wasting hours on unwinnable fights). With the hold L40 took 5.0-6.9 h (target 9-12 h): real players were faster than
  the old sims said. Drop slot leaning (Config/Gear SlotLean) changes nothing measurable.
- XP from level 30 slowed (Config/Economy LevelPace: points from 35 up x1.8, levels <= 30 unchanged; owner):
  L40 6.9-8.3 h (frontier 48-84), L60 32-38 h (was 16-22), L100 158/319 h (frontier 163/195). x1.5 gave L40 6.3-7.5 h.
- Away loot (Party.AwayLoot, Config/Offline Loot): away fights roll gear at the replay drop chance (~13 rolls per
  full-rate hour late game; an empty 30-slot bag would fill after ~4-5 h away) and consumables; the best upgrade per
  item type is always kept (even past the bag size), other pieces fill free space up to 10 per return, the rest is
  sold. Not in the sim bot (it never goes away); a "casual" bot mode (30 min online a day) would measure it.
- Away rates halved (owner): Config/Offline Tiers 25% (first 12 h) / 12% (to 24 h) / 6% (to 72 h) / 5% after. Sim mode
  "casual" (30 min online a day, L80): at 50/30/15% 6-8 days (frontier 101-152, 60-74 levels from away XP); at the new
  rates 12-19 days (frontier 157-193). Level 30 still comes on day 1 (the first night covers the cheap early levels).

## Class talent trees (2026-12-03)
Replaced the shared talents (79 points at L80 from level 2; trees: 51 points at L80 from level 30). L80 roster
(companion, per path): old talents median ~130 (101-178); trees at Scale 1 ~108 (FrostWeaver, Sharpshooter, Duelist,
SpiritCaller -20 to -44); Scale 1.6 (taken) median ~133 (105-191), Scale 2.0 ~126 (single seeds: noisy, pet luck moves
paths 30+ stages). Scale multiplies only stat talents; skill upgrades and option skill boosts are unscaled.

## Roster pass after the talent trees (2026-12-03)
L80, companion, 4 seeds per path (`SEEDS=2 SEEDOFF=0/2`). Before: median ~128; Beastmaster 183/183/183/206 (pets ~80% of
its damage: two fighting pets + PetDamage 1.7 + tree pet damage), Pyromancer 101-106 on every seed (its party wiped at
stage 101-106: survival, like Sharpshooter on 2026-12-02), Sharpshooter 103-112, Duelist 108-119.
- `TalentTrees.SkillPowerScale` 2.0: skill upgrade "Power" boosts x2 (stat talents had x1.6, skill nodes nothing, so
  skill-heavy path trees trailed). Duelist 108 -> 132, FrostWeaver 118 -> 135, Assassin 118 -> 128 (medians).
- Beastmaster tree pet-damage options halved (Twin Fangs 0.12, Lone Wolf 0.06 + 0.08 haste, Apex Predator 0.2): barely
  moved it. Path `PetDamage` 1.7 -> 1.3: 183-221; 1.1: 121-183; owner picked 1.2 (168-237, still on top), then 1.1.
- Pyromancer MaxHealth -0.10 -> +0.20 (+0.15: 101-145, +0.30: 104-123).
- Check after all of it (4 seeds, stage at L80): Beastmaster 168/171/189/237 (sits on a boss wall: 1.1 gave 121-183 on the
  same seeds), Guardian 126-168, Priest 126-158, SpiritCaller 123-156, Necromancer 123-143, Berserker 130-136, Duelist
  108-153, Sharpshooter 112-135, Templar 108-130, Pyromancer 101/101/141/141, FrostWeaver 102-155, Assassin 110-122.
- 11 of 48 runs stopped at 100-106 (zone 11 base health is +17% over zone 10's Bat-light pool). Trimming zone 11 to +8%
  (StormHound 70 hp / def 3, ThunderHawk 65, VoltWisp 60) did not help the mages (Pyromancer 98-124, FrostWeaver
  101-118): not taken.
- Owner question "two fighting pets for everyone" (sim: Subclasses.SecondPetFights true for all, hero only, companions
  keep one pet): pets' share of the hero's damage 20-25% -> 38-45%; medians Duelist +30, Assassin +22, Templar +16, mages
  and Berserker ~0, overall ~128 -> ~134. Not built (Beastmaster loses its identity, weak paths not fixed).

## Companion skill bars (2026-12-03)

Why the damage paths (mages most of all) stalled at stage ~101-110 by L80 while Guardian players reached ~175: new bot
line `NORMWHY` (frontier losses on normal stages from 90: timeout or wipe, enemy health left, who fell first). Every
loss was a wipe (no timeouts, enemies 40-80% health left) that started with the TANK falling: the companion Warrior
for a damage player, the player themself for a Guardian. The companion tank was much weaker than a player tank because
companions kept the four class starters for good: the path skill they got (Bulwark) was never equipped and the talent
tree spent points on path skills they did not own (Shield Slam, Provoke...).

Fix (`Party.CompanionLoadout`, `learnPathSkills` in Party.followOwner): a companion learns its path's skills
(`Subclasses.SkillIds`: tier skills, then the path's own) one at the path pick and one more every 10 levels
(`Party.COMPANION_SKILL_EVERY`), and picks its bar like the bot's player: role skills (Heal + Blessing, Taunt + Iron
Skin), the best combo, then the newest path skills. A bar a player edited (ghost History) is left alone.

L80, 2 seeds, stage: Pyromancer 167/195 (was 101-146), FrostWeaver 130/164 (105-147), Sharpshooter 127/190 (105-129),
Assassin 109/178 (110-122), Beastmaster 162/183, Berserker 130/153, Guardian 168/173 (173-177), Priest 149/162.
Damage paths now sit with the tank and healer paths; the overall L80 median rose ~128 -> ~165 (open: whether to
make stages 100+ harder again for everyone: done, next section).

## Pace past stage 100 (2026-12-03)

Owner: bring the overall pace back after the companion skill bar fix. `Config/Stages.LateGrowth` gets a third band,
3% a stage from stage 100 (was 0.9% from 70 on). L80, 8 paths x 2 seeds, stage:

| band from 100 | median | range | notes |
|---|---|---|---|
| none (0.9%) | ~165 | 109-195 | after the companion fix |
| 2% | ~135 | 109-170 | |
| 3% (picked) | ~126 | 108-150 | spread narrower too |

3% at L100 (2 seeds): Guardian 165/180, Priest 145/180, Sharpshooter 148/141, Pyromancer 150/150 (one seed reached
only L91 in 300 h, waiting at the stage 150 boss). Hours to L80 49-240 (FrostWeaver slowest, as before).

## Interruptible boss moves (2026-12-04)

Owner idea: boss moves that hero skills can interrupt, taught early (`Config/BossMoves`, `Simulation:Interrupt`).
- Stage and dungeon bosses wind up big moves (DarkSurge party blast, Annihilate one-hero blow, DarkMending ward,
  Petrify party stun). The stage 20 boss gets a weak lesson move (Power 0.35, 4 s wind-up), every boss from 30 one
  move (0.6), from 60 full strength, from 110 two moves (0.8 each).
- A skill with `Interrupts = true` or one that stuns/freezes breaks a wind-up; the boss is Dazed (+20% damage taken,
  4 s), then Resolute for 20 s (cannot be interrupted again, so about every other move lands). Every class starts
  with one: Shield Bash / Crushing Blow (Berserker), Smite, Lightning Bolt, Snare, Poison Blade, Soul Leech.
- Heroes hold a ready interrupt skill when a wind-up starts within 4 s (`BossMoves.Hold`) and fire it into an open
  one; companions and the bot keep one interrupt skill on the bar. Bot `INTERRUPT` lines: broken vs landed per band.

L80, 8 paths x 2 seeds, stage (before: 3% late growth only, median ~126):
| version | median | notes |
|---|---|---|
| interrupts always work (no Resolute) | ~130 | moves never landed (~1 in 100): no threat |
| Resolute 20 s, 110+ at full power | ~120 | |
| no interrupts at all (4 paths) | ~110 | most stuck at the stage 110 boss |
| Resolute 20 s, 110+ at 0.8 (picked) | ~120 | 110-140, frontiers mostly sit on boss stages |

Interrupting is worth ~10 stages at L80. Pyromancer at the stage 150 boss (Frost Wyrm) times out with the party alive
(boss ~16-27% left); Chilled turned off did not help (still stuck at 150): a single-target boss damage gap, open.
Later the same day: fifth move Call the Horde (two zone monsters, one before stage 60, max 3 adds): L80 median ~121
(109-140), same as before. L100 roster before it (12 paths x 2 seeds): every path 130-170 (median ~150), hours 80-320.
Seen in Studio: the stage 20 lesson (Warrior holds Shield Bash, interrupts Dark Surge, boss Dazed).

## Late walls, L80-99 (2026-12-05, read from the 2026-12-04 L100 runs with boss moves; nothing changed)
The longest stretch without a new stage between L80 and L99 (bot `LOOP` lines, 12 paths x 2 seeds): median ~30 h, range
12-101 h. The worst (Guardian seed 2, 101 h) was normal stages 141-149 after the stage 140 boss, not a boss. Seeds of
the same path differ 2-4x (pet and gear luck; a party that only just wins has long fights, so XP and gold per hour drop
at a wall). Owner rule is a slow loop (upgrade, push, wait); question for the owner: is a 1-4 day wall at L80-99 the
intended "wait"? If not, the lever is `Config/Stages.LateGrowth` band `{ From = 100, Rate = 0.03 }` (2% gave L80 median
~135 instead of ~126).

## Softer worst walls (2026-12-05, owner: "a 1-2 day wall is fine")
The worst L80-99 walls were frontier bosses lost 100-700 times (Guardian 718 losses at 110 over ~47 h, Berserker 272 at
130, Beastmaster 256 at 130), already worn the full 15%. `Config/Stages.BossWear.Late`: past 40 losses the wear keeps
growing 0.2% a loss, up to 30% (reached after ~115 losses). Short walls (< 40 losses) are unchanged; only the long ones
soften. Owner had called a flat 30% "a lot"; here it only comes after a day or more at one boss.

## Season reach: no stage 200 in 4 weeks (2026-12-05)
Bot mode `casual` with `ONLINEH` (hours online a day; the rest paid as away fights + loot) and `DAYS=28`, goal 121 so it
keeps playing at the level cap. Frontier on day 28 (BossWear.Late on):

| online a day | runs | frontier day 28 |
|---|---|---|
| 6 h | 12 (6 paths, some twice) | 150-190, median ~175 |
| 24 h (anti-AFK) | 7 | 160-190 |

No run reached 200; the best reached 190 (Beastmaster, Guardian). Always-online is barely faster than 6 h a day (away pay
and away loot cover the gap; by day ~14 the hero is level 120 and the walls are gear/pet bound). Safety margin:
`LateGrowth` band `{ From = 185, Rate = 0.08 }` (3% before): it changes nothing below 185 and makes 191-200 ~1.5-2x
tougher. A band from 175 at 6% capped everyone at ~180 but left a 2-week wall at the stage 180 boss (rejected).
Late walls at 160-180 for level-120 players run long even with the softer wear (one 24/7 run lost 794 times to the 170
boss over ~10 days): that is the end of the season's climb; the rest of the season is gear, sets, pets and dungeons.

## No stage longer than a day (2026-12-05, owner: "If players get stuck on the same stage for a day they might just lose interest")

Supersedes the two sections above ("Softer worst walls" and "Season reach"): going past 200 is fine (zones loop).

- **Bot bug:** `balance90` set its wear record's Frontier to HighestStage + 1, but HighestStage is already the next
  stage to clear, so the bot never wore anything. Every earlier wear result (including "Softer worst walls") had no
  wear in it. The server (`party.Frontier`) was right.
- **Time wear** (`Config/Stages.BossWear.Time`): from the first loss on the frontier stage, real time wears it too:
  2 h grace, then 3.5% an hour up to 85% (77% a day in). The clock runs while offline. The loss wear (1%/loss up to
  15%) stays. It replaces the slow `Late` loss wear.
- **Every frontier stage wears**, not only bosses (normal stages walled too from ~90).
- **Adds share the wear** (`Stages.NewEnemies` sets `HealthWear`, Simulation Summon passes it on): worn bosses kept
  calling full-health adds.
- **The hold goes back to the frontier** (`Party.OnlineTick`): after 12 wins the party now tries the frontier, not one
  stage up. A party carried past its strength by wear lost on the held stage, drifted 15-20 stages down and never
  reached the worn frontier again (bot: 14 days stuck at 169).
- **Curve:** 2.2%/stage from 100 (was 3%), the 8% band from 185 gone.
- Bot prints `STALLS` (every wait over 12 h for a new stage) and `WORNLOSS` (losses at wear <= 0.5).

28-day runs (companion party, mode casual), longest wait for a new stage and day-28 frontier:

| run | before (no real wear, 3% + 8%) | now |
|---|---|---|
| 6 h/day Assassin | 145 h, fr 160 | 25 h, fr 184 |
| 6 h/day Beastmaster | 192 h, fr 170 | 26 h, fr 227 |
| 6 h/day Guardian | 293 h, fr 170 | 25 h, fr 191 |
| 6 h/day Templar | 163 h, fr 170 | 24 h, fr 218 |
| 24/7 Assassin | 254 h, fr 157 (day 21) | 21 h, fr 188 (day 21) |
| 24/7 Beastmaster | 182 h, fr 170 (day 21) | 23 h, fr 216 (day 21) |
| 24/7 Guardian | 140 h, fr 170 (day 21) | 26 h, fr 231 (day 21) |
| 24/7 Templar | 76 h, fr 170 (day 21) | 25 h, fr 220 (day 21) |

For 6 h/day the ~18-24 h waits are mostly the overnight gap. Past ~160 the pace is about one stage a day (6 h/day)
or every 12-20 h (24/7): the time wear sets that floor. Gear, pets and levels still decide who is ahead. Levels came
slower in some 6 h/day runs (L96 at day 28): retrying a worn frontier costs some lost fights.

## Ascension, code name Paragon (2026-12-06, owner: progression past gear and pets)
Owner 2026-12-06: opens at level 90 with the advanced subclass (`Economy.Paragon.OpenLevel`); from 90 XP fills the
level bar and the Ascension bar together, past 120 only Ascension. A level costs a level-90 level x (1 + 1% each).
The numbers below are from before that change (open at 120).

XP past level 120 fills Paragon levels (no cap; each costs `XPToNext(120)` x (1 + 1% per Paragon level)). A point spent
on Attack, Health or Defense gives +1.4% to it; an unspent point gives +0.4% to all three. Companions use an even split.
28-day 24/7 bot runs (p24, Guardian / Templar / Beastmaster / Assassin) are level 105-111 on day 21 with frontier
190-223, so no bot reaches Paragon in a 4-week season: it only matters if levels carry over or the cap is reached
faster. Open question for the owner.

## Wear tail past 85% (2026-12-06, owner: "fix the 50 hour stall at stage 240")
A 24/7 Guardian bot (Ascension at 90) sat 50 h on the stage 240 boss (Spore Mother, two boss moves, Corrupted loop):
time wear reached its 85% cap at ~26 h and the party still lost (122 losses, 19 timeouts). Past the cap the wear now
keeps growing 2%/h up to 97% (`Config/Stages.BossWear.Time.TailPerHour/TailMax`, about 32 h in). Runs t_0/t_1 check it.
Result (24/7 Guardian, two seeds each, runs end at L120 so day 28 is not reached): with the tail the longest wait was
27 h (stage 240: 23 h / 21 h); old-code runs still had 42 h. Ascension at 90 vs 120 (same code otherwise): day 14
frontier ~237 vs ~217, day 21 ~253 vs ~249: a head start that time wear evens out by week 3, not a runaway.

## Talent pricing, Ascension stars + milestones, damage taken caps (2026-12-06)
Owner: "Evasion -11.2% damage taken is so much stronger than +16 health", "why are specific skills talent options
... wasted points", "hopefully there's a cap on damage taken", "Ascension is bland".
- **Talent pricing** (`Shared/Talents` pricing pass at load; the generated `Config/TalentTrees` is untouched):
  every skill upgrade became a category upgrade (damage skills / healing and shield skills / buffs / debuffs / summons
  / all skills for cooldowns), at `SHARE` of its old value (Power 0.4, Duration 0.6, Strength 0.45, Cooldown 0.4).
  Every effect has a price (`WEIGHTS`, ~1 = +1% output or survival: DamageTaken 1.1, Defense 0.5, CritChance 1.2,
  CritMultiplier 0.4, Lifesteal 2, OpeningStrike 0.25 ...). Both options of a choice now cost the same (their mean);
  ranked nodes stay within 0.8-1.25x of their tree's mean per rank. Note: -11.2% damage taken was worth +12.6%
  effective health, so Evasion was a little WEAKER than +16% health; now Evasion -12.9% vs Cheat Death +14.2%.
- **Damage taken caps** (`Economy.StatCaps`): permanent sources stop at 0.6 (-40%) in StatCalc; with fight buffs
  Simulation.GetStat stops at 0.25 (-75%). L117 Duelists were at 0.55 before.
- **Ascension** (`Shared/Paragon`): six stars (Might 1.4% attack, Vitality 1.4% health, Bulwark 2% defense, Ferocity
  3.5% crit damage, Swiftness 0.6% haste up to 25 points, Kinship 3% pet damage), a perk pick at 10/20/.../60 (three
  options a tier, same price), then an Ascendant Star every 10 levels (+1% damage and health), titles 10/25/50/100.
- **Check** (abl.sh 80 full <Path> companion, 1 seed each, new vs old talents + no caps): frontier at L80

| path | new | old | path | new | old |
|---|---|---|---|---|---|
| Berserker | 140 | 133 | Sharpshooter | 132 | 146 |
| Guardian | 142 | 140 | Beastmaster | 159 | 171 |
| Priest | 127 | 154 | Assassin | 128 | 121 |
| Templar | 156 | 145 | Duelist | 125 | 121 |
| Pyromancer | 130 | 136 | Necromancer | 146 | 122 |
| FrostWeaver | 140 | 148 | SpiritCaller | 121 | 123 |

Mean 137 vs 138, spread 121-159 vs 121-171. Single seeds (hours to L80 differ a lot run to run): re-check Priest
(lower) and Necromancer (higher) with more seeds before tuning.

Three seeds (2026-12-07, `abl.sh tpS<n> 80 full <Path> companion`, seeds 1-3, new talents): frontier at L80

| Path | Seeds | Mean | Path | Seeds | Mean |
|---|---|---|---|---|---|
| Guardian | 142 150 150 | 147 | Sharpshooter | 132 149 125 | 135 |
| Berserker | 140 139 150 | 143 | Beastmaster | 159 156 171 | 162 |
| Templar | 156 147 141 | 148 | Assassin | 128 138 129 | 132 |
| Priest | 127 141 129 | 132 | Duelist | 125 148 125 | 133 |
| Pyromancer | 130 126 140 | 132 | Necromancer | 146 126 122 | 131 |
| FrostWeaver | 140 143 140 | 141 | SpiritCaller | 121 143 129 | 131 |

Mean 139. Necromancer's 146 was a lucky seed (131 over three). Priest 132 sits with most damage paths, not low.
The one real outlier is Beastmaster, ~23 stages over the mean on every seed (PetDamage 1.1 is the owner's number:
owner 2026-12-07: leave it). Crit chance: no path passes 86% permanent at L80 (Sharpshooter, Assassin), so nothing is
wasted over 100% yet; Called Shot's +100% is a buff meant to force crits.

## Long-term numbers (2026-12-09, heroes stay forever; owner: "no insane numbers", slower levels, rarer drops)

Heroes are never wiped now, so numbers must stay readable for years. Before: past stage 100 enemies grew 2.2% a stage
compounding (health got that x1.5), gear grows in a straight line, so late frontier wins came at ~20% of the listed
enemy strength (the time wear did the work; bot `winwear` 0.2) and listed numbers ran to trillions (stage 300 enemy
3.1T health, gold 2.5M a clear, 8e10 banked by day 175).

Changes: `Economy.NumberScale` 100 -> 10 (display only; items store Power/Roll, not stats). `Stages.LateGrowth` 1.6%
from 100 and 1.2% from 200 (was 2.2%). Gold past stage 100 grows in a straight line (`GoldCurve.FlatFrom/FlatRate`,
stage 300 = 5x stage 100, was ~1000x). Legendary gear 5% at 70, 8% at 100, 15% at 200, 20% at 300 (was 25% / 50%).
`LevelPace` 70: 11, 90: 20, 110: 30 (was 7.92 / 10.44 / 12.6); Ascension points cost twice as much with it.

Tried 1% / 0.6%: heroes outgrew it (stage 460-490 by day 56, L120 by day 42-70).

180-day bots (`DAYS=182 ONLINEH=2 abl.sh <tag> 121 casual <Path> companion`; WEEK lines now print winwear, heroAtk,
heroHP; `tools/sim/runners/curve.luau` prints the curves):

| Path | day 28 | day 56 | day 112 | L120 on day |
|---|---|---|---|---|
| Guardian | 198 | 274 | 352 | 91 |
| Berserker | 230 | 290 | ~375 | 49 |
| Pyromancer | 200 | 235 | 294 | 119 |
| Assassin | 210 | 240 | 284 (L104) | >112 |

Stage 300 enemy ~30B health (shows "30B"), heroes ~1M health and 15-100K attack late, gold stays in the tens of
millions and gets spent. Past ~day 40 it is still about 1 stage a day on the time wear (wins at 23-50% strength).
Open: Berserker reaches L120 far earlier than Assassin (frontier spread, a class balance question).

## Smaller numbers (2026-12-12, owner: "millions at stage 112, bring the numbers down")

`Economy.NumberScale` 10 -> 1 (every health / attack / defense number 10x smaller; defense K, bosses and gear follow the
scale, so it is balance-neutral on paper). Checked with the bot, `abl.sh ... 40 full <Class> companion`, 6 seeds each:
Warrior L40 at 7.5 h / stage 52 (before 7.9 h / 56), Mage 8.6 h / 56 (before 8.4 h / 56): inside the run-to-run noise.
Stage 112 enemies are now ~12M health (was ~120M), stage 1 ~1.9K. Not lowered further: below 1 the early hits round to
tiny integers (damage is rounded, min 1). Late health stays in the millions because fights are long (`FightLength`);
shrinking it more means changing that ratio, not the scale. Two tests had NumberScale 10 baked in (BossTests blow,
SummonerTests spirit mend): now relative to the scale. Not re-run: the 12-path roster and the 180-day bots.

## Roster check at L80, NumberScale 1 (2026-12-12, one seed per path, companion)
Frontier at L80 (hours to L80): SpiritCaller 126 (117 h), Sharpshooter 136 (88), Pyromancer 141 (108), Beastmaster 147 (141),
Duelist 148 (130), Priest 150 (83), Assassin 160 (155), Berserker 160 (130), FrostWeaver 160 (119), Templar 162 (66),
Necromancer 170 (237), Guardian 172 (88). Stage spread is tight (126-172, was 101-237 on 2026-12-03). The spread is in HOURS:
Necromancer 237 h vs Templar 66 h to L80 (3.6x), Assassin 155, Beastmaster 141. Single seeds are noisy (a path can swing
+-30% between seeds): re-run Necromancer / Assassin / Templar with 3 seeds before touching anything. Nothing changed.

## Starter mercenaries vs the old companions (2026-12-14)

`abl.sh <tag> 60 full <Class> companion`, 2 seeds, old code (7a62e68, auto-scaling companions at 100% gear, owner's pet
rank) vs the merc build (3 starters: 85% gear, own pet Chirpy rank 1). The bot keeps the starters (does not hire).

| Run | Frontier at L60 | Hours to L60 |
|---|---|---|
| Pyromancer, old companions | 90 / 105 | 50.3 / 54.0 |
| Pyromancer, starter mercs | 84 / 90 | 50.2 / 55.8 |
| Berserker, old companions | 90 / 106 | 30.3 / 27.9 |
| Berserker, starter mercs | 84 / 100 | 45.2 / 52.2 |

Starters are ~6-15 stages behind the old companions at L60, and the Berserker reaches L60 much later. Owner to decide:
raise the starters to match (quality / pet rank), or keep them weaker so hiring matters (then the bot must hire before
the numbers mean anything).

## Harder early stages, levels carry less (2026-12-15)

Owner: early stages too easy; "levels alone shouldn't be doing so much, it should be the combination of everything".
Changed: `Config/Stages.EarlyEase` Mult 0.8 -> 1 (stages 1-40 lost their 20% discount), `Config/Economy.LevelGrowth`
0.35 -> 0.25. The sim bot is now the smart one (`BOT=smart`: tries each upgrade against its next wall, buys the best gain
per gold, saves up, hires and upgrades mercs).

`abl.sh <tag> 40 <mode> <Class> companion`, 1 seed, frontier at L40 (two paths per class: Berserker / Guardian,
Pyromancer / FrostWeaver):

| Mode | Before | After |
|---|---|---|
| full | 60 / 52 / 47 / 55 (6.5-13 h) | 57 / 51 / 46 / 44 (7-10.5 h) |
| lazy (levels only) | 26 / 28 / 28 / 28 | 23 / 23 / 25 / 25 |
| no pets | 48 / 51 / 45 / 48 | 45 / 51 / 42 / 45 |
| no skill upgrades | 60 / 54 / 48 / 47 | 48 / 50 / 48 / 48 |

Earlier at L60 (old bot, 1 seed, Pyromancer / Berserker): full 84-90 / 84-100, no gold 67 / 63, no talents 79 / 80,
no pets 80 / 100, no skill upgrades 81 / 97, truly alone (no mercs) stage 3 / 41-44.

Open: skill upgrades and pets change the frontier by only 0-5 stages (noise is about that size), so "the combination"
is really gear + gold + mercs + levels. Making skills and pets matter is a bigger change (owner to decide).
Tests adjusted: PacingTests no-upgrade pair >= 14 (stalls at 15), dungeon test uses a party of 4, Templar test stage 3,
PartyTests reward-sharing pair at level 4, skeleton taunt test counts hits only while the skeleton stands.

## What each part adds to a hero (SHARE probe, 2026-12-15)

`abl.sh` with `SHARE="30,60,90,120"` prints, at those levels, SHARE lines: the hero is copied with ONE part taken off and
fights ALONE (no mercs) at its frontier stage; the enemies' health and attack are scaled until it wins 2 of 3. The full
hero's multiplier over the stripped one = what that part multiplies the hero's power by (power ~ sqrt(damage x toughness):
a part that only adds damage counts about half as much as one that adds damage AND health). Shares = log of each factor
over the sum. SPLIT lines = who deals the damage; SKILLS lines = skill levels and pet ranks the bot has. Smart bot, full
mode, companion partner (mercs), ONE seed per class: rough.

| Level | Gear | Upgrades + runes | Pets | Skill levels | Talents | Pet gear |
|---|---|---|---|---|---|---|
| 30 | 44-59% | 0% | 28-43% | 0-10% | 0-2% | 0-8% |
| 60 (before) | 49-65% | 9-18% | 17-33% | 0-6% | 3-13% | 0-2% |
| 60 (skill collection on) | 41-55% | 10-15% | 15-32% | 3-9% | 4-9% | 0-3% |

Level 30 vs level 1 is worth x1.6-2.1, level 60 x1.4-1.7 (shown, not in the shares). Ascension 0% (nobody is past L90).
Skills deal 30-55% of a damage hero's damage (SPLIT), but their LEVELS add little: the bot's bar is at levels 2-3 at L30
and 5-9 at L60 (73-83 levels above 1 over ~25 owned skills; the owner's real L120 Rogue: 3-7), and a skill level only adds
damage to that one skill. Skill collection (`Config/SkillProgress.Collection`, +0.2% Attack and Health per level above 1
of every owned skill, through `Pets.Collection` mods) lifts skills to 3-9% at L60; ~+40% (PerLevel 0.005) would put skills
level with pets. Skills or pets as big as gear needs either far more copies or weaker gear numbers (gear x6-12 at L60):
an owner decision (pace changes).

## Pet ladder (2026-12-16)

Owner rule: a rank 1 Legendary beats every Epic below max rank, a max-rank Epic beats a rank 1 Legendary; Legendaries are
the endgame. Ranks were weak (a Frostwing went x1.7 -> x2.3 from rank 1 to 6) and rarity hardly mattered (healers and
season-prize Epics beat most Legendaries). Now each rank multiplies a pet's stats AND its strike + skill power by
(1 + `Config/Pets.RankGrowth[rarity]`) (`Pets.RankMult`, `Pets.SkillPower`, StatCalc gives the pet slots a boosted copy),
and every Epic / Legendary has a `Power` set by `tools/sim/runners/petcalib.luau` (worth at rank 1: Epic x1.9, Spiritling
x1.65 since it grows fastest, Legendary x3.95). Measure: `runners/petladder.luau` (hero alone, Epic gear, L60, stage 60,
enemy health + attack multiplier it still beats, mean over Mage / Warrior / Ranger).

| | rank 1 | rank 5 | rank 6 |
|---|---|---|---|
| Epics (wish, guild, prize) | x1.65-1.92 | x3.24-3.89 | x3.96-4.87 |
| Legendaries | x3.93-4.03 | x7.7-14.0 | x9.3-19.5 |

Season prize pets are no longer above every wishable pet (they are plain pets of their rarity). Common / Rare pets were
not recalibrated (owner: skip balancing below Epic). In a party of four the same pets add far less (x1.05-1.6 at rank 1):
the pet sits on one hero of four.

## Skill levels to the hero's level (2026-12-16)

Owner: most wishes go to pets, so skills must be easier to max. A skill levels with GOLD up to the hero's level (cap 120,
`SkillProgress.LevelUpGold`, price = `Config/SkillProgress.Gold` wins' gold at stage 1.5 x level); a spare copy of the
skill or a Skill Tome (consumable, any skill) gives one level at once, only below the hero's level (`UseCopy`, `UseTome`).
Tomes: stage boss first clear 1, dungeon full clear 1, daily quest bonus 2. Skill Trainer slot levels are gone, their gold
refunded once per character (`RetireSlotLevels`). Combat level = 1 + (level - 1) x 39/119 (level 120 fights like the old
40). Skill collection dropped to 0.015% a level.

Bot (smart, full, companion), one seed: bar skills at hero level 60 sit at 47-58, at 90 at 88-90 (before: 5-9 and 11-13).
Pace unchanged: L60 stage 79-119 (before 79-102), L90 130-229. Gold to skills: ~10-30% of income. Skill levels still add
only ~5-6% of a hero's strength at L60-90 (a level adds little to its skill's numbers); `PowerPerLevel` (StatCalc: +x
damage / heals / shields per level) raises that: set to 0.01 on 2026-12-17 (one seed each at L90: Mage 7%, Warrior 11%, stages 198-214; at 0.005 Mage 3% Warrior 13%; Ranger 0% either way, its damage is mostly auto attacks: to look at).

## Pet damage in a party (2026-12-19, measured only, nothing changed: owner decision)

`runners/petroles.luau` (args: enemy scale, pet strike + skill power scale): owner Mage + Warrior + Cleric + Ranger, L60,
Epic gear, every skill at level 60, ONE pet on the Mage, stage 57 enemies x0.35 (at x1 the party wipes in ~9 s), 3 seeds.
Share = the pet's part of the whole PARTY's damage; time = fight length (no pet: 71 s). `runners/splitprobe.luau`: a hero
alone with skills at its level, no pet: skills deal 44-85% of its damage (Warrior 48, Cleric 44, Mage 78, Ranger 82,
Rogue 85, Summoner 60 + 13 minions), so skills are not weak once levelled; pets are big.

| Pet (rank 1) | share | time | share at rank 6 | rank 1 with pet damage x0.4 |
|---|---|---|---|---|
| Ember Drake, Moonlynx, Crownling, Hearthdrake, Stormhorn | 53-60% | 11-22 s | 64-75% | 28-43%, 15-32 s |
| Laurelwing | 42% | 14 s | 62% | 24%, 20 s |
| Oathgriffin, Colossling, Aurora | 19-31% | 31-39 s | 52-60% | 9-14%, 37-46 s |
| Epic damage pets (Arcanix, Charterfox, Frostwing, Shadowcat, Skyhawk, Thornback) | 19-29% | 29-42 s | 47-62% | 9-15% |
| Epic support / tank (Starbun, Bannerhound, Wardenowl, Haloette, Spiritling) | 5-14% | 34-44 s | 18-43% | 2-6% |

One rank 1 damage Legendary on ONE of four heroes out-damages the other three heroes together and makes the party's
fights 3-6x shorter. The bot sees the same from the inside: a L30 Sharpshooter's pet dealt 65% of the hero's own damage
(METRIC PetDealt 3147 of 4812), and that is why skill levels add ~0% to a Ranger. In Studio the owner's party showed
Colossling 27-30% and Thornback 22% of party damage at stage 164 (after the tank change).

Why it matters: the owner wants pets built for ROLES and Beastmaster pets as the big damage dealers; today every
damage pet on any class is already bigger than a hero, so the Beastmaster (PetDamage 1.1) has little room left, and
skills / gear feel small next to the pet. The pet ladder rule (hero ALONE: Legendary rank 1 x3.95) was measured solo,
where a pet is half the fighters; in a party it is one of eight.

Options for the owner (none applied):
1. Pet strike + skill power x0.4-0.5 for every pet (stats unchanged), Beastmaster PetDamage raised to keep its pets
   where they are now. Pets stay strong through stats; damage pets become ~25-40% of party damage; pace drops (to
   re-run `abl.sh` before choosing the number).
2. Same cut but only for damage-role pets (Ember Drake, Moonlynx, Crownling, Hearthdrake, Stormhorn, Laurelwing and the
   Epic damage pets); support and tank pets keep their numbers (they already sit at 5-30%).
3. Keep it: pets are the main power source by design (the 12-16 ladder), and accept that skills and the Beastmaster
   identity matter less.

What option 1 costs (pet strike + skill power x0.45, `abl.sh` PATCH on `Pets.SkillPower`, smart bot, companion, ONE seed
each, to L60): Sharpshooter frontier at L60 130 -> 109 (28 h -> 44 h), Pyromancer 104 -> 108 (37 h -> 57 h), Berserker
100 -> 100 (47 h -> 37 h). Hours are noisy at one seed; the frontier says the cut hurts pet-leaning paths (Ranger) and
barely touches the rest. Beastmaster at L60 without the cut: frontier 128, 32.5 h; Assassin 129, 15.3 h.

Where a hero's damage comes from in the bot (SPLIT / SHARE at L45, smart bot, companion, one seed; its pets are mostly
Commons and Rares at rank 1-2, one Epic):

| Path | basic | skills | pets | skill levels' share of power | pets' share |
|---|---|---|---|---|---|
| Sharpshooter | 13% | 39% | 47% | 8% | 16% |
| Beastmaster | 3% | 8% | 88% | 0% (x0.77) | 40% |
| Pyromancer | 9% | 46% | 45% | 6% | 18% |
| Assassin | 17% | 38% | 45% | 3% | 26% |

The old note "Ranger skill levels 0%" is the BEASTMASTER: its pets do 88% of its damage (by design), so its skill levels
add nothing (the x0.77 means the probe did slightly better without them: noise, or skills that spend time not buffing
the pet). Idea for the owner: Beastmaster skills that scale its pet (each skill level adds pet power) would make its
skill levels matter. Sharpshooter skills are fine (39%).

## Pet roles + Beastmaster rework (2026-12-19/20, owner: "cut the damage pets", Beastmaster skills work with every kind of pet)

Built:
- Every pet has a `Role` (Config/Pets): Damage, Tank or Support. Damage pets' strike AND skill use `DamageRolePower` 0.45 of
  their Power; every pet's plain strike uses `StrikePower` 0.45 (`Pets.StrikePower`); tank and support SKILLS keep full
  power. Stats (Attack, crit, health...) keep the full Power. Colossling keeps its own SkillPower 1.0 (owner 2026-12-17).
- Pet power (`PetDamage`, label "pet power") now also scales a pet's own heals and shields (`supportAmount`) and, at half
  strength, its buffs on allies (`Simulation.PET_BUFF_SHARE`).
- Beastmaster: Beast Command (was Guardian Beast, same id): the pets use their own skills now (`PetCommand` effect), then
  by role (`IfPetRole` effects): damage pet = a pet-hit pounce, tank pet = shield + Fortified on the most hurt ally,
  support pet = heal every ally. Two pets of different roles do both. Feral Bond: + Fortified (tank pet) / a heal (support
  pet). Call of the Wild and Primal Surge also command the pets. Stampede is a pet hit. Skill levels feed pet power
  (`PetPowerFromSkills` 0.4 of the bar's average skill-level power). Removed: the flat PetDamage +1.1 and the pet stat
  boost (x2.25 on stats: Ember Drake's crit damage became x5.5); pet skill levels +3 (was +8); own damage -30% (was -35%);
  Wildlord PetDamage 0.25 (was 0.8). Skill rows show "(tank pet)" etc.; pet cards show the role.

Measured (runners/petroles.luau, Mage owner in a party of four, L60, stage 57 x0.35): rank 1 share of party damage, before -> after:
damage Legendaries 53-60% -> 31-40%, damage Epics 19-29% -> 12-16%, tank/support Epics 5-19% -> 2-10%, Aurora 19 -> 10%,
Oathgriffin 31 -> 16%, Laurelwing 42 -> 26%, Colossling 23% (unchanged).

Beastmaster vs Sharpshooter with the same pet (runners/bmroles.luau, fight time, lower = stronger): before the rework the
Beastmaster party was 2-5x faster with any Epic/Legendary (Thornback 9 s vs 33 s). After: roughly equal with Epic tank /
support pets (Thornback 37 vs 38 s, Starbun 33 vs 31 s, Frostwing 30 vs 29 s), 20-50% faster with Legendaries (Ember Drake
10 vs 13 s, Stormhorn 14 vs 30 s, Oathgriffin 25 vs 31 s), slower with no pet (58 vs 42 s).

Bot (smart, companion, L60, one seed each; noise is about +-15 stages): frontier at L60 Beastmaster 104 / 105 / 119 / 122
(own damage -30%; at -15% it was 130 / 135; before the rework 128), Sharpshooter 106 / 110 (130 before, it held a Stormhorn),
Assassin 100 (129 before, Stormhorn), Pyromancer 101 (104), Berserker 107 (100), Guardian 129. Beastmaster damage at L45:
skills 19-29% (was 8%), pets 56-69% (was 88%).

Pet ladder after the cut: a hero ALONE (petladder.luau Warrior) breaks the owner rule now: a rank 1 damage Legendary
(Ember Drake x2.9, Moonlynx 3.0, Stormhorn 3.2) is below some rank 5 Epics (Starbun 3.8, Haloette 4.2) and support
Legendaries lead (Aurora 4.6, Oathgriffin 4.0). In a PARTY (petladder party) the ladder was always small (Mage rank 1:
x1.05-1.6 before and after); the cut mostly took the top off damage pets at rank 6 (Ember Drake x5.4 -> x2.6, Crownling
4.6 -> 2.6). To decide (owner): re-tune damage pets' Power up for the solo ladder (that raises their Attack/crit stats).

## Pet ladder after the damage pet cut (2026-12-23, owner asleep: "work on stuff")

Damage pets' STATS now get `Config/Pets.DamageRoleStatPower` 1.5 on top of their Power (their strike and skill stay cut).
Tried first: a per-pet stat calibration to the old ladder targets (petcalib.luau, field StatPower): it asked for absurd
values (Moonlynx x11.8 = ~390% crit chance) and overshot its targets, so a flat factor instead.

petladder.luau solo, rank 1 worth (Warrior / Mage), factor 1.0 -> 1.5 -> 2.0:
Ember Drake 2.9/3.1 -> 3.2/3.7 -> 3.5/4.6, Stormhorn 3.2/2.9 -> 4.0/3.2 -> 4.6/3.8, Hearthdrake 3.1/2.8 -> 3.9/3.4 ->
4.5/4.1, Crownling 2.9/2.6 -> 3.3/3.5 -> 3.8/3.8, Moonlynx 3.0/2.1 -> 3.3/2.6 -> 3.3/2.6 (its crit chance is already at
the cap: more stats do nothing; the pet needs other stats if it should climb). Rank 5 Epics: Starbun 3.8/3.1, Haloette
4.2/3.2, damage Epics 2.9-3.3 at 1.5. So at 1.5 the solo rule holds again for the Mage and roughly for the Warrior, except
Haloette (a support Epic, Warrior rank 5 x4.2) and Moonlynx. Support Legendaries (Aurora 4.6, Oathgriffin 4.0 Warrior) lead.
Part two of the rule (a max Epic beats a rank 1 Legendary) does not hold for every pair (Skyhawk rank 6 x3.2 < Stormhorn
x4.0); single ladders are noisy (+-10%).

petroles.luau (party of four, L60): rank 1 damage Legendaries' share of the PARTY's damage 1.0 -> 1.5: Ember Drake 40 ->
45%, Crownling 32 -> 38%, Hearthdrake 32 -> 37%, Stormhorn 31 -> 31%, Moonlynx 38 -> 26% (noise). Before the cut 53-60%.
Moonlynx stats changed (its crit chance sat at the cap): CritChance 0.7 + Haste 0.5 -> CritChance 0.4 + CritMultiplier
0.4; rank 1 worth x3.0/2.1 -> x3.6/3.4 (Warrior / Mage), rank 6 x11.2/12.8.
Bot pace with the factor (L60, full, companion; the bot is deterministic per seed since 35d095d, so A/B on one seed is fair):

| path | seed 1 x1.0 | seed 1 x1.5 | seed 2 x1.5 | seed 3 x1.5 |
|---|---|---|---|---|
| Beastmaster | 140 (44.2 h) | 149 (44.9 h) | 118 (60.8 h) | 102 (29.8 h) |
| Sharpshooter | 107 (44.9 h) | 110 (44.8 h) | 141 (51.3 h) | 94 (28.4 h) |
| Pyromancer | 105 (46.0 h) | 98 (46.6 h) | 100 (52.5 h) | 95 (38.9 h) |
| Berserker | 109 (59.2 h) | 110 (70.3 h) | - | - |

The x1.5 factor moves a path by at most ~9 stages. Seed-to-seed spread (Sharpshooter 94-141) is bigger than the gap between
paths. Beastmaster is the strongest on average (~123 against ~115 / ~98), which the owner allows ("okay if its the strongest class,
close to the others"). Beastmaster with `PetPowerFromSkills` 0.2 gave 129 / 99 and with 0 gave 109 / 100 (seeds 2 / 3), so the
skill-level link is not what pulls seed 1 ahead. Kept 0.4. Three seeds are still few: re-check with SEEDS=5 if Beastmaster
reports come in hot.


## Skill stars + shard shop (2026-12-28, owner: "build it, stars and shards first")

Gold and Skill Tomes level a skill (to the hero's level). Spare COPIES now buy stars 1-5 (`Config/SkillProgress.Stars`):
2 / 3 / 4 / 6 / 8 copies (23 for 5 stars). Boosts add up: +6% power, +6% power, cooldown -10%, +8% power, then AWAKENED
(+10% power, effects +1 s, +10% stronger). Skill Shards (earned from every stage, never spent before) buy a copy of any skill
in your class + path wish pool (`ShardShop.CopyCost` 2000, unlocks an unowned skill); spare copies salvage at 250, a copy of a
5-star skill pays 250 (`CopyShards`).

Copy and shard income from the bot (`SKILLCOPIES` lines, seed 1, with a companion; copies counted before stars existed):

| level | spare copies (all skills) | skills owned | shards held |
|---|---|---|---|
| 30 | 5-11 | 14-17 | 105-272 |
| 40 | 29-34 | 21-25 | 2.2K-3.0K |
| 50 | 62-72 | 21-25 | 14.4K-14.8K |
| 60 | 110-122 | 21-25 | 40.7K-41.5K |
| 70 | 180-191 | 21-25 | 91.6K-93.5K |

Copies fall evenly over ~21-25 skills, so a 5-skill bar gets ~1/5 of them (~37 by L70 = 1.6 skills at 5 stars). At the first
draft price (600) the L70 shards bought ~155 copies = everything maxed, so CopyCost went to 2000: by L70 shards buy ~46 copies
aimed at the bar, together ~83 of the 115 a full 5-star bar needs (L70 is ~80-100 h of bot play). Shard income keeps growing
with stage, so watch it past L80. The bot stars with copies but never buys copies with shards (frontier numbers below are a
floor).

L60 with stars (seed 1, companion, bot stars with copies only): Pyromancer stage 100 in 46.9 h (was 98), Sharpshooter 110 in
44.0 h (was 110). Stars barely move the L60 frontier: by then a bar holds only a few stars. They matter later (L70+), and
shard-bought copies (not in the bot) add more.

## Skills off wishes: bot pace (2026-12-28)

Skills now unlock at the stage 10/20/30... bosses and along the path (Shared/SkillUnlocks); every Wishstone goes to pet
eggs. Same bot (`abl.sh <tag> 60 full <Path> companion`, seed 1), before (skill stars build) -> after:

| Path | L40 frontier / hours | L50 frontier / hours |
| --- | --- | --- |
| Assassin | 51 / 8.8 -> 62 / 7.3 | 74 / 30.2 -> 90 / 14.7 |
| Berserker | 50 / 14.2 -> 60 / 11.0 | 70 / 38.3 -> 80 / 23.4 |
| Pyromancer | 61 / 11.1 -> 70 / 11.1 | 80 / 31.0 -> 95 / 27.4 |

The old bot spent nearly all Wishstones on skill wishes (3 pet pulls from stones by L70); now it makes ~150 pet pulls by
L50 (Assassin: Aurora rank 5 at L50, was rank 3 at L70). It owns FEWER skills (18 vs 25 at L50), so the speed-up is the
pets (and shard-bought stars). docs/PETS_SEASONS.md assumed a real player puts 1/2-2/3 of Wishstones into pets.
Probe with the egg price 9 instead of 6 (Assassin, `PATCH`): L40 57 / 9.8 h, L50 99 / 17.9 h: NOT slower, so the price
alone does not explain it and one seed is too noisy to tune on. Price kept at 6. Open for the owner: the game is ~1.3-2x
faster to L50 than before this change; run 3 seeds per path before picking a lever (Wishstone income, pet rank costs,
star prices, enemy growth 50-100).

## Stronger skills unlock later (2026-12-30)

Owner: nobody should get the best skill early and keep it forever. Class and path skills now unlock weakest first
(`Config/SkillProgress.Unlocks.ClassOrder` / `PathOrder`), measured by `tools/sim/runners/skillorder.luau` (the skill alone
in the bar, L60 hero with 3 companions: damage + healing + shields + status value per second, boss stage and pack stage).
Survival skills (Resurrection, Last Stand, Mana Shield, Evasion...) read ~0 and come second, so the stage 10 boss still gives
a skill that works (Last Stand first made the gearless PacingTests pair stall under stage 14). Beastmaster set by hand.

Strongest per class (now last): Warrior Rallying Cry, Cleric Guardian Angel, Mage Meteor, Ranger Explosive Arrow, Rogue Flurry,
Summoner Wraith Swarm. Paths end with Cleave, Shield Slam, Renewal, Holy Wrath, Frostbolt, Scorch, Barrage, Blade Dance,
Shadow Strike, Raise Dead, Hex, Pack Howl.

NOT changed: some starters are their class's strongest skill (Mage Fireball 48 vs Meteor 45, Ranger Power Shot 39 vs Explosive
Arrow 36, Summoner Imp 41 vs Wraith Swarm 42), so those classes keep a top skill from level 1. Priest has no interrupt of its
own (the path closes Smite; it was so before).

Bot, seed 1, `abl.sh <tag> 50 full <Path> companion` (before -> after; same up to L30):

| Path | L40 | L50 |
|---|---|---|
| Assassin | 62 / 7.3 h -> 61 / 8.0 h | 90 / 14.7 h -> 91 / 21.1 h |
| Berserker | 60 / 11.0 h -> 57 / 13.6 h | 80 / 23.4 h -> 90 / 30.4 h |
| Pyromancer | 70 / 11.1 h -> 67 / 10.1 h | 95 / 27.4 h -> 110 / 21.1 h |

A bit slower to L40 (the path pick now gives its two weakest skills); L50 is mixed (one seed, noise is bigger than the change).

Follow-up (owner, same day): the 3 starters that were their class's strongest now start 15% weaker and grow faster, so they
are exactly as strong as before at combat level 40 (skill level 120): Fireball 1.53 x (1 + 0.0986/level), Power Shot
1.7 + 0.148/level, Summon Imp 0.85 + 0.074/level. With Epic skills already growing 10%/level against Common 8%, Meteor and
Explosive Arrow pass their starter earlier now. Priest got its own interrupt (Rebuke, at the path pick). Bot to L30, seed 1:
Pyromancer stage 23 in 3.3 h (was 19 in 3.5 h), Sharpshooter 19 in 3.3 h. The gearless PacingTests pair ends at 13-15 (was ~15; bar now 13).

## Account weapon (2026-12-30)

Weapons no longer drop; every hero wears the account weapon (docs/ACCOUNT_WEAPON.md "As built"). Bot, seed 1, partner
companion, before -> after:

| Path | L40 | L50 |
| --- | --- | --- |
| Assassin | 61 / 8.0 h -> 60 / 7.7 h | 91 / 21.1 h -> 90 / 18.1 h |
| Berserker | 57 / 13.6 h -> 61 / 11.0 h | 90 / 30.4 h -> 90 / 26.6 h |
| Pyromancer | 67 / 10.1 h -> 66 / 9.4 h | 110 / 21.1 h -> 101 / 24.8 h |

`WEAPON` lines: weapon level = hero level at every checkpoint (10/20/30/40), with 60-70 spare ore at L40 (capped by the
hero's level). The first try (ore from stages only) left the weapon at level 10-14 at hero level 30, because early heroes
level faster than they push stages (L30 at stage 18-30): level ups now pay ore too.
