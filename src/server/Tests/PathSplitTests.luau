--[[
	PathSplitTests (ModuleScript): the path split (owner 2026-11-29). A path closes the other style's class skills and
	passives and opens its own; loadouts follow; every path skill/passive is real data.
	  require(game.ServerScriptService.Server.Tests.PathSplitTests)()
]]

return function(modulesOverride)
	local m = modulesOverride
	if m == nil then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = {
			Skills = require(Shared.Skills), Passives = require(Shared.Passives), Subclasses = require(Shared.Subclasses),
			ProfileTemplate = require(Shared.ProfileTemplate), Economy = require(Shared.Economy),
			Abilities = require(Shared.Config.Abilities), PassiveConfig = require(Shared.Config.Passives),
			PathContent = require(Shared.Config.PathContent), Statuses = require(Shared.Config.Statuses), Characters = require(Shared.Characters), Party = require(Shared.Party),
		}
	end
	local Skills, Passives, Subclasses, ProfileTemplate, Economy = m.Skills, m.Passives, m.Subclasses, m.ProfileTemplate, m.Economy
	local Abilities, PassiveConfig, PathContent, Statuses = m.Abilities, m.PassiveConfig, m.PathContent, m.Statuses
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
	local function has(list, id)
		return table.find(list, id) ~= nil
	end

	-- pools
	local beast = Skills.Pool("Ranger", "Beastmaster")
	check("Beastmaster cannot use the bow skills", not has(beast, "PowerShot") and not has(beast, "ExplosiveArrow"))
	check("Beastmaster keeps shared skills and has its new ones", has(beast, "Snare") and has(beast, "HuntersMark") and has(beast, "SicEm") and has(beast, "PackHowl"))
	check("Beastmaster cannot use Sharpshooter skills", not has(beast, "AimedShot") and not has(beast, "Headshot"))
	local sharp = Skills.Pool("Ranger", "Sharpshooter")
	check("Sharpshooter keeps the bow and loses Hunter's Mark", has(sharp, "PowerShot") and not has(sharp, "HuntersMark") and has(sharp, "Quickdraw"))
	check("Wildlord (advanced Beastmaster) keeps its parent's rules", not has(Skills.Pool("Ranger", "Wildlord"), "PowerShot") and has(Skills.Pool("Ranger", "Wildlord"), "SicEm"))
	check("No path yet: every class skill, no path skills", has(Skills.Pool("Ranger"), "PowerShot") and has(Skills.Pool("Ranger"), "HuntersMark") and not has(Skills.Pool("Ranger"), "SicEm"))
	local bp = Passives.Pool("Ranger", "Beastmaster")
	check("Beastmaster passives: no Fletching, its own four", not has(bp, "Fletching") and has(bp, "PackLeader") and has(bp, "BeastLore") and has(bp, "SteadyAim"))
	check("Sharpshooter passives: no Beast Lore, its own four", not has(Passives.Pool("Ranger", "Sharpshooter"), "BeastLore") and has(Passives.Pool("Ranger", "Sharpshooter"), "EagleEye"))

	-- loadouts
	local owned = { PowerShot = true, Snare = true, SicEm = true, Evasion = true }
	check("A closed skill cannot be equipped on the path", select(2, Skills.ValidateLoadout("Ranger", { "PowerShot" }, owned, "Beastmaster")) == "WrongClass")
	check("A path skill can be equipped", Skills.ValidateLoadout("Ranger", { "SicEm", "Snare" }, owned, "Beastmaster") == true)
	check("A closed passive cannot be equipped", select(2, Passives.ValidateLoadout("Ranger", { "Fletching" }, 100, "Beastmaster")) == "ClosedByPath")

	-- a teammate editing a ghost's (or companion's) bar follows that hero's path too (it did not: closed skills got in)
	local Party = m.Party
	local ghostParty = { Members = { 1, 2 }, Snapshots = { ["2"] = { ClassId = "Ranger", SubclassId = "Beastmaster", Owned = { PowerShot = true, Snare = true, SicEm = true, Evasion = true, HuntersMark = true }, GhostLoadout = { "SicEm", "Snare", "Evasion", "HuntersMark" }, History = {} } }, Companions = {} }
	local okGhost = Party.SetGhostLoadout(ghostParty, 1, 2, { "PowerShot", "Snare", "Evasion", "HuntersMark" }, 0)
	check("A ghost's closed skill cannot be put on its bar", okGhost == false)
	check("A ghost's path skills can", Party.SetGhostLoadout(ghostParty, 1, 2, { "SicEm", "Snare", "Evasion", "HuntersMark" }, 0) == true)

	local p = ProfileTemplate.New()
	p.Permanent.UnlockedClasses.Ranger = true
	p.Season.ClassId = "Ranger"
	ProfileTemplate.GrantClassStarters(p.Season, "Ranger")
	p.Season.Level = 30
	p.Season.HighestStage = 40
	p.Season.OwnedAbilities.Snare = p.Season.OwnedAbilities.Snare or { Rank = 1 }
	p.Season.OwnedAbilities.Evasion = p.Season.OwnedAbilities.Evasion or { Rank = 1 }
	p.Season.Loadouts.Ranger = { "PowerShot", "Volley", "Snare", "Evasion" }
	p.Season.PassiveLoadouts.Ranger = { "Fletching", "SteadyAim" }
	check("Choosing Beastmaster works", Subclasses.Choose(p, "Ranger", "Beastmaster") == true)
	local loadout = p.Season.Loadouts.Ranger
	local clean = #loadout >= 2
	for _, id in ipairs(loadout) do
		clean = clean and has(Skills.Pool("Ranger", "Beastmaster"), id)
	end
	check("The pick drops closed skills and refills the bar", clean and has(loadout, "Snare") and not has(loadout, "PowerShot"))
	check("The pick drops closed passives", not has(p.Season.PassiveLoadouts.Ranger, "Fletching") and has(p.Season.PassiveLoadouts.Ranger, "SteadyAim"))
	check("Closed skills stay owned", p.Season.OwnedAbilities.PowerShot ~= nil)
	check("Equipping on the path follows the path", Economy.Equip(p, "Ranger", { "PowerShot" }) == false)

	-- a save from before the split: path picked, closed skills/passives still equipped -> cleaned on load
	if m.Characters then
		p.Season.Loadouts.Ranger = { "PowerShot", "Snare" }
		p.Season.PassiveLoadouts.Ranger = { "Fletching", "SteadyAim" }
		m.Characters.Ensure(p)
		check("Old saves lose closed skills and passives on load", not has(p.Season.Loadouts.Ranger, "PowerShot")
			and has(p.Season.Loadouts.Ranger, "Snare") and not has(p.Season.PassiveLoadouts.Ranger, "Fletching"))
	end

	-- an old save: path picked before the split, closed skills still equipped -> Characters.Ensure cleans it
	local Characters = m.Characters
	if Characters then
		local old = ProfileTemplate.New()
		old.Permanent.UnlockedClasses.Warrior = true
		old.Season.ClassId = "Warrior"
		ProfileTemplate.GrantClassStarters(old.Season, "Warrior")
		old.Season.Subclasses = { Warrior = "Berserker" }
		old.Season.Loadouts.Warrior = { "Taunt", "ShieldBash", "Whirlwind", "IronSkin" }
		old.Season.PassiveLoadouts.Warrior = { "IronHide" }
		Characters.Ensure(old)
		check("Old saves lose closed skills and passives on load", not has(old.Season.Loadouts.Warrior, "Taunt") and not has(old.Season.Loadouts.Warrior, "ShieldBash") and has(old.Season.Loadouts.Warrior, "Whirlwind") and not has(old.Season.PassiveLoadouts.Warrior, "IronHide"))
	end

	-- data
	local dataOk, bad = true, {}
	for pathId, extra in pairs(PathContent.Paths) do
		for _, id in ipairs(extra.Skills or {}) do
			local def = Abilities[id]
			if not (def and def.Subclass == pathId) then
				dataOk = false
				table.insert(bad, id)
			end
			for _, effect in ipairs(def and def.Effects or {}) do
				if effect.Status and Statuses[effect.Status] == nil then
					dataOk = false
					table.insert(bad, id .. ":" .. effect.Status)
				end
			end
		end
		for _, id in ipairs(extra.Passives or {}) do
			local def = PassiveConfig.Defs[id]
			if not (def and def.Subclass == pathId) then
				dataOk = false
				table.insert(bad, id)
			end
		end
		for _, id in ipairs(extra.Closes or {}) do
			if Abilities[id] == nil or Abilities[id].Subclass ~= nil then
				dataOk = false
				table.insert(bad, "closes " .. id)
			end
		end
	end
	check("Every path skill, passive and closed skill is real data" .. (if #bad > 0 then ": " .. table.concat(bad, ", ") else ""), dataOk)

	print(("PathSplitTests done: %d passed, %d failed"):format(passed, failed))
	return passed, failed
end
