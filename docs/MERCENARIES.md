# Mercenaries (plan + as built, 2026-12-14)

Status: BUILT 2026-12-14 (tests green, fuzz clean; SEEN in Studio 2026-12-15 (test season): hire board with 2nd pets, hire (new merc selected), feed view, party in/out, skill rank +1). The plan below is kept; "As built" says where the
build differs from it.

## As built (2026-12-14)

- Code: `Config/Mercenaries`, `Shared/Mercenaries` (board, hire, roster, party list, loadout, quality, feed, ranks, starters,
  `Rows` for the UI), `Party.SyncCompanions` / `Party.UseMercs` (the seats are still `party.Companions`; each seat snapshot
  carries `MercId`, `GearScale` = quality, `BondKey`), `StatCalc` / `Power` scale gear by `GearScale`. Tests:
  `MercenaryTests`, `CompanionTests`; fuzz runner covers every merc action.
- Handlers: `MercState` (rows; the first look turns the party's old companions into this hero's starters), `MercHire`,
  `MercRefresh` (both only near the captain), `MercDismiss`, `MercSetParty`, `MercLoadout`, `MercQuality`, `MercFeed`,
  `MercRank`, `PartyUseMercs`. Not built yet: `MercTalent` (talents are AutoSpend), `MercRename` (needs the text filter).
- The NPC is the **Mercenary Captain** in the Combat Arena (`World.PlazaSpots.Mercenary`, district spot (30, 22)), not the
  Market ring (it is full). Screen `UI/MercenaryScreen` (My mercenaries: party in/out, quality +1% or feed gear, skill ranks,
  dismiss with two clicks; Hire board: 4 cards + New offers). Party screen: "⚔ My mercenaries" and "Use my mercenaries".
- The skill bar is edited in Party > Their skills (only the merc's owner; saved on the merc).
- Numbers (Config/Mercenaries; prices in WINS = what that many wins at the hero's furthest stage pay):

  | Rarity | Board odds | Quality at hire | Cap | Hire | Extra skills | Pet rank |
  |---|---|---|---|---|---|---|
  | Common | 60% | 85-89% | 92% | 20 wins | 0 | 1 |
  | Rare | 28% | 88-92% | 95% | 50 | 1 | 2 |
  | Epic | 10% | 91-95% | 98% | 120 | 2 | 3 |
  | Legendary | 2% | 94-97% | 100% | 300 | 3 | 4 |
  | Starter | - | 85% | 88% | free | - | 1 |

  Higher than the plan's 70-94%: the old companions copied 100% of the gear and the balance is tuned on them.
  New offers: first a day free, then 8 wins, doubling. Quality +1%: 6 wins x1.15 per step bought. Skill rank: 5 wins x1.35
  per rank, max 10. Roster 6, party 3, board 4, "Use my mercenaries" cooldown 30 s.
- Path skills: a merc learns its path's skills by level like the companions did (added to its owned skills).
- Not built: the board does not yet show the party's missing roles first. The sim bot hires and upgrades mercs since
  2026-12-14 (`balance90` mercCare, smart planner `MERCS` lines).
- Second pet (2026-12-15, owner): every merc has a 2nd pet (`Pet2Id`/`Pet2Rank`, old mercs get one rolled from their id,
  starters a Common). It fights only while the OWNER hero has a 2nd pet slot (VIP / Beastmaster, `Pets.HasSecondSlot`);
  otherwise the screen shows it locked ("🔒 2nd pet ... needs a 2nd pet slot").
- Bug found while building (fuzzer): a skill bar list with a hole (`{ nil, "a", "b", "c" }`) passed the check unchecked
  (ipairs stops at the hole) and made the save unsavable in the fuzzer; through a remote such a list arrives with string
  keys and was stored as a junk bar. `Skills.ValidateLoadout` now refuses anything but a plain list 1..n (this also
  covers the old ghost skill bars).

Mercenaries replace the auto-scaling companions (Mira, Brom, Ilsa ...). Friends stay the best way to fill a party; mercs fill
the seats nobody plays in. A player hires mercs at the Mercenary NPC, keeps the ones they like, and edits them like their own
hero. A merc is weaker than a real player at the same level, but close (rule kept from the companions:
"companions a bit weaker than a real player but close, no real-player bonus").

## Owner decisions (2026-12-14)

- A merc has its OWN pet, which only that merc uses. It never borrows the player's pets.
- A merc's level is always its owner hero's level (no separate merc XP).
- A merc's gear grows on its own: no bag and no gear slots to manage (see "Gear" for how).
- The roster is PER HERO (each hero has its own mercs, like its own party).
- Skills and pet are final: no wishes for mercs. The player can rank up a merc's skills and edit its skill bar and talents.
- Up to 3 mercs in a party (Party.SEATS 4 minus the real players).
- Free basic starter mercs (today's companions) are meant to be replaced by friends or hired mercs.
- Party of 2-3 real players: the mercs of whoever LAST pressed "Use my mercenaries" fill the free seats.

## How it plays

1. The **Mercenary NPC** (a new plaza vendor, Market ring) shows a board of 4 offers at the hero's level.
2. Each offer shows: name, class + path, rarity (Common / Rare / Epic / Legendary), quality %, its 4 skills, its pet, and the IP
   it would fight with. Hiring costs gold (more for higher rarity). The board refreshes free once a day; extra refreshes cost
   gold (rising price each time, reset daily).
3. Hired mercs go to the hero's **roster** (6 places). Up to 3 are **in the party** (picked on the Mercenaries screen).
   Dismiss frees a place (two-click confirm; a dismissed merc is gone for good).
4. **Hero > Mercenaries** (or the Party screen): pick a merc to edit its skill bar order, talent tree, passives, rank up a
   skill (gold, later also Skill Shards), raise quality (gold or feed gear), rename.
5. In a party with friends: each real player takes a seat, the rest are filled by the active player's mercs (see "Parties").

## What a merc is

Stored per hero: `profile.Season.Mercs = { Next = n, Roster = { [mercId] = merc }, Party = { mercId, ... }, Board = {...} }`.
Ids are strings ("m17"), never reused (`Next` only grows), so no gappy number keys (DataSafety rule).

A merc: `{ Id, Name, ClassId, SubclassId, Rarity, Quality, Skills = { owned ids }, Loadout, SkillRanks, Talents,
PassiveIds, PetId, PetRank, HiredAt, Starter? }`.

| Part | Rule |
|---|---|
| Level | = owner hero's level |
| Path | rolled at hire from paths open at that level; a merc hired before L30 picks its class's first path at L30 automatically |
| Skills | rolled at hire: 4-6 skills of its class + path (rarity gives more and better skills); final, can be ranked up |
| Talents | same points as a hero of its level (Talents trees), editable, AutoSpend by default |
| Passives | as companions now: slots by frontier, its path's own first; editable from its own pool |
| Pet | rolled at hire (rarity follows the merc's rarity, capped); pet level = owner hero level; rank fixed at hire |
| Gear | see below |
| Ascension (Paragon) | even split of the owner's points (as companions now) |
| Bestiary / pet collection mods | the owner hero's (as companions now) |
| Party Spirit | none (rewards real players) |

### Gear: follows YOUR gear, not the stage

The owner pointed out that a hero can climb many stages at one level, so gear tied to level falls behind. Tying it to the stage
"par" item (the bad-luck protection value) has the opposite problem: par ignores upgrades (+30), runes and set bonuses, so late
mercs would be far weaker than the hero. Today's companions copy the hero's worn gear exactly, which the balance sims are tuned
on. So:

- A merc wears a copy of its owner's worn gear (as companions now) at `Quality` % of its stats.
- Quality is rolled at hire by rarity: Common 70-80%, Rare 78-86%, Epic 84-90%, Legendary 88-94% (numbers to tune).
- Quality can be raised to its rarity's cap (Common 85, Rare 90, Epic 94, Legendary 97) with gold or by **feeding gear**:
  spare gear pieces fed to a merc add quality points by their Item Power. Locked and worn pieces cannot be fed; fed gear
  pays no gold (no sell + feed double dip).
- The hero's drops, upgrades, runes and sets lift every merc at once: no lag, no bag, no slots.

The hand-me-down idea (second best piece goes to a merc) was dropped: tiny gains, 3 mercs fighting over drops, and auto-equip /
Sell all / the bag would all need to know about mercs. Feeding gear keeps the "my old gear helps my mercs" feeling.

## Parties

- The party record keeps a SNAPSHOT of the mercs filling its seats (`party.Mercs`, like `party.Companions` now) plus
  `MercOwner` = the user id whose mercs they are. Away fights and other servers read the snapshot, never another player's profile.
- "Use my mercenaries" (Party screen, any member) makes the caller `MercOwner`: their active mercs fill the free seats. A
  member's mercs are also used automatically when the party has no `MercOwner` yet (first member to come online).
- Snapshots are refreshed while `MercOwner` is online (level, gear copy, edits), as companion ghosts are now.
- If `MercOwner` leaves the party, the mercs go with them; the next online member's mercs fill in (or starters).
- A real player joining takes a merc's seat (the last one in the owner's party order).
- Only the merc's owner can edit it. Teammates can no longer edit the seat fillers' skill bars (today anyone in the party can
  edit a companion's): a merc belongs to one hero.

## Starter mercs (migration: no reset, so existing parties keep theirs)

- Every hero gets the companions it has today as free starter mercs (`Starter = true`): same name, class, path, edited skill
  bar, and their bonds. Quality = Common 75%, cannot be raised past 80. Their bond key stays "c:<Name>".
- New heroes get the same 3 starters at their first party.
- `Party.SyncCompanions` is replaced by a merc sync; old `party.Companions` records are converted on load.
- Bonds (Season 1 mechanic): hired mercs get the key "m:<mercId>" (names can repeat or be renamed; the id cannot).

## Money

- Hiring, refreshing, quality and skill ranks cost gold: a gold sink, which late game needs (BALANCE.md "Gold sinks").
- Nothing about mercs is sold for Robux at first. If an offer refresh or a contract is ever sold for Robux or Sunstones it is a
  PAID RANDOM ITEM: odds must be shown and it must be hidden where Roblox restricts those (`Premium.IsRandom`, RestrictRandom).
  An extra roster place would be fine to sell.

## Bugs, exploits and issues to guard against (tests for each)

| Risk | Guard |
|---|---|
| Rerolling the board for free by rejoining or switching heroes | board stored in the hero's save with its day + a server seed; refresh price stored per hero and day |
| Hiring an offer twice (two quick clicks, two servers) | ApiService already runs one action at a time per player; the offer is removed from the board in the same step that adds the merc; session lock stops two servers |
| Gold going negative / NaN | price checked and taken in one step; RemoteArgs refuses NaN; every handler validates the merc id belongs to THIS hero |
| Feeding gear that is worn, locked, or another hero's | server checks the bag of the active hero; item removed before quality is added; quality capped |
| Feed + sell the same item | the item leaves the bag on feed; fed gear pays no gold |
| Editing another player's merc | handlers only touch `profile.Season.Mercs` of the caller; party snapshots are rebuilt from the owner's data, never written by teammates |
| A weak alt boosted by a strong friend's party | a merc's level and gear come from ITS owner hero; "Use my mercenaries" in a friend's high party brings mercs at the caller's level |
| Ping-pong of "Use my mercenaries" | 30 s cooldown per party; only changes who fills seats, pays nothing |
| `MercOwner` offline forever | snapshots stay (like ghosts); any online member can take over with the button |
| Party record too big | max 3 merc snapshots (same as companions today); roster max 6 per hero; DataSafety size check |
| Number-keyed tables with gaps (save breaker, happened twice) | string ids and string keys everywhere; SaveSafetyTests cover a hero with a full roster |
| Season switch | mercs kept (heroes are permanent); season mechanic fields (Tides attune) restart like the hero's; snapshots carry SeasonId (2026-12-08 bug) |
| Character switch / delete | roster lives in the hero, so a switch shows that hero's mercs; deleting a hero deletes its mercs; `CharStash` keeps the party's merc snapshot per hero |
| Pet power (pets already ~80% of damage on a maxed account) | merc pets: rarity capped (Legendary only on Legendary mercs, rare), rank fixed at hire, pet level = hero level; sim check that 3 merc pets do not outdamage the heroes |
| Mercs stronger than friends | quality caps below 100%; sims compare a merc party against a real-player party (gap target like the companion rule) |
| Team aura / class mix | duplicates allowed; the board shows the party's missing roles first so a solo player can still build tank + healer + 2 damage |
| Paid random items rule | gold only at first (see Money) |
| Sim bot | must hire, keep and upgrade mercs, or the balance numbers stop meaning anything |

## Build steps

1. `Config/Mercenaries` (rarities, quality ranges and caps, prices, board size, roster size, names) + `Shared/Mercenaries`
   (roll an offer, hire, dismiss, set party, feed, raise quality, rank skill, snapshot for fights) + tests.
2. Party: replace companions with merc snapshots (`MercOwner`, sync, join/leave, conversion of old Companions) + tests
   (PartyServiceTests: 2-3 real players, owner leaves, owner offline, button cooldown).
3. ApiService handlers (MercBoard, MercHire, MercRefresh, MercDismiss, MercSetParty, MercFeed, MercQuality, MercRank,
   MercLoadout, MercTalent, MercRename, PartyUseMercs) + fuzz runner entries.
4. Mercenary NPC (World.PlazaSpots, Hub shopNpc, Shops) + `UI/MercenaryScreen` (board, roster, edit) + Party screen button.
5. Sim bot hires and upgrades mercs; balance pass (merc party vs companion party vs real partner; pet share).
6. Studio check (test season, muted): hire, edit, feed, two clients with "Use my mercenaries", rejoin, old save conversion.
7. CLAUDE.md entry, docs/BALANCE.md section.

## Numbers still to pick (Claude proposes, owner decides)

- Hire prices per rarity, refresh price curve, quality price.
- Rarity odds on the board (e.g. Common 60 / Rare 28 / Epic 10 / Legendary 2).
- Roster size 6? Board size 4?
- Should the 3 starters be removable (dismissed) or always kept on the bench?
