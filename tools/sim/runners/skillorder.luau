-- skillorder: one power number per skill (damage + healing + shields + status value per second, the skill alone in
-- the bar, averaged over a boss stage and a pack stage), so unlocks can go weakest first (Config/SkillProgress
-- Unlocks.ClassOrder / PathOrder). Class skills are measured without a path, path skills with their path picked.
-- Run: cp tools/sim/runners/skill*.luau .build/hl6/; cd .build/hl6; luau skillorder.luau
-- (measure code copied from skillrank:) Skill ranking by category: each skill alone in the loadout (so every hit, heal, shield, status and minion is its own),
-- a gearless level-LV hero (skills rank RANK) with three companions. Output per second of fight:
--   Single: damage on a boss stage (one target)   AoE: damage on a pack stage   Heal: healing   Shield: damage soaked
--   Buff / Debuff: damage its statuses added or kept off   Summon: its minions' damage
-- Within a class and category the best skill may be single-purpose; every other one should have a second purpose
-- (skillcats flags PURE). Run: cp tools/sim/runners/skill*.luau .build/hl6/; cd .build/hl6; luau skillrank.luau
local P = require("./ProfileTemplate")
local SR = require("./StageRunner")
local Skills = require("./Skills")
local Abilities = require("./Config/Abilities")
local Statuses = require("./Config/Statuses")
local Cats = require("./skillcats")
local Stages = require("./Stages")
local Sub = require("./Subclasses")
local Classes = require("./Config/Classes")
local SU = require("./SkillUnlocks")
local SubCfg = require("./Config/Subclasses")

local LV, RANK, N, HEALTH = 60, 10, 8, 2.5
local BOSS_STAGE, PACK_STAGE = 10, 12
local COMPANIONS = { Warrior = { "Cleric", "Mage", "Ranger" }, Cleric = { "Warrior", "Mage", "Ranger" }, Mage = { "Warrior", "Cleric", "Ranger" },
	Ranger = { "Warrior", "Cleric", "Mage" }, Rogue = { "Warrior", "Cleric", "Mage" }, Summoner = { "Warrior", "Cleric", "Mage" } }

local PATH = nil
local function hero(c, loadout)
	local p = P.New()
	p.Permanent.UnlockedClasses[c] = true
	p.Season.ClassId = c
	P.GrantClassStarters(p.Season, c)
	p.Season.Level = LV
	p.Season.HighestStage = 100
	p.Season.SkillState = {}
	for _, id in ipairs(Skills.AllSkills(c)) do
		p.Season.OwnedAbilities[id] = true
		p.Season.SkillState[id] = { Tier = "Common", Rank = RANK, XP = 0 }
	end
	if PATH and loadout then
		p.Season.Subclasses = { [c] = PATH }
		for _, id in ipairs(Sub.AllSkillIds(c)) do
			p.Season.OwnedAbilities[id] = true
			p.Season.SkillState[id] = { Rank = RANK, XP = 0 }
		end
	end
	if loadout then
		p.Season.Loadouts[c] = loadout
	end
	return p
end

local function statusesOf(id)
	local out = {}
	for _, e in ipairs(Abilities[id].Effects or {}) do
		if e.Type == "ApplyStatus" and e.Status then
			out[e.Status] = true
		end
	end
	return out
end

local function measure(c, id, stage)
	local mine = statusesOf(id)
	local dmg, heal, absorb, fx, secs, casts = 0, 0, 0, 0, 0, 0
	for seed = 1, N do
		local team = { { Id = "1", Name = c, Profile = hero(c, { id }) } }
		for i, other in ipairs(COMPANIONS[c]) do
			table.insert(team, { Id = tostring(i + 1), Name = other, Profile = hero(other, nil) })
		end
		local enemies = Stages.NewEnemies(stage)
		for _, en in ipairs(enemies) do -- tougher enemies: fights long enough for every cooldown to come round
			en.Stats.DamageTaken = (en.Stats.DamageTaken or 1) / HEALTH -- takes less damage instead of more health, so % health effects stay true
		end
		local o = SR.Run(team, stage, seed, nil, true, { Metrics = true, Enemies = enemies, MaxSeconds = 120 })
		secs += o.Duration
		local minions = {}
		for _, e in ipairs(o.Events) do
			if e.Type == "Cast" and e.Source == "1" and e.Ability == id then
				casts += 1
			elseif e.Type == "Spawn" and e.Source == "1" and e.Entity then
				minions[e.Entity.Id] = true
			elseif e.Type == "Damage" and not e.Sacrifice then
				if (e.Source == "1" and (e.Tag == id or mine[e.Tag or ""])) or minions[e.Source or ""] then
					dmg += e.Amount or 0
				end
			elseif e.Type == "Heal" and e.Source == "1" and e.Tag ~= "Lifesteal" then
				heal += e.Amount or 0
			end
		end
		local row = o.Metrics.Entities["1"] or {}
		absorb += row.Absorbed or 0
		for statusId, r in pairs(o.Metrics.Statuses or {}) do
			if mine[statusId] and not (Statuses[statusId] or {}).Dot then
				fx += (r.Extra or 0) + (r.Mitigated or 0)
			end
		end
	end
	secs = math.max(secs, 1)
	return { Dmg = dmg / secs, Heal = heal / secs, Absorb = absorb / secs, Fx = fx / secs, Casts = casts / N, Secs = secs / N }
end


local function power(c, id)
	local total = 0
	for _, stage in ipairs({ BOSS_STAGE, PACK_STAGE }) do
		local m = measure(c, id, stage)
		total += m.Dmg + m.Heal + m.Absorb + m.Fx
	end
	return total / 2
end

local function ranked(c, ids)
	local rows = {}
	for _, id in ipairs(ids) do
		table.insert(rows, { Id = id, P = power(c, id) })
	end
	table.sort(rows, function(a, b)
		return a.P < b.P
	end)
	return rows
end

local function show(label, rows)
	local parts, names = {}, {}
	for _, r in ipairs(rows) do
		table.insert(parts, ("%s %.0f"):format(r.Id, r.P))
		table.insert(names, '"' .. r.Id .. '"')
	end
	print(("ORDER %-12s %s"):format(label, table.concat(parts, " < ")))
	print(("LUA %s = { %s },"):format(label, table.concat(names, ", ")))
end

local only = ... -- luau skillorder.luau -a Mage
for _, c in ipairs({ "Warrior", "Cleric", "Mage", "Ranger", "Rogue", "Summoner" }) do
	if only == nil or only == c then
		PATH = nil
		local starters = {}
		for _, id in ipairs(Classes[c].DefaultLoadout) do
			table.insert(starters, ("%s %.0f"):format(id, power(c, id)))
		end
		print(("START %-12s %s"):format(c, table.concat(starters, ", ")))
		show(c, ranked(c, SU.ClassOrder(c)))
		for pid, def in pairs(SubCfg.Defs) do
			local root = Sub.Chain(pid)[1]
			if root and root.Parent == c then
				PATH = pid
				show(pid, ranked(c, def.Skills or {}))
			end
		end
	end
end
