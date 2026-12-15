--[[
	PetGear (ModuleScript)
	Location: ReplicatedStorage > Shared > PetGear

	Gear the active pet wears: 4 slots (collar, charm, saddle, toy) that open as the pet levels. The stats help the player.
	Data: Config/PetGear. Lives in Permanent.PetGear = { Bag = { piece... }, Equipped = { [kind name] = piece }, NextId = n, Store = { Day, Eggs } }.

	  PetGear.Slots(profile)                 -> number of slots open (by the active pet's level)
	  PetGear.Mods(profile)                  -> list of { Stat, Mode, Value } from the worn pieces in open slots
	  PetGear.Roll(odds, rand)               -> a new piece { Kind, Rarity, Stat, Value } (no Id yet)
	  PetGear.Give(profile, piece)           put a piece in the bag (false, "BagFull" when full)
	  PetGear.Equip(profile, pieceId)        wear a bagged piece in its slot (reasons: "NotFound", "SlotLocked")
	  PetGear.Unequip(profile, slot)         back to the bag (reasons: "Empty", "BagFull")
	  PetGear.Sell(profile, pieceId)         gold for a bagged piece
	  PetGear.BuyCrate(profile, crateId, rand)  Pet Store: roll a piece for gold
	  PetGear.BuyEgg(profile, now)           Pet Store: a Pet Wish ticket for gold (limited per day)
	  PetGear.BossDrop(profile, rand)        maybe a piece from a boss
	  PetGear.Describe(piece)                -> "+6.0% Damage"
	  PetGear.View(profile, now)             -> everything the UI needs
]]

local Config = require(script.Parent.Config.PetGear)
local PetsConfig = require(script.Parent.Config.Pets)
local Consumables = require(script.Parent.Consumables)

local PetGear = {}
PetGear.Config = Config
local indexOf -- (defined below)

local function store(profile)
	local perm = profile.Permanent
	perm.PetGear = perm.PetGear or { Bag = {}, Equipped = {}, NextId = 1, Store = { Day = 0, Eggs = 0 } }
	local g = perm.PetGear
	g.Bag, g.Equipped, g.NextId, g.Store = g.Bag or {}, g.Equipped or {}, g.NextId or 1, g.Store or { Day = 0, Eggs = 0 }
	-- Equipped is keyed by kind name ("Collar"...): a table keyed by slot NUMBER with gaps (only [4], say) is
	-- dropped when sent to the client and is unsafe in the DataStore. Older data used numbers: move them over.
	for key, piece in pairs(g.Equipped) do
		if type(key) == "number" then
			g.Equipped[key] = nil
			local kind = Config.Kinds[key]
			if kind and g.Equipped[kind] == nil then
				g.Equipped[kind] = piece
			else
				table.insert(g.Bag, piece) -- never lose a piece, even past the bag size
			end
		end
	end
	-- old pieces (player stats) become pet stats of the same worth, once
	local function legacy(piece)
		local to = piece and Config.LegacyStats[piece.Stat]
		if to then
			piece.Value = math.floor(piece.Value / Config.LegacyBase[piece.Stat] * Config.StatUnits[to].Base * 10000 + 0.5) / 10000
			piece.Stat = to
		end
	end
	for _, piece in ipairs(g.Bag) do
		legacy(piece)
	end
	for _, piece in pairs(g.Equipped) do
		legacy(piece)
	end
	g.BagUpgrades = g.BagUpgrades or 0
	return g
end

-- bag size: the base plus what the Pet Store upgrades added
function PetGear.BagSize(profile)
	local g = store(profile)
	return Config.BagSize + g.BagUpgrades * Config.BagStep
end

function PetGear.BagUpgradePrice(profile)
	return Config.BagUpgradePrices[store(profile).BagUpgrades + 1]
end

function PetGear.BuyBagUpgrade(profile)
	local g = store(profile)
	local price = Config.BagUpgradePrices[g.BagUpgrades + 1]
	if price == nil then
		return false, "MaxBag"
	end
	if profile.Season.Currencies.Gold < price then
		return false, "NotEnoughGold"
	end
	profile.Season.Currencies.Gold -= price
	g.BagUpgrades += 1
	return true, PetGear.BagSize(profile)
end

-- Favorites are never sold by "sell by rarity"
function PetGear.SetFavorite(profile, pieceId, on)
	local g = store(profile)
	local index = type(pieceId) == "string" and indexOf(g.Bag, pieceId)
	if not index then
		return false, "NotFound"
	end
	g.Bag[index].Favorite = if on then true else nil
	return true, g.Bag[index].Favorite == true
end

-- Pet Store: sell every bagged piece of ONE rarity, except favorites (there is no selling piece by piece)
function PetGear.SellRarity(profile, rarity)
	if table.find(Config.Rarities, rarity) == nil then
		return false, "BadRarity"
	end
	local g = store(profile)
	local gold, count = 0, 0
	for index = #g.Bag, 1, -1 do
		local piece = g.Bag[index]
		if piece.Rarity == rarity and not piece.Favorite then
			gold += PetGear.SellValue(piece)
			count += 1
			table.remove(g.Bag, index)
		end
	end
	if count == 0 then
		return false, "Nothing"
	end
	profile.Season.Currencies.Gold += gold
	return true, gold, count
end

-- Is something to do in Pet gear? (the red dot): an open slot that is empty and has a piece in the bag, or a bagged
-- piece with the same stat as the worn one but a bigger value
function PetGear.Ready(profile)
	local g = store(profile)
	for slot = 1, PetGear.Slots(profile) do
		local worn = g.Equipped[Config.Kinds[slot]]
		for _, piece in ipairs(g.Bag) do
			if piece.Kind == Config.Kinds[slot] and (worn == nil or (worn.Stat == piece.Stat and piece.Value > worn.Value)) then
				return true
			end
		end
	end
	return false
end

-- slots open: the active pet's level against Config/Pets GearSlotLevels
function PetGear.Slots(profile)
	local Pets = require(script.Parent.Pets)
	local petId, level = Pets.Active(profile)
	if petId == nil then
		return 0
	end
	local open = 0
	for index, need in ipairs(PetsConfig.GearSlotLevels) do
		if level >= need then
			open = index
		end
	end
	return math.min(open, Config.Slots)
end

function PetGear.Describe(piece)
	local unit = Config.StatUnits[piece.Stat]
	return ("+%.1f%% %s"):format(piece.Value * 100, unit and unit.Label or piece.Stat)
end

function PetGear.Mods(profile)
	if profile.Permanent.PetGear == nil then
		return {}
	end
	local g = store(profile)
	local mods = {}
	for slot = 1, PetGear.Slots(profile) do
		local piece = g.Equipped[Config.Kinds[slot]]
		if piece then
			table.insert(mods, { Stat = piece.Stat, Mode = Config.StatUnits[piece.Stat].Mode, Value = piece.Value })
		end
	end
	return mods
end

local function pickWeighted(odds, rand)
	local total = 0
	for _, name in ipairs(Config.Rarities) do
		total += odds[name] or 0
	end
	local roll = rand() * total
	for _, name in ipairs(Config.Rarities) do
		roll -= odds[name] or 0
		if roll < 0 then
			return name
		end
	end
	return "Common"
end

function PetGear.Roll(odds, rand)
	rand = rand or math.random
	local rarity = pickWeighted(odds, rand)
	local kind = Config.Kinds[math.floor(rand() * #Config.Kinds) + 1] or Config.Kinds[1]
	local stat = Config.StatOrder[math.floor(rand() * #Config.StatOrder) + 1] or Config.StatOrder[1]
	local value = Config.StatUnits[stat].Base * Config.RarityMult[rarity] * (0.9 + rand() * 0.2)
	return { Kind = kind, Rarity = rarity, Stat = stat, Value = math.floor(value * 10000 + 0.5) / 10000 }
end

-- (2026-12-15, owner) auto-sell (Permanent.AutoSell.PetGear): a new piece of this rarity and below is sold at once,
-- unless its slot is empty or it beats the worn piece of the same stat
function PetGear.AutoSells(profile, piece)
	local auto = profile.Permanent and profile.Permanent.AutoSell
	local limit = auto and table.find(Config.Rarities, auto.PetGear)
	local rank = table.find(Config.Rarities, piece.Rarity)
	if limit == nil or rank == nil or rank > limit then
		return false
	end
	local worn = store(profile).Equipped[piece.Kind]
	return worn ~= nil and not (worn.Stat == piece.Stat and piece.Value > worn.Value)
end

function PetGear.Give(profile, piece)
	local g = store(profile)
	if PetGear.AutoSells(profile, piece) then
		local gold = PetGear.SellValue(piece)
		profile.Season.Currencies.Gold += gold
		piece.AutoSold = gold
		return true, piece
	end
	if #g.Bag >= PetGear.BagSize(profile) then
		return false, "BagFull"
	end
	piece.Id = "pg" .. g.NextId
	g.NextId += 1
	table.insert(g.Bag, piece)
	return true, piece
end

local function slotOf(kind)
	for index, name in ipairs(Config.Kinds) do
		if name == kind then
			return index
		end
	end
end

function indexOf(bag, id)
	for index, piece in ipairs(bag) do
		if piece.Id == id then
			return index
		end
	end
end

function PetGear.Equip(profile, pieceId)
	local g = store(profile)
	local index = type(pieceId) == "string" and indexOf(g.Bag, pieceId)
	if not index then
		return false, "NotFound"
	end
	local piece = g.Bag[index]
	local slot = slotOf(piece.Kind)
	if slot > PetGear.Slots(profile) then
		return false, "SlotLocked"
	end
	table.remove(g.Bag, index)
	local old = g.Equipped[piece.Kind]
	if old then
		table.insert(g.Bag, old)
	end
	g.Equipped[piece.Kind] = piece
	return true, slot
end

function PetGear.Unequip(profile, slot)
	local g = store(profile)
	local kind = type(slot) == "number" and Config.Kinds[slot]
	if not kind or g.Equipped[kind] == nil then
		return false, "Empty"
	end
	if #g.Bag >= PetGear.BagSize(profile) then
		return false, "BagFull"
	end
	table.insert(g.Bag, g.Equipped[kind])
	g.Equipped[kind] = nil
	return true
end

function PetGear.SellValue(piece)
	return math.floor(Config.SellBase * Config.RarityMult[piece.Rarity])
end

function PetGear.Sell(profile, pieceId)
	local g = store(profile)
	local index = type(pieceId) == "string" and indexOf(g.Bag, pieceId)
	if not index then
		return false, "NotFound"
	end
	local gold = PetGear.SellValue(g.Bag[index])
	table.remove(g.Bag, index)
	profile.Season.Currencies.Gold += gold
	return true, gold
end

function PetGear.CratePrice(crateId, frontier)
	local def = Config.Crates[crateId]
	return def and math.floor(def.Price.Base + def.Price.PerStage * (frontier or 1))
end

function PetGear.BuyCrate(profile, crateId, rand)
	local def = Config.Crates[crateId]
	if def == nil then
		return false, "Unknown"
	end
	local g = store(profile)
	if #g.Bag >= PetGear.BagSize(profile) then
		return false, "BagFull"
	end
	local price = PetGear.CratePrice(crateId, profile.Season.HighestStage)
	if profile.Season.Currencies.Gold < price then
		return false, "NotEnough"
	end
	profile.Season.Currencies.Gold -= price
	local _, piece = PetGear.Give(profile, PetGear.Roll(def.Odds, rand))
	return true, piece
end

local function today(now)
	return math.floor((now or os.time()) / 86400)
end

function PetGear.EggsLeft(profile, now)
	local g = store(profile)
	if g.Store.Day ~= today(now) then
		return Config.Egg.PerDay
	end
	return math.max(0, Config.Egg.PerDay - g.Store.Eggs)
end

function PetGear.EggPrice(frontier)
	return math.floor(Config.Egg.Price.Base + Config.Egg.Price.PerStage * (frontier or 1))
end

function PetGear.BuyEgg(profile, now)
	local g = store(profile)
	if PetGear.EggsLeft(profile, now) <= 0 then
		return false, "SoldOut"
	end
	local price = PetGear.EggPrice(profile.Season.HighestStage)
	if profile.Season.Currencies.Gold < price then
		return false, "NotEnough"
	end
	if g.Store.Day ~= today(now) then
		g.Store.Day, g.Store.Eggs = today(now), 0
	end
	profile.Season.Currencies.Gold -= price
	g.Store.Eggs += 1
	Consumables.Grant(profile, "PetWish", 1)
	return true, price
end

-- a boss kill sometimes drops a piece; false when nothing dropped or the bag is full
function PetGear.BossDrop(profile, rand)
	rand = rand or math.random
	if rand() >= Config.BossDropChance then
		return false
	end
	local ok, piece = PetGear.Give(profile, PetGear.Roll(Config.BossOdds, rand))
	return ok, piece
end

function PetGear.View(profile, now)
	local g = store(profile)
	local Pets = require(script.Parent.Pets)
	local _, petLevel = Pets.Active(profile)
	local frontier = profile.Season.HighestStage
	local crates = {}
	for _, id in ipairs(Config.CrateOrder) do
		local def = Config.Crates[id]
		table.insert(crates, { Id = id, Name = def.DisplayName, Glyph = def.Glyph, Price = PetGear.CratePrice(id, frontier), Odds = def.Odds })
	end
	return {
		Open = PetGear.Slots(profile),
		SlotNeeds = PetsConfig.GearSlotLevels,
		PetLevel = petLevel or 1,
		Kinds = Config.Kinds,
		Equipped = g.Equipped,
		Bag = g.Bag,
		BagSize = PetGear.BagSize(profile),
		BagNext = PetGear.BagUpgradePrice(profile),
		BagStep = Config.BagStep,
		Ready = PetGear.Ready(profile),
		SellValues = (function() local t = {} for _, r in ipairs(Config.Rarities) do t[r] = math.floor(Config.SellBase * Config.RarityMult[r]) end return t end)(),
		Crates = crates,
		EggPrice = PetGear.EggPrice(frontier),
		EggsLeft = PetGear.EggsLeft(profile, now),
	}
end

return PetGear
