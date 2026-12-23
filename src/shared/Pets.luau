--[[
	Pets (ModuleScript)
	Location: ReplicatedStorage > Shared > Pets

	Rules for owning, equipping, levelling and applying pets. Pure functions.
	The data lives in Config/Pets. Each action returns true, or false plus a
	reason, and changes NOTHING when it fails.

	  Pets.MaxLevel
	  Pets.LevelCap(profile)                the owner's current level: a pet never goes above it
	  Pets.Level(profile, petId)            -> level (1 if never levelled)
	  Pets.Active(profile)                  -> petId, level   or nil
	  Pets.Mods(petId, level)               -> list of { Stat, Mode, Value } for StatCalc
	  Pets.Describe(petId, level)           -> short text, e.g. "+5% Max Health"
	  Pets.GrantForClear(profile, stage)    -> list of pet ids newly received
	  Pets.Equip(profile, petId)            first free slot, else replaces the last slot; reasons: "UnknownPet", "NotOwned"
	  Pets.Unequip(profile, petId)          takes a worn pet off (both slots can be empty); reason "NotEquipped"
	  Pets.SetFavorite / IsFavorite         the favorite mark (Permanent.PetFavorites), listed after the worn pets
	  Pets.Rank / Pets.Copies / Pets.AddDuplicate / Pets.RankUp   duplicates bank as copies; the player ranks a pet up by hand
	  Pets.Shards / BuyWithShards / Condense   copies beyond max rank become rarity shards; 30 buy a pet, 10 condense into the next rarity
	  Pets.Collection(profile)              -> { Points, Percent, Mods }  a small permanent stat bonus for the pets you have collected and ranked
	  Pets.SkillId(petId)                   the pet's own skill (cast by its owner; level = rank)
	  Pets.List(profile)                    -> rows for the UI (owned or not)

	The equipped pet is Permanent.ActivePet when it is still owned; when it was never set, the first owned pet in Config
	order, so a new player is never petless. ActivePet = "" means the player took every pet off on purpose.
]]

local Config = require(script.Parent.Config.Pets)

local Pets = {}

Pets.MaxLevel = Config.MaxLevel
Pets.Defs = Config.Defs
Pets.Order = Config.Order

local STAT_LABELS = { MaxHealth = "Max Health", Attack = "Attack", Defense = "Defense", CritChance = "Crit Chance", AttackSpeed = "Attack Speed", CritMultiplier = "Crit Damage", Haste = "Haste" }

-- Pet levels, pet XP and the equipped pet belong to the ACCOUNT (Permanent), so pets carry across seasons. Older saves kept
-- them in Season; the first call folds them in (keeping the higher level).
local function account(profile)
	local perm = profile.Permanent
	perm.PetLevels = perm.PetLevels or {}
	perm.PetXP = perm.PetXP or {}
	local season = profile.Season
	if season.PetLevels and next(season.PetLevels) ~= nil then
		for petId, level in pairs(season.PetLevels) do
			if (perm.PetLevels[petId] or 1) < level then
				perm.PetLevels[petId] = level
				perm.PetXP[petId] = (season.PetXP or {})[petId] or 0
			end
		end
		season.PetLevels = {}
		season.PetXP = {}
	end
	if season.ActivePet ~= nil then
		perm.ActivePet = perm.ActivePet or season.ActivePet
		season.ActivePet = nil
	end
	return perm
end
Pets.Account = account

-- A pet can never be above its owner's current level
function Pets.LevelCap(profile)
	return math.clamp((profile.Season and profile.Season.Level) or 1, 1, Config.MaxLevel)
end

function Pets.Level(profile, petId)
	local levels = account(profile).PetLevels
	return math.min(math.clamp(levels[petId] or 1, 1, Config.MaxLevel), Pets.LevelCap(profile))
end

local function owned(profile, petId)
	return profile.Permanent.Pets ~= nil and profile.Permanent.Pets[petId] == true
end

-- Rank comes from duplicate pulls (permanent). Owning a pet is rank 1.
function Pets.Rank(profile, petId)
	local ranks = profile.Permanent.PetRanks or {}
	return math.clamp(ranks[petId] or 1, 1, Config.MaxRank)
end

function Pets.Active(profile)
	local active = account(profile).ActivePet
	if active == "" then
		return nil -- the player took every pet off on purpose (Pets.Unequip): no fallback to "the first pet you own"
	end
	if type(active) == "string" and Config.Defs[active] and owned(profile, active) then
		return active, Pets.Level(profile, active), Pets.Rank(profile, active)
	end
	for _, petId in ipairs(Config.Order) do
		if owned(profile, petId) then
			return petId, Pets.Level(profile, petId), Pets.Rank(profile, petId)
		end
	end
	return nil
end

-- What a pet's rank multiplies its stats and its strike + skill power by (2026-12-15): (1 + RankGrowth[rarity]) per rank above 1
function Pets.RankMult(rarity, rank)
	local growth = Config.RankGrowth and Config.RankGrowth[rarity] or 0
	return (1 + growth) ^ (math.clamp(math.floor(rank or 1), 1, Config.MaxRank) - 1)
end

-- What the pet's strike and skill hit / heal / shield for, against the plain ability numbers: its Power x its rank
function Pets.SkillPower(petId, rank)
	local def = Config.Defs[petId]
	if def == nil then
		return 1
	end
	local power = def.SkillPower or ((def.Power or 1) * (if def.Role == "Damage" then Config.DamageRolePower or 1 else 1))
	return power * Pets.RankMult(def.Rarity, rank)
end

-- What the pet's plain strike hits for (2026-12-19): StrikePower x its Power x its rank, or its explicit SkillPower
function Pets.StrikePower(petId, rank)
	local def = Config.Defs[petId]
	if def == nil then
		return 1
	end
	local power = def.SkillPower or ((def.Power or 1) * (Config.StrikePower or 1))
	return power * Pets.RankMult(def.Rarity, rank)
end

-- "Damage", "Tank" or "Support" (Config/Pets Role); nil for an unknown pet
function Pets.Role(petId)
	local def = petId and Config.Defs[petId]
	return def and def.Role
end

-- One stat line of a pet at a level and rank: { Stat, Mode, Value }
local function statValue(def, entry, level, rank)
	local unit = Config.StatUnits[entry.Stat]
	-- damage pets' stats x DamageRoleStatPower (2026-12-23): back some of the worth their hits lost, without the hits
	local role = if def.Role == "Damage" then Config.DamageRoleStatPower or 1 else 1
	local scale = (Config.RarityMult[def.Rarity] or 1) * (def.Power or 1) * role * entry.Share * Pets.RankMult(def.Rarity, rank)
	return unit.Base * scale + unit.PerLevel * scale * (math.clamp(level or 1, 1, Config.MaxLevel) - 1)
end

function Pets.Mods(petId, level, rank)
	local def = Config.Defs[petId]
	if def == nil then
		return {}
	end
	local mods = {}
	for _, entry in ipairs(def.Stats) do
		table.insert(mods, { Stat = entry.Stat, Mode = Config.StatUnits[entry.Stat].Mode, Value = statValue(def, entry, level, rank) })
	end
	return mods
end

-- The id of the pet's own skill (an ability in Config/Abilities), or nil
function Pets.SkillId(petId)
	local def = Config.Defs[petId]
	return if def and def.Skill then "Pet_" .. petId else nil
end

function Pets.Describe(petId, level, rank)
	local def = Config.Defs[petId]
	if def == nil then
		return ""
	end
	local parts = {}
	for _, mod in ipairs(Pets.Mods(petId, level, rank)) do
		local label = STAT_LABELS[mod.Stat] or mod.Stat
		if mod.Mode == "Mul" or mod.Stat == "CritChance" or mod.Stat == "CritMultiplier" or mod.Stat == "Haste" then
			table.insert(parts, ("+%.1f%% %s"):format(mod.Value * 100, label))
		else
			table.insert(parts, ("+%d %s"):format(math.floor(mod.Value + 0.5), label))
		end
	end
	return table.concat(parts, ", ")
end

-- Copies still needed to take a pet from its rank to max rank (counting the ones already banked)
function Pets.CopiesWanted(profile, petId)
	local need = 0
	for rank = Pets.Rank(profile, petId), Config.MaxRank - 1 do
		need += Config.RankCost[rank]
	end
	return math.max(0, need - ((profile.Permanent.PetCopies or {})[petId] or 0))
end

local function addShards(profile, rarity, amount)
	profile.Permanent.PetShards = profile.Permanent.PetShards or {}
	profile.Permanent.PetShards[rarity] = (profile.Permanent.PetShards[rarity] or 0) + amount
	return profile.Permanent.PetShards[rarity]
end

-- A duplicate pull of a pet you own is banked as a COPY for ranking it up. Once the banked copies cover every rank up
-- to max, each extra duplicate becomes a PET SHARD of the pet's rarity. Returns "Copy", copiesNow  or  "Shard", shardsNow.
function Pets.AddDuplicate(profile, petId)
	if Pets.CopiesWanted(profile, petId) <= 0 then
		local def = Config.Defs[petId]
		return "Shard", addShards(profile, def.Rarity, 1)
	end
	profile.Permanent.PetCopies = profile.Permanent.PetCopies or {}
	local copies = (profile.Permanent.PetCopies[petId] or 0) + 1
	profile.Permanent.PetCopies[petId] = copies
	return "Copy", copies
end

-- Food for a pet at its cap: the XP fills Permanent.PetFoodOverflow and every Config.FoodOverflow.XPPerShard pays one
-- shard of the pet's rarity. Returns shards gained now, the bar's progress (0..XPPerShard) and the rarity.
function Pets.OverflowFood(profile, petId, xp)
	local def = Config.Defs[petId]
	local per = Config.FoodOverflow.XPPerShard
	local bar = (profile.Permanent.PetFoodOverflow or 0) + math.max(0, xp or 0)
	local shards = bar // per
	bar -= shards * per
	profile.Permanent.PetFoodOverflow = bar
	if shards > 0 then
		addShards(profile, def.Rarity, shards)
	end
	return shards, bar, def.Rarity
end

-- Shards of each rarity: { Common = n, Rare = n, Epic = n, Legendary = n }
function Pets.Shards(profile)
	local out = {}
	for _, rarity in ipairs(Config.Shards.Order) do
		out[rarity] = (profile.Permanent.PetShards or {})[rarity] or 0
	end
	return out
end

-- Spend PetCost shards of the pet's rarity on that pet. Only pets from the Wishing Tree can be bought.
-- Reasons: "UnknownPet", "NotBuyable", "NotEnoughShards", "PetMaxed" (nothing more it could use)
function Pets.BuyWithShards(profile, petId)
	local def = type(petId) == "string" and Config.Defs[petId] or nil
	if def == nil then
		return false, "UnknownPet"
	end
	if def.Wish ~= true then
		return false, "NotBuyable"
	end
	local shards = profile.Permanent.PetShards or {}
	if (shards[def.Rarity] or 0) < Config.Shards.PetCost then
		return false, "NotEnoughShards"
	end
	profile.Permanent.Pets = profile.Permanent.Pets or {}
	if profile.Permanent.Pets[petId] then
		if Pets.CopiesWanted(profile, petId) <= 0 then
			return false, "PetMaxed"
		end
		profile.Permanent.PetCopies = profile.Permanent.PetCopies or {}
		profile.Permanent.PetCopies[petId] = (profile.Permanent.PetCopies[petId] or 0) + 1
	else
		profile.Permanent.Pets[petId] = true
	end
	shards[def.Rarity] -= Config.Shards.PetCost
	profile.Permanent.PetShards = shards
	return true
end

-- Condense CondenseCost shards of one rarity into one shard of the next. rarity = "Common" | "Rare" | "Epic" | "All"
-- ("All" sweeps upward: commons into rares, then rares (including the new ones) into epics, and so on).
-- Returns true, { Made = { Rare = n, ... } }  or  false, "NothingToCondense" / "UnknownRarity"
function Pets.Condense(profile, rarity)
	local order = Config.Shards.Order
	local from = {}
	if rarity == "All" then
		for index = 1, #order - 1 do
			table.insert(from, index)
		end
	else
		local index = table.find(order, rarity)
		if index == nil or index >= #order then
			return false, "UnknownRarity"
		end
		from = { index }
	end
	profile.Permanent.PetShards = profile.Permanent.PetShards or {}
	local shards = profile.Permanent.PetShards
	local made, any = {}, false
	for _, index in ipairs(from) do
		local low, high = order[index], order[index + 1]
		local batches = math.floor((shards[low] or 0) / Config.Shards.CondenseCost)
		if batches > 0 then
			shards[low] -= batches * Config.Shards.CondenseCost
			shards[high] = (shards[high] or 0) + batches
			made[high] = (made[high] or 0) + batches
			any = true
		end
	end
	if not any then
		return false, "NothingToCondense"
	end
	return true, { Made = made }
end

-- The permanent bonus for collecting: { Points, Percent, Mods = { { Stat, Mode, Value } } }
function Pets.Collection(profile)
	local points = 0
	for petId, have in pairs(profile.Permanent.Pets or {}) do
		local def = have and Config.Defs[petId]
		if def then
			points += (Config.Collection.Points[def.Rarity] or 1) * Pets.Rank(profile, petId)
		end
	end
	local value = points * Config.Collection.PerPoint
	local mods = {}
	if value > 0 then
		for _, stat in ipairs(Config.Collection.Stats) do
			table.insert(mods, { Stat = stat, Mode = "Mul", Value = value })
		end
	end
	-- Paragon levels (earned past the level cap, Shared/Paragon): the points the player spent (Source = "Paragon")
	for _, mod in ipairs(require(script.Parent.Paragon).Mods(profile.Season)) do
		table.insert(mods, mod)
	end
	-- the skill collection (every owned skill's levels, Shared/SkillProgress) rides along here: this list reaches every place
	-- a hero's stats are built (live fights, ghosts, the hero sheet, mercs following their owner)
	for _, mod in ipairs(require(script.Parent.SkillProgress).Collection(profile.Season).Mods) do
		table.insert(mods, mod)
	end
	-- equipped pet gear (unlocked slots only) rides along here too
	for _, mod in ipairs(require(script.Parent.PetGear).Mods(profile)) do
		table.insert(mods, mod)
	end
	-- the guild's permanent combat upgrades ride along here: this list is already applied at every place a hero's stats are built
	local guild = profile.Permanent.GuildBuffs
	if guild and guild.Mods then
		for _, mod in ipairs(guild.Mods) do
			table.insert(mods, mod)
		end
	end
	return { Points = points, Percent = value * 100, Mods = mods }
end

function Pets.Copies(profile, petId)
	return (profile.Permanent.PetCopies or {})[petId] or 0
end

function Pets.RankCost(rank)
	return Config.RankCost[rank]
end

-- Spend banked copies on the next rank. Reasons: "UnknownPet", "NotOwned", "MaxRank", "NotEnoughCopies"
function Pets.RankUp(profile, petId)
	if type(petId) ~= "string" or Config.Defs[petId] == nil then
		return false, "UnknownPet"
	end
	if not owned(profile, petId) then
		return false, "NotOwned"
	end
	local rank = Pets.Rank(profile, petId)
	if rank >= Config.MaxRank then
		return false, "MaxRank"
	end
	local cost = Config.RankCost[rank]
	local copies = Pets.Copies(profile, petId)
	if copies < cost then
		return false, "NotEnoughCopies"
	end
	profile.Permanent.PetCopies[petId] = copies - cost
	profile.Permanent.PetRanks = profile.Permanent.PetRanks or {}
	profile.Permanent.PetRanks[petId] = rank + 1
	return true, rank + 1
end

function Pets.GrantForClear(profile, stage)
	profile.Permanent.Pets = profile.Permanent.Pets or {}
	local gained = {}
	for _, petId in ipairs(Config.Order) do
		local def = Config.Defs[petId]
		if def.UnlockStage ~= nil and stage >= def.UnlockStage and not profile.Permanent.Pets[petId] then
			profile.Permanent.Pets[petId] = true
			table.insert(gained, petId)
		end
	end
	return gained
end

-- Equip a pet (owner 2026-12-12): it goes to the first free slot (slot 1 = the main pet, slot 2 = the second pet when the
-- player has that slot). With every slot taken it replaces the LAST slot (slot 2, or slot 1 when there is only one).
-- Equipping a pet that is already worn does nothing. Returns true, slot.
function Pets.Equip(profile, petId)
	if type(petId) ~= "string" or Config.Defs[petId] == nil then
		return false, "UnknownPet"
	end
	if not owned(profile, petId) then
		return false, "NotOwned"
	end
	local acc = account(profile)
	local main = Pets.Active(profile)
	local second = Pets.Second(profile)
	if petId == main then
		return true, 1
	elseif petId == second then
		return true, 2
	end
	if main == nil then
		acc.ActivePet = petId
		return true, 1
	end
	if Pets.HasSecondSlot(profile) then
		acc.SecondPet = petId -- the free second slot, or the replaced last slot
		return true, 2
	end
	acc.ActivePet = petId
	acc.SecondPet = nil
	return true, 1
end

-- Take a worn pet off. Taking the main pet off moves the second pet up, so the slots stay packed; both can be empty.
function Pets.Unequip(profile, petId)
	if type(petId) ~= "string" then
		return false, "UnknownPet"
	end
	local acc = account(profile)
	local main = Pets.Active(profile)
	local second = Pets.Second(profile)
	if petId == main then
		acc.ActivePet = second or ""
		acc.SecondPet = nil
		return true
	elseif petId == second then
		acc.SecondPet = nil
		return true
	end
	return false, "NotEquipped"
end

-- Favorites (owner 2026-12-12): a mark the player sets; they list right after the worn pets.
function Pets.IsFavorite(profile, petId)
	local favs = account(profile).PetFavorites
	return favs ~= nil and favs[petId] == true
end

function Pets.SetFavorite(profile, petId, on)
	if type(petId) ~= "string" or Config.Defs[petId] == nil then
		return false, "UnknownPet"
	end
	if not owned(profile, petId) then
		return false, "NotOwned"
	end
	local acc = account(profile)
	acc.PetFavorites = acc.PetFavorites or {}
	acc.PetFavorites[petId] = if on == true then true else nil
	return true
end

-- Second pet slot (VIP perk PetSlots): a support pet. Its stat bonuses count like the main pet's,
-- but only the main pet fights and uses its skill. A Beastmaster (path of the active character) gets the slot
-- without VIP and its second pet fights too (Pets.SecondFights; StatCalc adds its strike and skill).
local Passes = require(script.Parent.Passes)
function Pets.SecondFights(profile)
	local season = profile.Season
	local subclassId = season and season.Subclasses and season.Subclasses[season.ClassId]
	return subclassId ~= nil and require(script.Parent.Subclasses).SecondPetFights(subclassId)
end

function Pets.HasSecondSlot(profile)
	return (Passes.Perks(profile).PetSlots or 0) >= 1 or Pets.SecondFights(profile)
end

function Pets.Second(profile)
	if not Pets.HasSecondSlot(profile) then
		return nil
	end
	local id = account(profile).SecondPet
	if type(id) ~= "string" or Config.Defs[id] == nil or not owned(profile, id) or id == (Pets.Active(profile)) then
		return nil
	end
	return id, Pets.Level(profile, id), Pets.Rank(profile, id)
end

-- petId nil (or "") empties the slot
function Pets.EquipSecond(profile, petId)
	if not Pets.HasSecondSlot(profile) then
		return false, "NeedVIP"
	end
	if petId == nil or petId == "" then
		account(profile).SecondPet = nil
		return true
	end
	if type(petId) ~= "string" or Config.Defs[petId] == nil then
		return false, "UnknownPet"
	end
	if not owned(profile, petId) then
		return false, "NotOwned"
	end
	if petId == (Pets.Active(profile)) then
		return false, "AlreadyMain"
	end
	account(profile).SecondPet = petId
	return true
end

-- the second pet's stat bonuses (empty when there is none)
function Pets.SecondMods(profile)
	local id, level, rank = Pets.Second(profile)
	if id == nil then
		return {}
	end
	return Pets.Mods(id, level, rank)
end

-- Pet XP: pets level up from pet food and from fighting (see Progression). XP to go from level L to L+1
-- is Config.XPPerLevel * L. XP is kept in Season.PetXP[petId], the level in Season.PetLevels[petId].
local EconomyConfig = require(script.Parent.Config.Economy)
function Pets.XPToNext(level)
	return math.floor(Config.XPFactor * (EconomyConfig.XPBase + EconomyConfig.XPCurve * level ^ EconomyConfig.XPPower) * EconomyConfig.XPNumber)
end

function Pets.AddXP(profile, petId, amount)
	if type(petId) ~= "string" or Config.Defs[petId] == nil then
		return false, "UnknownPet"
	end
	if not owned(profile, petId) then
		return false, "NotOwned"
	end
	local season = account(profile)
	local level = Pets.Level(profile, petId)
	local cap = Pets.LevelCap(profile)
	if level >= cap then
		return false, "MaxLevel" -- at the owner's level: it waits until the hero levels up
	end
	local xp = (season.PetXP[petId] or 0) + math.max(0, amount or 0)
	local gained = 0
	while level < cap and xp >= Pets.XPToNext(level) do
		xp -= Pets.XPToNext(level)
		level += 1
		gained += 1
	end
	if level >= cap then
		xp = 0
	end
	season.PetXP[petId] = xp
	season.PetLevels[petId] = level
	return true, gained
end

function Pets.List(profile)
	local activeId = Pets.Active(profile)
	local secondId = Pets.Second(profile)
	local rows = {}
	for _, petId in ipairs(Config.Order) do
		local def = Config.Defs[petId]
		local level = Pets.Level(profile, petId)
		local rank = Pets.Rank(profile, petId)
		table.insert(rows, {
			Id = petId,
			Name = def.DisplayName,
			Rarity = def.Rarity,
			Owned = owned(profile, petId),
			UnlockStage = def.UnlockStage,
			Wish = def.Wish == true,
			Look = def.Look,
			Level = level,
			MaxLevel = Pets.LevelCap(profile),
			Active = petId == activeId,
			Slot = if petId == activeId then 1 elseif petId == secondId then 2 else nil, -- worn in slot 1 / 2
			Favorite = Pets.IsFavorite(profile, petId),
			Text = Pets.Describe(petId, level, rank),
			Rank = rank,
			MaxRank = Config.MaxRank,
			Copies = Pets.Copies(profile, petId),
			Wanted = Pets.CopiesWanted(profile, petId),
			RankCost = Config.RankCost[rank],
			Skill = def.Skill and { Id = Pets.SkillId(petId), Name = def.Skill.Name, Text = def.Skill.Text } or nil,
		})
	end
	return rows
end

return Pets
