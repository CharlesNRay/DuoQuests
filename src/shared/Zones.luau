--[[
	Zones (ModuleScript)
	Location: ReplicatedStorage > Shared > Zones

	Pure rules for which zone a stage belongs to. The data is in Config/Zones.

	  Zones.IndexForStage(stage)      -> zone number, 1-based (10 stages each)
	  Zones.ForStage(stage)           -> { Index, Name, Theme, FirstStage, LastStage, Loop }
	                                     Theme is the Config/Zones entry (from loop 2 a tinted copy:
	                                     Theme.Corrupt = loop, Theme.BaseName); Loop is 1 the first
	                                     time through the list, then 2...
	  Zones.Corruption(loop)          -> { Prefix, Tint, Amount, ... } or nil on the first loop
	  Zones.StageInZone(stage)        -> 1..BossEvery (the boss is the last)
	  Zones.Count()                   -> number of authored zones
]]

local Config = require(script.Parent.Config.Zones)
local StageConfig = require(script.Parent.Config.Stages)

local Zones = {}

function Zones.Count()
	return #Config
end

function Zones.IndexForStage(stage)
	return (math.max(1, stage) - 1) // StageConfig.BossEvery + 1
end

function Zones.StageInZone(stage)
	return (math.max(1, stage) - 1) % StageConfig.BossEvery + 1
end

-- Past the authored list the zones come back changed (owner 2026-12-06: stages past 200 should not look the same):
-- loop 2 Corrupted, 3 Abyssal, 4+ Eternal (5 = "Eternal ... 2"). Colours lean toward the loop's tint, the air is hazier
-- and the time of day shifts; the monsters get the tint too (Stages.NewEnemies Corrupt -> client Replay).
Zones.CORRUPTION = {
	{ Prefix = "Corrupted", Tint = { 130, 60, 170 }, Amount = 0.35, ClockTime = 18.8, Haze = 0.45 },
	{ Prefix = "Abyssal", Tint = { 30, 60, 120 }, Amount = 0.45, ClockTime = 0, Haze = 0.5 },
	{ Prefix = "Eternal", Tint = { 190, 50, 60 }, Amount = 0.4, ClockTime = 18, Haze = 0.5 },
}

function Zones.Corruption(loop)
	if loop <= 1 then
		return nil
	end
	return Zones.CORRUPTION[math.min(loop - 1, #Zones.CORRUPTION)]
end

local function lerp(c, tint, a)
	if type(c) ~= "table" then
		return c
	end
	return {
		math.floor(c[1] + (tint[1] - c[1]) * a + 0.5),
		math.floor(c[2] + (tint[2] - c[2]) * a + 0.5),
		math.floor(c[3] + (tint[3] - c[3]) * a + 0.5),
	}
end

local variants = {}
local function variantTheme(themeIndex, loop)
	local key = themeIndex .. ":" .. loop
	if variants[key] then
		return variants[key]
	end
	local base = Config[themeIndex]
	local c = Zones.Corruption(loop)
	local extra = loop - 1 - #Zones.CORRUPTION -- past the last tint: "Eternal X 2", 3...
	local theme = table.clone(base)
	theme.BaseName = base.Name
	theme.Name = c.Prefix .. " " .. base.Name .. (if extra >= 1 then " " .. (extra + 1) else "")
	theme.Corrupt = loop
	theme.Ground = lerp(base.Ground, c.Tint, c.Amount * 0.8)
	theme.Sky = lerp(base.Sky, c.Tint, c.Amount)
	theme.Accent = lerp(base.Accent, c.Tint, c.Amount)
	theme.CloudColor = lerp(base.CloudColor or { 235, 235, 245 }, c.Tint, c.Amount + 0.15)
	theme.Haze = math.max(base.Haze or 0.25, c.Haze)
	-- night zones stay night; the rest shift toward the loop's time of day
	if not (base.ClockTime and (base.ClockTime < 6 or base.ClockTime > 19.5)) then
		theme.ClockTime = c.ClockTime
	end
	theme.Brightness = (base.Brightness or 2) * 0.85
	if base.Decor then
		theme.Decor = table.clone(base.Decor)
		theme.Decor.Color = lerp(base.Decor.Color, c.Tint, c.Amount)
	end
	variants[key] = theme
	return theme
end

function Zones.ForStage(stage)
	local index = Zones.IndexForStage(stage)
	local themeIndex = (index - 1) % #Config + 1
	local loop = (index - 1) // #Config + 1
	local theme = if loop > 1 then variantTheme(themeIndex, loop) else Config[themeIndex]
	return {
		Index = index,
		Name = theme.Name,
		Theme = theme,
		FirstStage = (index - 1) * StageConfig.BossEvery + 1,
		LastStage = index * StageConfig.BossEvery,
		Loop = loop,
	}
end

return Zones
