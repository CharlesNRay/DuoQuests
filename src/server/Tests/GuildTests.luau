--[[
	GuildTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > GuildTests

	Pure guild logic: members, succession, missions, upgrades, raid.   require(...GuildTests)()
]]

return function(modulesOverride)
	local m = modulesOverride
	if m == nil then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = { Guilds = require(Shared.Guilds) }
	end
	local Guilds = m.Guilds
	local Config = Guilds.Config
	local passed, failed = 0, 0
	local function check(name, condition)
		if condition then
			passed += 1
		else
			failed += 1
			(warn or print)("  FAIL  " .. name)
		end
	end
	print("GuildTests")

	local DAY = 86400
	local t0 = 1000 * DAY + 3600
	local function info(name, level, frontier) return { Name = name, Level = level or 20, Frontier = frontier or 10 } end
	local g = Guilds.New("g1", "Cool Guild", "COOL", 1, info("Leader"), t0)
	check("leader is a member", Guilds.Rank(g, 1) == "Leader")
	check("names validated", Guilds.CleanName("  Hi  ") == nil and Guilds.CleanName("Nice Name") == "Nice Name" and Guilds.CleanName("bad!name") == nil)
	check("tags validated", Guilds.CleanTag("ab") == "AB" and Guilds.CleanTag("abcde") == nil and Guilds.CleanTag("a_b") == nil)

	for i = 2, 6 do
		check("join " .. i, Guilds.Join(g, i, info("P" .. i), t0))
	end
	check("six members", Guilds.Count(g) == 6)
	check("already member", select(2, Guilds.Join(g, 2, info("P2"), t0)) == "AlreadyMember")
	g.Open = false
	local ok, why = Guilds.Join(g, 50, info("Req", 5), t0)
	check("closed guild takes a request", ok and why == "Requested" and g.Requests["50"] ~= nil)
	check("member cannot approve", select(2, Guilds.Approve(g, 2, 50, true, t0)) == "NotAllowed")
	check("leader approves", Guilds.Approve(g, 1, 50, true, t0) and Guilds.Rank(g, 50) == "Member")
	-- auto-accept only those who meet the requirements; anyone else asks (owner 2026-12-01)
	g.Open, g.MinLevel = true, 30
	check("below the level asks instead of joining", select(2, Guilds.Join(g, 60, info("Low", 5), t0)) == "Requested" and g.Members["60"] == nil)
	g.MinIP = 500
	local strong = info("Strong", 40)
	strong.IP = 900
	local weak = info("Weak", 40)
	weak.IP = 100
	check("meets level and IP: joins at once", select(2, Guilds.Join(g, 61, strong, t0)) == "Joined")
	check("under the IP floor asks", select(2, Guilds.Join(g, 62, weak, t0)) == "Requested")
	g.Members["61"], g.Requests["60"], g.Requests["62"] = nil, nil, nil
	g.Open, g.MinLevel, g.MinIP = false, 1, 0

	-- ranks, kick, leave
	check("only leader promotes", not Guilds.SetRank(g, 2, 3, "Officer") and Guilds.SetRank(g, 1, 2, "Officer") and Guilds.SetRank(g, 1, 3, "Officer"))
	check("officer kicks member", Guilds.Kick(g, 2, 50, t0) and g.Members["50"] == nil)
	check("officer cannot kick officer", select(2, Guilds.Kick(g, 2, 3, t0)) == "NotAllowed")
	-- a leader leaving hands over: their pick, or the most progressed active member (no disband, owner 2026-12-01)
	local h = Guilds.New("gh", "Handover", "HO", 1, info("Boss", 50, 40), t0)
	Guilds.AddMember(h, 2, info("Low", 10, 5), t0)
	Guilds.AddMember(h, 3, info("Pro", 60, 90), t0)
	Guilds.AddMember(h, 4, info("Mid", 30, 20), t0)
	local okL, heir = Guilds.Leave(h, 1, t0)
	check("leader leaving picks the most progressed member", okL and heir == 3 and h.Leader == 3 and Guilds.Rank(h, 3) == "Leader" and h.LeaderNews.UserId == 3)
	local _, heir2 = Guilds.Leave(h, 3, t0, 2)
	check("or the one they choose", heir2 == 2 and h.Leader == 2)
	Guilds.Leave(h, 2, t0)
	Guilds.Leave(h, 4, t0)
	check("the last one out leaves it empty, not deleted yet", Guilds.Count(h) == 0 and not Guilds.Expired(h, t0 + 3600))
	check("an empty guild expires after a day", Guilds.Expired(h, t0 + DAY + 1))
	Guilds.Join(h, 9, info("New", 20, 10), t0 + 600)
	check("whoever joins an empty guild leads it", h.Leader == 9 and Guilds.Rank(h, 9) == "Leader" and h.EmptySince == nil)

	-- capacity
	local small = Guilds.New("g2", "Small", "SM", 1, info("L"), t0)
	for i = 2, Config.BaseMembers do
		Guilds.AddMember(small, i, info("x"), t0)
	end
	check("full at base capacity", select(2, Guilds.AddMember(small, 999, info("x"), t0)) == "Full")
	small.Points = 1000
	check("roster upgrade", Guilds.Buy(small, 1, "Roster") and Guilds.Capacity(small) == Config.BaseMembers + 5)

	-- upgrades: only the leader
	g.Points = 100
	check("officer cannot buy", select(2, Guilds.Buy(g, 2, "Attack")) == "NotAllowed")
	local cost = Guilds.UpgradeCost("Attack", 0)
	check("leader buys", Guilds.Buy(g, 1, "Attack") and g.Points == 100 - cost and g.Upgrades.Attack == 1)
	g.Points = 0
	check("not enough points", select(2, Guilds.Buy(g, 1, "Attack")) == "NotEnoughPoints")
	g.Points = 10 ^ 9
	for _ = 1, 40 do
		Guilds.Buy(g, 1, "Attack")
	end
	check("max level", g.Upgrades.Attack == Config.Upgrades.Attack.Max and select(2, Guilds.Buy(g, 1, "Attack")) == "MaxLevel")
	g.Upgrades.XPGain, g.Upgrades.CritChance = 5, 3
	local buffs = Guilds.Buffs(g)
	local atk
	for _, mod in ipairs(buffs.Mods) do
		if mod.Stat == "Attack" then atk = mod end
	end
	check("buffs", atk and math.abs(atk.Value - 0.2) < 1e-9 and atk.Mode == "Mul" and math.abs(buffs.XPGain - 0.05) < 1e-9 and buffs.GoldGain == 0)
	g.Points = 0

	-- missions: collective, claimed per member
	local now = t0 + DAY
	Guilds.Roll(g, now)
	local rows = Guilds.MissionRows(g, 2, "Daily", now)
	check("the daily missions", #rows == Config.Missions.Daily.Count)
	local row = rows[1]
	check("goal scales", row.Goal >= 3)
	local before = g.Points
	Guilds.Contribute(g, 2, row.Event, row.Goal - 1, now)
	check("not done yet", not Guilds.MissionRows(g, 2, "Daily", now)[1].Done)
	check("cannot claim early", select(2, Guilds.ClaimMission(g, 2, "Daily", 1, now)) == "NotDone")
	Guilds.Contribute(g, 3, row.Event, 5, now)
	check("done by two members", Guilds.MissionRows(g, 2, "Daily", now)[1].Done)
	check("guild earned points", g.Points > before)
	check("member claims", select(1, Guilds.ClaimMission(g, 2, "Daily", 1, now)) == true)
	check("claim once", select(2, Guilds.ClaimMission(g, 2, "Daily", 1, now)) == "AlreadyClaimed")
	check("second contributor claims", select(1, Guilds.ClaimMission(g, 3, "Daily", 1, now)) == true)
	check("non contributor cannot", select(2, Guilds.ClaimMission(g, 4, "Daily", 1, now)) == "NoShare")
	local awarded = g.Missions.Daily.Awarded[row.Id]
	Guilds.Contribute(g, 2, row.Event, 99, now)
	check("a finished mission stops at its goal and pays once", g.Missions.Daily.Progress[row.Id] == row.Goal and awarded == true and g.Missions.Daily.Awarded[row.Id] == true) -- (a weekly mission on the same event may still fill)
	-- next day resets
	Guilds.Roll(g, now + DAY)
	check("new day resets", Guilds.MissionRows(g, 2, "Daily", now + DAY)[1].Progress == 0)

	-- succession
	local s = Guilds.New("g3", "Succ", "SU", 1, info("Boss"), t0)
	for i = 2, 5 do
		Guilds.AddMember(s, i, info("M" .. i), t0)
	end
	Guilds.SetRank(s, 1, 3, "Officer")
	s.Members["2"].Gave = 500
	local later = t0 + 4 * DAY
	Guilds.Touch(s, 2, later)
	check("leader away 4 days: no change", Guilds.CheckSuccession(s, later) == nil and s.Leader == 1)
	later = t0 + 6 * DAY
	-- officer 3 is inactive, member 2 (most given) was seen, so 3 is skipped
	Guilds.Touch(s, 2, later)
	Guilds.Touch(s, 5, later)
	check("inactive officer skipped", Guilds.CheckSuccession(s, later) == 2 and s.Leader == 2)
	check("old leader demoted", Guilds.Rank(s, 1) == "Member" and Guilds.Rank(s, 2) == "Leader")
	-- nobody active: keeps the leader, checks again later
	local n = Guilds.New("g4", "Quiet", "QT", 1, info("Boss"), t0)
	Guilds.AddMember(n, 2, info("M"), t0)
	check("nobody qualifies", Guilds.CheckSuccession(n, t0 + 10 * DAY) == nil and n.Leader == 1)
	Guilds.Touch(n, 2, t0 + 10 * DAY)
	check("later check passes it on", Guilds.CheckSuccession(n, t0 + 10 * DAY) == 2)
	-- officer preferred
	local o = Guilds.New("g5", "Off", "OF", 1, info("Boss"), t0)
	Guilds.AddMember(o, 2, info("A"), t0)
	Guilds.AddMember(o, 3, info("B"), t0)
	o.Members["2"].Gave = 999
	Guilds.SetRank(o, 1, 3, "Officer")
	Guilds.Touch(o, 2, t0 + 6 * DAY)
	Guilds.Touch(o, 3, t0 + 6 * DAY)
	check("officer outranks contributor", Guilds.CheckSuccession(o, t0 + 6 * DAY) == 3)

	-- raid
	local r = Guilds.New("g6", "Raiders", "RD", 1, info("Boss", 30, 20), t0)
	for i = 2, 4 do
		Guilds.AddMember(r, i, info("R" .. i, 30, 20), t0)
	end
	local day = t0 + 2 * DAY
	for i = 1, 4 do
		Guilds.Touch(r, i, day)
	end
	Guilds.Roll(r, day)
	check("raid has health", r.Raid.Health > 0 and r.Raid.Health == r.Raid.MaxHealth)
	local per = Config.Raid.AttemptsPerDay
	check("attempts per day", Guilds.RaidAttempts(r, 1, day) == per)
	for _ = 1, per do
		check("hit", Guilds.RaidHit(r, 1, 1000, day))
	end
	check("no attempts left", select(2, Guilds.RaidHit(r, 1, 1000, day)) == "NoAttempts")
	check("attempts reset next day", Guilds.RaidAttempts(r, 1, day + DAY) == per)
	check("damage recorded", r.Raid.Dealt["1"] == 1000 * per and r.Raid.Health == r.Raid.MaxHealth - 1000 * per)
	check("outsider cannot hit", select(2, Guilds.RaidHit(r, 77, 1, day)) == "NotMember")
	check("rewards wait for the week's end", select(2, Guilds.RaidClaim(r, 1, "Current", day)) == "NotOver")
	-- tiers (owner 2026-12-01): when it falls, the next, tougher boss comes at once
	local pointsBefore, firstMax = r.Points, r.Raid.MaxHealth
	r.Raid.Health = 500
	local okHit, res = Guilds.RaidHit(r, 2, 10 ^ 9, day)
	check("felling it brings tier 2", okHit and res.Defeated and res.Damage == 500 and r.Raid.Tier == 2 and r.Raid.Cleared == 1 and r.Points == pointsBefore + Config.Raid.DefeatPoints)
	check("tier 2 is tougher and full", r.Raid.Health == r.Raid.MaxHealth and r.Raid.MaxHealth > firstMax)
	check("tier 2 can be hit", Guilds.RaidHit(r, 3, 100, day) == true)
	-- next week: new boss; last week's pays by share, more for every tier cleared
	local nextWeek = day + 7 * DAY
	Guilds.Roll(r, nextWeek)
	check("new raid next week", r.Raid.Tier == 1 and r.Prev ~= nil and r.Raid.Week == r.Prev.Week + 1)
	local okP, prevReward = Guilds.RaidClaim(r, 2, "Prev", nextWeek)
	check("previous raid claimable, with the tier bonus", okP and prevReward.Cleared == 1)
	check("claim once", select(2, Guilds.RaidClaim(r, 2, "Prev", nextWeek)) == "AlreadyClaimed")
	check("no share no reward", select(2, Guilds.RaidClaim(r, 4, "Prev", nextWeek)) == "NoShare")

	-- boss kill rewards: every member, joiners included, once per account per week and tier (owner 2026-12-13)
	local ledgerA = {}
	ledgerA.Claims = {}
	local prevWeek = r.Prev.Week
	local tiersA, previewA = Guilds.KillPreview(r, 2, ledgerA, "Prev")
	check("a kill is open to a member who never struck", previewA ~= nil and previewA.Tiers == 1 and #tiersA == 1 and select(2, Guilds.KillPreview(r, 4, {Claims = {}}, "Prev")) ~= nil)
	check("an outsider gets nothing", select(2, Guilds.KillPreview(r, 77, {Claims = {}}, "Prev")) == nil)
	local okK, kReward = Guilds.KillClaim(r, 2, ledgerA, "Prev", nextWeek)
	check("kill claimed", okK and kReward.Wishstones > 0 and ledgerA.Claims[Guilds.KillKey(prevWeek, 1)] == true)
	check("not twice", select(2, Guilds.KillClaim(r, 2, ledgerA, "Prev", nextWeek)) == "NothingNew")
	-- the same account in ANOTHER guild that cleared the same week finds nothing new
	local other = Guilds.New("g2", "Other Guild", "OTHR", 9, info("Boss9"), t0)
	for i = 10, 14 do Guilds.Join(other, i, info("P" .. i), t0) end
	Guilds.Join(other, 2, info("P2"), day)
	other.Prev = { Week = prevWeek, Cleared = 1, Dealt = {}, Claimed = {} }
	check("hopping guilds pays nothing more", select(2, Guilds.KillClaim(other, 2, ledgerA, "Prev", nextWeek)) == "NothingNew")
	-- a joiner of the better guild can still claim the tiers their account has not been paid for
	other.Prev.Cleared = 3
	local okJ, jReward = Guilds.KillClaim(other, 2, ledgerA, "Prev", nextWeek)
	check("only the unpaid tiers", okJ and jReward.Tiers == 2)
	check("old weeks leave the ledger", (function()
		ledgerA.Claims["W1T1"] = true
		Guilds.PruneLedger(ledgerA, prevWeek)
		return ledgerA.Claims["W1T1"] == nil and ledgerA.Claims[Guilds.KillKey(prevWeek, 1)] == true
	end)())

	-- all daily missions done: a bonus (marks) for each member who helped, once
	do
		local dg = Guilds.New("g3", "Daily Guild", "DLY", 1, info("D1"), t0)
		for i = 2, 5 do Guilds.Join(dg, i, info("D" .. i), t0) end
		local dnow = t0 + 3 * DAY
		Guilds.Roll(dg, dnow)
		check("no bonus before the missions are done", select(2, Guilds.ClaimMissionBonus(dg, 1, "Daily", dnow)) == "NotDone")
		for _, q in ipairs(Guilds.Today(dg, dnow)) do
			Guilds.Contribute(dg, 1, q.Event, 10 ^ 7, dnow)
		end
		local okB, rewardB = Guilds.ClaimMissionBonus(dg, 1, "Daily", dnow)
		check("all daily missions done pays marks", okB and rewardB.Marks >= 1)
		check("bonus once", select(2, Guilds.ClaimMissionBonus(dg, 1, "Daily", dnow)) == "AlreadyClaimed")
		check("no help no bonus", select(2, Guilds.ClaimMissionBonus(dg, 2, "Daily", dnow)) == "NoShare")
		check("weekly has no bonus reward", select(2, Guilds.ClaimMissionBonus(dg, 1, "Weekly", dnow)) == "BadMission")
	end

	-- view
	local view = Guilds.View(g, 1, now)
	check("view", view.Name == "Cool Guild" and #view.Members >= 6 and #view.Upgrades == #Config.UpgradeOrder and view.Raid.Attempts == Config.Raid.AttemptsPerDay and view.Raid.Tier == 1)
	check("summary", Guilds.Summary(g, now).Count == Guilds.Count(g))

	-- every raid boss can be fought
	if m.Bosses and m.ProfileTemplate and m.Enemies then
		for _, boss in ipairs(Config.Raid.Bosses) do
			local def = m.Enemies[boss.DefId]
			check(boss.Id .. " has a definition", def ~= nil and def.EventOnly == true)
			local prof = m.ProfileTemplate.New()
			local dmg, secs = m.Bosses.Challenge({ { Id = "1", Name = "A", Profile = prof } }, boss, 5, 7)
			check(boss.Id .. " fight runs", dmg > 0 and secs > 0)
		end
	end
	-- guild buffs reach the combat mod list and the clear rewards
	if m.Pets and m.ProfileTemplate then
		local prof = m.ProfileTemplate.New()
		local before = #m.Pets.Collection(prof).Mods
		prof.Permanent.GuildBuffs = Guilds.Buffs(g)
		check("guild mods join the pet collection mods", #m.Pets.Collection(prof).Mods == before + #prof.Permanent.GuildBuffs.Mods)
	end
	if m.Quests and m.ProfileTemplate then
		local prof = m.ProfileTemplate.New()
		m.Quests.Record(prof, "Clear", 1, t0)
		check("no guild: nothing queued", prof.Permanent.GuildPending == nil or next(prof.Permanent.GuildPending) == nil)
		prof.Permanent.Guild = { Id = "g1" }
		m.Quests.Record(prof, "Clear", 2, t0)
		check("guild: contributions queued", prof.Permanent.GuildPending.Clear == 2)
	end

	if m.GuildWish and m.ProfileTemplate then
		local GW = m.GuildWish
		local prof = m.ProfileTemplate.New()
		check("needs a guild", select(2, GW.Wish(prof, 1)) == "NotInGuild")
		prof.Permanent.Guild = { Id = "g1" }
		check("needs marks", select(2, GW.Wish(prof, 1)) == "NotEnoughMarks")
		check("bad count", select(2, GW.Wish(prof, 3)) == "BadArgs")
		prof.Permanent.GuildMarks = 10 ^ 6
		local seen, rarities = {}, {}
		for i = 1, 40 do
			local ok, data = GW.Wish(prof, 10)
			for _, row in ipairs(data.Results) do
				seen[row.Id] = true
				rarities[row.Rarity] = (rarities[row.Rarity] or 0) + 1
				check("guild pet only", m.PetConfig.Defs[row.Id].Guild == true and m.PetConfig.Defs[row.Id].Wish ~= true)
			end
		end
		check("spends marks", prof.Permanent.GuildMarks == 10 ^ 6 - 40 * 10 * Guilds.Config.Wish.Cost)
		local count = 0
		for _ in pairs(seen) do count += 1 end
		check("whole pool reachable", count == #GW.Info(prof).Pool)
		check("all rarities appear", rarities.Rare and rarities.Epic and rarities.Legendary)
		check("owned after wishing", prof.Permanent.Pets[GW.Info(prof).Pool[1].Id] == true)
		-- pity: a rigged all-Rare roll still gives Epic+ by the pity count
		local p2 = m.ProfileTemplate.New()
		p2.Permanent.Guild, p2.Permanent.GuildMarks = { Id = "g" }, 10 ^ 6
		local best = 0
		local calls = 0
		local rig = function() calls += 1 return 0.99 end
		for i = 1, Guilds.Config.Wish.PityEpic do
			local _, d = GW.Wish(p2, 1, rig)
			local rank = ({ Rare = 2, Epic = 3, Legendary = 4 })[d.Results[1].Rarity]
			best = math.max(best, rank)
		end
		check("epic pity", best >= 3)
	end

	-- guild chat (2026-11-22)
	local cg = Guilds.New("gc", "Chatty", "CHAT", 1, info("Talker"), t0)
	check("A member can post to guild chat", Guilds.Chat(cg, 1, "hello guild", t0) == true and #cg.Chat == 1 and cg.Chat[1].Name == "Talker")
	check("A stranger cannot post", select(2, Guilds.Chat(cg, 999, "hi", t0)) == "NotInGuild")
	check("An empty message is refused", select(2, Guilds.Chat(cg, 1, "   ", t0)) == "Empty")
	for i = 1, 40 do Guilds.Chat(cg, 1, "msg " .. i, t0 + i) end
	check("Chat keeps only the newest messages", #cg.Chat == Config.ChatKeep and cg.Chat[#cg.Chat].Text == "msg 40")
	Guilds.Chat(cg, 1, string.rep("x", 500), t0 + 50)
	check("A long message is cut to ChatMax", #cg.Chat[#cg.Chat].Text == Config.ChatMax)
	check("The guild view carries the chat", #Guilds.View(cg, 1, t0 + 60).Chat == Config.ChatKeep)

	print(("GuildTests done: %d passed, %d failed"):format(passed, failed))
	return passed, failed
end
