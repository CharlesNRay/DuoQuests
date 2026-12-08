--[[
	PartyServiceTests (ModuleScript): the real Services/PartyService, headless, with a small scheduler: every DataStore call
	takes time, so players can join and leave while others are still waiting, as on a live server.

	Headless only: tools/sim/sync.py builds PartyServiceSim.luau (PartyService as a factory taking game/task/warn/os/print);
	run from tools/sim/runners/extra.luau as require("./PartyServiceTests")(m) with m.PartyServiceSim set.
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
	print("Running PartyServiceTests...")
	local Characters, Template = m.Characters, m.ProfileTemplate

	-- the scheduler: task.wait parks a thread until its time comes
	local now = 1800000000
	local parked = {}
	local errors = {}
	local order = 0
	local function resume(thread, ...)
		local ok, err = coroutine.resume(thread, ...)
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
		resume(coroutine.create(fn), ...)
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
	local fakeOs = setmetatable({ time = function() return math.floor(now) end }, { __index = os })

	-- one DataStore shared by every fake server; each call takes 0.2 s
	local copy = m.TableUtil.DeepCopy
	local stored = {}
	local function newStore()
		local store = {}
		function store:GetAsync(key)
			fakeTask.wait(0.2)
			return if stored[key] ~= nil then copy(stored[key]) else nil
		end
		function store:UpdateAsync(key, transform)
			fakeTask.wait(0.1)
			local result = transform(if stored[key] ~= nil then copy(stored[key]) else nil)
			if result ~= nil then
				stored[key] = copy(result)
			end
			fakeTask.wait(0.1)
			return if result ~= nil then copy(result) else nil
		end
		function store:RemoveAsync(key)
			fakeTask.wait(0.1)
			stored[key] = nil
		end
		return store
	end

	local nextId = 0
	local function newServer(jobId)
		local closers = {}
		local services = {
			DataStoreService = { GetDataStore = newStore },
			HttpService = { GenerateGUID = function() nextId += 1 return "party" .. nextId end },
			Players = { GetPlayers = function() return {} end, GetPlayerByUserId = function() return nil end },
			ReplicatedStorage = { WaitForChild = function() return {} end },
			RunService = { IsStudio = function() return false end },
			TeleportService = { TeleportToPlaceInstance = function() end },
			MemoryStoreService = {}, -- every call fails: the party board is not part of this
		}
		local fakeGame = { JobId = jobId, PlaceId = 1 }
		function fakeGame:GetService(name)
			return services[name]
		end
		function fakeGame:BindToClose(fn)
			table.insert(closers, fn)
		end
		local service = m.PartyServiceSim(fakeGame, fakeTask, function() end, fakeOs, function() end)
		fakeTask.spawn(service.Init)
		return { Service = service, Shutdown = function()
			for _, fn in ipairs(closers) do
				fakeTask.spawn(fn)
			end
		end }
	end

	local function newPlayer(userId)
		local profile = Template.New()
		Characters.Create(profile, "Warrior")
		Characters.Select(profile, 1)
		Characters.Enter(profile)
		return { UserId = userId, Name = "P" .. userId, Parent = {} }, profile
	end
	local function ready(server, player, profile)
		fakeTask.spawn(server.Service.OnPlayerReady, player, profile)
	end
	local function leave(server, player)
		fakeTask.spawn(function()
			server.Service.OnPlayerLeaving(player)
		end)
		player.Parent = nil
	end
	local function back(player)
		return { UserId = player.UserId, Name = player.Name, Parent = {} }
	end

	-- two friends in one party
	local A = newServer("server-A")
	local p1, prof1 = newPlayer(11)
	local p2, prof2 = newPlayer(12)
	ready(A, p1, prof1)
	ready(A, p2, prof2)
	run(2)
	local code, joined
	fakeTask.spawn(function()
		_, code = A.Service.CreateCode(p1)
		joined = A.Service.JoinByCode(p2, code)
	end)
	run(3)
	local partyId = prof1.Permanent.PartyId
	local KEY = "Party_" .. tostring(partyId)
	check("Two players share a party by code", joined == true and prof2.Permanent.PartyId == partyId and A.Service.OnlineCount(p1) == 2)
	prof2.Season.Level = 7
	leave(A, p2)
	run(2)
	check("A leaver's ghost is saved as they left", stored[KEY].Snapshots["12"].Level == 7 and A.Service.OnlineCount(p1) == 1)
	leave(A, p1)
	run(2)
	check("The last one out releases the party", stored[KEY].Host == nil)

	-- both press Play at the same moment
	p1, p2 = back(p1), back(p2)
	ready(A, p1, prof1)
	ready(A, p2, prof2)
	run(3)
	check("Two members joining at the same moment are in the same running party", A.Service.OnlineCount(p1) == 2 and A.Service.OnlineCount(p2) == 2)

	-- a teammate joins between two saves: progress since the last save stays
	leave(A, p2)
	run(40)
	A.Service.DevSetFrontier(p1, 55)
	p2 = back(p2)
	ready(A, p2, prof2)
	run(1.5)
	local st = A.Service.GetState(p1)
	check("A teammate joining does not undo the party's latest stages", st ~= nil and stored[KEY].Frontier >= 55)
	check("...and is caught up to them", prof2.Season.HighestStage >= 55)

	-- the last member leaves while a teammate is arriving
	leave(A, p1)
	run(2)
	p1 = back(p1)
	leave(A, p2)
	run(0.05)
	ready(A, p1, prof1)
	run(3)
	check("Arriving while the last member leaves: the party runs for the one who came", A.Service.OnlineCount(p1) == 1 and stored[KEY].Host ~= nil)

	-- leaving while the party is still loading
	leave(A, p1)
	run(2)
	p1 = back(p1)
	ready(A, p1, prof1)
	run(0.25)
	leave(A, p1)
	run(5)
	check("Leaving while the party loads: nobody stays online in it", A.Service.OnlineCount(p1) == 0 and stored[KEY].Host == nil)

	-- shutdown
	p1, p2 = back(p1), back(p2)
	ready(A, p1, prof1)
	ready(A, p2, prof2)
	run(3)
	prof1.Season.Level = 60
	A.Shutdown()
	run(3)
	check("A server shutdown saves every ghost and releases the party", stored[KEY].Host == nil and stored[KEY].Snapshots["11"].Level == 60)
	local B = newServer("server-B")
	p1 = back(p1)
	ready(B, p1, prof1)
	run(2)
	check("...so another server can run it at once", B.Service.OnlineCount(p1) == 1 and stored[KEY].Host.JobId == "server-B")
	for _, e in ipairs(errors) do
		print("    " .. e)
	end
	check("Nothing errored", #errors == 0)

	print(("PartyServiceTests done: %d passed, %d failed"):format(passed, failed))
end
