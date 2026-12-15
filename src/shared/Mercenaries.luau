--[[
	Mercenaries (ModuleScript)
	Location: ReplicatedStorage > Shared > Mercenaries

	A hero's hired mercenaries (docs/MERCENARIES.md, Config/Mercenaries). Pure rules on the hero's data; Party turns the
	mercs in a hero's party into fighters (Party.SyncCompanions builds their snapshots).

	Data (per hero, kept forever): profile.Season.Mercs = {
	  Next = n,                     -- the last merc id number used ("m" .. n); never reused
	  Salt = n,                     -- this hero's board seed (set once on the server)
	  Roster = { [mercId] = merc }, -- every merc the hero keeps (starters count)
	  Order = { mercId, ... },      -- roster display order
	  Party = { mercId, ... },      -- the mercs that fill the hero's party seats (up to PartySize)
	  Board = { Day, Refreshes, Offers = { offer, ... } },
	}
	merc = { Id, Name, ClassId, PathId, Rarity, Quality, QualityBought, Owned = { [abilityId] = true }, Loadout?,
	         Ranks = { [abilityId] = n }, PetId, PetRank, Starter?, BondKey?, HiredAt }
	PathId is the first-tier path it takes at its level's UnlockLevel (picked at hire). Loadout nil = picked by
	Party.CompanionLoadout every time (a bar the player set is kept).

	API (each returns true, result | false, reason):
	  Mercenaries.Ensure(profile, seedCompanions?)  roster exists, starters made (from the party's old companions if given)
	  Mercenaries.Board(profile, now)               today's offers (made on first look of the day)
	  Mercenaries.Refresh(profile, now)             new offers (free once a day, then gold)
	  Mercenaries.Hire(profile, index, now)
	  Mercenaries.Dismiss(profile, mercId)
	  Mercenaries.SetParty(profile, ids)
	  Mercenaries.SetLoadout(profile, mercId, ids)
	  Mercenaries.RaiseQuality(profile, mercId)
	  Mercenaries.Feed(profile, mercId, itemIds)
	  Mercenaries.RankSkill(profile, mercId, abilityId)
	  Mercenaries.PartyList(profile)                the mercs in the hero's party (records, in order)
	  Mercenaries.Price(profile, wins)              gold for that many wins at the hero's furthest stage
	  Mercenaries.Rows(profile, now)                what the Mercenaries screen shows
]]

local Config = require(script.Parent.Config.Mercenaries)
local Economy = require(script.Parent.Config.Economy)
local PetConfig = require(script.Parent.Config.Pets)
local Classes = require(script.Parent.Config.Classes)
local SubConfig = require(script.Parent.Config.Subclasses)
local AbilityConfig = require(script.Parent.Config.Abilities)
local Skills = require(script.Parent.Skills)
local Progression = require(script.Parent.Progression)
local Gear = require(script.Parent.Gear)

local Mercenaries = {}
Mercenaries.Config = Config

local DAY = 86400

-- a small seeded generator (the same offers for the same day, hero and refresh; standalone luau has no Random)
local function rng(seed)
	local state = math.floor(math.abs(seed)) % 2147483647
	if state == 0 then
		state = 1
	end
	return function()
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function pick(list, roll)
	return list[math.clamp(math.floor(roll() * #list) + 1, 1, #list)]
end

local function weighted(weights, roll, order)
	local total = 0
	for _, id in ipairs(order) do
		total += weights[id] or 0
	end
	local r = roll() * total
	for _, id in ipairs(order) do
		r -= weights[id] or 0
		if r < 0 then
			return id
		end
	end
	return order[#order]
end

local PET_RARITIES = { "Common", "Rare", "Epic", "Legendary" }

-- a wishable pet of a rarity rolled from weights, not `except` (a merc's two pets differ)
local function rollPet(weights, roll, except)
	local rarity = weighted(weights, roll, PET_RARITIES)
	local pets = {}
	for id, pdef in pairs(PetConfig.Defs) do
		if pdef.Rarity == rarity and pdef.Wish == true and id ~= except then
			table.insert(pets, id)
		end
	end
	table.sort(pets)
	return if #pets > 0 then pick(pets, roll) else nil
end

-- (2026-12-15, owner) a merc has a second pet; it only comes along while its hero has a second pet slot (VIP or the
-- Beastmaster path): Party.followOwner checks that. Mercs made before this get theirs here, rolled from their id.
local function fillPet2(merc)
	if merc.Pet2Id ~= nil then
		return
	end
	local seed = 0
	for index = 1, #tostring(merc.Id) do
		seed = seed * 31 + string.byte(tostring(merc.Id), index)
	end
	local def = Config.Rarities[merc.Rarity]
	local weights = if merc.Starter or not def then { Common = 1 } else def.Pet
	merc.Pet2Id = rollPet(weights, rng(seed + 9001), merc.PetId)
	merc.Pet2Rank = if merc.Starter or not def then Config.Starter.PetRank else def.PetRank
end
Mercenaries.FillPet2 = fillPet2

local function playable()
	local list = {}
	for _, classId in ipairs(Config.StarterOrder) do
		local def = Classes[classId]
		if def and not def.Locked then
			table.insert(list, classId)
		end
	end
	return list
end

local function firstPaths(classId)
	local list = {}
	for _, id in ipairs(SubConfig.Order) do
		local def = SubConfig.Defs[id]
		if def.Class == classId and def.Parent == classId then
			table.insert(list, def)
		end
	end
	return list
end

local function state(profile)
	local season = profile.Season
	season.Mercs = season.Mercs or { Next = 0, Roster = {}, Order = {}, Party = {} }
	local m = season.Mercs
	m.Roster, m.Order, m.Party = m.Roster or {}, m.Order or {}, m.Party or {}
	if m.Salt == nil then
		m.Salt = math.floor((os.clock() * 1e6) % 1e6) + (season.Level or 1) * 7919 + #m.Order
	end
	return m
end

function Mercenaries.State(profile)
	return state(profile)
end

-- gold for `wins` wins at the hero's furthest stage
function Mercenaries.Price(profile, wins)
	local stage = math.max(1, profile.Season.HighestStage or 1)
	local perWin = Progression.GoldCurve(stage) * (Economy.RewardScale or 1) * (Economy.FightPay or 1)
	return math.max(1, math.floor(wins * perWin + 0.5))
end

local function pay(profile, gold)
	local currencies = profile.Season.Currencies
	if type(currencies.Gold) ~= "number" or not (currencies.Gold >= gold) then -- "not >=" also refuses NaN gold
		return false
	end
	currencies.Gold -= gold
	return true
end

local function newId(m)
	m.Next = (m.Next or 0) + 1
	local id = "m" .. m.Next
	while m.Roster[id] do -- never reuse (a broken Next from an old save)
		m.Next += 1
		id = "m" .. m.Next
	end
	return id
end

-- the skills a merc of this class / path may ever own (the path's own are learned by level in Party)
local function classPool(classId)
	return Skills.AllSkills(classId)
end

-- A fresh offer (no Id): rarity, class, path, quality, skills, pet. `taken` = classes already on the board.
local function rollOffer(roll, level, taken)
	local rarity = weighted(
		(function()
			local w = {}
			for id, def in pairs(Config.Rarities) do
				w[id] = def.Weight
			end
			return w
		end)(),
		roll,
		Config.RarityOrder
	)
	local def = Config.Rarities[rarity]
	local classes = {}
	for _, classId in ipairs(playable()) do
		if not taken[classId] then
			table.insert(classes, classId)
		end
	end
	if #classes == 0 then
		classes = playable()
	end
	local classId = pick(classes, roll)
	local paths = firstPaths(classId)
	local path = if #paths > 0 then pick(paths, roll) else nil
	local owned = {}
	for _, id in ipairs(Skills.StarterAbilities(classId)) do
		owned[id] = true
	end
	local extras = {}
	for _, id in ipairs(classPool(classId)) do
		local adef = AbilityConfig[id]
		if not owned[id] and adef and adef.Subclass == nil then
			table.insert(extras, id)
		end
	end
	for _ = 1, math.min(def.ExtraSkills, #extras) do
		local index = math.clamp(math.floor(roll() * #extras) + 1, 1, #extras)
		owned[extras[index]] = true
		table.remove(extras, index)
	end
	local petId = rollPet(def.Pet, roll)
	local q = def.Quality
	return {
		Name = pick(Config.Names, roll),
		ClassId = classId,
		PathId = path and path.Id or nil,
		Rarity = rarity,
		Quality = math.floor((q[1] + (q[2] - q[1]) * roll()) * 1000 + 0.5) / 1000,
		Owned = owned,
		PetId = petId,
		PetRank = def.PetRank,
		Pet2Id = rollPet(def.Pet, roll, petId), -- (2026-12-15) only while the hero has a second pet slot
		Pet2Rank = def.PetRank,
		Level = level,
	}
end

local function makeBoard(profile, m, day)
	local refreshes = m.Board and m.Board.Day == day and m.Board.Refreshes or 0
	local roll = rng(m.Salt * 31 + day * 977 + refreshes * 131 + (m.Next or 0) * 7)
	local offers, taken = {}, {}
	for _ = 1, Config.BoardSize do
		local offer = rollOffer(roll, profile.Season.Level or 1, taken)
		taken[offer.ClassId] = true
		table.insert(offers, offer)
	end
	m.Board = { Day = day, Refreshes = refreshes, Offers = offers }
end

-- Today's board (made the first time it is looked at on a day; kept in the save, so rejoining never rerolls it)
function Mercenaries.Board(profile, now)
	local m = state(profile)
	local day = (now or os.time()) // DAY
	if m.Board == nil or m.Board.Day ~= day then
		m.Board = { Day = day, Refreshes = 0 }
		makeBoard(profile, m, day)
	end
	return m.Board
end

function Mercenaries.RefreshPrice(profile, now)
	local board = Mercenaries.Board(profile, now)
	if (board.Refreshes or 0) == 0 then
		return 0
	end
	return Mercenaries.Price(profile, Config.Refresh * Config.RefreshGrowth ^ ((board.Refreshes or 0) - 1))
end

function Mercenaries.Refresh(profile, now)
	local m = state(profile)
	local board = Mercenaries.Board(profile, now)
	local price = Mercenaries.RefreshPrice(profile, now)
	if not pay(profile, price) then
		return false, "NotEnoughGold"
	end
	board.Refreshes = (board.Refreshes or 0) + 1
	makeBoard(profile, m, board.Day)
	return true, price
end

function Mercenaries.HirePrice(profile, offer)
	return Mercenaries.Price(profile, (Config.Rarities[offer.Rarity] or Config.Rarities.Common).Price)
end

local function count(m)
	local n = 0
	for _ in pairs(m.Roster) do
		n += 1
	end
	return n
end

function Mercenaries.Hire(profile, index, now)
	local m = state(profile)
	local board = Mercenaries.Board(profile, now)
	local offer = type(index) == "number" and board.Offers and board.Offers[index] or nil
	if offer == nil then
		return false, "BadOffer"
	end
	if count(m) >= Config.RosterSize then
		return false, "RosterFull"
	end
	local price = Mercenaries.HirePrice(profile, offer)
	if not pay(profile, price) then
		return false, "NotEnoughGold"
	end
	table.remove(board.Offers, index) -- gone from the board in the same step (no second hire of one offer)
	local id = newId(m)
	local merc = {
		Id = id, Name = offer.Name, ClassId = offer.ClassId, PathId = offer.PathId, Rarity = offer.Rarity,
		Quality = offer.Quality, QualityBought = 0, Owned = table.clone(offer.Owned), Ranks = {},
		PetId = offer.PetId, PetRank = offer.PetRank, Pet2Id = offer.Pet2Id, Pet2Rank = offer.Pet2Rank,
		BondKey = "m:" .. id, HiredAt = now or os.time(),
	}
	fillPet2(merc) -- an offer rolled before second pets existed
	m.Roster[id] = merc
	table.insert(m.Order, id)
	if #m.Party < Config.PartySize then
		table.insert(m.Party, id)
	end
	return true, merc
end

function Mercenaries.Dismiss(profile, mercId)
	local m = state(profile)
	if type(mercId) ~= "string" or m.Roster[mercId] == nil then
		return false, "NoMerc"
	end
	m.Roster[mercId] = nil
	local at = table.find(m.Order, mercId)
	if at then
		table.remove(m.Order, at)
	end
	at = table.find(m.Party, mercId)
	if at then
		table.remove(m.Party, at)
	end
	return true
end

-- The mercs that fill the hero's party: up to PartySize ids from the roster, no repeats (an empty list is allowed:
-- the hero then fights with fewer heroes)
function Mercenaries.SetParty(profile, ids)
	local m = state(profile)
	if type(ids) ~= "table" or #ids > Config.PartySize then
		return false, "BadList"
	end
	local list = {}
	for _, id in ipairs(ids) do
		if type(id) ~= "string" or m.Roster[id] == nil or table.find(list, id) then
			return false, "BadList"
		end
		table.insert(list, id)
	end
	m.Party = list
	return true
end

function Mercenaries.PartyList(profile)
	local m = state(profile)
	local list = {}
	for _, id in ipairs(m.Party) do
		if m.Roster[id] then
			table.insert(list, m.Roster[id])
		end
	end
	return list
end

function Mercenaries.Get(profile, mercId)
	return type(mercId) == "string" and state(profile).Roster[mercId] or nil
end

-- the path a merc fights with at this level (nil before its UnlockLevel)
function Mercenaries.PathAt(merc, level)
	local def = merc.PathId and SubConfig.Defs[merc.PathId]
	if def and (level or 1) >= (def.UnlockLevel or 1) then
		return def.Id
	end
	return nil
end

-- A skill bar the player picks: 4 owned skills its path does not close. Only these skills (the path's own ones count
-- once learned: Party adds them to Owned on the merc record).
function Mercenaries.SetLoadout(profile, mercId, ids)
	local merc = Mercenaries.Get(profile, mercId)
	if merc == nil then
		return false, "NoMerc"
	end
	if type(ids) ~= "table" then
		return false, "NeedFullLoadout"
	end
	-- a clean list of exactly SLOTS strings (a remote can deliver { nil, "a", "b", "c" }, whose # may still say 4:
	-- saved as is, that bar made the hero unsavable)
	local clean = {}
	for index = 1, Skills.SLOTS do
		if type(ids[index]) ~= "string" then
			return false, "NeedFullLoadout"
		end
		clean[index] = ids[index]
	end
	if ids[Skills.SLOTS + 1] ~= nil then
		return false, "NeedFullLoadout"
	end
	local ok, reason = Skills.ValidateLoadout(merc.ClassId, clean, merc.Owned, Mercenaries.PathAt(merc, profile.Season.Level))
	if not ok then
		return false, reason
	end
	merc.Loadout = clean
	return true
end

function Mercenaries.Cap(merc)
	if merc.Starter then
		return Config.Starter.Cap
	end
	return (Config.Rarities[merc.Rarity] or Config.Rarities.Common).Cap
end

function Mercenaries.QualityPrice(profile, merc)
	return Mercenaries.Price(profile, Config.QualityPrice * Config.QualityGrowth ^ (merc.QualityBought or 0))
end

local function addQuality(merc, amount)
	merc.Quality = math.min(Mercenaries.Cap(merc), math.floor(((merc.Quality or 0) + amount) * 1000 + 0.5) / 1000)
end

function Mercenaries.RaiseQuality(profile, mercId)
	local merc = Mercenaries.Get(profile, mercId)
	if merc == nil then
		return false, "NoMerc"
	end
	if (merc.Quality or 0) >= Mercenaries.Cap(merc) then
		return false, "AtCap"
	end
	local price = Mercenaries.QualityPrice(profile, merc)
	if not pay(profile, price) then
		return false, "NotEnoughGold"
	end
	merc.QualityBought = (merc.QualityBought or 0) + 1
	addQuality(merc, Config.QualityStep)
	return true, merc.Quality
end

-- What feeding this piece adds (a fraction of quality) for this hero
function Mercenaries.FeedValue(profile, item)
	local par = Gear.ParPower(profile.Season.HighestStage or 1)
	return Config.FeedShare * Config.QualityStep * Gear.ItemPower(item) / par
end

-- Feeds bag pieces to a merc: never locked or worn pieces (Gear.Take), stops at the cap (pieces past it stay in the bag).
function Mercenaries.Feed(profile, mercId, itemIds)
	local merc = Mercenaries.Get(profile, mercId)
	if merc == nil then
		return false, "NoMerc"
	end
	if type(itemIds) ~= "table" or #itemIds == 0 or #itemIds > 100 then
		return false, "BadList"
	end
	local fed, seen = 0, {}
	for _, itemId in ipairs(itemIds) do
		if (merc.Quality or 0) >= Mercenaries.Cap(merc) then
			break
		end
		if type(itemId) == "string" and not seen[itemId] then
			seen[itemId] = true
			local ok, item = Gear.Take(profile, itemId)
			if ok then
				addQuality(merc, Mercenaries.FeedValue(profile, item))
				fed += 1
			end
		end
	end
	if fed == 0 then
		return false, if (merc.Quality or 0) >= Mercenaries.Cap(merc) then "AtCap" else "NothingFed"
	end
	return true, { Fed = fed, Quality = merc.Quality }
end

function Mercenaries.RankPrice(profile, merc, abilityId)
	return Mercenaries.Price(profile, Config.RankPrice * Config.RankGrowth ^ ((merc.Ranks and merc.Ranks[abilityId]) or 0))
end

function Mercenaries.RankSkill(profile, mercId, abilityId)
	local merc = Mercenaries.Get(profile, mercId)
	if merc == nil then
		return false, "NoMerc"
	end
	if type(abilityId) ~= "string" or not merc.Owned[abilityId] then
		return false, "NotOwned"
	end
	merc.Ranks = merc.Ranks or {}
	local rank = merc.Ranks[abilityId] or 0
	if rank >= Config.MaxSkillRank then
		return false, "MaxRank"
	end
	local price = Mercenaries.RankPrice(profile, merc, abilityId)
	if not pay(profile, price) then
		return false, "NotEnoughGold"
	end
	merc.Ranks[abilityId] = rank + 1
	return true, rank + 1
end

-- Starters: today's companions become free mercs (kept forever, their bond key "c:<Name>" as before). `seed` = the
-- party's old companion snapshots (class, name, an edited bar) so nothing a player set up is lost.
function Mercenaries.Ensure(profile, seed)
	local m = state(profile)
	for _, merc in pairs(m.Roster) do
		fillPet2(merc)
	end
	if m.StartersMade then
		return m
	end
	m.StartersMade = true
	local list = {}
	for _, snap in ipairs(seed or {}) do
		if type(snap) == "table" and Classes[snap.ClassId] then
			local bar = nil
			if #(snap.History or {}) > 0 and type(snap.GhostLoadout) == "table" then
				bar = {}
				for index = 1, Skills.SLOTS do
					if type(snap.GhostLoadout[index]) == "string" then
						table.insert(bar, snap.GhostLoadout[index])
					end
				end
				bar = if #bar == Skills.SLOTS then bar else nil
			end
			table.insert(list, { ClassId = snap.ClassId, Name = if type(snap.Name) == "string" then snap.Name else nil, Loadout = bar, Owned = snap.Owned })
		end
	end
	if #list == 0 then
		local own = profile.Season.ClassId
		for _, classId in ipairs(Config.StarterOrder) do
			if #list < Config.PartySize and classId ~= own and Classes[classId] and not Classes[classId].Locked then
				table.insert(list, { ClassId = classId })
			end
		end
	end
	for _, s in ipairs(list) do
		if count(m) >= Config.RosterSize then
			break
		end
		local paths = firstPaths(s.ClassId)
		local wanted = ({ Cleric = "Priest", Warrior = "Guardian", Mage = "Pyromancer", Ranger = "Sharpshooter", Rogue = "Assassin", Summoner = "SpiritCaller" })[s.ClassId]
		local pathId = nil
		for _, def in ipairs(paths) do
			if def.Id == wanted then
				pathId = def.Id
			end
		end
		pathId = pathId or (paths[1] and paths[1].Id)
		local owned = {}
		for _, id in ipairs(Skills.StarterAbilities(s.ClassId)) do
			owned[id] = true
		end
		for id, on in pairs(s.Owned or {}) do
			if on == true and AbilityConfig[id] then
				owned[id] = true
			end
		end
		local name = s.Name or Config.StarterNames[s.ClassId] or "Companion"
		local id = newId(m)
		-- a Common pet like the old companions' default (the owner's own pets stay the owner's)
		m.Roster[id] = {
			Id = id, Name = name, ClassId = s.ClassId, PathId = pathId, Rarity = "Common", Starter = true,
			Quality = Config.Starter.Quality, QualityBought = 0, Owned = owned, Ranks = {}, Loadout = s.Loadout,
			PetId = "Chirpy", PetRank = Config.Starter.PetRank, BondKey = "c:" .. name, HiredAt = 0,
		}
		fillPet2(m.Roster[id])
		table.insert(m.Order, id)
		if #m.Party < Config.PartySize then
			table.insert(m.Party, id)
		end
	end
	return m
end

-- Rows for the Mercenaries screen
function Mercenaries.Rows(profile, now)
	local m = state(profile)
	local board = Mercenaries.Board(profile, now)
	local out = { Roster = {}, Board = {}, Party = table.clone(m.Party), RefreshPrice = Mercenaries.RefreshPrice(profile, now), Size = Config.RosterSize, PartySize = Config.PartySize,
		Pet2Slot = require(script.Parent.Pets).HasSecondSlot(profile) } -- false: every merc's second pet shows locked
	for _, id in ipairs(m.Order) do
		local merc = m.Roster[id]
		if merc then
			local ranks = {}
			for abilityId in pairs(merc.Owned) do
				local rank = (merc.Ranks and merc.Ranks[abilityId]) or 0
				ranks[abilityId] = { Rank = rank, Max = Config.MaxSkillRank, Price = if rank < Config.MaxSkillRank then Mercenaries.RankPrice(profile, merc, abilityId) else nil }
			end
			table.insert(out.Roster, {
				Id = id, Name = merc.Name, ClassId = merc.ClassId, PathId = merc.PathId, Path = Mercenaries.PathAt(merc, profile.Season.Level),
				Rarity = merc.Rarity, Starter = merc.Starter == true, Quality = merc.Quality, Cap = Mercenaries.Cap(merc),
				QualityPrice = Mercenaries.QualityPrice(profile, merc), PetId = merc.PetId, PetRank = merc.PetRank,
				Pet2Id = merc.Pet2Id, Pet2Rank = merc.Pet2Rank, -- Pet2Locked: set by the caller (needs the hero's pet slots)
				Owned = table.clone(merc.Owned), Loadout = merc.Loadout and table.clone(merc.Loadout) or nil, Ranks = ranks,
				InParty = table.find(m.Party, id) ~= nil,
			})
		end
	end
	for index, offer in ipairs(board.Offers or {}) do
		table.insert(out.Board, {
			Index = index, Name = offer.Name, ClassId = offer.ClassId, PathId = offer.PathId, Rarity = offer.Rarity,
			Quality = offer.Quality, PetId = offer.PetId, PetRank = offer.PetRank, Pet2Id = offer.Pet2Id, Pet2Rank = offer.Pet2Rank, Owned = table.clone(offer.Owned),
			Price = Mercenaries.HirePrice(profile, offer),
		})
	end
	return out
end

return Mercenaries
