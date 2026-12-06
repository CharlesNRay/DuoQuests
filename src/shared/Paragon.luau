--[[
	Paragon (ModuleScript): levels past the level cap (owner 2026-12-06: progression that keeps going after level 120).

	From level 90 (Config OpenLevel, with the advanced subclass) XP fills Paragon levels too, and past the cap
	only Paragon (Progression.AddXP, Season.Paragon = { Level, XP, Spent }). Every level is one
	point. A point spent on a stat gives Config Economy.Paragon.PerPoint to it; a point left unspent still gives
	Unspent to Attack, Health and Defense each, so a player who never opens the screen keeps the old automatic bonus.
	No cap (Economy.Paragon.Max = nil): each level costs a little more XP than the one before.

	  Paragon.Info(season)                 -> { Open, Level, XP, Need, Free, Spent = { [stat] = n }, Stats = {...}, PerPoint, Unspent }
	  Paragon.Spend(season, stat, count)   -> true, spent | false, reason  ("Locked", "BadStat", "NoPoints")
	  Paragon.Reset(season)                -> points freed (free)
	  Paragon.AutoSpend(season)            -> points spent, split evenly over the stats (the bot and the Auto button)
	  Paragon.Mods(season, balanced)       -> { { Stat, Mode, Value, Source = "Paragon" } } for StatCalc (ExtraMods);
	                                          balanced = every point counted as an even split (companions: the owner's
	                                          own split may not fit their role)
]]
local Economy = require(script.Parent.Config.Economy)

local Paragon = {}

-- stat id (saved key) -> sim stat and the label shown
Paragon.STATS = {
	{ Id = "Attack", Stat = "Attack", Name = "Attack", Glyph = "⚔️" },
	{ Id = "Health", Stat = "MaxHealth", Name = "Health", Glyph = "❤️" },
	{ Id = "Defense", Stat = "Defense", Name = "Defense", Glyph = "🛡️" },
}
local byId = {}
for _, def in ipairs(Paragon.STATS) do
	byId[def.Id] = def
end

local function cfg()
	return Economy.Paragon
end

-- the level Paragon opens at (90, with the advanced subclass)
function Paragon.OpenLevel()
	return cfg().OpenLevel or Economy.MaxLevel
end

local function record(season)
	season.Paragon = season.Paragon or { Level = 0, XP = 0 }
	local para = season.Paragon
	if type(para.Spent) ~= "table" then
		para.Spent = {}
	end
	return para
end

local function spentTotal(para)
	local n = 0
	for _, def in ipairs(Paragon.STATS) do
		n += math.max(0, math.floor(tonumber(para.Spent and para.Spent[def.Id]) or 0))
	end
	return n
end

function Paragon.Free(season)
	local para = season.Paragon
	if not para then
		return 0
	end
	return math.max(0, (para.Level or 0) - spentTotal(para))
end

function Paragon.Info(season)
	local Progression = require(script.Parent.Progression)
	local para = season.Paragon or { Level = 0, XP = 0 }
	local spent = {}
	for _, def in ipairs(Paragon.STATS) do
		spent[def.Id] = math.max(0, math.floor(tonumber(para.Spent and para.Spent[def.Id]) or 0))
	end
	local stats = {}
	for _, def in ipairs(Paragon.STATS) do
		table.insert(stats, { Id = def.Id, Name = def.Name, Glyph = def.Glyph })
	end
	return {
		Open = season.Level >= Paragon.OpenLevel(),
		OpenLevel = Paragon.OpenLevel(),
		Level = para.Level or 0,
		XP = para.XP or 0,
		Need = Progression.ParagonXPToNext(para.Level or 0),
		Free = Paragon.Free(season),
		Spent = spent,
		Stats = stats,
		PerPoint = cfg().PerPoint,
		Unspent = cfg().Unspent,
	}
end

function Paragon.Spend(season, statId, count)
	local def = byId[statId]
	if not def then
		return false, "BadStat"
	end
	if season.Level < Paragon.OpenLevel() or not season.Paragon then
		return false, "Locked"
	end
	count = math.floor(tonumber(count) or 1)
	if count < 1 then
		return false, "BadStat"
	end
	local para = record(season)
	local n = math.min(count, Paragon.Free(season))
	if n <= 0 then
		return false, "NoPoints"
	end
	para.Spent[statId] = (tonumber(para.Spent[statId]) or 0) + n
	return true, n
end

function Paragon.Reset(season)
	local para = season.Paragon
	if not para or not para.Spent then
		return 0
	end
	local n = spentTotal(para)
	para.Spent = {}
	return n
end

function Paragon.AutoSpend(season)
	if season.Level < Paragon.OpenLevel() or not season.Paragon then
		return 0
	end
	local para = record(season)
	local total = 0
	while Paragon.Free(season) > 0 do
		-- the stat with the fewest points next (ties in list order), so the split stays even
		local pick, low = nil, math.huge
		for _, def in ipairs(Paragon.STATS) do
			local have = tonumber(para.Spent[def.Id]) or 0
			if have < low then
				pick, low = def.Id, have
			end
		end
		para.Spent[pick] = low + 1
		total += 1
	end
	return total
end

function Paragon.Mods(season, balanced)
	local para = season.Paragon
	local level = para and para.Level or 0
	if level <= 0 then
		return {}
	end
	local c = cfg()
	local values = {}
	if balanced then
		for _, def in ipairs(Paragon.STATS) do
			values[def.Stat] = level * c.PerPoint / #Paragon.STATS
		end
	else
		local free = Paragon.Free(season)
		for _, def in ipairs(Paragon.STATS) do
			local spent = math.max(0, math.floor(tonumber(para.Spent and para.Spent[def.Id]) or 0))
			values[def.Stat] = spent * c.PerPoint + free * c.Unspent
		end
	end
	local mods = {}
	for _, def in ipairs(Paragon.STATS) do
		local v = values[def.Stat]
		if v > 0 then
			table.insert(mods, { Stat = def.Stat, Mode = "Mul", Value = v, Source = "Paragon" })
		end
	end
	return mods
end

return Paragon
