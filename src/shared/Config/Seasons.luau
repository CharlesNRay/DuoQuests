--[[
	Seasons (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Seasons

	The season schedule. The current season is the newest one whose StartsAt has passed (Shared/SeasonClock), so a new
	season starts on its date on every server without republishing: add the next season here ahead of time and publish
	whenever. Keep seasons back to back (next StartsAt = previous EndsAt); a gap is an off-season where nothing scores.

	Heroes stay forever (owner 2026-12-09, docs/PERMANENT_PLAN.md): a season is an event on top of the game (its boss,
	mechanic, pass, board and prize). When a season starts, each character keeps everything except SeasonParts below
	(Shared/SeasonRollover, on the next join). Players online at the switch are asked to rejoin. Finished seasons'
	rewards are claimed on the Season screen.

	NEVER change a season's Id once it has started (leaderboards and DataStores are keyed by it).

	SeasonParts: the keys of a character's data (profile.Season) that start again with every season.
]]

return {
	Seasons = {
		[1] = {
			Id = 1,
			Name = "Unbroken",
			-- unix seconds; the season boss withers in the last stretch so it dies near EndsAt
			StartsAt = 1797181200, -- 2026-12-13 12:00 PM Eastern: early access launch (owner 2026-12-12); progress is KEPT at the official launch (owner 2026-12-14)
			EndsAt = 1800810000, -- 2027-01-24: a 2 week BUFFER. Early access runs 4 weeks (to 2027-01-10); the OFFICIAL launch publishes new dates
			-- (Season 1 = 2027-01-10 12:00 PM ET -> 2027-02-07 = 1799600400 -> 1802019600, Season 2 = 2027-02-07 -> 2027-03-07) and the new
			-- DataStore Prefix, so nothing ends or switches before it (owner 2026-12-12)
			-- The season's own mechanic (docs/SEASONS.md): "Bonds" (Config/Bonds) or "None".
			Mechanic = "Bonds",
			-- the season boss for this season (Bosses.SeasonCfg puts it over Config/Bosses Season): the giant who breaks
			-- every bond, with broken shackles, snapped chains and violet cracks
			Boss = {
				Name = "The Oathbreaker", DefId = "Oathbreaker",
				Look = { Color = { 70, 64, 96 }, Height = 90, EyeColor = { 190, 110, 255 }, Cracks = true, Chains = true, Material = "Basalt" },
			},
			-- this season's own prize on top of the usual rewards: the Kindred aura for everyone in the Top 20%
			Prize = { Cosmetic = "Aura_Kindred", Top = 0.2 },
		},
		[2] = {
			Id = 2,
			Name = "Tidebreak",
			-- picked by the owner 2026-11-28; back to back with season 1 (placeholder dates like season 1's: set real ones before launch)
			StartsAt = 1800810000, -- = season 1 EndsAt (2027-01-24); re-dated at the official launch (see Season 1)
			EndsAt = 1803229200, -- 4 weeks later (2027-02-21)
			-- every week one element rises (Config/Tides): its zones are tougher and pay double gold; every zone's
			-- monsters carry an element and players attune skills against them (docs/SEASONS.md)
			Mechanic = "Tides",
			Boss = {
				Name = "The Maelstrom", DefId = "Maelstrom",
				-- its own mechanic: it turns to the next tide every Every seconds (Simulation _tideCycle), and each turn
				-- breaks over the party as a surge (Surge x its attack), harder on heroes attuned to an element the new
				-- tide beats. A party with skills attuned to different elements always has something that beats it.
				TideCycle = { Order = { "Fire", "Storm", "Frost", "Void" }, Every = 15, Surge = 1.0 },
				Look = {
					Color = { 50, 90, 140 }, Height = 90, EyeColor = { 120, 220, 255 }, Cracks = true, Material = "Glacier",
					Orbs = { { 255, 110, 40 }, { 120, 190, 255 }, { 220, 240, 255 }, { 170, 70, 255 } }, -- fire, storm, frost, void
				},
			},
			Prize = { Cosmetic = "Aura_Tidebound", Top = 0.2 },
		},
	},

	-- Seasons built but not scheduled: the real calendar never starts these. Studio's "Start next season" cheat
	-- (SeasonClock.StartNext) runs the draft with the next id, so a draft can be tried before the owner picks it.
	-- To schedule one, move it into Seasons above with real dates.
	Drafts = {},

	SeasonParts = {
		"Pass", -- the season pass (levels and claims)
		"Relics", -- (old per-character relics; since 2026-12-16 they are Permanent.Relics and reset every Monday)
		"PremiumBought", -- "once a season" shop limits
		"Bonds", "BondNames", -- season 1's mechanic (titles already won stay: they are account titles)
		"Attune", -- season 2's mechanic (Tides attunement)
	},

	-- Season points (2026-12-09, heroes stay forever): the season board, Top % brackets and prize rank these, not the
	-- furthest stage (a hero from an old season would win every season). Account-wide (Permanent.SeasonPoints), from
	-- season activities only, at most DailyCap a day (UTC) so a newcomer who plays every day can reach the top 20%.
	-- Weekly quest rewards skip the daily cap and have their own WeeklyCap per account (weekly quests are per hero, so
	-- alts would add up). Bought pass levels pay nothing.
	Points = {
		DailyCap = 400,
		WeeklyCap = 730, -- 4 weekly quests + their bonus, once per account a week
		Quest = 40, -- each daily quest claimed
		QuestBonus = 60, -- all three daily quests claimed
		Weekly = 120, -- each weekly quest claimed (WeeklyCap, not DailyCap)
		WeeklyBonus = 250, -- all weekly quests claimed (WeeklyCap, not DailyCap)
		Frontier = 3, -- each new stage cleared
		SeasonBoss = 30, -- each season boss challenge
		-- (the least points to be ranked: Config/SeasonRewards.MinScore)
	},
}
