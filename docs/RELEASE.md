# Idle Party Quest: release checklist

Rewritten 2026-12-14. This is the ONE list of what is left, for both milestones:
- **Early access**: opens when the current build is published and made public (Season 1 "Unbroken" already counts from
  2026-12-13 12:00 PM ET in `Config/Seasons`). Runs 4 weeks.
- **Official launch + real Season 1**: Sunday 2027-01-10 12:00 PM ET.

Details of what is built live in CLAUDE.md (dated entries) and the other docs; this list only says what is still to do.
Older checklist items (playtest, season rollover, DataStore budget, stress test) are done or replaced: see git history.

Legend: **[owner]** only you can do it, **[claude]** I build or check it, **[both]** needs you in the game with me.

## 1. Before early access opens

Decisions (owner)
- [ ] [owner] **Reset at the official launch.** The early access notice in the shop says heroes and wishes reset at
      launch and Robux purchases come back (refund ledger, `Shared/EarlyAccess`). Roblox's rule on re-granting
      purchases after a progress reset is NOT confirmed. Check it BEFORE anyone pays. If re-granting is not allowed:
      keep early access progress (no new Prefix at launch) and Claude changes the notice.
- [ ] [owner] Wish bundle prices (`Config/Premium`): Pet 60 / 540 / 2400, Skill 45 / 405 / 1800 Sunstones are Claude's
      placeholders.

Checks in Studio (claude, muted, test season, never a real hero)
- [ ] [claude] Early access notice in the shop, and a pack purchase writing the ledger before granting (never seen).
- [ ] [claude] Boss bar end text "your party dealt X%" (own ScreenGui `IdlePartyBossBar`, not seen after the fix).
- [ ] [claude] Battle number colours by class, Settings > Ally / Pet damage numbers, joining a fight already running.
- [ ] [claude] Build talents (execute / control / debuffed damage, kill heal, reflect) and DoT talents in a fight.
- [ ] [claude] Guild: kill rewards claim, guild wish (1 mark), daily mission bonus.
- [ ] [claude] Ranks screen tabs: Season points, All-time stage, All-time level, class boards.
- [ ] [claude] Balance re-run after build talents and `NumberScale` 1 (class sims, `tools/sim/abl.sh` / `balance90`):
      no class far ahead or stuck.

Publishing (owner, at the keyboard)
- [ ] [owner] Publish the latest build (File > Publish to Roblox). Commits from 2026-12-12 on are not published yet.
- [ ] [owner] Content rating questionnaire, Manage audience / make Public, description + thumbnails.
- [ ] [owner] Devices: Computer only until a real phone test (section 2).
- [ ] [owner] Logo for the main menu (optional; `Config/Branding.LogoImage` takes a DECAL id).

Config as it must be during early access (claude checks before each publish)
- `Config/DataStores.Prefix` = "IPQ_"
- `Config/Premium.EarlyAccess` Record = true, Redeem = false; `PacksForSale` = true

## 2. First days of early access

- [ ] [owner] One cheap real purchase on the live game; rejoin, Sunstones still there; ledger row written.
- [ ] [both] Live save check: play 5 min, leave, rejoin; join a second server, nothing lost.
- [ ] [both] Two real accounts: party by code and by join request, invite across servers, guild + chat + gift,
      duel, headshots on the HUD and battle card.
- [ ] [claude] Read the playtest log every day (📝 Feedback > Read log: feedback, errors, session lengths), fix, push.
- [ ] [both] Pacing with real players: is the slow upgrade loop fun? First 10 minutes: can a new player find their way?
- [ ] [owner] Real phone / tablet test, then turn on Phone + Tablet in Devices.
- [ ] [both] Sound: music vs effects loudness, boss music switching, the wish sounds.
- [ ] [both] Purchases: each pack and both passes live; the Robux shown in our Store matches (Managed pricing drifts).
- Watch: "DataStore request was added to queue" in live logs; a full 16-player server (phones not measured).

## 3. Official launch, Sunday 2027-01-10 12:00 PM ET

Only after the reset decision in section 1. If early access progress is KEPT, skip the Prefix, Redeem and Record steps.
- [ ] [claude] `Config/DataStores.Prefix` -> "IPQL_" (ONCE; never change it again).
- [ ] [claude] Season dates: Season 1 1799600400 -> 1802019600 (2027-01-10 -> 02-07), Season 2 1802019600 ->
      1804438800 (`Config/Seasons`).
- [ ] [claude] `Config/Premium.EarlyAccess` Redeem = true, Record = false (each player's first load pays the ledger once).
- [ ] [claude] Shop notice text for launch (no more "early access").
- [ ] [owner] Pass icons uploaded (`branding/passes/`), publish, final description.
- [ ] [claude] Watch the error log and session lengths for the first days; hotfixes.

## Open decisions (owner; none block early access)
- Path change after picking (respec), and what the Subclass Pack should become.
- Gear bag going over its size with lucky finds (`drop.Keep`, "Bag 73/50").
- Berserker reaches L120 far earlier than Assassin (sims 2026-12-09).
- Pets do ~80% of party damage on a maxed account (Ember Drake).
- Ideas for later: lot decorations, world level catch-up, Rookie Race (docs/PERMANENT_PLAN.md), seasons 3+ (docs/SEASONS.md).
