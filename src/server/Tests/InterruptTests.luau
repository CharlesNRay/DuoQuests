--[[
	InterruptTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > InterruptTests

	Interruptible boss moves (Config/BossMoves): which bosses get them, that a hero's interrupt skill breaks a wind-up
	(the boss is Dazed, then Resolute for a while), that a party without one takes the move, and that every class
	starts with an interrupt skill.
	require(...InterruptTests)()
]]
return function(modulesOverride)
	local m = modulesOverride
	if m == nil then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = {
			Stages = require(Shared.Stages),
			Simulation = require(Shared.Combat.Simulation),
			StatCalc = require(Shared.Combat.StatCalc),
			Abilities = require(Shared.Config.Abilities),
			Classes = require(Shared.Config.Classes),
			BossMovesConfig = require(Shared.Config.BossMoves),
		}
	end
	local Stages, Simulation, StatCalc, Abilities, Classes = m.Stages, m.Simulation, m.StatCalc, m.Abilities, m.Classes
	local passed, failed = 0, 0
	local function check(name, condition)
		if condition then
			passed += 1
		else
			failed += 1
			;(warn or print)("  FAIL  " .. name)
		end
	end
	print("InterruptTests")

	-- which bosses get moves
	check("stage 10 boss has no interruptible move", #Stages.BossMoves(10) == 0)
	local lesson = Stages.BossMoves(20)
	check("stage 20 boss has the lesson move", #lesson == 1 and lesson[1].Id == "DarkSurge")
	check("the lesson move is weaker than at 60", lesson[1].Def.Effects[1].Multiplier < Abilities.DarkSurge.Effects[1].Multiplier)
	check("stage 60 boss has one move", #Stages.BossMoves(60) == 1)
	check("stage 110 boss has two moves", #Stages.BossMoves(110) == 2)
	local normal = Stages.Build(61).Enemies[1]
	check("normal stages have no moves", normal.Moves == nil or #normal.Moves == 0)
	local boss = Stages.NewEnemies(60)[1]
	local found = false
	for _, slot in ipairs(boss.Abilities) do
		local def = slot.Def or Abilities[slot.Id]
		if def.Interruptible then
			found = true
		end
	end
	check("the stage 60 boss carries its move", found)

	-- every class starts with an interrupt skill
	local sim0 = Simulation.new({ Party = { StatCalc.NewPartyMember("p1", "W", "Warrior", 1) }, Enemies = { StatCalc.NewEnemy("e1", "Slime") }, Seed = 1 })
	for classId, class in pairs(Classes) do
		local any = false
		for _, id in ipairs(class.DefaultLoadout or {}) do
			if sim0:CanInterrupt(Abilities[id]) then
				any = true
			end
		end
		check(classId .. " starts with an interrupt skill", any)
	end

	-- a fight: Warrior (Shield Bash) + Cleric (Smite) vs the stage 60 boss
	local function fight(abilityIds)
		local party = {
			StatCalc.NewPartyMember("p1", "Warrior", "Warrior", 60, { AbilityIds = abilityIds and abilityIds.Warrior }),
			StatCalc.NewPartyMember("p2", "Cleric", "Cleric", 60, { AbilityIds = abilityIds and abilityIds.Cleric }),
		}
		local enemies = Stages.NewEnemies(60)
		enemies[1].Stats.Attack = 1 -- bare test heroes would fall in seconds; only the timing matters here
		local sim = Simulation.new({ Party = party, Enemies = enemies, Seed = 3 })
		for _ = 1, 400 do -- 40 s
			if sim.Result then
				break
			end
			sim:Step()
		end
		return sim
	end
	local sim = fight(nil)
	local interruptEvent, dazed = false, false
	for _, e in ipairs(sim.Events) do
		if e.Type == "Interrupt" then
			interruptEvent = true
		end
		if e.Type == "Status" and e.Status == "Dazed" then
			dazed = true
		end
	end
	check("the party interrupts the boss", sim.Interrupts >= 1 and interruptEvent)
	check("an interrupted boss is Dazed", dazed)
	local none = fight({ Warrior = { "Taunt", "IronSkin" }, Cleric = { "Heal", "Blessing" } })
	check("a party without interrupt skills takes the move", none.Interrupts == 0 and none.BossMovesLanded >= 1)

	-- Resolute: right after an interrupt the boss cannot be interrupted again
	local b = Stages.NewEnemies(60)[1]
	local s2 = Simulation.new({ Party = { StatCalc.NewPartyMember("p1", "W", "Warrior", 60) }, Enemies = { b }, Seed = 1 })
	for _, slot in ipairs(b.Abilities) do
		local def = slot.Def or Abilities[slot.Id]
		if def.Interruptible then
			slot.Timer = 0.5 -- winding up
		end
	end
	check("a winding-up boss can be interrupted", s2:Interrupt(b, s2.Party[1]) == true)
	for _, slot in ipairs(b.Abilities) do
		local def = slot.Def or Abilities[slot.Id]
		if def.Interruptible then
			slot.Timer = 0.5
		end
	end
	check("a Resolute boss cannot be interrupted again at once", s2:Interrupt(b, s2.Party[1]) == false)

	print(("InterruptTests done: %d passed, %d failed"):format(passed, failed))
	return failed == 0
end
