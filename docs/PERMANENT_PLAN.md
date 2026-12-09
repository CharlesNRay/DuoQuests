# Heroes stay forever (plan, 2026-12-09)

Owner decision 2026-12-09: do what Ulala does. Heroes are never wiped. A season becomes an **event on top of the
game** (season boss, season twist, season pass, season board, prize aura). New players get a **Rookie Race** for
their first 14 days. Nothing here is built yet.

## Does balancing go away?

Partly. What goes away: carry-over rules (what a hero keeps at a switch), Pet Feast removal, the "fair restart"
problem, and tuning everything to fit inside 4 weeks.

What gets **more** important:
- **Mistakes stay.** With wipes, a too-strong skill or a gold leak was cleaned up in 4 weeks. Now it stays in every
  save for good, and a nerf takes away something players already have (that feels worse than never having it).
- **Pacing has to last months, not 4 weeks.** Today a 24/7 bot reaches stage ~184-247 and level ~105-111 in 28 days.
  Kept forever, that runs out of game fast.
- **Numbers keep growing.** The number display stops at Qi (10^18); after months, gold and damage go past it.
- **Newcomers months later** meet veterans thousands of stages ahead. They need catch-up that does not run out.

So: less rule-making, but each number change must be thought through for the long run. The sim already runs long
(`ONLINEH`, `DAYS`); we just run it for 90-180 days instead of 28.

## What stays forever (all of a hero)

Level, XP, gear, bag, gold, skills, skill slots, passives, talents, Ascension, path, pets and pet levels, frontier,
map rewards claimed, runes, consumables, bestiary, mastery. In code the hero still lives in `profile.Season`
(renaming it would touch hundreds of lines for nothing); `Season.SeasonId` just means "last season this hero saw".

## What each season brings and takes back (the event part)

| Part | Each new season |
|---|---|
| Season boss | new boss; unclaimed rewards still paid at the switch (`Bosses.settle`, kept) |
| Season twist (`Mechanic`: Bonds, Tides...) | the old twist switches off, the new one starts |
| Season pass | new pass, level 0, new claims (premium pass bought per season) |
| Season board + prize aura | new board (see below), Top 20% get the aura |
| Relics in town (`Season.Relics`) | hidden again, found again for the season's Wishstones |
| Market "once per season" items | buyable again |

Open questions for the owner on the twists:
- **Bond levels (season 1):** keep them after the season as a smaller permanent bonus, or reset? Suggestion: keep the
  titles, drop the bonus.
- **Tide attunement (season 2):** only exists while Tides runs; nothing to keep.

## Season board: what does it rank?

Today the board ranks the furthest stage and highest level. With no wipes a player from season 1 wins every season,
which is the same problem as before. Proposal:
- **Season board = season points.** Points come from season activities only: season pass XP (from daily and weekly
  quests, capped per day), season boss damage tiers, the season twist's own goals. Capped per day, so a newcomer
  who plays every day can reach the top 20% too. The prize aura and the Top % brackets use this board.
- **All-time boards** (furthest stage, per class): kept forever, for bragging, no season prize.
- **Rookie board** (below).

## Rookie Race (first 14 days of an account)

- Counted per **account** (first visit ever), not per character, so an extra character does not restart it.
- Weekly groups: everyone whose first visit falls in the same week (Monday to Sunday, UTC) races together, on all
  servers (one OrderedDataStore per week, same budget rules as LeaderboardService).
- Board = highest stage cleared in a party of rookies only (companions count as rookies). A rookie in a veteran's
  party still gets the boost and milestone rewards, but does not move up the board.
- Milestone rewards on days 5, 10 and 14 by stage reached (Wishstones, skill wishes, a pet wish).
- Top 3 of each week: title "Rookie Champion" + a cosmetic. Small, since alt accounts can enter.
- Boost while racing: extra XP and gold (start x2, tune with the sim).
- No rookie-only paid pass at first.

## Catch-up that never runs out: "World level"

The Rookie Race helps for 14 days; a player who starts in month 6 still meets veterans at stage 2000. Ulala and most
idle games use a server or world level:
- Every day the game works out the **typical frontier** of active players (the median from the all-time stage board).
- Heroes below it get extra XP and gold, more the further behind they are (e.g. up to x3 at half the typical stage),
  fading to nothing when they reach it.
- Leading players get nothing extra, so it cannot be farmed.
This also helps a returning player and an alt.

## Long-term pacing (needs the owner's targets)

Proposed shape, to check with 180-day sim runs:
- **Level 120 in about 3 months** of steady play (now ~5 weeks for a 24/7 bot); Ascension after that, no cap (exists).
- **Frontier keeps moving but slows:** quick in week 1, a few stages a day after a month. The worn-down stage rule
  (no stage longer than a day or two) stays, so nobody is stuck for good.
- **Content cadence:** each season adds something to the permanent game too (a new zone set or dungeon, 2 new pets,
  new skills), not only the event.
- **Numbers:** extend `NumberFormat` past Qi (aa, ab, ... or Sx Sp Oc No Dc), check nothing overflows at stage 5000.
- **Gold:** sinks must keep up over months (upgrade caps, Ascension, pet gear); the bot's `GOLD` lines over 180 days.

## What changes in code

Remove or turn off:
- `SeasonRollover`: no more fresh hero. It becomes "season start": reset only the event parts (table above), keep the
  history row, season mail and the "new season" card (new text: the new boss, twist and pass).
- `Config/Seasons.Carry` and the Pet Feast removal + last-week warning (built 2026-12-08): no longer needed.
- `Party.EnsureSeason` / `RestartGhosts`: party frontier and ghosts no longer restart.
- Kicking online players at a switch: still needed once (the event parts change), keep it.

Change:
- `Leaderboards` / `LeaderboardService` / `SeasonResultsService`: season points board + all-time boards.
- Season pass and quests: already per season; check nothing else reads `SeasonId` as "this hero is new".
- Tests that expect a wipe (`SeasonRolloverTests` and others) get rewritten.

Add:
- Rookie Race (`Shared/RookieRace`, a weekly board, milestone rewards, boost, a small page).
- World level catch-up.
- Season points.

Saves: no real player has a save yet (the playtest does not carry into launch), so no migration is needed.

## Order of work

1. Stop the wipe: season start resets only event parts; remove Carry / Pet Feast rules; party no longer restarts.
   Tests. (small)
2. Season points board + all-time boards; Top % and prize use season points. (medium)
3. 180-day sim runs, then new long-term pacing (levels, frontier, gold) and the number display. (medium, mostly tuning)
4. World level catch-up. (small)
5. Rookie Race. (medium)
6. Docs: SEASONS.md, BALANCE.md, CLAUDE.md. Studio check of the new season card, boards, Rookie page.

## Decisions for the owner

1. Season board ranked by season points (proposal) or something else?
2. Bond levels after season 1: keep titles only (proposal), keep everything, or reset?
3. Pacing target: level 120 in about 3 months of steady play?
4. World level catch-up: OK to add?
