-- Pet ladder (2026-12-15): how strong each Epic and Legendary pet makes a hero at every rank. A level-LV hero (no gear, its
-- class starters, the pet at level LV) fights ALONE at stage STAGE; the enemies' health and attack are scaled until it wins
-- 2 of 3 (like balance90's SHARE probe). worth = that multiplier with the pet / without any pet.
-- Owner rule: a rank 1 Legendary beats every Epic below max rank; a max-rank Epic beats a rank 1 Legendary.
-- Run: py -3 tools/sim/sync.py; cp tools/sim/runners/petladder.luau tools/sim/.build/hl6/; cd tools/sim/.build/hl6; luau petladder.luau -a Class [party] [EL]
local P = require("./ProfileTemplate")
local SR = require("./StageRunner")
local Stages = require("./Stages")
local PetConfig = require("./Config/Pets")
local Pets = require("./Pets")
local Gear = require("./Gear")

local argv = { ... }
local CLASS = argv[1] or "Mage"
local PARTY = argv[2] == "party" -- the hero with three class companions (no pets): how players really fight
local ONLY = argv[3] -- "EL": Epic and Legendary pets only
local COMPS = { Mage = { "Warrior", "Cleric", "Ranger" }, Warrior = { "Cleric", "Mage", "Ranger" }, Ranger = { "Warrior", "Cleric", "Mage" } }
local LV, STAGE = 60, 60

local function hero(petId, rank, classId)
	classId = classId or CLASS
	local p = P.New()
	p.Permanent.UnlockedClasses[classId] = true
	p.Season.ClassId = classId
	P.GrantClassStarters(p.Season, classId)
	p.Season.Level = LV
	p.Season.HighestStage = 100
	-- Epic gear of every type at the stage (like the Test cheats "Epic gear"): a hero that fights like a player, not a naked one
	for _, t in ipairs(Gear.Types) do
		for _ = 1, if t == "Ring" then 2 else 1 do
			Gear.Grant(p, STAGE, { Slot = t, Rarity = "Epic", Roll = 1 })
		end
	end
	Gear.EquipBest(p)
	p.Permanent.Pets = {}
	if petId then
		p.Permanent.Pets = { [petId] = true }
		p.Permanent.PetLevels = { [petId] = LV }
		p.Permanent.PetRanks = { [petId] = rank }
		Pets.Equip(p, petId)
	end
	return p
end

local function wins(t, mult)
	local w = 0
	for k = 1, 3 do
		local o = SR.Run(t, STAGE, 7130000 + k, nil, false, { NoRewards = true, Enemies = Stages.NewEnemies(STAGE, mult) })
		if o.Won then w += 1 end
		if w >= 2 or (k - w) >= 2 then break end
	end
	return w >= 2
end
local function power(petId, rank)
	local t = { { Id = "1", Name = CLASS, Profile = hero(petId, rank) } }
	if PARTY then
		for i, c in ipairs(COMPS[CLASS] or COMPS.Mage) do
			table.insert(t, { Id = tostring(i + 1), Name = c, Profile = hero(nil, 1, c) })
		end
	end
	local lo, hi = 1 / 1024, 1024
	if not wins(t, lo) then return lo end
	if wins(t, hi) then return hi end
	for _ = 1, 14 do
		local mid = math.sqrt(lo * hi)
		if wins(t, mid) then lo = mid else hi = mid end
	end
	return math.sqrt(lo * hi)
end

local base = power(nil, 1)
print(("PETLADDER %s level %d stage %d, no pet x%.3g"):format(CLASS, LV, STAGE, base))
local ranks = {}
for r = 1, PetConfig.MaxRank do table.insert(ranks, r) end
for _, id in ipairs(PetConfig.Order) do
	local def = PetConfig.Defs[id]
	if ONLY == nil or def.Rarity == "Epic" or def.Rarity == "Legendary" then
		local cells = {}
		for _, r in ipairs(ranks) do
			table.insert(cells, ("%5.2f"):format(power(id, r) / base))
		end
		print(("PET\t%-12s\t%-9s\t%s\t%s"):format(id, def.Rarity, if def.Wish then "wish" elseif def.Guild then "guild" elseif def.Reward then "prize" else "other", table.concat(cells, "\t")))
	end
end
