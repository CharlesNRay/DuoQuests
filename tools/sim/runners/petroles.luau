-- Each Epic / Legendary pet in a party of four (owner Mage, Warrior, Cleric, Ranger), L60, every bar skill at level 60, Epic
-- gear: the pet's share of the PARTY's damage, the shields its owner absorbs, healing it does, and wins. For the pet roles
-- work (owner 2026-12-17: pets built for a role; Beastmaster pets may be big damage dealers).
-- Run (args: enemy scale, pet power scale): py -3 tools/sim/sync.py; cp tools/sim/runners/petroles.luau tools/sim/.build/hl6/; cd tools/sim/.build/hl6; luau petroles.luau
local Stages = require("./Stages"); local P = require("./ProfileTemplate"); local SR = require("./StageRunner")
local Gear = require("./Gear"); local Classes = require("./Config/Classes"); local PetConfig = require("./Config/Pets"); local Pets = require("./Pets")
local ARGS = { ... }
local FOE, PSK = tonumber(ARGS[1]) or 0.35, tonumber(ARGS[2]) or 1 -- enemy scale; pet strike + skill power scale (a what-if)
local LEVEL, STAGE, SEEDS = 60, 57, 3
local function hero(classId, petId, rank)
	local p = P.New()
	p.Permanent.UnlockedClasses[classId] = true; p.Season.ClassId = classId
	P.GrantClassStarters(p.Season, classId)
	p.Season.Level = LEVEL; p.Season.HighestStage = STAGE
	for _, id in ipairs(Classes[classId].AbilityPool) do p.Season.OwnedAbilities[id] = p.Season.OwnedAbilities[id] or true end
	p.Season.Loadouts[classId] = table.clone(Classes[classId].DefaultLoadout)
	p.Season.SkillState = p.Season.SkillState or {}
	for id in pairs(p.Season.OwnedAbilities) do p.Season.SkillState[id] = { Rank = LEVEL, Copies = 0 } end
	for _, t in ipairs(Gear.Types) do for _ = 1, if t == "Ring" then 2 else 1 do Gear.Grant(p, STAGE, { Slot = t, Rarity = "Epic", Roll = 1 }) end end
	Gear.EquipBest(p)
	p.Permanent.Pets = {}
	if petId then
		p.Permanent.Pets = { [petId] = true }; p.Permanent.PetLevels = { [petId] = LEVEL }; p.Permanent.PetRanks = { [petId] = rank }
		Pets.Equip(p, petId)
	end
	return p
end
local ids = {}
for id, def in pairs(PetConfig.Defs) do
	if def.Rarity == "Epic" or def.Rarity == "Legendary" then table.insert(ids, id) end
end
table.sort(ids, function(a, b)
	local ra, rb = PetConfig.Defs[a].Rarity, PetConfig.Defs[b].Rarity
	if ra ~= rb then return ra == "Epic" end
	return a < b
end)
table.insert(ids, 1, "none")
if PSK ~= 1 then
	for _, def in pairs(PetConfig.Defs) do def.SkillPower = (def.SkillPower or def.Power or 1) * PSK end
end
for _, petId in ipairs(ids) do
	for _, rank in ipairs({ 1, 6 }) do
		if petId == "none" and rank == 6 then continue end
		local team = { { Id = "1", Name = "Mage", Profile = hero("Mage", if petId == "none" then nil else petId, rank) } }
		for i, c in ipairs({ "Warrior", "Cleric", "Ranger" }) do table.insert(team, { Id = tostring(i + 1), Name = c, Profile = hero(c) }) end
		local pet, all, wins, absorbed, time = 0, 0, 0, 0, 0
		for seed = 1, SEEDS do
			local o = SR.Run(team, STAGE, 8800 + seed, nil, true, { NoRewards = true, Metrics = true, Enemies = Stages.NewEnemies(STAGE, FOE) })
			if o.Won then wins += 1 end
			time += o.Duration or 0
			for _, e in ipairs(o.Events or {}) do
				if e.Type == "Damage" and e.Source ~= e.Target and type(e.Target) == "string" and e.Target:find("^e") then
					all += e.Amount or 0
					if type(e.Tag) == "string" and e.Tag:sub(1, 4) == "Pet_" or e.PetHit then pet += e.Amount or 0 end
				end
			end
			for id, row in pairs(o.Metrics and o.Metrics.Entities or {}) do absorbed += row.Absorbed or 0 end
		end
		local def = PetConfig.Defs[petId]
		print(("PETROLE %-12s %-9s rank %d  party dmg share %3.0f%%  party dmg %8.0f  absorbed %7.0f  wins %d/%d  %.0fs"):format(
			petId, def and def.Rarity or "-", rank, 100 * pet / math.max(1, all), all / SEEDS, absorbed / SEEDS, wins, SEEDS, time / SEEDS))
	end
end
