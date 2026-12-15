# Idle Party Quest: release checklist

Rewritten 2026-12-14. This is the ONE list of what is left, for both milestones:
- **Early access**: opens when the current build is published and made public (Season 1 "Unbroken" already counts from
  2026-12-13 12:00 PM ET in `Config/Seasons`). Runs 4 weeks.
- **Official launch**: Sunday 2027-01-10 12:00 PM ET. NO reset (owner 2026-12-14): early access progress and purchases
  are simply kept. The save prefix never changes once players are in.

Details of what is built live in CLAUDE.md (dated entries) and the other docs; this list only says what is still to do.
Older checklist items (playtest, season rollover, DataStore budget, stress test) are done or replaced: see git history.

Legend: **[owner]** only you can do it, **[claude]** I build or check it, **[both]** needs you in the game with me.

## 1. Before early access opens

Decisions (owner)
- [x] [owner] No reset at the official launch (2026-12-14). Refund ledger switched off; the shop notice says progress
      and purchases are kept.
- [ ] [owner] **Clean start for early access?** The `IPQ_` stores hold the playtest data (your Studio heroes, the
      Season 1 Top-% histogram already counts playtest players). Changing `Config/DataStores.Prefix` ONCE now, before
      the first public player, starts everyone (you too) from nothing. After that it never changes.
- [ ] [owner] Season dates: Season 1 "Unbroken" runs 2026-12-13 -> 2027-01-24 (a buffer made for the reset plan),
      then Tidebreak. Keep that, or end Season 1 on launch day (2027-01-10) and start Tidebreak then?
- [ ] [owner] Wish bundle prices (`Config/Premium`): Pet 60 / 540 / 2400, Skill 45 / 405 / 1800 Sunstones are Claude's
      placeholders.

Checks in Studio (claude, muted, test season, never a real hero)
- [ ] [claude] Early access notice on the Sunstone packs tab (never seen).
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
- `Config/Premium.EarlyAccess` Record = false, Redeem = false; `PacksForSale` = true

## 2. First days of early access

- [ ] [owner] One cheap real purchase on the live game; rejoin, Sunstones still there.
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

Nothing resets. Do NOT change `Config/DataStores.Prefix`.
- [ ] [claude] Season dates in `Config/Seasons` as decided in section 1; add Season 3 before Season 2 ends.
- [ ] [claude] Shop notice: remove the "EARLY ACCESS" line (`Config/Premium.EarlyAccess.Notice = ""`).
- [ ] [owner] Pass icons uploaded (`branding/passes/`), publish, final description.
- [ ] [claude] Watch the error log and session lengths for the first days; hotfixes.

## During early access (Claude builds)
- [ ] [claude] Mercenaries replace the auto-scaling companions, for the official launch: plan in docs/MERCENARIES.md.

## Open decisions (owner; none block early access)
- Path change after picking (respec), and what the Subclass Pack should become.
- Gear bag going over its size with lucky finds (`drop.Keep`, "Bag 73/50").
- Berserker reaches L120 far earlier than Assassin (sims 2026-12-09).
- Pets do ~80% of party damage on a maxed account (Ember Drake).
- Ideas for later: lot decorations, world level catch-up, Rookie Race (docs/PERMANENT_PLAN.md), seasons 3+ (docs/SEASONS.md).
