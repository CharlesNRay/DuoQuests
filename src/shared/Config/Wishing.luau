--[[
	Wishing (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Wishing

	The Wishing Tree in the plaza. 2026-12-28 (owner): ONLY PET WISHES, as eggs: every pet banner is an egg on a pedestal in
	front of the tree (Egg colours below; Battle/Hub builds them); walk up, Inspect egg shows the pets inside and their odds,
	then Hatch x1 / x10. Skill wishes are retired (skills unlock with progress, Shared/SkillUnlocks). The old notes:
	  Pet    pays a PetWish ticket or Wishstones; gives a pet (Config/Pets with Wish = true)
	  Skill  pays a SkillWish ticket or Wishstones (the same currency); gives any skill of your class (copies of owned
	         skills become XP or a waiting tier upgrade, see SkillProgress)

	Owner 2026-12-01: ONE skill wish (no Commons; three tiers made the top one the only sensible pick), and pet wishes are
	BANNERS: each features two Legendary pets, and a Legendary pull on a banner is always one of its two (no other
	Legendary comes from wishes). Swap a banner's Featured pair to rotate pets in and out later.
	Pity (per kind, shared by both pet banners): a wish is guaranteed Rare or better every PityRare wishes without one,
	Epic or better every PityEpic wishes, and (pets) Legendary every PityLegendary wishes.
	A duplicate pet raises that pet's rank (pet XP once it is at max rank).

	Every number is a PLACEHOLDER to be tuned.
]]

return {
	PityRare = 10,
	PityEpic = 10,
	PityLegendary = 90, -- pets only
	TenPullCount = 10,

	DupXP = { Common = 60, Rare = 120, Epic = 260, Legendary = 600 },

	Tiers = {
		-- Pet banners: both open from the start, same odds and price; they differ only in the two Legendary pets they feature.
		Pet = {
			{
				Id = "Blaze", Name = "Blazing Eclipse", Theme = "Fire and shadow", UnlockStage = 1, Cost = 6, Tickets = 1,
				Odds = { Common = 45, Rare = 38, Epic = 13, Legendary = 4 },
				Featured = { "EmberDrake", "Moonlynx" },
				Egg = { Shell = { 70, 34, 80 }, Spots = { 255, 130, 50 }, Glow = { 255, 150, 70 } }, -- the egg at the tree (colours 0-255)
			},
			{
				Id = "Lights", Name = "Northern Lights", Theme = "Sky and storm", UnlockStage = 1, Cost = 6, Tickets = 1,
				Odds = { Common = 45, Rare = 38, Epic = 13, Legendary = 4 },
				Featured = { "Aurora", "Stormhorn" },
				Egg = { Shell = { 36, 92, 120 }, Spots = { 130, 255, 210 }, Glow = { 120, 230, 255 } },
			},
		},
		-- One skill wish, open from the start: any class skill (and your path's) can come up with the same chance.
		Skill = {
			{
				Id = "Arcane", Name = "Arcane Wish", UnlockStage = 1, Cost = 8, Tickets = 1,
				Odds = { Common = 100 }, -- (no skill rarity: every skill of the class has the same chance)
			},
		},
	},

	TicketIds = { Pet = "PetWish", Skill = "SkillWish" },
}
