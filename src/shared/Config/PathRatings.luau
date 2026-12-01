--[[
	PathRatings (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > PathRatings

	The strengths chart (radar) for each class and path: the class picker shows it, and the level 30 path tutorial
	will (owner 2026-12-01: graph, not stars; players see the shape, never the 1-5 numbers).
	Ratings are 1-5 against every other class/path. They are hand-set from each kit (designer ratings), to be checked
	against the sim's role data (tools/sim/roles.py) before launch.
]]

return {
	Axes = { "Damage", "Survival", "Healing", "Support", "Control" },
	Ratings = {
		Warrior = { 2, 5, 1, 3, 3 }, Berserker = { 4, 3, 1, 2, 2 }, Guardian = { 2, 5, 1, 4, 4 },
		Cleric = { 2, 3, 4, 4, 1 }, Priest = { 1, 3, 5, 4, 1 }, Templar = { 4, 3, 2, 3, 3 },
		Mage = { 4, 2, 1, 2, 3 }, Pyromancer = { 5, 2, 1, 1, 2 }, FrostWeaver = { 3, 3, 1, 3, 5 },
		Ranger = { 4, 2, 1, 2, 3 }, Sharpshooter = { 5, 2, 1, 1, 3 }, Beastmaster = { 4, 3, 2, 3, 3 },
		Rogue = { 4, 2, 1, 1, 3 }, Duelist = { 4, 4, 1, 1, 2 }, Assassin = { 5, 2, 1, 2, 4 },
		Summoner = { 4, 2, 1, 2, 2 }, Necromancer = { 4, 3, 1, 1, 3 }, SpiritCaller = { 2, 3, 4, 5, 2 },
	},
}
