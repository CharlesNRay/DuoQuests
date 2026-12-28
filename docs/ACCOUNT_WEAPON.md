# The account weapon (one weapon that changes form) — design draft

Owner 2026-12-28: "Maybe we can make weapons another unique aspect of the game?" then "yes ... one weapon that changes form".
Plan agreed: ONE weapon per account. It takes the form of the class you play (Warrior blade, Ranger longbow, Mage staff,
Cleric mace, Rogue daggers, Summoner grimoire). It is not a second gacha: it grows from play, mostly dungeon runs.
NOT built yet: this is the draft to build from. Questions for the owner are at the end.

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
