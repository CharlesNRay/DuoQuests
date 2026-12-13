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

--[[ Pricing pass (owner 2026-12-06), run once when this module loads; it rewrites the generated Config in memory:
	1. A talent that upgraded ONE skill now upgrades a CATEGORY of skills (owner: "what if those skills aren't popular,
	   it's just wasted points"): the named skill decides the category (Damage, Heal, Buff, Debuff, Summon, All) and the
	   value shrinks by SHARE (it now covers several skills). effect.Skill stays (the icon and tests), effect.Tag is new.
	2. Every effect gets a price from WEIGHTS (about "+1% of a hero's output or survival" per point of value).
	   A choice's two options are set to the same price (their mean); a stat / skill node whose price per rank is far
	   from its tree's mean is pulled to within NODE_BAND of it. docs/BALANCE.md "Talent pricing".
]]
local WEIGHTS = { -- price of 1.0 of a stat effect (after Config.Scale)
	Attack = 1, DamageDealt = 1, MagicalDamageDealt = 1, PhysicalDamageDealt = 1, MaxHealth = 1,
	DamageTaken = 1.1, -- -10% damage taken is ~+11% effective health
	Defense = 0.5, HealingDealt = 0.8, HealingTaken = 0.5, AttackSpeed = 0.6, CritChance = 1.2, CritMultiplier = 0.4,
	Haste = 0.8, Lifesteal = 2, OpeningStrike = 0.25, BackRowDamage = 0.4, PetDamage = 0.35, PetHaste = 0.3,
	PetLifesteal = 0.6, PetBleed = 0.2, MinionPower = 0.4,
	ExecuteDamage = 0.5, ControlDamage = 0.5, DebuffedDamage = 0.6, WoundedAttack = 0.5, KillHeal = 4, Reflect = 0.8, -- conditional: cheaper than plain damage
	DotDamage = 0.5, DebuffDuration = 0.25, DebuffPower = 0.4, -- only damage over time / enemy debuffs benefit, so cheaper than plain damage
}
local TAG_WEIGHTS = { -- price of 1.0 of a category boost (Power after SkillPowerScale; Duration per second)
	Power = { Damage = 0.5, Heal = 0.4, Summon = 0.35 }, Duration = 0.025, Strength = 0.3, Cooldown = 0.5, Count = 0.1,
}
local SHARE = { Power = 0.4, Duration = 0.6, Strength = 0.45, Cooldown = 0.4, Count = 1 }
local NODE_BAND = { 0.8, 1.25 }
Talents.TAG_TEXT = { Damage = "damage skills", Heal = "healing and shield skills", Buff = "buffs you cast", Debuff = "debuffs you cast", Summon = "summon skills", All = "skills" }

local function enemyTarget(target)
	target = tostring(target or "")
	return target == "Primary" or target:find("Enem") ~= nil or target:find("Random") ~= nil
end

-- what a skill does: { Damage, Heal, Buff, Debuff, Summon } = true
local function kindsOf(abilityId)
	local k = {}
	local def = Abilities[abilityId]
	for _, e in ipairs(def and def.Effects or {}) do
		if e.Type == "Damage" then
			k.Damage = true
		elseif e.Type == "Heal" or e.Type == "Revive" or e.Type == "Devour" then
			k.Heal = true
		elseif e.Type == "Shield" then
			k.Heal, k.Buff = true, true
		elseif e.Type == "Raise" then
			k.Summon = true
		elseif e.Type == "ApplyStatus" then
			if enemyTarget(e.Target) then
				k.Debuff = true
			else
				k.Buff = true
			end
		end
	end
	return k
end
Talents.KindsOf = kindsOf

local function tagOf(abilityId, boost)
	if boost == "Cooldown" then
		return "All"
	elseif boost == "Count" then
		return "Summon"
	end
	local k = kindsOf(abilityId)
	if boost == "Power" then
		if k.Summon and not k.Damage then
			return "Summon"
		elseif k.Heal and not k.Damage then
			return "Heal"
		end
		return "Damage"
	end
	-- Duration / Strength: the skill's own statuses
	if k.Buff then
		return "Buff"
	elseif k.Debuff then
		return "Debuff"
	end
	return if k.Heal then "Buff" else "Debuff"
end

function Talents.Matches(abilityId, tag)
	if tag == "All" then
		return true
	end
	return kindsOf(abilityId)[tag] == true
end

local function priceOf(e)
	if e.Tag then
		local w = TAG_WEIGHTS[e.Boost]
		if type(w) == "table" then
			w = w[e.Tag] or 0.4
		end
		return math.abs(e.PerRank) * (if e.Boost == "Power" then (Config.SkillPowerScale or 1) else 1) * (w or 0.3)
	end
	return math.abs(e.PerRank) * (Config.Scale or 1) * (WEIGHTS[e.Stat] or 0.5)
end
Talents.PriceOf = priceOf

local function priceAll(effects)
	local v = 0
	for _, e in ipairs(effects or {}) do
		v += priceOf(e)
	end
	return v
end

local function scaleAll(effects, f)
	for _, e in ipairs(effects or {}) do
		if not (e.Tag and e.Boost == "Count") then -- whole minions stay whole
			e.PerRank *= f
		end
	end
end

local function pricePass()
	if Config._Priced then
		return
	end
	Config._Priced = true
	local trees = {}
	for _, t in pairs(Config.Classes) do
		table.insert(trees, t)
	end
	for _, t in pairs(Config.Paths) do
		table.insert(trees, t)
	end
	for _, t in ipairs(trees) do
		-- 1. skill upgrades become category upgrades
		for _, n in ipairs(t.Nodes) do
			local lists = { n.Effects }
			for _, o in ipairs(n.Options or {}) do
				table.insert(lists, o.Effects)
			end
			for _, list in ipairs(lists) do
				for _, e in ipairs(list or {}) do
					if e.Skill and not e.Tag then
						e.Tag = tagOf(e.Skill, e.Boost)
						e.PerRank *= SHARE[e.Boost] or 0.5
					end
				end
				-- two upgrades that became the same category in one option: one line, the values added
				local i = 1
				while list and i <= #list do
					local a, merged = list[i], false
					for j = 1, i - 1 do
						local b = list[j]
						if a.Tag and b.Tag == a.Tag and b.Boost == a.Boost then
							b.PerRank += if a.Boost == "Count" then 0 else a.PerRank
							table.remove(list, i)
							merged = true
							break
						end
					end
					if not merged then
						i += 1
					end
				end
			end
		end
		-- 2. choices: both options the same price
		for _, n in ipairs(t.Nodes) do
			if n.Options and #n.Options >= 2 then
				local total, count = 0, 0
				for _, o in ipairs(n.Options) do
					total += priceAll(o.Effects)
					count += 1
				end
				local mean = total / count
				for _, o in ipairs(n.Options) do
					local v = priceAll(o.Effects)
					if v > 0 then
						scaleAll(o.Effects, mean / v)
					end
				end
			end
		end
		-- 3. ranked nodes: price per rank within NODE_BAND of the tree's mean
		local sum, count = 0, 0
		for _, n in ipairs(t.Nodes) do
			if not n.Options then
				sum += priceAll(n.Effects)
				count += 1
			end
		end
		local mean = if count > 0 then sum / count else 0
		for _, n in ipairs(t.Nodes) do
			if not n.Options and mean > 0 then
				local v = priceAll(n.Effects)
				if v > 0 then
					local want = math.clamp(v, mean * NODE_BAND[1], mean * NODE_BAND[2])
					if want ~= v then
						scaleAll(n.Effects, want / v)
					end
				end
			end
		end
	end
end
pricePass()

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
	-- Season.Subclasses holds the DEEPEST tier chosen (the advanced path after level 90); the talent trees belong to the
	-- first-tier path, so walk up the chain until a tree id turns up (owner: the path tree vanished after the advanced pick)
	local defs = require(script.Parent.Config.Subclasses).Defs
	local walk = 0
	while pathId ~= nil and Config.Paths[pathId] == nil and defs[pathId] ~= nil and walk < 10 do
		pathId = defs[pathId].Parent
		walk += 1
	end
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

-- category upgrades (effect.Tag) reach every skill of the hero's class + path pool that fits the category
function Talents.Boosts(profile)
	local boosts = {}
	local pool = nil
	for _, entry in ipairs(activeEffects(profile)) do
		local e = entry.Effect
		if e.Skill then
			local value = e.PerRank * entry.Rank * (if e.Boost == "Power" then (Config.SkillPowerScale or 1) else 1)
			local targets = { e.Skill }
			if e.Tag then
				if not pool then
					local _, _, pathId = Talents.Trees(profile)
					pool = require(script.Parent.Skills).Pool(profile.Season.ClassId, pathId)
				end
				targets = {}
				for _, id in ipairs(pool) do
					if Talents.Matches(id, e.Tag) then
						table.insert(targets, id)
					end
				end
			end
			for _, id in ipairs(targets) do
				local b = boosts[id] or {}
				boosts[id] = b
				b[e.Boost] = (b[e.Boost] or 0) + value
			end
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
	BackRowDamage = "damage to the back row", DotDamage = "damage over time (poison, bleed, burn)", DebuffDuration = "debuff and damage over time duration",
	DebuffPower = "debuff strength", ExecuteDamage = "damage to foes under 35% health", ControlDamage = "damage to stunned, frozen, chilled or snared foes",
	DebuffedDamage = "damage to foes with a debuff", WoundedAttack = "damage while you are under half health",
	KillHeal = "of your max health healed on each kill", Reflect = "of damage taken thrown back at the attacker",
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
	if effect.Tag then
		local value = effect.PerRank * rank * (if effect.Boost == "Power" then (Config.SkillPowerScale or 1) else 1)
		local what = Talents.TAG_TEXT[effect.Tag] or "skills"
		local cap = what:sub(1, 1):upper() .. what:sub(2)
		if effect.Boost == "Duration" then
			return ("%s last %s s longer"):format(cap, num(value))
		elseif effect.Boost == "Cooldown" then
			return ("Skills recharge %s%% faster"):format(pct(value))
		elseif effect.Boost == "Count" then
			return ("Summon skills raise %d more"):format(value)
		elseif effect.Boost == "Strength" then
			return ("%s are %s%% stronger"):format(cap, pct(value))
		elseif effect.Tag == "Damage" then
			return ("Damage skills deal +%s%%"):format(pct(value))
		elseif effect.Tag == "Heal" then
			return ("Healing and shield skills +%s%%"):format(pct(value))
		elseif effect.Tag == "Summon" then
			return ("Summoned minions +%s%% stronger"):format(pct(value))
		end
		return ("%s +%s%%"):format(cap, pct(value))
	end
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
