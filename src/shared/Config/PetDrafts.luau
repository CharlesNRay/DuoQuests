--[[
	PetDrafts (ModuleScript, data only): pets designed but NOT in the game yet (owner 2026-12-06: "creating them and having
	them on the back burner in case we do decide to add them in wouldn't be bad").

	Nothing reads this module except Models.Pet (so a draft can be built and looked at in Studio:
	require(Battle.Models).Pet("Kitsune")) and tools/sim/petview/check.py (checks every draft's 3D model from four sides).
	No draft is in Config/Pets Order, a banner, a shop or a reward: to ship one, move its entry into Config/Pets Defs, add
	it to Order and a banner's Featured pair, and run tools/icons/icons.py.

	Each draft tries one of the owner's ideas for new Legendaries (see docs/PETS_SEASONS.md):
	  Kitsune       ONE stat, higher than any two-stat pet (Share 1.6, a two-stat pet totals 1.2)
	  Cinderwing    THREE stats (shares 0.5 + 0.4 + 0.4 = 1.3: a little more in total, less of each)
	  Packmaster    a CLASS stat: PetDamage for a Beastmaster, Attack for everyone else (Mechanic "ForPaths", needs code)
	  Glimmerjelly  a PARTY buff: its stat goes to every hero in the fight, at a third of the size (Mechanic "Party",
	                needs code in StageRunner.NewParty: party-wide mods like Party Spirit)
	Stats use the same Share units as Config/Pets (StatUnits x RarityMult.Legendary 3.2).
]]

return {
	Defs = {
		Kitsune = {
			Id = "Kitsune", DisplayName = "Kitsune", Rarity = "Legendary", Draft = true,
			Look = { Shape = "Kitsune", Color = { 250, 236, 220 }, Accent = { 255, 140, 60 }, Size = 1.6 },
			Stats = { { Stat = "Attack", Share = 1.6 } }, -- one stat, the biggest single number of any pet
			Skill = { Name = "Foxfire Trio", Text = "Three foxfires strike your target, one after another." },
			Idea = "Single stat, higher than normal: the pure-damage pick. A maxed Ember Drake (Attack 0.7 + Crit damage 0.5) still has more in total.",
		},
		Cinderwing = {
			Id = "Cinderwing", DisplayName = "Cinderwing", Rarity = "Legendary", Draft = true,
			Look = { Shape = "Phoenix", Color = { 255, 150, 40 }, Accent = { 255, 230, 120 }, Size = 1.5 },
			Stats = { { Stat = "Attack", Share = 0.5 }, { Stat = "MaxHealth", Share = 0.4 }, { Stat = "Haste", Share = 0.4 } },
			Skill = { Name = "Rebirth Flame", Text = "Once a fight, a fallen ally rises in flame with a quarter of its health." },
			Idea = "Three stats: a bit of everything, good for any class, best at none.",
		},
		Packmaster = {
			Id = "Packmaster", DisplayName = "Packmaster", Rarity = "Legendary", Draft = true,
			Look = { Shape = "Pup", Color = { 120, 110, 105 }, Accent = { 90, 200, 255 }, Size = 1.6 },
			Stats = { { Stat = "MaxHealth", Share = 0.5 } },
			Mechanic = { Kind = "ForPaths", Paths = { "Beastmaster" }, Stat = "PetDamage", Share = 0.9, Else = { Stat = "Attack", Share = 0.7 } },
			Skill = { Name = "Pack Howl", Text = "Your pets (both, for a Beastmaster) hit harder for a few seconds." },
			Idea = "A class pet: PetDamage for a Beastmaster, plain Attack for everyone else.",
		},
		Glimmerjelly = {
			Id = "Glimmerjelly", DisplayName = "Glimmerjelly", Rarity = "Legendary", Draft = true,
			Look = { Shape = "Jelly", Color = { 150, 120, 255 }, Accent = { 120, 255, 230 }, Size = 1.6 },
			Stats = { { Stat = "MaxHealth", Share = 0.5 } },
			Mechanic = { Kind = "Party", Stat = "Haste", Share = 0.35 }, -- every hero in the fight gets this (its owner too)
			Skill = { Name = "Tide Pulse", Text = "A soothing pulse heals the whole party a little." },
			Idea = "A party pet: its Haste goes to all four heroes, so a team wants one jelly, not four.",
		},
	},
}
