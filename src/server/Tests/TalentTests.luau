--[[
	TalentTests (ModuleScript): class talent trees (Shared/Talents, Config/TalentTrees, Combat/SkillBoost).
	Headless: tools/sim/runners/extra.luau. In Studio: require(game.ServerScriptService.Server.Tests.TalentTests)()
]]
return function(modulesOverride)
	local m = modulesOverride
	if not m then
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		m = {
			Talents = require(Shared.Talents), TalentTrees = require(Shared.Config.TalentTrees), SkillBoost = require(Shared.Combat.SkillBoost),
			IconLooks = require(Shared.Config.IconLooks), Subclasses = require(Shared.Subclasses), Skills = require(Shared.Skills),
			Abilities = require(Shared.Config.Abilities), ProfileTemplate = require(Shared.ProfileTemplate), Power = require(Shared.Power),
			StageRunner = require(Shared.StageRunner), Party = require(Shared.Party),
		}
	end
	local Talents, Trees, PT = m.Talents, m.TalentTrees, m.ProfileTemplate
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
	print("Running TalentTests...")

	local function hero(classId, path, level)
		local p = PT.New()
		p.Season.ClassId = classId
		p.Season.Level = level
		p.Season.Subclasses = { [classId] = path }
		return p
	end

	-- points
	local p = hero("Ranger", "Sharpshooter", 29)
	check("Before level 30 there are no talent points", select(1, Talents.Points(p)) == 0)
	p.Season.Level = 30
	check("Level 30 gives the first point", select(1, Talents.Points(p)) == 1)
	p.Season.Level = 120
	check("Level 120 gives 91 points", select(1, Talents.Points(p)) == 91)

	-- spending rules
	p.Season.Level = 60
	check("An unknown node is refused", select(2, Talents.Spend(p, "Nope")) == "BadTalent")
	check("A row-1 node takes a point", Talents.Spend(p, "Ranger.prec") == true and Talents.Rank(p, "Ranger.prec") == 1)
	check("A row-2 node needs 5 points above it first", select(2, Talents.Spend(p, "Ranger.fero")) == "Locked")
	for _ = 1, 4 do Talents.Spend(p, "Ranger.prec") end
	check("... then it opens", Talents.Spend(p, "Ranger.fero") == true)
	check("A rank cap holds", select(2, Talents.Spend(p, "Ranger.prec")) == "MaxRank")
	check("The path tree waits for 20 points in the class tree", select(2, Talents.Spend(p, "Sharpshooter.steady")) == "Locked")
	check("A point needed by the row below cannot come back", select(2, Talents.Remove(p, "Ranger.prec")) == "Needed")
	check("A point at the edge comes back", Talents.Remove(p, "Ranger.fero") == true and Talents.Rank(p, "Ranger.fero") == 0)
	Talents.Reset(p)
	check("Reset gives every point back", select(2, Talents.Points(p)) == 0)

	-- choices: one point, pick one of two, swap for free
	local c = hero("Ranger", "Sharpshooter", 60)
	for _, id in ipairs({ "Ranger.prec", "Ranger.prec", "Ranger.prec", "Ranger.prec", "Ranger.prec", "Ranger.fero", "Ranger.fero", "Ranger.fero", "Ranger.fero", "Ranger.fero" }) do
		Talents.Spend(c, id)
	end
	check("A choice takes one point and the picked option", Talents.Spend(c, "Ranger.aim", 2) == true and c.Season.TalentTree.Picks["Ranger.aim"] == 2)
	local spentBefore = select(2, Talents.Points(c))
	check("Swapping a choice is free", Talents.Spend(c, "Ranger.aim", 1) == true and select(2, Talents.Points(c)) == spentBefore and c.Season.TalentTree.Picks["Ranger.aim"] == 1)
	local crit = 0
	for _, mod in ipairs(Talents.Mods(c)) do
		if mod.Stat == "CritChance" then crit += mod.Value end
	end
	-- the values are priced at load (Talents pricing pass), so read them from the (priced) tree
	local function node(id)
		for _, n in ipairs(Trees.Classes.Ranger.Nodes) do
			if n.Id == id then return n end
		end
	end
	local want = 5 * node("Ranger.prec").Effects[1].PerRank
	for _, e in ipairs(node("Ranger.aim").Options[1].Effects) do
		if e.Stat == "CritChance" then want += e.PerRank end
	end
	check("Mods follow the ranks and the picked option", crit > 0 and math.abs(crit - want * (Trees.Scale or 1)) < 1e-6)
	-- pricing: the two options of every choice cost the same, and skill upgrades reach a category of skills
	local uneven, untagged = {}, {}
	for _, group in ipairs({ Trees.Classes, Trees.Paths }) do
		for _, t in pairs(group) do
			for _, n in ipairs(t.Nodes) do
				if n.Options then
					local a, b = 0, 0
					for _, e in ipairs(n.Options[1].Effects) do a += Talents.PriceOf(e) end
					for _, e in ipairs(n.Options[2].Effects) do b += Talents.PriceOf(e) end
					local hasCount = false
					for _, o in ipairs(n.Options) do
						for _, e in ipairs(o.Effects) do hasCount = hasCount or e.Boost == "Count" end
					end
					if not hasCount and math.abs(a - b) > 1e-6 * math.max(a, b) then
						table.insert(uneven, n.Id)
					end
				end
				for _, o in ipairs(n.Options or { { Effects = n.Effects } }) do
					for _, e in ipairs(o.Effects or {}) do
						if e.Skill and not e.Tag then table.insert(untagged, n.Id) end
					end
				end
			end
		end
	end
	check("Both options of every choice are priced the same" .. (if #uneven > 0 then " (" .. table.concat(uneven, ", ") .. ")" else ""), #uneven == 0)
	check("Every skill upgrade is a category upgrade" .. (if #untagged > 0 then " (" .. table.concat(untagged, ", ") .. ")" else ""), #untagged == 0)

	-- every tree: nodes are well formed, every effect is real, every icon exists, auto-spend fills 91 points
	local looks = m.IconLooks
	local function iconOk(id)
		return looks.Skills[id] ~= nil or looks.Passives[id] ~= nil or looks.Statuses[id] ~= nil
	end
	local bad = {}
	local function checkEffects(where, effects, classId, paths)
		for _, e in ipairs(effects or {}) do
			if e.Skill then
				local def = m.Abilities[e.Skill]
				local inPool = false
				for _, path in ipairs(paths) do
					if table.find(m.Skills.Pool(classId, path), e.Skill) then
						inPool = true
					end
				end
				if def == nil or not inPool then
					table.insert(bad, where .. ": skill " .. tostring(e.Skill) .. " not in the pool")
				elseif not m.SkillBoost.Changes(def, { [e.Boost] = e.PerRank }) then
					table.insert(bad, where .. ": " .. e.Boost .. " changes nothing on " .. e.Skill)
				end
			elseif not (e.Stat and e.Mode and type(e.PerRank) == "number") then
				table.insert(bad, where .. ": bad stat effect")
			end
		end
	end
	local nodeCount = 0
	for classId, cls in pairs(Trees.Classes) do
		local paths = {}
		for pathId, def in pairs(Trees.Paths) do
			if def.Class == classId then table.insert(paths, pathId) end
		end
		check(classId .. " has two path trees", #paths == 2)
		local function walk(nodes, pathList)
			local ids = {}
			for _, n in ipairs(nodes) do
				ids[n.Id] = true
			end
			for _, n in ipairs(nodes) do
				nodeCount += 1
				if n.Parent and not ids[n.Parent] then table.insert(bad, n.Id .. ": parent missing") end
				if n.Options then
					if #n.Options ~= 2 then table.insert(bad, n.Id .. ": needs two options") end
					for _, o in ipairs(n.Options) do
						if not iconOk(o.Icon) then table.insert(bad, n.Id .. ": icon " .. tostring(o.Icon)) end
						checkEffects(n.Id .. "/" .. o.Name, o.Effects, classId, pathList)
					end
				else
					if not iconOk(n.Icon) then table.insert(bad, n.Id .. ": icon " .. tostring(n.Icon)) end
					checkEffects(n.Id, n.Effects, classId, pathList)
				end
			end
		end
		walk(cls.Nodes, paths) -- the class tree only upgrades skills BOTH paths keep
		for _, path in ipairs(paths) do
			walk(Trees.Paths[path].Nodes, { path })
			local h = hero(classId, path, 120)
			local n = Talents.AutoSpend(h)
			check(("%s %s: auto-spend fills all 91 points"):format(classId, path), n == 91 and select(3, Talents.Points(h)) == 0)
			local boosts = 0
			for _ in pairs(Talents.Boosts(h)) do boosts += 1 end
			check(("%s %s: a full tree gives stats and skill upgrades"):format(classId, path), #Talents.Mods(h) > 5 and boosts > 0)
		end
	end
	for _, b in ipairs(bad) do
		warnFn("    " .. b)
	end
	check(("Every node of every tree has real effects and icons (%d nodes)"):format(nodeCount), #bad == 0)

	-- class trees only upgrade skills both paths keep
	bad = {}
	for classId, cls in pairs(Trees.Classes) do
		for pathId, def in pairs(Trees.Paths) do
			if def.Class == classId then
				for _, n in ipairs(cls.Nodes) do
					for _, e in ipairs(n.Effects or {}) do
						if e.Skill and not table.find(m.Skills.Pool(classId, pathId), e.Skill) then
							table.insert(bad, n.Id .. " upgrades " .. e.Skill .. ", closed for " .. pathId)
						end
					end
				end
			end
		end
	end
	check("Class tree skill upgrades work for both paths", #bad == 0)

	-- a boosted skill fights with its boosted numbers
	local SB = m.SkillBoost
	local snare = m.Abilities.Snare
	local boosted = SB.Apply(snare, { Power = 0.5, Duration = 2, Strength = 0.2 })
	check("SkillBoost leaves the real definition alone", snare.Effects[1].Multiplier == 0.9 and boosted ~= snare)
	check("Power, duration and strength all land", math.abs(boosted.Effects[1].Multiplier - 1.35) < 1e-9 and boosted.Effects[2].Duration == 8 and math.abs(boosted.Effects[2].Strength - 1.2) < 1e-9)
	local r = hero("Ranger", "Sharpshooter", 120)
	r.Season.Loadouts = r.Season.Loadouts or {}
	r.Season.Loadouts.Ranger = { "Snare" }
	r.Season.OwnedAbilities = r.Season.OwnedAbilities or {}
	r.Season.OwnedAbilities.Snare = true
	Talents.AutoSpend(r)
	local party = m.StageRunner.NewParty({ { Id = "1", Name = "R", Profile = r } })
	local slot = party[1].Abilities[1]
	check("A talented hero's skill slot carries the boosted copy", slot and slot.Id == "Snare" and slot.Def ~= nil and (slot.Def.Effects[2].Strength or 1) > 1)
	local ok = pcall(function()
		m.StageRunner.Run({ { Id = "1", Name = "R", Profile = r } }, 5, 7, nil, false, { NoRewards = true })
	end)
	check("A fight with boosted skills runs", ok)

	-- item power counts spent points
	local ip0 = m.Power.Hero(hero("Mage", "Pyromancer", 80)).Talents
	local spender = hero("Mage", "Pyromancer", 80)
	Talents.AutoSpend(spender)
	check("Spent points add item power", m.Power.Hero(spender).Talents == ip0 + 51 * Trees.PowerPerPoint)

	-- the advanced path (Season.Subclasses keeps the DEEPEST tier) still opens its first-tier path tree (owner 2026-12-13)
	local adv = hero("Warrior", "Warlord", 95)
	local _, advPath, advId = Talents.Trees(adv)
	check("An advanced path still shows its path tree", advPath ~= nil and advId == "Berserker")
	check("Status lists the path tree for the advanced path", Talents.Status(adv).PathTree ~= nil and Talents.Status(adv).PathTree.Id == "Berserker")

	print(("TalentTests done: %d passed, %d failed"):format(passed, failed))
end
