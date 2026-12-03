# Set pieces rework (plan, owner-approved direction 2026-12-01; BUILT 2026-12-02, see "As built")

## Goal
Set pieces become the dungeons' reward and an active, online milestone: same item power as normal gear of that level,
but stronger (two base stats + set bonuses). Normal drops stop rolling sets.

## Rules
- **Source:** only dungeons drop set pieces, at about the dungeon's item power (its Stage). A full clear always drops one;
  partial clears may drop one per floor beaten (tune). The dungeon's own set (one set per dungeon, `Config/Gear` sets).
- **Slots:** 5 set slots: Weapon, Helmet, Armor, Pants, Boots. Ring and Amulet stay normal gear only (Trinket too if kept).
  Bonuses at 2 / 4 / 5 pieces of one set.
- **Stats:** a set piece has the normal base stat for its slot plus a second base stat (fixed per set + slot, not random).
  Same IP formula as normal gear, so a set piece is "same IP, more stats".
- **Normal gear** stays the main gear while working toward a dungeon, fills Ring/Amulet, and is sold for gold.
- **Access:** a dungeon can be challenged when the party's IP (or frontier) is near its level; show "recommended IP".
- **Dungeon tiers:** add more dungeons (or difficulty steps per dungeon) so sets keep up with the frontier past stage 35.
- **Rewards balance:** a dungeon clear must out-earn an expedition of similar time (today a 30 min Short Scout pays more
  gold than a full Frostbound Spire clear).
- **Robux:** no growing Robux set (it would replace the grind). Optional cosmetic set looks instead.

## Code touch points
- `src/shared/Gear.luau`: RollDrop (stop rolling SetId on stage drops), set item creation (second stat), `Gear.SetCounts` /
  set bonus mods (2/4/5), StatOf/BaseStat/ItemPower for two-stat items, Upgrade + MoveUpgrade/MoveRune for set pieces.
- `src/shared/Config/Gear.luau`: sets per dungeon (name, pieces, second stats, bonuses), slot list.
- `src/shared/Activities.luau`: `chestFor` / `DungeonRewards` add the set piece; RewardText shows it.
- Migration (ProfileTemplate / DataService load): existing set pieces from stage drops keep working (convert to the new
  set of nearest dungeon, or keep as legacy sets).
- UI: Bag gear cards + Tips.Item (second stat, set progress 2/4/5), Blacksmith, dungeon list (which set it drops).
- Tests: GearDailyTests / new SetTests (drops only from dungeons, two stats, bonuses, migration); sim bot runs dungeons
  and equips sets (`tools/sim/runners/balance90.luau`), then check L40/L100 pacing (`abl.sh`).

## As built (2026-12-02, tests green, NOT seen in Studio)
- 10 dungeons, one set each (`Activities.Dungeons` SetId): Crypt 6 Meadow Warden, Foundry 17 Emberforged, Abyss 25
  Tidebound Relics, Spire 35 Frostguard, and new Stalker's Thicket 45 (Forest Stalker), Stonebreak Quarry 55, Glimmering
  Vault 65, Buried Oasis 75, Drowned Mire 85, Skyborn Citadel 95 (Skyborn). Unlock = Stage, recommended level = Stage + 5.
- A full clear drops one set piece (power = dungeon Stage + Waves, random set slot, never auto-sold); the daily first
  full clear drops a second one. Partial clears drop none (kept simple).
- Gold per floor 18 -> 25 clears (`Activities.GoldPerFloor`; 40 at first): a full clear (100) plus its daily bonus (40) beats a 30 min Short Scout (120).
- `Config/Gear`: `SetSlots`, `SetThresholds` {2, 4, 5} (Bonus2 / Bonus4 = the old 3-piece bonus / new Bonus5),
  `Sets[i].Second` (second stat per slot, by theme), `SecondShare` 0.5, `RarityMult.Set` 1.8 -> 2.6 (between Epic 2.2
  and Legendary 3.2), `SetEquipEdge` 1.25 ("Equip best" counts a set piece's main stat x1.25).
- `Gear.SecondOf(item)`; Item Power still from the main stat only. Old set rings/amulets become Epic (`Gear.Migrate`);
  old zone-set pieces on body slots keep their set id (ids 1-10 are the same sets).
- UI: item tooltip second stat + 2/4/5 bonuses + "Drops in <dungeon>", Hero screen set rows, Blacksmith/Merchant rows,
  dungeon list reward text names the set.
- Difficulty tiers (2026-12-02): every dungeon has tier II (+100 stages) and III (+200), own ids ("Spire2"), own daily
  bonus, same set at the higher power (`Activities.TierStep/MaxTier`); the list shows one row per dungeon at its highest
  open tier (`Activities.ListFor`), the tooltip names the next tier. Recommended level past stage 100 =
  70 + (stage - 100) / 2, max 120.
- Set main stat = the best rarity that drops at the piece's power (`Gear.SetMult`: Uncommon early, Epic from ~20,
  Legendary from ~45), so a set piece is "same IP, more stats" (with 2.6 the bots never wore one past L60).
- Open: Robux cosmetic set looks.
- Pacing (2026-12-02, FrostWeaver + companion, L100 frontier, 3 seeds): old code with dungeon runs 126-168 (mean 143);
  first build (gold 40, pieces at Stage + 10) 165-215 (193); gold 25 + pieces at Stage + 5 (`SetPowerBonus`) 141-161 (152).
  L40 Warrior: 7.7-9.6 h, frontier 46-58. Pet luck (Stormhorn/Aurora) moves single seeds by 30+ stages.
