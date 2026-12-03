--[[
	Talents (ModuleScript): class talent trees (Config/TalentTrees; owner 2026-11-29, built 2026-12-03). Pure.

	They replace the old shared talents (Might, Vitality ... and the Mastery four). Every class has a class tree, every
	path its own tree. Points: 1 per level from Config.OpenLevel (91 at 120). Rows open at GateEvery points spent in
	the rows above (same tree); a node with a Parent needs a point in it; the path tree needs PathAt points in the class
	tree and the path chosen. Choice and Capstone nodes take one point and one of two options (swap free).

	Season.TalentTree = { Ranks = { [nodeId] = rank }, Picks = { [nodeId] = 1 | 2 } }   (string keys: DataStore safe)
	(the old Season.Talents of the shared talents is no longer read: those points come back as tree points)

	  Talents.Points(profile)              -> total, spent, free
	  Talents.Spend(profile, nodeId, opt?) -> true | false, reason   (opt picks or swaps a choice: 1 or 2)
	  Talents.Remove(profile, nodeId)      -> true | false, reason   (one rank back, if the rest stays legal)
	  Talents.Reset(profile)               -> true
	  Talents.AutoSpend(profile)           -> points spent (class tree to PathAt, then the path tree, then the rest)
	  Talents.Mods(profile)                -> { { Stat, Mode, Value } } for StatCalc (ExtraMods)
	  Talents.Boosts(profile)              -> { [abilityId] = { Power, Duration, Strength, Cooldown, Count } } (StatCalc SkillBoosts)
	  Talents.Status(profile)              -> what the Talents screen draws
	  Talents.Describe(effect, rank)       -> "+4% health", "Snare slows enemy attacks 10% more" ...
	  Talents.Rank(profile, id)            -> rank of a node (0 for the old talent ids)
	  Talents.Rewards / Talents.PartyMods  -> kept for old callers (the Fortune and Party Spirit talents are gone)
]]
local Config = require(script.Parent.Config.TalentTrees)
local Classes = require(script.Parent.Config.Classes)
local Abilities = require(script.Parent.Config.Abilities)

local Talents = {}

local function tree(profile)
	local t = profile.Season.TalentTree
	if type(t) ~= "table" then
		t = { Ranks = {}, Picks = {} }
		profile.Season.TalentTree = t
	end
	t.Ranks = t.Ranks or {}
	t.Picks = t.Picks or {}
	return t
end

local function rankOf(profile, id)
	local t = profile.Season.TalentTree
	return t and t.Ranks and t.Ranks[id] or 0
end

-- the class and path trees this character uses: classNodes, pathNodes (nil before a path), pathId
function Talents.Trees(profile)
	local season = profile.Season
	local classId = season.ClassId
	local cls = Config.Classes[classId]
	local pathId = season.Subclasses and season.Subclasses[classId] or nil
	local path = pathId and Config.Paths[pathId]
	if path and path.Class ~= classId then
		path = nil
	end
	return cls and cls.Nodes or {}, path and path.Nodes or nil, if path then pathId else nil
end

local function maxOf(node)
	return node.Max or 1
end

local function find(profile, id)
	local classNodes, pathNodes = Talents.Trees(profile)
	for _, n in ipairs(classNodes) do
		if n.Id == id then
			return n, classNodes, false
		end
	end
	for _, n in ipairs(pathNodes or {}) do
		if n.Id == id then
			return n, pathNodes, true
		end
	end
	return nil
end

local function sum(profile, nodes, belowRow)
	local total = 0
	for _, n in ipairs(nodes or {}) do
		if belowRow == nil or n.Row < belowRow then
			total += rankOf(profile, n.Id)
		end
	end
	return total
end

function Talents.Points(profile)
	local level = profile.Season.Level or 1
	local total = math.max(0, level - Config.OpenLevel + 1)
	local classNodes, pathNodes = Talents.Trees(profile)
	local spent = sum(profile, classNodes) + sum(profile, pathNodes)
	return total, spent, math.max(0, total - spent)
end

function Talents.Rank(profile, id)
	return rankOf(profile, id)
end

-- why `node` cannot take a point now (nil = it can)
local function blocked(profile, node, nodes, isPath)
	local classNodes = Talents.Trees(profile)
	if (profile.Season.Level or 1) < Config.OpenLevel then
		return ("Talents open at level %d"):format(Config.OpenLevel)
	end
	if isPath and sum(profile, classNodes) < Config.PathAt then
		return ("Spend %d points in the class tree first (%d / %d)"):format(Config.PathAt, sum(profile, classNodes), Config.PathAt)
	end
	local need = (node.Row - 1) * Config.GateEvery
	local have = sum(profile, nodes, node.Row)
	if have < need then
		return ("Needs %d points in the rows above (%d / %d)"):format(need, have, need)
	end
	if node.Parent and rankOf(profile, node.Parent) < 1 then
		local parent = find(profile, node.Parent)
		return ("Needs a point in %s"):format(parent and parent.Name or node.Parent)
	end
	return nil
end

-- the whole build is legal (used before taking a point back)
local function legal(profile)
	local classNodes, pathNodes = Talents.Trees(profile)
	if sum(profile, pathNodes) > 0 and sum(profile, classNodes) < Config.PathAt then
		return false
	end
	for _, nodes in ipairs({ classNodes, pathNodes or {} }) do
		for _, n in ipairs(nodes) do
			if rankOf(profile, n.Id) > 0 then
				if sum(profile, nodes, n.Row) < (n.Row - 1) * Config.GateEvery then
					return false
				end
				if n.Parent and rankOf(profile, n.Parent) < 1 then
					return false
				end
			end
		end
	end
	return true
end

function Talents.Spend(profile, id, option)
	local node, nodes, isPath = find(profile, type(id) == "string" and id or "")
	if not node then
		return false, "BadTalent"
	end
	local t = tree(profile)
	local rank = t.Ranks[id] or 0
	if node.Options then
		option = tonumber(option)
		if option ~= 1 and option ~= 2 then
			option = if rank > 0 then nil else 1
		end
		if rank > 0 then -- a taken choice: swap (free)
			if option then
				t.Picks[id] = option
				return true
			end
			return false, "MaxRank"
		end
	end
	if rank >= maxOf(node) then
		return false, "MaxRank"
	end
	local _, _, free = Talents.Points(profile)
	if free < 1 then
		return false, "NoPoints"
	end
	local why = blocked(profile, node, nodes, isPath)
	if why then
		return false, "Locked", why
	end
	t.Ranks[id] = rank + 1
	if node.Options then
		t.Picks[id] = option or 1
	end
	return true
end

function Talents.Remove(profile, id)
	local node = find(profile, type(id) == "string" and id or "")
	if not node then
		return false, "BadTalent"
	end
	local t = tree(profile)
	local rank = t.Ranks[id] or 0
	if rank < 1 then
		return false, "NoRank"
	end
	t.Ranks[id] = if rank > 1 then rank - 1 else nil
	if not legal(profile) then
		t.Ranks[id] = rank
		return false, "Needed"
	end
	if t.Ranks[id] == nil then
		t.Picks[id] = nil
	end
	return true
end

function Talents.Reset(profile)
	profile.Season.TalentTree = { Ranks = {}, Picks = {} }
	return true
end

-- the option a hero of this role would take: tanks and healers lean to health, defense and healing
local TOUGH = { MaxHealth = true, Defense = true, DamageTaken = true, HealingTaken = true, HealingDealt = true }
local function preferredOption(node, role)
	if not node.Options then
		return nil
	end
	local wantTough = role == "Tank" or role == "Healer"
	for index, option in ipairs(node.Options) do
		local tough = false
		for _, e in ipairs(option.Effects) do
			if e.Stat and TOUGH[e.Stat] then
				tough = true
			end
		end
		if tough == wantTough then
			return index
		end
	end
	return 1
end

function Talents.AutoSpend(profile)
	local class = Classes[profile.Season.ClassId]
	local role = class and class.Role or "Damage"
	local classNodes, pathNodes = Talents.Trees(profile)
	local spent = 0
	local function fill(nodes, stopAt)
		local moved = true
		while moved do
			moved = false
			if select(3, Talents.Points(profile)) < 1 then
				return
			end
			if stopAt and sum(profile, nodes) >= stopAt then
				return
			end
			for _, n in ipairs(nodes) do
				if rankOf(profile, n.Id) < maxOf(n) and Talents.Spend(profile, n.Id, preferredOption(n, role)) then
					spent += 1
					moved = true
					break
				end
			end
		end
	end
	fill(classNodes, Config.PathAt)
	if pathNodes then
		fill(pathNodes)
	end
	fill(classNodes)
	return spent
end

-- every effect a character's spent points give: list of { Effect, Rank }
local function activeEffects(profile)
	local out = {}
	local classNodes, pathNodes = Talents.Trees(profile)
	local t = profile.Season.TalentTree
	for _, nodes in ipairs({ classNodes, pathNodes or {} }) do
		for _, n in ipairs(nodes) do
			local rank = rankOf(profile, n.Id)
			if rank > 0 then
				local effects = n.Effects
				if n.Options then
					local pick = (t and t.Picks and t.Picks[n.Id]) or 1
					local option = n.Options[pick] or n.Options[1]
					effects = option.Effects
				end
				for _, e in ipairs(effects or {}) do
					table.insert(out, { Effect = e, Rank = rank })
				end
			end
		end
	end
	return out
end

function Talents.Mods(profile)
	local mods = {}
	for _, entry in ipairs(activeEffects(profile)) do
		local e = entry.Effect
		if e.Stat then
			table.insert(mods, { Stat = e.Stat, Mode = e.Mode, Value = e.PerRank * entry.Rank * (Config.Scale or 1) })
		end
	end
	return mods
end

function Talents.Boosts(profile)
	local boosts = {}
	for _, entry in ipairs(activeEffects(profile)) do
		local e = entry.Effect
		if e.Skill then
			local b = boosts[e.Skill] or {}
			boosts[e.Skill] = b
			b[e.Boost] = (b[e.Boost] or 0) + e.PerRank * entry.Rank * (if e.Boost == "Power" then (Config.SkillPowerScale or 1) else 1)
		end
	end
	return boosts
end

-- old callers: the Fortune (Reward) and Party Spirit (Party) talents are gone with the shared talents
function Talents.Rewards(_profile)
	return { GoldGain = 0, XPGain = 0 }
end

function Talents.PartyMods(_spiritRanks)
	return {}
end

local LABELS = {
	MaxHealth = "health", Attack = "attack", Defense = "defense", AttackSpeed = "attack speed", CritChance = "crit chance",
	CritMultiplier = "crit damage", DamageDealt = "damage", DamageTaken = "damage taken", Haste = "faster skills",
	HealingDealt = "healing done", HealingTaken = "healing received", Lifesteal = "lifesteal", MagicalDamageDealt = "magic damage",
	PhysicalDamageDealt = "physical damage", PetDamage = "pet damage", PetHaste = "faster pet strikes", PetBleed = "chance pet hits bleed",
	PetLifesteal = "of pet damage heals you", MinionPower = "minion power", OpeningStrike = "damage on your first hit on each enemy",
	BackRowDamage = "damage to the back row",
}

local function pct(v)
	local p = v * 100
	local r = math.floor(p * 10 + 0.5) / 10
	return if r == math.floor(r) then tostring(math.floor(r)) else tostring(r)
end

local function num(v)
	local r = math.floor(v * 10 + 0.5) / 10
	return if r == math.floor(r) then tostring(math.floor(r)) else tostring(r)
end

local function skillText(abilityId, boost, value)
	local def = Abilities[abilityId]
	local name = def and def.DisplayName or abilityId
	if boost == "Duration" then
		return ("%s lasts %s s longer"):format(name, num(value))
	elseif boost == "Cooldown" then
		return ("%s recharges %s%% faster"):format(name, pct(value))
	elseif boost == "Count" then
		return ("%s raises %d more"):format(name, value)
	elseif boost == "Strength" then
		return ("%s's effects are %s%% stronger"):format(name, pct(value))
	end
	local damage, heal, shield, raise = false, false, false, false
	for _, e in ipairs(def and def.Effects or {}) do
		damage = damage or e.Type == "Damage"
		heal = heal or e.Type == "Heal" or e.Type == "Revive" or e.Type == "Devour"
		shield = shield or e.Type == "Shield"
		raise = raise or e.Type == "Raise"
	end
	if raise and not damage then
		return ("%s's minions are %s%% stronger"):format(name, pct(value))
	elseif damage and heal then
		return ("%s deals and heals %s%% more"):format(name, pct(value))
	elseif damage then
		return ("%s deals +%s%% damage"):format(name, pct(value))
	elseif heal and shield then
		return ("%s heals and shields %s%% more"):format(name, pct(value))
	elseif heal then
		return ("%s heals %s%% more"):format(name, pct(value))
	elseif shield then
		return ("%s shields %s%% more"):format(name, pct(value))
	end
	return ("%s is %s%% stronger"):format(name, pct(value))
end

function Talents.Describe(effect, rank)
	rank = math.max(rank or 1, 1)
	if effect.Skill then
		return skillText(effect.Skill, effect.Boost, effect.PerRank * rank * (if effect.Boost == "Power" then (Config.SkillPowerScale or 1) else 1))
	end
	local value = effect.PerRank * rank * (Config.Scale or 1)
	local label = LABELS[effect.Stat] or effect.Stat
	if effect.Stat == "DamageTaken" then
		return ("-%s%% damage taken"):format(pct(-value))
	elseif effect.Stat == "Haste" then
		return ("Skills recharge %s%% faster"):format(pct(value))
	elseif effect.Stat == "PetLifesteal" then
		return ("%s%% of your pets' damage heals you"):format(pct(value))
	end
	return ("+%s%% %s"):format(pct(value), label)
end

local function describeAll(effects, rank)
	local parts = {}
	for _, e in ipairs(effects or {}) do
		table.insert(parts, Talents.Describe(e, rank))
	end
	return table.concat(parts, ", ")
end

local function nodeView(profile, node, nodes, isPath)
	local rank = rankOf(profile, node.Id)
	local max = maxOf(node)
	local why = if rank < max then blocked(profile, node, nodes, isPath) else nil
	local t = profile.Season.TalentTree
	local view = {
		Id = node.Id, Row = node.Row, Col = node.Col, Kind = node.Kind, Name = node.Name, Icon = node.Icon, Parent = node.Parent,
		Rank = rank, Max = max, Why = why,
		State = if rank >= max then "max" elseif rank > 0 then "some" elseif why then "locked" else "open",
	}
	if node.Options then
		view.Pick = if rank > 0 then ((t and t.Picks and t.Picks[node.Id]) or 1) else nil
		view.Options = {}
		for index, option in ipairs(node.Options) do
			view.Options[index] = { Name = option.Name, Icon = option.Icon, Text = describeAll(option.Effects, 1) }
		end
		if view.Pick then
			view.Name = node.Options[view.Pick].Name
			view.Icon = node.Options[view.Pick].Icon
		elseif view.Icon == nil and node.Options[1] then
			view.Icon = node.Options[1].Icon -- unpicked: show the first option's picture
		end
	else
		view.Skill = node.Effects[1] and node.Effects[1].Skill
		view.Now = if rank > 0 then describeAll(node.Effects, rank) else nil
		view.Next = if rank < max then describeAll(node.Effects, rank + 1) else nil
	end
	return view
end

function Talents.Status(profile)
	local total, spent, free = Talents.Points(profile)
	local classNodes, pathNodes, pathId = Talents.Trees(profile)
	local classId = profile.Season.ClassId
	local out = {
		Total = total, Spent = spent, Free = free, OpenLevel = Config.OpenLevel, PathAt = Config.PathAt, GateEvery = Config.GateEvery,
		Open = (profile.Season.Level or 1) >= Config.OpenLevel,
		ClassTree = { Id = classId, Name = classId, Color = Config.Classes[classId] and Config.Classes[classId].Color, Spent = sum(profile, classNodes), Nodes = {} },
	}
	for _, n in ipairs(classNodes) do
		table.insert(out.ClassTree.Nodes, nodeView(profile, n, classNodes, false))
	end
	if pathNodes then
		local def = Config.Paths[pathId]
		out.PathTree = { Id = pathId, Name = pathId, Color = def.Color, Spent = sum(profile, pathNodes), Locked = sum(profile, classNodes) < Config.PathAt, Nodes = {} }
		for _, n in ipairs(pathNodes) do
			table.insert(out.PathTree.Nodes, nodeView(profile, n, pathNodes, true))
		end
	end
	return out
end

return Talents
