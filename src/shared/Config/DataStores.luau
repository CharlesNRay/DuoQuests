--[[
	DataStores (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > DataStores

	Every DataStore name starts with Prefix (player saves, parties, guilds, leaderboards, season results and
	histograms, the season boss, the playtest log). Changing it starts the game from nothing: every save, party,
	guild and board is new and the old ones are simply never read again (they are not deleted).

	Owner 2026-12-14: early access progress is KEPT through the official launch (no reset). The only time Prefix may
	still change is BEFORE the first public players are in (a clean start that drops the playtest data). NEVER change
	it once players have saves: that would wipe every player's progress.
]]
return {
	Prefix = "IPQ_",
}
