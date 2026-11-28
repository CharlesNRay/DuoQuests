--[[
	Tides (ModuleScript, data only): the season mechanic "Elemental Tides" (docs/SEASONS.md), on in any season whose
	Config/Seasons entry has Mechanic = "Tides". DRAFT 2026-11-28: built for the owner to try (Studio "Start next season"
	runs the draft season 2), not on any real season yet.

	Every week of the season one element rises (week 1 the first in Order, and so on, round again after the last).
	Stages in the rising element's zones are tougher but pay more, so the week changes where it is worth fighting:
	push through a rising zone, or farm one on the map.

	Attunement (owner 2026-11-28, replaces the weekly class spotlight): every zone's monsters carry their zone's element
	all season (dungeons, world boss, raids do not). A player attunes any of their skills to an element (free, any time,
	this season only). An attuned skill hits harder against the element it beats and softer against the one that beats
	it; a monster hits harder any hero who has a skill equipped that is attuned to an element the monster beats.
	The circle: Fire > Frost > Storm > Fire. Void beats all three AND is beaten by all three, and a Void skill hits
	Void and non-elemental foes softer (Combat/TideMatch).

	  Zones[element]  zone indexes (Config/Zones order, 1-20; zones past 200 loop round to the same themes)
	  Power           rising zones: enemy health and attack x(1 + Power)
	  GoldGain/XPGain rising zones: extra gold and XP on every win there (added like the other gain bonuses)
	  RuneRolls       rising zones: extra rune drop rolls on a win there (runes mostly drop on frontier wins)
	  Beats[a][d]     element a beats element d
	  Attune          damage factors: Strong (attuned skill vs an element it beats), Weak (vs one that beats it),
	                  VoidDull (Void skill vs Void or a non-elemental foe), Exposed (a monster vs a hero attuned to an
	                  element the monster beats), VoidExposed (the same when that element is Void)
]]
return {
	Mechanic = "Tides",
	Week = 7 * 86400,
	Order = { "Fire", "Storm", "Frost", "Void" },
	Elements = {
		Fire = { Name = "Fire Tide", Short = "Fire", Glyph = "🟠", Color = { 255, 120, 40 }, Zones = { 1, 5, 7, 13, 18 } }, -- Sunny Meadow, Sunbaked Dunes, Ember Wastes, Phoenix Pyre, Radiant Sanctum
		Storm = { Name = "Storm Tide", Short = "Storm", Glyph = "🔵", Color = { 90, 160, 255 }, Zones = { 8, 9, 11, 12, 19 } }, -- Mirewood Swamp, Sunken Ruins, Stormspire Peaks, Tidal Deep, Slime Meadows
		Frost = { Name = "Frost Tide", Short = "Frost", Glyph = "⚪", Color = { 190, 235, 255 }, Zones = { 3, 6, 10, 15, 16 } }, -- Stonebreak Hills, Frostpeak Pass, Cloud Spire, Aurora Wastes, Astral Expanse
		Void = { Name = "Void Tide", Short = "Void", Glyph = "🟣", Color = { 180, 80, 255 }, Zones = { 2, 4, 14, 17, 20 } }, -- Whispering Forest, Glimmer Cave, Glowshroom Hollow, Void Rift, Arcane Archive
	},
	Power = 0.1, -- was 0.2 (2026-11-28 sim: rising zones won 45% vs 55%, gold/h below calm, L100 stage -8)
	GoldGain = 1.0,
	XPGain = 0.25,
	RuneRolls = 1,
	Beats = {
		Fire = { Frost = true, Void = true },
		Frost = { Storm = true, Void = true },
		Storm = { Fire = true, Void = true },
		Void = { Fire = true, Frost = true, Storm = true },
	},
	-- VoidExposed: a Void-attuned hero is hit harder by every non-Void zone, so it takes less than Exposed (owner
	-- 2026-11-28: soften Void into a real gamble; at Exposed it was a trap, BALANCE.md "Tidebreak attunement")
	Attune = { Strong = 1.3, Weak = 0.85, VoidDull = 0.8, Exposed = 1.2, VoidExposed = 1.08 },
}
