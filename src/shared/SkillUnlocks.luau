--[[
	SkillUnlocks (ModuleScript)
	Location: ReplicatedStorage > Shared > SkillUnlocks

	2026-12-28 (owner): skills are no longer wished. A hero gets them with progress (Config/SkillProgress.Unlocks):
	  - the class's DefaultLoadout from the start (role skill + interrupt, ProfileTemplate.GrantClassStarters),
	  - the other class skills one per stage boss (ClassStages), in ClassOrder or AbilityPool order,
	  - a path's first PathAtPick skills when it is picked, then one per PathEvery stages from max(PathFrom, the boss
	    stage before the frontier at the pick). An advanced path counts from its own pick.
	Season.HighestStage is the frontier (the stage being fought): a stage counts once HighestStage is past it.
	Season.PathUnlockFrom[pathId] = the frontier when that path was first seen here (set by Sync).

	Sync also retires what skill wishes left in old saves (Retire): SkillWish tickets and skill picks become Pet Wishes,
	spare copies become Skill Shards. It runs on every clear, path pick and state build, so late grants are caught too.

	  SkillUnlocks.Schedule(profile)  -> { { Id, Stage, Path? } ... } every skill this hero can unlock (Stage 0 = now)
	  SkillUnlocks.Sync(profile)      -> { newly owned ids } (also runs Retire)
	  SkillUnlocks.Locked(profile)    -> { [id] = stage } skills of the schedule not owned yet
	  SkillUnlocks.Next(profile)      -> { Id, Stage } the next one, or nil
	  SkillUnlocks.Retire(season)     -> { PetWish, Shards } what it converted (zeros when nothing)
]]

local Classes = require(script.Parent.Config.Classes)
local Abilities = require(script.Parent.Config.Abilities)
local Config = require(script.Parent.Config.SkillProgress)
local Subclasses = require(script.Parent.Subclasses)
local SkillProgress = require(script.Parent.SkillProgress)

local SkillUnlocks = {}
local U = Config.Unlocks

function SkillUnlocks.ClassOrder(classId)
	local class = Classes[classId]
	if class == nil then
		return {}
	end
	local starters = {}
	for _, id in ipairs(class.DefaultLoadout) do
		starters[id] = true
	end
	local out, seen = {}, {}
	-- Unlocks.ClassOrder[classId] first (weakest first, from runners/skillorder.luau), then any pool skill it misses
	for _, id in ipairs(U.ClassOrder[classId] or {}) do
		if table.find(class.AbilityPool, id) and not starters[id] and not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	for _, id in ipairs(class.AbilityPool) do
		if not starters[id] and not seen[id] then
			table.insert(out, id)
		end
	end
	return out
end

-- a path's skills in unlock order: Unlocks.PathOrder[pathId] (weakest first), then any skill of the path it misses
function SkillUnlocks.PathOrder(def)
	local listed = U.PathOrder and U.PathOrder[def.Id]
	if listed == nil then
		return def.Skills or {}
	end
	local out, seen = {}, {}
	for _, id in ipairs(listed) do
		if table.find(def.Skills or {}, id) and not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	for _, id in ipairs(def.Skills or {}) do
		if not seen[id] then
			table.insert(out, id)
		end
	end
	return out
end

local function classStage(i)
	local list = U.ClassStages
	return list[i] or (list[#list] + (i - #list) * 10)
end

-- the boss stage at or before the frontier when the path was picked, never below PathFrom
local function pathBase(season, pathId)
	local from = season.PathUnlockFrom and season.PathUnlockFrom[pathId] or season.HighestStage or 1
	return math.max(U.PathFrom, math.floor(((tonumber(from) or 1) - 1) / 10) * 10)
end

function SkillUnlocks.Schedule(profile)
	local season = profile.Season
	local classId = season.ClassId
	local out = {}
	if Classes[classId] == nil then
		return out
	end
	for i, id in ipairs(SkillUnlocks.ClassOrder(classId)) do
		if Abilities[id] then
			table.insert(out, { Id = id, Stage = classStage(i) })
		end
	end
	local current = Subclasses.Current(profile, classId)
	if current then
		for _, def in ipairs(Subclasses.Chain(current)) do
			local base = pathBase(season, def.Id)
			for j, id in ipairs(SkillUnlocks.PathOrder(def)) do
				if Abilities[id] then
					local stage = if j <= U.PathAtPick then 0 else base + (j - U.PathAtPick) * U.PathEvery
					table.insert(out, { Id = id, Stage = stage, Path = def.Id })
				end
			end
		end
	end
	return out
end

local function cleared(season, stage)
	return stage <= 0 or (tonumber(season.HighestStage) or 1) > stage
end

function SkillUnlocks.Retire(season)
	local got = { PetWish = 0, Shards = 0 }
	local currencies = season.Currencies
	local stash = season.Stash
	if type(currencies) == "table" then
		local picks = tonumber(currencies.SkillPicks) or 0
		if picks > 0 then
			got.PetWish += math.floor(picks) * Config.Retired.SkillPickToPetWish
		end
		if currencies.SkillPicks ~= nil then
			currencies.SkillPicks = 0
		end
	end
	if type(stash) == "table" then
		local tickets = tonumber(stash.SkillWish) or 0
		if tickets > 0 then
			got.PetWish += math.floor(tickets) * Config.Retired.SkillWishToPetWish
		end
		stash.SkillWish = nil
	end
	if type(season.SkillState) == "table" then
		for _, s in pairs(season.SkillState) do
			if type(s) == "table" and (tonumber(s.Copies) or 0) > 0 then
				got.Shards += math.floor(s.Copies) * Config.CopyToShards
				s.Copies = 0
			end
		end
	end
	if got.PetWish > 0 then
		season.Stash = season.Stash or {}
		season.Stash.PetWish = (season.Stash.PetWish or 0) + got.PetWish
	end
	if got.Shards > 0 and type(currencies) == "table" then
		currencies.Shards = (currencies.Shards or 0) + got.Shards
	end
	return got
end

function SkillUnlocks.Sync(profile)
	local season = profile.Season
	if type(season) ~= "table" or type(season.OwnedAbilities) ~= "table" then
		return {}
	end
	SkillUnlocks.Retire(season)
	local current = Subclasses.Current(profile, season.ClassId)
	if current then
		season.PathUnlockFrom = season.PathUnlockFrom or {}
		for _, def in ipairs(Subclasses.Chain(current)) do
			if season.PathUnlockFrom[def.Id] == nil then
				season.PathUnlockFrom[def.Id] = tonumber(season.HighestStage) or 1
			end
		end
	end
	local new = {}
	for _, entry in ipairs(SkillUnlocks.Schedule(profile)) do
		if season.OwnedAbilities[entry.Id] == nil and cleared(season, entry.Stage) then
			SkillProgress.Receive(season, entry.Id)
			table.insert(new, entry.Id)
		end
	end
	return new
end

function SkillUnlocks.Locked(profile)
	local out = {}
	local owned = profile.Season.OwnedAbilities or {}
	for _, entry in ipairs(SkillUnlocks.Schedule(profile)) do
		if owned[entry.Id] == nil then
			out[entry.Id] = entry.Stage
		end
	end
	return out
end

function SkillUnlocks.Next(profile)
	local best
	local owned = profile.Season.OwnedAbilities or {}
	for _, entry in ipairs(SkillUnlocks.Schedule(profile)) do
		if owned[entry.Id] == nil and (best == nil or entry.Stage < best.Stage) then
			best = entry
		end
	end
	return if best then { Id = best.Id, Stage = best.Stage } else nil
end

return SkillUnlocks
