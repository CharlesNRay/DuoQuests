--[[
	GuildService (ModuleScript)
	Location: ServerScriptService > Server > Services > GuildService

	Guilds are shared across every Roblox server through DataStores, like the season boss:
	  G_<id>        the guild document (see Shared/Guilds)
	  N_<name>      name -> id, so names are unique
	  U_<userId>    user -> guild id (so an approved request finds you from any server)
	  Directory     a list of guild summaries for the browser

	Every change goes through DataStore:UpdateAsync (atomic, may rerun, so the transform is pure). Without DataStore access
	(Studio) everything lives in memory on this server. Members never need to be online together: missions are collective and
	the raid boss has one shared health bar.

	  GuildService.Init(getProfile, onChanged)
	  GuildService.OnPlayerReady(player, profile) / OnPlayerLeaving(player, profile)
	  GuildService.State(player, profile)               -> true, { Guild = view|nil, Marks, Wish, Create }
	  GuildService.Create / Join / Leave / Kick / SetRank / Transfer / Approve / SetInfo / Buy / ClaimMission /
	  GuildService.RaidChallenge / RaidClaim / Search / Wish / Chat(text)   (chat: filtered, 1 message per Config.ChatGap s)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STORE_PREFIX = require(Shared.Config.DataStores).Prefix -- every DataStore name starts with it (Config/DataStores)
local Guilds = require(Shared.Guilds)
local GuildWish = require(Shared.GuildWish)
local Config = require(Shared.Config.Guilds)
local Bosses = require(Shared.Bosses)
local Quests = require(Shared.Quests)
local Progression = require(Shared.Progression)
local TableUtil = require(Shared.Util.TableUtil)
local Power = require(Shared.Power)
local TextCut = require(Shared.Util.TextCut)

local GuildService = {}

local IS_STUDIO = RunService:IsStudio()
local CACHE_SECONDS = 15
local TOUCH_SECONDS = 300 -- how often a player's "last seen" is written
local FLUSH_SECONDS = 120

local store = nil
local mem = {} -- fallback when there is no DataStore
local cache = {} -- [guildId] = { Guild, At }
local dirty = {} -- [guildId] = true when the directory entry needs rewriting
local lastTouch = {} -- [userId] = os.clock()
local lastFlush = {} -- [userId] = os.clock()
local getProfile, onChanged

---------------------------------------------------------------- storage
-- fn(old) -> newValue|nil, outcome   (nil cancels the write; outcome is handed back)
local function mutate(key, fn)
	local outcome
	local function transform(old)
		local new, result = fn(old)
		outcome = result
		return new
	end
	if store then
		local ok, err
		for attempt = 1, 3 do
			ok, err = pcall(function()
				return store:UpdateAsync(key, transform)
			end)
			if ok then
				break
			end
			task.wait(0.5 * attempt)
		end
		if not ok then
			warn("[GuildService] " .. key .. ": " .. tostring(err))
			return nil, { false, "Unavailable" }
		end
		return outcome
	end
	local new = transform(if mem[key] ~= nil then TableUtil.DeepCopy(mem[key]) else nil)
	if new ~= nil then
		mem[key] = TableUtil.DeepCopy(new)
	end
	return outcome
end

-- Returns value, ok. ok = false: the store could not be read, which is NOT the same as "there is nothing" (a failed read
-- threw members out of their guild and took guilds off the list).
local function read(key)
	if store then
		local ok, value
		for attempt = 1, 2 do
			ok, value = pcall(function()
				return store:GetAsync(key)
			end)
			if ok then
				return value, true
			end
			if attempt == 1 then
				task.wait(0.5)
			end
		end
		warn("[GuildService] read " .. key .. ": " .. tostring(value))
		return nil, false
	end
	return if mem[key] ~= nil then TableUtil.DeepCopy(mem[key]) else nil, true
end

local function remove(key)
	if store then
		pcall(function()
			store:RemoveAsync(key)
		end)
	else
		mem[key] = nil
	end
end

-- Returns guild, ok (ok = false: could not be read; the guild is then the last copy seen, or nil)
local function fetch(id, force)
	local c = cache[id]
	if c and not force and os.clock() - c.At < CACHE_SECONDS then
		return c.Guild, true
	end
	local g, ok = read("G_" .. id)
	if not ok then
		return c and c.Guild or nil, false
	end
	if g then
		cache[id] = { Guild = g, At = os.clock() }
	else
		cache[id] = nil
	end
	return g, true
end

-- The guild a player is in, checked in the guild itself: U_<userId> alone can be out of date (dropped for being away, or
-- a write that failed). Returns id | nil, ok.
local function guildOf(userId)
	local id, ok = read("U_" .. userId)
	if not ok then
		return nil, false
	end
	if type(id) ~= "string" then
		return nil, true
	end
	local g, readable = fetch(id, true)
	if not readable then
		return nil, false
	end
	return if g and g.Members[tostring(userId)] then id else nil, true
end

-- run a change on a guild; outcome = { true, data } | { false, reason }
local function change(id, fn)
	local latest
	local outcome = mutate("G_" .. id, function(g)
		latest = nil
		if g == nil or g.Disbanded then -- (a deleted guild could still be joined from an old list)
			return nil, { false, "NoGuild" }
		end
		local new, result = fn(g)
		latest = new
		if new == nil then
			return nil, result
		end
		return new, result
	end)
	if outcome == nil then
		return false, "Unavailable"
	end
	cache[id] = if latest then { Guild = latest, At = os.clock() } else nil -- what was just written, no second read needed
	if outcome[1] then
		dirty[id] = true
	end
	return outcome[1], outcome[2]
end

---------------------------------------------------------------- profile helpers
local function info(player, profile)
	return { Name = player.Name, Level = profile.Season.Level, Frontier = profile.Season.HighestStage, IP = Power.Hero(profile).Total }
end

-- a message to a player on this server (a toast), set by ApiService (GuildService.SetNotifier)
local notify = nil
function GuildService.SetNotifier(fn)
	notify = fn
end
local function tell(userId, text)
	local player = Players:GetPlayerByUserId(userId)
	if player and notify then
		notify(player, text)
	end
end

local function sync(player, profile, g)
	local perm = profile.Permanent
	local before = perm.GuildBuffs
	if g and g.Members[tostring(player.UserId)] then
		perm.Guild = { Id = g.Id, Name = g.Name, Tag = g.Tag }
		perm.GuildBuffs = Guilds.Buffs(g)
	else
		perm.Guild = nil
		perm.GuildBuffs = nil
		perm.GuildPending = nil
	end
	local changed = (before == nil) ~= (perm.GuildBuffs == nil) or (before and perm.GuildBuffs and #before.Mods ~= #perm.GuildBuffs.Mods)
	if not changed and before and perm.GuildBuffs then
		for index, mod in ipairs(perm.GuildBuffs.Mods) do
			if before.Mods[index].Value ~= mod.Value then changed = true end
		end
		changed = changed or before.GoldGain ~= perm.GuildBuffs.GoldGain or before.XPGain ~= perm.GuildBuffs.XPGain
	end
	if changed and onChanged then
		onChanged(player)
	end
end

local function applyReward(profile, reward)
	local c = profile.Season.Currencies
	if reward.GoldClears then
		c.Gold += math.floor(Progression.ClearRewards(profile.Season.HighestStage or 1, true, nil).Gold * reward.GoldClears)
	end
	if reward.Gold then -- raid rewards are also in clears
		c.Gold += math.floor(Progression.ClearRewards(profile.Season.HighestStage or 1, true, nil).Gold * reward.Gold)
	end
	c.Wishstones = (c.Wishstones or 0) + (reward.Wishstones or 0)
	profile.Permanent.GuildMarks = (profile.Permanent.GuildMarks or 0) + (reward.Marks or 0)
end

local function filtered(text, player)
	if text == "" then
		return text
	end
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		return if IS_STUDIO then text else nil
	end
	return result
end

---------------------------------------------------------------- directory
local function summaryRow(g)
	return Guilds.Summary(g, os.time())
end

local function flushDirectory()
	local ids = {}
	for id in pairs(dirty) do
		table.insert(ids, id)
	end
	if #ids == 0 then
		return
	end
	local rows = {}
	for _, id in ipairs(ids) do
		dirty[id] = nil
		local g, ok = read("G_" .. id)
		if ok then
			rows[id] = if g and not g.Disbanded then summaryRow(g) else false
		else
			dirty[id] = true -- could not be read: try again next time
		end
	end
	if next(rows) == nil then
		return
	end
	local written = mutate("Directory", function(dir)
		dir = dir or { List = {} }
		for id, row in pairs(rows) do
			dir.List[id] = if row then row else nil
		end
		local count = 0
		for _ in pairs(dir.List) do
			count += 1
		end
		if count > 400 then -- keep the most powerful
			local sorted = {}
			for id, row in pairs(dir.List) do
				table.insert(sorted, { Id = id, Power = row.Power })
			end
			table.sort(sorted, function(a, b) return a.Power > b.Power end)
			for index = 401, #sorted do
				dir.List[sorted[index].Id] = nil
			end
		end
		return dir, { true }
	end)
	if written == nil then
		for id in pairs(rows) do
			dirty[id] = true
		end
	end
end

local tidyEmpty -- (below) deletes a guild that has been empty a day
function GuildService.Search(player, profile, query)
	local dir = read("Directory") or { List = {} }
	query = if type(query) == "string" then query:lower():sub(1, 24) else ""
	local rows = {}
	for _, row in pairs(dir.List) do
		if row.Count == 0 then
			task.spawn(tidyEmpty, row.Id) -- deleted once it has been empty a day
		end
		if query == "" or row.Name:lower():find(query, 1, true) or row.Tag:lower() == query then
			table.insert(rows, row)
		end
	end
	table.sort(rows, function(a, b)
		if a.Open ~= b.Open then
			return a.Open
		end
		if a.Active ~= b.Active then
			return a.Active > b.Active
		end
		return a.Name < b.Name
	end)
	while #rows > 25 do
		table.remove(rows)
	end
	return true, { Guilds = rows }
end

---------------------------------------------------------------- state
local function stateFor(player, profile, g)
	local data = {
		Marks = profile.Permanent.GuildMarks or 0,
		Wish = GuildWish.Info(profile),
		Create = { Gold = Config.CreateGold, MinLevel = Config.CreateMinLevel },
	}
	if g then
		data.Guild = Guilds.View(g, player.UserId, os.time())
		local ledger = Guilds.Ledger(profile.Permanent)
		local raid = data.Guild.Raid
		raid.KillCurrent = select(2, Guilds.KillPreview(g, player.UserId, ledger, "Current"))
		raid.KillPrev = select(2, Guilds.KillPreview(g, player.UserId, ledger, "Prev"))
		if g.Prev and ledger.Claims[Guilds.ShareKey(g.Prev.Week)] then
			raid.PrevClaim = false
		end
	else
		local invites = read("I_" .. player.UserId)
		data.Invites = if type(invites) == "table" then invites else {}
	end
	data.CreatesLeft = (function()
		local made = profile.Season.GuildCreates
		local today = math.floor(os.time() / Config.Day)
		return Config.CreatesPerDay - (if type(made) == "table" and made.Day == today then made.N else 0)
	end)()
	return data
end

-- Opens (or refreshes) your guild: touches your "last seen", rolls days/weeks over and checks leader succession.
-- Returns guild | nil, ok (ok = false: the store could not be read, nothing was changed).
local function refresh(player, profile, force)
	local pointer = profile.Permanent.Guild
	if pointer == nil then
		-- approved from another server? the user pointer tells
		local id, known = guildOf(player.UserId)
		if id then
			sync(player, profile, (fetch(id)))
			pointer = profile.Permanent.Guild
		end
		if pointer == nil then
			return nil, known
		end
	end
	local now = os.time()
	local g, readable = fetch(pointer.Id)
	if g == nil then
		if not readable then
			return nil, false
		end
		sync(player, profile, nil)
		return nil, true
	end
	local me = g.Members[tostring(player.UserId)]
	if me == nil then
		sync(player, profile, nil)
		return nil, true
	end
	local stale = force or now - me.LastSeen > TOUCH_SECONDS or g.Missions.Day ~= math.floor(now / Config.Day)
		or not g.Raid or g.Raid.Week ~= (math.floor(now / Config.Day) + 3) // 7
		or now - (g.Members[tostring(g.Leader)] or { LastSeen = 0 }).LastSeen >= Config.InactiveDays * Config.Day
	if stale then
		local ok, fresh = change(pointer.Id, function(doc)
			Guilds.Touch(doc, player.UserId, now, info(player, profile))
			Guilds.Roll(doc, now)
			Guilds.CheckSuccession(doc, now)
			return doc, { true, doc }
		end)
		if ok then
			g = fresh
		end
	end
	if g and g.Members[tostring(player.UserId)] then
		sync(player, profile, g)
		lastTouch[player.UserId] = os.clock()
		return g, true
	end
	sync(player, profile, nil)
	return nil, true
end

function GuildService.State(player, profile)
	local g, ok = refresh(player, profile, false)
	if not ok then
		return false, "Unavailable"
	end
	return true, stateFor(player, profile, g)
end

local function reply(player, profile, ok, extra)
	local g = if profile.Permanent.Guild then (fetch(profile.Permanent.Guild.Id)) else nil
	if g then
		sync(player, profile, g)
	end
	local data = stateFor(player, profile, g)
	if type(extra) == "table" then
		for k, v in pairs(extra) do
			data[k] = v
		end
	end
	return ok, data
end

---------------------------------------------------------------- actions
-- Founding and joining: nil when the player is free to, else the reason. A guild may have accepted them a moment ago
-- (from another server), which their profile does not know yet: they ended up a member of two guilds.
local function notFree(player, profile)
	if profile.Permanent.Guild then
		return "AlreadyInGuild"
	end
	local id, ok = guildOf(player.UserId)
	if not ok then
		return "Unavailable"
	end
	if id then
		sync(player, profile, (fetch(id)))
		return "AlreadyInGuild"
	end
	return nil
end

function GuildService.Create(player, profile, name, tag, open)
	if profile.Permanent.Guild then
		return false, "AlreadyInGuild"
	end
	if profile.Season.Level < Config.CreateMinLevel then
		return false, "LevelTooLow"
	end
	if profile.Season.Currencies.Gold < Config.CreateGold then
		return false, "NotEnoughGold"
	end
	-- at most CreatesPerDay new guilds a day for this character (owner 2026-12-01: no spam)
	local today = math.floor(os.time() / Config.Day)
	local made = profile.Season.GuildCreates
	if type(made) ~= "table" or made.Day ~= today then
		made = { Day = today, N = 0 }
		profile.Season.GuildCreates = made
	end
	if made.N >= Config.CreatesPerDay then
		return false, "TooManyGuilds"
	end
	local cleanName, why = Guilds.CleanName(name)
	if not cleanName then
		return false, why
	end
	local cleanTag, why2 = Guilds.CleanTag(tag)
	if not cleanTag then
		return false, why2
	end
	local safeName = filtered(cleanName, player)
	if safeName ~= cleanName then
		return false, "Inappropriate"
	end
	if filtered(cleanTag, player) ~= cleanTag then -- the tag shows beside members' names too (it was not filtered)
		return false, "Inappropriate"
	end
	local taken = notFree(player, profile)
	if taken then
		return false, taken
	end
	local id = HttpService:GenerateGUID(false):gsub("-", ""):sub(1, 10)
	local claim = mutate("N_" .. cleanName:lower():gsub(" ", "_"), function(old)
		if old ~= nil then
			return nil, { false, "NameTaken" }
		end
		return id, { true }
	end)
	if claim == nil or not claim[1] then
		return false, claim and claim[2] or "Unavailable"
	end
	local g = Guilds.New(id, cleanName, cleanTag, player.UserId, info(player, profile), os.time())
	g.Open = open ~= false
	Guilds.Roll(g, os.time())
	if mutate("G_" .. id, function() return g, { true } end) == nil then
		remove("N_" .. cleanName:lower():gsub(" ", "_")) -- not saved: free the name, take no gold
		return false, "Unavailable"
	end
	mutate("U_" .. player.UserId, function() return id, { true } end)
	profile.Season.Currencies.Gold -= Config.CreateGold
	made.N += 1
	dirty[id] = true
	cache[id] = nil
	cache[id] = { Guild = g, At = os.clock() }
	sync(player, profile, g)
	return reply(player, profile, true)
end

function GuildService.Join(player, profile, id)
	if type(id) ~= "string" or #id > 20 then
		return false, "BadArgs"
	end
	local taken = notFree(player, profile)
	if taken then
		return false, taken
	end
	local ok, result = change(id, function(g)
		local good, what = Guilds.Join(g, player.UserId, info(player, profile), os.time())
		if not good then
			return nil, { false, what }
		end
		return g, { true, what }
	end)
	if not ok then
		return false, result
	end
	if result == "Joined" then
		mutate("U_" .. player.UserId, function() return id, { true } end)
		remove("I_" .. player.UserId)
		sync(player, profile, (fetch(id)))
	end
	return reply(player, profile, true, { Joined = result })
end

-- Invites (owner 2026-12-01): a leader or officer invites a player in no guild; the invite waits with the player
-- (I_<userId>, newest first) and joins them at once when accepted.
function GuildService.Invite(player, profile, targetUserId)
	local id = profile.Permanent.Guild and profile.Permanent.Guild.Id
	if not id then
		return false, "NotInGuild"
	end
	if type(targetUserId) ~= "number" or targetUserId == player.UserId then
		return false, "BadArgs"
	end
	local g = fetch(id, true)
	if not g or not Guilds.CanInvite(g, player.UserId) then
		return false, "NotAllowed"
	end
	local theirs, known = guildOf(targetUserId)
	if not known then
		return false, "Unavailable"
	end
	if theirs then
		return false, "TheyHaveGuild"
	end
	local sent = mutate("I_" .. targetUserId, function(old)
		local list = { { GuildId = id, Name = g.Name, Tag = g.Tag, By = player.Name, At = os.time() } }
		for _, inv in ipairs(type(old) == "table" and old or {}) do
			if inv.GuildId ~= id and #list < Config.MaxInvites then
				table.insert(list, inv)
			end
		end
		return list, { true }
	end)
	if sent == nil then
		return false, "Unavailable"
	end
	tell(targetUserId, ("🛡 %s invited you to the guild %s [%s]. Answer in Guild."):format(player.Name, g.Name, g.Tag))
	return reply(player, profile, true)
end

function GuildService.AnswerInvite(player, profile, guildId, accept)
	if type(guildId) ~= "string" then
		return false, "BadArgs"
	end
	local invites, readable = read("I_" .. player.UserId)
	if not readable then
		return false, "Unavailable"
	end
	local found = false
	for _, inv in ipairs(type(invites) == "table" and invites or {}) do
		found = found or inv.GuildId == guildId
	end
	if not found then
		return false, "NoInvite"
	end
	local function drop()
		mutate("I_" .. player.UserId, function(old)
			local list = {}
			for _, inv in ipairs(type(old) == "table" and old or {}) do
				if inv.GuildId ~= guildId then
					table.insert(list, inv)
				end
			end
			return list, { true }
		end)
	end
	if not accept then
		drop()
		return reply(player, profile, true)
	end
	local taken = notFree(player, profile)
	if taken then
		return false, taken
	end
	local ok, result = change(guildId, function(g)
		local good, why = Guilds.AddMember(g, player.UserId, info(player, profile), os.time()) -- an invite skips the requirements
		if not good then
			return nil, { false, why }
		end
		return g, { true }
	end)
	if not ok then
		if result == "NoGuild" then
			drop() -- the guild is gone; a full guild or a busy store keeps the invite for another try
		end
		return false, result
	end
	mutate("U_" .. player.UserId, function() return guildId, { true } end)
	remove("I_" .. player.UserId)
	sync(player, profile, (fetch(guildId)))
	return reply(player, profile, true)
end

-- the new leader saw the "you lead the guild now" card
function GuildService.NewsSeen(player, profile)
	local id = profile.Permanent.Guild and profile.Permanent.Guild.Id
	if not id then
		return false, "NotInGuild"
	end
	change(id, function(g)
		if g.LeaderNews and g.LeaderNews.UserId == player.UserId then
			g.LeaderNews = nil
			return g, { true }
		end
		return nil, { true }
	end)
	return reply(player, profile, true)
end

local function myId(profile)
	return profile.Permanent.Guild and profile.Permanent.Guild.Id
end

-- your guild mates (Party > Find & invite lists them to invite, online or not)
function GuildService.MemberList(player, profile)
	local id = profile and myId(profile)
	local g = id and fetch(id)
	local list = {}
	for key, member in pairs(g and g.Members or {}) do
		local userId = tonumber(key)
		if userId and userId ~= player.UserId then
			table.insert(list, { UserId = userId, Name = member.Name or key, Level = member.Level, LastSeen = member.LastSeen })
		end
	end
	table.sort(list, function(a, b)
		return (a.LastSeen or 0) > (b.LastSeen or 0)
	end)
	return list
end

-- Leaving (owner 2026-12-01: there is no disband). A leader hands the guild to successorId or, if they skip the pick, to
-- the most progressed active member, who is told. The last one out leaves an empty guild for Config.EmptyDays, then it
-- is deleted (Search tidies it up).
function GuildService.Leave(player, profile, successorId)
	local id = myId(profile)
	if not id then
		return false, "NotInGuild"
	end
	if successorId ~= nil and type(successorId) ~= "number" then
		return false, "BadArgs"
	end
	GuildService.Flush(player, profile, true)
	local ok, result = change(id, function(g)
		local good, heir = Guilds.Leave(g, player.UserId, os.time(), successorId)
		if not good then
			return nil, { false, heir }
		end
		return g, { true, { Heir = heir, Name = g.Name } }
	end)
	if not ok then
		return false, result
	end
	if result and result.Heir then
		tell(result.Heir, ("👑 %s left %s and you are its leader now."):format(player.Name, tostring(result.Name)))
	end
	dirty[id] = true
	cache[id] = nil
	remove("U_" .. player.UserId)
	sync(player, profile, nil)
	return reply(player, profile, true)
end

-- an empty guild past Config.EmptyDays: delete it and free its name (called lazily from Search)
function tidyEmpty(id)
	local name = nil
	local _, why = change(id, function(g)
		if Guilds.Expired(g, os.time()) and not g.Disbanded then
			g.Disbanded = true
			name = g.Name
			return g, { true }
		end
		return nil, { true }
	end)
	if name then
		remove("N_" .. name:lower():gsub(" ", "_"))
		dirty[id] = true
		cache[id] = nil
	elseif why == "NoGuild" then
		dirty[id] = true -- deleted before, but still on the list
	end
end

-- the party ultimate the player's party picked (PartyService is required late: the services load each other)
local function partyUltimate(player)
	local ok, id = pcall(function()
		return require(script.Parent.PartyService).UltimateIdOf(player)
	end)
	return if ok then id else nil
end

local function onMember(player, profile, method, ...)
	local id = myId(profile)
	if not id then
		return false, "NotInGuild"
	end
	local args = table.pack(...)
	local ok, result = change(id, function(g)
		local good, why = Guilds[method](g, player.UserId, table.unpack(args, 1, args.n))
		if not good then
			return nil, { false, why }
		end
		return g, { true, why }
	end)
	if not ok then
		return false, result
	end
	return reply(player, profile, true)
end

function GuildService.Kick(player, profile, userId)
	if type(userId) ~= "number" then
		return false, "BadArgs"
	end
	local id = myId(profile)
	local ok, data = onMember(player, profile, "Kick", userId, os.time())
	if ok then
		if read("U_" .. userId) == id then
			remove("U_" .. userId)
		end
		local target = Players:GetPlayerByUserId(userId)
		local theirs = target and getProfile(target)
		if theirs and theirs.Permanent.Guild and theirs.Permanent.Guild.Id == id then
			sync(target, theirs, nil) -- on another server: at their next Flush
		end
	end
	return ok, data
end

function GuildService.SetRank(player, profile, userId, rank)
	if type(userId) ~= "number" or type(rank) ~= "string" then
		return false, "BadArgs"
	end
	return onMember(player, profile, "SetRank", userId, rank)
end

function GuildService.Transfer(player, profile, userId)
	if type(userId) ~= "number" then
		return false, "BadArgs"
	end
	return onMember(player, profile, "TransferLeader", userId, os.time())
end

function GuildService.Approve(player, profile, userId, accept)
	if type(userId) ~= "number" then
		return false, "BadArgs"
	end
	local id = myId(profile)
	if accept == true and id then
		-- they may have asked several guilds, and another one was quicker
		local theirs, known = guildOf(userId)
		if not known then
			return false, "Unavailable"
		end
		if theirs and theirs ~= id then
			local dropped, why = onMember(player, profile, "Approve", userId, false, os.time())
			return false, if dropped then "TheyHaveGuild" else why
		end
	end
	local ok, data = onMember(player, profile, "Approve", userId, accept == true, os.time())
	if ok and accept == true then
		mutate("U_" .. userId, function() return id, { true } end)
	end
	return ok, data
end

function GuildService.SetInfo(player, profile, fields)
	if type(fields) ~= "table" then
		return false, "BadArgs"
	end
	local desc = nil
	if fields.Desc ~= nil then
		desc = filtered(TextCut(tostring(fields.Desc), Config.DescMax), player)
		if desc == nil then
			return false, "Inappropriate"
		end
	end
	return onMember(player, profile, "SetInfo", { Desc = desc, Open = fields.Open, MinLevel = fields.MinLevel, MinIP = fields.MinIP })
end

local lastChat = {} -- [userId] = os.clock() of the last message
function GuildService.Chat(player, profile, text)
	if type(text) ~= "string" then
		return false, "BadArgs"
	end
	text = TextCut(text:gsub("[%c]", " "):match("^%s*(.-)%s*$"), Config.ChatMax)
	if text == "" then
		return false, "Empty"
	end
	if os.clock() - (lastChat[player.UserId] or -math.huge) < Config.ChatGap then
		return false, "TooFast"
	end
	-- players whose account cannot chat (age or parental settings) cannot post either
	local okChat, canChat = pcall(function()
		return game:GetService("TextChatService"):CanUserChatAsync(player.UserId)
	end)
	if okChat and canChat == false then
		return false, "ChatOff"
	end
	local safe = filtered(text, player)
	if safe == nil then
		return false, "Inappropriate"
	end
	lastChat[player.UserId] = os.clock()
	return onMember(player, profile, "Chat", safe, os.time())
end

function GuildService.Buy(player, profile, upgradeId)
	if type(upgradeId) ~= "string" then
		return false, "BadArgs"
	end
	return onMember(player, profile, "Buy", upgradeId, os.time())
end

function GuildService.ClaimMission(player, profile, kind, index)
	local id = myId(profile)
	if not id then
		return false, "NotInGuild"
	end
	if (kind ~= "Daily" and kind ~= "Weekly") or type(index) ~= "number" then
		return false, "BadArgs"
	end
	GuildService.Flush(player, profile, true)
	local ok, reward = change(id, function(g)
		local good, result = Guilds.ClaimMission(g, player.UserId, kind, index, os.time())
		if not good then
			return nil, { false, result }
		end
		return g, { true, result }
	end)
	if not ok then
		return false, reward
	end
	applyReward(profile, reward)
	return reply(player, profile, true, { Reward = reward })
end

function GuildService.ClaimMissionBonus(player, profile, kind)
	local id = myId(profile)
	if not id then
		return false, "NotInGuild"
	end
	if kind ~= "Daily" and kind ~= "Weekly" then
		return false, "BadArgs"
	end
	GuildService.Flush(player, profile, true)
	local ok, reward = change(id, function(g)
		local good, result = Guilds.ClaimMissionBonus(g, player.UserId, kind, os.time())
		if not good then
			return nil, { false, result }
		end
		return g, { true, result }
	end)
	if not ok then
		return false, reward
	end
	applyReward(profile, reward)
	return reply(player, profile, true, { Reward = reward })
end

---------------------------------------------------------------- the raid
function GuildService.RaidChallenge(player, profile, team, playFight)
	local id = myId(profile)
	if not id then
		return false, "NotInGuild"
	end
	local g = fetch(id, true)
	if g == nil or g.Members[tostring(player.UserId)] == nil then
		return false, "NotMember"
	end
	local now = os.time()
	Guilds.Roll(g, now)
	if g.Raid.Defeated then
		return false, "Defeated"
	end
	if Guilds.RaidAttempts(g, player.UserId, now) <= 0 then
		return false, "NoAttempts"
	end
	local boss = Guilds.RaidTierBoss(g.Raid) -- the one on the screen (every tier fought the week's first boss)
	if boss == nil then
		return false, "NoRaid"
	end
	-- strikes belong to the ACCOUNT: a fresh guild does not bring fresh battles (owner 2026-12-13)
	local ledger = Guilds.Ledger(profile.Permanent)
	local today = math.floor(now / Config.Day)
	if ledger.Strikes == nil or ledger.Strikes.Day ~= today then
		ledger.Strikes = { Day = today, N = 0 }
	end
	if ledger.Strikes.N >= Config.Raid.StrikesPerDay then
		return false, "NoAttempts"
	end
	local members = { { Id = tostring(player.UserId), Name = player.Name, Profile = profile } }
	for _, mate in ipairs(team or {}) do
		table.insert(members, { Id = mate.Id, Name = mate.Name, Snapshot = mate.Snapshot })
	end
	local damage, _, fight = Bosses.Challenge(members, boss, profile.Season.HighestStage, math.random(1, 1e9), true, partyUltimate(player))
	local ok, result = change(id, function(doc)
		local good, res = Guilds.RaidHit(doc, player.UserId, damage, os.time())
		if not good then
			return nil, { false, res }
		end
		return doc, { true, res }
	end)
	if not ok then
		return false, result
	end
	ledger.Strikes.N += 1
	Quests.Record(profile, "Raid", 1)
	GuildService.Flush(player, profile, true)
	if fight and playFight then
		playFight(fight, boss.Name, result.Damage)
	end
	return reply(player, profile, true, { Damage = result.Damage, Defeated = result.Defeated })
end

function GuildService.RaidClaim(player, profile, which)
	local id = myId(profile)
	if not id then
		return false, "NotInGuild"
	end
	if which ~= "Current" and which ~= "Prev" then
		return false, "BadArgs"
	end
	local ledger = Guilds.Ledger(profile.Permanent)
	local shareKey
	local ok, reward = change(id, function(g)
		local raid = if which == "Prev" then g.Prev else g.Raid
		shareKey = if raid then Guilds.ShareKey(raid.Week) else nil
		if shareKey and ledger.Claims[shareKey] then
			return nil, { false, "AlreadyClaimed" } -- this account was paid for that week's strikes (maybe by another guild)
		end
		local good, result = Guilds.RaidClaim(g, player.UserId, which, os.time())
		if not good then
			return nil, { false, result }
		end
		return g, { true, result }
	end)
	if not ok then
		return false, reward
	end
	if shareKey then
		ledger.Claims[shareKey] = true
	end
	applyReward(profile, reward)
	return reply(player, profile, true, { Reward = reward })
end

-- Pay the guild's boss kills (every member, and whoever joined the guild that week), once per account per week and tier.
function GuildService.KillClaim(player, profile, which)
	local id = myId(profile)
	if not id then
		return false, "NotInGuild"
	end
	if which ~= "Current" and which ~= "Prev" then
		return false, "BadArgs"
	end
	local g = fetch(id, true)
	if g == nil or g.Members[tostring(player.UserId)] == nil then
		return false, "NotMember"
	end
	local ledger = Guilds.Ledger(profile.Permanent)
	local good, reward = Guilds.KillClaim(g, player.UserId, ledger, which, os.time())
	if not good then
		return false, reward
	end
	applyReward(profile, reward)
	return reply(player, profile, true, { KillReward = reward })
end

---------------------------------------------------------------- guild wish
function GuildService.Wish(player, profile, count)
	if type(count) ~= "number" then
		return false, "BadArgs"
	end
	local ok, data = GuildWish.Wish(profile, count)
	if not ok then
		return false, data
	end
	Quests.Record(profile, "Wish", #data.Results)
	if onChanged then
		onChanged(player)
	end
	return reply(player, profile, true, { Results = data.Results })
end

---------------------------------------------------------------- contributions
-- Send what a player did (queued in Permanent.GuildPending by Quests.Record) to the shared guild.
function GuildService.Flush(player, profile, force)
	local pointer, pending = profile.Permanent.Guild, profile.Permanent.GuildPending
	if pointer == nil or pending == nil or next(pending) == nil then
		return
	end
	if not force and os.clock() - (lastFlush[player.UserId] or 0) < FLUSH_SECONDS then
		return
	end
	lastFlush[player.UserId] = os.clock()
	-- taken out before the write: a second send meanwhile (a mission claim, leaving) counted the same things twice
	local sent = table.clone(pending)
	table.clear(pending)
	local now = os.time()
	local ok, why = change(pointer.Id, function(g)
		if g.Members[tostring(player.UserId)] == nil then
			return nil, { false, "NotMember" }
		end
		for event, amount in pairs(sent) do
			Guilds.Contribute(g, player.UserId, event, amount, now)
		end
		Guilds.Touch(g, player.UserId, now, info(player, profile))
		Guilds.CheckSuccession(g, now)
		return g, { true }
	end)
	local guild = profile.Permanent.Guild
	if ok or guild == nil or guild.Id ~= pointer.Id then
		return
	end
	if why == "NotMember" or why == "NoGuild" then
		sync(player, profile, nil) -- removed meanwhile (they kept the guild's buffs until their next visit)
		return
	end
	local queue = profile.Permanent.GuildPending or {} -- not written: it waits for the next send
	profile.Permanent.GuildPending = queue
	for event, amount in pairs(sent) do
		queue[event] = (queue[event] or 0) + amount
	end
end

function GuildService.OnPlayerReady(player, profile)
	task.spawn(function()
		refresh(player, profile, true)
	end)
end

function GuildService.OnPlayerLeaving(player, profile)
	if profile and profile.Permanent.Guild then
		GuildService.Flush(player, profile, true)
	end
	lastTouch[player.UserId], lastFlush[player.UserId] = nil, nil
end

function GuildService.Init(profileGetter, changedCallback)
	getProfile, onChanged = profileGetter, changedCallback
	if not IS_STUDIO then
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(STORE_PREFIX .. "Guilds")
		end)
		store = if ok then result else nil
	end
	task.spawn(function()
		while true do
			task.wait(30)
			for _, player in ipairs(Players:GetPlayers()) do
				local profile = getProfile(player)
				if profile and profile.Permanent.Guild then
					local ok, err = pcall(GuildService.Flush, player, profile, false)
					if not ok then
						warn("[GuildService] send failed: " .. tostring(err)) -- one error must not stop this loop for everyone
					end
				end
			end
			local ok, err = pcall(flushDirectory)
			if not ok then
				warn("[GuildService] guild list: " .. tostring(err))
			end
		end
	end)
	game:BindToClose(function()
		for _, player in ipairs(Players:GetPlayers()) do
			local profile = getProfile(player)
			if profile and profile.Permanent.Guild then
				GuildService.Flush(player, profile, true)
			end
		end
		flushDirectory()
	end)
end

return GuildService
