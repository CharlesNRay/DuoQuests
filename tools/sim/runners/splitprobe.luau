-- Who deals a hero's damage: basic attacks, skills (with their DoTs) or the pet. Hero ALONE, Epic gear, no pet, default bar,
-- every bar skill at the hero's level (2026-12-19: the bot's SPLIT said Ranger skills add ~0% from levels).
-- Run: py -3 tools/sim/sync.py; cp tools/sim/runners/splitprobe.luau tools/sim/.build/hl6/; cd tools/sim/.build/hl6; luau splitprobe.luau
local Stages = require("./Stages"); local P = require("./ProfileTemplate"); local SR = require("./StageRunner")
local Gear = require("./Gear"); local Classes = require("./Config/Classes")
local LEVEL, STAGE = tonumber((...)) or 60, 60
local function hero(classId)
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
	return p
end
for _, classId in ipairs({ "Warrior", "Cleric", "Mage", "Ranger", "Rogue", "Summoner" }) do
	local split = { Basic = 0, Skills = 0, Pets = 0 }
	local bySkill = {}
	local team = { { Id = "1", Name = classId, Profile = hero(classId) } }
	for seed = 1, 3 do
		local foes = Stages.NewEnemies(STAGE, 0.5)
		local o = SR.Run(team, STAGE, 7700 + seed, nil, true, { NoRewards = true, Enemies = foes })
		for _, e in ipairs(o.Events or {}) do
			if e.Type == "Damage" and e.Source ~= e.Target and type(e.Target) == "string" and e.Target:find("^e") then
				local key = if e.Source ~= "1" or (type(e.Tag) == "string" and e.Tag:sub(1, 4) == "Pet_") then "Pets" elseif e.Tag == "BasicAttack" then "Basic" else "Skills"
				split[key] += e.Amount or 0
				if key == "Skills" then bySkill[tostring(e.Tag)] = (bySkill[tostring(e.Tag)] or 0) + (e.Amount or 0) end
			end
		end
	end
	local dealt = math.max(1, split.Basic + split.Skills + split.Pets)
	local parts = {}
	for tag, d in pairs(bySkill) do table.insert(parts, ("%s %.0f%%"):format(tag, 100 * d / dealt)) end
	table.sort(parts)
	print(("SPLITPROBE %-8s L%d  basic %3.0f%%  skills %3.0f%%  minions/pet %3.0f%%  | %s"):format(classId, LEVEL, 100 * split.Basic / dealt, 100 * split.Skills / dealt, 100 * split.Pets / dealt, table.concat(parts, ", ")))
end
