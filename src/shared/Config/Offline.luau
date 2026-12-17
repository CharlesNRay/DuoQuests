--[[
	Offline (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Offline

	How much a party earns while BOTH players are logged out. Offline farming is
	always reduced, and it never moves the frontier. The longer the party is away,
	the lower the rate gets, and nothing more is paid past MaxAwaySeconds (7 days). Starting values, adjust with data.
]]

return {
	-- Rate tiers by time away. `Until` is seconds since the party was last
	-- active; the last tier covers everything after it.
	Tiers = {
		-- halved 2026-12-03 (owner): at 50/30/15% a player online 30 min a day reached L80 in 6-8 days (60-74 of the 80
		-- levels from away XP), as fast as ~8 h a day of play; at 25/12/6% it takes 12-19 days (sim mode "casual")
		{ Until = 12 * 3600, Rate = 0.25 }, -- the first 12 hours pay 25%
		{ Until = 24 * 3600, Rate = 0.12 },
		{ Until = 72 * 3600, Rate = 0.06 },
		{ Until = math.huge, Rate = 0.05 },
	},

	Intermission = 2, -- seconds between fights, the same pause the live loop uses
	MinAwaySeconds = 60, -- shorter gaps are ignored
	MaxAwaySeconds = 7 * 86400, -- owner 2026-12-17: away rewards stop after 7 days (gold, XP, loot, bond XP)
	-- Away loot (owner 2026-12-03: players should log back in to loot to upgrade with). Away fights roll gear at the
	-- replay drop chance (leaning toward stale item types like live drops) and consumables at their drop chance. At
	-- the best upgrade for each item type is always kept (even past the bag size); other pieces fill free bag space up
	-- to KeepGear per return, strongest first; the rest is sold for gold. ~13 gear rolls per full-rate hour late game, so one night is ~50 rolls.
	Loot = { MaxGearRolls = 60, KeepGear = 10, MaxConsumables = 6 },
	ProbeSeed = 7919, -- fixed seed for the "can the party clear this stage?" fight
}
