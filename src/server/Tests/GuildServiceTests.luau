--[[
	GuildServiceTests (ModuleScript): the real Services/GuildService and Services/SeasonResultsService, headless, on a fake
	DataStore whose calls take time and can be made to fail, as on a live server.

	Headless only: tools/sim/sync.py builds GuildServiceSim.luau and SeasonResultsServiceSim.luau (the services as factories);
	run from tools/sim/runners/extra.luau as require("./GuildServiceTests")(m).
]]
return function(m)
	local warnFn = warn or print
	local passed, failed = 0, 0
	local function check(name, condition)
		if condition then
			passed += 1
			print("  PASS  " .. name)
		else
			failed += 1
			warnFn("  FAIL  " .. name)
		end
	end
	print("Running GuildServiceTests...")
	local Characters, Template, Guilds = m.Characters, m.ProfileTemplate, m.Guilds
	local copy = m.TableUtil.DeepCopy

	-- the scheduler: task.wait parks a thread until its time comes
	local now = 1800000000
	local parked, errors, order = {}, {}, 0
	local function resume(thread)
		local ok, err = coroutine.resume(thread)
		if not ok then
			table.insert(errors, tostring(err))
		end
	end
	local fakeTask = {}
	function fakeTask.wait(s)
		order += 1
		table.insert(parked, { At = now + math.max(s or 0, 0.02), Order = order, Thread = coroutine.running() })
		coroutine.yield()
		return s
	end
	function fakeTask.spawn(fn, ...)
		local args = table.pack(...)
		resume(coroutine.create(function()
			fn(table.unpack(args, 1, args.n))
		end))
	end
	local function run(seconds)
		local stop = now + seconds
		while true do
			local best
			for i, p in ipairs(parked) do
				if best == nil or p.At < parked[best].At or (p.At == parked[best].At and p.Order < parked[best].Order) then
					best = i
				end
			end
			if best == nil or parked[best].At > stop then
				break
			end
			local p = table.remove(parked, best)
			now = math.max(now, p.At)
			resume(p.Thread)
		end
		now = stop
	end
	local fakeOs = setmetatable({ time = function() return math.floor(now) end, clock = function() return now end }, { __index = os })

	-- DataStores: every call takes 0.2 s; fail(kind, key) -> true makes a call fail
	local stores = {}
	local fail = function() return false end
	local function newStore(name)
		stores[name] = stores[name] or {}
		local data = stores[name]
		local store = {}
		function store:GetAsync(key)
			fakeTask.wait(0.2)
			if fail("Get", key) then error("502: API Services rejected request") end
			return if data[key] ~= nil then copy(data[key]) else nil
		end
		function store:UpdateAsync(key, transform)
			fakeTask.wait(0.1)
			if fail("Update", key) then error("502: API Services rejected request") end
			local result = transform(if data[key] ~= nil then copy(data[key]) else nil)
			if result ~= nil then
				data[key] = copy(result)
			end
			fakeTask.wait(0.1)
			return if result ~= nil then copy(result) else nil
		end
		function store:RemoveAsync(key)
			fakeTask.wait(0.1)
			data[key] = nil
		end
		function store:GetSortedAsync(_, limit)
			fakeTask.wait(0.1)
			local page = {}
			for key, value in pairs(data) do
				table.insert(page, { key = key, value = value })
			end
			table.sort(page, function(a, b) return a.value > b.value end)
			return { GetCurrentPage = function() return page end }
		end
		return store
	end

	local profiles, online, nextId = {}, {}, 0
	local services = {
		DataStoreService = {
			GetDataStore = function(_, name) return newStore(name) end,
			GetOrderedDataStore = function(_, name) -- userdata, as in Roblox (the service takes a plain table for a memory board)
				local proxy = newproxy(true)
				getmetatable(proxy).__index = newStore(name)
				return proxy
			end,
			GetRequestBudgetForRequestType = function() return 100 end,
		},
		HttpService = { GenerateGUID = function() nextId += 1 return ("guild%05d"):format(nextId) end },
		Players = {
			GetPlayers = function() return table.clone(online) end,
			GetPlayerByUserId = function(_, id)
				for _, p in ipairs(online) do
					if p.UserId == id then return p end
				end
				return nil
			end,
		},
		ReplicatedStorage = { WaitForChild = function() return {} end },
		RunService = { IsStudio = function() return false end },
		TextService = { FilterStringAsync = function(_, text)
			if utf8.len(text) == nil then error("invalid UTF-8") end
			return { GetNonChatStringForBroadcastAsync = function() return text end }
		end },
		TextChatService = { CanUserChatAsync = function() return true end },
	}
	local fakeGame = {}
	function fakeGame:GetService(name) return services[name] end
	function fakeGame:BindToClose() end
	local function getProfile(player) return profiles[player] end

	local function newPlayer(userId)
		local profile = Template.New()
		Characters.Create(profile, "Warrior")
		Characters.Select(profile, 1)
		Characters.Enter(profile)
		profile.Season.Level = 20
		profile.Season.Currencies.Gold = 1000000
		local player = { UserId = userId, Name = "P" .. userId, Parent = {} }
		profiles[player] = profile
		table.insert(online, player)
		return player, profile
	end
	-- runs a call to its end and returns what it returned
	local function call(fn, ...)
		local out
		local args = table.pack(...)
		fakeTask.spawn(function()
			out = table.pack(fn(table.unpack(args, 1, args.n)))
		end)
		for _ = 1, 100 do
			if out then break end
			run(0.5)
		end
		if not out then return nil, "never returned" end
		return table.unpack(out, 1, out.n)
	end

	local G = m.GuildServiceSim(fakeGame, fakeTask, function() end, fakeOs)
	G.Init(getProfile, function() end)
	local data = stores[m.DataStoresConfig.Prefix .. "Guilds"]
	local p1, prof1 = newPlayer(1)
	local p2, prof2 = newPlayer(2)
	local p3, prof3 = newPlayer(3)
	local p4, prof4 = newPlayer(4)
	check("a guild is founded", (call(G.Create, p1, prof1, "Night Owls", "OWL", false)) == true and prof1.Permanent.Guild ~= nil)
	check("another guild is founded", (call(G.Create, p2, prof2, "Day Larks", "LARK", false)) == true)
	local owls, larks = prof1.Permanent.Guild.Id, prof2.Permanent.Guild.Id

	-- a read that fails must not throw a member out
	run(60)
	prof1.Permanent.GuildPending = { Clear = 5 }
	fail = function(kind) return kind == "Get" end
	call(G.State, p1, prof1)
	fail = function() return false end
	check("a failed read keeps you in your guild", prof1.Permanent.Guild ~= nil and prof1.Permanent.Guild.Id == owls)
	check("a failed read keeps what you still have to give", prof1.Permanent.GuildPending ~= nil and prof1.Permanent.GuildPending.Clear == 5)
	prof1.Permanent.Guild = { Id = owls, Name = "Night Owls", Tag = "OWL" }

	-- two sends at the same moment count once
	prof1.Permanent.GuildPending = { Fight = 5 }
	local function fights()
		local member = data["G_" .. owls].Members["1"]
		return member.Gave
	end
	local before = fights()
	fakeTask.spawn(G.Flush, p1, prof1, true)
	fakeTask.spawn(G.Flush, p1, prof1, true)
	run(5)
	check("two sends at once count your fights once", fights() - before == 5)
	prof1.Permanent.GuildPending = { Fight = 5 }
	before = fights()
	fail = function(kind) return kind == "Update" end
	call(G.Flush, p1, prof1, true)
	fail = function() return false end
	check("a failed send keeps the fights for the next one", (prof1.Permanent.GuildPending or {}).Fight == 5 and fights() == before)

	-- one player asks two guilds, both accept
	check("asks the first guild", (call(G.Join, p3, prof3, owls)) == true)
	check("asks the second guild", (call(G.Join, p3, prof3, larks)) == true)
	check("the first guild accepts", (call(G.Approve, p1, prof1, 3, true)) == true)
	local okSecond, why = call(G.Approve, p2, prof2, 3, true)
	check("the second guild cannot take them too", okSecond == false and why == "TheyHaveGuild" and data["G_" .. larks].Members["3"] == nil)
	check("their request there is gone", data["G_" .. larks].Requests["3"] == nil)
	data["G_" .. larks].Open = true
	run(20)
	check("accepted but not told yet: cannot join another guild", (call(G.Join, p3, prof3, larks)) == false and data["G_" .. larks].Members["3"] == nil)
	call(G.State, p3, prof3)
	check("the accepted player is in the first guild", prof3.Permanent.Guild ~= nil and prof3.Permanent.Guild.Id == owls)

	-- removed while online: the buffs end
	data["G_" .. owls].Members["3"] = nil -- (kicked from another server)
	prof3.Permanent.GuildPending = { Fight = 1 }
	call(G.Flush, p3, prof3, true)
	check("a removed member loses the guild at the next send", prof3.Permanent.Guild == nil and prof3.Permanent.GuildBuffs == nil)
	check("a player dropped from a guild can be invited again", (call(G.Invite, p2, prof2, 3)) == true)

	-- a full guild does not use up the invite
	data["G_" .. larks].Members = { ["2"] = data["G_" .. larks].Members["2"] }
	for i = 101, 98 + Guilds.Config.BaseMembers do
		data["G_" .. larks].Members[tostring(i)] = { Name = "x", Rank = "Member", Joined = now, LastSeen = now, Level = 1, Frontier = 1, Gave = 0 }
	end
	run(20)
	data["G_" .. larks].Members["500"] = { Name = "x", Rank = "Member", Joined = now, LastSeen = now, Level = 1, Frontier = 1, Gave = 0 }
	local okFull, whyFull = call(G.AnswerInvite, p3, prof3, larks, true)
	check("a full guild says so", okFull == false and whyFull == "Full")
	data["G_" .. larks].Members["500"] = nil
	check("the invite still works once there is room", (call(G.AnswerInvite, p3, prof3, larks, true)) == true and prof3.Permanent.Guild ~= nil)

	-- founding a guild while the store refuses the document
	local gold = prof4.Season.Currencies.Gold
	fail = function(kind, key) return kind == "Update" and key:sub(1, 2) == "G_" end
	local okMade = call(G.Create, p4, prof4, "Lost Ones", "LOST", true)
	fail = function() return false end
	check("a guild that could not be saved costs nothing", okMade == false and prof4.Season.Currencies.Gold == gold)
	check("and its name is free again", (call(G.Create, p4, prof4, "Lost Ones", "LOST", true)) == true)

	-- the guild list
	run(90)
	check("the list shows the guilds", data.Directory ~= nil and data.Directory.List[owls] ~= nil and data.Directory.List[larks] ~= nil)
	prof1.Permanent.GuildPending = { Fight = 1 }
	call(G.Flush, p1, prof1, true)
	fail = function(kind, key) return kind == "Get" and key == "G_" .. owls end
	run(40)
	fail = function() return false end
	check("a failed read does not take a guild off the list", data.Directory.List[owls] ~= nil)

	-- a deleted guild cannot be joined from an old list
	local lost = prof4.Permanent.Guild.Id
	call(G.Leave, p4, prof4)
	data["G_" .. lost].Disbanded = true
	local okGone, whyGone = call(G.Join, p4, prof4, lost)
	check("a deleted guild cannot be joined", okGone == false and whyGone == "NoGuild")

	-- chat: a long message is never cut inside a character (the whole guild document would fail to save)
	run(10)
	local okChat = call(G.Chat, p1, prof1, "a" .. string.rep("é", 100))
	local chat = data["G_" .. owls].Chat
	check("a long message with accents is sent", okChat == true and chat ~= nil and utf8.len(chat[#chat].Text) ~= nil)

	-- the raid boss you fight is the one on the screen
	local doc = data["G_" .. owls]
	Guilds.Roll(doc, math.floor(now))
	doc.Raid.Tier = 2
	run(20)
	local fought
	call(G.RaidChallenge, p1, prof1, {}, function(_, name) fought = name end)
	check("raid tier 2 fights the tier 2 boss", fought ~= nil and fought == Guilds.RaidTierBoss({ Week = doc.Raid.Week, Tier = 2 }).Name)

	------------------------------------------------------------ season results
	local SeasonClock = m.SeasonClock
	local realEnded = SeasonClock.Ended
	SeasonClock.Ended = function(id) return id == 1 end
	local prefix = m.DataStoresConfig.Prefix
	newStore(prefix .. "SeasonHist_S1")
	stores[prefix .. "SeasonHist_S1"].h = { ["40"] = 9, ["80"] = 1 }
	newStore(prefix .. "Leaderboard_S1_Points")
	stores[prefix .. "Leaderboard_S1_Points"]["1"] = 80
	local function newResults()
		return m.SeasonResultsServiceSim(fakeGame, fakeTask, function() end, fakeOs, { GetProfile = getProfile })
	end
	now = math.max(now, SeasonClock.Def(1).EndsAt + 1000)
	local R = newResults()
	fail = function(kind, key) return kind == "Get" and key == "h" end
	local early = call(R.Results, 1)
	fail = function() return false end
	check("results are not fixed while the player counts cannot be read", early == nil and stores[prefix .. "SeasonResults"].S1 == nil)
	fail = function(kind, key) return kind == "Update" and key == "S1" end
	check("results that could not be saved are not used", call(R.Results, 1) == nil)
	fail = function() return false end
	local final = call(R.Results, 1)
	check("the results are fixed once everything could be read", final ~= nil and final.Total == 10 and stores[prefix .. "SeasonResults"].S1 ~= nil)
	-- another server that was slower takes over what is stored
	stores[prefix .. "SeasonResults"].S1 = nil
	local R2, R3, second, third = newResults(), newResults(), nil, nil
	fakeTask.spawn(function() second = R2.Results(1) end)
	run(0.25)
	stores[prefix .. "SeasonHist_S1"].h["40"] = 19
	fakeTask.spawn(function() third = R3.Results(1) end)
	run(20)
	check("two servers use the same final results", second ~= nil and third ~= nil and second.Total == third.Total)
	fail = function(kind, key) return kind == "Get" and key == "1" end
	local info = call(R.InfoFor, 1, 1, final, prof1)
	fail = function() return false end
	check("a score that cannot be read is not a zero", info == nil)
	check("the score is read", call(R.InfoFor, 1, 1, final, prof1).Score == 80)
	SeasonClock.Ended = realEnded

	check("no errors in the background", #errors == 0)
	for _, e in ipairs(errors) do
		print("  error: " .. e)
	end
	print(("GuildServiceTests done: %d passed, %d failed"):format(passed, failed))
	return failed == 0
end
