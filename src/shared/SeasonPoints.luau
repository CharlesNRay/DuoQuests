--[[
	SeasonPoints (ModuleScript)
	Location: ReplicatedStorage > Shared > SeasonPoints

	The season score (2026-12-09, heroes stay forever). Ranked on the season board, the Top % brackets and the prize
	instead of the furthest stage. Account-wide, earned from season activities only (Config/Seasons.Points), at most
	DailyCap a day (UTC). Points earned while playing a class also count for that class's season board.

	  SeasonPoints.Get(profile, seasonId)              -> points this season (0 for an older season's record)
	  SeasonPoints.ForClass(profile, seasonId, classId) -> points earned while playing that class
	  SeasonPoints.Add(profile, source, count?, now?)  -> points added (source = a key of Config/Seasons.Points)
	  SeasonPoints.Today(profile, now?)                -> points counted toward today's cap, the cap

	Data: Permanent.SeasonPoints = { SeasonId, Total, Day, Today, Week, ThisWeek, ByClass = { [classId] = n } }
]]

local Config = require(script.Parent.Config.Seasons)

local SeasonPoints = {}

local UNCAPPED = { Weekly = true, WeeklyBonus = true }

local function record(profile, seasonId)
	local r = profile.Permanent.SeasonPoints
	if r == nil or r.SeasonId ~= seasonId then
		r = { SeasonId = seasonId, Total = 0, Day = 0, Today = 0, ByClass = {} }
		profile.Permanent.SeasonPoints = r
	end
	r.ByClass = r.ByClass or {}
	return r
end

function SeasonPoints.Get(profile, seasonId)
	local r = profile.Permanent.SeasonPoints
	if r == nil or r.SeasonId ~= seasonId then
		return 0
	end
	return r.Total or 0
end

function SeasonPoints.ForClass(profile, seasonId, classId)
	local r = profile.Permanent.SeasonPoints
	if r == nil or r.SeasonId ~= seasonId or r.ByClass == nil then
		return 0
	end
	return r.ByClass[classId] or 0
end

function SeasonPoints.Today(profile, now)
	local cfg = Config.Points
	local r = profile.Permanent.SeasonPoints
	local day = (now or os.time()) // 86400
	if r == nil or r.SeasonId ~= profile.Season.SeasonId or r.Day ~= day then
		return 0, cfg.DailyCap
	end
	return r.Today or 0, cfg.DailyCap
end

function SeasonPoints.Add(profile, source, count, now)
	local cfg = Config.Points
	local each = cfg[source]
	if type(each) ~= "number" or profile.Permanent == nil or profile.Season == nil then
		return 0
	end
	local amount = math.max(0, math.floor(each * (count or 1)))
	if amount == 0 then
		return 0
	end
	local r = record(profile, profile.Season.SeasonId)
	local day = (now or os.time()) // 86400
	if UNCAPPED[source] then
		local week = (day + 3) // 7 -- weeks start on Monday (UTC), as the weekly quests
		if r.Week ~= week then
			r.Week, r.ThisWeek = week, 0
		end
		amount = math.min(amount, math.max(0, (cfg.WeeklyCap or math.huge) - (r.ThisWeek or 0)))
		r.ThisWeek = (r.ThisWeek or 0) + amount
	else
		if r.Day ~= day then
			r.Day, r.Today = day, 0
		end
		amount = math.min(amount, math.max(0, cfg.DailyCap - (r.Today or 0)))
		r.Today = (r.Today or 0) + amount
	end
	if amount > 0 then
		r.Total = (r.Total or 0) + amount
		local classId = profile.Season.ClassId
		if classId then
			r.ByClass[classId] = (r.ByClass[classId] or 0) + amount
		end
	end
	return amount
end

return SeasonPoints
