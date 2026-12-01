# Set pieces rework (plan, owner-approved direction 2026-12-01, NOT built)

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
