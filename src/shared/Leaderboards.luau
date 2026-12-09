--[[
	Leaderboards (ModuleScript)
	Location: ReplicatedStorage > Shared > Leaderboards

	Pure ranking rules; the server service stores and fetches the numbers.

	  Leaderboards.Categories           list of { Id, Name, Unit, Class?, AllTime? } (Class set on the per-class boards, Id "Class_<class>")
	  Leaderboards.ScoreFor(categoryId, profile)   -> whole number
	  Leaderboards.Rank(entries, limit)  entries: { { UserId, Name, Value } }
	                                     -> sorted rows { Rank, UserId, Name, Value }
	                                     (highest first; ties broken by name then id,
	                                     equal values share no rank: rank is the
	                                     position in the list)
	  Leaderboards.PositionOf(rows, userId)  -> rank or nil
	  Leaderboards.Format(categoryId, value) -> "Stage 42" / "Level 17"

	Heroes stay forever (2026-12-09), so the SEASON boards rank season points (Shared/SeasonPoints): "Points" overall and
	one per class (points earned while playing it); they are stored per season and are the season reward boards.
	Furthest stage and highest level are ALL-TIME boards (AllTime = true: one store forever, no prize).
]]

local Classes = require(script.Parent.Config.Classes)
local SeasonPoints = require(script.Parent.SeasonPoints)

local Leaderboards = {}

Leaderboards.Categories = {
	{ Id = "Points", Name = "Season points", Unit = "Points" },
	{ Id = "Stage", Name = "All-time stage", Unit = "Stage", AllTime = true },
	{ Id = "Level", Name = "All-time level", Unit = "Level", AllTime = true },
}

-- One board per class, made from Config/Classes: adding a class there adds its board (and its tab) with no other change.
-- A class with Locked = true (not playable yet) gets its board when the flag is removed.
-- The score is the season points earned while playing that class (Shared/SeasonPoints ByClass).
-- Store names are "Leaderboard_S<season>_Class_<class>", the same boards the season rewards read (see SeasonResultsService).
local classIds = {}
for classId, def in pairs(Classes) do
	if not def.Locked then
		table.insert(classIds, classId)
	end
end
table.sort(classIds)
for _, classId in ipairs(classIds) do
	table.insert(Leaderboards.Categories, { Id = "Class_" .. classId, Name = classId, Unit = "Points", Class = classId })
end

local SCORERS = {
	Points = function(profile)
		return SeasonPoints.Get(profile, profile.Season.SeasonId)
	end,
	Stage = function(profile)
		return profile.Season.HighestStage
	end,
	Level = function(profile)
		return profile.Season.Level
	end,
}

for _, category in ipairs(Leaderboards.Categories) do
	if category.Class then
		SCORERS[category.Id] = function(profile)
			return SeasonPoints.ForClass(profile, profile.Season.SeasonId, category.Class)
		end
	end
end

function Leaderboards.Category(categoryId)
	for _, category in ipairs(Leaderboards.Categories) do
		if category.Id == categoryId then
			return category
		end
	end
	return nil
end

function Leaderboards.IsCategory(categoryId)
	return SCORERS[categoryId] ~= nil
end

function Leaderboards.ScoreFor(categoryId, profile)
	local scorer = SCORERS[categoryId]
	assert(scorer ~= nil, "Unknown leaderboard category: " .. tostring(categoryId))
	return math.max(0, math.floor(scorer(profile)))
end

function Leaderboards.Rank(entries, limit)
	local sorted = {}
	for _, entry in ipairs(entries) do
		if type(entry.Value) == "number" and entry.UserId ~= nil then
			table.insert(sorted, { UserId = entry.UserId, Name = entry.Name or "?", Value = entry.Value })
		end
	end
	table.sort(sorted, function(a, b)
		if a.Value ~= b.Value then
			return a.Value > b.Value
		end
		if a.Name ~= b.Name then
			return a.Name < b.Name
		end
		return a.UserId < b.UserId
	end)
	local rows = {}
	for index, entry in ipairs(sorted) do
		if limit and index > limit then
			break
		end
		entry.Rank = index
		table.insert(rows, entry)
	end
	return rows
end

function Leaderboards.PositionOf(rows, userId)
	for _, row in ipairs(rows) do
		if row.UserId == userId then
			return row.Rank
		end
	end
	return nil
end

function Leaderboards.Format(categoryId, value)
	for _, category in ipairs(Leaderboards.Categories) do
		if category.Id == categoryId then
			if category.Unit == "Points" then
				return ("%d points"):format(value)
			end
			return ("%s %d"):format(category.Unit, value)
		end
	end
	return tostring(value)
end

return Leaderboards
