--[[
	BossEventTests (ModuleScript)
	Location: ServerScriptService > Server > Tests > BossEventTests
	  require(game.ServerScriptService.Server.Tests.BossEventTests)()
	World boss + season boss rules (shared/Bosses).
]]

local function loadModules(override)
	if override then
		return override
	end
	local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	return {
		Bosses = require(Shared.Bosses), BossConfig = require(Shared.Config.Bosses), Consumables = require(Shared.Consumables),
		ProfileTemplate = require(Shared.ProfileTemplate),
	}
end

return function(modulesOverride)
	local m = loadModules(modulesOverride)
	local Bosses, Cfg, Consumables, ProfileTemplate = m.Bosses, m.BossConfig, m.Consumables, m.ProfileTemplate
	local warnFn = warn or print
	local passed, failed = 0, 0
	local function check(name, condition)
		if condition then
			passed += 1
			print("  PASS  " .. name)
		else
			failed += 1
			warnFn("  FAIL  " .. name)
		end
	end

	local p = ProfileTemplate.New()
	local damage, seconds = Bosses.Challenge({ { Id = "1", Name = "A", Profile = p } }, Cfg.World, 1, 1)
	check("A challenge deals damage", damage > 0)
	check("A challenge is repeatable (same seed, same damage)", damage == Bosses.Challenge({ { Id = "1", Name = "A", Profile = p } }, Cfg.World, 1, 1))
	check("A fresh player falls to the boss well before the time limit", seconds < Cfg.World.FightSeconds)
	check("The boss uses its abilities (it is a real fight)", #Cfg.World.Abilities >= 3 and #Cfg.Season.Abilities >= 3)
	-- 2026-11-28 bug (seen in Studio): boss fights never fired the party ultimate. Two heroes: it must fire.
	local mage = ProfileTemplate.New()
	mage.Permanent.UnlockedClasses.Mage = true
	mage.Season.ClassId = "Mage"
	ProfileTemplate.GrantClassStarters(mage.Season, "Mage")
	local warrior = ProfileTemplate.New()
	warrior.Season.Level, mage.Season.Level = 20, 20 -- strong enough to last until the ultimate is charged
	local _, _, bossFight = Bosses.Challenge({ { Id = "1", Name = "A", Profile = warrior }, { Id = "2", Name = "B", Profile = mage } }, Cfg.World, 1, 3, true)
	local ultimates = 0
	for _, event in ipairs(bossFight and bossFight.Events or {}) do
		if event.Type == "Ultimate" then
			ultimates += 1
		end
	end
	check("A party of two fires its ultimate in a world boss fight", ultimates > 0)

	local scale = Bosses.DamageScale(1)
	check("No damage reaches no tier", #Bosses.TiersReached(Cfg.World, 0, 1) == 0)
	local reached = Bosses.TiersReached(Cfg.World, scale * 6.5, 1)
	check("Tiers are cumulative", #reached == 3 and reached[1].Id == 1 and reached[3].Id == 3)
	check("Everything reached at huge damage", #Bosses.TiersReached(Cfg.World, scale * 1000, 1) == #Cfg.World.Tiers)
	check("Higher frontier raises the bar", #Bosses.TiersReached(Cfg.World, scale * 6.5, 30) < 3)

	local lines = Bosses.GrantRewards(p, Cfg.World.Tiers[3].Rewards, 5)
	check("Rewards land in the stash", Consumables.Count(p, "SkillWish") == 1 and Consumables.Count(p, "GrandPetFood") == 1 and #lines == 2)
	Bosses.GrantRewards(p, Cfg.World.Tiers[6].Rewards, 5)
	check("Top tier gives gear", #p.Season.Equipment.Inventory >= 1)

	-- season health
	local S = Cfg.Season
	local start, finish = 0, 1000
	local hp, frac = Bosses.SeasonHealth(S, 0, 0, start, finish)
	check("Full health at the start", hp == S.MaxHealth and frac == 1)
	hp, frac = Bosses.SeasonHealth(S, S.MaxHealth * 0.4, 100, start, finish)
	check("Damage is permanent", math.abs(frac - 0.6) < 1e-9)
	hp, frac = Bosses.SeasonHealth(S, 0, 700, start, finish)
	check("No wither before the finale", frac == 1)
	hp, frac = Bosses.SeasonHealth(S, 0, 900, start, finish)
	check("The finale withers it", frac < 1 and frac > 0)
	hp, frac = Bosses.SeasonHealth(S, 0, 1000, start, finish)
	check("It is dead at the season's end with no help", hp == 0)
	hp, frac = Bosses.SeasonHealth(S, 0, 5000, start, finish)
	check("Past the end stays dead", hp == 0)
	check("Thresholds cross in order", #Bosses.SeasonCrossed(S, 0.8) == 1 and #Bosses.SeasonCrossed(S, 0.2) == 4 and #Bosses.SeasonCrossed(S, 0) == 6)

	-- only your best fight counts
	local q = ProfileTemplate.New()
	check("The first challenge counts in full", Bosses.RecordBest(q, 1, 1000) == 1000 and Bosses.Record(q, 1).Best == 1000)
	check("A worse fight takes nothing off the boss", Bosses.RecordBest(q, 1, 400) == 0 and Bosses.Record(q, 1).Best == 1000)
	check("A better fight takes only the improvement", Bosses.RecordBest(q, 1, 1500) == 500 and Bosses.Record(q, 1).Best == 1500)
	check("Every challenge is counted", Bosses.Record(q, 1).Challenges == 3)

	-- claims
	local r = ProfileTemplate.New()
	check("Nothing claimable without contributing", #Bosses.Claimable(r, 1, S, 0.5) == 0)
	check("Claim refused without contribution", select(2, Bosses.Claim(r, 1, S, "p90", 0.5, 5)) == "NoContribution")
	Bosses.Record(r, 1).Challenges = 1
	check("Claimable after contributing", #Bosses.Claimable(r, 1, S, 0.5) == 3)
	check("Claim a crossed threshold", Bosses.Claim(r, 1, S, "p90", 0.5, 5) == true and Consumables.Count(r, "PetFood") == 5)
	check("No double claim", select(2, Bosses.Claim(r, 1, S, "p90", 0.5, 5)) == "AlreadyClaimed")
	check("Uncrossed threshold refused", select(2, Bosses.Claim(r, 1, S, "p25", 0.5, 5)) == "NotReached")
	check("Unknown threshold refused", select(2, Bosses.Claim(r, 1, S, "zzz", 0.5, 5)) == "Unknown")
	check("No egg before death", select(2, Bosses.Hatch(r, 1, S)) == "NoEgg")
	check("Death claim gives an egg", Bosses.Claim(r, 1, S, "dead", 0, 5) == true and Bosses.Record(r, 1).Egg == true)
	local ok, pet = Bosses.Hatch(r, 1, S)
	check("The egg hatches into the baby boss", ok == true and pet == S.EggPet and r.Permanent.Pets[S.EggPet] == true and Bosses.Record(r, 1).Egg == false)
	local late = ProfileTemplate.New()
	Bosses.Record(late, 1).Egg = true
	late.Permanent.Pets[S.EggPet] = nil
	check("An unhatched egg hatches when the next season starts", Bosses.Record(late, 2).Egg == false and late.Permanent.Pets[S.EggPet] == true)
	check("Defeating it gives no wishes", S.Thresholds[6].Rewards.Items.PetWish == nil and S.Thresholds[6].Rewards.Items.SkillWish == nil)
	Bosses.Record(r, 1).Egg = true
	local _, _, again = Bosses.Hatch(r, 1, S)
	check("A second egg gives a copy of the pet", again == "Copy" and r.Permanent.PetCopies[S.EggPet] == 1)
	check("A new season resets the record", Bosses.Record(r, 2).Challenges == 0 and next(Bosses.Record(r, 2).Claimed) == nil)

	-- the world boss: each fight is measured at the frontier it was fought with
	local main = Bosses.BetterFight(nil, Bosses.DamageScale(80) * 2, 80)
	check("Clearing stages or changing character does not change a fight's tiers", #Bosses.TiersReached(Cfg.World, main.Damage, main.Frontier) == 1)
	check("A weaker fight for its stage is not the best one", Bosses.BetterFight(main, Bosses.DamageScale(1) * 1.5, 1) == main)
	check("A better fight for its stage is", Bosses.BetterFight(main, Bosses.DamageScale(1) * 6.5, 1).Frontier == 1)

	-- the season boss's shared damage
	local SharedTotal = m.SharedTotal
	local stored = 100
	local function add(n)
		stored += n
		return stored
	end
	local t = SharedTotal.new(100)
	t:Add(50)
	check("Failed write: the damage is kept", t:Sync(function() error("502") end) == false and t:Value() == 150 and stored == 100)
	local inner
	t:Sync(function(n)
		check("While writing, it still counts once", t:Value() == 150)
		inner = t:Sync(add) -- the server closes in the middle of a write
		return add(n)
	end)
	check("Two writes at once add the damage once", inner == true and stored == 150 and t:Value() == 150)

	print(("BossEventTests done: %d passed, %d failed"):format(passed, failed))
end
