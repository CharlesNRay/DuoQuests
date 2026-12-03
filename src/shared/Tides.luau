--[[
	Tides (ModuleScript)
	Location: ReplicatedStorage > Shared > Tides

	The season mechanic "Elemental Tides" (Config/Tides, docs/SEASONS.md). Pure: everything takes the time.

	  Tides.On(seasonId?)                -> true when the season (default: the current one) runs Tides
	  Tides.Week(now)                    -> 0-based week of the current season
	  Tides.Element(now)                 -> id, def of the rising element this week
	  Tides.ZoneElement(zoneIndex)       -> element id of a zone (zones past 20 loop round), or nil
	  Tides.Rising(stage, now)           -> the element def when this stage's zone is rising (Tides on), else nil
	  Tides.EnemyMult(stage, now)        -> enemy health and attack factor for this stage (1 when not rising)
	  Tides.Rewards(stage, now)          -> { GoldGain, XPGain, RuneRolls } extra for a win on this stage (zeros when not rising)
	  Tides.StageElement(stage)          -> element id of this stage's monsters while Tides is on, else nil
	  Tides.StageEnemies(stage, now)     -> the stage's monsters with their element (entity.Tide) and the rising toughness
	  Tides.AttuneOf(member)             -> { [abilityId] = element } a fight member attunes (StageRunner.NewParty), or nil
	  Tides.SetAttune(map, abilityId, element) -> true | false, reason: element nil clears the skill (Profile Season.Attune,
	                                     or a party snapshot's GhostAttune)
	  Tides.Status(now)                  -> what the UI shows, or nil when Tides is off

	  Tides.SimClock = fn                for the balance bot only (tools/sim, mode "tides"): Tides is on whatever the season,
	                                     the season started at 0 and every function reads fn() instead of the time it is given
]]

local Config = require(script.Parent.Config.Tides)
local ZoneConfig = require(script.Parent.Config.Zones)
local SeasonClock = require(script.Parent.SeasonClock)
local Zones = require(script.Parent.Zones)
local Stages = require(script.Parent.Stages)

local Tides = {}
Tides.SimClock = nil

local zoneElement = {}
for id, def in pairs(Config.Elements) do
	for _, zone in ipairs(def.Zones) do
		zoneElement[zone] = id
	end
end

function Tides.On(seasonId)
	if Tides.SimClock then
		return true
	end
	local def = SeasonClock.Def(seasonId or SeasonClock.CurrentId())
	return def ~= nil and def.Mechanic == Config.Mechanic
end

function Tides.Week(now)
	if Tides.SimClock then
		return math.max(0, Tides.SimClock() // Config.Week)
	end
	local def = SeasonClock.Def(SeasonClock.CurrentId(now))
	local start = def and def.StartsAt or 0
	return math.max(0, (now - start) // Config.Week)
end

function Tides.Element(now)
	local id = Config.Order[Tides.Week(now) % #Config.Order + 1]
	return id, Config.Elements[id]
end

function Tides.ZoneElement(zoneIndex)
	return zoneElement[(zoneIndex - 1) % #ZoneConfig + 1]
end

function Tides.Rising(stage, now)
	if not Tides.On() then
		return nil
	end
	local id, def = Tides.Element(now)
	if Tides.ZoneElement(Zones.IndexForStage(stage)) == id then
		return def
	end
	return nil
end

function Tides.EnemyMult(stage, now)
	return if Tides.Rising(stage, now) then 1 + Config.Power else 1
end

function Tides.Rewards(stage, now)
	if Tides.Rising(stage, now) then
		return { GoldGain = Config.GoldGain, XPGain = Config.XPGain, RuneRolls = Config.RuneRolls }
	end
	return { GoldGain = 0, XPGain = 0, RuneRolls = 0 }
end

function Tides.StageElement(stage)
	if not Tides.On() then
		return nil
	end
	return Tides.ZoneElement(Zones.IndexForStage(stage))
end

function Tides.StageEnemies(stage, now, extra)
	local enemies = Stages.NewEnemies(stage, Tides.EnemyMult(stage, now) * (extra or 1))
	local element = Tides.StageElement(stage)
	local rising = Tides.Rising(stage, now) ~= nil
	for _, enemy in ipairs(enemies) do
		enemy.Tide = element
		enemy.TideRising = rising or nil -- the client draws rising monsters brighter
	end
	return enemies
end

function Tides.AttuneOf(member)
	if not Tides.On() then
		return nil
	end
	if member.Profile then
		return member.Profile.Season.Attune
	end
	return member.Snapshot and member.Snapshot.GhostAttune
end

function Tides.SetAttune(map, abilityId, element)
	if type(abilityId) ~= "string" then
		return false, "BadSkill"
	end
	if element ~= nil and not table.find(Config.Attunable, element) then
		return false, "BadElement" -- Void is for monsters only
	end
	map[abilityId] = element
	return true
end

function Tides.Status(now)
	if not Tides.On() then
		return nil
	end
	local id, def = Tides.Element(now)
	local zones = {}
	for _, zone in ipairs(def.Zones) do
		table.insert(zones, ZoneConfig[zone].Name)
	end
	local seasonDef = SeasonClock.Def(SeasonClock.CurrentId(now))
	local start = seasonDef and seasonDef.StartsAt or now
	local week = Tides.Week(now)
	local nextId = Config.Order[(week + 1) % #Config.Order + 1]
	return {
		Element = id,
		Name = def.Name,
		Color = def.Color,
		Zones = zones,
		ZoneIndexes = def.Zones,
		EndsAt = start + (week + 1) * Config.Week,
		Next = Config.Elements[nextId].Name,
		Power = Config.Power,
		GoldGain = Config.GoldGain,
		XPGain = Config.XPGain,
	}
end

return Tides
