-- Pet calibration (2026-12-15): for each Epic / Legendary pet, the Power that puts its rank 1 worth (petladder's measure:
-- hero alone, Epic gear, level 60, stage 60; mean of log worth over Mage, Warrior, Ranger) on its target.
-- Run: cp petladder.luau petcalib.luau into .build/hl6; luau petcalib.luau -a <group 1..4>
local P = require("./ProfileTemplate")
local SR = require("./StageRunner")
local Stages = require("./Stages")
local PetConfig = require("./Config/Pets")
local Pets = require("./Pets")
local Gear = require("./Gear")

local GROUP, GROUPS = tonumber((...)) or 1, 4
local LV, STAGE = 60, 60
local CLASSES = { "Mage", "Warrior", "Ranger" }
-- Legendary rank 1 sits between an Epic at rank 5 (~3.6) and rank 6 (~4.3); prize Epics are plain Epics (Spiritling, which
-- grows fastest with rank, starts lower so its rank 5 stays under a rank 1 Legendary)
local TARGET = { Epic = 1.9, EpicPrize = 1.9, Legendary = 3.95, Spiritling = 1.65 }
local ONLY = { Legendary = true, Prize = true } -- what this pass recalibrates (wishable / guild Epics were set on the first pass)

local function hero(classId, petId)
	local p = P.New()
	p.Permanent.UnlockedClasses[classId] = true
	p.Season.ClassId = classId
	P.GrantClassStarters(p.Season, classId)
	p.Season.Level = LV
	p.Season.HighestStage = 100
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
local function power(classId, petId)
	local t = { { Id = "1", Name = classId, Profile = hero(classId, petId) } }
	local lo, hi = 1 / 1024, 1024
	for _ = 1, 16 do
		local mid = math.sqrt(lo * hi)
		if wins(t, mid) then lo = mid else hi = mid end
	end
	return math.sqrt(lo * hi)
end
local base = {}
for _, c in ipairs(CLASSES) do base[c] = power(c, nil) end
local function worth(petId)
	local s = 0
	for _, c in ipairs(CLASSES) do s += math.log(power(c, petId) / base[c]) end
	return math.exp(s / #CLASSES)
end

local i = 0
for _, id in ipairs(PetConfig.Order) do
	local def = PetConfig.Defs[id]
	if def.Rarity == "Legendary" or (def.Rarity == "Epic" and def.Reward) then
		i += 1
		if (i - 1) % GROUPS + 1 == GROUP then
			local target = if TARGET[id] then TARGET[id] elseif def.Rarity == "Legendary" then TARGET.Legendary elseif def.Reward then TARGET.EpicPrize else TARGET.Epic
			local old = def.Power or 1
			local lo, hi = math.log(0.15), math.log(4)
			for _ = 1, 8 do
				local mid = (lo + hi) / 2
				def.Power = math.exp(mid)
				if worth(id) < target then lo = mid else hi = mid end
			end
			def.Power = math.exp((lo + hi) / 2)
			print(("CALIB\t%s\t%s\told %.2f\tnew %.2f\tworth %.2f (target %.2f)"):format(id, def.Rarity, old, def.Power, worth(id), target))
		end
	end
end
