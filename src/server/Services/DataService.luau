--[[
	DataService (ModuleScript)
	Location: ServerScriptService > Server > Services > DataService

	Loads, saves and protects player profiles.

	How it protects data:
	  * Session locking: each stored record carries a lock naming the server
	    (JobId) that currently owns it. Another server will not load the data
	    until the lock is released or goes stale (LOCK_TIMEOUT seconds), so a
	    player can never be edited from two servers at once.
	  * All reads/writes use UpdateAsync, which is atomic.
	  * Saves refuse to overwrite data if the lock was taken by another server.
	  * Profiles from a NEWER schema than this server understands are refused,
	    which protects data if you ever roll the game back.

	Public API:
	  DataService.Init()
	  DataService.LoadProfile(player)   -> profile table, or nil + reason
	  DataService.GetProfile(player)    -> profile table or nil
	  DataService.ReleaseProfile(player)-- final save + release the lock

	Studio note: if Studio API access is off (or the place is unpublished),
	the service falls back to an in-memory store so you can still test. Data
	then resets on every playtest. To test real saving, publish the place and
	enable Game Settings > Security > "Enable Studio Access to API Services".
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STORE_PREFIX = require(Shared.Config.DataStores).Prefix -- every DataStore name starts with it (Config/DataStores)
local Gear = require(Shared.Gear)
local ProfileTemplate = require(Shared.ProfileTemplate)
local TableUtil = require(Shared.Util.TableUtil)
local DataSafety = require(Shared.Util.DataSafety)
local SeasonClock = require(Shared.SeasonClock)
local SeasonRollover = require(Shared.SeasonRollover)

local DATASTORE_NAME = STORE_PREFIX .. "PlayerData"
local AUTOSAVE_INTERVAL = 120 -- seconds between autosaves (also refreshes the lock)
local LOCK_TIMEOUT = 300 -- a lock older than this is treated as a crashed server
local MAX_ATTEMPTS = 3 -- DataStore call retries
local LOCK_WAIT_ATTEMPTS = 6 -- how many times to wait for another server to release
local LOCK_WAIT_SECONDS = 3
local REJOIN_WAIT_SECONDS = 60 -- a rejoin on this server waits this long for the last visit's save

-- Studio has an empty JobId; give it a stable name so locks still work.
local SERVER_ID = if game.JobId ~= "" then game.JobId else "studio"

local DataService = {}

local store = nil
local useMemory = false
local memory = {} -- used only when the real DataStore is unavailable in Studio
local sessions = {} -- [userId] = { Data, Key, Player, Saving, LockLost }
local loading = {} -- [userId] = the Player whose load is in flight
local releasing = {} -- [userId] = true while the last save of a visit is in flight
local activeReleases = 0
local initialized = false

-- Migrations convert old profiles one version at a time.
-- Migrations[2] = function(data) ... end upgrades version 1 -> 2, and so on.
local Migrations = {
	-- v1 -> v2: skills. Equipped abilities moved to per-class Loadouts with
	-- per-slot levels, and every unlocked class now owns its starter skills.
	[2] = function(data)
		data.Season.EquippedAbilities = nil
		data.Season.AbilityLevels = nil
		data.Season.OwnedAbilities = data.Season.OwnedAbilities or {}
		data.Season.SkillState = data.Season.SkillState or {}
		data.Season.Loadouts = data.Season.Loadouts or {}
		data.Season.SlotLevels = data.Season.SlotLevels or {}
		ProfileTemplate.GrantStarterAbilities(data)
	end,

	-- v2 -> v3: passives. Every unlocked class gets its starter passive.
	[3] = function(data)
		data.Season.PassiveLoadouts = data.Season.PassiveLoadouts or {}
		data.Season.PassiveSlotLevels = data.Season.PassiveSlotLevels or {}
		ProfileTemplate.GrantStarterAbilities(data)
	end,

	-- v3 -> v4: the boss milestone ledger was keyed by stage numbers (10, 20, ...), which a DataStore cannot hold.
	[4] = function(data)
		local old = data.Season.StageRewardsClaimed or {}
		local fixed = {}
		for stage, value in pairs(old) do
			fixed[tostring(stage)] = value
		end
		data.Season.StageRewardsClaimed = fixed
	end,
}

local function keyFor(userId)
	return "Player_" .. tostring(userId)
end

-- Single doorway for UpdateAsync so the memory fallback runs the exact same
-- lock logic as the real DataStore. Returns (ok, result).
local function updateAsync(key, transform)
	if useMemory then
		local current = memory[key]
		local result = transform(if current ~= nil then TableUtil.DeepCopy(current) else nil)
		if result ~= nil then
			memory[key] = TableUtil.DeepCopy(result)
		end
		return true, result
	end
	return pcall(function()
		return store:UpdateAsync(key, transform)
	end)
end

-- NOTE: UpdateAsync may run `transform` more than once, so transforms must not
-- have side effects other than setting flags that they reset on every run.
local function updateWithRetry(key, transform)
	local lastError
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = updateAsync(key, transform)
		if ok then
			return true, result
		end
		lastError = result
		warn(("[DataService] %s failed (attempt %d/%d): %s"):format(key, attempt, MAX_ATTEMPTS, tostring(result)))
		if attempt < MAX_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false, lastError
end

local function migrate(data)
	local version = data.SchemaVersion or 0
	if version > ProfileTemplate.CURRENT_VERSION then
		return false
	end
	while version < ProfileTemplate.CURRENT_VERSION do
		version += 1
		local step = Migrations[version]
		if step then
			step(data)
		end
		data.SchemaVersion = version
	end
	return true
end

-- One save. `release` = true also clears the session lock (player leaving).
local function saveSession(userId, session, release)
	if session.LockLost or session.Saving then
		return false
	end
	session.Saving = true

	-- a value the DataStore cannot hold makes every save fail: say exactly where, once per problem
	-- a NaN / infinite number (a bug somewhere) would make every save fail and lose all progress since: zero it, say where
	for _, path in ipairs(DataSafety.RepairNumbers(session.Data)) do
		warn(("[DataService] Profile %d had a NaN or infinite number at %s: saved as 0"):format(userId, path))
	end
	local problems = DataSafety.Problems(session.Data, 5)
	if #problems > 0 then
		session.Reported = session.Reported or {}
		for _, problem in ipairs(problems) do
			if not session.Reported[problem] then
				session.Reported[problem] = true
				warn(("[DataService] Profile %d cannot be saved as is: %s"):format(userId, problem))
			end
		end
	end

	local lostLock = false
	local ok = updateWithRetry(session.Key, function(old)
		lostLock = false
		if old ~= nil then
			local lock = old.SessionLock
			if lock == nil or lock.JobId ~= SERVER_ID then
				-- Someone else owns this data now. Do NOT overwrite it.
				lostLock = true
				return nil
			end
		end
		session.Data.Meta.LastSaveAt = os.time()
		-- a Studio test season (SeasonClock.StartNext) is never saved: the stored profile stays as it was
		local keepStored = SeasonClock.IsTest() and old ~= nil and old.Data ~= nil
		return {
			Data = if keepStored then old.Data else session.Data,
			SessionLock = if release then nil else { JobId = SERVER_ID, Timestamp = os.time() },
		}, { userId } -- the key's user ids (Roblox uses them for data-removal requests)
	end)

	session.Saving = false

	if lostLock then
		session.LockLost = true
		warn(("[DataService] Lost session lock for %d; discarding this server's copy"):format(userId))
		local player = session.Player -- (not by user id: they may have rejoined)
		if player and player.Parent then
			player:Kick("Your data was opened on another server. Please rejoin.")
		end
		return false
	end

	return ok
end

local function releaseUserId(userId)
	local session = sessions[userId]
	if not session then
		return
	end
	sessions[userId] = nil -- no new reads or autosaves from here on
	activeReleases += 1
	releasing[userId] = true

	local success, err = pcall(function()
		while session.Saving do
			task.wait()
		end
		session.Data.Meta.LastLogoutAt = os.time()
		saveSession(userId, session, true)
	end)
	if not success then
		warn(("[DataService] Release failed for %d: %s"):format(userId, tostring(err)))
	end

	releasing[userId] = nil
	activeReleases -= 1
end

-- The session of this very visit: after a quick rejoin the user id alone could name the last visit's.
local function sessionOf(player)
	local session = sessions[player.UserId]
	return if session and session.Player == player then session else nil
end

function DataService.Init()
	if initialized then
		return
	end
	initialized = true

	if RunService:IsStudio() then
		local ok = pcall(function()
			store = DataStoreService:GetDataStore(DATASTORE_NAME)
			store:GetAsync("__studio_ping")
		end)
		if not ok then
			useMemory = true
			warn("[DataService] Studio DataStore access unavailable - using in-memory data (nothing will be saved).")
		end
	else
		store = DataStoreService:GetDataStore(DATASTORE_NAME)
	end

	-- Autosave loop. Also refreshes each session's lock timestamp.
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for userId, session in pairs(sessions) do
				task.spawn(saveSession, userId, session, false)
			end
		end
	end)

	-- On shutdown, save and release everyone and wait until finished.
	game:BindToClose(function()
		for userId in pairs(table.clone(sessions)) do
			task.spawn(releaseUserId, userId)
		end
		while activeReleases > 0 do
			task.wait()
		end
	end)
end

-- Returns the profile table (the same table the rest of the game edits), or
-- nil plus a reason string. The caller should kick the player on nil.
function DataService.LoadProfile(player)
	local userId = player.UserId
	if sessionOf(player) or loading[userId] == player then
		return if sessionOf(player) then sessionOf(player).Data else nil, "AlreadyLoading"
	end
	-- Back on the same server before the last visit was saved and closed: wait for it. (Loading at once gave the player
	-- the old session, which the end of the last visit then took away, or a save from before the last visit's end.)
	local waited = 0
	while sessions[userId] or loading[userId] or releasing[userId] do
		if waited >= REJOIN_WAIT_SECONDS then
			return nil, "StillSaving"
		end
		task.wait(0.25)
		waited += 0.25
	end
	if waited > 0 and player.Parent == nil then
		return nil, "PlayerLeft"
	end
	loading[userId] = player

	local key = keyFor(userId)
	local blocked = false
	local record = nil
	local lastError = nil

	for _ = 1, LOCK_WAIT_ATTEMPTS do
		blocked = false
		local ok, result = updateWithRetry(key, function(old)
			local now = os.time()
			if old == nil then
				blocked = false
				return {
					Data = ProfileTemplate.New(),
					SessionLock = { JobId = SERVER_ID, Timestamp = now },
				}, { userId }
			end
			local lock = old.SessionLock
			if lock ~= nil and lock.JobId ~= SERVER_ID and (now - lock.Timestamp) < LOCK_TIMEOUT then
				blocked = true
				return nil -- cancel: another live server owns this player
			end
			blocked = false
			old.SessionLock = { JobId = SERVER_ID, Timestamp = now }
			return old, { userId }
		end)

		if not ok then
			lastError = "DataStoreError"
			break
		end
		if not blocked then
			record = result
			break
		end
		lastError = "SessionLocked"
		task.wait(LOCK_WAIT_SECONDS)
	end

	loading[userId] = nil

	if record == nil then
		return nil, lastError or "Unknown"
	end

	local data = record.Data
	if type(data) ~= "table" or not migrate(data) then
		warn(("[DataService] Profile for %d has a newer schema than this server; refusing to load"):format(userId))
		-- Leave the lock to expire rather than risk saving over newer data.
		return nil, "NewerSchema"
	end
	TableUtil.Reconcile(data, ProfileTemplate.Defaults())
	-- first join after a new season started: every character starts that season fresh (Permanent stays)
	local news = SeasonRollover.Apply(data, SeasonClock.CurrentId(os.time()), os.time())
	if news then
		print(("[DataService] Profile %d moved from season %d to season %d"):format(userId, news.From, news.To))
	end
	Gear.EnsureStarter(data) -- everybody starts with a weapon (old profiles too)

	-- Player may have left while we were loading.
	if player.Parent == nil then
		sessions[userId] = { Data = data, Key = key, Player = player }
		releaseUserId(userId)
		return nil, "PlayerLeft"
	end

	sessions[userId] = { Data = data, Key = key, Player = player }
	return data
end

function DataService.GetProfile(player)
	local session = sessionOf(player)
	return if session then session.Data else nil
end

-- Saves a player's data right now (used after a Robux purchase, so a granted purchase is never lost). Returns true when saved.
function DataService.SaveNow(player)
	local session = sessionOf(player)
	if not session then
		return false
	end
	while session.Saving do
		task.wait()
	end
	return saveSession(player.UserId, session, false) == true
end

function DataService.ReleaseProfile(player)
	if sessionOf(player) then
		releaseUserId(player.UserId)
	end
end

return DataService
