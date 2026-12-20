-- Beastmaster with each kind of pet (owner 2026-12-19: Beastmaster skills work with damage, tank AND support pets).
-- A Ranger (path from arg 3: Beastmaster or Sharpshooter) + Warrior + Cleric + Mage, L60, skills at level 60, Epic gear,
-- the Ranger holds ONE pet (rank 1, or two pets for a Beastmaster with arg 4 "two"). Prints fight time, wins, the
-- Ranger's own share of party damage (its pets included), healing and shields the Ranger's side gave.
-- Run: cp runners/bmroles.luau .build/hl6/; cd .build/hl6; luau bmroles.luau -a FOE PATH [two]
local Stages = require("./Stages"); local P = require("./ProfileTemplate"); local SR = require("./StageRunner")
local Gear = require("./Gear"); local Classes = require("./Config/Classes"); local Pets = require("./Pets")
local Subclasses = require("./Subclasses"); local PetConfig = require("./Config/Pets")
local ARGS = { ... }
local FOE, PATH, TWO = tonumber(ARGS[1]) or 0.35, ARGS[2] or "Beastmaster", ARGS[3] == "two"
-- what-ifs (args 4-7, "-" = keep): Beastmaster PetDamage mod, PetBoost SkillLevels, PetBoost Stats, PetPowerFromSkills
local SubDefs = require("./Config/Subclasses")
local bm = (SubDefs.Defs or SubDefs).Beastmaster
local function knob(i) local v = ARGS[i]; return if v and v ~= "-" then tonumber(v) else nil end
if knob(4) then
	local found = false
	for _, m in ipairs(bm.Mods) do if m.Stat == "PetDamage" then m.Value = knob(4); found = true end end
	if not found then table.insert(bm.Mods, { Stat = "PetDamage", Mode = "Mul", Value = knob(4) }) end
end
if knob(5) then bm.PetBoost.SkillLevels = knob(5) end
if knob(6) then bm.PetBoost.Stats = knob(6) end
if knob(7) then bm.PetPowerFromSkills = knob(7) end
if ARGS[9] == "nocmd" then -- Call of the Wild without its PetCommand
	local A = require("./Config/Abilities")
	for i = #A.CallOfTheWild.Effects, 1, -1 do if A.CallOfTheWild.Effects[i].Type == "PetCommand" then table.remove(A.CallOfTheWild.Effects, i) end end
end
if knob(10) then require("./Combat/Simulation").PET_BUFF_SHARE = knob(10) end
if knob(8) then for _, m in ipairs(bm.Mods) do if m.Stat == "DamageDealt" then m.Value = knob(8) end end end
local LEVEL, STAGE, SEEDS = 60, 57, 4
local BARS = {
	Beastmaster = { "GuardianBeast", "CallOfTheWild", "PackTakedown", "SicEm" },
}
local function hero(classId, path, petIds)
	local p = P.New()
	p.Permanent.UnlockedClasses[classId] = true; p.Season.ClassId = classId
	P.GrantClassStarters(p.Season, classId)
	p.Season.Level = LEVEL; p.Season.HighestStage = STAGE
	for _, id in ipairs(Classes[classId].AbilityPool) do p.Season.OwnedAbilities[id] = p.Season.OwnedAbilities[id] or true end
	p.Season.Loadouts[classId] = table.clone(Classes[classId].DefaultLoadout)
	if path then
		local def = Subclasses.Defs and Subclasses.Defs[path]
		for _, id in ipairs(Subclasses.SkillIds(path)) do p.Season.OwnedAbilities[id] = true end
		local ok, err = Subclasses.Choose(p, classId, path)
		assert(ok ~= false, tostring(err))
		if BARS[path] then p.Season.Loadouts[classId] = table.clone(BARS[path]) end
		local _ = def
	end
	p.Season.SkillState = p.Season.SkillState or {}
	for id in pairs(p.Season.OwnedAbilities) do p.Season.SkillState[id] = { Rank = LEVEL, Copies = 0 } end
	for _, t in ipairs(Gear.Types) do for _ = 1, if t == "Ring" then 2 else 1 do Gear.Grant(p, STAGE, { Slot = t, Rarity = "Epic", Roll = 1 }) end end
	Gear.EquipBest(p)
	p.Permanent.Pets = {}
	for _, petId in ipairs(petIds or {}) do
		p.Permanent.Pets[petId] = true
		p.Permanent.PetLevels = p.Permanent.PetLevels or {}; p.Permanent.PetLevels[petId] = LEVEL
		p.Permanent.PetRanks = p.Permanent.PetRanks or {}; p.Permanent.PetRanks[petId] = 1
		Pets.Equip(p, petId)
	end
	return p
end
local sets = {
	{ "none" }, { "EmberDrake" }, { "Stormhorn" }, { "Thornback" }, { "Colossling" }, { "Starbun" }, { "Aurora" }, { "Laurelwing" },
	{ "Frostwing" }, { "Oathgriffin" },
}
if TWO then
	sets = { { "EmberDrake", "Stormhorn" }, { "EmberDrake", "Colossling" }, { "EmberDrake", "Aurora" }, { "Colossling", "Aurora" }, { "Thornback", "Starbun" } }
end
for _, set in ipairs(sets) do
	local pets = if set[1] == "none" then {} else set
	local team = { { Id = "1", Name = "Ranger", Profile = hero("Ranger", PATH, pets) } }
	for i, c in ipairs({ "Warrior", "Cleric", "Mage" }) do table.insert(team, { Id = tostring(i + 1), Name = c, Profile = hero(c) }) end
	local mine, all, wins, time, heal = 0, 0, 0, 0, 0
	for seed = 1, SEEDS do
		local o = SR.Run(team, STAGE, 9100 + seed, nil, true, { NoRewards = true, Metrics = true, Enemies = Stages.NewEnemies(STAGE, FOE) })
		if o.Won then wins += 1 end
		time += o.Duration or 0
		for _, e in ipairs(o.Events or {}) do
			if e.Type == "Damage" and e.Source ~= e.Target and type(e.Target) == "string" and e.Target:find("^e") then
				all += e.Amount or 0
				if e.Source == "1" then mine += e.Amount or 0 end
			elseif e.Type == "Heal" and e.Source == "1" then
				heal += e.Amount or 0
			end
		end
	end
	local roles = {}
	for _, id in ipairs(pets) do table.insert(roles, (PetConfig.Defs[id].Role or "?"):sub(1, 1)) end
	print(("BMROLE %-12s %-24s %-4s ranger share %3.0f%%  heal %8.0f  wins %d/%d  %.0fs"):format(
		PATH, table.concat(set, "+"), table.concat(roles, ""), 100 * mine / math.max(1, all), heal / SEEDS, wins, SEEDS, time / SEEDS))
end
