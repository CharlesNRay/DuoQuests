--[[
	Mercenaries (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Mercenaries

	Hired heroes that fill the empty party seats (docs/MERCENARIES.md, owner 2026-12-14). They replace the auto-scaling
	companions. A merc's level is its owner hero's level; it wears a copy of its owner's worn gear at its Quality (a
	fraction of the gear's stats); it has its own pet (only it uses it) and its own skills (no wishes).

	Prices are in WINS: a price of 30 costs what 30 wins at the hero's furthest stage pay (Progression.GoldCurve x
	Economy.RewardScale x Economy.FightPay), so prices stay meaningful from stage 5 to stage 300.
]]

return {
	BoardSize = 4, -- offers on the Mercenary NPC's board
	RosterSize = 6, -- mercs a hero can keep (starters count)
	PartySize = 3, -- mercs in the party at once (Party.SEATS 4 minus the hero)
	UseCooldown = 30, -- seconds between "Use my mercenaries" presses in one party

	-- board offers: rarity odds (weights), quality range at hire, the quality cap, hire price (wins), skills beyond the
	-- class's 4 starters, and the pet that comes with it (rarity weights, rank)
	Rarities = {
		Common = { Weight = 60, Quality = { 0.85, 0.89 }, Cap = 0.92, Price = 20, ExtraSkills = 0, Pet = { Common = 80, Rare = 20 }, PetRank = 1 },
		Rare = { Weight = 28, Quality = { 0.88, 0.92 }, Cap = 0.95, Price = 50, ExtraSkills = 1, Pet = { Common = 30, Rare = 60, Epic = 10 }, PetRank = 2 },
		Epic = { Weight = 10, Quality = { 0.91, 0.95 }, Cap = 0.98, Price = 120, ExtraSkills = 2, Pet = { Rare = 40, Epic = 55, Legendary = 5 }, PetRank = 3 },
		Legendary = { Weight = 2, Quality = { 0.94, 0.97 }, Cap = 1.0, Price = 300, ExtraSkills = 3, Pet = { Epic = 60, Legendary = 40 }, PetRank = 4 },
	},
	RarityOrder = { "Common", "Rare", "Epic", "Legendary" },

	-- the free starters every hero gets (today's companions, kept with their names and bonds)
	Starter = { Quality = 0.85, Cap = 0.88, PetRank = 1 },
	StarterNames = { Cleric = "Mira", Warrior = "Brom", Mage = "Ilsa", Ranger = "Wren", Rogue = "Vex", Summoner = "Morrow" },
	StarterOrder = { "Cleric", "Warrior", "Mage", "Ranger", "Rogue", "Summoner" },

	-- refreshing the board: free once a day, then Refresh wins, x RefreshGrowth for each more that day
	Refresh = 8,
	RefreshGrowth = 2,

	-- raising quality: +QualityStep for QualityPrice wins (x1.15 per step already bought on that merc)
	QualityStep = 0.01,
	QualityPrice = 6,
	QualityGrowth = 1.15,
	-- feeding gear: a piece adds FeedShare x (its Item Power / the Item Power of a normal piece for the hero's
	-- furthest stage) x QualityStep. Fed gear pays no gold.
	FeedShare = 0.5,

	-- skill ranks: each rank adds 1 to that skill's level when the merc fights (skill levels still cap at 40)
	MaxSkillRank = 10,
	RankPrice = 5, -- wins for rank 1, x RankGrowth per rank
	RankGrowth = 1.35,

	-- names for hired mercs (picked at random, may repeat across heroes)
	Names = {
		"Aldric", "Bryn", "Cassia", "Dorin", "Elowen", "Fenna", "Garrick", "Hesper", "Isolde", "Joran", "Kael", "Lyra",
		"Maren", "Nyx", "Orin", "Perrin", "Quill", "Rowan", "Sable", "Tamsin", "Ulric", "Vesna", "Wynn", "Yara", "Zev",
		"Ash", "Briar", "Corin", "Dagny", "Ember", "Falk", "Gwen", "Hale", "Ivo", "Juno", "Kestrel", "Linnea", "Moss",
	},
}
