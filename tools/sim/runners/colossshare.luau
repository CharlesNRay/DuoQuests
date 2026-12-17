-- Colossling share of party damage (owner 2026-12-17: a tank pet, less damage). Old = before the change, new = config now.
-- Run: py -3 tools/sim/sync.py; cp tools/sim/runners/colossshare.luau tools/sim/.build/hl6/; cd tools/sim/.build/hl6; luau colossshare.luau
local Stages = require("./Stages"); local P = require("./ProfileTemplate"); local SR = require("./StageRunner"); local FS = require("./FightStats")
local PetConfig = require("./Config/Pets"); local Abil = require("./Config/Abilities"); local Pets = require("./Pets"); local Gear = require("./Gear")
local function hero(classId, lv, stage, petId, rank)
	local p = P.New()
	p.Permanent.UnlockedClasses[classId] = true; p.Season.ClassId = classId
	P.GrantClassStarters(p.Season, classId)
	p.Season.Level = lv; p.Season.HighestStage = stage
	for _, t in ipairs(Gear.Types) do for _ = 1, if t == "Ring" then 2 else 1 do Gear.Grant(p, stage, { Slot = t, Rarity = "Epic", Roll = 1 }) end end
	Gear.EquipBest(p)
	p.Permanent.Pets = {}
	if petId then
		p.Permanent.Pets = { [petId] = true }; p.Permanent.PetLevels = { [petId] = lv }; p.Permanent.PetRanks = { [petId] = rank }
		Pets.Equip(p, petId)
	end
	return p
end
local def, ab = PetConfig.Defs.Colossling, Abil.Pet_Colossling
local newSP, newEff = def.SkillPower, ab.Effects
local oldEff = { { Type = "Damage", Target = "AllEnemies", Multiplier = 2.88, PerLevel = { Multiplier = 0.24 } }, newEff[#newEff] }
for _, cls in ipairs({ "Warrior", "Rogue", "Mage" }) do
	for _, rank in ipairs({ 1, 6 }) do
		for _, ver in ipairs({ "old", "new" }) do
			def.SkillPower = if ver == "old" then nil else newSP
			ab.Effects = if ver == "old" then oldEff else newEff
			local lv, stage = 60, 45
			local comps = { Warrior = { "Cleric", "Mage", "Ranger" }, Rogue = { "Warrior", "Cleric", "Mage" }, Mage = { "Warrior", "Cleric", "Ranger" } }
			local team = { { Id = "1", Name = cls, Profile = hero(cls, lv, stage, "Colossling", rank) } }
			for i, c in ipairs(comps[cls]) do table.insert(team, { Id = tostring(i + 1), Name = c, Profile = hero(c, lv, stage) }) end
			local pet, all, wins, shield = 0, 0, 0, 0
			for seed = 1, 4 do
				local o = SR.Run(team, stage, 9100 + seed, nil, true, { NoRewards = true, Metrics = true, Enemies = Stages.NewEnemies(stage, 0.4) })
				if o.Won then wins += 1 end
				local st = FS.Compute(o)
				for _, r in ipairs(st.Rows) do all += r.Damage; if r.Kind == "Pet" then pet += r.Damage end end
				for id, row in pairs(o.Metrics and o.Metrics.Entities or {}) do if id == "1" then shield += row.Absorbed or 0 end end
			end
			print(("COLOSS %-8s rank %d %s  pet share %d%%  wins %d/4  hero 1 shields absorbed %d"):format(cls, rank, ver, math.floor(pet / math.max(1, all) * 100), wins, math.floor(shield / 4)))
		end
	end
end
