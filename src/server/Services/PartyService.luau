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
local Players = game:GetService("Players")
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
local DataSafety = require(Shared.Util.DataSafety)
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
local welcomeAt = {} -- [userId] = the claim stamp of this visit: joining another party later does not show the card again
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
			return dataStore:UpdateAsync(key, function(old)
				local result = transform(old)
				-- one NaN / infinite number would make every save of the party fail: zero it and say where
				for _, path in ipairs(if type(result) == "table" then DataSafety.RepairNumbers(result) else {}) do
					warn(("[PartyService] %s had a NaN or infinite number at %s: saved as 0"):format(key, path))
				end
				return result
			end)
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

-- Joining, leaving and closing a party wait on the DataStore. One at a time per party: two members pressing Play
-- together each made their own copy of the party (one of them then never fought), and a member arriving while the last
-- one left ended up in a closed party.
local partyBusy = {} -- [partyId] = true
local function withPartyLock(partyId, fn, ...)
	while partyBusy[partyId] do
		task.wait()
	end
	partyBusy[partyId] = true
	local results = table.pack(pcall(fn, ...))
	partyBusy[partyId] = nil
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n)
end

-- Writes the hosted party. If someone joined or left on another server, adopts
-- the stored record. If this server lost the host lock, re-attaches its players.
-- managed: whose snapshots to write (default: everyone online here)
local function saveEntry(entry, managed)
	if entry.Saving or entry.Dead then
		return
	end
	entry.Saving = true
	local ok, record, membershipChanged = PartyCore.SaveProgress(deps, entry.Record, managed or managedSet(entry))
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

-- A save that must happen: waits for one already under way (it may have been sent before the latest changes).
local function saveNow(entry, managed)
	while entry.Saving do
		task.wait()
	end
	saveEntry(entry, managed)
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
local function attachLocked(player, profile, partyId)
	local userId = player.UserId
	local entry = hosted[partyId]

	if entry then
		-- Already hosted here: save, which also picks up the stored record when membership changed. (It used to be
		-- re-read without saving: up to 30 s of the party's wins were undone and paid away rewards came back.)
		saveNow(entry)
		if not entry.Dead and not table.find(entry.Record.Members, userId) then
			warn(("[PartyService] %s is not in the record of party %s"):format(player.Name, tostring(partyId)))
			return false
		end
	end
	local opened = entry == nil or entry.Dead
	if opened then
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
	end
	if player.Parent == nil then
		-- They left during the waits above, and OnPlayerLeaving has already run: never add them, or the party would
		-- count them as online here for good (and send them back to this server).
		if opened then
			PartyCore.ReleaseHost(deps, partyId)
		end
		return false
	end
	hosted[partyId] = entry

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
	welcomeAt[userId] = welcomeAt[userId] or os.time()
	claim.At = welcomeAt[userId] -- the client's "welcome back" card shows once per visit (not again after a join)
	lastClaim[userId] = claim
	entry.Dirty = true
	entry.NextSaveAt = 0 -- the claim is paid: store that on the next tick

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

function attach(player, profile)
	local partyId = profile.Permanent.PartyId
	return withPartyLock(partyId, attachLocked, player, profile, partyId)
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
	welcomeAt[userId] = nil
	if not partyId then
		return
	end
	withPartyLock(partyId, function()
		local entry = hosted[partyId]
		if not entry then
			return
		end
		local managed = managedSet(entry) -- with the leaver: their last snapshot is their ghost
		local online = entry.Online[userId]
		if online then
			entry.Online[userId] = nil
			Party.CloseSession(entry.Record, userId, online.Name, online.Profile, now())
		end
		entry.Dirty = true
		saveNow(entry, managed)

		if next(entry.Online) == nil then
			hosted[partyId] = nil
			entry.Dead = true
			PartyCore.ReleaseHost(deps, partyId)
		end
	end)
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
	if PartyService._WithdrawAll then
		pcall(PartyService._WithdrawAll, userId)
	end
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
	local left, why = withPartyLock(partyId, function()
		saveNow(entry)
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
		return true
	end)
	if not left then
		return false, why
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

-- Mercenaries (2026-12-14): after the player changed their roster, rebuild the seats now if they are theirs (else the
-- next fight does it). The first look also turns the party's old companions into this hero's starter mercs.
function PartyService.RefreshMercs(player, profile)
	local entry = entryFor(player)
	local Mercenaries = require(Shared.Mercenaries)
	if not entry then
		Mercenaries.Ensure(profile)
		return
	end
	Mercenaries.Ensure(profile, entry.Record.Companions)
	local mine = entry.Record.MercOwner == tostring(player.UserId) or entry.Record.MercOwner == nil
	if mine then
		local ok, err = pcall(Party.SyncCompanions, entry.Record, profile, now(), nil, player.UserId)
		if not ok then
			warn("[PartyService] merc sync failed: " .. tostring(err))
		end
		entry.Dirty = true
	end
end

-- "Use my mercenaries": the caller's mercs take the party's free seats (the last one to press it wins)
function PartyService.UseMercs(player, profile)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	local ok, reason = Party.UseMercs(entry.Record, player.UserId, profile, now())
	if ok then
		entry.Dirty = true
	end
	return ok, reason
end

-- Either member may edit the skills (and their order) of either member's ghost.
-- Passives, pets and gear stay view only. A mercenary's bar only its owner edits (kept on the merc).
function PartyService.SetGhostLoadout(player, targetUserId, abilityIds)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	local ok, reason = Party.SetGhostLoadout(entry.Record, player.UserId, targetUserId, abilityIds, now())
	if ok then
		entry.Dirty = true
		local seat = Party.CompanionById(entry.Record, targetUserId)
		local online = entry.Online[player.UserId]
		if seat and seat.MercId and online then
			require(Shared.Mercenaries).SetLoadout(online.Profile, seat.MercId, abilityIds)
		end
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
		Merc = snapshot.MercId ~= nil, -- a mercenary (docs/MERCENARIES.md): only its owner edits its bar
		MercRarity = snapshot.MercRarity,
		GearScale = snapshot.GearScale,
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

-- Finding and inviting (owner 2026-11-29): the Party screen's "Find & invite" tab, across every server.
--   Party board  MemoryStore sorted map <Prefix>PartyBoard: every party with a free seat that has not turned listing off
--                is published by the server hosting it (each minute); it stays BOARD_TTL after everyone went offline,
--                so offline parties can be found and joined too (the joiner's server hosts it from then on).
--   Invites      MemoryStore sorted map <Prefix>PartyInvites, key = invited user id: up to MAX_INVITES pending invites
--                each, kept INVITE_TTL, so a friend who is offline finds it when they next play.
--   Requests     MemoryStore sorted map <Prefix>PartyRequests (owner 2026-11-30: board parties are not joined directly):
--                "p:<partyId>" = players asking to join, waiting for the party's host (Record.Members[1]) to answer;
--                "u:<userId>" = the requests that player sent (pending). An accepted request becomes an Approved invite
--                that the player's server takes up by itself (JoinApproved) as soon as they are online and solo.
-- Studio without MemoryStore access falls back to tables in this server.
local MemoryStoreService = game:GetService("MemoryStoreService")
local BOARD_TTL = 3 * 86400
local INVITE_TTL = 7 * 86400
local MAX_INVITES = 10
local PUBLISH_SECONDS = 60
local ONLINE_SECONDS = 150 -- a board entry newer than this belongs to a party someone is playing in right now

local function newMap(name)
	local ok, map = pcall(function()
		return MemoryStoreService:GetSortedMap(STORE_PREFIX .. name)
	end)
	local memory = {}
	-- a failed call (throttling, an outage) pauses the store for a while, then it is tried again; it used to stay off
	-- for the rest of the server's life (and one bad key from a client was enough to turn it off)
	local available = ok and map ~= nil
	local downUntil = 0
	local function check()
		return available and os.clock() >= downUntil
	end
	local function failed()
		downUntil = os.clock() + 30
	end
	local wrap = {}
	function wrap:Get(key)
		if check() then
			local okGet, value = pcall(function()
				return map:GetAsync(key)
			end)
			if okGet then
				return value
			end
			failed()
		end
		return memory[key]
	end
	function wrap:Set(key, value, ttl)
		memory[key] = value
		if check() then
			local okSet = pcall(function()
				map:SetAsync(key, value, ttl)
			end)
			if not okSet then
				failed()
			end
		end
	end
	function wrap:Remove(key)
		memory[key] = nil
		if check() then
			pcall(function()
				map:RemoveAsync(key)
			end)
		end
	end
	function wrap:Update(key, fn, ttl)
		if check() then
			local okUpdate = pcall(function()
				map:UpdateAsync(key, fn, ttl)
			end)
			if okUpdate then
				return
			end
			failed()
		end
		memory[key] = fn(memory[key])
	end
	function wrap:All(limit)
		if check() then
			local okRange, items = pcall(function()
				return map:GetRangeAsync(Enum.SortDirection.Ascending, limit)
			end)
			if okRange then
				return items
			end
			failed()
		end
		local items = {}
		for key, value in pairs(memory) do
			table.insert(items, { key = key, value = value })
		end
		return items
	end
	return wrap
end
local boardMap, inviteMap, requestMap = nil, nil, nil
local function maps()
	if boardMap == nil then
		boardMap, inviteMap, requestMap = newMap("PartyBoard"), newMap("PartyInvites"), newMap("PartyRequests")
	end
	return boardMap, inviteMap, requestMap
end

local Classes = require(Shared.Config.Classes)
local function roleOf(classId)
	local def = Classes[classId]
	return def and def.Role or "Damage"
end

local function memberSummary(entry, userId)
	local snapshot = entry.Record.Snapshots and entry.Record.Snapshots[tostring(userId)]
	local online = entry.Online[userId]
	local season = online and online.Profile and online.Profile.Season
	local classId = (season and season.ClassId) or (snapshot and snapshot.ClassId) or "Warrior"
	return {
		Name = (snapshot and snapshot.Name) or tostring(userId),
		ClassId = classId,
		Role = roleOf(classId),
		Level = (season and season.Level) or (snapshot and snapshot.Level) or 1,
		Online = online ~= nil,
	}
end

local function boardEntry(partyId, entry)
	local members = {}
	for _, memberId in ipairs(entry.Record.Members) do
		table.insert(members, memberSummary(entry, memberId))
	end
	return { PartyId = partyId, HostId = entry.Record.Members[1], Members = members, Frontier = entry.Record.Frontier or 1, At = os.time() }
end

-- a party is listed unless its members turned it off (Unlisted, kept in this server's memory)
local function isListed(entry)
	return not entry.Unlisted and not entry.Dead and Party.IsOpen(entry.Record)
end

-- runs each minute (PartyService.Init): publish this server's open parties, take full or unlisted ones down
local publishedAt = {} -- [partyId] = os.clock() of the last publish
local function publishBoard()
	local board = maps()
	for partyId, entry in pairs(hosted) do
		if isListed(entry) and next(entry.Online) ~= nil then
			if os.clock() - (publishedAt[partyId] or -math.huge) >= PUBLISH_SECONDS - 1 then
				board:Set(partyId, boardEntry(partyId, entry), BOARD_TTL)
				publishedAt[partyId] = os.clock()
			end
		elseif publishedAt[partyId] then
			board:Remove(partyId)
			publishedAt[partyId] = nil
		end
	end
end

function PartyService.SetListed(player, on)
	local entry = entryFor(player)
	if not entry then
		return false, "NoParty"
	end
	entry.Unlisted = if on then nil else true
	local partyId = partyOf[player.UserId]
	if on and isListed(entry) then
		maps():Set(partyId, boardEntry(partyId, entry), BOARD_TTL)
		publishedAt[partyId] = os.clock()
	else
		maps():Remove(partyId)
		publishedAt[partyId] = nil
	end
	return true
end

-- your Roblox friends (cached a few minutes): the ones you can invite even while they are offline
local friendCache = {} -- [userId] = { At, List }
local function friendsOf(player)
	local cached = friendCache[player.UserId]
	if cached and os.clock() - cached.At < 300 then
		return cached.List
	end
	local list = {}
	pcall(function()
		local pages = Players:GetFriendsAsync(player.UserId)
		for _ = 1, 4 do
			for _, item in ipairs(pages:GetCurrentPage()) do
				table.insert(list, { UserId = item.Id, Name = item.DisplayName or item.Username })
			end
			if pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end)
	friendCache[player.UserId] = { At = os.clock(), List = list }
	return list
end

local function invitesFor(userId)
	local _, invites = maps()
	local list = invites:Get(tostring(userId))
	return if type(list) == "table" then list else {}
end

local requestsOf, sentBy -- join requests (below)
local requestCount = {} -- [partyId] = requests waiting, as last read or written here (the HUD dot; no MemoryStore read per GetState)
local boardCache = { At = -math.huge, Items = {} }
function PartyService.Social(player, extraLists)
	local mine = entryFor(player)
	local myPartyId = partyOf[player.UserId]
	local result = {
		Listed = mine ~= nil and isListed(mine),
		Size = mine and #mine.Record.Members or 1,
		Open = mine ~= nil and Party.IsOpen(mine.Record),
		Players = {},
		Parties = {},
		Friends = {},
		Guild = (extraLists and extraLists.Guild) or {},
		Invites = invitesFor(player.UserId),
		Requests = if mine then requestsOf(myPartyId) else {},
		IsHost = mine ~= nil and mine.Record.Members[1] == player.UserId,
		Sent = sentBy(player.UserId),
		Now = os.time(),
		OnlineSeconds = ONLINE_SECONDS,
	}
	local here = {}
	for partyId, entry in pairs(hosted) do
		if not entry.Dead and next(entry.Online) ~= nil then
			for userId in pairs(entry.Online) do
				here[userId] = true
				if userId ~= player.UserId then
					local info = memberSummary(entry, userId)
					info.UserId = userId
					info.SameParty = partyId == myPartyId
					info.PartySize = #entry.Record.Members
					table.insert(result.Players, info)
				end
			end
		end
	end
	-- the board (every server), read at most every 20 s by this server
	if os.clock() - boardCache.At > 20 then
		boardCache = { At = os.clock(), Items = maps():All(200) }
	end
	for _, item in ipairs(boardCache.Items) do
		local value = item.value
		if type(value) == "table" and item.key ~= myPartyId and #(value.Members or {}) < Party.MAX_MEMBERS then
			local local_ = hosted[item.key]
			if local_ == nil or isListed(local_) then
				table.insert(result.Parties, value)
			end
		end
	end
	for _, friend in ipairs(friendsOf(player)) do
		friend.Here = here[friend.UserId] == true
		table.insert(result.Friends, friend)
	end
	table.sort(result.Players, function(a, b)
		return a.Name < b.Name
	end)
	return true, result
end

-- Join any party by id (from the board or an invite): hosted here or not, online or offline. The joiner's party must be
-- solo (PartyCore refuses otherwise); when the party is hosted on another server, attach() teleports the joiner there.
function PartyService.JoinPartyId(player, partyId)
	if type(partyId) ~= "string" then
		return false, "BadArgs"
	end
	if partyOf[player.UserId] == partyId then
		return false, "OwnParty"
	end
	local entry = hosted[partyId]
	local record
	if entry and not entry.Dead then
		record = entry.Record
	else
		local ok, stored = PartyCore.Get(deps, partyId)
		if not ok then
			maps():Remove(partyId) -- gone: take it off the board
			return false, stored
		end
		record = stored
	end
	if not Party.IsOpen(record) then
		return false, "PartyFull"
	end
	local ok, code = PartyCore.CreateCode(deps, partyId, record.Members[1])
	if not ok then
		return false, code
	end
	return PartyService.JoinByCode(player, code)
end

local function addInvite(targetUserId, invite)
	local _, invites = maps()
	invites:Update(tostring(targetUserId), function(old)
		local list = {}
		for _, other in ipairs(type(old) == "table" and old or {}) do
			if other.From ~= invite.From and os.time() - (other.At or 0) < INVITE_TTL then
				table.insert(list, other)
			end
		end
		table.insert(list, 1, invite)
		while #list > MAX_INVITES do
			table.remove(list)
		end
		return list
	end, INVITE_TTL)
end

-- An invite to anyone (online here, elsewhere or offline). Kept until answered or INVITE_TTL.
function PartyService.Invite(player, targetUserId, fromProfile)
	local partyId = partyOf[player.UserId]
	local entry = partyId and hosted[partyId]
	if not entry then
		return false, "NoParty"
	end
	if not Party.IsOpen(entry.Record) then
		return false, "PartyFull"
	end
	if table.find(entry.Record.Members, targetUserId) then
		return false, "AlreadyTogether"
	end
	local invite = {
		From = player.UserId, FromName = player.DisplayName, PartyId = partyId,
		ClassId = fromProfile and fromProfile.Season.ClassId, Level = fromProfile and fromProfile.Season.Level, At = os.time(),
	}
	addInvite(targetUserId, invite)
	return true, invite
end

-- Join requests (owner 2026-11-30): a board party is joined by asking; the host accepts or declines in Party > Find & invite.
local REQUEST_TTL = 3 * 86400
local MAX_REQUESTS = 12 -- waiting at one party (the oldest drops off)
local MAX_SENT = 3 -- pending requests one player may have out at once

local function fresh(item, ttl)
	return type(item) == "table" and os.time() - (item.At or 0) < ttl
end

function requestsOf(partyId)
	local _, _, requests = maps()
	local stored = partyId and requests:Get("p:" .. partyId)
	local list = {}
	for _, item in ipairs(type(stored) == "table" and stored or {}) do
		if fresh(item, REQUEST_TTL) then
			table.insert(list, item)
		end
	end
	if partyId then
		requestCount[partyId] = #list
	end
	return list
end

function sentBy(userId)
	local _, _, requests = maps()
	local stored = requests:Get("u:" .. tostring(userId))
	local list = {}
	for _, item in ipairs(type(stored) == "table" and stored or {}) do
		if fresh(item, REQUEST_TTL) then
			table.insert(list, item)
		end
	end
	return list
end

-- takes userId's request off a party's list; returns it (nil when it was gone)
local function dropRequest(partyId, userId)
	local _, _, requests = maps()
	local found, left = nil, nil
	requests:Update("p:" .. partyId, function(old)
		found = nil -- MemoryStore may run this more than once
		local list = {}
		for _, item in ipairs(type(old) == "table" and old or {}) do
			if item.From == userId and found == nil then
				found = item
			elseif fresh(item, REQUEST_TTL) then
				table.insert(list, item)
			end
		end
		left = #list
		return list
	end, REQUEST_TTL)
	if left then
		requestCount[partyId] = left
	end
	return found
end

-- takes partyId off the player's sent list (nil = all of them)
local function dropSent(userId, partyId)
	local _, _, requests = maps()
	requests:Update("u:" .. tostring(userId), function(old)
		local list = {}
		for _, item in ipairs(type(old) == "table" and old or {}) do
			if partyId ~= nil and item.PartyId ~= partyId and fresh(item, REQUEST_TTL) then
				table.insert(list, item)
			end
		end
		return list
	end, REQUEST_TTL)
end

-- the player joined a party: every request they still had out is withdrawn
local function withdrawAll(userId)
	local sent = sentBy(userId)
	if #sent == 0 then
		return
	end
	for _, item in ipairs(sent) do
		dropRequest(item.PartyId, userId)
	end
	dropSent(userId, nil)
end
PartyService._WithdrawAll = withdrawAll -- JoinByCode (above) calls it after any join

-- Asks to join a party from the board. Returns true, { HostId, HostName } (to tell the host when they are here).
local function goodPartyId(partyId)
	-- party ids are GUIDs; MemoryStore keys are capped at 128 characters (a longer one made every store call fail)
	return type(partyId) == "string" and #partyId <= 64 and partyId:match("^[%w%-{}]+$") ~= nil
end

function PartyService.RequestJoin(player, partyId, profile)
	if not goodPartyId(partyId) then
		return false, "BadArgs"
	end
	local myPartyId = partyOf[player.UserId]
	if myPartyId == partyId then
		return false, "OwnParty"
	end
	local mine = myPartyId and hosted[myPartyId]
	if mine and #mine.Record.Members > 1 then
		return false, "AlreadyInParty"
	end
	local hostId, hostName, size
	local entry = hosted[partyId]
	if entry and not entry.Dead then
		if not isListed(entry) then
			return false, "NotListed"
		end
		hostId = entry.Record.Members[1]
		hostName = memberSummary(entry, hostId).Name
		size = #entry.Record.Members
	else
		local board = maps()
		local listed = board:Get(partyId)
		if type(listed) ~= "table" or type(listed.Members) ~= "table" or listed.Members[1] == nil then
			return false, "NotListed"
		end
		hostId = listed.HostId
		hostName = listed.Members[1].Name
		size = #listed.Members
	end
	if size >= Party.MAX_MEMBERS then
		return false, "PartyFull"
	end
	local sent = sentBy(player.UserId)
	local already = false
	for _, item in ipairs(sent) do
		already = already or item.PartyId == partyId
	end
	if not already and #sent >= MAX_SENT then
		return false, "TooManyRequests"
	end
	local _, _, requests = maps()
	local request = {
		From = player.UserId, FromName = player.DisplayName, At = os.time(),
		ClassId = profile and profile.Season.ClassId, Level = profile and profile.Season.Level,
	}
	local waiting = nil
	requests:Update("p:" .. partyId, function(old)
		local list = {}
		for _, item in ipairs(type(old) == "table" and old or {}) do
			if item.From ~= player.UserId and fresh(item, REQUEST_TTL) then
				table.insert(list, item)
			end
		end
		table.insert(list, request)
		while #list > MAX_REQUESTS do
			table.remove(list, 1)
		end
		waiting = #list
		return list
	end, REQUEST_TTL)
	if waiting then
		requestCount[partyId] = waiting
	end
	requests:Update("u:" .. tostring(player.UserId), function(old)
		local list = { { PartyId = partyId, HostName = hostName, At = os.time() } }
		for _, item in ipairs(type(old) == "table" and old or {}) do
			if item.PartyId ~= partyId and fresh(item, REQUEST_TTL) then
				table.insert(list, item)
			end
		end
		return list
	end, REQUEST_TTL)
	return true, { HostId = hostId, HostName = hostName }
end

function PartyService.CancelRequest(player, partyId)
	if not goodPartyId(partyId) then
		return false, "BadArgs"
	end
	dropRequest(partyId, player.UserId)
	dropSent(player.UserId, partyId)
	return true
end

-- An accepted request waiting for this player: join that party now if they are solo (returns the invite it used).
-- Not solo: it stays in their invites as "accepted your request" with a Join button.
function PartyService.JoinApproved(player)
	local myPartyId = partyOf[player.UserId]
	local mine = myPartyId and hosted[myPartyId]
	if not mine or #mine.Record.Members > 1 then
		return nil
	end
	for _, invite in ipairs(invitesFor(player.UserId)) do
		if invite.Approved and fresh(invite, INVITE_TTL) and invite.PartyId ~= myPartyId then
			local ok = PartyService.AnswerInvite(player, invite.From, true)
			if ok then
				return invite
			end
		end
	end
	return nil
end

-- The host answers a request. Accepting turns it into an Approved invite; when the asker is on this server and solo they
-- join at once (joinedNow), otherwise their own server takes it up (JoinApproved) when they are online and solo.
function PartyService.AnswerRequest(player, fromUserId, accept, profile)
	if type(fromUserId) ~= "number" then
		return false, "BadArgs"
	end
	local entry = entryFor(player)
	local partyId = partyOf[player.UserId]
	if not entry then
		return false, "NoParty"
	end
	if entry.Record.Members[1] ~= player.UserId then
		return false, "HostOnly"
	end
	if accept and not Party.IsOpen(entry.Record) then
		return false, "PartyFull"
	end
	local found = dropRequest(partyId, fromUserId)
	dropSent(fromUserId, partyId)
	if found == nil then
		return false, "RequestGone"
	end
	if not accept then
		return true, found, false
	end
	addInvite(fromUserId, {
		From = player.UserId, FromName = player.DisplayName, PartyId = partyId, Approved = true,
		ClassId = profile and profile.Season.ClassId, Level = profile and profile.Season.Level, At = os.time(),
	})
	local asker = Players:GetPlayerByUserId(fromUserId)
	local joinedNow = asker ~= nil and PartyService.JoinApproved(asker) ~= nil
	return true, found, joinedNow
end

-- new requests at parties hosted here, for hosts online here (told once per new request)
local toldRequests = {} -- [partyId] = newest request At told
local function newRequestsFor(partyId, entry)
	local hostId = entry.Record.Members[1]
	if entry.Dead or not entry.Online[hostId] then
		return nil
	end
	local list = requestsOf(partyId)
	local newest = 0
	for _, item in ipairs(list) do
		newest = math.max(newest, item.At or 0)
	end
	if newest > (toldRequests[partyId] or 0) then
		toldRequests[partyId] = newest
		return hostId, list
	end
	return nil
end

-- Answers an invite: takes it off the list; accept joins that party (wherever it is hosted)
function PartyService.AnswerInvite(player, fromUserId, accept)
	local _, invites = maps()
	local found = nil
	invites:Update(tostring(player.UserId), function(old)
		found = nil -- MemoryStore may run this more than once (retries): start fresh each time
		local list = {}
		for _, other in ipairs(type(old) == "table" and old or {}) do
			if other.From == fromUserId and found == nil then
				found = other
			else
				table.insert(list, other)
			end
		end
		return list
	end, INVITE_TTL)
	if found == nil then
		return false, "InviteExpired"
	end
	if not accept then
		return true, found
	end
	local ok, reason = PartyService.JoinPartyId(player, found.PartyId)
	return ok, if ok then found else reason
end

-- invites waiting for players online here (the server tells them once per new invite)
local toldInvites = {} -- [userId] = newest invite At told
function PartyService.NewInvitesFor(player)
	local list = invitesFor(player.UserId)
	local newest = 0
	for _, invite in ipairs(list) do
		newest = math.max(newest, invite.At or 0)
	end
	if newest > (toldInvites[player.UserId] or 0) then
		toldInvites[player.UserId] = newest
		return list
	end
	return nil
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
function PartyService.PartyIdOf(player)
	return partyOf[player.UserId]
end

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

-- join requests waiting for this player to answer (only the host answers): the Party button's red dot. Uses the count
-- this server last saw (the minute loop rereads it for every online host), so GetState costs no MemoryStore read.
function PartyService.PendingRequests(player)
	local partyId = partyOf[player.UserId]
	local entry = partyId and hosted[partyId]
	if not entry or entry.Record.Members[1] ~= player.UserId then
		return 0
	end
	return requestCount[partyId] or 0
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
		-- whose mercenaries fill the free seats ("Use my mercenaries": the last one to press it)
		MercOwner = record.MercOwner,
		MercsMine = record.MercOwner == tostring(player.UserId),
		MercOwnerName = (function()
			local snap = record.MercOwner and record.Snapshots[record.MercOwner]
			return snap and snap.Name or nil
		end)(),
		Seats = #record.Members, -- players in the party (the rest are mercenaries)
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

local inviteListener = nil -- ApiService: fn(player, invites) tells an online player about new invites
local requestListener = nil -- ApiService: fn(player, "Requests" | "Joined", data): join requests for a host, an accepted request joined
function PartyService.SetInviteListener(fn)
	inviteListener = fn
end

function PartyService.SetRequestListener(fn)
	requestListener = fn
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

	-- the party board and invites (Find & invite): publish this server's open parties, tell players about new invites
	task.spawn(function()
		while true do
			task.wait(PUBLISH_SECONDS)
			local ok, err = pcall(publishBoard)
			if not ok then
				warn("[PartyService] party board: " .. tostring(err))
			end
			for _, player in ipairs(Players:GetPlayers()) do
				local okJoin, joined = pcall(PartyService.JoinApproved, player)
				if okJoin and joined and requestListener then
					requestListener(player, "Joined", joined)
				end
				local okInv, list = pcall(PartyService.NewInvitesFor, player)
				if okInv and list and inviteListener then
					inviteListener(player, list)
				end
			end
			for partyId, entry in pairs(table.clone(hosted)) do
				local okReq, hostId, list = pcall(newRequestsFor, partyId, entry)
				local host = okReq and hostId and Players:GetPlayerByUserId(hostId)
				if host and requestListener then
					requestListener(host, "Requests", list)
				end
			end
		end
	end)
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
		-- all at once: Roblox gives 30 s, and one party's trouble must not keep the others from saving
		local open = 0
		for partyId, entry in pairs(table.clone(hosted)) do
			open += 1
			task.spawn(function()
				local ok, err = pcall(withPartyLock, partyId, function()
					local managed = managedSet(entry)
					for userId, online in pairs(table.clone(entry.Online)) do
						entry.Online[userId] = nil
						Party.CloseSession(entry.Record, userId, online.Name, online.Profile, now())
					end
					entry.Dirty = true
					saveNow(entry, managed)
					PartyCore.ReleaseHost(deps, partyId)
					hosted[partyId] = nil
				end)
				if not ok then
					warn(("[PartyService] Could not close party %s: %s"):format(tostring(partyId), tostring(err)))
				end
				open -= 1
			end)
		end
		while open > 0 do
			task.wait()
		end
	end)
end

return PartyService
