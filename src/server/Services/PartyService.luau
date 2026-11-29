--[[
	PartyService (ModuleScript)
	Location: ServerScriptService > Server > Services > PartyService

	Runs parties on this server: saves them, hosts them, runs the stage loop,
	pays rewards, and handles creating, joining (by code) and leaving.
	The rules live in Shared/Party and Services/PartyCore (both tested without
	Roblox). This file only connects them to Roblox: DataStores, the timer loop,
	players and teleports. Keep it thin.

	How a party runs
	  * Every player always has a party (a solo one is made for new players).
	  * A party is HOSTED by one server at a time. If a player joins a server and
	    their party is hosted on another live server, they are teleported there.
	  * The host runs one stage fight at a time. A fight is resolved instantly,
	    then the party "waits out" the fight's duration plus the pause between
	    fights, so real time matches the pacing the economy was tuned against.
	  * While only one member is online they fight with the partner's ghost.
	  * Party records are saved at most every SAVE_INTERVAL seconds (DataStore
	    writes to one key are rate limited) and when a player leaves.

	Public API (called from Main and, later, the client remotes)
	  PartyService.Init()
	  PartyService.OnPlayerReady(player, profile)   after the profile is loaded
	  PartyService.OnPlayerLeaving(player)          BEFORE the profile is released
	  PartyService.CreateCode(player)               -> true, code, expiresAt | false, reason
	  PartyService.JoinByCode(player, code)         -> true | false, reason
	  PartyService.Leave(player)                    -> true | false, reason
	  PartyService.RefreshSnapshot(player)          call after a player changes their build
	  PartyService.SetUltimate(player, ultimateId)  -> true | false, reason (either member)
	  PartyService.SetGhostLoadout(player, targetUserId, abilityIds)
	                                                -> true | false, reason (skills only)
	  PartyService.RevertGhostLoadout(player)       -> true | false, reason (owner undoes the last edit)
	  PartyService.SetGhostAttune(player, targetUserId, abilityId, element) -> true | false, reason (season mechanic Tides)
	  PartyService.GetState(player)                 -> table for the UI, or nil
	  PartyService.GetLastClaim(player)             -> what they were paid at login

	Studio: like DataService, falls back to in-memory stores if Studio cannot use
	DataStores (nothing is saved). The teleport path only runs in a live game and
	has NOT been tested yet.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STORE_PREFIX = require(Shared.Config.DataStores).Prefix -- every DataStore name starts with it (Config/DataStores)
local Party = require(Shared.Party)
local Pets = require(Shared.Pets)
local Hero = require(Shared.Hero)
local OfflineConfig = require(Shared.Config.Offline)
local SeasonClock = require(Shared.SeasonClock)
local Character = require(Shared.Character)
local Characters = require(Shared.Characters)

-- The name the party shows: the character creator's name, or the Roblox name until one is chosen.
local function nameOf(player, profile)
	return Character.DisplayName(profile, player.Name)
end
local TableUtil = require(Shared.Util.TableUtil)
local PartyCore = require(script.Parent.PartyCore)

local PARTY_STORE = STORE_PREFIX .. "Parties"
local CODE_STORE = STORE_PREFIX .. "PartyCodes"
local LOOP_INTERVAL = 0.25 -- seconds between checks of the hosted parties (small, so the next fight starts on time: a 1 s check left up to 1 s of empty field after a win)
local SAVE_INTERVAL = 30 -- seconds between saves of a changed party
local HEARTBEAT_INTERVAL = PartyCore.HOST_TIMEOUT / 3 -- keeps the host lock fresh
local MAX_ATTEMPTS = 3

local SERVER_ID = if game.JobId ~= "" then game.JobId else "studio"

local PartyService = {}

local deps = nil
local initialized = false
local hosted = {} -- [partyId] = { Record, Online = {[userId] = {Player, Profile, Name}}, NextFightAt, NextSaveAt, Dirty, Saving }
local partyOf = {} -- [userId] = partyId
local lastClaim = {} -- [userId] = what the player was paid at login
local fightListener = nil -- function(record, outcome, onlineList, waitSeconds), set by ApiService

-- Stores ----------------------------------------------------------------------------------

local function retry(label, fn)
	local lastError
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastError = result
		warn(("[PartyService] %s failed (attempt %d/%d): %s"):format(label, attempt, MAX_ATTEMPTS, tostring(result)))
		if attempt < MAX_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false, lastError
end

local function newDataStoreStore(name)
	local dataStore = DataStoreService:GetDataStore(name)
	local store = {}
	-- A test season (Studio cheat, SeasonClock.IsTest) must never write the real party records: with Studio API access
	-- they are the live game's, and a season-2 record would reset the party's stage when season 1 comes back. While it
	-- is on, reads fall back to the real store once and every write stays in this server's memory.
	local overlay = {} -- [key] = { Value = copy } | false (removed)
	local function overlaid(key)
		local hit = overlay[key]
		if hit == nil then
			local ok, value = retry("Get " .. key, function()
				return dataStore:GetAsync(key)
			end)
			if not ok then
				return false, value
			end
			hit = { Value = if value ~= nil then TableUtil.DeepCopy(value) else nil }
			overlay[key] = hit
		end
		return true, hit
	end
	function store:Get(key)
		if SeasonClock.IsTest() then
			local ok, hit = overlaid(key)
			if not ok then
				return false, hit
			end
			return true, if hit.Value ~= nil then TableUtil.DeepCopy(hit.Value) else nil
		end
		return retry("Get " .. key, function()
			return dataStore:GetAsync(key)
		end)
	end
	function store:Update(key, transform)
		if SeasonClock.IsTest() then
			local ok, hit = overlaid(key)
			if not ok then
				return false, hit
			end
			local result = transform(if hit.Value ~= nil then TableUtil.DeepCopy(hit.Value) else nil)
			if result ~= nil then
				hit.Value = TableUtil.DeepCopy(result)
			end
			return true, result
		end
		return retry("Update " .. key, function()
			return dataStore:UpdateAsync(key, transform)
		end)
	end
	function store:Remove(key)
		if SeasonClock.IsTest() then
			overlay[key] = { Value = nil }
			return true
		end
		return (retry("Remove " .. key, function()
			dataStore:RemoveAsync(key)
		end))
	end
	return store
end

local function newMemoryStore()
	local data = {}
	local store = {}
	function store:Get(key)
		return true, if data[key] ~= nil then TableUtil.DeepCopy(data[key]) else nil
	end
	function store:Update(key, transform)
		local result = transform(if data[key] ~= nil then TableUtil.DeepCopy(data[key]) else nil)
		if result ~= nil then
			data[key] = TableUtil.DeepCopy(result)
		end
		return true, result
	end
	function store:Remove(key)
		data[key] = nil
		return true
	end
	return store
end

-- Helpers -----------------------------------------------------------------------------------

local function now()
	return os.time()
end

local function managedSet(entry)
	local set = {}
	for userId in pairs(entry.Online) do
		set[tostring(userId)] = true
	end
	return set
end

local function onlineList(entry)
	local list = {}
	for userId, online in pairs(entry.Online) do
		table.insert(list, { UserId = userId, Name = online.Name, Profile = online.Profile })
	end
	return list
end

local function partnerIsOnline(entry, userId)
	for otherId in pairs(entry.Online) do
		if otherId ~= userId then
			return true
		end
	end
	return false
end

-- Saving and adopting changes ---------------------------------------------------------------

local attach -- forward declaration

-- Writes the hosted party. If someone joined or left on another server, adopts
-- the stored record. If this server lost the host lock, re-attaches its players.
local function saveEntry(entry)
	if entry.Saving or entry.Dead then
		return
	end
	entry.Saving = true
	local ok, record, membershipChanged = PartyCore.SaveProgress(deps, entry.Record, managedSet(entry))
	entry.Saving = false

	if ok then
		entry.Dirty = false
		entry.NextSaveAt = now() + SAVE_INTERVAL
		if membershipChanged then
			entry.Record = record
			-- Drop anyone who is no longer a member of this party.
			for userId in pairs(table.clone(entry.Online)) do
				if not table.find(record.Members, userId) then
					entry.Online[userId] = nil
				end
			end
		end
	elseif record == "LostHost" then
		warn("[PartyService] Lost the host lock for party " .. entry.Record.PartyId .. "; re-attaching its players")
		entry.Dead = true
		hosted[entry.Record.PartyId] = nil
		for _, online in pairs(entry.Online) do
			task.spawn(attach, online.Player, online.Profile)
		end
	elseif record == "NoParty" then
		entry.Dead = true
		hosted[entry.Record.PartyId] = nil
	else
		warn("[PartyService] Could not save party " .. entry.Record.PartyId .. ": " .. tostring(record))
	end
end

-- Attaching players ----------------------------------------------------------------------------

local function sendToHost(player, hostInfo)
	if RunService:IsStudio() then
		warn("[PartyService] Party is hosted on another server; teleport skipped in Studio.")
		return
	end
	-- UNTESTED: sends the player to the server that is running their party.
	local ok, err = pcall(function()
		TeleportService:TeleportToPlaceInstance(game.PlaceId, hostInfo.JobId, player)
	end)
	if not ok then
		warn("[PartyService] Teleport to party host failed: " .. tostring(err))
	end
end

-- Puts a player into their party on this server (becoming host if nobody is),
-- starts their session and pays what they are owed.
function attach(player, profile)
	local userId = player.UserId
	local partyId = profile.Permanent.PartyId
	local entry = hosted[partyId]

	if entry then
		-- Already hosted here: re-read the stored record in case membership changed.
		local ok, record = PartyCore.Get(deps, partyId)
		if not ok then
			warn("[PartyService] Could not reload party " .. tostring(partyId) .. ": " .. tostring(record))
			return false
		end
		entry.Record = record
	else
		local ok, record, hostInfo = PartyCore.AcquireHost(deps, partyId)
		if not ok then
			if record == "HostedElsewhere" then
				sendToHost(player, hostInfo)
			else
				warn("[PartyService] Could not host party " .. tostring(partyId) .. ": " .. tostring(record))
			end
			return false
		end
		entry = { Record = record, Online = {}, NextFightAt = 0, NextSaveAt = 0, Dirty = true }
		hosted[partyId] = entry
	end

	partyOf[userId] = partyId
	local seasonId = SeasonClock.CurrentId()
	local partnerOnline = partnerIsOnline(entry, userId)
	local held = Party.HeldSlot(entry.Record, userId, profile) -- the character the party holds (before the snapshot refresh)
	Party.OpenSession(entry.Record, seasonId, userId, nameOf(player, profile), profile, partnerOnline, now())
	-- away fights above were the held character's; another character gets its own progress, not that one's
	local nowKey = Characters.ActiveKey(profile)
	if Party.SwitchCharacter(entry.Record, userId, held, nowKey, profile) then
		print(("[PartyService] %s switched character %s -> %s"):format(player.Name, tostring(held), tostring(nowKey)))
	end
	entry.Online[userId] = { Player = player, Profile = profile, Name = nameOf(player, profile) }

	local claim = Party.Claim(entry.Record, userId, profile)
	claim.At = os.time() -- the client's "welcome back" card shows each claim once
	lastClaim[userId] = claim
	entry.Dirty = true

	print(
		("[PartyService] %s joined party %s (stage %d). Caught up %d stage(s); AFK: %s"):format(
			player.Name,
			tostring(partyId),
			entry.Record.Stage,
			claim.CatchUp.Stages,
			if claim.Afk then ("%d gold, %d XP, %d shards"):format(claim.Afk.Gold, claim.Afk.XP, claim.Afk.Shards) else "none"
		)
	)
	if claim.Afk then
		local bondXP, heroes = 0, 0
		for _, xp in pairs(claim.Afk.Bonds or {}) do
			bondXP += xp
			heroes += 1
		end
		print(("[PartyService] away: %d fights, bond XP %.1f with %d hero(es)"):format(claim.Afk.Fights or 0, bondXP, heroes))
	end
	return true
end

-- Public API ------------------------------------------------------------------------------------

function PartyService.OnPlayerReady(player, profile)
	local userId = player.UserId
	local seasonId = SeasonClock.CurrentId()

	local partyId = profile.Permanent.PartyId
	if partyId ~= nil then
		local ok, reason = PartyCore.Get(deps, partyId)
		if not ok and reason == "NoParty" then
			profile.Permanent.PartyId = nil -- the record was deleted; start fresh
		elseif not ok then
			warn("[PartyService] Could not read party for " .. player.Name .. ": " .. tostring(reason))
			return false
		end
	end

	if profile.Permanent.PartyId == nil then
		local ok, reason = PartyCore.CreateSolo(deps, userId, nameOf(player, profile), profile, seasonId)
		if not ok then
			warn("[PartyService] Could not create a party for " .. player.Name .. ": " .. tostring(reason))
			return false
		end
	end
	return attach(player, profile)
end

-- Ends the player's session. Call BEFORE DataService.ReleaseProfile.
function PartyService.OnPlayerLeaving(player)
	local userId = player.UserId
	local partyId = partyOf[userId]
	partyOf[userId] = nil
	lastClaim[userId] = nil
	local entry = partyId and hosted[partyId]
	if not entry then
		return
	end

	local online = entry.Online[userId]
	if online then
		Party.CloseSession(entry.Record, userId, online.Name, online.Profile, now())
		entry.Online[userId] = nil
	end
	entry.Dirty = true
	saveEntry(entry)

	if next(entry.Online) == nil then
		hosted[partyId] = nil
		entry.Dead = true
		PartyCore.ReleaseHost(deps, partyId)
	end
end

function PartyService.CreateCode(player)
	local partyId = partyOf[player.UserId]
	if not partyId then
		return false, "NoParty"
	end
	return PartyCore.CreateCode(deps, partyId, player.UserId)
end

function PartyService.JoinByCode(player, code)
	local userId = player.UserId
	local oldId = partyOf[userId]
	local entry = oldId and hosted[oldId]
	local online = entry and entry.Online[userId]
	if not online then
		return false, "NoParty"
	end
	local profile = online.Profile

	local ok, joined, abandoned = PartyCore.JoinByCode(deps, userId, nameOf(player, profile), profile, SeasonClock.CurrentId(), code)
	if not ok then
		return false, joined
	end

	-- The player's old solo party ended with them: stop hosting it.
	if abandoned and hosted[abandoned] then
		hosted[abandoned].Dead = true
		hosted[abandoned] = nil
	end
	partyOf[userId] = nil
	attach(player, profile)
	return true
end

function PartyService.Leave(player)
	local userId = player.UserId
	local partyId = partyOf[userId]
	local entry = partyId and hosted[partyId]
	if not entry or not entry.Online[userId] then
		return false, "NoParty"
	end
	local profile = entry.Online[userId].Profile
	-- The fight clock belongs to the player, not to the party record: remember it so the fresh solo party picks up
	-- where this one was. (Otherwise every Leave starts a new party whose first fight is due at once - spamming the
	-- button would clear a stage each time.)
	local carry = { NextFightAt = entry.NextFightAt, FightStage = entry.FightStage, FightUntil = entry.FightUntil }

	-- Pay the leaver everything they are owed first, then save, then leave.
	lastClaim[userId] = Party.Claim(entry.Record, userId, profile)
	entry.Dirty = true
	saveEntry(entry)

	local ok, remaining = PartyCore.Leave(deps, userId, profile)
	if not ok then
		return false, remaining
	end
	entry.Online[userId] = nil
	partyOf[userId] = nil

	if remaining == 0 then
		entry.Dead = true
		hosted[partyId] = nil
	else
		local reloaded, record = PartyCore.Get(deps, partyId)
		if reloaded then
			entry.Record = record
		end
		if next(entry.Online) == nil then
			-- Nobody is left online here: stop hosting it.
			entry.Dead = true
			hosted[partyId] = nil
			PartyCore.ReleaseHost(deps, partyId)
		end
	end

	-- Everyone always has a party: start a fresh solo one.
	local created, reason = PartyCore.CreateSolo(deps, userId, nameOf(player, profile), profile, SeasonClock.CurrentId())
	if not created then
		warn("[PartyService] Could not create a new party after leaving: " .. tostring(reason))
		return true
	end
	if attach(player, profile) then
		local fresh = hosted[profile.Permanent.PartyId]
		if fresh then
			fresh.NextFightAt = math.max(fresh.NextFightAt or 0, carry.NextFightAt or 0)
			if carry.FightUntil and carry.FightUntil > now() then
				fresh.FightStage, fresh.FightUntil = carry.FightStage, carry.FightUntil
			end
		end
	end
	return true
end

-- After the character is created or renamed: the party record and the online entry take the new name.
function PartyService.RenamePlayer(player, name)
	local partyId = partyOf[player.UserId]
	local entry = partyId and hosted[partyId]
	local online = entry and entry.Online[player.UserId]
	if online then
		online.Name = name
		Party.RefreshSnapshot(entry.Record, player.UserId, online.Name, online.Profile, now())
		entry.Dirty = true
	end
end

-- How many players are online in this player's party right now (0 when not attached).
function PartyService.OnlineCount(player)
	local partyId = partyOf[player.UserId]
	local entry = partyId and hosted[partyId]
	local n = 0
	if entry then
		for _ in pairs(entry.Online) do
			n += 1
		end
	end
	return n
end

function PartyService.RefreshSnapshot(player)
	local partyId = partyOf[player.UserId]
	local entry = partyId and hosted[partyId]
	local online = entry and entry.Online[player.UserId]
	if online then
		Party.RefreshSnapshot(entry.Record, player.UserId, online.Name, online.Profile, now())
		entry.Dirty = true
	end
end

local function entryFor(player)
	local partyId = partyOf[player.UserId]
	return partyId and hosted[partyId]
end

function PartyService.SetStage(player, stage)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	local ok, reason = Party.SetStage(entry.Record, player.UserId, stage)
	if ok then
		entry.Dirty = true
		entry.NextFightAt = 0 -- start the chosen stage right away
		entry.FightUntil = nil
	end
	return ok, reason
end

-- Studio cheat: the party jumps to a frontier (the player's own frontier was already moved).
function PartyService.DevSetFrontier(player, frontier)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	local record = entry.Record
	record.Frontier = math.max(record.Frontier, frontier)
	record.Stage = record.Frontier
	record.Farm = nil
	entry.Dirty = true
	entry.NextFightAt = 0
	entry.FightUntil = nil
	return true
end

function PartyService.Advance(player)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	local ok, reason = Party.Advance(entry.Record, player.UserId)
	if ok then
		entry.Dirty = true
		entry.NextFightAt = 0
		entry.FightUntil = nil
	end
	return ok, reason
end

function PartyService.SetUltimate(player, ultimateId)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	local ok, reason = Party.SetUltimate(entry.Record, player.UserId, ultimateId)
	if ok then
		entry.Dirty = true
	end
	return ok, reason
end

-- Either member may edit the skills (and their order) of either member's ghost.
-- Passives, pets and gear stay view only.
function PartyService.SetGhostLoadout(player, targetUserId, abilityIds)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	local ok, reason = Party.SetGhostLoadout(entry.Record, player.UserId, targetUserId, abilityIds, now())
	if ok then
		entry.Dirty = true
	end
	return ok, reason
end

-- Season mechanic Tides: attune a skill of a teammate's ghost (or a companion's) to an element (nil clears it)
function PartyService.SetGhostAttune(player, targetUserId, abilityId, element)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	local ok, reason = Party.SetGhostAttune(entry.Record, player.UserId, targetUserId, abilityId, element)
	if ok then
		entry.Dirty = true
	end
	return ok, reason
end

function PartyService.RevertGhostLoadout(player)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	local ok, reason = Party.RevertGhostLoadout(entry.Record, player.UserId)
	if ok then
		entry.Dirty = true
	end
	return ok, reason
end

-- ApiService hooks in here to tell clients about each finished fight.
function PartyService.SetFightListener(fn)
	fightListener = fn
end

-- The partner's saved build (their ghost), for the partner loadout popup.
local function sheetOfSnapshot(snapshot)
	return Hero.Sheet({
		ClassId = snapshot.ClassId,
		Level = snapshot.Level,
		PassiveIds = snapshot.PassiveIds,
		PassiveLevels = snapshot.PassiveLevels,
		SubclassId = snapshot.SubclassId,
		Gear = snapshot.Gear or {},
		PetId = snapshot.PetId,
		PetLevel = snapshot.PetLevel,
		PetRank = snapshot.PetRank,
	})
end

local function teammateInfo(entry, partnerId, snapshot, isCompanion)
	return {
		IsCompanion = isCompanion,
		UserId = partnerId,
		Name = snapshot.Name,
		ClassId = snapshot.ClassId,
		Level = snapshot.Level,
		IP = snapshot.IP,
		PetId = snapshot.PetId,
		PetLevel = snapshot.PetLevel,
		PetRank = snapshot.PetRank,
		Online = entry.Online[partnerId] ~= nil,
		SlotLevels = Party.GhostLevels(snapshot),
		GhostLoadout = table.clone(snapshot.GhostLoadout),
		GhostAttune = snapshot.GhostAttune and table.clone(snapshot.GhostAttune), -- season mechanic Tides
		Owned = table.clone(snapshot.Owned),
		PassiveIds = table.clone(snapshot.PassiveIds or {}),
		PassiveLevels = table.clone(snapshot.PassiveLevels or {}),
		CanRevert = not isCompanion and #(snapshot.History or {}) > 0,
		SubclassId = snapshot.SubclassId,
		Sheet = sheetOfSnapshot(snapshot),
	}
end

-- Everyone who fights beside you: the other members (live or ghost), then the companions in the empty seats.
function PartyService.GetTeammates(player)
	local entry = entryFor(player)
	if not entry then
		return {}
	end
	local list = {}
	for _, memberId in ipairs(Party.Others(entry.Record, player.UserId)) do
		local snapshot = entry.Record.Snapshots[tostring(memberId)]
		if snapshot then
			table.insert(list, teammateInfo(entry, memberId, snapshot, false))
		end
	end
	for _, companion in ipairs(entry.Record.Companions or {}) do
		table.insert(list, teammateInfo(entry, companion.UserId, companion, true))
	end
	return list
end

-- Finding and inviting (owner 2026-11-29): the Party screen's "Find & invite" tab. Everything is about this server:
-- a friend on another server joins you from the Roblox friends list first.
local function memberSummary(entry, userId)
	local snapshot = entry.Record.Snapshots and entry.Record.Snapshots[tostring(userId)]
	local online = entry.Online[userId]
	local season = online and online.Profile and online.Profile.Season
	return {
		Name = (snapshot and snapshot.Name) or tostring(userId),
		ClassId = (season and season.ClassId) or (snapshot and snapshot.ClassId) or "Warrior",
		Level = (season and season.Level) or (snapshot and snapshot.Level) or 1,
		Online = online ~= nil,
	}
end

-- Listed in "Find a party": the party lets anyone on this server join without an invite (memory only, per server)
function PartyService.SetListed(player, on)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	entry.Listed = on == true or nil
	return true
end

function PartyService.Social(player)
	local mine = entryFor(player)
	local myPartyId = partyOf[player.UserId]
	local result = {
		Listed = mine ~= nil and mine.Listed == true,
		Size = mine and #mine.Record.Members or 1,
		Open = mine ~= nil and Party.IsOpen(mine.Record),
		Players = {},
		Parties = {},
	}
	for partyId, entry in pairs(hosted) do
		if not entry.Dead and next(entry.Online) ~= nil then
			for userId in pairs(entry.Online) do
				if userId ~= player.UserId then
					local info = memberSummary(entry, userId)
					info.UserId = userId
					info.SameParty = partyId == myPartyId
					info.PartySize = #entry.Record.Members
					table.insert(result.Players, info)
				end
			end
			if partyId ~= myPartyId and entry.Listed and Party.IsOpen(entry.Record) then
				local members = {}
				for _, memberId in ipairs(entry.Record.Members) do
					table.insert(members, memberSummary(entry, memberId))
				end
				table.insert(result.Parties, { PartyId = partyId, Members = members, Frontier = entry.Record.Frontier or 1 })
			end
		end
	end
	table.sort(result.Players, function(a, b)
		return a.Name < b.Name
	end)
	table.sort(result.Parties, function(a, b)
		return (a.Frontier or 0) > (b.Frontier or 0)
	end)
	return true, result
end

-- Join a party from the list (it must still be listed and have a seat) or the party of the player who invited you
local function joinHosted(player, partyId)
	local entry = hosted[partyId]
	if not entry or entry.Dead or next(entry.Online) == nil then
		return false, "NoParty"
	end
	if partyOf[player.UserId] == partyId then
		return false, "OwnParty"
	end
	if not Party.IsOpen(entry.Record) then
		return false, "PartyFull"
	end
	local ok, code = PartyCore.CreateCode(deps, partyId, entry.Record.Members[1])
	if not ok then
		return false, code
	end
	return PartyService.JoinByCode(player, code)
end

function PartyService.JoinListed(player, partyId)
	local entry = hosted[partyId]
	if not entry or not entry.Listed then
		return false, "NotListed"
	end
	return joinHosted(player, partyId)
end

function PartyService.JoinPlayersParty(player, inviter)
	local partyId = partyOf[inviter.UserId]
	if not partyId then
		return false, "NoParty"
	end
	return joinHosted(player, partyId)
end

function PartyService.PartyOpen(player)
	local entry = entryFor(player)
	return entry ~= nil and Party.IsOpen(entry.Record)
end

function PartyService.SameParty(a, b)
	return partyOf[a.UserId] ~= nil and partyOf[a.UserId] == partyOf[b.UserId]
end

-- the first teammate (older screens show one partner)
function PartyService.GetPartner(player)
	return PartyService.GetTeammates(player)[1]
end

-- The member's own snapshot (used to offer "undo partner edits").
-- Public view of any member of a party hosted on this server (online or ghost),
-- for the inspect card. Returns nil for anyone else.
function PartyService.GetInspect(userId)
	local partyId = partyOf[userId]
	local entry = partyId and hosted[partyId]
	if not entry then
		return nil
	end
	local record = entry.Record
	local snapshot = record.Snapshots[tostring(userId)]
	if not snapshot then
		return nil
	end
	local online = entry.Online[userId]
	local info = {
		UserId = userId,
		Name = snapshot.Name,
		ClassId = snapshot.ClassId,
		Level = snapshot.Level,
		Online = online ~= nil,
		Frontier = snapshot.Frontier,
		PartyStage = record.Stage,
		PartyFrontier = record.Frontier,
		PassiveIds = table.clone(snapshot.PassiveIds or {}),
		SlotLevels = Party.GhostLevels(snapshot),
		Loadout = table.clone(snapshot.GhostLoadout or {}),
		SubclassId = snapshot.SubclassId,
		Sheet = sheetOfSnapshot(snapshot),
	}
	if online then
		local season = online.Profile.Season
		info.Loadout = table.clone(season.Loadouts[season.ClassId] or info.Loadout)
		info.PetId, info.PetLevel, info.PetRank = Pets.Active(online.Profile)
		info.Level = season.Level
	else
		info.PetId, info.PetLevel, info.PetRank = snapshot.PetId, snapshot.PetLevel, snapshot.PetRank
	end
	for _, memberId in ipairs(record.Members) do
		if memberId ~= userId then
			local other = record.Snapshots[tostring(memberId)]
			info.Partner = other and { UserId = memberId, Name = other.Name, ClassId = other.ClassId, Level = other.Level }
		end
	end
	return info
end

function PartyService.GetMyGhostHistory(player)
	local entry = entryFor(player)
	local snapshot = entry and entry.Record.Snapshots[tostring(player.UserId)]
	return snapshot and #(snapshot.History or {}) or 0
end

function PartyService.GetUltimateInfo(player)
	local entry = entryFor(player)
	if not entry then
		return nil
	end
	local classes = {}
	for _, memberId in ipairs(entry.Record.Members) do
		local snap = entry.Record.Snapshots[tostring(memberId)]
		if snap then table.insert(classes, snap.ClassId) end
	end
	for _, companion in ipairs(entry.Record.Companions or {}) do
		table.insert(classes, companion.ClassId)
	end
	if #classes < 2 then
		return nil
	end
	local Ultimates = require(Shared.Ultimates)
	local options, seen = {}, {}
	for i = 1, #classes do
		for j = i + 1, #classes do
			for _, id in ipairs(Ultimates.ForPair(classes[i], classes[j])) do
				if not seen[id] then
					seen[id] = true
					table.insert(options, id)
				end
			end
		end
	end
	return {
		Options = options,
		Frontier = entry.Record.Frontier,
		Chosen = Ultimates.ResolveParty(classes, entry.Record.Frontier, entry.Record.UltimateId),
	}
end

-- One line per hosted party with someone online, for the shared hub: who is in it,
-- their class and level (live if online, else the ghost snapshot).
function PartyService.GetHostedSummaries()
	local list = {}
	for partyId, entry in pairs(hosted) do
		if next(entry.Online) ~= nil then
			local record = entry.Record
			local members = {}
			for _, userId in ipairs(record.Members) do
				local online = entry.Online[userId]
				local snapshot = record.Snapshots[tostring(userId)]
				local season = online and online.Profile.Season
				local petId, petLevel, petRank
				if online then
					petId, petLevel, petRank = Pets.Active(online.Profile)
				elseif snapshot then
					petId, petLevel, petRank = snapshot.PetId, snapshot.PetLevel, snapshot.PetRank
				end
				table.insert(members, {
					PetId = petId,
					PetLevel = petLevel,
					PetRank = petRank,
					UserId = userId,
					Name = (online and online.Name) or (snapshot and snapshot.Name) or "?",
					ClassId = (season and season.ClassId) or (snapshot and snapshot.ClassId) or "Warrior",
					Level = (season and season.Level) or (snapshot and snapshot.Level) or 1,
					Online = online ~= nil,
				})
			end
			for _, companion in ipairs(record.Companions or {}) do
				table.insert(members, {
					UserId = companion.UserId,
					Name = companion.Name,
					ClassId = companion.ClassId,
					Level = companion.Level,
					PetId = companion.PetId, -- without it the arena showed the default pet (a little orange "chick") until a fight
					PetLevel = companion.PetLevel,
					PetRank = companion.PetRank,
					Online = false,
				})
			end
			table.insert(list, { PartyId = partyId, Stage = record.Stage, Frontier = record.Frontier, Members = members })
		end
	end
	return list
end

-- The ghosts of everyone who fights beside you (other members' snapshots, then the companions), as fight members
-- { Id, Name, Snapshot }. Boss fights, raids and dungeons use the whole team, as in normal stages.
-- the party ultimate the player's party picked (nil: the first unlocked option), for boss and raid fights
function PartyService.UltimateIdOf(player)
	local partyId = partyOf[player.UserId]
	local entry = partyId and hosted[partyId]
	return entry and entry.Record.UltimateId or nil
end

function PartyService.GetTeamSnapshots(player)
	local partyId = partyOf[player.UserId]
	local entry = partyId and hosted[partyId]
	if not entry then
		return {}
	end
	local record = entry.Record
	local list = {}
	for _, memberId in ipairs(Party.Others(record, player.UserId)) do
		local snapshot = record.Snapshots[tostring(memberId)]
		if snapshot then
			table.insert(list, { Id = tostring(memberId), Name = snapshot.Name or "Partner", Snapshot = snapshot })
		end
	end
	for _, companion in ipairs(record.Companions or {}) do
		if #list >= Party.SEATS - 1 then
			break
		end
		table.insert(list, { Id = tostring(companion.UserId), Name = companion.Name, Snapshot = companion })
	end
	return list
end

-- A boss fight takes over your arena: pause the party's normal fights for a while.
function PartyService.HoldFights(player, seconds)
	local partyId = partyOf[player.UserId]
	local entry = partyId and hosted[partyId]
	if entry then
		entry.NextFightAt = math.max(entry.NextFightAt, now() + seconds)
	end
end

function PartyService.GetLastClaim(player)
	return lastClaim[player.UserId]
end

function PartyService.GetState(player)
	local partyId = partyOf[player.UserId]
	local entry = partyId and hosted[partyId]
	if not entry then
		return nil
	end
	local record = entry.Record
	local partnerId = Party.Partner(record, player.UserId)
	local partnerSnapshot = partnerId and record.Snapshots[tostring(partnerId)]
	return {
		PartyId = partyId,
		-- while a fight is playing show the stage that is being fought (the record already points at the next one)
		Stage = if entry.FightUntil and now() < entry.FightUntil and entry.FightStage then entry.FightStage else record.Stage,
		Frontier = record.Frontier,
		Holding = record.Farm == true and record.Stage < record.Frontier,
		IsOpen = Party.IsOpen(record),
		PartnerName = partnerSnapshot and partnerSnapshot.Name,
		PartnerOnline = partnerId ~= nil and entry.Online[partnerId] ~= nil,
		GhostLoadout = partnerSnapshot and table.clone(partnerSnapshot.GhostLoadout),
		PartnerPassives = partnerSnapshot and table.clone(partnerSnapshot.PassiveIds or {}),
		UltimateId = record.UltimateId,
	}
end

-- Loop -----------------------------------------------------------------------------------------

local function tickEntry(entry, currentTime)
	if next(entry.Online) == nil then
		return
	end

	-- Nobody fights before everyone online has picked a class (the picker is the first thing a new player sees).
	for _, online in pairs(entry.Online) do
		if not Characters.Entered(online.Profile) then
			return
		end
	end

	if currentTime >= entry.NextFightAt then
		local seed = math.random(1, 1073741824)
		local outcome = Party.OnlineTick(entry.Record, onlineList(entry), seed, currentTime)
		if outcome then
			local waitSeconds = outcome.Duration + OfflineConfig.Intermission
			entry.NextFightAt = currentTime + waitSeconds
			entry.FightStage, entry.FightUntil = outcome.Stage, currentTime + outcome.Duration
			entry.Dirty = true
			if outcome.Won then
				print(("[PartyService] Party %s cleared stage %d (%.1fs). Frontier %d."):format(entry.Record.PartyId, outcome.Stage, outcome.Duration, entry.Record.Frontier))
			end
			if fightListener then
				task.spawn(fightListener, entry.Record, outcome, onlineList(entry), waitSeconds)
			end
			-- Levels and gold changed: keep each ghost snapshot fresh.
			for userId, online in pairs(entry.Online) do
				Party.RefreshSnapshot(entry.Record, userId, online.Name, online.Profile, currentTime)
			end
		end
	end

	if (entry.Dirty and currentTime >= entry.NextSaveAt) or (currentTime >= entry.NextSaveAt + HEARTBEAT_INTERVAL) then
		task.spawn(saveEntry, entry)
	end
end

function PartyService.Init()
	if initialized then
		return
	end
	initialized = true

	local parties, codes
	local usingMemory = false
	if RunService:IsStudio() then
		local ok = pcall(function()
			DataStoreService:GetDataStore(PARTY_STORE):GetAsync("__studio_ping")
		end)
		usingMemory = not ok
	end
	if usingMemory then
		warn("[PartyService] Studio DataStore access unavailable - using in-memory parties (nothing will be saved).")
		parties, codes = newMemoryStore(), newMemoryStore()
	else
		parties, codes = newDataStoreStore(PARTY_STORE), newDataStoreStore(CODE_STORE)
	end

	deps = {
		Parties = parties,
		Codes = codes,
		ServerId = SERVER_ID,
		Now = now,
		Random = function(n)
			return math.random(1, n)
		end,
		NewId = function()
			return HttpService:GenerateGUID(false)
		end,
	}

	task.spawn(function()
		while true do
			task.wait(LOOP_INTERVAL)
			local currentTime = now()
			-- One fight simulation takes 5-40 ms (tools/sim/fightbench.sh); a full server's 16 parties falling due on
			-- the same tick would stall the server for half a second, so yield a frame after ~20 ms of work.
			local sliceStart = os.clock()
			for _, entry in pairs(table.clone(hosted)) do
				local ok, err = pcall(tickEntry, entry, currentTime)
				if not ok then
					warn("[PartyService] Tick failed: " .. tostring(err))
				end
				if os.clock() - sliceStart > 0.02 then
					task.wait()
					sliceStart = os.clock()
				end
			end
		end
	end)

	-- On shutdown: close every session, save, and release the host locks.
	game:BindToClose(function()
		for partyId, entry in pairs(table.clone(hosted)) do
			for userId, online in pairs(table.clone(entry.Online)) do
				Party.CloseSession(entry.Record, userId, online.Name, online.Profile, now())
				entry.Online[userId] = nil
			end
			entry.Dirty = true
			saveEntry(entry)
			PartyCore.ReleaseHost(deps, partyId)
			hosted[partyId] = nil
		end
	end)
end

return PartyService
