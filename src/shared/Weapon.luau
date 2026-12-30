--[[
	Weapon (ModuleScript): the account weapon (Config/Weapon, docs/ACCOUNT_WEAPON.md). Pure functions.

	Permanent.Weapon = { Level = n }          the account's weapon level (1..)
	Season.Equipment.Equipped.Weapon          the hero's copy: an item with Account = true, kept in step by Weapon.Sync
	                                          (its Id, Rune, RunePending and Upgrade belong to the hero's Weapon slot)
	Season.WeaponFloor                        old saves: the base Attack of the weapon a hero wore before, so nobody got
	                                          weaker; the weapon never shows less until its level passes it
	Season.Stash.WeaponOre                    ore (a stash item of the hero that found it)

	  Weapon.Level(profile)                 -> the account level
	  Weapon.Effective(profile)             -> the level this hero uses: min(account level, hero level)
	  Weapon.PowerAt(level) / MultAt(level) / RarityAt(level)
	  Weapon.Name(classId)                  -> "Heirloom Blade"
	  Weapon.Cost(level)                    -> ore to go from level to level + 1
	  Weapon.Sync(profile)                  migrates old saves, writes the hero's Weapon item. Safe to call any time.
	  Weapon.LevelUp(profile, n | "Max")    -> true, levels, ore   | false, "BadArgs" | "AtCap" | "NoOre"
	  Weapon.Imprints(classId)              -> the four imprints of that form
	  Weapon.Mods(profile, classId)         -> { { Stat, Mode, Value } } imprints open at the hero's weapon level (ExtraMods)
	  Weapon.Ore(season) / Weapon.GrantOre(season, n)
	  Weapon.OreForStage(stage, isBoss)     -> ore for a new frontier stage
	  Weapon.OreForLevel(level)             -> ore for reaching a hero level (Progression.AddXP)
	  Weapon.OreForFloors(dungeonStage, floors)
	  Weapon.Info(profile)                  -> the UI view
]]

local Config = require(script.Parent.Config.Weapon)
local GearConfig = require(script.Parent.Config.Gear)

local Weapon = {}

local function curve(anchors, x)
	if x <= anchors[1][1] then
		return anchors[1][2]
	end
	for i = 1, #anchors - 1 do
		local a, b = anchors[i], anchors[i + 1]
		if x <= b[1] then
			return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1])
		end
	end
	local a, b = anchors[#anchors - 1], anchors[#anchors]
	return b[2] + (b[2] - a[2]) / (b[1] - a[1]) * (x - b[1])
end

function Weapon.PowerAt(level)
	return curve(Config.PowerAnchors, math.max(1, level))
end

function Weapon.MultAt(level)
	return curve(Config.MultAnchors, math.max(1, level))
end

function Weapon.RarityAt(level)
	local rarity = Config.Rarity[1][2]
	for _, step in ipairs(Config.Rarity) do
		if level >= step[1] then
			rarity = step[2]
		end
	end
	return rarity
end

function Weapon.Name(classId)
	return Config.NamePrefix .. " " .. (GearConfig.ClassWeaponNoun[classId or ""] or "Weapon")
end

function Weapon.Cost(level)
	return Config.Cost.Base + level // Config.Cost.Every
end

local function state(profile)
	local perm = profile.Permanent
	if perm == nil then
		return { Level = 1 }
	end
	perm.Weapon = perm.Weapon or { Level = 1 }
	perm.Weapon.Level = math.max(1, math.floor(tonumber(perm.Weapon.Level) or 1))
	return perm.Weapon
end

function Weapon.Level(profile)
	return state(profile).Level
end

function Weapon.Effective(profile)
	return math.max(1, math.min(Weapon.Level(profile), profile.Season and profile.Season.Level or 1))
end

-- base Attack of the weapon at a level (no upgrades, roll 1)
local function attackAt(level)
	local slot = GearConfig.Slots.Weapon
	return (slot.Base + slot.PerStage * Weapon.PowerAt(level)) * Weapon.MultAt(level)
end
Weapon.AttackAt = attackAt

function Weapon.Ore(season)
	return season and season.Stash and season.Stash.WeaponOre or 0
end

function Weapon.GrantOre(season, n)
	if type(n) ~= "number" or n ~= n or n == math.huge then
		return 0
	end
	n = math.floor(n)
	if n <= 0 or type(season) ~= "table" then
		return 0
	end
	season.Stash = season.Stash or {}
	season.Stash.WeaponOre = (season.Stash.WeaponOre or 0) + n
	return n
end

function Weapon.OreForStage(stage, isBoss)
	local o = Config.Ore
	local n = o.NewStage.Base + (if o.NewStage.Every then stage // o.NewStage.Every else 0)
	if isBoss then
		n += o.Boss.Base + stage // o.Boss.Every
	end
	return n
end

function Weapon.OreForLevel(level)
	local l = Config.Ore.LevelUp
	return l.Base + level // l.Every
end

function Weapon.OreForFloors(dungeonStage, floors)
	local f = Config.Ore.Floor
	return math.max(0, floors) * (f.Base + (dungeonStage or 1) // f.Every)
end

-- Old saves (before 2026-12-30): the worn weapon becomes the account weapon (it keeps the slot's rune and upgrades),
-- its base Attack is kept as a floor and raises the account level as far as this hero's level allows; weapons in the
-- bag are sold.
local function migrate(profile, equipment)
	local season = profile.Season
	local s = state(profile)
	local worn = equipment.Equipped.Weapon
	local Gear = require(script.Parent.Gear)
	if worn and not worn.Account then
		local _, base = Gear.BaseStat(worn)
		local heroLevel = season.Level or 1
		local level = 1
		while level < heroLevel and attackAt(level) < base do
			level += 1
		end
		s.Level = math.max(s.Level, level)
		if attackAt(math.min(s.Level, heroLevel)) < base then
			season.WeaponFloor = math.max(season.WeaponFloor or 0, base)
		end
		worn.SetId, worn.Locked = nil, nil
	end
	local kept = {}
	for _, item in ipairs(equipment.Inventory) do
		if item.Slot == "Weapon" then
			season.Currencies.Gold += Gear.SellValue(item)
		else
			table.insert(kept, item)
		end
	end
	if #kept ~= #equipment.Inventory then
		equipment.Inventory = kept
	end
end

function Weapon.Sync(profile)
	local season = profile.Season
	if season == nil then
		return nil
	end
	season.Equipment = season.Equipment or {}
	local equipment = season.Equipment
	equipment.Equipped = equipment.Equipped or {}
	equipment.Inventory = equipment.Inventory or {}
	season.Currencies = season.Currencies or { Gold = 0 }
	season.Currencies.Gold = season.Currencies.Gold or 0
	migrate(profile, equipment)
	local item = equipment.Equipped.Weapon
	if item == nil then
		equipment.NextId = (equipment.NextId or 0) + 1
		item = { Id = "g" .. equipment.NextId, Slot = "Weapon" }
		equipment.Equipped.Weapon = item
		require(script.Parent.Gear).TakeSlotKeep(equipment, "Weapon", item)
	end
	local level = Weapon.Effective(profile)
	local mult = Weapon.MultAt(level)
	local power = Weapon.PowerAt(level)
	local floor = season.WeaponFloor
	if floor then
		local slot = GearConfig.Slots.Weapon
		local floorPower = (floor / mult - slot.Base) / slot.PerStage
		if floorPower > power then
			power = math.ceil(floorPower)
		else
			season.WeaponFloor = nil -- the weapon passed the old one
		end
	end
	item.Slot = "Weapon"
	item.Account = true
	item.Rarity = Weapon.RarityAt(level)
	item.Mult = math.floor(mult * 1000 + 0.5) / 1000
	item.Power = math.max(1, math.floor(power + 0.5)) -- whole numbers: the UI prints it with %d
	item.Roll = nil
	item.SetId = nil
	item.Level = level
	return item
end

-- spend ore: n levels or "Max" (as many as ore and the hero's level allow)
function Weapon.LevelUp(profile, n)
	local season = profile.Season
	if season == nil then
		return false, "BadArgs"
	end
	local want
	if n == "Max" then
		want = math.huge
	elseif type(n) == "number" and n == n and n >= 1 and n <= 1000 then
		want = math.floor(n)
	else
		return false, "BadArgs"
	end
	local s = state(profile)
	local cap = season.Level or 1
	if s.Level >= cap then
		return false, "AtCap"
	end
	local ore = Weapon.Ore(season)
	local levels, spent = 0, 0
	while levels < want and s.Level < cap do
		local cost = Weapon.Cost(s.Level)
		if ore - spent < cost then
			break
		end
		spent += cost
		s.Level += 1
		levels += 1
	end
	if levels == 0 then
		return false, "NoOre"
	end
	season.Stash.WeaponOre = ore - spent
	Weapon.Sync(profile)
	return true, levels, spent
end

function Weapon.Imprints(classId)
	return Config.Imprints[classId or ""] or {}
end

function Weapon.Mods(profile, classId)
	local mods = {}
	local level = Weapon.Effective(profile)
	for _, imprint in ipairs(Weapon.Imprints(classId or (profile.Season and profile.Season.ClassId))) do
		if level >= imprint.Level then
			for _, mod in ipairs(imprint.Mods) do
				table.insert(mods, { Stat = mod.Stat, Mode = mod.Mode, Value = mod.Value, Source = "Weapon" })
			end
		end
	end
	return mods
end

local LABELS = {
	MaxHealth = "health", AttackSpeed = "attack speed", CritChance = "crit chance", CritMultiplier = "crit damage",
	HealingDealt = "healing done", MagicalDamageDealt = "magic damage", Lifesteal = "lifesteal", MinionPower = "minion power",
	OpeningStrike = "damage on your first hit on each enemy", DotDamage = "damage over time (poison, bleed, burn)",
	ExecuteDamage = "damage to foes under 35% health", ControlDamage = "damage to stunned, frozen, chilled or snared foes",
	DebuffedDamage = "damage to foes with a debuff", WoundedAttack = "damage while you are under half health",
	Reflect = "of damage taken thrown back at the attacker",
}

local function pct(v)
	local r = math.floor(math.abs(v) * 1000 + 0.5) / 10
	return if r == math.floor(r) then tostring(math.floor(r)) else tostring(r)
end

function Weapon.ModText(mod)
	if mod.Stat == "DamageTaken" then
		return ("-%s%% damage taken"):format(pct(mod.Value))
	elseif mod.Stat == "Haste" then
		return ("Skills recharge %s%% faster"):format(pct(mod.Value))
	end
	return ("+%s%% %s"):format(pct(mod.Value), LABELS[mod.Stat] or mod.Stat)
end

function Weapon.Info(profile)
	local season = profile.Season or {}
	local level = Weapon.Level(profile)
	local effective = Weapon.Effective(profile)
	local imprints = {}
	for _, imprint in ipairs(Weapon.Imprints(season.ClassId)) do
		local parts = {}
		for _, mod in ipairs(imprint.Mods) do
			table.insert(parts, Weapon.ModText(mod))
		end
		table.insert(imprints, { Level = imprint.Level, Name = imprint.Name, Icon = imprint.Icon, Text = table.concat(parts, ", "), Open = effective >= imprint.Level })
	end
	local slot = GearConfig.Slots.Weapon
	local item = season.Equipment and season.Equipment.Equipped and season.Equipment.Equipped.Weapon
	local attack = item and select(2, require(script.Parent.Gear).StatOf(item)) or attackAt(effective)
	local nextAttack = if level < (season.Level or 1) then attackAt(math.min(level + 1, season.Level or 1)) * (if item then require(script.Parent.Gear).UpgradeMult(item.Upgrade) else 1) else nil
	if nextAttack and nextAttack < attack then
		nextAttack = attack -- an old weapon's floor still holds
	end
	return {
		Name = Weapon.Name(season.ClassId),
		Level = level,
		Effective = effective,
		HeroLevel = season.Level or 1,
		Rarity = Weapon.RarityAt(effective),
		Ore = Weapon.Ore(season),
		Cost = if level < (season.Level or 1) then Weapon.Cost(level) else nil,
		Attack = attack,
		NextAttack = nextAttack,
		Floor = season.WeaponFloor,
		Stat = slot.Stat,
		Imprints = imprints,
	}
end

return Weapon
