--[[
	DotTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > DotTests

	Stacking burn / poison / bleed and %-of-max-health damage, and their caps.   require(...DotTests)()
]]

return function(modulesOverride)
	local m = modulesOverride
	if m == nil then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = { Simulation = require(Shared.Combat.Simulation), Entity = require(Shared.Combat.Entity), Statuses = require(Shared.Config.Statuses) }
	end
	local Simulation, Entity = m.Simulation, m.Entity
	local passed, failed = 0, 0
	local function check(name, condition)
		if condition then
			passed += 1
		else
			failed += 1
			(warn or print)("  FAIL  " .. name)
		end
	end
	print("DotTests")

	local function setup(enemyHealth, boss)
		local hero = Entity.new({ Id = "h", Name = "Hero", Team = "Party", Stats = { MaxHealth = 1e6, Attack = 100, Defense = 0, AttackSpeed = 0.0001, CritChance = 0 }, Abilities = {} })
		local enemy = Entity.new({ Id = "e", Name = "Dummy", Team = "Enemy", Stats = { MaxHealth = enemyHealth, Attack = 1, Defense = 0, AttackSpeed = 0.0001, CritChance = 0 }, Abilities = {} })
		if boss then
			enemy.Flags.StunImmune = true
		end
		local sim = Simulation.new({ Party = { hero }, Enemies = { enemy }, Seed = 1, MaxSeconds = 60 })
		return sim, hero, enemy
	end
	local function stacksOf(enemy, id)
		for _, s in ipairs(enemy.Statuses) do
			if s.Id == id then return s.Stacks end
		end
	end
	local function burnFor(seconds, stacks, health, boss, status)
		local sim, hero, enemy = setup(health, boss)
		for _ = 1, stacks do
			sim:ApplyStatus(enemy, status or "Burning", seconds + 5, hero, nil, 1, 1)
		end
		local before = enemy.Health
		for _ = 1, math.floor(seconds / Simulation.TICK) do
			sim:Step()
		end
		return before - enemy.Health, enemy
	end

	local _, e1 = burnFor(0.1, 3, 1e6, false)
	check("burn stacks add up", stacksOf(e1, "Burning") == 3)
	local _, e2 = burnFor(0.1, 20, 1e6, false)
	check("stacks are capped", stacksOf(e2, "Burning") == m.Statuses.Burning.Stacks.Max)
	local _, e3 = burnFor(0.1, 20, 1e6, false, "Poisoned")
	check("poison stacks deeper than burn", stacksOf(e3, "Poisoned") == m.Statuses.Poisoned.Stacks.Max and m.Statuses.Poisoned.Stacks.Max > m.Statuses.Burning.Stacks.Max)

	local one = burnFor(3, 1, 1e6, false)
	local five = burnFor(3, 5, 1e6, false)
	check("more stacks hurt more", five > one * 3)
	-- percent damage: small, capped, and gentler on bosses
	local soft = burnFor(3, 5, 1e6, false)
	local boss = burnFor(3, 5, 1e6, true)
	check("a boss takes less percent damage", boss < soft)
	local huge = burnFor(3, 5, 1e12, false)
	local cap = (m.Statuses.Burning.Dot.Multiplier + m.Statuses.Burning.Dot.PercentCap) * 5 * 100 * 3 * 1.1 + 100
	check("percent damage is capped on huge health pools", huge <= cap)
	check("a stack still ticks on a tiny target", burnFor(2, 1, 100, false) > 0)
	local bossHuge = burnFor(3, 8, 1e12, true, "Poisoned")
	check("8 poison stacks on a boss stay under 2.5 attack per second", bossHuge / 3 < 2.5 * 100)
	local poison8 = burnFor(3, 8, 1e6, false, "Poisoned")
	check("8 poison stacks hit hard on normal enemies", poison8 / 3 > 1.0 * 100)

	-- talents (owner 2026-12-13): DotDamage, DebuffDuration and DebuffPower are real stats
	local function burnWith(stats)
		local sim, hero, enemy = setup(1e6, false)
		for k, v in pairs(stats) do
			hero.Stats[k] = v
		end
		sim:ApplyStatus(enemy, "Poisoned", 10, hero, nil, 1, 1)
		local before = enemy.Health
		for _ = 1, math.floor(3 / Simulation.TICK) do
			sim:Step()
		end
		return before - enemy.Health
	end
	local plainDot, boostedDot = burnWith({}), burnWith({ DotDamage = 1.5 })
	check("DotDamage 1.5 makes poison hit 50% harder", plainDot > 0 and math.abs(boostedDot / plainDot - 1.5) < 0.02)
	local function debuffRemaining(stats)
		local sim, hero, enemy = setup(1e6, false)
		hero.Abilities = { { Id = "Snare", Level = 1, Timer = 0.1 } }
		for k, v in pairs(stats) do
			hero.Stats[k] = v
		end
		for _ = 1, math.floor(1.5 / Simulation.TICK) do
			sim:Step()
		end
		for _, st in ipairs(enemy.Statuses) do
			if st.Id == "Snared" then
				return st.Remaining, st.Strength
			end
		end
	end
	local baseRem, baseStr = debuffRemaining({})
	local longRem, longStr = debuffRemaining({ DebuffDuration = 0.5, DebuffPower = 2 })
	check("a debuff cast by a hero is applied (the Snare test setup works)", baseRem ~= nil)
	check("DebuffDuration 0.5 lasts about 50% longer", baseRem ~= nil and longRem ~= nil and longRem / baseRem > 1.4 and longRem / baseRem < 1.6)
	check("DebuffPower 2 doubles the debuff strength", baseStr ~= nil and longStr ~= nil and math.abs(longStr / baseStr - 2) < 0.01)

	-- build talents: conditional damage, kill heal and reflect are real stats
	local function hitFor(stats, prep, enemyHealth)
		local sim, hero, enemy = setup(enemyHealth or 1e6, false)
		for k, v in pairs(stats) do
			hero.Stats[k] = v
		end
		if prep then
			prep(sim, hero, enemy)
		end
		local before = enemy.Health
		sim:DealDamage(hero, enemy, 1000, { Tag = "Test", DamageType = "Physical" })
		return before - enemy.Health, sim, hero, enemy
	end
	local plainHit = hitFor({})
	local lowHit = hitFor({ ExecuteDamage = 0.5 }, function(_, _, enemy) enemy.Health = 0.2 * enemy.Stats.MaxHealth end)
	local highHit = hitFor({ ExecuteDamage = 0.5 })
	check("ExecuteDamage hits foes under 35% health harder", lowHit > plainHit * 1.45 and highHit == plainHit)
	local stunnedHit = hitFor({ ControlDamage = 0.5 }, function(sim, hero, enemy) sim:ApplyStatus(enemy, "Chilled", 5, hero) end)
	local poisonedHit = hitFor({ DebuffedDamage = 0.5 }, function(sim, hero, enemy) sim:ApplyStatus(enemy, "Poisoned", 5, hero) end)
	local poisonedNoControl = hitFor({ ControlDamage = 0.5 }, function(sim, hero, enemy) sim:ApplyStatus(enemy, "Poisoned", 5, hero) end)
	check("ControlDamage hits chilled foes harder", stunnedHit > plainHit * 1.45)
	check("DebuffedDamage hits poisoned foes harder", poisonedHit > plainHit * 1.45)
	check("ControlDamage ignores a plain poison", poisonedNoControl == plainHit)
	local woundedHit = hitFor({ WoundedAttack = 0.5 }, function(_, hero) hero.Health = 0.3 * hero.Stats.MaxHealth end)
	local healthyHit = hitFor({ WoundedAttack = 0.5 })
	check("WoundedAttack only counts while the attacker is under half health", woundedHit > plainHit * 1.45 and healthyHit == plainHit)
	local _, _, killer = hitFor({ KillHeal = 0.1 }, function(_, hero) hero.Health = 0.5 * hero.Stats.MaxHealth end, 500)
	check("KillHeal heals the killer when the target dies", killer.Health > 0.5 * killer.Stats.MaxHealth)
	local sim3, hero3, enemy3 = setup(1e6, false)
	hero3.Stats.Reflect = 0.5
	local heroBefore, enemyBefore = enemy3.Health, hero3.Health
	sim3:DealDamage(enemy3, hero3, 1000, { Tag = "Test", DamageType = "Physical" })
	check("Reflect throws part of a hit back at the attacker", enemy3.Health < heroBefore and hero3.Health < enemyBefore)

	print(("DotTests done: %d passed, %d failed"):format(passed, failed))
	return passed, failed
end
