--[[
	DungeonRun (ModuleScript): party dungeon runs, the roguelite loop (docs/DUNGEON_RUNS.md, owner 2026-12-28).
	Pure: the server service (Services/DungeonRunService) holds one run per party and calls these; tests run headless.

	  DungeonRun.New(dungeonId, players, seed)  -> run | nil, err
	      players = { { Key = "123", Paid = true|false } } (Paid = spent a dungeon key: gets loot; helpers get none)
	  DungeonRun.FloorSetup(run)                 -> enemies, maxSeconds, stage   (the floor about to be fought)
	  DungeonRun.Mods(run, key)                  -> the player's boon mods (StageRunner member.RunMods)
	  DungeonRun.Fight(run, members, seed, record, ultimate) -> outcome   (members: StageRunner members; .RunKey picks boons)
	  DungeonRun.AfterFloor(run, won)            -> run.State: "Choose" | "Cleared" | "Lost"
	  DungeonRun.Choose(run, key, index)         -> true | false, err    (one card of the player's offer)
	  DungeonRun.AllChosen(run)                  -> bool
	  DungeonRun.AutoChoose(run)                 -> takes the first card for everyone who has not chosen (timeout)
	  DungeonRun.NextFloor(run)                  -> run.State "Fight", Floor + 1
	  DungeonRun.Payout(profile, run, key, now, leaving) -> lines (loot cards + floor chest; nothing for a helper)
	  DungeonRun.View(run, key)                  -> what the client shows (floor, boons, loot, the offer)

	Run state: { DungeonId, Floor, Floors, Won (floors won), State, Seed, Players = { [key] = { Paid, Boons = {id...},
	Loot = {id...}, Offer = { card... } | nil, Chosen } } }. A card = { Kind = "Boon"|"Loot", Id }.
]]
local Config = require(script.Parent.Config.DungeonRuns)
local Activities = require(script.Parent.Activities)
local StageRunner = require(script.Parent.StageRunner)
local Bosses = require(script.Parent.Bosses)

local DungeonRun = {}
DungeonRun.Config = Config

local BOON, LOOT = {}, {}
for _, b in ipairs(Config.Boons) do
	BOON[b.Id] = b
end
for _, l in ipairs(Config.Loot) do
	LOOT[l.Id] = l
end
DungeonRun.Boon, DungeonRun.Loot = BOON, LOOT

-- a small deterministic random stream (same seed -> same offers; no global state)
local function stream(seed)
	local state = math.floor(math.abs(seed or 1)) % 2147483647
	if state == 0 then
		state = 1
	end
	return function()
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function keyHash(key)
	local h = 0
	for i = 1, #key do
		h = (h * 31 + string.byte(key, i)) % 1000003
	end
	return h
end

function DungeonRun.New(dungeonId, players, seed)
	local dungeon = Activities.Dungeon(dungeonId)
	if not dungeon then
		return nil, "BadArgs"
	end
	if type(players) ~= "table" or #players == 0 then
		return nil, "BadArgs"
	end
	local run = { DungeonId = dungeonId, Floor = 1, Floors = Config.Floors, Won = 0, State = "Fight", Seed = seed or 1, Players = {} }
	for _, p in ipairs(players) do
		run.Players[p.Key] = { Paid = p.Paid == true, Boons = {}, Loot = {} }
	end
	return run
end

function DungeonRun.FloorSetup(run)
	return Activities.FloorEnemies(Activities.Dungeon(run.DungeonId), run.Floor, run.Floors)
end

function DungeonRun.Mods(run, key)
	local p = run.Players[key]
	local mods = {}
	for _, id in ipairs(p and p.Boons or {}) do
		for _, mod in ipairs(BOON[id] and BOON[id].Mods or {}) do
			table.insert(mods, mod)
		end
	end
	return mods
end

-- members: StageRunner members (Profile or Snapshot); a member with .RunKey gets that player's boons
function DungeonRun.Fight(run, members, seed, record, ultimate)
	local enemies, seconds, stage = DungeonRun.FloorSetup(run)
	local list = {}
	for _, m in ipairs(members) do
		local copy = table.clone(m)
		if m.RunKey and run.Players[m.RunKey] then
			copy.RunMods = DungeonRun.Mods(run, m.RunKey)
		end
		table.insert(list, copy)
	end
	return StageRunner.Run(list, stage, seed, ultimate, record, { Enemies = enemies, MaxSeconds = seconds })
end

local function offer(run, key)
	local rand = stream(run.Seed + run.Floor * 7919 + keyHash(key))
	local cards, used = {}, {}
	local boons = 0
	for i = 1, Config.Cards do
		local kind = if rand() < Config.LootChance then "Loot" else "Boon"
		if i == Config.Cards and boons == 0 then
			kind = "Boon" -- always at least one boon on offer
		end
		local pool = if kind == "Loot" then Config.Loot else Config.Boons
		local pick
		for _ = 1, 20 do
			pick = pool[math.floor(rand() * #pool) + 1]
			if not used[pick.Id] then
				break
			end
		end
		used[pick.Id] = true
		if kind == "Boon" then
			boons += 1
		end
		table.insert(cards, { Kind = kind, Id = pick.Id })
	end
	return cards
end

function DungeonRun.AfterFloor(run, won)
	if run.State ~= "Fight" then
		return run.State
	end
	if not won then
		run.State = "Lost"
		return run.State
	end
	run.Won = run.Floor
	if run.Floor >= run.Floors then
		run.State = "Cleared"
		return run.State
	end
	run.State = "Choose"
	for key, p in pairs(run.Players) do
		p.Offer = offer(run, key)
		p.Chosen = nil
	end
	return run.State
end

function DungeonRun.Choose(run, key, index)
	local p = run.Players[key]
	if run.State ~= "Choose" or not p or not p.Offer then
		return false, "NotNow"
	end
	if p.Chosen then
		return false, "Already"
	end
	local card = type(index) == "number" and p.Offer[index]
	if not card then
		return false, "BadArgs"
	end
	p.Chosen = index
	if card.Kind == "Boon" then
		table.insert(p.Boons, card.Id)
	else
		table.insert(p.Loot, card.Id)
	end
	return true, card
end

function DungeonRun.AllChosen(run)
	for _, p in pairs(run.Players) do
		if p.Offer and not p.Chosen then
			return false
		end
	end
	return true
end

function DungeonRun.AutoChoose(run)
	for key, p in pairs(run.Players) do
		if p.Offer and not p.Chosen then
			DungeonRun.Choose(run, key, 1)
		end
	end
end

function DungeonRun.NextFloor(run)
	if run.State ~= "Choose" then
		return false
	end
	for _, p in pairs(run.Players) do
		p.Offer, p.Chosen = nil, nil
	end
	run.Floor += 1
	run.State = "Fight"
	return true
end

-- pays a player once the run is over (Lost or Cleared). Helpers (no key) get nothing.
-- leaving = true: a player who leaves mid-run is paid what they earned so far (floors won + loot cards) at once.
function DungeonRun.Payout(profile, run, key, now, leaving)
	local p = run.Players[key]
	if not p or p.PaidOut or (not leaving and run.State ~= "Lost" and run.State ~= "Cleared") then
		return {}
	end
	p.PaidOut = true
	if not p.Paid then
		return { "You helped without a key: no loot." }
	end
	local dungeon = Activities.Dungeon(run.DungeonId)
	local lines = Activities.PayRun(profile, dungeon, run.Won, run.Floors, now)
	local floorGold = Activities.FloorGold(dungeon)
	for _, id in ipairs(p.Loot) do
		local card = LOOT[id]
		if card then
			local rewards = { Items = card.Items, Gear = card.Gear }
			if card.Gold then
				rewards.Gold = math.floor(floorGold * card.Gold)
			end
			for _, line in ipairs(Bosses.GrantRewards(profile, rewards, dungeon.Stage)) do
				table.insert(lines, line)
			end
			if card.Shards then
				local c = profile.Season.Currencies
				c.Shards = (c.Shards or 0) + card.Shards
				table.insert(lines, ("%d Skill Shards"):format(card.Shards))
			end
		end
	end
	return lines
end

local function cardView(card)
	local def = if card.Kind == "Boon" then BOON[card.Id] else LOOT[card.Id]
	return { Kind = card.Kind, Id = card.Id, Name = def and def.Name or card.Id, Icon = def and def.Icon or "?", Text = def and def.Text or "" }
end

function DungeonRun.View(run, key)
	local dungeon = Activities.Dungeon(run.DungeonId)
	local p = run.Players[key]
	local view = { DungeonId = run.DungeonId, Name = dungeon and dungeon.Name, Floor = run.Floor, Floors = run.Floors, Won = run.Won, State = run.State, Boons = {}, Loot = {}, Paid = p and p.Paid }
	if p then
		for _, id in ipairs(p.Boons) do
			table.insert(view.Boons, cardView({ Kind = "Boon", Id = id }))
		end
		for _, id in ipairs(p.Loot) do
			table.insert(view.Loot, cardView({ Kind = "Loot", Id = id }))
		end
		if p.Offer then
			view.Offer = {}
			for _, card in ipairs(p.Offer) do
				table.insert(view.Offer, cardView(card))
			end
			view.Chosen = p.Chosen
		end
	end
	return view
end

return DungeonRun
