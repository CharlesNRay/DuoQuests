# Idle Party Quest (formerly Duo Quest) — notes for Claude Code

Renamed 2026-11-23: only player-visible text says Idle Party Quest (menu title, town gate, tutorial). 2026-11-24 (before any real player had a save): internal names renamed too. Instances/remotes `IdleParty*` (e.g. `IdlePartyRemotes`), sound groups and lighting `IPQ_*`, every DataStore `IPQ_*` (`IPQ_PlayerData`, `IPQ_Parties`, `IPQ_PartyCodes`, `IPQ_Guilds`, `IPQ_SeasonBoss`, `IPQ_Playtest`, `IPQ_SeasonResults`, `IPQ_SeasonHist_S<n>`, `IPQ_Leaderboard_S<n>_*`), log prefix `[IdlePartyQuest]`. Do NOT rename DataStores again once the game is live (that loses every save). Repo/folder and place file are still called DuoQuest(s). SEEN in Studio 2026-11-24: boots, new character, fights run. SEEN in Studio 2026-11-23: menu title "IDLE PARTY ⚔ QUEST" fits, gate reads IDLE PARTY TOWN; tutorial welcome card seen too.
- **Main menu 2026-11-23** (SEEN in Studio): menu battle is 4 heroes (Warrior in your avatar, Mira, Ilsa, Wren), fights retuned to stage 9-13
  (the old ones wiped in 1 s); the menu is centered on big screens (UIScale grows around the middle, Body is now anchored 0.5);
  title centered by text width. **Extra Character Slots** Game Pass (`Config/Premium.Passes.CharacterSlots`, 149 R$, `Characters.Max(profile)`
  2 -> 4): a locked card on the menu sells it ("coming soon" until the id is set), also listed in the Store; Test cheats "Toggle +2 char slots".
  Back to the menu from in-game: Settings (⚙️) > "🏠 Main menu" (SEEN in Studio; CONTINUE returns, fights keep going). Boss name tags
  (world/season boss) have MaxDistance 400: they are AlwaysOnTop and showed through everything, even over the menu.
- **HUD size + headshots 2026-11-23** (HUD size SEEN 2026-11-24): Settings "HUD size" 70-130% scales only the HUD layers
  (`hud:SetScale`, Chrome/Combat stretched by 1/scale) and the combat log (`LogLayer`, shorter at bigger sizes); panels keep
  the fit scale (panels taller than RefH 400 get cut off: Settings is 620 x 392). Saved as `Permanent.Settings.HudScale`; HUD portrait shows your Roblox headshot with the level in a
  corner chip; party rows show real players' headshots ringed in class colour (companions keep the class dot).
- **Homes street + Market ring 2026-11-24** (SEEN in Studio, with 3 fake teams run from the command bar): lots stand on both
  sides of a street from the plaza (`World.HOMES_STREET` angle 145, pairs at 162 / 234, lateral 39), fronts facing the street,
  so none hides behind another (the 2 x 2 block did). Slots 5-8 later continue down the street through a new wall gate.
  Each taken lot has an owner sign at its street edge, side-on so you read it walking by ("X's home" / "with ..."; Arenas
  `makeOwnerSign`); open lots' signs stand the same way. Fight back strip `World.APRON_DEPTH` 12 (was 24). Arenas are CFrames:
  `World.ArenaOrigin` returns a 4th value yaw, `Arenas:OriginOf` a CFrame, `Scene.Frame` (place fight things with
  `scene.Frame * ...`, not `Origin + Vector3`), BattleCamera takes a CFrame. Shops stand in a ring round the Market square
  (`PlazaSpots.X.Market` = angle, `World.MARKET_RING` 34, `World.ShopLook`), maypole + bunting in the middle.
- **Biomes + backdrops 2026-11-24** (SEEN in Studio via a 20-scene gallery built from the command bar): 20 zones now (stages
  1-200, then loop). 101-200 are elemental/magical: Stormspire (lightning flashes), Tidal Deep, Phoenix Pyre, Glowshroom
  Hollow, Aurora Wastes, Astral Expanse, Void Rift, Radiant Sanctum, Slime Meadows (owner idea; boss = Rainbow Slime via
  `Config/Zones` `Boss`, a crowned rainbow-cycling slime), Arcane Archive. Backdrops are silhouettes from
  `client/Battle/Backdrops.luau` (zone `Backdrop` style: wedge-ridge mountains with caps, hills with trees, mesas, volcano,
  ruins, floating islands, crystals...; `fx` "Bolt"/"Wave" animate in `Scene._update`); puffy clouds (`NoClouds`, `CloudColor`).
  Zones 11-20 have their own monsters (`Config/Stages.ZonePools` 11-20, 30 new enemies) and bosses (`Config/Zones Boss`):
  Thunder Titan, Leviathan, The Phoenix, Elder Mycelid, Frost Wyrm, Astral Watcher, Void Herald, Solar Archon, Rainbow Slime,
  Arcane Lich (existing body shapes + new Look extras Material / Transparency / Glow, applied in `Models.Enemy finish`;
  existing enemy abilities only). Battle view tints the sky per zone (`client/Battle/ZoneLighting`: zone ClockTime + Haze,
  night zones get a brighter fill + exposure; Clear on leaving battle view). SEEN in Studio with command-bar demo fights.
- **Mastery talents 2026-11-24** (SEEN in Studio: locked row at L80, open at L100): 4 talents x 10 ranks open at level 81
  (`Config/Talents` Unlock/Mastery): Onslaught (DamageDealt), Fortitude (DamageTaken -1.2%/rank), Party Spirit (Mode "Party":
  ranks of everyone in the fight add up, +0.5% Attack and Health per rank for the whole party, `StageRunner.NewParty`,
  ghost snapshots carry `PartySpirit`), Fortune (Mode "Reward": +2% gold and XP per rank in `Progression.ApplyClear`).
  Talents panel is 660 x 392 (RefH is 400: taller panels get cut off).
- **On Roblox 2026-11-24**: the owner used Save to Roblox; the experience is "Idle Party Quest" (private), Studio API access ON
  (saves now persist between Studio runs). Ctrl+S in Studio now saves to Roblox, not only the local .rbxl.
- **Wish sounds 2026-11-24** (all 12 ids load in Studio; nobody has listened yet): `Config/Audio` Wish* + `UI/WishAnim`
  (fall, charge pitched by best rarity, burst, flip per card, ding Rare, chimes Epic; Legendary = music duck + heartbeat +
  drum roll, boom + orchestra hit, NEW adds harp + fanfare). `Sound.Play` returns the Sound, `Sound.Stop`, `Sound.Duck`.
- **8 lots + overflow 2026-11-24** (SEEN in Studio: the PLAYER HOMES gate and lots 5-8 outside it): `World.MAX_LOTS` 8,
  `MAX_PLAYERS`/`LOT_LIMIT` 16 (Roblox Max Players 16; owner's pick). Pairs 1-2 inside the wall, from pair 3 the street goes
  through a wall gate (`TOWN_WALL.Gates` angle 145, `HOMES_STREET.Outside/OuterFirst`); `World.OuterGround` = grass strip
  under lots 5-16 (WorldService). Lots 9-16 exist only while used; `Hub.SetLots` runs an OverflowStreet piece out to them
  (not seen). Party max stays 4.
- **Welcome back + expeditions 2026-11-24** (welcome card SEEN in Studio by the owner and Claude; the camp sign and Battle dot NOT seen): solo players now earn AFK too (`Party.OpenSession`
  needed 2 members, so a solo player with companions got nothing while away); `UI/WelcomeBack` card after the menu shows
  `state.LastClaim` (AFK + stages the party cleared, `claim.At` = show once) plus what waits (expedition back, daily chest).
  Expedition back: `Town.SetExpeditionReady` sign over the Expedition Camp (studs-sized, MaxDistance 700) and a dot on
  the HUD Battle button (`extra.UpdateExpeditionReady`, rechecked every 5 s).
- **Phone + tablet pass 2026-11-24** (SEEN in Studio's Device Simulator, iPhone 7 / iPhone XR / Redmi Pad): `Kit.Touch`
  (touch and no keyboard; in Studio a touch screen alone, since the simulator has a keyboard). Main menu was never scaled
  (Render's Kit.clear destroyed the body's UIScale) -> fixed, slot cards also shrink to fit narrow screens. Touch: HUD
  size defaults to 1.2 (unless saved), Plaza/Home join the dock's left end (the stick owns the bottom-left), the combat log
  sits 70 higher and shorter (jump button), battle view uses the compact layout (stage card top-right, map card hidden,
  watching bar under the party list). Device Simulator: Test menu > Device Simulator (only in Edit mode).
- **Hide HUD 2026-11-24** (SEEN in Studio; the narrower corner stage card NOT re-seen): also hides the small buttons under
  the map card except 📝 Feedback; the stage card + fight timer move to the top-right corner (192 wide) and the watching bar
  (Log / Show HUD / Stop) to the bottom-left (`Hud:SetHudHidden`). Battle card is also a fixed panel top-left in battle
  view and at your own lot (`Arenas:SetScreenParent/Focus`, on the log layer); world cards MaxDistance 160.
- **Battle card 2026-11-24** (SEEN in Studio): the card over each lot (`Arenas` makeCard/fillCard) = header (zone, big STAGE,
  red BOSS), HERO | LV | CLASS | PET columns, headshot ringed in class colour (class dot for companions), "ghost" tag;
  raised to y 24 so damage numbers pop below it. Mockup: `branding/mockups/arena_card.png`.
- **Overnight balance + icons 2026-11-25** (tests green; Effects view, pin, skill/passive/talent icons SEEN in Studio):
  late-game runaway fixed (`Config/Stages.LateGrowth` 0.8%/stage past 80, `Config/Gear.PercentSoft`), fights last longer
  (`Config/Stages.FightLength` health 2.4 / attack 0.7, `Economy.FightPay` 1.4), every icon unique (`Config/IconLooks`,
  GENERATED by `tools/icons/icons.py`, which checks duplicates and that each glyph is Unicode emoji <= 12; run it after
  adding a skill/status/pet/passive/talent/rune/item), combat log Effects view + 📌 hold (`StatusText`), Simulation
  `Metrics` + bot METRIC lines + `tools/sim/report.py` / `classreport.py` (class report). Symbols that render as boxes in
  Roblox: ✦ ✧ ➶ ✕ (checked in Studio; ▲ ▼ ★ ☆ ✓ ✚ ● ☐ ☑ render).
- **Slow pacing + collections 2026-11-25** (tests green, NOT seen in Studio): owner wants a slow upgrade loop (upgrade,
  push a few stages, wait). `Economy.LevelPace`, `Config/Stages.LateGrowth.Bands` (1.8% from 25, 0.5% from 70), stage 61
  step removed, boss Enrage softened. Bot `LOOP` lines measure it. `NumberScale` 100 (was 10). Damage numbers by who hit
  whom (`Replay`, your hero gold). Bestiary (`Shared/Bestiary`, `Permanent.Bestiary.Kills`) and Class mastery
  (`Shared/ClassMastery`, `Permanent.Mastery`), screen `UI/CollectionScreen` (dock 🏅).
- **Roles, skill purposes, long fights 2026-11-26** (tests green, NOT seen in Studio): owner rules in docs/BALANCE.md
  "Roles" / "Skills: one job each" (primary role strongest; every skill that is not the best of its class + category has a
  second purpose; damage paths good at single AND area). Tools: `tools/sim/roles.py`, `runners/skillrank.luau`,
  `runners/skillaudit.luau`. Fights ~3.5x longer (`FightLength` 8.4 / 0.45, timers 200/300 s, `FightPay` 4.3).
- **Boss traps + flat daily 2026-11-26** (tests green, NOT seen in Studio): stage bosses get `Config/Stages.BossFightLength`
  (health x1.3, attack x0.8): longest boss wait 60 h -> 4.5 h, same mean frontier (BALANCE.md "Boss traps"; bot `BOSSWHY`
  lines). Daily login gift is flat gold per streak day (10K..40K, `Config/Daily` Gold), no frontier scaling (owner).
- **Season rollover 2026-11-27** (SEEN in Studio with the test cheat: card, level 1, stage 1, reward claim; no live switch yet): `Shared/SeasonClock` (current season = newest
  `Config/Seasons` entry whose StartsAt passed; never cache the id; `CurrentSeasonId` is gone), `Shared/SeasonRollover`
  (DataService runs it on load: every character restarts, Permanent + `Config/Seasons.Carry` kept, SeasonHistory rows,
  `Permanent.SeasonNews` card via WelcomeBack + Celebrate, handler `SeenSeasonNews`). Season prize Wishstones claimed
  before the switch wait in `Permanent.SeasonRewards.CarryWishstones`; claimed ledger uses string keys. Online players
  are kicked at a switch (Main.server). Test cheats "Start next season" = `SeasonClock.StartNext`: memory only, real
  DataStores untouched (`SeasonClock.IsTest`) and DataService keeps the stored profile while it is on.
- **DataStore budget 2026-11-27** (tests green, NOT seen live): LeaderboardService reads 3 boards a minute in turn
  (GetSortedAsync budget checked, `READS_PER_REFRESH`/`RESERVE`), follows the season (stores rebuilt, old scores
  forgotten, no writes after a season ends); SeasonResultsService only reads the boards (LeaderboardService writes them)
  and counts each player once in the Top-% histogram via `Shared/SeasonHistogram` (`Permanent.SeasonHist`).
- **Stress test 2026-11-27** (SEEN in Studio): Test cheats "Stress test" row (client-only, `client/Battle/StressTest.luau`)
  fills free lots with fake parties and prints `STRESS` lines; Arenas caps neighbour fights at 6 (3 touch/low gfx);
  Apply/Hub.SetLots skip unchanged lots; PartyService loop yields after 20 ms; `tools/sim/fightbench.sh` times fights.
  Studio command bar DataStore/HttpService commands pop a "Dangerous Command" dialog (Continue once).
- **Gold + Bonds 2026-11-27** (tests green, 55 suites, NOT seen in Studio): pet food only at the Pet Store (gone from
  the Market and the Merchant); gold grows slower past stage 40 (`Economy.GoldCurve` SlowFrom/LateGrowth); gear upgrade
  cap grows with hero level up to +30 (`Gear.MaxUpgrade`, Blacksmith shows it); bot `GOLD` lines (BALANCE.md "Gold
  sinks"). Season 1 `Mechanic = "Bonds"`: `Shared/Bonds` + `Config/Bonds`, `Season.Bonds[heroKey]` (user id, or
  "c:Name" for companions), bonus via `member.BondMods` in `Party.OnlineTick` -> `StageRunner.NewParty` (stage fights
  only, not boss/dungeon), Party screen "💞 Bonds" tab, Fight push `BondUps` notice, titles at 5/10. Ideas for later
  seasons: docs/SEASONS.md. Owner: playtest does not carry into launch; first season 4 weeks.
  Later the same day (NOT seen in Studio): gear upgrades move to the replacing piece (`Gear.MoveUpgrade`, compared on
  `Gear.BaseStat`), upgrade value halved (+5%/level, +1.5% past +10); Berserker crit +2% (was +5%); bonds from away
  wins at 5% speed (`Config/Bonds.OfflineShare`, paid in `Party.Claim`); season 1 = "Unbroken": boss The Oathbreaker
  (`Config/Seasons` Boss -> `Bosses.SeasonCfg`, BossService builds shackles/chains/cracks, arena enemy `Oathbreaker`),
  prize Kindred aura for the Top 20% (`Config/Seasons` Prize, two orbiting ribbons in CosmeticsVisuals).
- **Party save fix 2026-11-27** (tests green, NOT seen in Studio): `PartyCore.SaveProgress` never saved `Companions`,
  `UltimateId` or `Farm`, so after a rejoin the away fights ran a solo player's hero ALONE (owner's Rogue farmed stage 25
  with frontier 51), away bond XP was 0 and companion skill edits / the picked ultimate were lost. Now saved;
  `Party.OpenSession` rebuilds missing companions for old records. Join log prints `away: N fights, bond XP`.
  Seen in Studio: Party > 💞 Bonds tab (companion rows, "2 / 60 wins" tooltip).
- **Overnight 2026-11-28** (tests green, 56 suites; SEEN in Studio unless noted): away fights pay bond XP (log
  "away: 107 fights, bond XP 8.1 with 3 hero(es)", away stage 61 not 25); Bonds tab + tooltip in bond XP; Blacksmith
  "+29" cap line; Pet Store food + "bag full" crate note (note NOT re-seen); Merchant has no pet food; season boss faces
  the town, head on body, legs (`BossService.buildColossus`), rebuilt on a season switch; Kindred + Tidebound auras.
  Companions get their owner's talents by role + bestiary, no Party Spirit (`Party.followOwner`); late growth past 70
  0.9% (BALANCE.md "Companion talents"). Season histogram undoes moves of players who left mid-write. Every DataStore
  name = `Config/DataStores.Prefix` .. name (change ONCE at launch). Season 2 "Tidebreak" (PICKED 2026-11-28, now `Config/Seasons.Seasons[2]`, placeholder dates) (Elemental Tides,
  `Shared/Tides`, `Config/Seasons.Drafts[2]`: only the "Start next season" cheat runs it; boss The Maelstrom, prize
  Tidebound aura; Season screen tide card + map card note SEEN). New season clears the party Farm flag. Gear bag can
  exceed its size with lucky finds (`drop.Keep`, "Bag 73/50" seen): not changed, owner to decide.
- **Tidebreak attunement 2026-11-28** (tests green, NOT seen in Studio): spotlight gone; every zone's monsters have an
  element while Tides is on (`Tides.StageEnemies`), skills attune per skill (`Season.Attune`, snapshot `GhostAttune`,
  handler `Attune`), circle in `Combat/TideMatch` (Simulation DealDamage, Damage event `TideHit`); Maelstrom
  `TideCycle` (TideShift events + TideSurge); client `Battle/TideLook` (tint/aura/orbs), combat card chip in Hud,
  Skills screen attune row. Void is monster-only (players: `Config/Tides.Attunable` Fire/Storm/Frost). Element glyphs 🟠 🔵 ⚪ 🟣 (Emoji 12, not yet seen rendering). BALANCE.md "Tidebreak attunement".
- **Playtest fixes 2026-11-28** (tests green; SEEN in Studio: blank game fixed, character switch/delete, Market
  prices, premium confirm, ultimate text, gems pill): party progress is per character (`Party.HeldSlot/SwitchCharacter`,
  `CharStash`, stable `Slots[i].Key`; a deleted character's ghost counts as "gone"), character delete (main menu 🗑),
  `NumberFormat.Short` no longer eats whole-number zeros (190K showed "19K"), drops wear into empty slots
  (`Gear.WearIfEmpty`/`FillEmpty`), a loss-hold retries the frontier after 12 wins (`Party.AUTO_RETRY_WINS`), Market
  prices fixed, Sunstone packs view-only (`Config/Premium.PacksForSale`), level 90 Advanced Class Pack, walk speed 32,
  flying pets hover (NOT re-seen after lowering them). The Studio command bar is multi-line: press its Run button.
- **Path split 2026-11-29** (tests green, 57 suites; NOT seen in Studio): a path closes the other style's class skills and
  passives and opens its own: `Config/PathContent` (merged into Abilities / Statuses / Passives / Subclasses / Classes at
  require time; `Paths[id] = { Closes, ClosesPassives, Skills, Passives }`), `Subclasses.Closed/ClosedPassives/PassiveIds/
  CleanLoadouts`, `Skills.Pool(class, path)` and `Passives.Pool(class, path)` follow the path, loadout checks take the path.
  6 new skills + 4 new passives per path (12 paths), icons via icons.py (388 glyphs, emoji are nearly used up: image icons
  are the next step), Skills screen "Closed by your path". New sim stats PetHaste, PetLifesteal, PetBleed, OpeningStrike,
  BackRowDamage, PetDamageTaken (Hunter's Mark -> Hunted); Damage effects with `PetHit` count as pet hits. Beastmaster:
  2nd pet slot free and that pet fights (PetSlot 2 events, `Replay` Pet2). Prototypes: `branding/mockups/path_skills.html`,
  `talent_tree.html`. Party: Find & invite tab + invite card (NOT seen). Expeditions are per character (`Season.Expedition`).
- **Join requests 2026-11-30** (SEEN in Studio, 2-client local test: Ask to join, "Your requests" pending + Cancel,
  board row "⏳ Pending", host's "Asking to join your party" with Accept/Decline, accept -> joined at once): board parties
  are no longer joined directly (owner). MemoryStore map `PartyRequests` ("p:<partyId>" waiting list, "u:<userId>" sent,
  3 days, 3 out at once); only the host (`Record.Members[1]`) answers; an accepted request becomes an `Approved` invite
  that `PartyService.JoinApproved` takes up when the asker is online and solo (minute loop). Handlers `PartyRequestJoin/
  Cancel/Answer` (JoinListed is gone). Codes and invites still join directly. NOT seen: cross-server accept.
  The Studio board shows the owner's REAL parties: never click those.
  Later 2026-11-30 (SEEN in Studio, 2 clients): red dot on the host's Party button while requests wait
  (`PartyService.PendingRequests` -> `state.Party.Requests`, a per-party count cached on every read/write, no
  MemoryStore read per GetState); the open Find & invite list reloads on a request notice; Decline works; welcome back
  card shows once per visit (`welcomeAt`, joining a party no longer brings it back). Companion ids are now -1001..-1003
  (`Party.COMPANION_ID`, old saves renumbered by SyncCompanions): Studio's local test players (-1, -2) fight fine now.
  The asker's notice after an answer now also reloads their list (NOT re-seen; before it showed a stale "pending").
  Same run SEEN: party ultimate (Sanctified Charge) fires in a world boss fight; flying pet (Ember Drake) hovers at
  shoulder height; VIP second pet (Colossling) walks on the hero's other side. NOT seen: loss-hold auto retry after 12
  wins, pet jitter (stills only). All 309 image icons approved by moderation 2026-11-30 (owner: publish + restart).
- **2026-11-30/12-01 batch** (tests green, 57 suites; NONE seen in Studio unless noted): StatCalc starts stats where
  Simulation does (`StatCalc.STAT_DEFAULTS` = `Simulation.STAT_DEFAULTS`; Guardian's Oath zeroed a Guardian's
  HealingTaken, Kindling a Pyromancer's MagicalDamageDealt since the path split; PassiveUltimateTests guards every
  passive). Companions equip passives like a player and show a real IP (`Power.Companion`); owner rule: companions a
  bit weaker than a real player but close, no real-player bonus (L80 gap ~20 stages). Sand Serpent neck spin fixed
  (`Creatures.Build`: animated roots get a still Anchor). Wishing Tree: one skill wish "Arcane" (no Commons); pet
  wishes are banners `Blaze` (Ember Drake + Moonlynx) and `Lights` (Aurora + Stormhorn), a Legendary pull is one of the
  banner's two (`Config/Wishing` Featured), banner cards show the pets in 3D (`Screens` bannerPet), Wish panel 392 tall.
  New Legendaries Moonlynx (shape Lynx) and Stormhorn (shape Stag), petrank +53% / +45%. Character slots up to 6:
  `Passes.CharacterSlots2` (299 R$, GamePassId 0 = coming soon), main menu pages slot cards 3 at a time. Class picker
  strengths radar (`Config/PathRatings`, no numbers; hover a path card to overlay it). Prototype
  `branding/mockups/path_prototype.html` (all 12 paths: L30 tutorial with radar, talent trees, skills + wish pool, real
  icons); `.claude/launch.json` "mockups" serves it on :8765 (big file: the browser pane will not open it from disk).
  STUDIO CHECK QUEUE: serpent in Sunbaked Dunes, Wishing Tree banners (3D pets, scroll, pool shows only featured),
  skill wish card, main menu slot pages + arrows, class picker radar + hover, new pets following (Lynx/Stag models).
- **2026-12-01 night** (tests green, 57 suites). SEEN in Studio (2 local clients): gear lock star + Merchant "Sell all
  unlocked" (two clicks; KeepScroll fix), Settings > Town tasks + tracker x, Skip fight (top middle) -> results, dungeon
  and expedition reward lines (`Activities.DungeonRewards/ExpeditionRewards/RewardText`), Rune Carver gold rolls (roll,
  Keep new / Discard, old stones still carve; `Runes.RollOnItem/ChooseRoll`, `Config/Runes.Roll`, stone drops off),
  rebuilt pets (`Models` oval() = sphere-mesh blocks: a Ball part is always round; Moonlynx Lynx, Stormhorn Stag, Drake,
  Aurora shapes; PetFollower stands the model's lowest point on the ground), pet icons/banners/wish cards use
  `Models.PetViewport`, banner pets turn + detail card (drag to rotate, stats, skill numbers), guild create (auto-accept,
  min level, min IP), raid tiers (tier 1, 2 battles/day, 34M of 208M per battle at L59). NOT seen: invites (test ids),
  leader handover card, empty-guild expiry, guild daily missions, FrostWeaver in a fight, the "Player Arenas" sign.
  Also: quests are per character (`Season.Quests/WeeklyQuests`), FrostWeaver = Frost Charges + skill speed (L100 stage
  125-133, was 111), companion passives, `StatCalc.STAT_DEFAULTS` fix (Guardian's Oath, Kindling), Sand Serpent anchor.
  Studio guilds live in memory (GuildService skips the DataStore in Studio). Client command bar: Window > Script >
  Command Bar in a client window (Run button; Enter only adds a line); the Wishing Tree prompt is at (117, 9, -77).
- **Dungeon sets 2026-12-02** (tests green, 57 suites; NOT seen in Studio: Studio access was not granted): sets only
  drop from dungeons (docs/SETS_PLAN.md "As built"). 10 dungeons (6 new, stages 45-95), each with its own set
  (`Activities.Dungeons` SetId); full clear = 1 set piece, daily first full clear = 1 more; gold per floor 18 -> 40
  clears. 5 set slots (Weapon/Helmet/Armor/Pants/Boots), bonuses at 2/4/5 (Bonus2/Bonus4/Bonus5), second stat per set
  + slot (`Gear.SecondOf`, `SecondShare` 0.5), `RarityMult.Set` 2.6, Equip best edge x1.25; old set rings/amulets ->
  Epic. Sim bot now runs 3 dungeons a game day (`SETS` lines): L40 frontier ~44-57 -> 48-65, 6.7-9.3 h (was 8.6-11.1 h),
  mostly from dungeon pet wishes + gold the old bot never took. Later: dungeon tiers II/III (+100/+200 stages,
  `Activities.ListFor` shows the top open tier per dungeon), set main stat = best rarity at its power (`Gear.SetMult`),
  bot picks the hardest dungeon ~8 stages under its frontier. Pacing fix: dungeon gold 25 clears/floor, set pieces at
  dungeon Stage + 5 (`Activities.SetPowerBonus`): L100 frontier ~152 (old code with dungeons ~143). `abl.sh` PATCH env
  edits one run's copy (`PATCH='Activities.luau:s/A/B/'`) to try config values without touching src.
- **Worn-down bosses + Sharpshooter 2026-12-02** (tests green, NOT seen in Studio): each loss to the frontier boss takes
  1% off its health and attack, up to 15% (owner cut it from 30%), reset when beaten (`Config/Stages.BossWear`, party
  record `BossWear` saved in PartyCore, fight toast line). Sharpshooter damage +10% / health +20% (lowest at L80).
  BALANCE.md "Worn-down bosses" / "Roster check after dungeon sets".
- **Away loot + slower XP + bot hold 2026-12-03** (tests green, NOT seen in Studio): away fights bring gear and
  consumables (`Party.AwayLoot` in `Party.Claim`, `Config/Offline.Loot`): best upgrade per item type always kept, others
  up to 10 per return if the bag has room, rest auto-sold; welcome back card rows (gear found / extra sold / items).
  Drops lean to item types without a recent upgrade (`Config/Gear.SlotLean`, `Season.SlotDry`). XP from level 30 x1.8
  (`Config/Economy.LevelPace`). Sim bot holds 12 wins after a loss. BALANCE.md "Loss hold in the bot...".
  Away rates halved (`Config/Offline.Tiers` 25% / 12% / 6% / 5%): sim mode `casual` (30 min a day) L80 in 12-19 days
  (was 6-8 days, 60-74 of 80 levels from away XP).
- **Companion skill bars 2026-12-03** (tests green, NOT seen in Studio): companions learn their path skills (1 at the pick, +1 per 10 levels) and auto-pick a bar (`Party.CompanionLoadout`) unless a player edited it; damage paths stalled at ~101-110 because the companion tank kept its starters (bot `NORMWHY` lines; BALANCE.md "Companion skill bars"). Beastmaster PetDamage 1.1 (owner). Then `LateGrowth` +3%/stage from 100 (owner: pace back): L80 median ~165 -> ~126 (BALANCE.md "Pace past stage 100").
- **Interruptible boss moves 2026-12-04** (tests green, 58 suites; SEEN in Studio at the stage 20 boss in the test
  season: "Dark Surge!" over the boss + "Dark Surge - interrupt it!" banner, Warrior holds Shield Bash and casts it as
  the wind-up opens, log "WARNING ... winds up Dark Surge", "TrainerNelly interrupts Dark Surge", "gets Dazed (4s)";
  the "X interrupted Y!" banner only glimpsed faintly; the INTERRUPTED! pop over the boss NOT seen. Interrupt events
  were missing from the client until `ApiService` REPLAYED got `Interrupt`). `Config/BossMoves` +
  `Stages.BossMoves` give stage/dungeon bosses wind-up moves (DarkSurge, Annihilate, DarkMending, Petrify, CallHorde =
  zone monsters, 1 before 60 then 2, max 3 adds; lesson at
  the stage 20 boss, one from 30, full from 60, two from 110). Stun/freeze skills or `Interrupts = true` (one starting
  skill per class: ShieldBash, CrushingBlow, Smite, LightningBolt, Snare, PoisonBlade, SoulLeech) break a wind-up:
  boss Dazed, then Resolute 20 s. Heroes hold interrupts (`Simulation:_tryCast`), companions/bot keep one on the bar.
  Client: banner "- interrupt it!", "INTERRUPTED!" pop + banner, log line. L80 median ~120 (BALANCE.md).
  2026-12-04 later (NOT seen): INTERRUPTED! pop now holds ~1 s (`Replay` bigCallout), HUD banners hold 1.2 s before
  fading. SEEN in Studio 2026-12-05 (test season): "Wren (ghost) interrupted Annihilate!" banner + INTERRUPTED! pop at the
  stage 60 boss (pop moved lower after: it sat under the map card), "Petrifying Gaze - interrupt it!" at 80, "Dark Mending!"
  at 70; later the same night with an L102 test party: "Call the Horde - interrupt it!" at 90 and a small add beside the boss.
- **Seen in Studio 2026-12-05** (test season, memory only): main menu slot pages + arrows, class picker strengths radar +
  Berserker hover overlay ("white: Berserker"), dungeon tier II rows (Forgotten Crypt II, Ember Foundry II ...), Sand
  Serpent in Sunbaked Dunes (segmented body, head steady over 3 frames), worn-boss toast ("Defeated - holding on the stage
  before - the boss is worn down 3% (health and attack)"; it was hard to read over fire zones, now bold + outlined, NOT
  re-seen), guild create in the test season (300K once, [OWL] Night Owls), guild daily missions tab, guild chat. Playtest
  log (Feedback > Read log, last 3 days): 1 error, the 12-03 TalentScreen crash, already fixed. NOT seen: tier III rows.
  Teleport + test season from the client command bar: `Api:InvokeServer("Dev","NewSeason")`, then PivotTo a part.
  Client command bar can call cheats directly:
  `game.ReplicatedStorage.IdlePartyRemotes.Api:InvokeServer("Dev", "Stage", 3)` (any n, test season first).
- **Overnight audit 2026-12-05** (tests green, 59 suites): EXPLOIT FIXED: a NaN count (Consumables.Buy) made Gold NaN, then
  every `Gold < price` check passed (everything free); `Util/RemoteArgs` now refuses NaN/inf numbers, strings > 4000,
  tables deeper than 3 or > 400 entries before any handler (ApiService warns once per action when it refuses;
  RemoteArgsTests). Party board/invites/requests: one failed MemoryStore call (or one too-long party id from a client)
  switched them to server memory for the server's life; now a 30 s pause, party ids checked. Ghost/companion skill bars
  edited by a teammate now follow the hero's path (closed skills got in). Read-only calls have a rate bucket (20 burst,
  10/s). Character names fail closed when the filter call fails live; guild tags are filtered. `tools/sim/runners/fuzz.luau`
  (60+ handler actions with junk args, 4 seeds x 20k: 0 errors). Studio check after: talents, settings, skill reorder,
  companion bar edit, attune all still work. Noted, not changed: pet park + fishing dailies are per character (pets are
  account-wide), so alts multiply them a little; remaking characters to farm early stage rewards pays about normal play.
  Later the same night: RACE FIXED: ApiService runs one action at a time per player (later ones wait up to 10 s; read-only
  calls not held): two quick Guild create/join requests both passed the checks while the first waited on the filter /
  DataStore (two guilds, gold spent twice, negative). Character play/delete also locked. Saves zero a stray NaN/inf
  (`DataSafety.RepairNumbers` in DataService and party saves) instead of failing every save. Studio: PLAY and three
  quick cheat clicks work. Bandwidth: other parties' fights now go only to players whose character is within 300
  studs of that lot or whose battle view watches it (`ApiService` `WatchLot` + `seesLot`, 2026-12-07; was every fight to
  every client, ~37 KB/s on a full server). SEEN 2026-12-07 with 2 local clients (test season, Player2 left the
  party): 4 of slot 1's fights in 11 s at 145 studs, none in 30 s at ~410 studs, 4 again while `WatchLot` 1, none after
  `WatchLot` nil. Not seen: the battle view pad sending WatchLot by itself.
- **Models + season reach 2026-12-05** (tests green; NONE seen in Studio): `tools/sim/petview/check.py` builds every pet
  and monster headless and lists parts not touching the body (+ 4-side pictures). Ball parts are always spheres of their
  smallest size: long bodies now use `oval()` (Models/Creatures). Fixed: turtles rebuilt, cat/bird/drake/Moonlynx tails,
  Moonlynx/Stormhorn legs, pet eyes scale, wolf-type eyes (a head too high), crab/spider/frog/bird/wraith/serpent bodies,
  mushroom eyes, biped/skeleton/golem arms, world boss arms + legs, Colossus arms. Owner: a 1-2 day wall is fine, nobody
  reaches 200 in 4 weeks: `BossWear.Late` (past 40 losses +0.2%/loss up to 30%), `LateGrowth` 8% from 185; 28-day bot
  runs (`ONLINEH`, `DAYS`) end at 150-190 (BALANCE.md "Season reach"). STUDIO CHECK: pets + monsters from all sides.
- **No stage longer than a day 2026-12-05** (tests green, 59 suites; NOT seen in Studio): owner: nobody stuck on one
  stage more than a day or two, going past 200 is fine. Every frontier stage wears (not only bosses), plus real time
  from the first loss (`Config/Stages.BossWear.Time`: 2 h grace, 3.5%/h, max 85%), adds share it (`HealthWear`), the
  12-win hold now jumps back to the frontier (`Party.OnlineTick`), 2.2%/stage from 100, no 8% band. The bot never
  applied wear before (Frontier off by one, fixed). 28-day runs: no wait over ~26 h, frontier 184-247 (BALANCE.md "No
  stage longer than a day"). HUD loss line: "enemies here are worn down".
- **Paragon + zones past 200 + slime eyes 2026-12-06** (tests green, 60 suites; SEEN in Studio in the test season):
  ASCENSION (player-visible name since 2026-12-06: the Warrior subclass is called Paragon; code and saves keep
  `Paragon`: `Shared/Paragon`, `Season.Paragon`, `Config/Economy.Paragon`): opens at L90 with the advanced subclass
  (`OpenLevel`; from 90 XP fills the level bar AND the Ascension bar, past 120 only Ascension; SEEN in Studio
  2026-12-06: locked page at L89, 5 points at L95, spend, XP tooltip line, "ASCENSION 6!" card), no cap, 1 point each, spent
  on Attack / Health / Defense (+1.4% each) or left unspent (+0.4% to all three); Talents > "Paragon N" page (+1/+10/All,
  Even split, Reset), "PARAGON N!" card, Test cheats Paragon row (all SEEN). Companions get an even split. Sim: 24/7 bots
  are L105-111 on day 21, so nobody reaches Paragon in a 4-week season yet (owner to decide). Zones past 200 loop as
  Corrupted / Abyssal / Eternal (`Zones.CORRUPTION`, tinted theme + monsters via `enemy.Corrupt`); "Corrupted Sunny
  Meadow" stage 206 SEEN. Frontier wear tail: past 85% it keeps growing 2%/h to 97% (`BossWear.Time.TailPerHour/TailMax`; a bot sat 50 h on
  stage 240). Stretched Ball props in Scene/Backdrops/Town/Hub become sphere-mesh ovals (Slime Meadows
  backdrop slimes and slimelings had floating eyes/shines): SEEN fixed; slime monsters checked front + back.
- **Hero page + pets 2026-12-06** (tests green, 60 suites; SEEN in Studio on the owner's Rogue L14, view only): Hero
  panel 766 x 392 with a left tab strip Hero / Pets / Skills / Talents (`Screens.Hero` wrapper in Main, `ex.HeroPage`, red
  dot on Talents with free points); the party tabs left the Hero page (teammate click on the HUD opens Party on that
  mate's skills). The "Level 50" the owner saw was the IP breakdown (IP from level), now "from: level 70 gear 308 ...".
  Talents / Ascension are two fixed tabs (no more swapping button). Pet follow = velocity following (no rest/walk
  hysteresis); Ember Drake wings rebuilt from the shoulder (SEEN attached; jitter only checked in stills). Dock buttons
  Skills / Pets / Talents still there (owner to decide). Pet season math + recommendations: docs/PETS_SEASONS.md
  (a free player maxes a chosen Legendary in one season 1-10%). Draft Legendaries `Config/PetDrafts` (Kitsune,
  Cinderwing, Packmaster, Glimmerjelly; not in any banner; models checked 4 sides, not seen in Studio); balance90
  prints `PETSEASON` lines.
- **Hero page II 2026-12-06** (tests green, 60 suites; SEEN in Studio 2026-12-07, see the end): Hero tabs Hero / Gear
  / Pets / Skills / Talents / Ascension / Path (`Screens.Hero` in Main, `extra.OpenHero(page)`); Skills, Pets and
  Talents left the dock; the Bag dock button opens `BagPanel` = Stash only (`extra.BagOnly`), gear is Hero > Gear.
  Red dots: Hero button + each tab (`heroDots`), pet cards (rank up or NEW this visit, `extra.NewPets`), skill tile
  badge now red. Pets/Bag grids scroll 16 px past the last row. Path pick = `UI/PathScreen` (two-click confirm, radar
  via `CharacterScreen.Radar`), gone from Skills. Ascension = `UI/AscensionScreen`, `Shared/Paragon` rewritten: six
  stars, milestone perks every 10 to 60 (`Paragon.Pick`, handler `PickParagon`, `Season.Paragon.Perks`), Ascendant
  Stars, titles. Talent pricing pass + category skill upgrades in `Shared/Talents`; damage taken caps
  `Economy.StatCaps`. Tutorial steps point at Hero tabs. BALANCE.md "Talent pricing ...". SEEN 2026-12-07: all 7 tabs fit
  766 x 392 on the owner's Rogue L120 (view only) + test season Warrior; dock = Hero/Party/Collection/Bag; dots on Hero
  button, tabs and rank-ready pet cards; pets scroll past Slimey; Bag = consumables only; talent tooltips ("Damage
  skills deal +19.1%"); Ascension spend +1/+10/All, perk picks, Reset, Even split, tooltip; Path preview
  at L2, two-click confirm, advanced tier card. Fixed then (seen): perk names wrap (were cut: "Hunter of the",
  "Ascendant"), Swiftness line "11/25 +6.6% skill speed", advanced path card lists only its own skills/closes (it
  repeated the first path's), talent note, level-up card text. Then NOT seen (later seen, see Tutorial entry): pet NEW tag (the account owns every pet), red skill tile badge, tutorial steps (need a fresh account).
- **Tutorial + Hero tabs 2026-12-07** (tests green; SEEN in Studio in the test season, all 13 steps but the text of step 9):
  a Hero tab counts when Hero opens on it or it is tapped while open (steps got stuck). The card covered the Hero tabs
  (root is 860 wide on 16:9, card 356): with no room beside a page the card hides and the step shows in the page's title
  bar (`tutorial.Crowded/Hint`), the tab to tap pulses. Step 10 ends with a skill WISH (`Goal SkillWish`), not by opening
  the tree (that skipped step 11 Equip). Tutorial hides under pop-up offers ("TAP HERE" stood on Buy). Pets dot clears
  after the look; skill tile badge moved bottom left (the X hid it) and also shows for spare copies. Also seen: pet NEW tag,
  Swiftness 25/25, talent note, level-up text, Path charts without the hover hint, Find & invite loads (a refused load NOT
  seen). NOT seen: shorter Skills note, SeenSeasonNews retry, Hero opening straight on a step's tab, phone layout.
  Test cheats "Reset pets, tutorial" (`Dev FreshAccount`) = no pets + step 1, refused outside the test season.
  Start the test season from the MAIN MENU (client command bar, before PLAY): no away rewards, no fights on real heroes.
- **Phone layout + season switch 2026-12-08** (tests green, 60 suites; SEEN in Studio's Device Simulator, iPhone 7 / Galaxy
  S25 Ultra / Tab A9+, test season, HUD 120%): all 13 tutorial steps, log clear of the buttons, stick + jump hidden behind
  open pages (`GuiService.TouchControlsEnabled`), a swipe on the skill list only scrolls, talents read on the first tap,
  watching your own / another party (small card, Mine / Hide HUD / Stop), class picker (its Back button was UNDER the Roblox
  buttons; picker bigger), menu page arrows on tablets, prompts lifted above the dock (`UI/TouchPrompts`, UIOffset: up is
  positive), Party passives by name (showed "HolyLight"), readable "Claimed" + quest bar (`C.Up` is a BUTTON colour, use
  `C.Good` for text). Desktop re-seen: skill drag + reorder, "Press E" at the tree.
  SEASON SWITCH BUGS FIXED (`Party.EnsureSeason/RestartGhosts`, snapshots carry `SeasonId`): the first login of a season was
  paid away fights won by last season's heroes (a fresh hero got +48 levels; fix SEEN), an absent teammate's old ghost kept
  its level and the worn-down stage carried over (tests only). A teammate who has not logged in yet is a level 1 ghost.
  SAVE BUG FIXED: season pass claims were keyed by number, so claiming level 3 before 1 and 2 made the profile unsavable;
  now string keys (`Quests` claimLedger turns old saves over; claim 3 alone SEEN working). `fuzz.luau` checks saving every
  10 steps now (every 2000 missed it). Unused skill picks from a bought pack survive a season switch
  (`Season.PaidSkillPicks`, `Config/Seasons.Carry`; tests only). The Premium Season Pass now covers the whole ACCOUNT for
  the season (owner 2026-12-08; `Permanent.Premium.PassSeason`, old `Season.Pass.Premium` flags move over); pass levels, claims
  and Pass Max-out stay per character, the premium track's 75 Sunstones pay once per account a season
  (`Permanent.Premium.PassSunstones`); the shop text says so (tests only, NOT seen in Studio).
  NOT seen: the welcome card shrinking, boss card + level-up card on screen at once (moved apart), a real phone.
- **Rejoin + region rules 2026-12-08** (tests green, NOT seen live): a rejoin on the SAME server waits for the last visit's save
  (`DataService` sessions belong to a Player, not a user id; "StillSaving" after 60 s); each leave step in Main runs in its own
  pcall so the final save always happens. Season pass items (Premium Pass, Max-out, bundle) are not sold to players Roblox
  restricts from paid random items (`PremiumService.SyncPolicy` -> `Premium.RestrictRandom`, until Roblox answers; off in Studio).
- **Party join/leave races 2026-12-08** (tests green, 61 suites; NOT seen live): joining, leaving and closing a party run one at a
  time per party (`PartyService` withPartyLock). Fixed: two members pressing Play together got two copies (one never fought);
  a teammate joining undid up to 30 s of wins; quitting while the party loaded left a player "online" for good; a leaver's
  last ghost was never saved. `PartyServiceTests` runs the real PartyService headless with slow DataStore calls.
- **Guild, boss and season result bugs 2026-12-08** (tests green, 62 suites; NOT seen in Studio or live): a DataStore read that FAILS
  is not "nothing there": `GuildService` read/fetch return value, ok (a failed read threw members out of their guild and took
  guilds off the list), `guildOf` checks membership in the guild itself (players could end up in two guilds; dropped members
  could not be invited). Contributions leave `GuildPending` before the write. Raid tiers 2+ fight the boss on the screen.
  `SeasonResultsService.Results` fixes nothing unless every read and the save worked, 90 s after the end (one failed read
  would have fixed a season with no Top % brackets for good). Season boss damage = `Util/SharedTotal` (failed writes were lost).
  World boss tiers use the stage each fight was fought at (`Bosses.BetterFight`; a new alt got every tier). Unhatched season egg
  hatches at the switch. `Util/TextCut` (never half a character) and RemoteArgs refuses invalid UTF-8: one such string made a
  guild or the playtest log unsavable. `GuildServiceTests` runs both real services headless with slow and failing stores.
- **Season boss payout + map reward exploit 2026-12-08** (tests green, 62 suites; NOT seen in Studio or live): owner: season boss
  "Defeated" = egg + 3 Pet Feasts, no wishes. Unclaimed season boss rewards are paid at the season switch to everyone who fought it
  enough (`Bosses.settle` via `Bosses.Record`), WITHOUT Pet Feasts (`Config/Bosses.Season.NotPaidLate`: no head start); the egg hatches
  then. A repeat egg gives a pet copy (or a shard when maxed). `Shared/SeasonMail` (`Permanent.SeasonMail`) holds what last season
  owes until a hero is active (prize Wishstones were lost if the last-played hero had been deleted). EXPLOIT FIXED: a new hero
  switched into a party far ahead got every earlier stage's map rewards after one win, again per new hero (`Progression.ApplyClear`
  marks skipped stages claimed). Guild weekly mission "Run dungeons or expeditions" was never counted; dungeons and the training
  dummy ignored the picked party ultimate; leaving a party clears `Chars/CatchFloor/CharStash`; no gifts to a guild mate without a hero.
- **Pet Feasts do not carry over 2026-12-08** (tests green; NOT seen in Studio): `Config/Seasons.Carry.StashLeft` lists consumables
  removed at a season switch (now only `GrandPetFood`); unused ones from a bought pack stay (`Season.PaidItems`). Last week of a
  season: the welcome card warns (`state.SeasonEnding`, `SeasonRollover.Losing`).
- **Heroes stay forever + numbers + wish shop + season points 2026-12-09** (tests green, 62 suites; plan docs/PERMANENT_PLAN.md):
  a new season no longer wipes heroes or parties (only the pass, relics, shop limits and the mechanic restart; SEEN in Studio:
  season card, levels kept). Numbers rework: `NumberScale` 10, slower levels past 50 (`Economy.LevelPace`), flat late gold
  (`GoldCurve.FlatFrom`), gentler enemy curve past 100 (`Stages.LateGrowth` bands), rarer Legendary gear; 180-day bot runs
  in BALANCE.md "Long-term numbers" (`runners/curve.luau` prints the curves). Wish tickets in the Premium shop (1 / 10 Pet
  or Skill Wishes, placeholder prices, odds shown via `Premium.OddsText`, hidden where Roblox restricts paid random items,
  `Premium.IsRandom`), listed first, "◆ Buy wishes" at the Wishing Tree (SEEN). Season board = SEASON POINTS
  (`Shared/SeasonPoints`, `Config/Seasons.Points`, `Permanent.SeasonPoints`): daily quests, weekly quests, new stages,
  season boss challenges; 400 a day + 730 a week (weekly) per account; class boards = points earned as that class;
  `Config/SeasonRewards.MinScore` 20. Stage and Level boards are all-time (`Leaderboard_All_<cat>`, AllTime categories).
  SEEN in Studio: Season screen points line + help text. NOT seen: the Ranks screen tabs, a live season's boards.
- **Screen control with the owner's video on 2026-12-07**: it minimizes apps that are not granted on EVERY monitor: ask for
  Chrome too. `open_application` starts a second Studio (splash on the main monitor): never use it while Studio is open.
  Studio's play mode must be "Test" (in the window), not "Server & Clients".
- **Talent tree decision (owner 2026-11-29)**: talents become CLASS-SPECIFIC trees that open at level 30 (with the path),
  1 point per level from 30 (91 at 120), and REPLACE the current shared talents (Config/Talents: Might, Vitality ... and
  the Mastery four). Tree = class part on top, the chosen path's part below (opens at 20 points), either-or choice
  nodes, a team-gap choice, a capstone choice. Prototype (Ranger only so far): `branding/mockups/talent_tree.html`.
  BUILT in game 2026-12-03 (owner: "put it into the game"; tests green, NOT seen in Studio): `Config/TalentTrees`
  (GENERATED by `branding/mockups/src/gen_talent_trees.py` from the v2 prototype; rerun after editing it), `Shared/Talents`
  rewritten on the trees (same API: Mods, Boosts, Spend(id, option), Remove, Reset, AutoSpend, Status), skill upgrades via
  `Combat/SkillBoost` (a slot fights with a boosted copy: `slot.Def`, Simulation reads `slot.Def or AbilityDefs[id]`),
  ghosts carry `TalentBoosts`, companions auto-spend their own class + path tree, handler `RemoveTalent`, new
  `UI/TalentScreen` (class + path tree + info pane, right click = -1). Prototype special mechanics (every 5th hit...)
  became honest stat/skill effects (`OPTIONS` in the generator). Old shared talents (Config/Talents) unused.
  SEEN in Studio 2026-12-03 (owner's L54 Warrior, reset after): screen fits, spend / Auto-spend (20 class then path) /
  choice pick / right-click refusal text / Reset; fixed a crash on locked glyph tiles. Same run SEEN: away loot row on
  the welcome card ("Gear found (in your bag) 1"), dungeon list with set pieces, locked rows and the next-tier tooltip.
  NOT seen: tier II/III rows (frontier 49), worn-boss toast. Studio is in Dark theme now (owner asked).
  2026-12-02 v2 prototype (owner: v1 look/layout/nodes "weird"; v2 "looks good"): `branding/mockups/talent_tree_v2.html`
  (source + builder `branding/mockups/src/tt2_*`, run `py -3 tt2_build.py`), all 6 classes / 12 paths: class tree left,
  path tree right, 6 rows x 3 columns, rows open at 5-point steps, 3-5 rank stat talents, skill upgrades on real skills
  (class tree only touches skills both paths keep), one-octagon choices, one capstone; no gold / team-gap nodes. Owner
  asked: hard-to-read descriptions -> hover tooltip under each node; in game it must be a compact panel (RefH 400).
- **Seen in Studio 2026-11-29 night**: path pick tooltip (new skills/passives, "Closes" in red), Berserker pick in the
  test season (Taunt/Shield Bash leave the bar, "Closed by your path" section, new path icons), Party > Find & invite
  (code, friend code box, listing, filters, Roblox friends with Invite), battle card Hide + Settings toggle, watching
  another lot stays put (fix works) + the Mine button, fallen-ally banner/outline, Tides attune row glyphs. NOT seen:
  ultimate in a world boss fight (boss was already up; not fought), watched party's damage meter (needs a real 2nd
  player: stress parties are client-only), cross-server invites. Mishap: a misclick gave the owner's REAL Season 1 save
  +50M gold (Test cheats panel scrolled to the top after a click). Rampage icon swapped 🐃 -> 🐘 (too dark).
- **Image icons 2026-11-30** (NOT seen in Studio): game-icons.net (CC BY 3.0, credits in branding/icons/CREDITS.md and a
  Settings line) for 171 skills, 85 passives, 53 statuses: `tools/icons/image_map.py` (which icon), `render_images.py`
  (headless Edge -> branding/icons/<set>/*.png), `upload_icons.py` (owner runs it with their own Open Cloud key; skills
  uploaded 2026-11-30 as Decals, passives/statuses NOT yet), ids in `tools/icons/image_ids.json`; icons.py writes
  `Image = "rbxthumb://type=Asset&id=..."` (a decal id does not draw in an ImageLabel). Skill + passive tiles and the
  health-bar status pips show the picture, emoji until an id exists. Skills were "Pending" moderation 2026-11-30.
  Tutorial got a last step "Play with friends" (Party > Find & invite). New-player sim to L36 (Assassin, Priest,
  Necromancer, Guardian) fine; Necromancer lost 46x at the stage 30 boss (for the post-tree balance pass).
- **Studio check queued for tonight (owner 2026-11-28)**: DONE 2026-11-30 except the one-at-a-time boss arena banner, the
  loss-hold auto retry after 12 wins and pet jitter (see Join requests entry).
- **Mercenaries 2026-12-14** (tests green, 64 suites, fuzz clean; NOT seen in Studio): replace the auto-scaling companions
  (owner design, docs/MERCENARIES.md "As built"). Per-hero roster `Season.Mercs` (6), up to 3 in the party, daily board of 4
  at the **Mercenary Captain** (Combat Arena, `World.PlazaSpots.Mercenary` = a district spot), rarities with gear quality
  (a merc wears a copy of its owner hero's worn gear x `GearScale`), own pet at a fixed rank, level = hero level, skill
  ranks for gold, quality by gold or fed gear. Old companions become free starters (85%, cap 88%) on first look. Seats
  stay `party.Companions` (snapshots with `MercId`); `party.MercOwner` = whose mercs fill the seats (the last to press
  "Use my mercenaries", 30 s cooldown); only the owner edits a merc's bar. UI `UI/MercenaryScreen`, Party screen box.
  `Skills.ValidateLoadout` now refuses lists with holes or odd keys (fuzz found a save breaker). Not built: talent editing,
  rename, missing-role hint on the board, sim bot hiring.
- **Shops + boss fights + slot runes 2026-12-15** (tests green, 65 suites; SEEN in Studio in the test season unless noted): boss
  fights show ONE big bar (the small one over the boss hides), a fight never drains more than 70% of it (`Bosses.Challenge`
  displayMax = damage / 0.7), small "⏩ Skip" bottom right, no proximity prompts during the arena (the Oathbreaker/Maelstrom
  Challenge prompt slid in). Battle cards over other lots shrink with distance (1.0 at 30 studs -> 0.4 at 150, `Arenas`
  farCards; seen at 75 and 135). Skill tiles show the skill's own level (max 20) on the Skills tab AND the Hero sheet; the
  trained slot adds "+N" in the detail. Shops ask "What would you like to do?" Buy / Sell (`Shops` askMode/modeTabs);
  Merchant = bag upgrade / gear sell with ★ lock, rarity sell + auto-sell (`Permanent.AutoSell.Gear`, `Gear.AutoSells`);
  Pet Store = eggs, crates, food, bag / Sell page (rarity sell, auto-sell `PetGear.AutoSells`, ♥ favorites). Worn gear
  and worn pet gear are never in a sell list (mercs wear copies). Merchant supplies and timed boosts are gone (sold,
  dropped or rewarded: replaced by pet food). New **Daily Store** NPC (`PlazaSpots.DailyStore`, the old Market tab, no
  elixirs) and the Store NPC is the **Premium Store** (Premium / Cosmetics / Redeem a code). RUNES AND UPGRADES BELONG TO
  THE WORN SLOT: Rune Carver lists worn slots only, "🎲 Roll rune" keeps the screen, the new roll waits beside the current
  rune with a quality ("roll 45% - mid", `Runes.RollQuality`), "⇄ Exchange" swaps them (swap back until you roll again);
  rolls 4x cheaper (`Config/Runes` CostClears 6). Blacksmith upgrades worn slots only (`Gear.Upgrade` "NotWorn"); a new
  piece worn in the slot takes the rune + upgrades, an emptied slot keeps them (`Equipment.SlotKeep`). Mercs get a 2nd pet
  while the hero has a 2nd pet slot ("🔒 2nd pet" otherwise). Fixed after the Studio check: MercenaryScreen had a broken
  string (the whole client UI failed to load; `lint.sh` now reports syntax errors), the Buy/Sell question drew over the
  last page, pet gear "Sold 0" message, main menu showed "Not chosen yet" for advanced paths. Prompts only show when the
  NPC is on screen (a teleport that leaves the camera facing away shows none: not a bug). NOT seen: auto-sell selling a
  real drop, Merchant ★ lock click, the boss bar End text ("your party dealt X%").
- **Skill levels + pet ladder + weekly relics 2026-12-16** (tests green, 65 suites; NOT seen in Studio): skills level with
  GOLD up to the hero's level (cap 120; `SkillProgress.LevelUpGold/UseCopy/UseTome`, handler `LevelUpSkill(id, "Gold"|"Copy"|
  "Tome", n|"Max")`); a spare copy or a Skill Tome (consumable `SkillTome`: stage boss first clear, dungeon full clear, daily
  bonus) = one level at once, only below the hero's level. Combat level = `SkillProgress.CombatLevel` (120 -> old 40, fractional;
  `Skills.ClampSkillLevel` no longer rounds). Skill Trainer slot levels gone, gold refunded once (`RetireSlotLevels` in
  buildState); the Trainer lists skills with Train / Max. Skills screen: Level up (gold) / Max / Use copy / Use tome.
  Pets: ranks multiply stats AND strike/skill power per rarity (`Config/Pets.RankGrowth`, `Pets.RankMult/SkillPower`), every
  Epic/Legendary `Power` from `runners/petcalib.luau`; owner rule holds in `runners/petladder.luau` (BALANCE.md "Pet ladder").
  Town relics: once a WEEK per account (`Permanent.Relics`, Monday UTC). `Config/SkillProgress.PowerPerLevel` 0.01 (+1% skill damage/heals/shields a level, 2026-12-17).
  SEEN in Studio 2026-12-17 (test season, owner's Rogue L120): Hero > Skills "Level 3 / 120 (your level caps it)", Level up (3 -> 4,
  damage 209% -> 214%), Max (4 -> 119 for ~14.5M gold, damage 741%), Use copy, Use tome (a stage 170 boss first clear gave a tome),
  red "+" badge = spare copies, Skill Trainer list with Train / Max; fixed then: tome button showed a garbled emoji (SEEN fixed), Trainer
  title "level your skills" (NOT re-seen). In plaza fights the Colossling does 57-59% of the party's damage (owner to judge).
  NOT seen: weekly relic text, retired slot-level refund message. Away rewards stop after 7 days (`Config/Offline.MaxAwaySeconds`, owner 2026-12-17).
  Colossling is a TANK pet (owner 2026-12-17): `SkillPower` 1.0 (its strike/skill; stats keep Power 3.00), Colossal Stomp hits less and shields its owner for
  8% of max health. Party damage share at rank 1 ~44% -> ~18% (`runners/colossshare.luau`); petladder Warrior rank 1 still x4.02 (Epics below max <= 4.08). Owner wants every pet built for a ROLE (no "best with" class tag); pets are rotating-banner live content.
- **Pet looks 2026-12-17** (lint 0, NOT seen in Studio): `client/Battle/PetFx.luau` rarity effects (Rare faint sparkles; Epic glow + sparkles +
  "EPIC" tag; Legendary 1.25x bigger in town, brighter glow, glowing eyes, sparkles + gold, trail, ground ring with circling sparks + rising
  motes, "★ LEGENDARY ★" name tag); arena pets get light + sparkles only (`Replay`, mode "Arena"); low graphics drops trail/extra sparkles.
  PetFollower: walk hop + lean + waddle, idle breathing/sway, random look-around or double hop. WishAnim: Epic/Legendary pet showcase
  after the cards (3D pet turning, rotating rays, name + rarity, tap or 3.5 s).
  SEEN in Studio 2026-12-19 (test season): Legendary tags + ground sparks + ring disc (disc was nearly invisible, now
  0.62), Epic tag + purple ground light, Rare glint, Legendary and Epic wish showcases (WishAnim.Play from the client command
  bar), arena pets. Fixed then: name tags hide while the pet walks (two tags overlapped), boss bar sits under the watching
  bar + stage card in battle view (y 150; it covered them), Epic pets get 3 circling neon orbs (sparkle particles were
  invisible by day: soft texture, grey colour), relic card "(new relics every Monday)", Trainer title seen, boss bar end
  text seen. Not judged: movement hop/waddle (stills only). Pet damage in a party: BALANCE.md "Pet damage in a party"
  (a rank 1 damage Legendary = 53-60% of the PARTY's damage; options for the owner, nothing changed).
- **Pet roles + Beastmaster rework 2026-12-20** (tests green, 65 suites; NOT seen in Studio): owner: cut damage pets,
  Beastmaster skills work with every kind of pet. Pets have `Role` Damage/Tank/Support (`Pets.Role`, shown on pet cards);
  damage pets' strike + skill at `Config/Pets.DamageRolePower` 0.45, every strike at `StrikePower` 0.45 (`Pets.StrikePower`).
  Pet power (`PetDamage`, "pet power") also scales pet heals/shields and half their buffs. Beastmaster: Beast Command (id
  `GuardianBeast`: `PetCommand` effect = pets' skills ready now, then `IfPetRole` effects pounce / shield / heal), role
  extras on Feral Bond, Call of the Wild + Primal Surge command, Stampede a pet hit, `Subclasses.PetPowerFromSkills` 0.4,
  no flat PetDamage, no pet stat boost, +3 pet skill levels, own damage -30%. Bot L60: Beastmaster 104-122 (others
  100-110, Guardian 129). Solo pet ladder rule now broken for damage Legendaries (owner to decide). BALANCE.md "Pet roles
  + Beastmaster rework"; probe `runners/bmroles.luau`. STUDIO CHECK: Beast Command look (claws/barrier/bloom), role tags.
- **Damage pet stats + deterministic bot 2026-12-23** (tests green, 65 suites; NOT seen in Studio): damage-role pets' STATS x
  `Config/Pets.DamageRoleStatPower` 1.5 (their hits stay at 0.45), so the solo pet ladder mostly holds again; Moonlynx = crit chance
  0.4 + crit damage 0.4 (its crit chance sat at the cap). The sim bot is now the same run for the same seed (`balance90.luau`
  math.randomseed + merc board Salt from the seed; before, one seed gave L60 in 33-63 h). L60 over 3 seeds: Beastmaster ~123,
  Sharpshooter ~115, Pyromancer ~98 (seed spread is bigger than the path gap). BALANCE.md "Pet ladder after the damage pet cut".
  The Studio check of role tags + Beast Command is still queued.
- **Skill stars + shard shop 2026-12-28** (tests green, 65 suites, fuzz clean; NOT seen in Studio): spare copies no longer give
  levels (gold + tomes do); they buy STARS 1-5 (`Config/SkillProgress.Stars`, 2/3/4/6/8 copies: +6/+6% power, cooldown -10%,
  +8%, then AWAKENED +10% / effects +1 s / +10% stronger), `SkillProgress.StarUp/Boosts/MergeBoosts`, merged with talent
  boosts in StageRunner and ghost snapshots (companions/mercs get none). Skill Shards buy a copy of any class + path pool skill
  (`ShardShop.CopyCost` 2000, unlocks it), salvage 250, 5-star copies pay 250. Handlers `LevelUpSkill(id,"Star")`,
  `BuySkillCopy`, `SalvageSkillCopies(id, n|"All")`. Skills screen star row + Star up / Buy copy / Salvage, stars on tiles.
  Prices from bot `SKILLCOPIES` lines (BALANCE.md "Skill stars + shard shop"). Next (owner order): wish pool choice Class vs Path.
- **Skills off wishes + pet eggs 2026-12-28** (owner: "remove skills from wishes altogether, only wish for pets"; tests
  green, NOT seen in Studio): `Shared/SkillUnlocks` (Config/SkillProgress `Unlocks`): starters (DefaultLoadout, has the
  interrupt) from L1, other class skills at the stage 10/20/30/40... bosses (ClassOrder or AbilityPool order), a path's
  first 2 skills at the pick, then one per 10 stages from max(40, the boss before the frontier at the pick)
  (`Season.PathUnlockFrom`). `Sync` runs in `Progression.ApplyClear` (fight push `Reward.NewSkills` -> "New skill!" note),
  `Subclasses.Choose` and every GetState; it also RETIRES old saves: SkillWish tickets -> 1 Pet Wish, skill picks -> 2 Pet
  Wishes, spare copies -> 1000 shards each. Stars cost SHARDS now (`Stars.Shards` 2K/3K/4K/6K/8K); the shard copy shop and
  salvage are gone. Skill wish refused (`Wishing.Wish` kind ~= "Pet"), Skill Wish products gone from the Premium shop,
  packs give Skill Tomes (a pack with wishes would be a paid random item), every Skill Wish reward -> Skill Tome, skill
  picks -> Pet Wish (pass) / Wishstones (daily 7) / nothing (boss milestone, Market). Tutorial: boss -> Equip the new skill
  -> hatch eggs. Skills screen: locked skills show "Stage N", "next: X at stage N". PET EGGS: one egg per pet banner on a
  pedestal in front of the Wishing Tree (`Hub petEggs`, `Config/Wishing` tier `Egg` colours), "Inspect egg" opens the pool
  ("Inside the X egg", `extra.WishEgg`), Hatch x1/x10, hatch intro is an egg (WishAnim). Next: party dungeon runs
  (docs/DUNGEON_RUNS.md), then the one shape-shifting account weapon.
- **Party dungeon runs 2026-12-28** (tests green, NOT seen in Studio; design docs/DUNGEON_RUNS.md): Battle > Dungeons "Enter"
  now starts a RUN (handler `RunStart`): `Config/DungeonRuns.Floors` 5 fights in a row (4 monster floors a stage harder each,
  then the dungeon boss; `Activities.FloorEnemies`), health resets every floor. After a won floor every player picks 1 of 3
  cards (`RunChoose`, 30 s then the first card): a BOON (stat mods for their own hero for the rest of the run, via
  `member.RunMods` in `StageRunner.NewParty`) or LOOT (gold / shards / pet food / tome / Epic gear, paid at the end).
  `Shared/DungeonRun` is the pure state machine; ApiService holds one run per party (`runs`, `tickRuns` every 0.5 s).
  Party mates on the same server who have a hero come along (each spends a key; without a key: helper, no loot); a leaver
  is paid what was earned so far. Payout = the old chest for floors won (`Activities.PayRun`, gold kept equal) + set piece
  on a full clear + daily bonus. Client: floor fights play in the boss arena (label "X - floor n / 5"), `UI/RunCards`
  card pick after the replay closes, end card ("DUNGEON CLEARED!" / "RUN OVER"). The old one-fight `DungeonRun` handler
  still exists (the sim bot uses it). Not built yet: cross-server queue, an active button in fights, weapon materials,
  leader "party cards", bot runs.
- **Stronger skills unlock later 2026-12-30** (tests green, 66 suites; NOT seen in Studio): owner: nobody should get the best skill
  early and keep it forever. `Config/SkillProgress.Unlocks.ClassOrder` + new `PathOrder` (weakest first; `SkillUnlocks.PathOrder`,
  missing ids fall back to pool / path order) from `tools/sim/runners/skillorder.luau` (skill alone in the bar, damage + healing +
  shields + status value per second; ~30 min for all classes, `-a Mage` for one). Survival skills (revive, escape) read ~0 and come
  SECOND, so the stage 10 boss still gives a working skill (Last Stand first made the gearless pacing pair stall). Beastmaster set by
  hand (the measure misses pet damage): Beast Command + Sic 'Em at the pick. Noted, not changed: some STARTERS are their class's
  strongest skill (Mage Fireball 48 vs Meteor 45, Ranger Power Shot 39 vs Explosive Arrow 36, Summoner Imp 41 ~ Wraith Swarm 42);
  Later 2026-12-30 (owner, tests green, NOT seen in Studio): those 3 starters start 15% weaker and grow faster, equal to before at
  combat level 40 (Fireball Multiplier 1.53 + `LevelBonus` 0.0986, Power Shot 1.7 + 0.148/level, Summon Imp Power 0.85 + 0.074;
  skills already grow by rarity: Common 8%/combat level, Epic 10%, Legendary 12%, `Config/Rarities` PowerPerLevel). Priest has its own
  interrupt now: new path skill **Rebuke** (Common, 10 s, light holy hit, `Interrupts`), first in `PathOrder.Priest` = comes with
  the pick (icon 🤫 until a picture is uploaded: `image_map.py` "silenced", NOT rendered/uploaded).
- **Account weapon 2026-12-30** (tests green, NOT seen in Studio; docs/ACCOUNT_WEAPON.md "As built"): one weapon per account
  (`Permanent.Weapon.Level`, `Config/Weapon`, `Shared/Weapon`), in every hero's Weapon slot as an `Account = true` item kept
  in step by `Weapon.Sync` ("Heirloom Blade/Longbow/Staff/Mace/Daggers/Grimoire"); can't be unequipped, weapons no longer
  drop (`Config/Gear.DropTypes`, weapon rewards sell at once), sets are 4 pieces (old 5-piece bonus joined Bonus4). Levels
  with Weapon Ore (stash item: new stages, stage bosses, dungeon floors, daily bonus, run card "Ore Cache") up to the
  hero's level; a hero uses min(weapon level, hero level). Imprints per class at 20/40/60/80 (stat mods, `Weapon.Mods` in
  the 3 ExtraMods paths). Rune + Blacksmith upgrades stay on the slot (no Arcane Dust). Old saves: worn weapon converted,
  `Season.WeaponFloor` keeps its strength, bag weapons sold. UI Hero > Gear weapon pane, handler `WeaponLevelUp`.
- **NO RESET AT LAUNCH (owner 2026-12-14)**: early access progress and purchases are kept through the official launch
  (2027-01-10). The refund ledger below is switched OFF (`Config/Premium.EarlyAccess` Record/Redeem false), the shop
  notice says everything is kept. NEVER change `Config/DataStores.Prefix` once public players are in. Open (owner): a
  one-time Prefix change now for a clean early access start, and Season 1 dates. Checklist: docs/RELEASE.md.
- **Early access + refund ledger 2026-12-12** (tests green, 63 suites; NOT seen in Studio): early access starts Sun 2026-12-13
  12:00 PM ET and runs 4 weeks; the OFFICIAL launch + Season 1 start Sun 2027-01-10 12:00 PM ET (owner). `Config/Seasons` S1 now ends
  2027-01-24 (2 week buffer so nothing ends or switches before the launch update) and S2 follows; AT LAUNCH re-date them (S1 1799600400 ->
  1802019600, S2 1802019600 -> 1804438800) with the new Prefix. Test clock in DataServiceTests sits inside S1. Progress resets at the OFFICIAL
  launch (new `Config/DataStores.Prefix`), but Robux purchases are kept: `Shared/EarlyAccess` + `Services/EarlyAccessService` write
  every Sunstone pack bought (and the Sunstone-bought Premium Season Pass) to DataStore `IPQ_EarlyAccess` (NOT prefixed, survives the
  reset; Studio = memory) BEFORE granting (a failed write = NotProcessedYet). At launch set `Config/Premium.EarlyAccess.Redeem = true`
  and `Record = false`: each player's first load pays the ledger once (Sunstones = what each pack gave, or what the same Robux buys at
  today's pack if more, plus the first bonus; the pass comes back and its price comes out of the refund; `Permanent.EarlyAccessClaimed`
  + ledger `Claimed` stop a second payout). Packs are on sale (`PacksForSale = true`), shop shows the early access notice. Game passes
  (VIP, slots 149/299 R$ ids 2102236400 / 2122342542) are owned by the Roblox account, nothing to restore. Wish bundles 1/10/50 (10% / 20% off).
  Launch checklist (2027-01-10): Prefix -> "IPQL_" (once), Season 1/2 dates re-set (above), Redeem on / Record off, pass icons uploaded.
  Roblox policy on re-granting after a reset NOT confirmed from official docs: owner to check. Pass icons: `branding/passes/`.
- **Smaller numbers + pet slots 2026-12-12** (tests green, 63 suites; SEEN in Studio 2026-12-13 (test season, owner's Rogue L120): Hero > Pets Equip/Unequip, 2nd tag, replace-last-slot, no pet at all, favorite heart + sort, Hero sheet Health 8,254 / Attack 1,105 at L120; fixed then: the "Lv 120 / 120" line was cut by the Favorite button, now a heart-only button): `Economy.NumberScale` 1 (was 10;
  stage 112 enemies ~12M health instead of ~120M; BALANCE.md "Smaller numbers": L40 Warrior/Mage unchanged in 6 seeds).
  Pets: `Pets.Equip` fills slot 1, then slot 2 (VIP / Beastmaster), then replaces the LAST slot; `Pets.Unequip` (handler
  `UnequipPet`, both slots can be empty: `Permanent.ActivePet = ""`, taking the main off moves the second up); favorites
  (`Pets.SetFavorite`, handler `FavoritePet`, `Permanent.PetFavorites`): Pets screen sorts worn, favorites, rarity, name;
  rows carry `Slot` / `Favorite`; the "Set 2nd" button is gone (a "2 pet slots" note), Equip says Unequip on a worn pet.
  Owner asked for: publish after changes once checked (Studio publish needs the owner at the keyboard, else remind).
  Owner idea (later): lot decorations (docs/ROADMAP.md "Ideas for later"). If Roblox does not allow re-granting purchases
  after the reset, the early access progress has to be KEPT (no new Prefix): decide before 2027-01-10.
- **Owner feedback batch 2026-12-13 afternoon** (tests green, 63 suites; NOT seen in Studio: a Studio window was already in Play on the owner's REAL hero (stage 159 fights running), so Claude did not touch it): talent path tree was missing for advanced paths (`Season.Subclasses` holds the DEEPEST tier; `Talents.Trees` now walks up to the first-tier path); stale class-picker preview weapon/quiver cleaned (`CharacterScreen.clearPreviewTool`, `WeaponService.Give` removes other-class tools); every `Kit.clear` keeps scroll positions (`Kit.ScrollReset` skips once; Main sets it when the panel changes); bag never exceeds its size (`Gear.Grant`: a Keep piece replaces the weakest unlocked one). SKILLS HAVE NO RARITY: `SkillState[id] = { Rank, Copies }`, one `LevelUpSkill` button (`SkillProgress.LevelUp`, `CopyCost` = RankXP / 25), old saves migrate on read, one equal-chance skill wish ("Arcane"), skill names/borders use the class colour (`Icons.SkillNameColor`), DoT rows in `AbilityStats.Rows`. PET GEAR works for the pet: stats PetDamage / PetHaste / PetSkillHaste / PetSkillPower (old pieces convert), kind filter, favorites, Pet Store sells by rarity (no per-piece sell) + bigger bag (`PetGear.BuyBagUpgrade`), red dots (`PetGear.Ready`), pet card "1st". Gear icons: shirt, drawn helmet, weapon by class (`Icons.SetClass`). Path radar bigger. NOT done: Ascension UI redesign (needs a look and the owner's complaint), skill wish split into 2 trees (one tree chosen).
- **Battle numbers, join late, timer, DoT talents 2026-12-13 evening** (tests green, 63 suites; NONE seen in Studio): battle numbers use the hitter's class colour (own no longer gold, summons use the owner's, pet hits 🐾 smaller), Settings > Ally / Pet damage numbers hide them (`Replay.HideAllyNumbers/HidePetNumbers`, saved in Settings); `ApiService` `CurrentFight` + a 4 s poll in Main joins a fight in progress (`Replay:Play(info, onDone, offset)`, `Arenas:IsFighting`); fight timer counts down in `UI/Hud` (`StartTimer`); at 0 every monster enrages (`Config/Stages.TimeEnrage`: Attack x3, attack speed x2, skills x2, 15 s then Timeout; a MECHANIC in `Simulation`, option `TimeEnrage`, `StageRunner.Run` turns it on, training dummy off; `tools/sim/runners/enrageprobe.luau`); DoT/debuff talents: sim stats `DotDamage` (tick damage), `DebuffDuration` (Add), `DebuffPower` (strength) for debuffs a caster puts on enemies; the old Deep Wounds / Wildfire / Toxins / Toxicology / Necrotic Touch nodes now give DotDamage (they were plain DamageDealt) and 12 trees got a "lasting debuffs" node at row 5 col 1 (`LASTING_NODES` in gen_talent_trees.py). REGENERATE TalentTrees with `py -3 branding/mockups/src/gen_talent_trees.py` (the script now has a main guard).
- **Build talents 2026-12-13 night** (tests green, 63 suites; NOT seen in Studio, balance sims NOT re-run): owner wants builds to matter. New real sim stats in `Simulation.DealDamage`: `ExecuteDamage` (foes under 35% health), `ControlDamage` (stunned/frozen/chilled/snared/dazed, `Simulation.CONTROLS`), `DebuffedDamage` (any debuff), `WoundedAttack` (attacker under half health), `KillHeal` (share of max health per kill), `Reflect`; weights/labels in `Shared/Talents`; generator `STATS` + `OPTIONS.update` map the Executioner/Crusader/Frostbite/Red Mist/reflect nodes and choices (Opportunist, Hunter, Bloodied, Soul Harvest, Venom Veins, Deadly Brew) to them. Tests in DotTests. The prototype `tt2_classes.js` text was not edited. Still to do: more unique nodes per path, re-run `abl.sh`.
- **Boss bar 2026-12-13 night** (parse-checked only, NOT seen in Studio): big top-centre bar in `UI/Hud` (`Hud:BossBar` Start/Health/End, name + HP %, white trail, at the end "your party dealt X% of its health" for 8 s) for world/season/guild-raid bosses and stage bosses (not dungeons); `Replay` picks the highest-health enemy, `Actor.OnHealth` feeds it, `Arenas.OnBossBar` -> Main. Owner saw the small overhead bar vanish and leave a white bar: cause not found, the new bar does not depend on it.
- **Guild boss kill rewards 2026-12-13 night** (tests green, NOT seen in Studio): every tier the guild raid clears pays EVERY member, joiners that week included (`Config/Guilds.Raid.KillReward`, `Guilds.KillPreview/KillClaim`, handler `GuildKillClaim`, button on the Raid tab). Anti-cheese ledger on the ACCOUNT, `Permanent.GuildBossLedger` (`Claims` "W<week>T<tier>" / "W<week>S" share, `Strikes {Day,N}`): a kill pays an account once per week+tier in any guild, the damage-share claim is once per week per account, and raid battles are capped per account per day (`Raid.StrikesPerDay`, over all guilds). Service-level strike cap has no test yet.
- **Guild wish 1 for 1 2026-12-13 night** (tests green, NOT seen): `Config/Guilds.Wish.Cost` 1 (was 8); Guild Mark rewards cut to match, then raised for 4-week seasons (owner: at least one Legendary a season): daily missions 0, weekly 3, raid share 2-4, kill 2/tier = ~20 marks a week = ~80 a season = the Legendary pity (80). Was ~95 marks a week at 8 per wish. Pity 12/80 unchanged.
- **Guild daily bonus 2026-12-13 night** (tests green, NOT seen in Studio): finishing ALL daily guild missions gives every member who helped a claimable bonus (`Config/Guilds.Missions.Daily.BonusReward` = 1 Mark, `Guilds.ClaimMissionBonus`, handler `GuildClaimMissionBonus`, button under the Daily rows). Marks retuned to ~19 a week (daily bonus 1 x 7, weekly missions 2, raid share 1-3, kill 1/tier) = ~80 a 4-week season. Guild wish pity (`Permanent.GuildPity`) and marks live in Permanent, so they carry over seasons (checked: SeasonRollover does not touch them).
- **Boss bar fix + world boss claims 2026-12-13 night** (tests green, 63 suites; NOT yet seen in Studio when written): the first boss bar only
  existed for stage bosses: world / season / guild raid fights play in `Battle/BossArena` (its own Replay + its own "IdlePartyBossLeave"
  ScreenGui), which never got `OnBossBar`. Now one module `UI/BossBarView` (Hud + BossArena both use it, y 8, Skip fight stays at y 60).
  World boss milestones are claimable (`BossService.ClaimWorld`, handler `BossClaimWorld` one tier id or "All", `world.Claimed[userId][tierId]`
  in server memory with the event; the event end pays only what is unclaimed, so nobody loses anything). Bosses screen right side = milestone
  rows (rewards, Reached/Locked/Claimed, Claim) + a "Claim all" bar; no damage numbers, no "Scratched it" names (season tab got Claim all too).
  SEEN in Studio 2026-12-13 20:34 (test season, world boss): the bar shows in the boss arena (name + %), the new Bosses screen (Milestone rows + greyed Claim all).
  It read "0%" at once: the boss has no real health, so the bar is drawn against `displayMax` in `Bosses.Challenge`; now the damage of the TOP milestone (was 3 typical
  fights, a L120 party burned it in seconds). The white trail follows the fill with a smooth tween. NOT seen after that fix: the bar draining, the End text, Claim / Claim all
  paying. Floating icons (fire / skull / swords drifting right in boss fights, owner report): NOT found; not text in PlayerGui, not the main menu (its ScreenGui is disabled).
  Later SEEN in Studio (20:34-20:42, test season, L120 Rogue): the bar drains (34% then 0%) with the white trail, Claim / Claim all pay and grey out ("6 rewards ready" ->
  "Claimed"). The arena destroyed the bar with its overlay before the end text could show: the bar now has its own ScreenGui `IdlePartyBossBar` (kept until the results card
  closes); that last change is NOT seen yet. Claim messages are short ("Claimed all 6 milestones!") and replace the hint text (the long list overlapped it).
- **Logo + Studio windows 2026-12-13**: `Config/Branding.LogoImage` is a DECAL id, so "rbxassetid://" failed ("Asset type does not match
  requested type", empty gap in the menu title); now `rbxthumb://type=Asset&id=...&w=420&h=420` (SEEN: shield in the title).
  Remote PC: the repo there is updated by clicking the status-bar Sync button in VS Code (OK on the dialog); `computer_open_application`
  on Studio or VS Code starts ANOTHER window (close the home / Welcome one); taskbar clicks are blocked, so minimize with care.
  Saved to Roblox with Ctrl+S after the test (StudioMute cleared first).
- **Studio test mute**: Workspace attribute `StudioMute = true` (Edit mode, command bar) silences all game sound in Studio
  (owner asked: no sound while Claude tests). Set it before test runs, clear it (nil) before Ctrl+S.

Roblox co-op idle RPG (Luau, Rojo). Two players fight together (a ghost partner stands in when one is offline), the combat
sim is server-authoritative and deterministic. Read `README.md` and `docs/` (PROGRESSION, BALANCE, SKILLS, ROADMAP) for design detail.

## Working agreements (from the owner)
- Work on branch `claude/overnight-world-systems`, never `main`. Push after each change and verify the remote head matches.
- After testing in Studio: stop Play, click in Studio, Ctrl+S to save. At most 2 Studio instances; leave Studio clean when finished.
- Run edits and commits one at a time (no parallel git).
- The owner sends feedback in small steps; keep replies short, say what changed and what was NOT verified in Studio.
- Never claim UI works unless seen in Studio: much of the UI from 2026-11-15/16 has NOT been seen in Studio yet (list below).

## Layout
- `src/shared` pure game logic + `Config/` data (runs headless). `src/server` Services (ApiService = all client calls as `handlers.X(player, profile, ...)`),
  `src/server/Tests` test suites. `src/client` UI (`UI/Kit.luau` helpers, `UI/Screens.luau`, `Shops.luau`, `Main.client.luau` wiring) and `Battle/` (Hub plaza, Actor, visuals).
- Client state comes from `ApiService.GetState` -> `state.Player.*`. Plaza vendors: `World.PlazaSpots` + `Hub.luau shopNpc` + `Main.client` (`SHOP_NPC`, `PANEL_SIZES`, `Screens.X`, `shopOpen`) + server `nearShop(player, name)`.
- Numbers are big: `Economy.NumberScale = 10`, `XPNumber = 20`; use `Util/NumberFormat.Short` for display.

## Testing and balance (no Studio needed)
`tools/sim/` — see its README. `tools/sim/runall.sh` runs every suite (all must be "0 failed"); `tools/sim/abl.sh` simulates hours of play per class
with parts turned off (`full|nogear|noskill|nopet|nogold|lazy`). Needs the standalone `luau` binary: on the owner's PC it is
`~/bin/luau.exe` (official 0.747 release; Aftman cannot install it because luau tags are "0.747", not semver). Run the scripts with
Git Bash; they find a working Python themselves (`python3`/`python` there are Store stubs; `py -3` works). ~50 s for all 54 suites, then `tools/sim/lint.sh` (luau-analyze: names used but never defined; must say 0). New suites go in `src/server/Tests` and
`tools/sim/runners/extra.luau`.

## Systems added/changed 2026-11-15/16 (all tests green, pushed, none verified in Studio)
- **Progression balance**: level power growth x`Economy.LevelGrowth` (0.35); flat gear stats x`Economy.GearPower` (9); Blacksmith +10%/level; Summoner minions x`MinionScale` (0.27).
  Targets (judged with a PARTNER: `abl.sh ... companion` or a class partner, never solo): doing nothing walls at the stage 20 boss; no gear ~stage 16-25; no skills ~30-40; no pets clearly slower; full upgrades stage 40-90 by L40 in 9-12h, L30 in 4-7h. Since 2026-11-16 the game is tuned for pairs (docs/BALANCE.md "Pair balance"): ScalePower 1.6, DefenseScaleExp 0.5.
  Pacing: levels 5-8 at stage 10, 23-28 at stage 30; L30 in ~4-10h (`Economy.EarlyWeak`, power-curve XP in `Progression.XPToNext`).
- **Skills**: effective level = rank + tier bonus (cap 20) + (slot level - 1), capped 40 (`SkillProgress.SlotLevelsFor`, snapshots carry `SlotBonus`). Slot levels bought with gold at the **Skill Trainer** (`Economy.LevelSlot`, handler `LevelSlot`). Copies raise rank; copies of a max-rank skill pay Skill Shards (`Config/SkillProgress.DupShards`).
- **Pets**: pets level from combat (hero XP share, cost x0.5), capped at owner's current level (`Pets.LevelCap`). 4 **pet gear** slots (Collar/Charm/Saddle/Toy) open at pet level 5/10/18/28 (`PetGear`, `Config/PetGear`); mods ride in `Pets.Collection(profile).Mods`. **Pet Store** vendor sells eggs (Pet Wish tickets, 3/day), gear crates, pet food; bosses drop gear (35%). Pets screen has a "Pet gear" view.
- Shop prices are fixed (no per-stage scaling). Starter Pack = 2 skill picks, Enhanced = 4. Skipping the tutorial still pays 10+10 wishes when the stage 10 boss falls (`Tutorial.PayIfSkipped`).
- Auras: layered themed particle recipes in `client/Battle/CosmeticsVisuals.luau`; season prize auras are hidden from the shop until won.
- Other: VIP Game Pass scaffolding (`Passes`, ids are 0), map stage rewards (`StageRewards`), 3-view combat log + damage-by-skill tracker, tutorial rewrite, class-choose enters game, Templar retune.

## Backlog / next steps
0. **Owner feedback 2026-11-17 (not started, do these first):**
   - DONE 2026-11-18 (tests green, NOT seen in Studio): summons now expire after `Minions.Lifetime` (20 s), dead ones are destroyed on the client
     (fading left eyes/decals behind = the "never despawn" pile-up); health uses `Economy.MinionHealthScale` 0.4 (0.5 until the four-hero trim) (attack keeps `MinionScale` 0.27) so
     tanks live to hold aggro (abl companion: L40 stage 62-68 in 9.4-10h). Boss arena has a "Leave fight" button (skips to results; party fights stay
     held until the server hold ends). Guild raid button says "Battle" (it was already a real auto-combat fight); world/season say "Battle!".
   - DONE 2026-11-18 (tests green, NOT seen in Studio): parties of up to 4 (`Party.MAX_MEMBERS`); every fight has `Party.SEATS` = 4 heroes,
     empty seats filled by companions (`party.Companions`, ids -1..-3; old single `Companion` is migrated away). Join codes last until the
     party is full. Party ultimate = any pair of party classes (`Ultimates.ResolveParty`). Boss/raid/dungeon fights take the whole team
     (`PartyService.GetTeamSnapshots`); state has `Party.Teammates` (Partner = first). Party screen has teammate tabs, Hero screen tabs per
     teammate, HUD shows all teammates. Balance: `Config/Stages.PartyScale` 2.2 (docs/BALANCE.md "Four-hero balance").
     Tanks buffed 2026-11-18 (Warrior health/defense, see BALANCE.md); probe roles with `tools/sim/runners/partyprobe.luau`.
     SEEN in Studio 2026-11-18: solo Summoner gets 3 companions (Mira/Brom/Ilsa) on HUD and Party screen tabs, editing the 3rd companion's
     ghost skills, 4 heroes + imp summon in the arena, dungeon list (levels, waves, daily bonus ready/taken, 4 rows), Crypt run ("Waves 3/3",
     daily bonus line), Leave fight (skips to results), 5M cheat gold, Skills screen tab per teammate (reorder saved on the server). NOT seen: wave banners (run too fast). SEEN 2026-11-22: guild raid Battle (was broken: ServerError, `playBossFight` was used
     before its local was declared; fixed), world boss and season boss Battle! fights + results cards, expedition send/collect.
     STILL TO DO: balancing pass (2026-11-19 roster check in BALANCE.md: Mage mid-pack now, Summoner highest; Cleric buffed 2026-11-19 to fr ~45: Attack, Purify -> Consecrated enemy debuff, stronger Blessing; not seen in Studio); plaza arena pads
     (DONE 2026-11-18, SEEN in Studio 2026-11-19: pad 64x50, trees at z -11..-19, 4 heroes + skeleton + imp + pets in front of the trees; `World.ARENA_DEPTH` 50, rows pack within 19 studs); boss numbers retuned once (DamageScale x2, season 60M; see BALANCE.md), L40 boss overshoot fixed 2026-11-19 (DamageScale +2%/stage past 35, BALANCE.md "Late boss scale").
   - Studio test cheat (🧪 HUD button, `handlers.DevGrant`) should give much more gold.
   - DONE 2026-11-18 (tests green, NOT seen in Studio): dungeons are one continuous fight (`Simulation` option `Waves`, `Wave` events):
     2-3 waves then a boss, nothing resets between waves. Fixed difficulty (`Stage`) and recommended `Level` per dungeon, 4 dungeons
     (Crypt/Foundry/Abyss/Spire). Daily bonus: first full clear of each dungeon per day (`Activities.DailyBonus`). `abl.sh` prints
     `DUNGEON` lines (5 tries at the recommended level): a pair wins once its frontier is ~8 stages past the dungeon's Stage.
1. **Studio verification** of everything unseen. Seen and working (2026-11-16 evening): class-choose flow, tutorial card, Skill Trainer
   (train a slot), Pet Store (egg, crate, snack; header shows what a crate gave), feeding pet food (Bag > Stash), Pets detail card,
   Pets > Pet gear (wear/remove), map claim badges + Claim all, combat log 3 views, Flame aura on the hero, Store tabs, VIP row,
   Battle hub, dungeon run (victory card), expedition send. Still unseen: season auras once won, the other
   auras/kill effects, tutorial arrow steps past 1, pet follower, guild raid / world + season boss screens.
   Open UI nit: the map badge hover tooltip has not been seen.
   Watch for: tables keyed by numbers with gaps do not survive remotes (pet gear Equipped and StageClaims were hit); ✔ and newer emoji (🪙 🪢 🪦, Unicode 13+) do not render.
   Balance questions for the owner: Market "Pet Food x5" = 2,304g vs Pet Store Pet Snack 6,900g each (same item); one Forgotten Crypt run
   at stage 6 paid ~9.7K gold (3 keys/day). (and season auras), tutorial arrow/card, combat log views, map claim badges, tooltips, class-choose flow, pet follower, Battle hub dungeons/expeditions, Market tab, VIP row. Rojo must be reconnected via VS Code first.
2. DONE 2026-11-19: the sim bot uses pet gear, pet food, the Pet Store and wish tickets (BALANCE.md "Pets in the sim"); L40 ~9.1h. Pet food fed to a capped pet now fills a pet shard bar (1 shard per 16,000 XP, Bag > Stash button says "max: -> shards"; not seen in Studio); replay Wishstone income checked 2026-11-22: ~75% of Wishstones come from replays (~325 by L30), kept (BALANCE.md).
3. DONE 2026-11-22 (SEEN in Studio): Bag > Gear is a card grid + detail pane (Equip, ▲/▼ vs worn); Party is member cards + a detail pane
   (their skills: pick a slot, Earlier/Later, swap in any skill they own; Party ultimate: icon row + Equip). Checked the rest in Studio:
   Hero, Skills, Map, Quests, Store, Battle, Wish were already in the new style. VIP second pet slot done 2026-11-16 (`Pets.Second`, support pet: its stats count, only the main pet fights; Pets screen "Set 2nd"; not seen in Studio).
4. DONE 2026-11-22 (tests green, NOT seen in Studio): guild chat (Guild > Chat tab, `GuildService.Chat`, filtered, 30 kept, 1 msg/3 s), gifting (`Shared/Gifts`, Bag > Stash "🎁 Gift" to online party/guild mates on this server, 5 sent/10 received a day, no wish tickets), cosmetics try-on (Cosmetics shop "Try", 60 s, local only via `CosmeticsVisuals.TryOn`). (Skipped-tutorial payout notice DONE 2026-11-19: the Fight push carries `Reward.Tutorial`, the HUD toast shows it after that fight; toast is now 520x40 and wraps. Not seen in Studio.)
5. Owner-side: Game Passes (VIP, Extra Character Slots) and the 4 Sunstone products HAVE real ids (Config/Premium). Still open: upload `branding/logo.png` and set `Config/Branding.LogoImage` (empty).
6. DONE 2026-11-22: `docs/ROADMAP.md` has a 2026-11-17..22 entry; keep adding a dated entry when a batch of work lands.

- **Skill rework 2026-11-19** (tests green, NOT seen in Studio): class combos (builders add layers, a finisher consumes them),
  team aura for tank+healer+2 damage (`Config/TeamAura`), Taunt/Purify debuff enemies (Exposed/Consecrated), Guardian Angel,
  Rallying Cry, Last Stand, Blessing reworked; `PartyScale` 2.6. See docs/BALANCE.md "Skill rework". New status icons
  (✦ ➶ ✂ ⚒ ⚖ 🕯 ☀ ⚔ ★) not seen in Studio.
  Combo pips show the layer count from 1 and a finisher pops "COMBO xN!" over the enemy (not seen in Studio).

- **Runes 2026-11-22** (tests green, NOT seen in Studio): `Config/Runes` + `Shared/Runes`. One rune per gear piece (`item.Rune = { Stat, Tier }`),
  a new one replaces the old; replacing a HIGHER tier returns `ConfirmOverride` until resent with confirm (Bag shows a Replace/Cancel card).
  Equipping a replacement moves the old piece's rune onto it (`Gear.MoveRune`), unless the new piece has an equal or better rune.
  11 stats (Attack, Health, Defense, Damage dealt, Damage taken, Crit chance, Crit damage, Crit resist (new sim stat: lowers the
  chance to BE crit), Haste/cooldowns, Attack speed, Healing), 4 tiers. Uncarved runes live in `Season.Runes["Stat:Tier"]`.
  Sources: every frontier boss, 3% of frontier wins, a full dungeon clear, rune pouch (25K gold). Handlers `CarveRune`, `BuyRunePouch`.
  Carving and pouches moved 2026-11-23 to the **Rune Carver** plaza NPC (`Shops.RuneCarver`, spot `RuneCarver`); Bag > Gear only shows the rune. Rune glyph on gear cards, rune line in item tooltips.
  Crits now pop: big orange "CRIT!" number, red body flash, burst + slashes (`Replay.critText/critBurst`); not seen in Studio.

- **Gear bad-luck protection 2026-11-22** (tests green, NOT seen in Studio): `Config/Gear.Pity`, `Gear.PityDrop`/`Gear.IsUpgrade`,
  `Season.GearDry` counter in `Progression.ApplyClear`; catch-up only (par item when the weakest piece is below 85% of par after 10 dry wins).
  It did not narrow the roster spread: that comes from the stage 40 boss wall (BALANCE.md "Gear bad-luck protection").
- **Stage 40 boss wall 2026-11-22** (tests green): Dire Wolf Attack 10.5, AttackSpeed 0.85, Howl 22 s cd / 5 s. Time stuck there 1.34 h -> 0.47 h,
  stage spread at L40 39-88 -> 40-68 (BALANCE.md "Stage 40 boss wall").

- **Combo finishers fixed 2026-11-22** (tests green, NOT seen in Studio): the Templar "Judgment" (now `Verdict`) and the boss
  "CrushingBlow" (now `BossCrush`) had overwritten the Cleric/Warrior finishers (duplicate keys in Config/Abilities; `SkillIdTests`
  guards it). Ready finishers jump the slot order at 2+ layers (`Simulation.FINISHER_MIN_LAYERS`). Ranger/Templar/Priest damage
  penalties eased. The bot keeps Heal+Blessing / Taunt+IronSkin. Berserker -0.15 dmg / -0.12 health (2026-11-23; the 11-22 halving
  had only reached the docs). Open: Judgment is a weak 4th Cleric skill (BALANCE.md).
  Berserker 2026-11-23: no damage penalty, Lifesteal +0.25; Guardian loses DamageDealt +0.142 (L40: Berserker ~60, Guardian ~62; label "Lifesteal" in path text not seen in Studio).

- **Owner feedback 2026-11-23** (tests green, NONE seen in Studio): combat log stays minimized across fights (`LiveLog:Play`);
  town pet faced backwards (PetFollower turned it 180); companions' pets were the default orange "chick" in the arena until a
  fight (`GetHostedSummaries` left out companion PetId); Test cheats "Wishes" row (+500/5K Wishstones, 25/250 Skill + Pet Wish
  tickets); a fallen ally gets a red outline, "💀 Name is down" tag, "Name fell!" pop and a banner (`Actor:MarkDown`); Pets
  shard strip no longer wraps (guess at "text hiding behind shards": ask the owner where if it persists); Rune Carver NPC
  (hooded robe, staff, glowing rune stones, standing stone); every stall shows its trade (Merchant crates/coins/sword+shield,
  Pet Store eggs/cage/paw sign, Trainer dummy/scrolls/book + robe, Blacksmith hammer/rack); vendors spread around the plaza
  ring (`World.PlazaSpots`); lots 12 -> 8 (`MAX_LOTS`), spacing 84x76 -> 100x92. One lot per PARTY (WorldService.claimSlot):
  4 partied players share one lot, so Max Players 8 (Roblox game settings) never needs more than 8 lots.

- **Town phase 1 2026-11-23** (tests green, NOT seen in Studio): docs/TOWN.md. `World.Districts` (Grove west, Gate south, Training
  east, 150 studs from the fountain), ring road (W-S-E; north is the lots), spokes, signposts, arches; `client/Battle/Town.luau`
  builds them (pond, pet park, tavern, notice board, gate + walls, dummies, sparring ring, guild hall, houses along the ring,
  "coming soon" tags). Wishing Tree moved into the Grove (`PlazaSpots.Tree` -90 / 150). Floor 720x720. Phases 2-5 not started;
  the owner has not answered the 4 questions in docs/TOWN.md yet.
  Owner said it "looks awful"; fixed and SEEN in Studio 2026-11-23: the world boss and season Colossus were fixed server
  models standing in the new town (Colossus in the Town Gate) -> `World.BossField` / `BossSpots` south of the gate (BossService
  reads them); tavern/notice board/houses/guild hall now face their square (`facing()` in Town.luau); arches no longer hide
  their text; signposts moved off the plaza trees and use ">>" (the triangle glyphs did not render); buildings ~1.5x bigger.
  `tools/sim/townview/render.py` draws the plaza + town top-down headless (shim.luau stands in for Roblox) for layout checks.
  Studio camera trick: command bar `workspace.CurrentCamera.CameraType=Enum.CameraType.Scriptable` then set its CFrame.
  SEEN in Studio 2026-11-23 (batch from earlier that day): combat log stays minimized across stages; Wishes cheat row works;
  Rune Carver screen (carve, pouch, replace-a-better-rune confirm); pet follower faces the way you walk; companions' pets show
  on the lot (Chirpy). Fixed then: Pets shard strip no longer hides text under its buttons (collection % moved to its tooltip),
  pouch result shows at once, battle numbers have MaxDistance 90 (other lots' crits floated over the HUD). NOT seen: the
  fallen-ally outline/tag/banner (needs a hero to die).

- **Town errands 2026-11-23** (tests green, SEEN in Studio: all four errands, cat carry, offering, straw, Notice Board,
  tracker): docs/TOWN.md "Town errands". Signposts removed, lots 8 -> 4 (`World.MAX_LOTS`; a 5th party still gets slot 5 in
  the next row back, it is just not drawn as "open"). Owner asked next (2026-11-23): dungeon location outside town, spots in
  town for guild / expeditions / store, sound + music (per content type, level-up, stage clear) with sound settings, a clear
  level-up notice and level-up points to spend.
- **Town places 2026-11-23** (SEEN in Studio): Dungeon Gate (portal in a rocky hill west of the Grove, `TownSpots.DungeonGate`,
  opens Battle > Dungeons), Expedition Camp (tents + map table outside the wall SE, opens Battle > Expeditions), Guild Board
  beside the Guild Hall (opens Guild), Store stall on the plaza (`PlazaSpots.Store`). HUD buttons still open them too.
- **Sound 2026-11-23** (SEEN in Studio: all 32 ids load, town/stage/dungeon music switch, sliders change SoundGroup volume,
  level-up card, combat sounds created): `Config/Audio` (APMOfficial music, ProSoundEffects/Roblox SFX; ids from the Creator
  Store search API `toolbox-service/v2/assets:search?searchCategoryType=Audio`), `client/Sound.luau` (SoundGroups IPQ_Music /
  IPQ_Effects / IPQ_Interface, 3D combat sounds at the fighter, music cross-fade by context: boss arena `info.Kind`
  WorldBoss/SeasonBoss/GuildRaid/Dungeon, battle view = Stage, else Town). Settings screen (HUD gear button, handler
  `SaveSettings`, `Permanent.Settings`). `UI/Celebrate` = big level-up / errand card + sparkles. NOT heard (no audio check
  possible from here): loudness balance between tracks and effects; world/season/guild boss music not seen switching.
- **Talents 2026-11-23** (SEEN in Studio: level-up card names the points, red dot on the Talents dock button, +1/+5,
  Auto-spend by role, Reset): `Config/Talents` + `Shared/Talents`, 1 point per level (39 at L40), 8 talents x 10 ranks
  (Might, Vitality, Bulwark, Precision, Ferocity, Swiftness, Focus, Mending), free reset, `Season.Talents`. Mods ride in
  ExtraMods (StageRunner live path, `Party.MakeSnapshot` CollectionMods, hero sheet); IP +4 per point. Handlers
  `SpendTalent`, `ResetTalents`, `AutoTalents`. The sim bot auto-spends (`abl.sh` mode `notalent` turns it off).
- **Fishing + Training Dummy 2026-11-23** (SEEN in Studio: cast/bite/too-late, catches pay via the remote, bobber, dummy
  results with 4 heroes and a personal best): `Shared/Fishing` + `Config/Fishing` (12 paid catches a day, mostly pet
  food; casts kept in server memory, os.clock timing with a grace window), handlers `FishCast`/`FishReel` at
  `TownSpots.Pond`; `Shared/TrainingDummy` (20 s fight vs enemy `TrainingDummy`, no rewards, `Season.DummyBest`),
  handler `TrainDummy` at `TownSpots.Dummy`. UI: `UI/FishingGame`, `UI/DummyScreen`.
- **Pet park + relics 2026-11-23** (SEEN in Studio: relic pickup card and it vanishes, pet play +4000 pet XP, Notice
  Board "More to do in town" line): `Shared/TownLeisure`. Pet park once a day (`Season.PetPlayDay`, handler `PetPlay`);
  10 relics `TownSpots.Relic1..10` (2 Wishstones each per season, all 10 = +10 and title "Relic Hunter",
  `Season.Relics`, handler `TakeRelic`). Not seen: the all-relics title moment; sparring ring not built (owner undecided).

- **Owner feedback 2026-11-23 evening** (SEEN in Studio after: wall ring + gates, Boss Field/camp/dungeon outside, keg
  upright, new flower beds, Pip + board, fishing dial + "got away", star bursts; NOT seen: a dial catch by hand, Elder): carried
  items hang from an unrotated invisible handle (the platter and keg were sideways), keg stands upright; errands are a
  pool of 11 (`Config/Errands`), `Errands.Offered(day)` picks 5 a day (one per townsperson, same for everyone);
  new townsfolk Elder Thessaly (Grove, by the tree) and Pip the Courier (Gate), Greta gives errands too; new pick-up
  spots Flowers, Shallows, Well, Crates, Arrows, Bones, CampDrop. Town wall ring `World.TOWN_WALL` (radius 262, main
  gate south, small gates west and south-east); the Gate district's own gate is gone; Boss Field (z 365),
  Dungeon Gate (-310, 40) and Expedition Camp (150, 300) moved outside the wall. Notice board moved by the road into
  the Gate square; flower beds are real flowers now (the pink balls); ringside houses 146/158 removed (they blocked the
  camp road), lamps stand beside houses not before their doors. Fishing is a skill check: a needle sweeps a dial, REEL in
  the gold zone (`Config/Fishing` Speed/ZoneWidth/Laps; the server holds the client's elapsed time to its clock).
  Claim/buy/upgrade feedback: `CLAIM_FX` in Main (sounds + `Celebrate.Burst` stars at the cursor).
- **Sparring ring 2026-11-23** (SEEN in Studio: opponent list, a duel lost to Mira 1-1 on health): `Shared/Sparring`, 1v1
  duel in two bouts with sides swapped (the sim is not symmetric), handlers `SparList`/`SparFight` at `TownSpots.Ring`,
  opponents = players on the server + your party's companions; first win a day = 3 Wishstones; `UI/SparScreen`.

- **Town relayout to the owner's blueprint 2026-11-23** (SEEN in Studio: overview, guild castle, market arc): walled town
  radius 290 round the plaza; districts Guild (N, castle), Housing "Old Town" (NW, was the Gate square), Grove (NE,
  Wishing Tree), PetArea (W, pet park + pond), Market (E, the six shop stalls in an arc, `PlazaSpots` r150),
  Training "Combat Arena" (SW, sparring ring in the middle). Battle lots = 2 x 2 block SE (`World.LOT_BLOCK`,
  `LOT_COLUMNS`). Dungeon built into the east wall (wall gate `Hill`), Giant Bosses field outside the NE gate
  (`BossField` 237,-263), main gate S, Expedition Camp outside it. `townview/render.py` draws it all (now with a
  close-up per district). Sparring duels replay in the boss arena (opponent as a hero, `Replay` entry.Hero).

- **Save + multiplayer readiness 2026-11-23** (tests green; nothing seen live yet): `Util/DataSafety` checks a value is
  DataStore-safe (no mixed/gappy tables, no NaN, size); DataService warns once per problem before each save;
  `SaveSafetyTests` (played profile, busy guild, party with ghost + companions) and the bot prints `SAVECHECK` lines.
  FOUND AND FIXED: `Season.StageRewardsClaimed` was keyed by stage numbers (10, 20...): every live save after the first
  boss clear would have failed. Now string keys; schema v4 migration converts old data. Playtest setup and tester
  checklist: docs/PLAYTEST.md (publish, Studio API access, Max Players 4 = the 4 lots, rejoin check).
  `DataServiceTests` run the REAL DataService headless (sync.py writes `.build/hl6/DataServiceSim.luau`, DataService as a
  factory taking game/task/warn/os) on a fake DataStore with fake servers: join/leave/rejoin elsewhere, double login,
  crash + stale lock, teleport wait, retries, bad tables, v3 upgrade, rollback refusal, shutdown. Writes pass `{ userId }`.

- **Playtest log 2026-11-23** (tests green, NOT seen in Studio): HUD 📝 Feedback (`UI/FeedbackScreen`, handler `SendFeedback`,
  topics Bug/Confusing/Idea/Fun, 1 per 20 s, 15/day); server errors (`ScriptContext.Error` + ApiService handler failures via
  `xpcall` traceback), client errors (`ReportError`, 6/min, each message once per visit) and one Session line per visit;
  `Shared/PlaytestLog` rules, `Services/PlaytestService` buffers and writes DataStore `IPQ_Playtest` keys `Feedback|Errors|Sessions:<day>`
  every 60 s + on close. Reader: Feedback > "Read log" tab (`PlaytestRead`, `state.Player.CanReadLog`: Studio or the place's creator).
  8 lots were considered: they do not fit inside the town wall (slot 6 would sit outside), so Max Players stays 4.

## Gotchas
- Panels are not redrawn by state updates while the player types in one of their text boxes (Main: `GetFocusedTextBox`);
  forms should still save what is typed on `Text` change (GuildScreen found-a-guild form does).
- Tooltips (`Kit.Hover`) skip things covered by something solid (an open panel) at the mouse (`GetGuiObjectsAtPosition`).
- Studio testing via computer use: a TextBox in the game view needs two clicks (the first focuses the viewport); Shift+F5
  goes to whatever has focus, so use the toolbar Stop button; Rojo sometimes misses a file change (re-save the file) and
  `Source:find(...)` in the command bar (Edit context) tells whether Studio has the new code.
- Studio testing: the HUD 🧪 button opens the "Test cheats" panel (Studio only, `UI/DevScreen` -> `handlers.Dev(action, n)`, `DEV_ACTIONS` in ApiService):
  +1/5/10 levels, +5/10/25 stages (cleared like real wins, party moves there), +50M/500M gold, Sunstones, test items, Epic gear for your stage, all pets at max level,
  reset dailies (keys, dungeon bonuses, gifts, expedition ready), spawn world boss, toggle premium pass. Add new cheats there, not as new HUD buttons. SEEN in Studio 2026-11-22. Vendor prompts need you within 14 studs;
  teleport from the command bar (Client view): `game.Players.LocalPlayer.Character:PivotTo(CFrame.new(x, 4, z))` - Trainer (13.5, -5), Pet Store (-13.5, -5).
  The command bar has its own module cache, so `require(DataService).GetProfile` there returns nil.
- Studio sandbox: Test cheats "Start next season" first, then anything (+stages, dungeons, relics, claims, feeding)
  stays in memory: the profile, party record, boards and results are not saved (seen 2026-11-27). Client code changes
  need Play restarted (PlayerScripts are copied at Play start); `_G` helpers in the client command bar survive a session.
- Don't launch Studio via the Start menu while it is open: it starts a second instance (close it).
- Hook message "N unpushed commits" can be a stale tracking ref: compare `git ls-remote origin <branch>` with `git rev-parse HEAD`.
- Test files use `warn or print`; `warn` is nil in the headless harness.
- Pet level shown/used = min(stored level, owner level); a new season (owner back at level 1) shows pets low until the hero catches up; stored level is kept.
