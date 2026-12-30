-- Class balance study: an auto-player per class path to a goal level (gear, pets, skills, wishing included), solo or with a partner (see PARTNER).
local m = {
	ProfileTemplate = require("./ProfileTemplate"), StageRunner = require("./StageRunner"), Skills = require("./Skills"), Economy = require("./Economy"),
	Classes = require("./Config/Classes"), Wishing = require("./Wishing"), SkillProgress = require("./SkillProgress"), Subclasses = require("./Subclasses"),
	Gear = require("./Gear"), Pets = require("./Pets"), PetConfig = require("./Config/Pets"), SubclassConfig = require("./Config/Subclasses"),
	Party = require("./Party"), Offline = require("./Offline"), Progression = require("./Progression"), Abilities = require("./Config/Abilities"), Passives = require("./Passives"), PassiveConfig = require("./Config/Passives"),
	PetGear = require("./PetGear"), PetGearConfig = require("./Config/PetGear"), Consumables = require("./Consumables"),
	Runes = require("./Runes"), Paragon = require("./Paragon"), RunesConfig = require("./Config/Runes"),
	Activities = require("./Activities"), Bosses = require("./Bosses"), BossCfg = require("./Config/Bosses"), TableUtil = require("./Util/TableUtil"),
	Talents = require("./Talents"), Mercenaries = require("./Mercenaries"), DataSafety = require("./Util/DataSafety"), Stages = require("./Stages"), Bonds = require("./Bonds"), Tides = require("./Tides"), TideMatch = require("./Combat/TideMatch"),
}
local ARGS = require("./cfg")
local MODE = ARGS[4] or "full"
local COMBOS = ARGS[7] ~= false -- the bot wears full combos (cfg entry 7 = false: the old level-only bot, for comparison)
-- who fights next to the tested hero (the game is played in pairs):
--   "solo"       nobody (the old behaviour; a real lone player always has the companion)
--   "companion"  the starter ghost the server gives a one-player party (Party.SyncCompanion), plus party ultimates
--   <Class>      a second auto-played hero of that class (always plays "full"), plus party ultimates; ARGS[6] = its path
local PARTNER = ARGS[5] or "solo"
local PARTNER_PATH = ARGS[6]
-- seats in a fight (the server fills the empty ones with companions)
local SEATS = ARGS[7] or m.Party.SEATS
local doGear = not (MODE == "lazy" or MODE == "nogear")
local doSkill = not (MODE == "lazy" or MODE == "noskill")
local doPet = not (MODE == "lazy" or MODE == "nopet")
local weekWear -- { sum of wear, frontier wins } since the last WEEK line
local doGold = not (MODE == "lazy" or MODE == "nogold")
local doTalent = not (MODE == "lazy" or MODE == "notalent") -- level-up talent points (2026-11-23)
-- mercenaries (2026-12-14): hire better ones from the daily board, raise quality, rank skills. Mode "nomerc" keeps the
-- free starters as they are (lazy too).
local doMerc = not (MODE == "lazy" or MODE == "nomerc" or MODE == "nogold")
-- mode "tides" = full, with the season 2 mechanic Elemental Tides on (Tides.SimClock: week 1 starts at game hour 0);
-- env TIDEATTUNE (ARGS.TideAttune) = best | none | void: how the bot attunes skills
local TIDES = MODE == "tides"
-- mode "casual" = full, but the player is online CASUAL_ONLINE seconds a day and away the rest: each day ends with the
-- real away pay (Offline.Estimate: gold, XP, shards) and away loot (Party.AwayLoot). H in RESULT is then calendar hours.
local CASUAL = MODE == "casual"
local CASUAL_ONLINE = (ARGS.OnlineHours or 0.5) * 3600 -- ONLINEH env in abl.sh (default 30 min)
local SEASON_DAYS = ARGS.Days -- DAYS env in abl.sh: mode casual stops after this many calendar days (a season is 28)
local lcg = 12345
local function rand() lcg = (lcg * 1103515245 + 12345) % 2147483648 return lcg / 2147483648 end

local RARITY_SCORE = { Common = 1, Rare = 2, Epic = 3, Legendary = 4 }
-- PETSEASON (2026-12-06, owner: can a Legendary be maxed in a season?): every pet wish the bot makes, by source
local petPulls = { Ticket = 0, Currency = 0 }
do
	local wish = m.Wishing.Wish
	m.Wishing.Wish = function(profile, kind, tierId, pay, count, r)
		local ok, a, b2 = wish(profile, kind, tierId, pay, count, r)
		if ok and kind == "Pet" then petPulls[pay] = (petPulls[pay] or 0) + (count or 1) end
		return ok, a, b2
	end
end
-- SKILLCOPIES (2026-12-28, skill stars): copies won per kind of result, printed with the METRIC lines
local skillGot = { New = 0, Copy = 0, Excess = 0 }
local SKILLSTARS = 0 -- stars bought with shards
do
	local receive = m.SkillProgress.Receive
	m.SkillProgress.Receive = function(season, id, rarity)
		local got, amount = receive(season, id, rarity)
		skillGot[got] = (skillGot[got] or 0) + 1
		return got, amount
	end
end
-- wish tickets (tutorial, bosses, Pet Store eggs): each ticket buys one wish on the best tier unlocked (2026-11-19)
local function spendTickets(profile)
	for _, kind in ipairs({ "Pet" }) do -- (skill wishes retired 2026-12-28)
		if kind == "Pet" and doPet then
			for _ = 1, 200 do
				local pick
				for _, tier in ipairs(m.Wishing.Info(profile, kind).Tiers) do
					if tier.Unlocked then pick = tier end
				end
				if pick == nil or not m.Wishing.Wish(profile, kind, pick.Id, "Ticket", 1, rand) then break end
			end
		end
	end
end
-- pets (2026-11-19): wear the best pet gear in every open slot, sell spare pieces, feed all pet food to the active pet
local RARITY_RANK = { Common = 1, Rare = 2, Epic = 3, Legendary = 4 }
local function petScore(piece) return (RARITY_RANK[piece.Rarity] or 0) * 100 + (piece.Value or 0) * 1000 end
local function petCare(profile)
	if not doPet then return end
	local petId = m.Pets.Active(profile)
	if petId == nil then return end
	for _, food in ipairs({ "GrandPetFood", "PetFood" }) do
		for _ = 1, 100 do
			if not m.Consumables.Use(profile, food, 0, petId) then break end
		end
	end
	local g = profile.Permanent.PetGear
	if g == nil then return end
	local open = m.PetGear.Slots(profile)
	for slot = 1, open do
		local kind = m.PetGearConfig.Kinds[slot]
		local best, bestScore = nil, (g.Equipped[kind] and petScore(g.Equipped[kind])) or -1
		for _, piece in ipairs(g.Bag) do
			if piece.Kind == kind and petScore(piece) > bestScore then best, bestScore = piece, petScore(piece) end
		end
		if best then m.PetGear.Equip(profile, best.Id) end
	end
	-- the bag holds 30: sell everything that is not better than what is worn
	for i = #g.Bag, 1, -1 do
		local piece = g.Bag[i]
		local worn = g.Equipped[piece.Kind]
		if worn and petScore(piece) <= petScore(worn) then m.PetGear.Sell(profile, piece.Id) end
	end
end
local function wishAll(profile)
	-- every Wishstone goes to pet wishes (skill wishes retired 2026-12-28: skills unlock with progress)
	local start = profile.Season.Currencies.Wishstones or 0
	for _, kind in ipairs({ "Pet" }) do
		if not doPet then
			profile.Season.Currencies.Wishstones = 0 -- simply not spent on progress
			continue
		end
		local budget = start
		local spentTotal = 0
		for _ = 1, 200 do
			local info = m.Wishing.Info(profile, kind)
			local pick
			for _, tier in ipairs(info.Tiers) do
				if tier.Unlocked and info.Currency >= tier.Cost and spentTotal + tier.Cost <= math.max(budget, 0) + (if kind == "Skill" then info.Currency else 0) then pick = tier end
			end
			if pick == nil then break end
			local before = info.Currency
			if not m.Wishing.Wish(profile, kind, pick.Id, "Currency", 1, rand) then break end
			spentTotal += before - m.Wishing.Info(profile, kind).Currency
		end
	end
	-- Skill stars (2026-12-28): Skill Shards on the bar's skills, the cheapest next star first
	if doSkill then
		for _ = 1, 100 do
			local best, bestCost
			for _, abilityId in ipairs(profile.Season.Loadouts[profile.Season.ClassId] or {}) do
				local info = profile.Season.OwnedAbilities[abilityId] and m.SkillProgress.Get(profile.Season, abilityId)
				if info and info.CanStar and (bestCost == nil or info.StarCost < bestCost) then best, bestCost = abilityId, info.StarCost end
			end
			if not best or not m.SkillProgress.StarUp(profile, best) then break end
			SKILLSTARS += 1
		end
	end
	-- Skill Tomes (2026-12-16): each on the lowest skill of the bar that is below the hero's level
	if doSkill then
		for _ = 1, 500 do
			local low, lowRank
			for _, abilityId in ipairs(profile.Season.Loadouts[profile.Season.ClassId] or {}) do
				local info = profile.Season.OwnedAbilities[abilityId] and m.SkillProgress.Get(profile.Season, abilityId)
				if info and info.CanTome and (lowRank == nil or info.Rank < lowRank) then low, lowRank = abilityId, info.Rank end
			end
			if not low or not m.SkillProgress.UseTome(profile, low) then break end
		end
	end
	local best, bestScore, second, secondScore = nil, -1, nil, -1
	for petId in pairs(if doPet then (profile.Permanent.Pets or {}) else {}) do
		local n = 0 while m.Pets.RankUp(profile, petId) do n += 1 if n > 50 then error("pet rankup loop") end end
		local def = m.PetConfig.Defs[petId]
		local score = RARITY_SCORE[def.Rarity] * 10 * (def.Power or 1) + m.Pets.Rank(profile, petId)
		if score > bestScore then
			second, secondScore = best, bestScore
			best, bestScore = petId, score
		elseif score > secondScore then
			second, secondScore = petId, score
		end
	end
	if best then m.Pets.Equip(profile, best) end
	if second and m.Pets.HasSecondSlot(profile) then m.Pets.EquipSecond(profile, second) end -- Beastmaster (or VIP)
end
local function spend(profile, classId)
	local sub = m.Subclasses.Current(profile, classId)
	local _ = sub -- (skills unlock with progress since 2026-12-28: Progression.ApplyClear -> SkillUnlocks.Sync)
	wishAll(profile)
end
-- Dungeons (2026-12-02: the only source of set pieces): the 3 daily keys go to the hardest open dungeon whose
-- Stage is ~8 under the frontier (else the first open one), then the bag is worn with "Equip best".
local DUNGEON_RUNS = { Runs = 0, Full = 0, Pieces = 0 }
local function runDungeons(profile, team, seed, clock)
	local pick = nil
	for _, d in ipairs(m.Activities.Dungeons) do
		-- the hardest open dungeon a few stages under the frontier (a pair wins a dungeon ~8 stages past its Stage)
		if m.Activities.Unlocked(profile, d) and (pick == nil or (d.Stage <= profile.Season.HighestStage - 8 and d.Stage > pick.Stage)) then
			pick = d
		end
	end
	if not pick then
		return
	end
	local now = 1700000000 + math.floor(clock)
	for k = 1, 3 do
		local before = 0
		for _, item in ipairs(profile.Season.Equipment.Inventory) do
			if item.SetId then before += 1 end
		end
		local ok, result = m.Activities.RunDungeon(profile, team, pick.Id, seed * 7 + k, now, false)
		if not ok then
			break
		end
		DUNGEON_RUNS.Runs += 1
		if result.Full then DUNGEON_RUNS.Full += 1 end
		local after = 0
		for _, item in ipairs(profile.Season.Equipment.Inventory) do
			if item.SetId then after += 1 end
		end
		DUNGEON_RUNS.Pieces += math.max(0, after - before)
	end
	m.Gear.EquipBest(profile)
end

local function equipBest(profile, classId)
	-- like a player: wear the owned skills with the highest level first (rank + tier), pool order breaks ties
	local owned = {}
	local sub = m.Subclasses.Current(profile, classId)
	for order, id in ipairs(m.Skills.Pool(classId, sub)) do
		if profile.Season.OwnedAbilities[id] then table.insert(owned, { Id = id, Level = m.SkillProgress.Level(profile.Season, id), Order = order }) end
	end
	table.sort(owned, function(a, b) if a.Level ~= b.Level then return a.Level > b.Level end return a.Order > b.Order end)
	local best = {}
	-- like a player who knows their role: the healer keeps Heal and the tank keeps Taunt (2026-11-22: with working
	-- finishers the combo-first pick pushed them out, and Cleric/Warrior teams fell behind)
	-- and a Cleric keeps Blessing (the party's +25% attack: a Cleric squad without it was ~16 stages behind at L40)
	local owns = profile.Season.OwnedAbilities
	local keepList = ({ Cleric = { "Heal", "Blessing" }, Warrior = { "Taunt", "IronSkin" } })[classId] or {} -- Warrior without Iron Skin: ~6 stages behind at L40
	local usable = {}
	for _, id in ipairs(m.Skills.Pool(classId, sub)) do usable[id] = true end
	for _, id in ipairs(keepList) do
		if owns[id] and usable[id] then table.insert(best, id) end -- a path may close it (Berserker: Taunt)
	end
	-- interrupts (2026-12-04, Config/BossMoves): like a player, keep one skill that breaks boss wind-ups
	local hasInterrupt = false
	for _, id in ipairs(best) do
		if m.Abilities[id].Interrupts then hasInterrupt = true end
	end
	if not hasInterrupt then
		for _, o in ipairs(owned) do
			local def = m.Abilities[o.Id]
			local yes = def.Interrupts == true
			for _, e in ipairs(def.Effects) do
				if e.Type == "ApplyStatus" and (e.Status == "Stunned" or e.Status == "Frozen") and e.Target ~= "Self" then yes = true end
			end
			if yes then table.insert(best, o.Id) break end
		end
	end
	local keep = keepList[1]
	-- combos (2026-11-19): like a player who reads the skill text, wear an owned finisher with its owned builders first
	-- (builders in the first slots so the layers go on before the finisher fires), then fill the rest by level
	if COMBOS then
		local bestCombo, bestScore = nil, -1
		for _, f in ipairs(owned) do
			local consume = nil
			for _, e in ipairs(m.Abilities[f.Id].Effects) do if e.Consume then consume = e.Consume.Status end end
			if consume then
				local builders, score = {}, f.Level
				for _, b in ipairs(owned) do
					if b.Id ~= f.Id and not table.find(best, b.Id) and #builders < m.Skills.SLOTS - 1 - #best then
						for _, e in ipairs(m.Abilities[b.Id].Effects) do
							if e.Type == "ApplyStatus" and e.Status == consume then table.insert(builders, b.Id) score += b.Level break end
						end
					end
				end
				if #builders > 0 and score > bestScore then
					bestCombo, bestScore = builders, score
					table.insert(bestCombo, f.Id)
				end
			end
		end
		for _, id in ipairs(bestCombo or {}) do if not table.find(best, id) then table.insert(best, id) end end
	end
	for i = 1, #owned do
		if #best >= m.Skills.SLOTS then break end
		if not table.find(best, owned[i].Id) then table.insert(best, owned[i].Id) end
	end
	m.Economy.Equip(profile, classId, best)
	-- passives (2026-11-29, path split): like a player, the path's own passives first, then the class's combat ones
	local slots = m.Passives.SlotsAt(profile.Season.HighestStage)
	if slots > 0 then
		local pick = {}
		for _, id in ipairs(if sub then m.Subclasses.PassiveIds(sub) else {}) do
			if #pick < slots then table.insert(pick, id) end
		end
		for _, id in ipairs(m.Passives.Pool(classId, sub)) do
			local def = m.PassiveConfig.Defs[id]
			if #pick < slots and not table.find(pick, id) and def and (def.Category == "Damage" or def.Category == "Defense" or def.Category == "Healing") and m.Passives.IsUnlocked(id, profile.Season.HighestStage) then
				table.insert(pick, id)
			end
		end
		m.Economy.EquipPassives(profile, classId, pick)
	end
end
local function equipGear(profile)
	-- the account weapon (2026-12-30): spend all Weapon Ore
	local Weapon = require("./Weapon")
	Weapon.LevelUp(profile, "Max")
	Weapon.Sync(profile)
	m.Gear.EquipBest(profile) -- the real "Equip best" button
	local eq = profile.Season.Equipment
	for i = #eq.Inventory, 1, -1 do m.Gear.Sell(profile, eq.Inventory[i].Id) end
end

-- runes (2026-11-22): carve the best runes onto worn pieces that have none or a lower tier
local function runeCare(profile)
	for _, item in pairs(profile.Season.Equipment.Equipped) do
		local list = m.Runes.List(profile)
		local best = list[1]
		if not best then return end
		local have = item.Rune and m.Runes.TierRank(item.Rune.Tier) or 0
		if m.Runes.TierRank(best.Tier) > have then
			m.Runes.Carve(profile, item.Id, best.Key, false)
		end
	end
end

-- run fn with every upgrade switched on (the partner hero always plays "full", whatever MODE tests on the main hero)
local function asFull(fn)
	local g, s, p, o = doGear, doSkill, doPet, doGold
	doGear, doSkill, doPet, doGold = true, true, true, true
	fn()
	doGear, doSkill, doPet, doGold = g, s, p, o
end

local LAZY = MODE == "lazy"
-- GOLD ledger (2026-11-27): where the tested hero's gold comes from and goes, per level band
local LEDGER = nil -- { Profile, Bands = { [band] = { Earn, Sell, Pet, Rune, Slot, Gear, Other, Hours, Bank } } }
local function bandOf(level)
	return if level >= 100 then 100 else (level // 20) * 20
end
local function gnote(profile, key, amount)
	if LEDGER and LEDGER.Profile == profile and amount ~= 0 then
		local b = bandOf(profile.Season.Level)
		local row = LEDGER.Bands[b] or { Earn = 0, Sell = 0, Pet = 0, Rune = 0, Slot = 0, Gear = 0, Other = 0, Hours = 0, Bank = 0, Peak = 0 }
		LEDGER.Bands[b] = row
		row[key] += amount
	end
end
local SMART = ARGS.Bot ~= "simple"
local function goldSpend(profile, classId, now, skipCore)
	-- half the gold trains skill slots, half upgrades worn gear (cheapest first), like a player using the Trainer and the Blacksmith
	local cur = profile.Season.Currencies
	local budget = cur.Gold
	-- rune rolls at the Rune Carver (2026-12-01, gold rolls replaced pouches): up to a tenth of the gold, on the worn piece
	-- with the weakest rune; keep the new one when its rarity is at least as good
	if doGear then
		local runeBudget, spent = budget * 0.1, 0
		local rank = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 }
		for _ = 1, 20 do
			local cost = m.Runes.RollCost(profile)
			if spent + cost > runeBudget then break end
			local weakest, weakRank = nil, math.huge
			for _, item in pairs(profile.Season.Equipment.Equipped) do
				local r = if item.Rune and item.Rune.Value then rank[item.Rune.Tier] or 0 else 0
				if r < weakRank then weakest, weakRank = item, r end
			end
			if not weakest or weakRank >= 5 then break end
			local ok, data = m.Runes.RollOnItem(profile, weakest.Id, rand)
			if not ok then break end
			spent += cost
			m.Runes.ChooseRoll(profile, weakest.Id, (rank[data.Pending.Tier] or 0) >= weakRank)
		end
		gnote(profile, "Rune", budget - cur.Gold)
		budget = cur.Gold
	end
	for _ = 1, if skipCore then 0 else 60 do
		local did = false
		-- (2026-12-16) gold levels the cheapest bar skill below the hero's level (slot levels are gone; "Slot" in the ledger)
		local bestSkill, bestCost
		for _, abilityId in ipairs(if doSkill then (profile.Season.Loadouts[classId] or {}) else {}) do
			local info = profile.Season.OwnedAbilities[abilityId] and m.SkillProgress.Get(profile.Season, abilityId)
			if info and info.Rank < info.Cap and info.GoldCost and (bestCost == nil or info.GoldCost < bestCost) then
				bestSkill, bestCost = abilityId, info.GoldCost
			end
		end
		if bestSkill and cur.Gold >= bestCost and cur.Gold - bestCost >= budget * 0.5 - 0 then
			local before = cur.Gold
			if m.SkillProgress.LevelUpGold(profile, bestSkill) then did = true end
			gnote(profile, "Slot", before - cur.Gold)
		end
		local bestItem, bestUp
		for _, item in pairs(profile.Season.Equipment.Equipped) do
			local c = m.Gear.UpgradeCost(item, m.Gear.MaxUpgrade(profile.Season.Level))
			if c and (bestUp == nil or c < bestUp) then bestItem, bestUp = item, c end
		end
		if bestItem and cur.Gold >= bestUp then
			local before = cur.Gold
			if m.Gear.Upgrade(profile, bestItem.Id) then did = true end
			gnote(profile, "Gear", before - cur.Gold)
		end
		if not did then break end
	end
	-- the Pet Store after upgrades (2026-11-27: a player upgrades worn gear first): up to half of what is left on eggs (3 a day) and crates
	if doPet then
		budget = cur.Gold
		-- save for the cheapest worn-gear upgrade first; the Pet Store gets half of what is above that
		local reserve = 0
		if doGear then
			for _, item in pairs(profile.Season.Equipment.Equipped) do
				local c = m.Gear.UpgradeCost(item, m.Gear.MaxUpgrade(profile.Season.Level))
				if c and (reserve == 0 or c < reserve) then reserve = c end
			end
		end
		local petBudget = math.max(0, budget - reserve) * 0.5
		local spent = 0
		while spent < petBudget and m.PetGear.EggsLeft(profile, now) > 0 and m.PetGear.EggPrice(profile.Season.HighestStage) <= petBudget - spent do
			local ok, price = m.PetGear.BuyEgg(profile, now)
			if not ok then break end
			spent += price
		end
		if m.PetGear.Slots(profile) > 0 then
			for _ = 1, 10 do
				local price = m.PetGear.CratePrice("PetCrate", profile.Season.HighestStage)
				if spent + price > petBudget or not m.PetGear.BuyCrate(profile, "PetCrate", rand) then break end
				spent += price
			end
		end
		gnote(profile, "Pet", budget - cur.Gold)
		budget = cur.Gold
	end
end
-- Mercenaries, once per gold spend (a player visiting the captain now and then): keep one merc per role
-- (tank, healer, damage), hire a board offer that beats the one holding its role, then spend part of the gold on
-- quality and skill ranks of the three in the party.
local MERC_RANK = { Common = 1, Rare = 2, Epic = 3, Legendary = 4 }
local function mercScore(row)
	return (if row.Starter then 0 else MERC_RANK[row.Rarity] or 0) * 0.1 + (row.Quality or 0)
end
-- the bot puts MERC_SHARE of its gold aside for mercs at each spend (it spends the rest every fight, so it could never save
-- up for a hire otherwise); mercCare runs on that pot every 2 game hours
local MERC_SHARE = 0.2
local mercPot, mercNext, mercBand = {}, {}, {}
local function mercCareRaw(profile, now)
	m.Mercenaries.Ensure(profile)
	local cur = profile.Season.Currencies
	local function roleOf(classId)
		local role = m.Classes[classId] and m.Classes[classId].Role or "Damage"
		return role
	end
	local rows = m.Mercenaries.Rows(profile, now)
	-- the best in each role, from the roster
	local function bestByRole(list)
		local best = {}
		for _, row in ipairs(list) do
			local role = roleOf(row.ClassId)
			if not best[role] or mercScore(row) > mercScore(best[role]) then
				best[role] = row
			end
		end
		return best
	end
	local best = bestByRole(rows.Roster)
	-- hire: an offer that beats its role's best, if it costs at most 40% of the gold (one free look a day + one refresh)
	for look = 1, 2 do
		local hired = false
		for _, offer in ipairs(rows.Board) do
			local role = roleOf(offer.ClassId)
			local holder = best[role]
			if (not holder or mercScore(offer) > mercScore(holder) + 0.02) and offer.Price <= cur.Gold * 0.8 then
				if #rows.Roster >= rows.Size then -- make room: dismiss the weakest merc not holding a role
					local weakest
					for _, row in ipairs(rows.Roster) do
						if best[roleOf(row.ClassId)] ~= row and (not weakest or mercScore(row) < mercScore(weakest)) then
							weakest = row
						end
					end
					if weakest then
						m.Mercenaries.Dismiss(profile, weakest.Id)
					end
				end
				local before = cur.Gold
				if m.Mercenaries.Hire(profile, offer.Index, now) then
					gnote(profile, "Other", before - cur.Gold)
					hired = true
					break
				end
			end
		end
		rows = m.Mercenaries.Rows(profile, now)
		best = bestByRole(rows.Roster)
		if hired or look == 2 then
			break
		end
		if (rows.RefreshPrice or 0) <= 0 then
			m.Mercenaries.Refresh(profile, now)
			rows = m.Mercenaries.Rows(profile, now)
		else
			break
		end
	end
	-- the party: tank, healer, best damage
	local ids = {}
	for _, role in ipairs({ "Tank", "Healer", "Damage" }) do
		if best[role] then
			table.insert(ids, best[role].Id)
		end
	end
	-- fill the rest with the best others (a tank hero needs no tank merc, two damage then)
	local others = {}
	for _, row in ipairs(rows.Roster) do
		if not table.find(ids, row.Id) then
			table.insert(others, row)
		end
	end
	table.sort(others, function(a, b) return mercScore(a) > mercScore(b) end)
	for _, row in ipairs(others) do
		if #ids < rows.PartySize then
			table.insert(ids, row.Id)
		end
	end
	m.Mercenaries.SetParty(profile, ids)
	-- upgrades: half of the merc gold, cheapest first (quality or a skill on the bar)
	local budget, spent = cur.Gold * 0.5, 0
	for _ = 1, 40 do
		rows = m.Mercenaries.Rows(profile, now)
		local pick, price
		for _, row in ipairs(rows.Roster) do
			if row.InParty then
				if row.Quality < row.Cap - 1e-6 and (not price or row.QualityPrice < price) then
					pick, price = { "Q", row.Id }, row.QualityPrice
				end
				for _, id in ipairs(row.Loadout or {}) do
					local info = row.Ranks[id]
					if info and info.Price and (not price or info.Price < price) then
						pick, price = { "R", row.Id, id }, info.Price
					end
				end
			end
		end
		if not pick or spent + price > budget or price > cur.Gold then
			break
		end
		local ok = if pick[1] == "Q" then m.Mercenaries.RaiseQuality(profile, pick[2]) else m.Mercenaries.RankSkill(profile, pick[2], pick[3])
		if not ok then
			break
		end
		spent += price
		gnote(profile, "Other", price)
	end
end
local function mercCare(profile, now)
	local cur = profile.Season.Currencies
	local share = math.floor(cur.Gold * MERC_SHARE)
	cur.Gold -= share
	mercPot[profile] = (mercPot[profile] or 0) + share
	if now < (mercNext[profile] or 0) then
		return
	end
	mercNext[profile] = now + 2 * 3600
	local rest = cur.Gold
	cur.Gold = mercPot[profile]
	mercCareRaw(profile, now)
	mercPot[profile] = cur.Gold
	cur.Gold = rest
	-- MERCS: who fights beside the hero, every 10 levels
	local band = profile.Season.Level // 10
	if band ~= mercBand[profile] then
		mercBand[profile] = band
		local parts = {}
		for _, row in ipairs(m.Mercenaries.Rows(profile, now).Roster) do
			if row.InParty then
				local ranks = 0
				for _, info in pairs(row.Ranks) do ranks += info.Rank end
				table.insert(parts, ("%s %s %d%% ranks%d"):format(if row.Starter then "Starter" else row.Rarity, row.ClassId, math.floor(row.Quality * 100 + 0.5), ranks))
			end
		end
		print(("MERCS	lv %d	fr %d	pot %.3g	%s"):format(profile.Season.Level, profile.Season.HighestStage, mercPot[profile], table.concat(parts, " | ")))
	end
end
-- The smart bot (2026-12-15, owner: "have the bots think about what it should upgrade ... and if it needs to save up").
-- Every 30 game minutes it tries each upgrade it could buy on a COPY of the hero (skill slot, passive slot, gear upgrade,
-- merc quality / skill rank / hire), replays its next wall (the first stage it loses, 3 fixed seeds) and scores how far it got:
-- enemy health taken (0-1), a win scores 2 + how fast, plus a little for health left. Gain per gold ranks the list.
-- It buys down the list; when the best one is not affordable yet but is within ~6 hours of income and clearly better
-- than the next, it saves instead. A step bought is re-queued at its next price (slightly lower value) so it can buy
-- several levels at once. Runes and the Pet Store keep their old rules on what is left. BOT=simple = the old bot.
local PLAN = {} -- set by run(): Profile, Team, Party (companionParty), Classes
local planState = {}
local function teamFor(prof)
	local t = {}
	for _, e in ipairs(PLAN.Team) do
		if e.Profile == PLAN.Profile then
			table.insert(t, { Id = e.Id, Name = e.Name, Profile = prof })
		elseif e.Profile then
			table.insert(t, e)
		end
	end
	if PLAN.Party then
		local party = m.TableUtil.DeepCopy(PLAN.Party)
		local base = #t
		for index, c in ipairs(m.Party.SyncCompanions(party, prof, 0, PLAN.Classes)) do
			t[base + index] = { Id = "c" .. index, Name = c.Name, Snapshot = c }
		end
	end
	return t
end
local function fightScore(t, stage)
	local ult = if #t >= 2 then m.StageRunner.UltimateFor(t, stage, nil) else nil
	local total = 0
	for k = 1, 3 do
		local o = m.StageRunner.Run(t, stage, 7770000 + stage * 13 + k, ult, false, { Metrics = true, NoRewards = true })
		local hp, maxHp = 0, 0
		for _, e in ipairs(o.Sim.Enemies) do
			hp += math.max(0, e.Health)
			maxHp += e.Stats.MaxHealth
		end
		local score = 1 - hp / math.max(1, maxHp)
		if o.Won then
			score = 2 + math.max(0, 1 - o.Duration / m.Stages.TimeLimit(stage))
		end
		local alive, aliveMax = 0, 0
		for _, h in ipairs(o.Sim.Party) do
			if h.Stats and h.Stats.MaxHealth then
				alive += math.max(0, h.Health or 0)
				aliveMax += h.Stats.MaxHealth
			end
		end
		total += score + 0.25 * alive / math.max(1, aliveMax)
	end
	return total / 3
end
-- SHARE (env SHARE="40,80,120"): how much each part of the hero's build adds to its strength. At each level the hero is
-- copied with ONE part taken off and fights ALONE (no mercs) at its frontier stage; the enemies are made stronger or
-- weaker (health and attack x mult) until it wins 2 of 3. full mult / mult without the part = what the part multiplies
-- the hero's power by; the shares are the logs of those factors over their sum.
local SHARE_PARTS = {
	{ "Gear", function(p) p.Season.Equipment.Equipped = {} p.Season.Equipment.SlotKeep = {} end },
	{ "Upgrades+runes", function(p)
		for _, item in pairs(p.Season.Equipment.Equipped) do item.Upgrade = 0 item.Rune = nil item.RunePending = nil end
		p.Season.Equipment.SlotKeep = {}
	end },
	{ "Skills", function(p)
		p.Season.SkillState = {}
		for cls, levels in pairs(p.Season.SlotLevels or {}) do for i in ipairs(levels) do levels[i] = 1 end end
		for cls, levels in pairs(p.Season.PassiveSlotLevels or {}) do for i in ipairs(levels) do levels[i] = 1 end end
	end },
	{ "Pets", function(p) p.Permanent.Pets = {} p.Permanent.ActivePet = "" p.Permanent.SecondPet = nil end },
	{ "Pet gear", function(p) if p.Permanent.PetGear then p.Permanent.PetGear.Equipped = {} end end },
	{ "Talents", function(p) m.Talents.Reset(p) end },
	{ "Ascension", function(p) p.Season.Paragon = nil end },
	{ "Level (vs level 1)", function(p) p.Season.Level = 1 end },
}
local function shareWins(t, stage, mult)
	local ult = nil -- (alone: no party ultimate)
	local wins = 0
	for k = 1, 3 do
		local o = m.StageRunner.Run(t, stage, 9130000 + stage * 17 + k, ult, false, { NoRewards = true, Enemies = m.Stages.NewEnemies(stage, mult) })
		if o.Won then wins += 1 end
		if wins >= 2 or (k - wins) >= 2 then break end
	end
	return wins >= 2
end
-- the strongest enemies (health AND attack times mult) the hero still beats at this stage: a smooth measure, unlike stages
local function shareMult(t, stage)
	local lo, hi = 1 / 1024, 1024 -- in log steps
	if not shareWins(t, stage, lo) then return lo end
	if shareWins(t, stage, hi) then return hi end
	for _ = 1, 14 do
		local mid = math.sqrt(lo * hi)
		if shareWins(t, stage, mid) then lo = mid else hi = mid end
	end
	return math.sqrt(lo * hi)
end
local function shareProbe(classId, pathId, profile, team)
	-- the hero ALONE (with its pets): three mercs beside it hid most of what one hero's build does
	local function with(prof)
		return { { Id = team[1].Id, Name = team[1].Name, Profile = prof } }
	end
	local stage = math.max(1, profile.Season.HighestStage)
	if m.Stages.IsBoss(stage) then stage -= 1 end
	local full = shareMult(with(profile), stage)
	local rows, total = {}, 0
	for _, part in ipairs(SHARE_PARTS) do
		local copy = m.TableUtil.DeepCopy(profile)
		part[2](copy)
		local factor = full / shareMult(with(copy), stage)
		local logf = math.max(0, math.log(factor))
		if part[1]:sub(1, 5) ~= "Level" then total += logf end -- (level is the base everything sits on: shown, not shared)
		table.insert(rows, { part[1], factor, logf })
	end
	-- who does the damage (one recorded fight it wins): basic attacks, skills (with their DoTs), pets and summons
	local split = { Basic = 0, Skills = 0, Pets = 0 }
	local heroId = team[1].Id
	for k = 1, 3 do
		local foes = m.Stages.NewEnemies(stage, full * 0.7)
		local foeIds = {}
		for _, foe in ipairs(foes) do foeIds[foe.Id] = true end
		local o = m.StageRunner.Run(with(profile), stage, 9140000 + k, nil, true, { NoRewards = true, Enemies = foes })
		for _, e in ipairs(o.Events or {}) do
			if e.Type == "Damage" and e.Source ~= e.Target and not e.Sacrifice then
				if foeIds[e.Target] or (type(e.Target) == "string" and e.Target:find("^e")) then -- (adds a boss calls in are enemies too)
					local key = if e.Source ~= heroId or (type(e.Tag) == "string" and e.Tag:sub(1, 4) == "Pet_") then "Pets" elseif e.Tag == "BasicAttack" then "Basic" else "Skills"
					split[key] += e.Amount or 0
				end
			end
		end
	end
	do -- SKILLS: what the hero's skills stand at (ranks of the bar, trained slot levels, skill levels owned above 1)
		local season = profile.Season
		local bar = (season.Loadouts or {})[classId] or {}
		local ranks = {}
		for _, id in ipairs(bar) do table.insert(ranks, tostring(m.SkillProgress.Level(season, id))) end
		local slots = {}
		for _, l in ipairs((season.SlotLevels or {})[classId] or {}) do table.insert(slots, tostring(l)) end
		local points, owned = 0, 0
		for id in pairs(season.OwnedAbilities or {}) do owned += 1 points += m.SkillProgress.Level(season, id) - 1 end
		local petRanks = {}
		for petId in pairs(profile.Permanent.Pets or {}) do table.insert(petRanks, petId .. "=" .. m.Pets.Rank(profile, petId)) end
		print(("SKILLS	%s	%s	lv %d	bar ranks %s	slot levels %s	owned %d	levels above 1 %d	pets %s"):format(classId, pathId, season.Level, table.concat(ranks, "/"), table.concat(slots, "/"), owned, points, table.concat(petRanks, " ")))
	end
	local dealt = math.max(1, split.Basic + split.Skills + split.Pets)
	print(("SPLIT	%s	%s	lv %d	basic %.0f%%	skills %.0f%%	pets+summons %.0f%%"):format(classId, pathId, profile.Season.Level, 100 * split.Basic / dealt, 100 * split.Skills / dealt, 100 * split.Pets / dealt))
	for _, r in ipairs(rows) do
		local pct = if r[1]:sub(1, 5) == "Level" then "-" else ("%.0f%%"):format(100 * r[3] / math.max(1e-9, total))
		print(("SHARE	%s	%s	lv %d	stage %d	full x%.3g	%s	power x%.2f	%s"):format(classId, pathId, profile.Season.Level, stage, full, r[1], r[2], pct))
	end
end
-- the mercs in the party after a hire: best per role (tank, healer, damage), then the best others
local function mercArrange(p, now)
	local rows = m.Mercenaries.Rows(p, now)
	local best = {}
	for _, row in ipairs(rows.Roster) do
		local role = m.Classes[row.ClassId] and m.Classes[row.ClassId].Role or "Damage"
		if not best[role] or mercScore(row) > mercScore(best[role]) then
			best[role] = row
		end
	end
	local ids = {}
	for _, role in ipairs({ "Tank", "Healer", "Damage" }) do
		if best[role] then
			table.insert(ids, best[role].Id)
		end
	end
	local others = {}
	for _, row in ipairs(rows.Roster) do
		if not table.find(ids, row.Id) then
			table.insert(others, row)
		end
	end
	table.sort(others, function(a, b) return mercScore(a) > mercScore(b) end)
	for _, row in ipairs(others) do
		if #ids < rows.PartySize then
			table.insert(ids, row.Id)
		end
	end
	m.Mercenaries.SetParty(p, ids)
end
local function planCandidates(profile, classId, now)
	local list = {}
	local S = profile.Season
	if doGold then
		-- (2026-12-16) skill slot levels are gone: gold levels the bar's skills themselves, up to the hero's level
		for _, abilityId in ipairs(if doSkill then (S.Loadouts[classId] or {}) else {}) do
			table.insert(list, { Key = "skill level " .. abilityId, Repeat = true,
				Cost = function(p)
					if not p.Season.OwnedAbilities[abilityId] then return nil end
					local info = m.SkillProgress.Get(p.Season, abilityId)
					return if info.Rank < info.Cap then info.GoldCost else nil
				end,
				Do = function(p) return m.SkillProgress.LevelUpGold(p, abilityId) end })
		end
		for slot = 1, m.Passives.SlotsAt(S.HighestStage) do
			table.insert(list, { Key = "passive slot " .. slot, Repeat = true,
				Cost = function(p) local lv = (p.Season.PassiveSlotLevels[classId] or {})[slot] return if lv and lv < m.Skills.MAX_SLOT_LEVEL then m.Economy.PassiveSlotLevelCost(lv) else nil end,
				Do = function(p) return m.Economy.LevelPassiveSlot(p, classId, slot) end })
		end
	end
	if doGold and doGear then
		for slotName, item in pairs(S.Equipment.Equipped) do
			local id = item.Id
			table.insert(list, { Key = "upgrade " .. slotName, Repeat = true,
				Cost = function(p)
					for _, it in pairs(p.Season.Equipment.Equipped) do
						if it.Id == id then return m.Gear.UpgradeCost(it, m.Gear.MaxUpgrade(p.Season.Level)) end
					end
					return nil
				end,
				Do = function(p) return m.Gear.Upgrade(p, id) end })
		end
	end
	if doMerc and PLAN.Party then
		m.Mercenaries.Ensure(profile)
		local rows = m.Mercenaries.Rows(profile, now)
		-- the bar each merc fights with (an auto-picked bar is not stored on the merc): from its seat snapshot
		local bars = {}
		for _, e in ipairs(teamFor(m.TableUtil.DeepCopy(profile))) do
			if e.Snapshot and e.Snapshot.MercId then
				bars[e.Snapshot.MercId] = e.Snapshot.GhostLoadout
			end
		end
		for _, row in ipairs(rows.Roster) do
			if row.InParty then
				local mid = row.Id
				table.insert(list, { Key = "merc quality " .. row.ClassId, Repeat = true,
					Cost = function(p)
						local merc = m.Mercenaries.Get(p, mid)
						return if merc and merc.Quality < m.Mercenaries.Cap(merc) - 1e-6 then m.Mercenaries.QualityPrice(p, merc) else nil
					end,
					Do = function(p) return m.Mercenaries.RaiseQuality(p, mid) end })
				for _, abilityId in ipairs(row.Loadout or bars[mid] or {}) do
					if row.Ranks[abilityId] then
						table.insert(list, { Key = "merc rank " .. abilityId, Repeat = true,
							Cost = function(p)
								local merc = m.Mercenaries.Get(p, mid)
								local rank = merc and merc.Ranks and merc.Ranks[abilityId] or 0
								return if merc and rank < 10 then m.Mercenaries.RankPrice(p, merc, abilityId) else nil
							end,
							Do = function(p) return m.Mercenaries.RankSkill(p, mid, abilityId) end })
					end
				end
			end
		end
		for _, offer in ipairs(rows.Board) do
			local index, name = offer.Index, offer.Name
			table.insert(list, { Key = ("hire %s %s %d%%"):format(offer.Rarity, offer.ClassId, math.floor(offer.Quality * 100 + 0.5)),
				Cost = function(p)
					local o = m.Mercenaries.Board(p, now).Offers[index]
					return if o and o.Name == name then m.Mercenaries.HirePrice(p, o) else nil
				end,
				Do = function(p)
					local rr = m.Mercenaries.Rows(p, now)
					if #rr.Roster >= rr.Size then -- room: dismiss the weakest merc not in the party
						local weakest
						for _, row in ipairs(rr.Roster) do
							if not row.InParty and (not weakest or mercScore(row) < mercScore(weakest)) then weakest = row end
						end
						if not weakest then return false end
						m.Mercenaries.Dismiss(p, weakest.Id)
					end
					if not m.Mercenaries.Hire(p, index, now) then return false end
					mercArrange(p, now)
					return true
				end })
		end
	end
	return list
end
local SAVE_HOURS = 6
local DEBUGPLAN = ARGS.Debug
local function smartSpend(profile, classId, now)
	local cur = profile.Season.Currencies
	local st = planState[profile]
	if not st then
		st = { Next = 0, Rate = 0, LastAt = now, LastGold = cur.Gold, Queue = {}, Saving = nil, Saves = 0 }
		planState[profile] = st
	end
	-- income per second (gold seen arriving), smoothed
	if now > st.LastAt then
		local earned = math.max(0, cur.Gold - st.LastGold)
		st.Rate = st.Rate * 0.9 + 0.1 * earned / (now - st.LastAt)
	end
	if now >= st.Next then
		st.Next = now + 1800
		if doMerc and PLAN.Party and (m.Mercenaries.RefreshPrice(profile, now) or 1) <= 0 then
			m.Mercenaries.Refresh(profile, now) -- the free look at new offers
		end
		-- the wall: the first stage from the frontier on that the party loses (upgrades are judged against it; an easy
		-- win shows no difference)
		local stage = math.max(1, profile.Season.HighestStage)
		local baseTeam = teamFor(m.TableUtil.DeepCopy(profile))
		local base = fightScore(baseTeam, stage)
		for _ = 1, 12 do
			if base < 2 then
				break
			end
			stage += 3
			base = fightScore(baseTeam, stage)
		end
		st.Wall = stage
		local queue = {}
		for _, cand in ipairs(planCandidates(profile, classId, now)) do
			local cost = cand.Cost(profile)
			if cost and cost > 0 then
				local copy = m.TableUtil.DeepCopy(profile)
				copy.Season.Currencies.Gold = 1e15
				local okDo, why = cand.Do(copy)
				if not okDo and DEBUGPLAN then print("PLANDBG cannot", cand.Key, why) end
				if okDo then
					local gain = fightScore(teamFor(copy), stage) - base
					if DEBUGPLAN then print(("PLANDBG lv%d st%d base %.4f %s gain %.4f cost %.3g"):format(profile.Season.Level, stage, base, cand.Key, gain, cost)) end
					if gain > 0.002 then
						cand.Ratio = gain / cost
						cand.Gain = gain
						table.insert(queue, cand)
					end
				end
			end
		end
		table.sort(queue, function(a, b) return a.Ratio > b.Ratio end)
		st.Queue = queue
	end
	-- buy down the list; save for the top one when it is close and clearly better
	st.Saving = nil
	local guard = 0
	local i = 1
	while i <= #st.Queue and guard < 200 do
		guard += 1
		local cand = st.Queue[i]
		local cost = cand.Cost(profile)
		if not cost then
			table.remove(st.Queue, i)
		elseif cur.Gold >= cost then
			local before = cur.Gold
			if cand.Do(profile) then
				gnote(profile, if cand.Key:find("^merc") or cand.Key:find("^hire") then "Other" elseif cand.Key:find("^upgrade") then "Gear" else "Slot", before - cur.Gold)
				st.Bought = (st.Bought or 0) + 1
				if cand.Repeat then
					cand.Ratio *= 0.95 -- the next step is worth a bit less (and costs more); re-sort
					table.sort(st.Queue, function(a, b) return a.Ratio > b.Ratio end)
					i = 1
				else
					table.remove(st.Queue, i)
				end
			else
				table.remove(st.Queue, i)
			end
		else
			-- not affordable: save for it if it is the best left, close, and clearly better than the next affordable one
			local nextRatio = 0
			for j = i + 1, #st.Queue do
				local c2 = st.Queue[j].Cost(profile)
				if c2 and c2 <= cur.Gold then
					nextRatio = st.Queue[j].Ratio
					break
				end
			end
			if (cost - cur.Gold) <= st.Rate * SAVE_HOURS * 3600 and cand.Ratio > 1.3 * nextRatio then
				st.Saving = cand.Key
				st.Saves += 1
				break
			end
			i += 1
		end
	end
	st.LastAt, st.LastGold = now, cur.Gold
	-- PLAN: what the bot is doing, every 10 levels
	local band = profile.Season.Level // 10
	if band ~= st.Band then
		st.Band = band
		local top = {}
		for k = 1, math.min(4, #st.Queue) do
			table.insert(top, ("%s %.2g/kg"):format(st.Queue[k].Key, st.Queue[k].Ratio * 1000))
		end
		print(("PLAN	lv %d	fr %d	wall %s	gold %.3g	saving %s	bought %d	saves %d	top: %s"):format(profile.Season.Level, profile.Season.HighestStage, tostring(st.Wall), cur.Gold, tostring(st.Saving), st.Bought or 0, st.Saves, table.concat(top, ", ")))
		if doMerc and PLAN.Party then
			local parts = {}
			for _, row in ipairs(m.Mercenaries.Rows(profile, now).Roster) do
				if row.InParty then
					local ranks = 0
					for _, info in pairs(row.Ranks) do ranks += info.Rank end
					table.insert(parts, ("%s %s %d%% ranks%d"):format(if row.Starter then "Starter" else row.Rarity, row.ClassId, math.floor(row.Quality * 100 + 0.5), ranks))
				end
			end
			print(("MERCS	lv %d	fr %d	%s"):format(profile.Season.Level, profile.Season.HighestStage, table.concat(parts, " | ")))
		end
	end
	-- runes and the Pet Store on what is left, unless saving
	if not st.Saving then
		goldSpend(profile, classId, now, true)
	end
end
-- Class report (docs/BALANCE.md "Class report"): N fights at the pushed stage with Simulation metrics on. One METRIC line
-- per hero (the tested hero first, then the companions/partner), one STATUSFX line with what each buff/debuff added or kept off.
local METRIC_KEYS = { "Dealt", "PetDealt", "MinionDealt", "Dot", "Enabled", "Healed", "Lifesteal", "Overheal", "Absorbed", "MitByBuffs", "MitDefense", "Dodged", "Taken", "Deaths", "Hits", "Crits" }
local function sampleMetrics(classId, pathId, profile, team, stage, seed, ultimate, clock)
	local N = 12
	local wins, secs, sums, statusSums = 0, 0, {}, {}
	for i = 1, N do
		local o = m.StageRunner.Run(team, stage, seed * 31 + i, ultimate, false, { Metrics = true, NoRewards = true })
		if o.Won then wins += 1 end
		secs += o.Duration
		local sim = o.Sim
		local ownerOf = {}
		for _, e in ipairs(sim.Party) do if e.OwnerId then ownerOf[e.Id] = e.OwnerId end end
		for id, row in pairs(o.Metrics.Entities) do
			local owner = ownerOf[id]
			local key = owner or id
			sums[key] = sums[key] or {}
			for k, v in pairs(row) do
				if owner and k == "Dealt" then
					sums[key].MinionDealt = (sums[key].MinionDealt or 0) + v
				elseif not owner or k ~= "Taken" then
					sums[key][k] = (sums[key][k] or 0) + v
				end
			end
		end
		for sid, r in pairs(o.Metrics.Statuses) do
			statusSums[sid] = statusSums[sid] or { 0, 0 }
			statusSums[sid][1] += r.Extra
			statusSums[sid][2] += r.Mitigated
		end
	end
	local enemyScale = m.Stages.Build(stage).Scale
	for _, member in ipairs(team) do
		local cls = if member.Profile then member.Profile.Season.ClassId else member.Snapshot.ClassId
		local row = sums[member.Id] or {}
		local parts = {}
		for _, k in ipairs(METRIC_KEYS) do table.insert(parts, ("%s=%.0f"):format(k, (row[k] or 0) / N)) end
		if profile.Permanent and profile.Permanent.Weapon then -- the account weapon vs the hero (2026-12-30)
			print(("WEAPON	%s	%s	lv%d	wl%d	ore%d"):format(classId, pathId, profile.Season.Level, profile.Permanent.Weapon.Level, require("./Weapon").Ore(profile.Season)))
		end
		print(("METRIC	%s	%s	lv%d	fr%d	st%d	h%.2f	win%.2f	dur%.1f	esc%.1f	%s	%s	%s"):format(classId, pathId, profile.Season.Level, profile.Season.HighestStage, stage, clock / 3600, wins / N, secs / N, enemyScale, member.Id, cls, table.concat(parts, " ")))
	end
	local fx = {}
	for sid, r in pairs(statusSums) do table.insert(fx, ("%s=%.0f/%.0f"):format(sid, r[1] / N, r[2] / N)) end
	table.sort(fx)
	print(("STATUSFX	%s	%s	lv%d	%s"):format(classId, pathId, profile.Season.Level, table.concat(fx, " ")))
	local owned = 0
	for _ in pairs(profile.Season.OwnedAbilities or {}) do owned += 1 end
	print(("SKILLCOPIES	%s	%s	lv%d	new=%d copies=%d excess=%d owned=%d shards=%d tomes=%d stars=%d"):format(classId, pathId, profile.Season.Level,
		skillGot.New or 0, skillGot.Copy or 0, skillGot.Excess or 0, owned, profile.Season.Currencies.Shards or 0, (profile.Season.Stash or {}).SkillTome or 0, SKILLSTARS))
end
local function run(classId, pathId, seedBase, goalLevel)
	lcg = 12345 + seedBase * 7919
	math.randomseed(seedBase * 7919 + 7) -- luau seeds math.random from the clock (gear drops, runes use it): fix it per seed
	local profile = m.ProfileTemplate.New()
	profile.Permanent.UnlockedClasses[classId] = true
	profile.Season.ClassId = classId
	m.ProfileTemplate.EnsureClass = nil
	local team = { { Id = "p1", Name = classId, Profile = profile } }
	local companionParty, partnerProfile, partnerClass
	if PARTNER == "companion" then
		companionParty = { Members = { 1 }, Snapshots = {} } -- just enough of a party for Party.SyncCompanions (3 companions)
	elseif PARTNER ~= "solo" then
		partnerClass = PARTNER
		partnerProfile = m.ProfileTemplate.New()
		partnerProfile.Permanent.UnlockedClasses[partnerClass] = true
		partnerProfile.Season.ClassId = partnerClass
		team[2] = { Id = "p2", Name = partnerClass, Profile = partnerProfile }
		if SEATS > 2 then -- the empty seats get companions, as on the server
			companionParty = { Members = { 1, 2 }, Snapshots = {} }
		end
	end
	PLAN = { Profile = profile, Team = team, Party = companionParty, Classes = { classId, partnerClass } } -- the smart bot's context
	-- the merc board seed comes from os.clock() on the server: fix it per seed so two runs of one seed match (2026-12-23:
	-- runs of the same seed differed from the first hire, hours to L60 33-63)
	profile.Season.Mercs = profile.Season.Mercs or { Next = 0, Roster = {}, Order = {}, Party = {} }
	profile.Season.Mercs.Salt = seedBase * 7919 + 101
	planState = {}
	local clock, stage, seed, fights = 0, 1, seedBase * 1000, 0
	local tideStat = { Rising = { 0, 0, 0, 0 }, Calm = { 0, 0, 0, 0 } } -- fights, wins, hours, gold
	if TIDES then
		local weekHours = ARGS.TideWeekHours or 35 -- a real week holds far fewer fight hours than 7 x 24 (idle play, sleep)
		m.Tides.SimClock = function() return clock * (7 * 24 / weekHours) end
	end
	LEDGER = { Profile = profile, Bands = {} }
	local levelAt, first = {}, {}
	local lvAtStage = {}
	local dungeonTried = {}
	local retryNow = false
	local holdWins = nil -- the loss hold (Party.AUTO_RETRY_WINS): wins farmed on the held stage, nil = not holding
	local bossWear = {} -- worn-down bosses: { Frontier, BossWear } shaped like a party record
	local nextDungeonDay = 6 * 3600 -- first dungeon run 6 game hours in, then once a game day
	local bossTried = {}
	local stonesEarned, stonesAt30 = 0, nil
	local losses = {}
	local lossWhy = {}
	local wornLosses = 0
	local interruptTally = {} -- INTERRUPT: boss wind-ups broken vs landed by stage band
	local normWhy = {} -- NORMWHY: frontier losses on normal stages from 90, by band of 10 (n, timeout, enemy health left, first to fall)
	local durs = {}
	local luckPets = ""
	local lastFrontier, lastProgress = 1, 0
	local stuck = nil
	local nextSample = 10
	local shareNext = ARGS.Share and ARGS.Share[1]
	local dayOnline, awayLoot = 0, { Days = 0, Gear = 0, Sold = 0, Items = 0, Levels = 0 }
	while profile.Season.Level < goalLevel and clock < (if CASUAL then (SEASON_DAYS or 120) * 24 else 600) * 3600 do
		if profile.Season.HighestStage > lastFrontier then lastFrontier, lastProgress = profile.Season.HighestStage, clock end
		if clock - lastProgress > (if CASUAL then 30 * 24 else 120) * 3600 then stuck = lastFrontier break end
		if CASUAL and dayOnline >= CASUAL_ONLINE then
			-- the rest of the day away: the server's away pay and away loot, then back online
			local away = 86400 - dayOnline
			local members = {}
			for _, member in ipairs(team) do
				if member.Profile then
					table.insert(members, { Id = member.Id, Name = member.Name, Snapshot = m.Party.MakeSnapshot(member.Profile, 1, member.Name, nil, 0) })
				else
					table.insert(members, member)
				end
			end
			local ult = if #team >= 2 then m.StageRunner.UltimateFor(team, profile.Season.HighestStage, nil) else nil
			local est = m.Offline.Estimate(members, stage, away, ult)
			local mine = est and est.Rewards[team[1].Id]
			if mine then
				profile.Season.Currencies.Gold += mine.Gold
				profile.Season.Currencies.Shards += mine.Shards
				awayLoot.Levels += m.Progression.AddXP(profile.Season, mine.XP)
				local loot = m.Party.AwayLoot(profile, est.Stage, est.Fights, rand)
				if loot then
					awayLoot.Gear += #loot.Gear
					awayLoot.Sold += loot.Sold
					for _, n in pairs(loot.Items) do awayLoot.Items += n end
				end
			end
			awayLoot.Days += 1
			clock += away
			if awayLoot.Days % 7 == 0 then
				local en = m.Stages.NewEnemies(profile.Season.HighestStage)[1]
				print(("WEEK	%s	%s	day %d	lv %d	frontier %d	paragon %d	gold %.3g	enemyHP %.3g	winwear %.2f	heroAtk %.3g	heroHP %.3g"):format(classId, pathId, awayLoot.Days, profile.Season.Level, profile.Season.HighestStage, profile.Season.Paragon and profile.Season.Paragon.Level or 0, profile.Season.Currencies.Gold, en and ((en.Stats and en.Stats.MaxHealth) or (en.BaseStats and en.BaseStats.MaxHealth) or en.MaxHealth or 0) or 0, if weekWear then weekWear[1] / weekWear[2] else 1, weekWear and weekWear[3] or 0, weekWear and weekWear[4] or 0))
				weekWear = nil
			end
			dayOnline = 0
			if doGear then equipGear(profile) end
			if SMART then
				if doGold or doMerc then smartSpend(profile, classId, clock) end
			else
				if doMerc and companionParty then mercCare(profile, clock) end
				if doGold then goldSpend(profile, classId, clock) end
			end
		end -- 120 game hours with no new stage (leveling is slow since 2026-11-25): this build is walled
		seed += 1
		fights += 1
		if fights % 100 == 0 then print(("progress %s %s fights %d stage %d lv %d game %.1fh cpu %.0fs"):format(classId, pathId, fights, stage, profile.Season.Level, clock / 3600, os.clock())) end
		if fights % 500 == 0 then -- STATS: what the hero fights with vs the enemy scale at its frontier (late-game runaway check)
			local hero = m.StageRunner.NewParty({ team[1] })[1].Stats
			local fr = profile.Season.HighestStage
			local sc = m.Stages.Build(fr).Scale
			local parts = {}
			for _, k in ipairs({ "Attack", "MaxHealth", "Defense", "AttackSpeed", "CritChance", "CritMultiplier", "DamageDealt", "DamageTaken", "Haste", "Lifesteal" }) do
				local v = hero[k]
				if v then table.insert(parts, ("%s=%s"):format(k, if v >= 100 then ("%.0f"):format(v) else ("%.2f"):format(v))) end
			end
			print(("STATS %s %s lv%d fr%d escale=%.1f %s"):format(classId, pathId, profile.Season.Level, fr, sc, table.concat(parts, " ")))
		end
		local stonesBefore = profile.Season.Currencies.Wishstones or 0
		if companionParty then
			-- what the server does: companions fill the empty seats and follow the owner's level and build
			local classes = { classId, partnerClass }
			local list = m.Party.SyncCompanions(companionParty, profile, 0, classes)
			local base = if partnerProfile then 2 else 1
			for index, companion in ipairs(list) do
				team[base + index] = { Id = "c" .. index, Name = companion.Name, Snapshot = companion }
			end
		end
		local ultimate = if #team >= 2 then m.StageRunner.UltimateFor(team, profile.Season.HighestStage, nil) else nil
		if ARGS.Share and shareNext and profile.Season.Level >= shareNext then
			shareProbe(classId, pathId, profile, team)
			shareNext = nil
			for _, lv in ipairs(ARGS.Share) do if lv > profile.Season.Level then shareNext = lv break end end
		end
		if profile.Season.Level >= nextSample then -- METRIC: a sample of fights at the stage the party is pushing (no rewards)
			nextSample = (profile.Season.Level // 10 + 1) * 10
			sampleMetrics(classId, pathId, profile, team, math.max(1, profile.Season.HighestStage), seed, ultimate, clock)
		end
		local bossWatch = stage % 10 == 0 and stage >= 20
		-- season mechanic Bonds (as Party.OnlineTick): the tested hero (and a class partner) get their bond bonus
		local bondKeys = nil
		if m.Bonds and m.Bonds.On() and not TIDES then
			bondKeys = {}
			for _, member in ipairs(team) do
				member.BondKey = if member.Snapshot then "c:" .. member.Name else member.Id
				table.insert(bondKeys, member.BondKey)
			end
			for _, member in ipairs(team) do
				if member.Profile then
					local mods = m.Bonds.Mods(member.Profile.Season.Bonds, member.BondKey, bondKeys)
					member.BondMods = if #mods > 0 then mods else nil
				end
			end
		end
		local goldBefore = profile.Season.Currencies.Gold
		local normWatch = stage % 10 ~= 0 and stage >= 90 and stage >= profile.Season.HighestStage
		local setup = if bossWatch or normWatch then { Metrics = true } else nil
		local rising = false
		if TIDES then -- as Party.OnlineTick: every zone's monsters carry its element, a rising zone's are tougher;
			-- the bot attunes every equipped skill of every hero (TIDEATTUNE: best = the safe counter to the zone, none
			-- for Void zones; none; any = the counter, and Fire in Void zones (Void is monster-only))
			local zoneEl = m.Tides.StageElement(stage)
			local how = ARGS.TideAttune or "best"
			local el = if how == "none" then nil else (zoneEl and (m.TideMatch.Counter(zoneEl) or (if how == "any" then "Fire" else nil)))
			for _, member in ipairs(team) do
				member.BondMods = nil
				local map = nil
				if el then
					map = {}
					local ids = if member.Profile then member.Profile.Season.Loadouts[member.Profile.Season.ClassId] else member.Snapshot.GhostLoadout
					for _, id in ipairs(ids or {}) do
						map[id] = el
					end
				end
				if member.Profile then
					member.Profile.Season.Attune = map
				elseif member.Snapshot then
					member.Snapshot.GhostAttune = map
				end
			end
			rising = m.Tides.Rising(stage, clock) ~= nil
			setup = setup or {}
			setup.Enemies = m.Tides.StageEnemies(stage, clock)
		end
		-- worn-down bosses (as Party.OnlineTick): the bot's own wear record, same rules
		bossWear.Frontier = profile.Season.HighestStage -- the next stage to clear, as party.Frontier (was +1 until 2026-12-05: the bot never wore anything)
		local wear = m.Party.BossWearMult(bossWear, stage, clock)
		if wear < 1 then
			setup = setup or {}
			setup.Enemies = if TIDES then m.Tides.StageEnemies(stage, clock, wear) else m.Stages.NewEnemies(stage, wear)
		end
		local outcome = m.StageRunner.Run(team, stage, seed, ultimate, false, setup)
		if outcome.Won and stage == bossWear.Frontier then -- WEEK line: how worn the frontier stages were when won
			weekWear = weekWear or { 0, 0 }
			weekWear[1] += wear
			weekWear[2] += 1
			if outcome.Sim then -- the strongest hit and the most health in the party (bot, companions)
				for _, h in ipairs(outcome.Sim.Party) do
					if h.Stats then
						weekWear[3] = math.max(weekWear[3] or 0, h.Stats.Attack or 0)
						weekWear[4] = math.max(weekWear[4] or 0, h.Stats.MaxHealth or 0)
					end
				end
			end
		end
		m.Party.NoteBossResult(bossWear, stage, outcome.Won, clock)
		gnote(profile, "Earn", profile.Season.Currencies.Gold - goldBefore)
		do
			local row = if rising then tideStat.Rising else tideStat.Calm
			row[1] += 1
			if outcome.Won then row[2] += 1 end
			row[3] += (outcome.Duration + 2) / 3600
			row[4] += profile.Season.Currencies.Gold - goldBefore
		end
		if bondKeys and outcome.Won then
			for _, member in ipairs(team) do
				if member.Profile then
					m.Bonds.Gain(member.Profile, member.BondKey, bondKeys)
				end
			end
		end
		gnote(profile, "Hours", (outcome.Duration + 2) / 3600)
		if bossWatch and outcome.Sim then -- INTERRUPT: boss wind-ups broken vs landed (Config/BossMoves), by stage band
			local band = if stage < 60 then "20-50" elseif stage < 110 then "60-100" else "110+"
			local w = interruptTally[band] or { Fights = 0, Broken = 0, Landed = 0 }
			interruptTally[band] = w
			w.Fights += 1
			w.Broken += outcome.Sim.Interrupts or 0
			w.Landed += outcome.Sim.BossMovesLanded or 0
		end
		if bossWatch and stage >= 60 and not outcome.Won and outcome.Sim then -- BOSSWHY: how boss fights are lost (timeout or wipe, boss health left)
			local w = lossWhy[stage] or { 0, 0, 0, 0, 0 }
			lossWhy[stage] = w
			if outcome.TimedOut then w[1] += 1 else w[2] += 1 end
			local big
			for _, e in ipairs(outcome.Sim.Enemies) do if big == nil or e.Stats.MaxHealth > big.Stats.MaxHealth then big = e end end
			if big then w[3] += math.max(0, big.Health) / big.Stats.MaxHealth end
			w[4] += outcome.Duration
			w[5] += #outcome.Result.Survivors
		end
		-- WORNLOSS: a loss to a heavily worn frontier stage (wear <= 0.5): what hurt the heroes (by skill tag) and how far the enemies got
		if wear <= 0.5 and not outcome.Won and outcome.Sim then
			wornLosses = (wornLosses or 0) + 1
			if wornLosses % 25 == 1 then
				local heroes, hurt, dealt = {}, {}, 0
				for _, e in ipairs(outcome.Sim.Enemies) do heroes[e.Id] = false end
				for _, ev in ipairs(outcome.Events or {}) do
					if ev.Type == "Damage" then
						if heroes[ev.Target] == false then dealt += ev.Amount or 0
						elseif heroes[ev.Source] == false or (ev.Source and heroes[ev.Source] == nil and ev.Target and heroes[ev.Target] == nil) then
							local k = tostring(ev.Tag or "hit")
							hurt[k] = (hurt[k] or 0) + (ev.Amount or 0)
						end
					end
				end
				local list = {}
				for k, v in pairs(hurt) do table.insert(list, { k, v }) end
				table.sort(list, function(a, b) return a[2] > b[2] end)
				local top = {}
				for i = 1, math.min(5, #list) do table.insert(top, ("%s=%s"):format(list[i][1], m.NumberFormat and m.NumberFormat.Short(list[i][2]) or ("%.3g"):format(list[i][2]))) end
				local maxHp = 0
				for _, e in ipairs(outcome.Sim.Enemies) do maxHp += e.Stats.MaxHealth end
				print(("WORNLOSS	stage %d	wear %.2f	%s %.0fs	enemies %d hp %.3g dealt %.3g	hurt %s"):format(stage, wear, if outcome.TimedOut then "timeout" else "wipe", outcome.Duration, #outcome.Sim.Enemies, maxHp, dealt, table.concat(top, " ")))
			end
		end
		if normWatch and not outcome.Won and outcome.Sim then
			local band = (stage - 1) // 10 * 10 + 1
			local w = normWhy[band] or { N = 0, Timeout = 0, Left = 0, First = {} }
			normWhy[band] = w
			w.N += 1
			if outcome.TimedOut then w.Timeout += 1 end
			local left, total = 0, 0
			for _, e in ipairs(outcome.Sim.Enemies) do
				if not e.Minion then left += math.max(0, e.Health) total += e.Stats.MaxHealth end
			end
			w.Left += if total > 0 then left / total else 0
			local firstDead
			for _, h in ipairs(outcome.Sim.Party) do
				if not h.Minion and h.DiedAt and (firstDead == nil or h.DiedAt < firstDead.DiedAt) then firstDead = h end
			end
			local key = if firstDead then (firstDead.Id == "p1" and "you" or tostring(firstDead.DefId)) else "none"
			w.First[key] = (w.First[key] or 0) + 1
		end
		stonesEarned += (profile.Season.Currencies.Wishstones or 0) - stonesBefore
		if profile.Season.Level >= 30 and stonesAt30 == nil then stonesAt30 = { stonesEarned, profile.Season.HighestStage, clock / 3600, fights } end
		clock += outcome.Duration + 2
		dayOnline += outcome.Duration + 2
		if outcome.Stage % 10 ~= 0 then local band = (outcome.Stage - 1) // 10 durs[band] = durs[band] or { 0, 0 } durs[band][1] += outcome.Duration durs[band][2] += 1 end
		if outcome.Won then
			local s = outcome.Stage
			if first[s] == nil then first[s] = { Minutes = clock / 60, Seconds = outcome.Duration, Losses = losses[s] or 0, Level = profile.Season.Level } end
		else
			losses[outcome.Stage] = (losses[outcome.Stage] or 0) + 1
		end
		-- the loss hold, as Party.OnlineTick (owner 2026-12-02: bots must hold like the real game): a loss past the first
		-- boss steps back and farms that stage; after Party.AUTO_RETRY_WINS wins there it tries the frontier again
		if not outcome.Won and outcome.Stage > 10 then
			holdWins = 0
		elseif outcome.Won and holdWins ~= nil then
			holdWins += 1
			if holdWins >= m.Party.AUTO_RETRY_WINS then holdWins = nil retryNow = true end
		end
		if holdWins ~= nil and outcome.Won then
			stage = outcome.Stage -- keep farming the held stage
		elseif retryNow then
			stage = math.max(outcome.NextStage, profile.Season.HighestStage) -- the hold ends: straight back to the frontier
		else
			stage = outcome.NextStage
		end
		retryNow = false
		if not m.Subclasses.Current(profile, classId) and profile.Season.Level >= 30 then
			m.Subclasses.Choose(profile, classId, pathId)
		end
		local g0 = profile.Season.Currencies.Gold
		if doGear then equipGear(profile) end
		gnote(profile, "Sell", profile.Season.Currencies.Gold - g0)
		if SMART then
			if doGold or doMerc then smartSpend(profile, classId, clock) end
		else
			if doMerc and companionParty then mercCare(profile, clock) end
			if doGold then goldSpend(profile, classId, clock) end
		end
		g0 = profile.Season.Currencies.Gold
		if doGear then runeCare(profile) end
		if doGear and clock >= nextDungeonDay then
			nextDungeonDay = clock + 86400
			runDungeons(profile, team, seed, clock)
		end
		spendTickets(profile)
		spend(profile, classId)
		if doTalent then m.Talents.AutoSpend(profile) m.Paragon.AutoSpend(profile.Season) end
		petCare(profile)
		if doSkill then equipBest(profile, classId) end
		gnote(profile, "Other", g0 - profile.Season.Currencies.Gold)
		do
			local row = LEDGER.Bands[bandOf(profile.Season.Level)]
			if row then
				row.Bank = profile.Season.Currencies.Gold
				row.Peak = math.max(row.Peak, row.Bank)
			end
		end
		if partnerProfile then
			asFull(function()
				if not m.Subclasses.Current(partnerProfile, partnerClass) and partnerProfile.Season.Level >= 30 then
					local path = PARTNER_PATH or m.Subclasses.Choices(partnerClass, nil)[1].Id
					m.Subclasses.Choose(partnerProfile, partnerClass, path)
				end
				equipGear(partnerProfile)
				goldSpend(partnerProfile, partnerClass, clock)
				runeCare(partnerProfile)
				spendTickets(partnerProfile)
				spend(partnerProfile, partnerClass)
				m.Talents.AutoSpend(partnerProfile)
				petCare(partnerProfile)
				equipBest(partnerProfile, partnerClass)
			end)
		end
		for _, st in ipairs({ 3, 5, 10, 15, 20, 30, 40, 50, 60, 70, 80, 90, 100 }) do
			if lvAtStage[st] == nil and profile.Season.HighestStage >= st then lvAtStage[st] = profile.Season.Level end
		end
		-- bosses: at levels 10/20/30/40, the world and season boss damage as a multiple of Bosses.DamageScale (tiers are multiples)
		for _, lv in ipairs({ 10, 20, 30, 40 }) do
			if not bossTried[lv] and profile.Season.Level >= lv then
				bossTried[lv] = true
				local parts = {}
				for _, which in ipairs({ "World", "Season" }) do
					local total = 0
					for k = 1, 3 do
						local copies = {}
						for i, member in ipairs(team) do
							copies[i] = if member.Profile then { Id = member.Id, Name = member.Name, Profile = m.TableUtil.DeepCopy(member.Profile) } else member
						end
						total += m.Bosses.Challenge(copies, m.BossCfg[which], profile.Season.HighestStage, seed * 10 + k, false)
					end
					table.insert(parts, ("%s %.1fx"):format(which, total / 3 / m.Bosses.DamageScale(profile.Season.HighestStage)))
				end
				print(("BOSSDMG lv%d frontier%d %s"):format(lv, profile.Season.HighestStage, table.concat(parts, " ")))
			end
		end
		-- dungeons: the first time the hero reaches a dungeon's recommended level (and can enter it), try it 5 times
		for _, d in ipairs(m.Activities.Dungeons) do
			if not dungeonTried[d.Id] and profile.Season.Level >= d.Level and profile.Season.HighestStage >= d.Unlock then
				dungeonTried[d.Id] = true
				local wins, waves = 0, 0
				for k = 1, 5 do
					local copies = {}
					for i, member in ipairs(team) do
						copies[i] = if member.Profile then { Id = member.Id, Name = member.Name, Profile = m.TableUtil.DeepCopy(member.Profile) } else member
					end
					local beaten, out = m.Activities.FightDungeon(copies, d, seed * 10 + k, false)
					waves += beaten
					if out.Won then wins += 1 end
				end
				print(("DUNGEON %s lv%d frontier%d wins %d/5 avgWaves %.1f/%d"):format(d.Id, profile.Season.Level, profile.Season.HighestStage, wins, waves / 5, d.Waves + 1))
			end
		end
		for _, g in ipairs({ 10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120 }) do
			if levelAt[g] == nil and profile.Season.Level >= g then levelAt[g] = clock / 3600 end
		end
	end
	-- pet summary: active pet level, worn pet gear, eggs bought
	do
		local petId, petLevel = m.Pets.Active(profile)
		local worn = {}
		for kind, piece in pairs((profile.Permanent.PetGear or {}).Equipped or {}) do table.insert(worn, kind .. "=" .. piece.Rarity) end
		table.sort(worn)
		do
			local legend = {}
			for petId in pairs(profile.Permanent.Pets or {}) do
				local def = m.PetConfig.Defs[petId]
				if def and def.Rarity == "Legendary" then
					table.insert(legend, ("%s=r%d+%d"):format(petId, m.Pets.Rank(profile, petId), m.Pets.Copies(profile, petId)))
				end
			end
			table.sort(legend)
			print(("PETSEASON %s %s pulls ticket=%d stones=%d  stonesEarned=%d  legendary %s"):format(classId, pathId, petPulls.Ticket, petPulls.Currency, stonesEarned, table.concat(legend, " ")))
		end
		print(("PET %s %s pet=%s lv%s gear[%s] stash food=%d"):format(classId, pathId, tostring(petId), tostring(petLevel), table.concat(worn, " "), m.Consumables.Count(profile, "PetFood")))
	end
	if CASUAL then
		print(("CASUAL %s %s days %d away gear kept %d sold %d items %d levels from away XP %d"):format(classId, pathId, awayLoot.Days, awayLoot.Gear, awayLoot.Sold, awayLoot.Items, awayLoot.Levels))
	end
	-- SETS: dungeon runs, full clears, set pieces found, set pieces worn at the end (by set id)
	do
		local worn = {}
		for _, item in pairs(profile.Season.Equipment.Equipped) do
			if item.SetId then worn[item.SetId] = (worn[item.SetId] or 0) + 1 end
		end
		local parts = {}
		for id, n in pairs(worn) do table.insert(parts, ("%d:%d"):format(id, n)) end
		table.sort(parts)
		print(("SETS %s runs %d full %d pieces %d worn[%s]"):format(classId, DUNGEON_RUNS.Runs, DUNGEON_RUNS.Full, DUNGEON_RUNS.Pieces, table.concat(parts, " ")))
	end
	-- final build summary
	local pet = m.Pets.Active(profile)
	local gearScore = 0
	for _, item in pairs(profile.Season.Equipment.Equipped) do local _, v = m.Gear.StatOf(item) gearScore += v end
	local rarePets = {}
	for petId in pairs(profile.Permanent.Pets or {}) do
		local r = m.PetConfig.Defs[petId].Rarity
		if r == "Legendary" or r == "Epic" then table.insert(rarePets, petId) end
	end
	table.sort(rarePets)
	local worn = {}
	for _, item in pairs(profile.Season.Equipment.Equipped) do
		if item.Rune then table.insert(worn, item.Rune.Stat .. "/" .. item.Rune.Tier:sub(1, 1)) end
	end
	table.sort(worn)
	print(("RUNES	%s	%s	worn %d: %s"):format(classId, pathId, #worn, table.concat(worn, " ")))
	print(("LOADOUT	%s	%s	%s"):format(classId, pathId, table.concat(profile.Season.Loadouts[classId] or {}, " ")))
	-- can this played profile be saved to a DataStore? (Util/DataSafety; a bad table fails every live save)
	local problems = m.DataSafety.Problems(profile, 5)
	print(("SAVECHECK	%s	%s	%s	size %d"):format(classId, pathId, if #problems == 0 then "ok" else table.concat(problems, " | "), m.DataSafety.Size(profile)))
	-- LOOP: how the frontier moves (2026-11-25, owner: upgrade, push a few stages, wait for more upgrades; no big pushes).
	-- Per level band: the most new stages cleared in any one game hour, and the longest wait between two new stages.
	do
		local firsts = {}
		for s, f in pairs(first) do table.insert(firsts, { Stage = s, Minutes = f.Minutes, Level = f.Level or 0 }) end
		table.sort(firsts, function(a, b) return a.Minutes < b.Minutes end)
		local parts = {}
		for _, band in ipairs({ { 1, 39 }, { 40, 59 }, { 60, 79 }, { 80, 99 }, { 100, 120 } }) do
			local list = {}
			for _, f in ipairs(firsts) do if f.Level >= band[1] and f.Level <= band[2] then table.insert(list, f) end end
			if #list > 1 then
				local burst, wait, j = 0, 0, 1
				for i = 1, #list do
					while list[i].Minutes - list[j].Minutes > 60 do j += 1 end
					burst = math.max(burst, i - j + 1)
					if i > 1 then wait = math.max(wait, list[i].Minutes - list[i - 1].Minutes) end
				end
				local span = (list[#list].Minutes - list[1].Minutes) / 60
				table.insert(parts, ("L%d-%d: %d stages in %.1fh, max %d/h, longest wait %.1fh"):format(band[1], band[2], #list, span, burst, wait / 60))
			end
		end
		print(("LOOP	%s	%s	%s"):format(classId, pathId, table.concat(parts, " | ")))
		-- STALLS: every wait over 12 h for a new stage (owner 2026-12-05: nobody stuck more than a day or two)
		local stalls = {}
		for i = 2, #firsts do
			local h = (firsts[i].Minutes - firsts[i - 1].Minutes) / 60
			if h > 12 then table.insert(stalls, ("%d:%.0fh"):format(firsts[i].Stage, h)) end
		end
		print(("STALLS	%s	%s	%s"):format(classId, pathId, if #stalls > 0 then table.concat(stalls, " ") else "none"))
	end
	-- TIDE (mode "tides"): fights on a rising zone vs the rest: share of time, win rate, gold per hour
	if TIDES then
		local r, c = tideStat.Rising, tideStat.Calm
		local function pct(a, b) return if b > 0 then 100 * a / b else 0 end
		print(("TIDE	%s	%s	rising %.0f%% of hours, win %.0f%% vs %.0f%% calm, gold/h %.2fx calm, fights %d / %d"):format(
			classId, pathId, pct(r[3], r[3] + c[3]), pct(r[2], r[1]), pct(c[2], c[1]),
			if c[3] > 0 and r[3] > 0 and c[4] > 0 then (r[4] / r[3]) / (c[4] / c[3]) else 0, r[1], c[1]))
	end
	-- GOLD: per 20-level band, gold earned per game hour (fights + selling) and where it went; Bank = gold held at the band's end
	do
		local function short(n)
			n = math.floor(n)
			for _, u in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
				if math.abs(n) >= u[1] then return ("%.1f%s"):format(n / u[1], u[2]) end
			end
			return tostring(n)
		end
		for _, b in ipairs({ 0, 20, 40, 60, 80, 100 }) do
			local r = LEDGER.Bands[b]
			if r and r.Hours > 0 then
				local inc = r.Earn + r.Sell
				local spent = r.Pet + r.Rune + r.Slot + r.Gear + r.Other
				local function pc(x) return if spent > 0 then math.floor(x / spent * 100 + 0.5) else 0 end
				print(("GOLD	%s	%s	L%d-%d	%.1fh	earn/h %s (sell %d%%)	spent %d%% of income: pet %d%% rune %d%% slot %d%% gear %d%% other %d%%	bank %s peak %s"):format(
					classId, pathId, if b == 0 then 1 else b, if b == 100 then 120 else b + 19, r.Hours, short(inc / r.Hours), if inc > 0 then math.floor(r.Sell / inc * 100 + 0.5) else 0,
					if inc > 0 then math.floor(spent / inc * 100 + 0.5) else 0, pc(r.Pet), pc(r.Rune), pc(r.Slot), pc(r.Gear), pc(r.Other), short(r.Bank), short(r.Peak)))
			end
		end
	end
	return { Stuck = stuck, Class = classId, Path = pathId .. (if PARTNER == "solo" then "" else "+" .. PARTNER .. (PARTNER_PATH and ("." .. PARTNER_PATH) or "")), Hours = clock / 3600, Level = profile.Season.Level, Frontier = profile.Season.HighestStage, Fights = fights,
		Durs = durs, LvAtStage = lvAtStage, Stones30 = stonesAt30, First = first, LevelAt = levelAt, Pet = pet, GearScore = gearScore, RarePets = rarePets, LossWhy = lossWhy, NormWhy = normWhy, Interrupts = interruptTally }
end

local paths = {}
for _, classId in ipairs({ "Warrior", "Cleric", "Mage", "Ranger", "Rogue", "Summoner" }) do
	for _, def in ipairs(m.Subclasses.Choices(classId, nil)) do table.insert(paths, { classId, def.Id }) end
end
local goal = tonumber(ARGS[1]) or 90
local seeds = tonumber(ARGS[2]) or 1
local only = ARGS[3]
local t0 = os.clock()
for _, p in ipairs(paths) do
	if only == nil or only == p[2] or only == p[1] then
		for sd = 1, seeds do
			local r = run(p[1], p[2], sd + (ARGS.SeedOffset or 0), goal)
			local lv = {}
			for _, g in ipairs({ 30, 60, 90 }) do table.insert(lv, ("L%d=%.1fh"):format(g, r.LevelAt[g] or -1)) end
			local boss = {}
			for s = 10, r.Frontier, 10 do
				local a, b = r.First[s - 1], r.First[s]
				table.insert(boss, ("%d:%s/%s/%dx/%.0fs"):format(s, a and ("%.0fm"):format(a.Minutes) or "-", b and ("%.0fm"):format(b.Minutes) or "-", b and b.Losses or -1, b and b.Seconds or -1))
			end
			local dl = {}
			for band = 0, 12 do if r.Durs[band] then table.insert(dl, ("s%d-%d=%.1fs(n%d)"):format(band * 10 + 1, band * 10 + 9, r.Durs[band][1] / r.Durs[band][2], r.Durs[band][2])) end end
			local ls = {} for _, st in ipairs({ 3, 5, 10, 15, 20, 30, 40, 50, 60, 70, 80, 90, 100 }) do if r.LvAtStage[st] then table.insert(ls, ("s%d:L%d"):format(st, r.LvAtStage[st])) end end
			if r.Stones30 then print(("STONES30 %s %s stones=%d stage=%d hours=%.1f fights=%d"):format(r.Class, r.Path, r.Stones30[1], r.Stones30[2], r.Stones30[3], r.Stones30[4])) end
			local why = {}
			for st = 60, r.Frontier + 10, 10 do
				local w = r.LossWhy[st]
				if w then local n = w[1] + w[2] table.insert(why, ("%d:n%d/timeout%d/wipe%d/bossleft%.0f%%/%.0fs/alive%.1f"):format(st, n, w[1], w[2], w[3] / n * 100, w[4] / n, w[5] / n)) end
			end
			local nw = {}
			for band = 81, 300, 10 do
				local w = r.NormWhy[band]
				if w then
					local f = {}
					for k, v in pairs(w.First) do table.insert(f, k .. "=" .. v) end
					table.sort(f)
					table.insert(nw, ("%d-%d:n%d/timeout%d/enemyleft%.0f%%/first[%s]"):format(band, band + 8, w.N, w.Timeout, w.Left / w.N * 100, table.concat(f, ",")))
				end
			end
			print("NORMWHY " .. r.Class .. " " .. r.Path .. " " .. table.concat(nw, " "))
			print("BOSSWHY " .. r.Class .. " " .. r.Path .. " " .. table.concat(why, " "))
			local it = {}
			for _, band in ipairs({ "20-50", "60-100", "110+" }) do
				local w = r.Interrupts and r.Interrupts[band]
				if w then
					table.insert(it, ("%s:fights%d/broken%d/landed%d"):format(band, w.Fights, w.Broken, w.Landed))
				end
			end
			print("INTERRUPT " .. r.Class .. " " .. r.Path .. " " .. table.concat(it, " "))
			print("LVST " .. r.Class .. " " .. r.Path .. " " .. table.concat(ls, " "))
			print("DUR " .. r.Class .. " " .. r.Path .. " " .. table.concat(dl, " "))
			print(("RESULT\t%s\t%s\tseed%d\tSTUCK=%s\tH=%.2f\tlv%d\tfr%d\tfights%d\tpet=%s\tgear=%.0f\t%s\tBOSS %s\tRARE %s"):format(r.Class, r.Path, sd, tostring(r.Stuck), r.Hours, r.Level, r.Frontier, r.Fights, tostring(r.Pet), r.GearScore, table.concat(lv, " "), table.concat(boss, " "), table.concat(r.RarePets, ",")))
		end
	end
end
print("elapsed", os.clock() - t0)
