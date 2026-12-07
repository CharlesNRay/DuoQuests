--[[
	Paragon (ModuleScript): Ascension (player-visible name; code and saves keep "Paragon"). Levels from level 90 on
	(owner 2026-12-06: progression that keeps going after level 120).

	From level 90 (Config OpenLevel, with the advanced subclass) XP fills Ascension levels too, and past the cap only
	Ascension (Progression.AddXP). Season.Paragon = { Level, XP, Spent = { [starId] = n }, Perks = { ["10"] = 1..3 } }.

	Two parts (owner 2026-12-06: "make it more interesting than attack/health/defense"):
	  Stars      every level is one point for one of six stars (Paragon.STATS): Might, Vitality, Bulwark, Ferocity,
	             Swiftness (capped: it is cooldowns), Kinship (pets). A point left unspent still gives Unspent to
	             Attack, Health and Defense each, so a player who never opens the screen keeps a small bonus.
	  Milestones every 10 levels up to 60 a pick of one of three perks (Paragon.MILESTONES; swap free), past 60 every
	             10 levels an automatic "Ascendant Star" (+1% damage and health). Titles at 10 / 25 / 50 / 100.
	Each star point and each milestone tier is priced the same as its neighbours (docs/BALANCE.md "Ascension").

	  Paragon.Info(season)                  -> what the Ascension screen draws (stars, milestones, title)
	  Paragon.Spend(season, starId, count)  -> true, spent | false, reason ("Locked", "BadStat", "NoPoints", "Full")
	  Paragon.Pick(season, tier, option)    -> true | false, reason ("Locked", "BadPick", "NotYet")
	  Paragon.Reset(season)                 -> star points freed (free; perks stay picked)
	  Paragon.AutoSpend(season)             -> points spent, split evenly (capped stars skip when full); picks open milestones
	  Paragon.Mods(season, balanced)        -> { { Stat, Mode, Value, Source = "Paragon" } } for StatCalc (ExtraMods);
	                                           balanced = companions: an even split and a third of every perk option
	  Paragon.Title(level)                  -> title text or nil
]]
local Economy = require(script.Parent.Config.Economy)

local Paragon = {}

-- star id (saved key) -> sim stat, value per point (Mode Mul = percent of the stat, Add = flat), optional cap in points.
-- Prices (2026-12-06): Attack/Health 1.4% a point; Defense counts less (DefenseScaleExp 0.5) so 2%; crit damage only
-- pays on crits (~50-70% late) so 3.5%; pets are ~20-35% of damage so 3%; Haste is capped at 25 points (15%).
Paragon.STATS = {
	{ Id = "Attack", Stat = "Attack", Mode = "Mul", Per = 0.014, Name = "Might", Short = "attack", Glyph = "⚔️" },
	{ Id = "Health", Stat = "MaxHealth", Mode = "Mul", Per = 0.014, Name = "Vitality", Short = "health", Glyph = "❤️" },
	{ Id = "Defense", Stat = "Defense", Mode = "Mul", Per = 0.02, Name = "Bulwark", Short = "defense", Glyph = "🛡️" },
	{ Id = "Crit", Stat = "CritMultiplier", Mode = "Add", Per = 0.035, Name = "Ferocity", Short = "crit damage", Glyph = "💥" },
	{ Id = "Haste", Stat = "Haste", Mode = "Add", Per = 0.006, Max = 25, Name = "Swiftness", Short = "faster skills", Glyph = "⏩" },
	{ Id = "Pet", Stat = "PetDamage", Mode = "Mul", Per = 0.03, Name = "Kinship", Short = "pet damage", Glyph = "🐾" },
}
local byId = {}
for _, def in ipairs(Paragon.STATS) do
	byId[def.Id] = def
end

-- milestone perks: three options a tier, each priced about the same (one stat or two smaller ones)
local function E(stat, mode, value)
	return { Stat = stat, Mode = mode, Value = value }
end
Paragon.MILESTONES = {
	{ Level = 10, Options = {
		{ Name = "First Blood", Glyph = "🩸", Text = "+30% damage on your first hit on each enemy", Effects = { E("OpeningStrike", "Add", 0.3) } },
		{ Name = "Vampiric", Glyph = "🧛", Text = "+3% lifesteal", Effects = { E("Lifesteal", "Add", 0.03) } },
		{ Name = "Second Wind", Glyph = "🌬️", Text = "+15% healing received", Effects = { E("HealingTaken", "Mul", 0.15) } },
	} },
	{ Level = 20, Options = {
		{ Name = "Quickdraw", Glyph = "🏹", Text = "+8% attack speed", Effects = { E("AttackSpeed", "Mul", 0.08) } },
		{ Name = "Hunter of the Weak", Glyph = "🎯", Text = "+15% damage to the back row", Effects = { E("BackRowDamage", "Add", 0.15) } },
		{ Name = "Thick Skin", Glyph = "🦏", Text = "-4% damage taken", Effects = { E("DamageTaken", "Mul", -0.04) } },
	} },
	{ Level = 30, Options = {
		{ Name = "Keen Eye", Glyph = "👁️", Text = "+5% crit chance", Effects = { E("CritChance", "Add", 0.05) } },
		{ Name = "Pack Leader", Glyph = "🐺", Text = "+12% pet damage, pets strike 8% faster", Effects = { E("PetDamage", "Mul", 0.12), E("PetHaste", "Add", 0.08) } },
		{ Name = "Warden", Glyph = "🏰", Text = "+5% health, +5% defense", Effects = { E("MaxHealth", "Mul", 0.05), E("Defense", "Mul", 0.05) } },
	} },
	{ Level = 40, Options = {
		{ Name = "Ruin", Glyph = "☄️", Text = "+6% damage", Effects = { E("DamageDealt", "Mul", 0.06) } },
		{ Name = "Titan", Glyph = "🗿", Text = "+7% health", Effects = { E("MaxHealth", "Mul", 0.07) } },
		{ Name = "Lifebinder", Glyph = "💖", Text = "+10% healing done", Effects = { E("HealingDealt", "Mul", 0.1) } },
	} },
	{ Level = 50, Options = {
		{ Name = "Overlord", Glyph = "💀", Text = "+20% minion power", Effects = { E("MinionPower", "Add", 0.2) } },
		{ Name = "Butcher", Glyph = "🪓", Text = "+25% crit damage", Effects = { E("CritMultiplier", "Add", 0.25) } },
		{ Name = "Unyielding", Glyph = "⛰️", Text = "-5% damage taken", Effects = { E("DamageTaken", "Mul", -0.05) } },
	} },
	{ Level = 60, Options = {
		{ Name = "Ascendant Fury", Glyph = "🔥", Text = "+5% attack, +4% attack speed", Effects = { E("Attack", "Mul", 0.05), E("AttackSpeed", "Mul", 0.04) } },
		{ Name = "Ascendant Grace", Glyph = "✨", Text = "Skills recharge 5% faster, +4% healing done", Effects = { E("Haste", "Add", 0.05), E("HealingDealt", "Mul", 0.04) } },
		{ Name = "Ascendant Ward", Glyph = "🛡️", Text = "+4% health, -3% damage taken", Effects = { E("MaxHealth", "Mul", 0.04), E("DamageTaken", "Mul", -0.03) } },
	} },
}
local byTier = {}
for _, m in ipairs(Paragon.MILESTONES) do
	byTier[tostring(m.Level)] = m
end
local LAST_TIER = Paragon.MILESTONES[#Paragon.MILESTONES].Level
Paragon.STAR_EVERY = 10 -- past the last milestone: every 10 levels an Ascendant Star
Paragon.STAR_EFFECTS = { E("DamageDealt", "Mul", 0.01), E("MaxHealth", "Mul", 0.01) }
Paragon.TITLES = { { Level = 10, Name = "Ascended" }, { Level = 25, Name = "Star-touched" }, { Level = 50, Name = "Celestial" }, { Level = 100, Name = "Eternal" } }

local function cfg()
	return Economy.Paragon
end

-- the level Ascension opens at (90, with the advanced subclass)
function Paragon.OpenLevel()
	return cfg().OpenLevel or Economy.MaxLevel
end

local function record(season)
	season.Paragon = season.Paragon or { Level = 0, XP = 0 }
	local para = season.Paragon
	if type(para.Spent) ~= "table" then
		para.Spent = {}
	end
	if type(para.Perks) ~= "table" then
		para.Perks = {}
	end
	return para
end

local function spentOf(para, id)
	return math.max(0, math.floor(tonumber(para and para.Spent and para.Spent[id]) or 0))
end

local function spentTotal(para)
	local n = 0
	for _, def in ipairs(Paragon.STATS) do
		n += spentOf(para, def.Id)
	end
	return n
end

function Paragon.Free(season)
	local para = season.Paragon
	if not para then
		return 0
	end
	return math.max(0, (para.Level or 0) - spentTotal(para))
end

function Paragon.Title(level)
	local name = nil
	for _, t in ipairs(Paragon.TITLES) do
		if (level or 0) >= t.Level then
			name = t.Name
		end
	end
	return name
end

-- Ascendant Stars earned past the last milestone
local function starsOf(level)
	return math.max(0, math.floor(((level or 0) - LAST_TIER) / Paragon.STAR_EVERY))
end

local function describe(effects)
	local parts = {}
	for _, e in ipairs(effects) do
		table.insert(parts, ("%s %+.1f%%"):format(e.Stat, e.Value * 100))
	end
	return table.concat(parts, ", ")
end
Paragon.Describe = describe

function Paragon.Info(season)
	local Progression = require(script.Parent.Progression)
	local para = season.Paragon or { Level = 0, XP = 0 }
	local level = para.Level or 0
	local stars = {}
	for _, def in ipairs(Paragon.STATS) do
		local n = spentOf(para, def.Id)
		table.insert(stars, { Id = def.Id, Name = def.Name, Short = def.Short, Glyph = def.Glyph, Spent = n, Per = def.Per, Mode = def.Mode, Max = def.Max, Value = n * def.Per })
	end
	local milestones = {}
	for _, m in ipairs(Paragon.MILESTONES) do
		local opts = {}
		for i, o in ipairs(m.Options) do
			opts[i] = { Name = o.Name, Glyph = o.Glyph, Text = o.Text }
		end
		local picked = tonumber(para.Perks and para.Perks[tostring(m.Level)])
		table.insert(milestones, { Level = m.Level, Open = level >= m.Level, Picked = picked, Options = opts })
	end
	local spent = {}
	for _, s in ipairs(stars) do
		spent[s.Id] = s.Spent
	end
	local nextTitle = nil
	for _, t in ipairs(Paragon.TITLES) do
		if level < t.Level then
			nextTitle = t
			break
		end
	end
	local openPicks = 0
	for _, m in ipairs(milestones) do
		if m.Open and not m.Picked then
			openPicks += 1
		end
	end
	return {
		Open = season.Level >= Paragon.OpenLevel(),
		OpenLevel = Paragon.OpenLevel(),
		Level = level,
		XP = para.XP or 0,
		Need = Progression.ParagonXPToNext(level),
		Free = Paragon.Free(season),
		OpenPicks = openPicks,
		Spent = spent,
		Stats = stars,
		Milestones = milestones,
		AscendantStars = starsOf(level),
		StarEvery = Paragon.STAR_EVERY,
		Title = Paragon.Title(level),
		NextTitle = nextTitle,
		PerPoint = cfg().PerPoint,
		Unspent = cfg().Unspent,
	}
end

function Paragon.Spend(season, statId, count)
	local def = byId[statId]
	if not def then
		return false, "BadStat"
	end
	if season.Level < Paragon.OpenLevel() or not season.Paragon then
		return false, "Locked"
	end
	count = math.floor(tonumber(count) or 1)
	if count < 1 then
		return false, "BadStat"
	end
	local para = record(season)
	local room = if def.Max then def.Max - spentOf(para, statId) else math.huge
	if room <= 0 then
		return false, "Full"
	end
	local n = math.min(count, Paragon.Free(season), room)
	if n <= 0 then
		return false, "NoPoints"
	end
	para.Spent[statId] = spentOf(para, statId) + n
	return true, n
end

function Paragon.Pick(season, tier, option)
	local m = byTier[tostring(tier)]
	option = math.floor(tonumber(option) or 0)
	if not m or option < 1 or option > #m.Options then
		return false, "BadPick"
	end
	if season.Level < Paragon.OpenLevel() or not season.Paragon then
		return false, "Locked"
	end
	if (season.Paragon.Level or 0) < m.Level then
		return false, "NotYet"
	end
	record(season).Perks[tostring(m.Level)] = option
	return true
end

function Paragon.Reset(season)
	local para = season.Paragon
	if not para or not para.Spent then
		return 0
	end
	local n = spentTotal(para)
	para.Spent = {}
	return n
end

function Paragon.AutoSpend(season)
	if season.Level < Paragon.OpenLevel() or not season.Paragon then
		return 0
	end
	local para = record(season)
	local total = 0
	while Paragon.Free(season) > 0 do
		-- the star with the fewest points next (ties in list order; full stars skipped), so the split stays even
		local pick, low = nil, math.huge
		for _, def in ipairs(Paragon.STATS) do
			local have = spentOf(para, def.Id)
			if have < low and (def.Max == nil or have < def.Max) then
				pick, low = def.Id, have
			end
		end
		if not pick then
			break
		end
		para.Spent[pick] = low + 1
		total += 1
	end
	-- open milestones with no pick: take the first option (the screen shows it, swap free)
	for _, m in ipairs(Paragon.MILESTONES) do
		if (para.Level or 0) >= m.Level and not para.Perks[tostring(m.Level)] then
			para.Perks[tostring(m.Level)] = 1
		end
	end
	return total
end

function Paragon.Mods(season, balanced)
	local para = season.Paragon
	local level = para and para.Level or 0
	if level <= 0 then
		return {}
	end
	local c = cfg()
	local sums = {} -- [stat] = { Mode, Value }
	local function add(stat, mode, value)
		if value == 0 then
			return
		end
		local key = stat .. "|" .. mode
		local s = sums[key] or { Stat = stat, Mode = mode, Value = 0 }
		sums[key] = s
		s.Value += value
	end
	if balanced then
		-- companions: every level as an even split (capped stars get their share up to the cap, the rest spreads)
		local left, open = level, {}
		for _, def in ipairs(Paragon.STATS) do
			table.insert(open, def)
		end
		local each = left / #open
		local spread = {}
		for _, def in ipairs(open) do
			local n = if def.Max then math.min(def.Max, each) else each
			spread[def.Id] = n
			left -= n
		end
		local uncapped = 0
		for _, def in ipairs(open) do
			if not def.Max then
				uncapped += 1
			end
		end
		for _, def in ipairs(open) do
			local n = spread[def.Id] + (if def.Max then 0 else left / uncapped)
			add(def.Stat, def.Mode, n * def.Per)
		end
		for _, m in ipairs(Paragon.MILESTONES) do
			if level >= m.Level then
				for _, o in ipairs(m.Options) do
					for _, e in ipairs(o.Effects) do
						add(e.Stat, e.Mode, e.Value / #m.Options)
					end
				end
			end
		end
	else
		local free = Paragon.Free(season)
		for _, def in ipairs(Paragon.STATS) do
			add(def.Stat, def.Mode, spentOf(para, def.Id) * def.Per)
		end
		for _, stat in ipairs({ "Attack", "MaxHealth", "Defense" }) do
			add(stat, "Mul", free * c.Unspent)
		end
		for _, m in ipairs(Paragon.MILESTONES) do
			local pick = tonumber(para.Perks and para.Perks[tostring(m.Level)])
			local o = pick and level >= m.Level and m.Options[pick]
			if o then
				for _, e in ipairs(o.Effects) do
					add(e.Stat, e.Mode, e.Value)
				end
			end
		end
	end
	local stars = starsOf(level)
	for _, e in ipairs(Paragon.STAR_EFFECTS) do
		add(e.Stat, e.Mode, e.Value * stars)
	end
	local mods = {}
	for _, s in pairs(sums) do
		table.insert(mods, { Stat = s.Stat, Mode = s.Mode, Value = s.Value, Source = "Paragon" })
	end
	table.sort(mods, function(a, b)
		return a.Stat .. a.Mode < b.Stat .. b.Mode
	end)
	return mods
end

return Paragon
