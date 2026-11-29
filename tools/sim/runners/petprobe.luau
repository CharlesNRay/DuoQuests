-- Pet probe (2026-11-29): a Beastmaster party fight with the second pet fighting vs not. Four heroes (Ranger
-- Beastmaster + Warrior, Cleric, Mage) in Epic gear; prints win rate, mean win time and the pets' damage share.
-- Run: py -3 sync.py, copy into .build/hl6, ~/bin/luau.exe petprobe.luau -a <level> <seeds> <stage>
local P = require("./ProfileTemplate")
local SR = require("./StageRunner")
local Gear = require("./Gear")
local Pets = require("./Pets")
local args = { ... }
local LEVEL = tonumber(args[1]) or 60
local SEEDS = tonumber(args[2]) or 20
local STAGE = tonumber(args[3]) or 60

local function hero(c, path, pets)
	local p = P.New()
	p.Permanent.UnlockedClasses[c] = true
	p.Season.ClassId = c
	P.GrantClassStarters(p.Season, c)
	p.Season.Level = LEVEL
	p.Season.HighestStage = STAGE
	if path then
		p.Season.Subclasses = { [c] = path }
	end
	for _, t in ipairs(Gear.Types) do
		Gear.Grant(p, STAGE, { Slot = t, Rarity = "Epic", Roll = 1 })
	end
	Gear.FillEmpty(p)
	if pets then
		p.Permanent.Pets = p.Permanent.Pets or {}
		for _, id in ipairs(pets) do
			p.Permanent.Pets[id] = true
		end
		Pets.Equip(p, pets[1])
		if pets[2] then
			print("equip2", Pets.EquipSecond(p, pets[2]))
		end
	end
	return p
end

local function run(withSecond)
	local members = {
		{ Id = "1", Name = "Ranger", Profile = hero("Ranger", "Beastmaster", if withSecond then { "Zephyr", "Frostwing" } else { "Zephyr" }) },
		{ Id = "2", Name = "Warrior", Profile = hero("Warrior") },
		{ Id = "3", Name = "Cleric", Profile = hero("Cleric") },
		{ Id = "4", Name = "Mage", Profile = hero("Mage") },
	}
	local wins, time, pet, all, casts = 0, 0, 0, 0, {}
	for seed = 1, SEEDS do
		local o = SR.Run(members, STAGE, seed, nil, true, { NoRewards = true })
		if o.Won then
			wins += 1
			time += o.Duration
		end
		for _, e in ipairs(o.Events) do
			if e.Type == "Damage" and e.Source == "1" then
				all += e.Amount
				if type(e.Tag) == "string" and e.Tag:sub(1, 4) == "Pet_" then
					pet += e.Amount
				end
			elseif e.Type == "Cast" and e.Source == "1" then
				casts[e.Ability] = (casts[e.Ability] or 0) + 1
			end
		end
	end
	local list = {}
	for k, v in pairs(casts) do
		table.insert(list, k .. "=" .. v)
	end
	table.sort(list)
	print(("%s: win %d%% time %.1fs ranger dmg %.3g pet share %.0f%% | %s"):format(if withSecond then "two pets" else "one pet ", wins * 100 // SEEDS, if wins > 0 then time / wins else 0, all / SEEDS, pet / math.max(all, 1) * 100, table.concat(list, " ")))
end
run(false)
run(true)
