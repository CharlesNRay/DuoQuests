-- Fuzz: calls what the server handlers call (shared game logic) thousands of times in random order with valid and
-- junk arguments on one played profile, and checks after every call that nothing errored, no currency went NaN,
-- infinite or negative, and the profile can still be saved (DataSafety). NaN / infinite numbers are not sent: the
-- server refuses them before any handler (Util/RemoteArgs).
-- Run: py -3 sync.py; cp runners/fuzz.luau .build/hl6/; cd .build/hl6; luau fuzz.luau -a [steps] [seed]
local ProfileTemplate = require("./ProfileTemplate")
local Progression = require("./Progression")
local Consumables = require("./Consumables")
local Wishing = require("./Wishing")
local WishConfig = require("./Config/Wishing")
local Gear = require("./Gear")
local Runes = require("./Runes")
local Economy = require("./Economy")
local Talents = require("./Talents")
local TalentTrees = require("./Config/TalentTrees")
local Market = require("./Market")
local PetGear = require("./PetGear")
local Pets = require("./Pets")
local PetConfig = require("./Config/Pets")
local Quests = require("./Quests")
local StageRewards = require("./StageRewards")
local Daily = require("./Daily")
local Activities = require("./Activities")
local Cosmetics = require("./Cosmetics")
local Premium = require("./Premium")
local PremiumConfig = require("./Config/Premium")
local SkillProgress = require("./SkillProgress")
local SkillUnlocks = require("./SkillUnlocks")
local Subclasses = require("./Subclasses")
local Abilities = require("./Config/Abilities")
local Characters = require("./Characters")
local DataSafety = require("./Util/DataSafety")
local Skills = require("./Skills")
local Passives = require("./Passives")
local TownLeisure = require("./TownLeisure")
local Errands = require("./Errands")
local World = require("./World")
local Tutorial = require("./Tutorial")
local Gifts = require("./Gifts")
local Paragon = require("./Paragon")
local Mercenaries = require("./Mercenaries")

local args = { ... }
local STEPS = tonumber(args[1]) or 20000
local SEED = tonumber(args[2]) or 7
-- standalone luau has no Random: a small LCG with the same two calls
local state = SEED
local rng = {}
function rng:NextNumber()
	state = (state * 1103515245 + 12345) % 2147483648
	return state / 2147483648
end
function rng:NextInteger(a, b)
	if b < a then
		return a
	end
	return a + math.floor(self:NextNumber() * (b - a + 1))
end
math.randomseed(SEED)

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

-- a played Warrior: level 60, frontier 80, rich, with gear, runes, items and pets
local profile = ProfileTemplate.New()
local function setup(p)
	Characters.Ensure(p)
	local ok, slot = Characters.Create(p, "Warrior")
	if ok then
		Characters.Select(p, slot)
	end
	p.Permanent.UnlockedClasses.Warrior = true
	p.Season.ClassId = "Warrior"
	ProfileTemplate.GrantClassStarters(p.Season, "Warrior")
	for _ = 1, 59 do
		Progression.AddXP(p.Season, Progression.XPToNext(p.Season.Level))
	end
	for _ = 1, 80 do
		Progression.ApplyClear(p, p.Season.HighestStage)
	end
	local c = p.Season.Currencies
	c.Gold += 1e12
	c.Shards += 1e6
	c.Wishstones = (c.Wishstones or 0) + 5000
	Premium.AddSunstones(p, 100000)
	for _, id in ipairs(Consumables.Order) do
		Consumables.Grant(p, id, 20)
	end
	for i = 1, 30 do
		local t = Gear.Types[(i - 1) % #Gear.Types + 1]
		Gear.Grant(p, 60 + i, { Slot = t, Rarity = if i % 3 == 0 then "Epic" else "Rare" })
	end
	for _, petId in ipairs(PetConfig.Order) do
		p.Permanent.Pets = p.Permanent.Pets or {}
		p.Permanent.Pets[petId] = true
	end
	for _ = 1, 20 do
		local stat, tier = Runes.Roll(80, math.random)
		if stat then
			Runes.Grant(p, stat, tier, 1)
		end
	end
end
setup(profile)

-- id pools: real ids plus junk
local JUNK = { nil, -1, 0, 0.5, 1, 2, 3, 99, 1e15, -1e15, "", "x", "Gold", string.rep("z", 300), true, false, {}, { 1, 2 }, { a = 1 } }
local function junk()
	return JUNK[rng:NextInteger(1, #JUNK + 1)] -- may be nil
end
local function keys(t)
	local out = {}
	for k in pairs(t or {}) do
		if type(k) == "string" then
			table.insert(out, k)
		end
	end
	table.sort(out)
	return out
end
local abilityIds = keys(Abilities)
local talentIds = {}
local function addNodes(nodes)
	for _, node in ipairs(nodes or {}) do
		if type(node) == "table" and type(node.Id) == "string" then
			table.insert(talentIds, node.Id)
		end
	end
end
for _, tree in pairs(TalentTrees.Classes or {}) do
	addNodes(tree.Nodes)
end
for _, tree in pairs(TalentTrees.Paths or {}) do
	addNodes(tree.Nodes)
end
if #talentIds == 0 then
	talentIds = { "x" }
end
local SLOTS = { "Helmet", "Amulet", "Armor", "Weapon", "Pants", "Ring1", "Ring2", "Boots" }
local function itemIds()
	local out = {}
	local eq = profile.Season.Equipment
	for _, item in ipairs(eq and eq.Inventory or {}) do
		table.insert(out, item.Id)
	end
	for _, item in pairs(eq and eq.Equipped or {}) do
		table.insert(out, item.Id)
	end
	if #out == 0 then
		out = { 1 }
	end
	return out
end
local function runeKeys()
	local out = {}
	for _, row in ipairs(Runes.List(profile) or {}) do
		table.insert(out, row.Key or Runes.Key(row.Stat, row.Tier))
	end
	if #out == 0 then
		out = { "Attack:Common" }
	end
	return out
end
local function some(pool)
	if rng:NextNumber() < 0.75 then
		return pick(pool)
	end
	return junk()
end
local premiumIds = {}
for _, item in ipairs(PremiumConfig.Items or {}) do
	table.insert(premiumIds, item.Id)
end
if #premiumIds == 0 then
	premiumIds = { "x" }
end
local CosmeticConfig = require("./Config/Cosmetics")
local cosmeticIds = {}
local function scan(t, depth)
	if depth > 3 or type(t) ~= "table" then
		return
	end
	if type(t.Id) == "string" and t.Cost then
		table.insert(cosmeticIds, t.Id)
	end
	for _, v in pairs(t) do
		scan(v, depth + 1)
	end
end
scan(CosmeticConfig, 0)
if #cosmeticIds == 0 then
	cosmeticIds = { "x" }
end
local crateIds = require("./Config/PetGear").CrateOrder
local subclassIds = keys(Subclasses.Defs)
local dungeonIds, expeditionIds = {}, {}
for _, d in ipairs(Activities.Dungeons) do
	table.insert(dungeonIds, d.Id)
end
for _, e in ipairs(Activities.Expeditions) do
	table.insert(expeditionIds, e.Id)
end
local spotIds = keys(World.TownSpots)
local tierIds = {}
for kind, tiers in pairs(WishConfig.Tiers) do
	for _, t in ipairs(tiers) do
		table.insert(tierIds, t.Id)
	end
end
local now = os.time()

local ACTIONS = {
	function() return "Buy", Consumables.Buy(profile, some(Consumables.Order), some({ 1, 5, 99 })) end,
	function() return "Use", Consumables.Use(profile, some(Consumables.Order), now, some(PetConfig.Order), rng:NextNumber() < 0.5) end,
	function() return "Wish", Wishing.Wish(profile, some({ "Pet", "Skill" }), some(tierIds), some({ "Ticket", "Currency" }), some({ 1, 10 }), math.random) end,
	function() return "Equip", Gear.Equip(profile, some(itemIds()), some(SLOTS)) end,
	function() return "EquipBest", Gear.EquipBest(profile) end,
	function() return "Unequip", Gear.Unequip(profile, some(SLOTS)) end,
	function() return "Sell", Gear.Sell(profile, some(itemIds())) end,
	function() return "SellBulk", Gear.SellBulk(profile, some({ "Common", "Rare", "Unlocked", "All" })) end,
	function() return "Upgrade", Gear.Upgrade(profile, some(itemIds())) end,
	function() return "UpgradeBag", Gear.UpgradeBag(profile) end,
	-- the account weapon (2026-12-30)
	function() require("./Weapon").GrantOre(profile.Season, some({ 0, 3, 50 })) return "WeaponOre", true end,
	function() return "WeaponLevelUp", require("./Weapon").LevelUp(profile, some({ 1, 5, "Max", 0, -1, "x", 1e9 })) end,
	function() return "WeaponSync", require("./Weapon").Sync(profile) ~= nil end,
	function() return "Carve", Runes.Carve(profile, some(itemIds()), some(runeKeys()), rng:NextNumber() < 0.5) end,
	function() return "RuneRoll", Runes.RollOnItem(profile, some(itemIds()), math.random) end,
	function() return "RuneChoose", Runes.ChooseRoll(profile, some(itemIds()), rng:NextNumber() < 0.5) end,
	function() return "Pouch", Runes.BuyPouch(profile, math.random) end,
	function() -- (2026-12-15) auto-sell settings: drops sell by rarity as they land
		profile.Permanent.AutoSell = { Gear = some({ "Common", "Uncommon", "Rare", "Epic", "Bogus" }), PetGear = some({ "Common", "Rare", "Epic" }) }
		return "AutoSell", true
	end,
	function() return "EquipBest", Gear.EquipBest(profile) end,
	function() return "LevelSlot", Economy.LevelSlot(profile, "Warrior", some({ 1, 2, 3, 4 })) end,
	function() return "LevelPassive", Economy.LevelPassiveSlot(profile, "Warrior", some({ 1, 2, 3 })) end,
	-- mercenaries (2026-12-14)
	function() return "MercEnsure", Mercenaries.Ensure(profile) ~= nil end,
	function() return "MercHire", Mercenaries.Hire(profile, some({ 1, 2, 3, 4, 5, 0, -1 }), now) end,
	function() return "MercRefresh", Mercenaries.Refresh(profile, now) end,
	function() return "MercDismiss", Mercenaries.Dismiss(profile, some(Mercenaries.State(profile).Order)) end,
	function()
		local ids = {}
		for _ = 1, rng:NextInteger(0, 4) do
			table.insert(ids, some(Mercenaries.State(profile).Order))
		end
		return "MercSetParty", Mercenaries.SetParty(profile, ids)
	end,
	function()
		local id = some(Mercenaries.State(profile).Order)
		local merc = Mercenaries.Get(profile, id)
		local ids = {}
		for skill in pairs(merc and merc.Owned or {}) do
			if #ids < 4 then
				table.insert(ids, skill)
			end
		end
		if rng:NextNumber() < 0.3 then
			ids[1] = some(Skills.AllSkills("Mage"))
		end
		return "MercLoadout", Mercenaries.SetLoadout(profile, id, ids)
	end,
	function() return "MercQuality", Mercenaries.RaiseQuality(profile, some(Mercenaries.State(profile).Order)) end,
	function()
		local list = {}
		for _ = 1, rng:NextInteger(0, 6) do
			table.insert(list, some(itemIds()))
		end
		return "MercFeed", Mercenaries.Feed(profile, some(Mercenaries.State(profile).Order), list)
	end,
	function() return "MercRank", Mercenaries.RankSkill(profile, some(Mercenaries.State(profile).Order), some(Skills.AllSkills("Cleric"))) end,
	function()
		local ids = {}
		for _ = 1, rng:NextInteger(0, 5) do
			table.insert(ids, some(Skills.AllSkills("Warrior")))
		end
		return "EquipSkills", Economy.Equip(profile, "Warrior", ids)
	end,
	function()
		local ids = {}
		for _ = 1, rng:NextInteger(0, 4) do
			table.insert(ids, some(Passives.Pool("Warrior")))
		end
		return "EquipPassives", Economy.EquipPassives(profile, "Warrior", ids)
	end,
	function() return "Unlock", Economy.UnlockAbilityWithPick(profile, "Warrior", some(abilityIds)) end,
	function() return "Spend", Talents.Spend(profile, some(talentIds), some({ 1, 2 })) end,
	function() return "Remove", Talents.Remove(profile, some(talentIds)) end,
	function() return "ResetT", Talents.Reset(profile) end,
	function() return "AutoT", Talents.AutoSpend(profile) end,
	function()
		local list = Market.Of(profile, now, 1)
		local ids = {}
		for _, row in ipairs(list and list.Items or list or {}) do
			if type(row) == "table" and row.Id then
				table.insert(ids, row.Id)
			end
		end
		return "Market", Market.Buy(profile, if #ids > 0 then some(ids) else junk(), now, 1)
	end,
	function() return "Crate", PetGear.BuyCrate(profile, some(crateIds)) end,
	function() return "Egg", PetGear.BuyEgg(profile, now) end,
	function() return "PetRank", Pets.RankUp(profile, some(PetConfig.Order)) end,
	function() return "PetBuy", Pets.BuyWithShards(profile, some(PetConfig.Order)) end,
	function() return "Condense", Pets.Condense(profile, some({ "Common", "Rare", "Epic", "Legendary" })) end,
	function() return "PetEquip", Pets.Equip(profile, some(PetConfig.Order)) end,
	function() return "PetEquip2", Pets.EquipSecond(profile, some(PetConfig.Order)) end,
	function() return "Quest", Quests.ClaimQuest(profile, some({ 1, 2, 3, 4 }), now) end,
	function() return "QuestBonus", Quests.ClaimBonus(profile, now) end,
	function() return "Weekly", Quests.ClaimWeekly(profile, some({ 1, 2, 3 }), now) end,
	function() return "Pass", Quests.ClaimPass(profile, some({ 1, 2, 5, 10, 30 }), some({ "Free", "Premium" })) end,
	function() return "PassAll", Quests.ClaimAllPass(profile) end,
	function() return "Stage", StageRewards.Claim(profile, some({ 10, 20, 30, 50, 80, 90 })) end,
	function() return "StageAll", StageRewards.ClaimAll(profile) end,
	function() return "Daily", Daily.Claim(profile, now) end,
	function() return "ExpStart", Activities.StartExpedition(profile, some(expeditionIds), now) end,
	function() return "ExpCollect", Activities.CollectExpedition(profile, now + rng:NextInteger(0, 90000)) end,
	function() return "CosBuy", Cosmetics.Buy(profile, some(cosmeticIds)) end,
	function() return "PremBuy", Premium.Buy(profile, some(premiumIds)) end,
	function() return "SkillRank", SkillProgress.RankUp(profile, some(abilityIds)) end,
	function() return "SkillUp", SkillProgress.Upgrade(profile, some(abilityIds)) end,
	function() return "SkillEat", SkillProgress.Consume(profile, some(abilityIds), some({ "All", "Common", "Rare" })) end,
	function() return "SkillStar", SkillProgress.StarUp(profile, some(abilityIds)) end,
	function() return "SkillSync", true, SkillUnlocks.Sync(profile) end,
	function() return "Path", Subclasses.Choose(profile, "Warrior", some(subclassIds)) end,
	function() return "Relic", TownLeisure.TakeRelic(profile, some(spotIds)) end,
	function() return "PetPlay", TownLeisure.PetPlay(profile, math.floor(now / 86400)) end,
	function() return "Errand", Errands.Interact(profile, some(spotIds), now, math.random) end,
	function() return "Tutorial", Tutorial.Advance(profile, junk()) end,
	-- Ascension (Shared/Paragon, 2026-12-06): a level-90 hero with some Ascension levels, junk stat ids / counts / tiers
	function()
		local season = profile.Season
		if rng:NextNumber() < 0.05 then
			season.Level = math.max(season.Level, Paragon.OpenLevel())
			season.Paragon = season.Paragon or { Level = 0, XP = 0 }
			season.Paragon.Level = math.max(season.Paragon.Level or 0, rng:NextInteger(0, 80)) -- levels only go up in play (lowering it here made spent > level)
		end
		return "ParaSpend", Paragon.Spend(season, some({ "Attack", "Health", "Defense", "Crit", "Haste", "Pet", "Nope", junk() }), some({ 1, 10, 999, -3, 0.5, "1e999", junk() }))
	end,
	function() return "ParaPick", Paragon.Pick(profile.Season, some({ 10, 20, 30, 40, 50, 60, 70, "10", junk() }), some({ 1, 2, 3, 4, 0, "1e999", junk() })) end,
	function() return "ParaAuto", Paragon.AutoSpend(profile.Season) end,
	function() return "ParaReset", Paragon.Reset(profile.Season) end,
	function() return "Clear", true, Progression.ApplyClear(profile, math.max(1, profile.Season.HighestStage - rng:NextInteger(0, 5))) end,
	function()
		local other = ProfileTemplate.New()
		return "Gift", Gifts.Give(profile, other, some(keys(Gifts.Giftable)), some({ 1, 3, 10 }), now)
	end,
}

local errors, problems = {}, {}
local counts = {}
local function finite(n)
	return type(n) == "number" and n == n and n > -math.huge and n < math.huge
end
local function checkProfile(label)
	for name, v in pairs(profile.Season.Currencies) do
		if type(v) == "number" and (not finite(v) or v < 0) then
			return ("%s: Currencies.%s = %s"):format(label, name, tostring(v))
		end
	end
	local stash = profile.Season.Stash or {}
	for name, v in pairs(stash) do
		if type(v) == "number" and (not finite(v) or v < 0) then
			return ("%s: Stash.%s = %s"):format(label, name, tostring(v))
		end
	end
	local para = profile.Season.Paragon
	if para and para.Spent then
		local total = 0
		for id, n in pairs(para.Spent) do
			if not finite(n) or n < 0 or n ~= math.floor(n) then
				return ("%s: Paragon.Spent.%s = %s"):format(label, tostring(id), tostring(n))
			end
			total += n
		end
		if total > (para.Level or 0) then
			return ("%s: Paragon spent %d > level %d"):format(label, total, para.Level or 0)
		end
	end
	local prem = profile.Permanent.Premium
	if prem and type(prem.Sunstones) == "number" and (not finite(prem.Sunstones) or prem.Sunstones < 0) then
		return label .. ": Sunstones = " .. tostring(prem.Sunstones)
	end
	return nil
end

for step = 1, STEPS do
	local i = rng:NextInteger(1, #ACTIONS)
	local ok, label, result = pcall(ACTIONS[i])
	if not ok then
		local msg = tostring(label):gsub("^.-:%d+: ", "")
		local where = tostring(label):match("^(.-:%d+):") or "?"
		local key = where .. " " .. msg
		if not errors[key] then
			errors[key] = { Count = 0, Step = step, Action = i }
		end
		errors[key].Count += 1
	else
		counts[label] = (counts[label] or 0) + (if result then 1 else 0)
		local bad = checkProfile(label)
		if bad and not problems[bad] then
			problems[bad] = step
			print("PROBLEM step " .. step .. " " .. bad)
		end
	end
	if step % 10 == 0 then -- often: a gappy table can fill up and look fine again later (season pass claims did)
		local issues = DataSafety.Problems(profile, 5)
		for _, issue in ipairs(issues) do
			if not problems[issue] then
				problems[issue] = step
				print("UNSAVABLE step " .. step .. " " .. issue)
			end
		end
	end
	if step % 2000 == 0 then
		-- top up so actions keep doing something
		profile.Season.Currencies.Gold = math.max(profile.Season.Currencies.Gold, 1e11)
	end
end

print(("FUZZ steps=%d seed=%d"):format(STEPS, SEED))
local names = keys(counts)
local line = {}
for _, n in ipairs(names) do
	table.insert(line, n .. "=" .. counts[n])
end
print("OK-RESULTS " .. table.concat(line, " "))
local errKeys = keys(errors)
for _, k in ipairs(errKeys) do
	print(("ERROR x%d (first step %d, action %d): %s"):format(errors[k].Count, errors[k].Step, errors[k].Action, k))
end
print(("FUZZ done: %d distinct errors, %d problems, size %d"):format(#errKeys, (function() local n = 0 for _ in pairs(problems) do n += 1 end return n end)(), DataSafety.Size(profile)))
