--[[
	Gear (ModuleScript)
	Location: ReplicatedStorage > Shared > Gear

	Rules for equipment drops, equipping and selling. Pure functions: randomness
	comes in as a function `rand()` returning a number in [0, 1) so tests can fix it.
	Each action returns true, or false plus a reason, and changes NOTHING on failure.

	Item = { Id = "g12", Slot = "Weapon", Rarity = "Rare", Power = 18 }   (Slot is the item TYPE)
	Season.Equipment = { Equipped = { Weapon = item, Ring1 = item, ... }, Inventory = { item, ... }, NextId = n }
	Worn slots: Helmet, Amulet, Armor, Weapon, Pants, Ring1, Ring2, Boots (Gear.WornSlots); Ring1/Ring2 take Ring items.

	  Gear.StatOf(item)                     -> stat name, value
	  Gear.ItemPower(item)                  -> one comparable number for any item (stat / base stat * 10)
	  Gear.EnsureStarter(profile)           every hero wears the account weapon (Weapon.Sync)
	  Gear.Name(item, classId?)             -> display name (class themed)
	  Gear.Mods(equipped)                   -> list of { Stat, Mode = "Add", Value } for StatCalc
	  Gear.RollDrop(stage, isFrontier, itemRarityBonus, rand)  -> { Slot, Rarity } or nil
	  Gear.Cap(profile) / Gear.BagUpgradeCost(profile) / Gear.UpgradeBag(profile)   bag size and its Merchant upgrade
	  Gear.RarityWeights(stage)             -> { Common=, Uncommon=, Rare=, Epic=, Legendary= } drop weights at that stage
	  Gear.Grant(profile, stage, drop)      -> item, soldFor  (bag full: sold for gold)
	  Gear.WearIfEmpty(profile, item)       -> true when the item went into an empty worn slot
	  Gear.Equip(profile, itemId, wornSlot?)  reasons: "NotFound", "BadSlot"; a Ring goes to a free ring slot, else replaces the weaker
	  Gear.Replaced(equipped, type)         -> the worn item an item of that type would replace (nil if a slot is free)
	  Gear.Migrate(profile)                 old saves: Trinket -> Amulet
	  Gear.FormatStat(stat, value)          -> "+3.2% Crit" style text
	  Gear.EquipBest(profile)               -> true, slots changed: wears the highest Item Power of each type
	  Gear.Unequip(profile, slot)           reasons: "BadSlot", "Empty", "BagFull"
	  Gear.Sell(profile, itemId)            -> true, gold   reasons: "NotFound"
	  Gear.SellValue(item)                  -> gold
	  Gear.SellBulk(profile, mode)          -> true, count, gold   mode a rarity ("Common".."Legendary") (never set pieces)
	  Gear.MaxUpgrade(heroLevel)            -> the highest upgrade level open at this hero level
	  Gear.UpgradeCost(item, cap?)          -> gold for the next level (nil at cap; cap defaults to the base MaxLevel)
	  Gear.Upgrade(profile, itemId)         -> true, newLevel   reasons: "NotFound", "MaxLevel", "NoGold"
	                                           works on worn and bagged items
	  Gear.Row(item)                        -> the UI row for one item
	  Gear.List(profile)                    -> { Equipped = {slot = row}, Inventory = {rows}, Sets = {...} } for the UI
	  Gear.SetFor(setId)                    -> definition + Loop for a set (setId = zone number)
	  Gear.SetCounts(equipped)              -> { [setId] = pieces worn }
	  Gear.DescribeMods(mods)               -> text like "Attack +5%, Defense +5%"
]]

local Config = require(script.Parent.Config.Gear)
local NumberFormat = require(script.Parent.Util.NumberFormat)
local StageConfig = require(script.Parent.Config.Stages)
local Zones = require(script.Parent.Zones)
local Runes = require(script.Parent.Runes)

local Gear = {}

local function bag(profile)
	local equipment = profile.Season.Equipment
	equipment.Equipped = equipment.Equipped or {}
	equipment.Inventory = equipment.Inventory or {}
	return equipment
end

-- Bag size: the starting cap plus Merchant upgrades.
function Gear.Cap(profile)
	return Config.InventoryCap + (bag(profile).BagUpgrades or 0) * Config.BagStep + require(script.Parent.Passes).Perks(profile).BagSlots
end

function Gear.BagUpgradeCost(profile)
	local done = bag(profile).BagUpgrades or 0
	if done >= Config.BagMaxUpgrades then
		return nil
	end
	return math.floor(Config.BagCost.Base * Config.BagCost.Growth ^ done)
end

function Gear.UpgradeBag(profile)
	local cost = Gear.BagUpgradeCost(profile)
	if not cost then
		return false, "MaxBag"
	end
	local currencies = profile.Season.Currencies
	if currencies.Gold < cost then
		return false, "NotEnough"
	end
	currencies.Gold -= cost
	local equipment = bag(profile)
	equipment.BagUpgrades = (equipment.BagUpgrades or 0) + 1
	return true, Gear.Cap(profile)
end

Gear.WornSlots = Config.SlotOrder
Gear.Types = Config.Types
Gear.DropTypes = Config.DropTypes -- no weapons (2026-12-30: the account weapon, Shared/Weapon)

local STAT_LABELS_SHORT = { Haste = "Haste", MaxHealth = "Health", Attack = "Attack", Defense = "Defense", AttackSpeed = "Atk speed", CritChance = "Crit chance", DamageDealt = "Damage" }
local PERCENT_STATS = { CritChance = true, DamageDealt = true, Haste = true }

function Gear.StatLabel(stat)
	return STAT_LABELS_SHORT[stat] or stat
end

-- "+3.2% Crit chance", "+0.05/s Atk speed", "+8.1 Health"
function Gear.FormatStat(stat, value)
	if stat == nil then
		return ""
	end
	local label = Gear.StatLabel(stat)
	if PERCENT_STATS[stat] then
		return ("+%.1f%% %s"):format(value * 100, label)
	elseif stat == "AttackSpeed" then
		return ("+%.2f/s %s"):format(value, label)
	elseif value < 10 then
		return ("+%.1f %s"):format(value, label)
	end
	return ("+%s %s"):format(NumberFormat.Short(value), label)
end

-- Which worn item would an item of `itemType` replace? Nil when a slot of that type is free.
-- With two ring slots, the weaker ring (by Value) is the one replaced.
function Gear.Replaced(equipped, itemType)
	local worst
	for _, slotName in ipairs(Config.SlotOrder) do
		if Config.WornType[slotName] == itemType then
			local worn = equipped and equipped[slotName]
			if not worn then
				return nil
			end
			if not worst or (worn.Value or select(2, Gear.StatOf(worn))) < (worst.Value or select(2, Gear.StatOf(worst))) then
				worst = worn
			end
		end
	end
	return worst
end

-- the stat multiplier of an upgrade level
function Gear.UpgradeMult(level)
	local up, u = Config.Upgrade, level or 0
	local lateFrom = up.LateFrom or up.MaxLevel
	return 1 + up.ValuePerLevel * math.min(u, lateFrom) + (up.LateValuePerLevel or up.ValuePerLevel) * math.max(0, u - lateFrom)
end

-- the stat without its upgrade levels (upgrades move with the slot, so pieces are compared on this)
function Gear.BaseStat(item)
	local stat, value = Gear.StatOf(item)
	return stat, value / Gear.UpgradeMult(item.Upgrade)
end

-- A set piece's main stat is as strong as the best rarity normal drops can have at its power (owner: "same item
-- power as normal gear of that level"); its extra strength is the second stat and the set bonuses.
function Gear.SetMult(power)
	local weights = Gear.RarityWeights(math.max(1, math.floor(power or 1)))
	local best = Config.RarityMult.Common
	for _, rarity in ipairs(Config.Drop.Order) do
		if (weights[rarity] or 0) > 0 and (Config.RarityMult[rarity] or 0) > best then
			best = Config.RarityMult[rarity]
		end
	end
	return best
end

function Gear.StatOf(item)
	local slot = Config.Slots[item.Slot]
	if slot == nil then
		return nil, 0
	end
	local mult = if item.Account and item.Mult then item.Mult -- the account weapon (Shared/Weapon) carries its own multiplier
		elseif item.Rarity == "Set" then Gear.SetMult(item.Power)
		else Config.RarityMult[item.Rarity] or 1
	local upgrade = Gear.UpgradeMult(item.Upgrade)
	local power = item.Power or 1
	local soft = Config.PercentSoft
	if slot.Percent and soft and power > soft.From then
		power = soft.From * (power / soft.From) ^ soft.Exp
	end
	return slot.Stat, (slot.Base + slot.PerStage * power) * mult * upgrade * (item.Roll or 1)
end

-- Item Power: one number that compares any two items (a weapon against armour too), counting rarity,
-- the stage it dropped at and Blacksmith upgrades. A Common item from stage 1 is about 12.
function Gear.ItemPower(item)
	local slot = Config.Slots[item.Slot]
	if slot == nil then
		return 0
	end
	local _, value = Gear.StatOf(item)
	return math.floor(10 * value / slot.Base + 0.5)
end

-- Old saves had a Trinket slot; it became the Amulet.
function Gear.Migrate(profile)
	local equipment = bag(profile)
	if equipment.Equipped.Trinket then
		local item = equipment.Equipped.Trinket
		equipment.Equipped.Trinket = nil
		item.Slot = "Amulet"
		if equipment.Equipped.Amulet then
			table.insert(equipment.Inventory, item)
		else
			equipment.Equipped.Amulet = item
		end
	end
	for _, item in ipairs(equipment.Inventory) do
		if item.Slot == "Trinket" then
			item.Slot = "Amulet"
		end
	end
	-- (2026-12-02) set pieces only fit the five set slots: an old set ring or amulet becomes a normal Epic piece
	local function unset(item)
		if item and item.SetId and (item.Slot == "Ring" or item.Slot == "Amulet") then
			item.SetId = nil
			item.Rarity = "Epic"
		end
	end
	for _, item in pairs(equipment.Equipped) do
		unset(item)
	end
	for _, item in ipairs(equipment.Inventory) do
		unset(item)
	end
end

-- Everybody wears the account weapon (2026-12-30, Shared/Weapon). Safe to call every login.
function Gear.EnsureStarter(profile)
	Gear.Migrate(profile)
	local had = bag(profile).Equipped.Weapon ~= nil
	require(script.Parent.Weapon).Sync(profile)
	return not had
end

-- A set piece of `setId` for one of the five set slots, at item power `power` (a dungeon's reward, Activities)
function Gear.SetDrop(setId, rand)
	rand = rand or math.random
	local slots = Config.SetSlots
	return { Slot = slots[math.clamp(math.floor(rand() * #slots) + 1, 1, #slots)], Rarity = "Set", SetId = setId, Roll = Config.Roll.Min + rand() * (Config.Roll.Max - Config.Roll.Min), Keep = true }
end

local STAT_SLOT = {} -- stat -> the item type that carries it (a set piece's second stat is sized like that item)
for slotName, def in pairs(Config.Slots) do
	STAT_SLOT[def.Stat] = slotName
end

-- A set piece's second stat (owner 2026-12-02): fixed per set and slot, worth Config.SecondShare of a normal item of
-- that stat at the same power, rarity, roll and upgrades. -> stat, value | nil
function Gear.SecondOf(item)
	if not item.SetId then
		return nil
	end
	local def = Gear.SetFor(item.SetId)
	local stat = def and def.Second and def.Second[item.Slot]
	local carrier = stat and STAT_SLOT[stat]
	if not carrier then
		return nil
	end
	local _, value = Gear.StatOf({ Slot = carrier, Rarity = item.Rarity, Power = item.Power, Upgrade = item.Upgrade, Roll = item.Roll })
	return stat, value * Config.SecondShare
end

-- A set belongs to a dungeon (Activities.Dungeons SetId). Past the authored sets the list repeats.
function Gear.SetFor(setId)
	local sets = Config.Sets
	local def = sets[(setId - 1) % #sets + 1]
	return def, (setId - 1) // #sets + 1
end

-- What the 3D hero should show for the worn gear: the rarity of the weapon / armour / helmet / boots
-- and the strongest set (id + pieces worn, 2+). Pure data so it can ride along in a fight roster.
function Gear.Look(equipped)
	local look = {}
	if equipped == nil then
		return look
	end
	for key, slotName in pairs({ Weapon = "Weapon", Armor = "Armor", Helmet = "Helmet", Boots = "Boots", Amulet = "Amulet" }) do
		local item = equipped[slotName]
		if item then
			look[key] = item.Rarity or "Common"
		end
	end
	local bestId, bestCount
	for setId, count in pairs(Gear.SetCounts(equipped)) do
		if count >= 2 and (bestCount == nil or count > bestCount or (count == bestCount and setId < bestId)) then
			bestId, bestCount = setId, count
		end
	end
	if bestId then
		look.SetId, look.SetCount = bestId, bestCount
	end
	return look
end

function Gear.SetCounts(equipped)
	local counts = {}
	for _, slotName in ipairs(Config.SlotOrder) do
		local item = equipped and equipped[slotName]
		if item and item.SetId then
			counts[item.SetId] = (counts[item.SetId] or 0) + 1
		end
	end
	return counts
end

local STAT_NAMES = { Haste = "Haste", MaxHealth = "Health", AttackSpeed = "Attack speed", CritChance = "Crit chance", DamageDealt = "Damage dealt", HealingDealt = "Healing", DamageTaken = "Damage taken", CritMultiplier = "Crit damage", Lifesteal = "Lifesteal" }

function Gear.DescribeMods(mods)
	local parts = {}
	for _, mod in ipairs(mods) do
		local name = STAT_NAMES[mod.Stat] or mod.Stat
		local value = mod.Value * 100
		table.insert(parts, ("%s %s%s%%"):format(name, if value >= 0 then "+" else "-", tostring(math.abs(math.floor(value * 10 + 0.5) / 10))))
	end
	return table.concat(parts, ", ")
end

function Gear.Name(item, classId)
	if item.Account then
		return require(script.Parent.Weapon).Name(classId)
	end
	if item.SetId then
		local def, loop = Gear.SetFor(item.SetId)
		local piece = def.Pieces[item.Slot] or (def.Name .. " " .. item.Slot)
		local noun = classId and Config.ClassWeaponNoun[classId]
		if item.Slot == "Weapon" and noun then
			piece = def.Name .. " " .. noun
		end
		return if loop > 1 then piece .. " " .. loop else piece
	end
	local byClass = classId and Config.ClassNames[classId]
	local names = (byClass and byClass[item.Slot]) or Config.Names[item.Slot]
	return names and names[item.Rarity] or (item.Rarity .. " " .. item.Slot)
end

function Gear.Mods(equipped)
	local mods = {}
	for _, slotName in ipairs(Config.SlotOrder) do
		local item = equipped and equipped[slotName]
		if item then
			local stat, value = Gear.StatOf(item)
			if stat then
				table.insert(mods, { Stat = stat, Mode = "Add", Value = value })
			end
			local second, secondValue = Gear.SecondOf(item)
			if second then
				table.insert(mods, { Stat = second, Mode = "Add", Value = secondValue })
			end
			local runeMod = Runes.Mod(item.Rune)
			if runeMod then
				table.insert(mods, runeMod)
			end
		end
	end
	-- set bonuses: 2 and 4 pieces of one set
	for setId, count in pairs(Gear.SetCounts(equipped)) do
		local def = Gear.SetFor(setId)
		for index, key in ipairs({ "Bonus2", "Bonus4" }) do
			if count >= Config.SetThresholds[index] then
				for _, mod in ipairs(def[key] or {}) do
					table.insert(mods, table.clone(mod))
				end
			end
		end
	end
	return mods
end

function Gear.SellValue(item)
	return math.max(1, math.floor((Config.SellValue[item.Rarity] or 1) + Config.SellPerStage * item.Power))
end

-- Rarity weights for drops at this stage: linear blend between the two nearest anchors.
function Gear.RarityWeights(stage)
	local anchors, order = Config.Drop.Anchors, Config.Drop.Order
	local lowA, highA = anchors[1], anchors[#anchors]
	local from, to, t = lowA, lowA, 0
	if stage >= highA.Stage then
		from, to = highA, highA
	elseif stage > lowA.Stage then
		for index = 1, #anchors - 1 do
			if stage >= anchors[index].Stage and stage <= anchors[index + 1].Stage then
				from, to = anchors[index], anchors[index + 1]
				t = (stage - from.Stage) / (to.Stage - from.Stage)
				break
			end
		end
	end
	local weights = {}
	for _, id in ipairs(order) do
		local a, b = from.Weights[id] or 0, to.Weights[id] or 0
		weights[id] = a + (b - a) * t
	end
	return weights
end

-- Slot weights for a drop from Season.SlotDry (Config.SlotLean): types that have gone longest without an upgrade weigh more
function Gear.SlotWeights(slotDry)
	local lean = Config.SlotLean
	local weights = {}
	for _, itemType in ipairs(Config.DropTypes) do
		local dry = slotDry and slotDry[itemType] or 0
		weights[itemType] = 1 + (if lean then math.min(lean.Max, lean.PerDrop * dry) else 0)
	end
	return weights
end

-- After a gear drop (or a pity drop): the type that brought an upgrade starts again at 0, every other type waits one more
function Gear.NoteSlotDrop(season, itemType, upgraded)
	season.SlotDry = season.SlotDry or {}
	for _, t in ipairs(Config.DropTypes) do
		if t == itemType and upgraded then
			season.SlotDry[t] = 0
		else
			season.SlotDry[t] = (season.SlotDry[t] or 0) + 1
		end
	end
end

-- slotWeights (optional): { [itemType] = weight } from Gear.SlotWeights; nil = every type equally likely
function Gear.RollDrop(stage, isFrontier, itemRarityBonus, rand, slotWeights)
	local drop = Config.Drop
	local isBoss = stage % StageConfig.BossEvery == 0
	local chance = if isBoss then drop.BossChance elseif isFrontier then drop.Chance else drop.ReplayChance
	if rand() >= chance then
		return nil
	end
	local slotFor = function()
		if slotWeights == nil then
			return Config.DropTypes[math.min(#Config.DropTypes, math.floor(rand() * #Config.DropTypes) + 1)]
		end
		local total = 0
		for _, t in ipairs(Config.DropTypes) do
			total += slotWeights[t] or 1
		end
		local roll, running = rand() * total, 0
		for _, t in ipairs(Config.DropTypes) do
			running += slotWeights[t] or 1
			if roll < running then
				return t
			end
		end
		return Config.DropTypes[#Config.DropTypes]
	end
	-- (until 2026-12-02 some drops turned out to be a piece of the zone's set; sets only come from dungeons now)
	-- rarity roll: weights come from the stage (blended between the anchors in Config.Drop); the
	-- ItemRarity bonus shifts weight from the lowest tier you can find towards the tiers above it
	local weights = Gear.RarityWeights(stage)
	local order = drop.Order
	local lowest
	for index, id in ipairs(order) do
		if weights[id] > 0 then
			lowest = index
			break
		end
	end
	local shift = math.min(weights[order[lowest]] * 0.9, (itemRarityBonus or 0) * 10 * drop.BonusShift / 6)
	weights[order[lowest]] -= shift
	local up1, up2 = order[math.min(#order, lowest + 1)], order[math.min(#order, lowest + 2)]
	weights[up1] += shift * 0.75
	weights[up2] += shift * 0.25
	local total = 0
	for _, id in ipairs(order) do
		total += weights[id]
	end
	local roll = rand() * total
	local rarity = order[#order]
	local running = 0
	for _, id in ipairs(order) do
		running += weights[id]
		if roll < running then
			rarity = id
			break
		end
	end
	return { Slot = slotFor(), Rarity = rarity, Roll = Config.Roll.Min + rand() * (Config.Roll.Max - Config.Roll.Min) }
end

-- Would this item beat what is worn where it would go (or fill an empty slot)?
function Gear.IsUpgrade(equipped, item)
	local replaced = Gear.Replaced(equipped, item.Slot)
	if replaced == nil then
		return true
	end
	return select(2, Gear.BaseStat(item)) > select(2, Gear.BaseStat(replaced)) -- upgrade levels move with the slot
end

-- Bad-luck protection (Config.Pity): a "par" item (this stage, its most common rarity, roll 1) for the
-- weakest worn slot, or nil when every slot is already at BelowPar of par or better (catch-up only).
function Gear.PityDrop(equipped, stage)
	local weights = Gear.RarityWeights(stage)
	local rarity, best = Config.Drop.Order[1], -1
	for _, id in ipairs(Config.Drop.Order) do
		if (weights[id] or 0) > best then
			rarity, best = id, weights[id] or 0
		end
	end
	local slot, lowest = nil, Config.Pity.BelowPar
	for _, itemType in ipairs(Config.DropTypes) do
		local par = select(2, Gear.StatOf({ Slot = itemType, Rarity = rarity, Power = stage, Roll = 1 }))
		local worn = Gear.Replaced(equipped, itemType)
		local ratio = if worn then select(2, Gear.StatOf(worn)) / math.max(par, 1e-9) else 0
		if ratio < lowest then
			slot, lowest = itemType, ratio
		end
	end
	if slot == nil then
		return nil
	end
	return { Slot = slot, Rarity = rarity, Roll = 1, Keep = true }
end

-- Put a drop into the bag (or sell it if the bag is full).
-- (2026-12-15, owner) auto-sell: new drops of this rarity and below are sold the moment they drop (Permanent.AutoSell.Gear);
-- never a set piece, a "keep" find, or a piece that beats what is worn in its slot
Gear.AutoSellOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
function Gear.AutoSells(profile, item, keep)
	local auto = profile.Permanent and profile.Permanent.AutoSell
	local limit = auto and table.find(Gear.AutoSellOrder, auto.Gear)
	local rank = table.find(Gear.AutoSellOrder, item.Rarity)
	if limit == nil or rank == nil or rank > limit or item.SetId or keep then
		return false
	end
	return not Gear.IsUpgrade(bag(profile).Equipped or {}, item)
end

function Gear.Grant(profile, stage, drop)
	local equipment = bag(profile)
	equipment.NextId = (equipment.NextId or 0) + 1
	local item = { Id = "g" .. equipment.NextId, Slot = drop.Slot, Rarity = drop.Rarity, Power = stage, SetId = drop.SetId, Roll = drop.Roll }
	if item.Slot == "Weapon" then -- no weapon pieces since the account weapon (2026-12-30): sold at once
		local gold = Gear.SellValue(item)
		profile.Season.Currencies.Gold += gold
		item.AutoSold = true
		return item, gold
	end
	if Gear.AutoSells(profile, item, drop.Keep) then
		local gold = Gear.SellValue(item)
		profile.Season.Currencies.Gold += gold
		item.AutoSold = true
		return item, gold
	end
	if #equipment.Inventory >= Gear.Cap(profile) then
		-- The bag never goes past its size (owner 2026-12-13 saw "56/50"). A lucky find / best upgrade still gets in:
		-- it takes the place of the weakest unlocked piece of the bag, which is sold. Everything else sells at once.
		local weakest, weakestAt, weakestPower = nil, nil, math.huge
		if drop.Keep then
			for index, other in ipairs(equipment.Inventory) do
				if not other.Locked then
					local power = Gear.ItemPower(other)
					if power < weakestPower then
						weakest, weakestAt, weakestPower = other, index, power
					end
				end
			end
		end
		if weakest and weakestPower < Gear.ItemPower(item) then
			table.remove(equipment.Inventory, weakestAt)
			profile.Season.Currencies.Gold += Gear.SellValue(weakest)
		else
			local gold = Gear.SellValue(item)
			profile.Season.Currencies.Gold += gold
			return item, gold
		end
	end
	table.insert(equipment.Inventory, item)
	return item, nil
end

-- Every empty worn slot takes the strongest fitting piece from the bag (Characters.Select: characters made before
-- drops were worn at once kept their pieces in the bag).
function Gear.FillEmpty(profile)
	local equipment = bag(profile)
	for _, slotName in ipairs(Config.SlotOrder) do
		if equipment.Equipped[slotName] == nil and slotName ~= "Weapon" then
			local best, bestValue = nil, -math.huge
			for _, item in ipairs(equipment.Inventory) do
				if Config.WornType[slotName] == item.Slot then
					local _, value = Gear.StatOf(item)
					if value > bestValue then
						best, bestValue = item, value
					end
				end
			end
			if best then
				Gear.Equip(profile, best.Id, slotName)
			end
		end
	end
end

-- A piece for a slot you wear nothing in goes straight on (owner 2026-11-28 playtest: new players never pressed
-- "Equip best" and fought with empty helmet, boots and shield slots). Stage drops call this (Progression.ApplyClear).
function Gear.WearIfEmpty(profile, item)
	local equipment = bag(profile)
	for _, slotName in ipairs(Config.SlotOrder) do
		if Config.WornType[slotName] == item.Slot and equipment.Equipped[slotName] == nil then
			return Gear.Equip(profile, item.Id, slotName)
		end
	end
	return false
end

local function findInBag(equipment, itemId)
	for index, item in ipairs(equipment.Inventory) do
		if item.Id == itemId then
			return index, item
		end
	end
	return nil
end

-- (2026-12-15, owner) runes and upgrades belong to the GEAR SLOT, not the piece: the piece that replaces a worn one
-- takes the slot's rune and upgrade level, and the piece taken off gets back whatever it carried before (old saves:
-- pieces in the bag can still hold a rune or upgrades from before, nothing is lost)
local function moveRune(from, to)
	if from and to and from ~= to and from.Rune then
		to.Rune, from.Rune = from.Rune, to.Rune
	end
	if from then
		from.RunePending = nil -- a roll waiting on the slot stays with the slot's piece
	end
end
Gear.MoveRune = moveRune

-- Upgrade levels move with the slot too (owner 2026-11-27: gold spent on gear keeps it growing): the piece that replaces
-- a worn one takes the higher upgrade level and the old piece keeps the lower one (usually 0, so it can be sold).
local function moveUpgrade(from, to)
	if from and to and from ~= to and (from.Upgrade or 0) > (to.Upgrade or 0) then
		to.Upgrade, from.Upgrade = from.Upgrade, to.Upgrade
		if (from.Upgrade or 0) == 0 then
			from.Upgrade = nil
		end
	end
end
Gear.MoveUpgrade = moveUpgrade

function Gear.Equip(profile, itemId, wornSlot)
	local equipment = bag(profile)
	local index, item = findInBag(equipment, itemId)
	if not index then
		return false, "NotFound"
	end
	if item.Slot == "Weapon" or wornSlot == "Weapon" then
		return false, "AccountWeapon" -- the Weapon slot always holds the account weapon
	end
	-- pick the worn slot: the one asked for (if it takes this type), a free one, else the weaker one
	local target
	if wornSlot ~= nil then
		if Config.WornType[wornSlot] ~= item.Slot then
			return false, "BadSlot"
		end
		target = wornSlot
	else
		local weakest, weakestValue
		for _, slotName in ipairs(Config.SlotOrder) do
			if Config.WornType[slotName] == item.Slot then
				local worn = equipment.Equipped[slotName]
				if not worn then
					target = slotName
					break
				end
				local _, value = Gear.StatOf(worn)
				if not weakest or value < weakestValue then
					weakest, weakestValue = slotName, value
				end
			end
		end
		target = target or weakest
	end
	if target == nil then
		return false, "BadSlot"
	end
	local previous = equipment.Equipped[target]
	table.remove(equipment.Inventory, index)
	equipment.Equipped[target] = item
	if previous then
		moveRune(previous, item)
		moveUpgrade(previous, item)
		table.insert(equipment.Inventory, previous)
	else
		Gear.TakeSlotKeep(equipment, target, item)
	end
	return true
end

-- A slot left empty keeps its rune and upgrades (equipment.SlotKeep[slot] = { Rune, Upgrade }) for the next piece worn there.
function Gear.TakeSlotKeep(equipment, slotName, item)
	local keep = equipment.SlotKeep and equipment.SlotKeep[slotName]
	if keep == nil then
		return
	end
	equipment.SlotKeep[slotName] = nil
	if next(equipment.SlotKeep) == nil then
		equipment.SlotKeep = nil
	end
	moveRune(keep, item)
	moveUpgrade(keep, item)
end

-- Wear the highest Item Power of every type: for each worn slot type (a type with two slots, rings, keeps the best two),
-- the best items from the worn gear and the bag are put on and the rest go back in the bag. Ties keep what is already
-- worn. Set bonuses are not counted, only Item Power. -> true, number of slots that changed
function Gear.EquipBest(profile)
	local equipment = bag(profile)
	local worn, spare = {}, {}
	for _, slotName in ipairs(Config.SlotOrder) do
		local item = equipment.Equipped[slotName]
		if item then
			worn[item.Id] = slotName
		end
	end
	local oldSlot = {}
	for slotName, item in pairs(equipment.Equipped) do
		oldSlot[slotName] = item
	end
	local pool = {}
	for _, item in pairs(equipment.Equipped) do
		table.insert(pool, item)
	end
	for _, item in ipairs(equipment.Inventory) do
		table.insert(pool, item)
	end
	local newEquipped, used = {}, {}
	local types = {}
	for _, slotName in ipairs(Config.SlotOrder) do
		local itemType = Config.WornType[slotName]
		if not types[itemType] then
			types[itemType] = {}
		end
		table.insert(types[itemType], slotName)
	end
	for itemType, slots in pairs(types) do
		if itemType == "Weapon" then -- the account weapon stays (Shared/Weapon)
			if oldSlot.Weapon then
				newEquipped.Weapon = oldSlot.Weapon
				used[oldSlot.Weapon.Id] = true
			end
			continue
		end
		local candidates = {}
		for _, item in ipairs(pool) do
			if item.Slot == itemType then
				table.insert(candidates, item)
			end
		end
		table.sort(candidates, function(a, b)
			-- compared without upgrade levels: the upgrades of the piece taken off move to the new one
			local pa, pb = select(2, Gear.BaseStat(a)), select(2, Gear.BaseStat(b))
			-- a set piece's second stat is worth something too (Config.SetEquipEdge)
			pa *= if a.SetId then Config.SetEquipEdge or 1 else 1
			pb *= if b.SetId then Config.SetEquipEdge or 1 else 1
			if pa ~= pb then
				return pa > pb
			end
			local wa, wb = worn[a.Id] ~= nil, worn[b.Id] ~= nil
			if wa ~= wb then
				return wa
			end
			return tostring(a.Id) < tostring(b.Id)
		end)
		for index, slotName in ipairs(slots) do
			local item = candidates[index]
			if item then
				-- an item already worn in one of this type's slots stays where it is
				newEquipped[slotName] = item
				used[item.Id] = true
			end
		end
		-- keep a worn item in its own slot when it is still among the chosen ones
		for _, slotName in ipairs(slots) do
			local current = oldSlot[slotName]
			if current and used[current.Id] and newEquipped[slotName] ~= current then
				for other, item in pairs(newEquipped) do
					if item == current and Config.WornType[other] == itemType then
						newEquipped[other] = newEquipped[slotName]
						newEquipped[slotName] = current
						break
					end
				end
			end
		end
	end
	for _, item in ipairs(equipment.Inventory) do
		if not used[item.Id] then
			table.insert(spare, item)
		end
	end
	for _, item in pairs(oldSlot) do
		if not used[item.Id] then
			table.insert(spare, item)
		end
	end
	local changed = 0
	for _, slotName in ipairs(Config.SlotOrder) do
		if newEquipped[slotName] ~= oldSlot[slotName] then
			changed += 1
			-- the piece taken off hands its rune to the one that took its place
			local old = oldSlot[slotName]
			if old and not used[old.Id] then
				if newEquipped[slotName] then
					moveRune(old, newEquipped[slotName])
					moveUpgrade(old, newEquipped[slotName])
				elseif old.Rune or (old.Upgrade or 0) > 0 then -- nothing goes on: the slot keeps them
					equipment.SlotKeep = equipment.SlotKeep or {}
					equipment.SlotKeep[slotName] = { Rune = old.Rune, Upgrade = old.Upgrade }
					old.Rune, old.Upgrade = nil, nil
				end
			elseif old == nil and newEquipped[slotName] then
				Gear.TakeSlotKeep(equipment, slotName, newEquipped[slotName])
			end
		end
	end
	equipment.Equipped = newEquipped
	equipment.Inventory = spare
	return true, changed
end

function Gear.Unequip(profile, slotName)
	if type(slotName) ~= "string" or Config.WornType[slotName] == nil then
		return false, "BadSlot"
	end
	local equipment = bag(profile)
	local item = equipment.Equipped[slotName]
	if not item then
		return false, "Empty"
	end
	if item.Account then
		return false, "AccountWeapon"
	end
	if #equipment.Inventory >= Gear.Cap(profile) then
		return false, "BagFull"
	end
	equipment.Equipped[slotName] = nil
	-- the slot keeps its rune and upgrades for the next piece (they belong to the slot)
	if item.Rune or (item.Upgrade or 0) > 0 then
		equipment.SlotKeep = equipment.SlotKeep or {}
		equipment.SlotKeep[slotName] = { Rune = item.Rune, Upgrade = item.Upgrade }
		item.Rune, item.Upgrade = nil, nil
	end
	item.RunePending = nil
	table.insert(equipment.Inventory, item)
	return true
end

-- Locked items (the star in the Bag and at the Merchant, owner 2026-12-01) are never sold, one by one or in bulk.
function Gear.SetLocked(profile, itemId, on)
	local equipment = bag(profile)
	local _, item = findInBag(equipment, itemId)
	if item == nil then
		for _, worn in pairs(equipment.Equipped or {}) do
			if worn.Id == itemId then
				item = worn
			end
		end
	end
	if item == nil then
		return false, "NotFound"
	end
	item.Locked = if on then true else nil
	return true, item.Locked == true
end

function Gear.Sell(profile, itemId)
	local equipment = bag(profile)
	local index, item = findInBag(equipment, itemId)
	if not index then
		return false, "NotFound"
	end
	if item.Locked then
		return false, "Locked"
	end
	local gold = Gear.SellValue(item)
	table.remove(equipment.Inventory, index)
	profile.Season.Currencies.Gold += gold
	return true, gold
end

-- Takes a piece out of the bag for good (feeding it to a mercenary): never a locked or a worn piece. Pays nothing.
function Gear.Take(profile, itemId)
	local equipment = bag(profile)
	local index, item = findInBag(equipment, itemId)
	if not index then
		return false, "NotFound"
	end
	if item.Locked then
		return false, "Locked"
	end
	table.remove(equipment.Inventory, index)
	return true, item
end

-- The Item Power of a normal piece for this stage: its most common rarity, roll 1 (as the bad-luck protection's par).
function Gear.ParPower(stage)
	local weights = Gear.RarityWeights(stage)
	local rarity, best = Config.Drop.Order[1], -1
	for _, id in ipairs(Config.Drop.Order) do
		if (weights[id] or 0) > best then
			rarity, best = id, weights[id] or 0
		end
	end
	return math.max(1, Gear.ItemPower({ Slot = Config.Types[1], Rarity = rarity, Power = math.max(1, stage), Roll = 1 }))
end

local function row(item, classId, cap)
	cap = cap or Config.Upgrade.MaxLevel
	local stat, value = Gear.StatOf(item)
	local setName
	if item.SetId then
		local def, loop = Gear.SetFor(item.SetId)
		setName = if loop > 1 then def.Name .. " " .. loop else def.Name
	end
	local cost = Gear.UpgradeCost(item, cap)
	local nextValue = nil
	if cost then
		local copy = table.clone(item)
		copy.Upgrade = (item.Upgrade or 0) + 1
		local _, v = Gear.StatOf(copy)
		nextValue = v
	end
	return {
		Id = item.Id, Slot = item.Slot, Rarity = item.Rarity, Name = Gear.Name(item, classId), Power = item.Power, Stat = stat, Value = value,
		ItemPower = Gear.ItemPower(item), StatText = Gear.FormatStat(stat, value), SecondText = if item.SetId then Gear.FormatStat(Gear.SecondOf(item)) else nil, SellValue = Gear.SellValue(item), SetId = item.SetId, SetName = setName, Locked = item.Locked == true,
		BaseValue = select(2, Gear.BaseStat(item)),
		Account = item.Account or nil, WeaponLevel = item.Level, -- the account weapon (Shared/Weapon)
		Roll = item.Roll or 1, Upgrade = item.Upgrade or 0, MaxUpgrade = cap, UpgradeCost = cost, NextValue = nextValue,
		Rune = if item.Rune then { Stat = item.Rune.Stat, Tier = item.Rune.Tier, Value = item.Rune.Value, Label = Runes.Label(item.Rune) } else nil,
		RunePending = if item.RunePending then { Stat = item.RunePending.Stat, Tier = item.RunePending.Tier, Value = item.RunePending.Value, Label = Runes.Label(item.RunePending) } else nil,
	}
end

Gear.Row = row

-- Every dungeon's set (in dungeon order), with how many of its pieces are worn; sets of dungeons not open yet are
-- listed too (so players see what is ahead), plus any old set the player still wears.
function Gear.Sets(profile)
	local equipment = bag(profile)
	local counts = Gear.SetCounts(equipment.Equipped)
	local list, listed = {}, {}
	local function add(setId, dungeon)
		local def, loop = Gear.SetFor(setId)
		local second = {}
		for _, slotName in ipairs(Config.SetSlots) do
			local stat = def.Second and def.Second[slotName]
			if stat then
				table.insert(second, slotName .. ": " .. Gear.StatLabel(stat))
			end
		end
		listed[setId] = true
		table.insert(list, {
			Id = setId,
			Name = if loop > 1 then def.Name .. " " .. loop else def.Name,
			Dungeon = dungeon and dungeon.Name,
			DungeonStage = dungeon and dungeon.Stage,
			Open = dungeon == nil or (profile.Season.HighestStage or 0) >= dungeon.Unlock,
			Worn = counts[setId] or 0,
			Need1 = Config.SetThresholds[1],
			Need2 = Config.SetThresholds[2],
			Bonus2 = Gear.DescribeMods(def.Bonus2),
			Bonus4 = Gear.DescribeMods(def.Bonus4),
			Second = table.concat(second, ", "),
		})
	end
	for _, dungeon in ipairs(require(script.Parent.Activities).Dungeons) do
		if dungeon.SetId and not listed[dungeon.SetId] then
			add(dungeon.SetId, dungeon)
		end
	end
	for setId in pairs(counts) do
		if not listed[setId] then
			add(setId, nil)
		end
	end
	return list
end

function Gear.MaxUpgrade(heroLevel)
	local cfg = Config.Upgrade
	local lc = cfg.LevelCap
	if not lc then
		return cfg.MaxLevel
	end
	return math.min(lc.Max, cfg.MaxLevel + math.max(0, (heroLevel or 1) - lc.From) // lc.Every)
end

function Gear.UpgradeCost(item, cap)
	local level = item.Upgrade or 0
	local cfg = Config.Upgrade
	if level >= (cap or cfg.MaxLevel) then
		return nil
	end
	local lateFrom = cfg.LateFrom or math.huge
	local early = math.min(level, lateFrom)
	local late = math.max(0, level - lateFrom)
	return math.floor(cfg.BaseCost * cfg.CostGrowth ^ early * (cfg.LateCostGrowth or cfg.CostGrowth) ^ late + cfg.PowerCost * item.Power)
end

function Gear.Upgrade(profile, itemId)
	local equipment = bag(profile)
	local item
	for _, worn in pairs(equipment.Equipped) do
		if worn.Id == itemId then
			item = worn
		end
	end
	if not item then
		-- (2026-12-15, owner) the Blacksmith upgrades a SLOT: only what you wear (the level moves to the next piece)
		return false, if findInBag(equipment, itemId) then "NotWorn" else "NotFound"
	end
	local cost = Gear.UpgradeCost(item, Gear.MaxUpgrade(profile.Season.Level))
	if not cost then
		return false, "MaxLevel"
	end
	local currencies = profile.Season.Currencies
	if currencies.Gold < cost then
		return false, "NoGold"
	end
	currencies.Gold -= cost
	item.Upgrade = (item.Upgrade or 0) + 1
	return true, item.Upgrade
end

-- Sell many bagged items at once. "Common": every Common item. "Worse": every item that
-- is no better than what is worn in its slot. Set pieces and upgraded items are never sold in bulk.
-- "All" (the Merchant's Sell all, owner 2026-12-01): everything in the bag that is not locked, sets and upgrades too.
-- Locked items are never sold by any mode.
function Gear.SellBulk(profile, mode)
	local rarities = { Common = true, Uncommon = true, Rare = true, Epic = true, Legendary = true }
	-- mode: one rarity, "Worse", or a list of rarities (the Merchant's ticked boxes)
	local wanted = {}
	if type(mode) == "table" then
		for _, id in ipairs(mode) do
			if not rarities[id] then
				return false, "BadMode"
			end
			wanted[id] = true
		end
		if next(wanted) == nil then
			return false, "BadMode"
		end
		mode = "List"
	elseif mode ~= "Worse" and mode ~= "All" and not rarities[mode] then
		return false, "BadMode"
	else
		wanted[mode] = true
	end
	local equipment = bag(profile)
	local kept, count, gold = {}, 0, 0
	for _, item in ipairs(equipment.Inventory) do
		local sell = false
		if item.Locked then
			sell = false
		elseif mode == "All" then
			sell = true
		elseif not item.SetId and (item.Upgrade or 0) == 0 then
			if mode ~= "Worse" then
				sell = wanted[item.Rarity] == true
			else
				local worn = Gear.Replaced(equipment.Equipped, item.Slot)
				if worn then
					local _, mine = Gear.StatOf(item)
					local _, theirs = Gear.StatOf(worn)
					sell = mine <= theirs
				end
			end
		end
		if sell then
			count += 1
			gold += Gear.SellValue(item)
		else
			table.insert(kept, item)
		end
	end
	equipment.Inventory = kept
	profile.Season.Currencies.Gold += gold
	return true, count, gold
end

function Gear.List(profile)
	local equipment = bag(profile)
	local classId = profile.Season and profile.Season.ClassId
	local result = { Equipped = {}, Inventory = {}, Cap = Gear.Cap(profile), BagCost = Gear.BagUpgradeCost(profile), BagStep = Config.BagStep, Sets = Gear.Sets(profile) }
	local cap = Gear.MaxUpgrade(profile.Season and profile.Season.Level)
	result.UpgradeCap = cap
	for slotName, item in pairs(equipment.Equipped) do
		result.Equipped[slotName] = row(item, classId, cap)
	end
	for _, item in ipairs(equipment.Inventory) do
		table.insert(result.Inventory, row(item, classId, cap))
	end
	-- strongest first, so upgrades are at the top left of the bag
	table.sort(result.Inventory, function(a, b)
		if a.ItemPower ~= b.ItemPower then
			return a.ItemPower > b.ItemPower
		end
		return a.Id < b.Id
	end)
	return result
end

return Gear
