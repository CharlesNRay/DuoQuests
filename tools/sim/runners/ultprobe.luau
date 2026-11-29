-- Ultimate probe (2026-11-28): how much each party ultimate is worth. A four-hero party (Warrior, Cleric, Mage, Ranger)
-- in Epic gear for the stage fights it once with no ultimate and once with every ultimate forced in (any id: the sim
-- does not check the pair). Prints, per ultimate: win rate, mean time of the wins (speed), the ultimate's share of the
-- party's damage, the enemy health left when a lost fight ended (shows value in fights that are lost) and how long the
-- party lasted. Pick an easy stage (all won: speed tells) and a hard one (all lost: health left / lasted tell).
-- Run: py -3 sync.py, copy into .build/hl6, ~/bin/luau.exe ultprobe.luau -a <hero level> <seeds> <stage> [ult level]
local P = require("./ProfileTemplate")
local SR = require("./StageRunner")
local Gear = require("./Gear")
local UltCfg = require("./Config/Ultimates")
local args = { ... }
local LEVEL = tonumber(args[1]) or 20
local SEEDS = tonumber(args[2]) or 30
local STAGE = tonumber(args[3]) or 12
local ULT_LEVEL = tonumber(args[4]) or 1
local CLASSES = { "Warrior", "Cleric", "Mage", "Ranger" }

local function hero(c)
	local p = P.New()
	p.Permanent.UnlockedClasses[c] = true
	p.Season.ClassId = c
	P.GrantClassStarters(p.Season, c)
	p.Season.Level = LEVEL
	p.Season.HighestStage = STAGE
	for _, t in ipairs(Gear.Types) do
		Gear.Grant(p, STAGE, { Slot = t, Rarity = "Epic", Roll = 1 })
	end
	Gear.FillEmpty(p)
	return p
end

local members = {}
for i, c in ipairs(CLASSES) do
	members[i] = { Id = tostring(i), Name = c, Profile = hero(c) }
end

local function run(ultId)
	local wins, time, ultDmg, allDmg, left, lasted = 0, 0, 0, 0, 0, 0
	for seed = 1, SEEDS do
		local o = SR.Run(members, STAGE, seed, if ultId then { Id = ultId, Level = ULT_LEVEL } else nil, true, { NoRewards = true })
		if o.Won then
			wins += 1
			time += o.Duration
		end
		lasted += o.Duration
		local maxHp, hp = {}, {}
		for _, r in ipairs(o.Roster) do
			if r.Team == "Enemy" then
				maxHp[r.Id], hp[r.Id] = r.MaxHealth, r.MaxHealth
			end
		end
		for _, e in ipairs(o.Events) do
			if e.Type == "Damage" then
				local s = tonumber(e.Source or "")
				if s and s <= 4 and not e.Sacrifice then
					allDmg += e.Amount
					if e.Tag == ultId then
						ultDmg += e.Amount
					end
				end
				if hp[e.Target] and e.TargetHealth then
					hp[e.Target] = e.TargetHealth
				end
			end
		end
		local h, m = 0, 0
		for id, mx in pairs(maxHp) do
			h += math.max(0, hp[id])
			m += mx
		end
		left += if m > 0 and not o.Won then h / m else 0
	end
	return { wins / SEEDS, if wins > 0 then time / wins else 0, if allDmg > 0 then ultDmg / allDmg else 0, left / SEEDS, lasted / SEEDS }
end

local base = run(nil)
print(("ULT hero level %d, stage %d, ult level %d, %d seeds | none: win %.0f%% time %.1fs hp left %.1f%% lasted %.1fs"):format(LEVEL, STAGE, ULT_LEVEL, SEEDS, base[1] * 100, base[2], base[4] * 100, base[5]))
local rows = {}
for id, def in pairs(UltCfg.Defs) do
	table.insert(rows, { Id = id, Unlock = def.UnlockStage or 1, R = run(id) })
end
table.sort(rows, function(a, b)
	if a.R[1] ~= b.R[1] then
		return a.R[1] > b.R[1]
	end
	if a.R[4] ~= b.R[4] then
		return a.R[4] < b.R[4]
	end
	return a.R[2] < b.R[2]
end)
for _, row in ipairs(rows) do
	local r = row.R
	local speed = if base[2] > 0 and r[2] > 0 then (r[2] / base[2] - 1) * 100 else 0
	print(("ULT\t%-18s unlock %3d\twin %3.0f%%\ttime %5.1fs (%+4.0f%%)\tult dmg %4.1f%%\thp left %4.1f%%\tlasted %5.1fs"):format(
		row.Id, row.Unlock, r[1] * 100, r[2], speed, r[3] * 100, r[4] * 100, r[5]))
end
