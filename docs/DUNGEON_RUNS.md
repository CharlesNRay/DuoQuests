# Party dungeon runs (roguelite) — design

Owner 2026-12-28: "have players queue into an instance as a party when actively playing ... clear monsters and make
roguelite decisions like beating 1 floor of monsters then select a buff or gain loot ... buffs are tied to the instance,
loot gained or gold found comes out of the instance with the party and loot is individual." They REPLACE the current
10 dungeons (owner: yes). Stages stay the idle loop; runs are the reason to be online.

## The loop

1. **Start.** At the Dungeon Gate (or Battle > Dungeons) the party leader picks a dungeon and presses Start. Every party
   member on THIS server who is in town joins (offline members and companions/mercenaries fill the seats as in a stage
   fight). One run = one dungeon key per player who joins (keys as now, 3 a day; a player with no key can still come
   along and gets no loot, so friends can always help).
2. **Floors.** A run is `Floors` floors (5 to start: 4 monster floors + a boss floor; tier II/III longer). Each floor is
   one fight (the real combat sim, played in the boss arena so everyone watches it live). Health does NOT carry over
   between floors (keeps it simple and readable); what carries over is the run's boons.
3. **Between floors: a choice.** After a won floor every player picks ONE of three cards (30 s, then a random pick):
   - a **boon** for the rest of this run (+12% damage, +15% healing, pet power +20%, "first skill cast each fight is
     free", crit +8% ...; some are class-flavoured), or
   - a **loot card** (a gear piece for your slot with the oldest gear / a bag of gold / Skill Shards / a pet food crate),
     which leaves the run with you even if the party wipes later.
   Boons are per player (my boon helps my hero), so each player builds their own run. One "party card" (shown to the
   leader only, e.g. "Treasure room: +50% loot, harder floor" / "Shrine: everyone heals faster") is offered every 2
   floors: the leader decides, the party sees it.
4. **Lose a floor** = the run ends; everything already earned (loot cards, floor gold) is kept. **Win the boss** = the
   chest: the dungeon's set piece (as now), gold, and a guaranteed Pet Wish on the first full clear of the day.
5. **Rewards are individual**: each player's loot rolls on their own class/slots; gold per floor to everyone who used a
   key. Runs also drop **weapon materials** later (the account weapon, step 4 of the plan).

## Something to do during a fight

Fights stay automatic (it is an idle game), but in a run each player gets ONE active button per floor:
**Rally** — fire the party ultimate now (instead of when it charges), or **Interrupt** — your hero casts its interrupt
the moment you press (useful against boss wind-ups). Pressing it at the right time is the skill expression; doing
nothing still works, just worse. (Needs a sim hook: a timed player action inserted into a fight. Built after the base
loop works; until then floors are plain auto fights.)

## Numbers (first guess, to tune with the bot)

- Floor difficulty = the dungeon's Stage + floor index (as the waves now); boss at Stage + Floors.
- Boons ~+10-15% each; a 5-floor run ends with ~4 boons, so the boss floor is ~+40% on your hero: runs should be
  clearable a little ABOVE what a plain dungeon fight could do, that is the reward for choosing well.
- Gold per floor = today's `GoldPerFloor` (25 clears) split the same way; loot cards ~1 floor's gold each.
- Set pieces only from the boss chest (as now) so set pacing stays where the bot measured it.

## How it is built

- `Shared/DungeonRun.luau` (pure, tested headless): run state `{ Dungeon, Floor, Players = { [userId] = { Boons, Loot,
  Choice } }, Party = { Cards } }`, `Start`, `Offer(rng)` (3 cards per player), `Choose`, `FloorMembers` (applies boons as
  ExtraMods to profile copies), `Finish` (pays loot to real profiles). Boon/card data in `Config/DungeonRuns.luau`.
- `Services/DungeonRunService.luau`: one run per party per server, a small state machine (Lobby -> Fighting -> Choosing ->
  Fighting ... -> Done), floor fights through `StageRunner.Run` + the boss arena push the dungeon uses now, choice
  timeout 30 s, a player who leaves the server keeps what they earned (paid at once).
- Client: `UI/RunScreen.luau` (lobby with who is in, the card pick with a timer, the run summary) + the arena replay.
- The old one-fight dungeon stays as "Quick clear" for players without a party online? -> owner decision. First version:
  runs replace it; a solo player runs with companions/mercs exactly like a party.

## Not in the first version

Cross-server queue with strangers (MemoryStore matchmaking + reserved servers), the active fight button, weapon materials,
leader party cards beyond Treasure/Shrine.
