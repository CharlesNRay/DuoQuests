# The account weapon (one weapon that changes form) — design draft

Owner 2026-12-28: "Maybe we can make weapons another unique aspect of the game?" then "yes ... one weapon that changes form".
Plan agreed: ONE weapon per account. It takes the form of the class you play (Warrior blade, Ranger longbow, Mage staff,
Cleric mace, Rogue daggers, Summoner grimoire). It is not a second gacha: it grows from play, mostly dungeon runs.
BUILT 2026-12-30 (owner: "go ahead and build the account weapon"): see "As built" at the end; it differs from this draft
where noted there.

## What changes

- The **Weapon slot leaves the gear drops**: no more weapon drops from stages, bosses, chests, the Merchant or the dungeon
  sets (sets become 4 pieces: Helmet / Armor / Pants / Boots, bonuses at 2 and 4). Weapons in bags are sold once (gold).
- Everyone gets the weapon on their first load. It sits in the Weapon slot and cannot be taken off. Its look and name
  follow the class (`Config/Gear` ClassWeaponNoun + the class tool model `ClassWeapons.Build`).
- The **Rune Carver and Blacksmith** stop working on the weapon slot: the weapon has its own upgrades (below).

## How it grows (three tracks)

1. **Weapon level** (main stat, like today's weapon Attack): raised with **Weapon Ore**. Ore comes from dungeon runs
   (each floor won, a loot card "Ore Cache"), the dungeon daily bonus and boss first clears. Cap = hero level, so the
   weapon keeps up with the best weapon a player could have found (tuned with the bot: same Attack curve as today's
   best-of-rarity weapon at the frontier).
2. **Forms** (the "changes form" part): each class form has its own **imprint** that unlocks at weapon level 20/40/60/80:
   a passive tied to that class's role (Warrior blade: shield on taunt; Ranger bow: first shot crits; Mage staff: +1
   attunement charge; Cleric mace: heals splash; Rogue daggers: bleed on crit; Summoner grimoire: one more minion).
   A player with several heroes levels ONE weapon; each hero sees its own form and imprints.
3. **Enchant** (replaces the weapon rune): one enchant slot, rolled with **Arcane Dust** (from salvaging gear, dungeon
   loot cards); roll / keep / exchange like the Rune Carver (players already know that flow).

## Where you work on it

A **Weaponsmith** in the Market ring (or the Blacksmith gets a "Your weapon" tab): level up (ore), see the forms and the
imprints, enchant. Hero > Gear shows the weapon with a small "account weapon" tag.

## Numbers to keep

- A new player's weapon at L1 = today's Common weapon at stage 1.
- At any level the weapon = about the Epic weapon of the player's frontier (sets and Legendary drops no longer apply to
  this slot, so the weapon must not fall behind). The bot measures it (`WEAPON` lines).
- Ore per day from 3 runs ~ enough to keep up with level ups; a run-skipping player falls behind a little, not a lot.

## Save + migration

- `Permanent.Weapon = { Level, Xp, Enchant = { Stat, Tier } | nil, Roll = ... }` (account-wide), `Season` keeps nothing.
- First load: worn weapons are sold for gold (the best one sets the starting weapon level so nobody gets weaker), weapon
  runes come back as a free enchant roll.

## Questions for the owner

1. Weapon level capped by hero level, or its own track (can run ahead of a fresh alt)?
2. Do imprints go to EVERY form at once (one weapon level feeds all classes) or does each form level separately?
3. Keep a premium angle (weapon skins only) or none at all?

## As built (2026-12-30; tests green, NOT seen in Studio)

The owner said "go ahead and build" without answering the three questions, so these were picked (easy to change):
1. **Capped by hero level.** The weapon level is account-wide (`Permanent.Weapon.Level`), but you can only level it up to
   the level of the hero you play, and each hero uses min(weapon level, hero level). A new alt's weapon grows with the
   alt by itself (no ore needed until it passes the account level).
2. **One level opens every form's imprints** (levels 20 / 40 / 60 / 80).
3. **No premium angle** for now (weapon skins could come later).

Changed from the draft:
- **No Arcane Dust / separate enchant.** The Weapon slot keeps its rune (Rune Carver) and Blacksmith upgrades like every
  other worn slot (owner rule 2026-12-15: runes and upgrades belong to the slot). They stay per hero.
- **Sets are 4 pieces** (Helmet / Armor / Pants / Boots); the old 5-piece bonus was added to the 4-piece bonus, so a full
  set still gives everything it gave.

Pieces:
- `Config/Weapon` (curves, ore costs and income, imprints), `Shared/Weapon` (Sync, LevelUp, Mods, Info).
- The hero's Weapon slot holds an item with `Account = true` (its `Mult` replaces the rarity multiplier in `Gear.StatOf`);
  `Weapon.Sync` keeps it in step (GetState, every stage clear, character select, login). It cannot be unequipped,
  Equip best keeps it, weapon drops are sold at once (`Gear.Grant`), stage/boss/pity drops never roll weapons
  (`Config/Gear.DropTypes`).
- Strength: Common stage 1 weapon at level 1, ~Epic weapon of stage 90 at level 60 (`PowerAnchors`, `MultAnchors`),
  rarity colour Common -> Legendary at 120.
- Ore (`WeaponOre`, a stash item of the hero that found it, not giftable): each hero level reached 1 + level/25
  (`Progression.AddXP`), each new frontier stage 1, a stage boss first clear +2 + stage/20, each dungeon floor
  1 + dungeon stage/25, the dungeon daily bonus 5, run loot card "Ore Cache" 8. Cost per level 1 + level/10. Without
  dungeons that is ~90% of what keeping up with the hero costs (heroes level faster than they push stages early: the bot
  was L30 at stage 18, and stage ore alone left the weapon at level 10); dungeons make up the rest.
- Old saves: the worn weapon becomes the account weapon (keeps Id, rune, upgrades), raises the account level as far as the
  hero's level allows and keeps its base Attack as a floor (`Season.WeaponFloor`) until the level passes it; weapons in
  the bag are sold.
- Imprint mods ride with the hero, ghosts and fights (ApiService hero sheet, `Party.MakeSnapshot`, `StageRunner`);
  companions and mercs get none (mercs wear a copy of the weapon like the other gear).
- UI: Hero > Gear, click the weapon: level, ore, Level up / Max, the form's imprints (locked ones dim).
- Handler `WeaponLevelUp(n | "Max")`. Bot spends all ore before Equip best and prints `WEAPON` lines.
