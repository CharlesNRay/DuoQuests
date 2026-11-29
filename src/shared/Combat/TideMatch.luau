--[[
	TideMatch (ModuleScript)
	Location: ReplicatedStorage > Shared > Combat > TideMatch

	The element circle of the season mechanic Tides (Config/Tides Beats / Attune). Pure, no clock: the simulation asks
	it about every hit when the fighters carry elements (entity.Tide on monsters, entity.Attune on heroes).

	  TideMatch.Beats(a, d)                 -> true when element a beats element d
	  TideMatch.SkillFactor(attack, defend) -> damage factor for a skill attuned to `attack` hitting a foe of element
	                                           `defend` (nil = non-elemental foe)
	  TideMatch.HitFactor(monster, attuned) -> damage factor for a monster of element `monster` hitting a hero whose
	                                           equipped attuned elements are the set `attuned` ({ [element] = true })
	  TideMatch.Label(factor)               -> "Strong" | "Weak" | nil (for the fight log and damage numbers)
	  TideMatch.Counter(defend)             -> the safe element to attune against a foe of `defend`: beats it, and the
	                                           foe does not beat it back (nil for Void foes: they beat every element a
	                                           player can attune)
]]

local Config = require(script.Parent.Parent.Config.Tides)

local TideMatch = {}

function TideMatch.Beats(a, d)
	local row = a and Config.Beats[a]
	return row ~= nil and d ~= nil and row[d] == true
end

function TideMatch.SkillFactor(attack, defend)
	if attack == nil then
		return 1
	end
	if TideMatch.Beats(attack, defend) then
		return Config.Attune.Strong
	end
	if TideMatch.Beats(defend, attack) then
		return Config.Attune.Weak
	end
	return 1
end

function TideMatch.HitFactor(monster, attuned)
	if monster == nil or attuned == nil then
		return 1
	end
	local factor = 1
	for element in pairs(attuned) do
		if TideMatch.Beats(monster, element) then
			factor = Config.Attune.Exposed
		end
	end
	return factor
end

function TideMatch.Label(factor)
	if factor > 1 then
		return "Strong"
	elseif factor < 1 then
		return "Weak"
	end
	return nil
end

function TideMatch.Counter(defend)
	for _, element in ipairs(Config.Attunable) do
		if TideMatch.Beats(element, defend) and not TideMatch.Beats(defend, element) then
			return element
		end
	end
	return nil
end

return TideMatch
