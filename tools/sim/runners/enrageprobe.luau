-- Time-enrage probe: a geared-less party fights a boss whose timer is 1 s, so the enrage starts at once; prints how long the party lasts.
-- Run: cp runners/enrageprobe.luau .build/hl6/ && cd .build/hl6 && luau enrageprobe.luau
local P = require("./ProfileTemplate"); local SR = require("./StageRunner"); local S = require("./Stages"); local C = require("./Config/Stages")
local function hero(c, lv, st)
	local p = P.New(); p.Permanent.UnlockedClasses[c] = true; p.Season.ClassId = c; P.GrantClassStarters(p.Season, c); p.Season.Level = lv; p.Season.HighestStage = st
	return p
end
for _, cfg in ipairs({ { 3, 1 }, { 5, 1 }, { 8, 1 }, { 12, 1 } }) do
	C.TimeEnrage = { Seconds = 40, Attack = cfg[1], AttackSpeed = 2, Skills = 2 }
	S.TimeEnrage = C.TimeEnrage
	for _, st in ipairs({ 30, 60, 100 }) do
		local lasts, n = {}, 12
		for seed = 1, n do
			local team = {}
			for i, c in ipairs({ "Warrior", "Cleric", "Mage", "Rogue" }) do team[i] = { Id = tostring(i), Name = c, Profile = hero(c, st, st) } end
			local o = SR.Run(team, st, seed, SR.UltimateFor(team, st, nil), true, { MaxSeconds = 1 })
			table.insert(lasts, o.Duration - 1)
		end
		table.sort(lasts)
		print(("attack x%d stage %d: party lasts after enrage min %.1f median %.1f max %.1f s"):format(cfg[1], st, lasts[1], lasts[n // 2], lasts[n]))
	end
end
