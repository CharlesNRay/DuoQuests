--[[
	SkillBoost (ModuleScript): a copy of an ability definition with talent upgrades applied (Config/TalentTrees Skill
	nodes). StatCalc hands the copy to the fight as the ability slot's Def, so combat and the numbers agree.

	  boost = { Power = 0.2, Duration = 1.5, Strength = 0.1, Cooldown = 0.2, Count = 1 }   (any subset)
	    Power     x(1 + p) on Multiplier, PercentMaxHealth, PercentTargetHealth, Power, MinionLife, HealthFraction
	              (Damage, Heal, Shield, Raise, Devour, Revive effects; per-level growth too)
	    Duration  + d seconds on ApplyStatus and Shield effects that last
	    Strength  x(1 + s) on a status's strength (its stat changes and damage over time)
	    Cooldown  x(1 - c) on the cooldown (and its floor)
	    Count     + n minions per Raise (and the cap)

	  SkillBoost.Apply(def, boost)    -> new def (the input is never changed), or def itself when boost is empty
	  SkillBoost.Changes(def, boost)  -> true when the boost changes at least one number (tests: no dead talents)
]]

local SkillBoost = {}

local POWER_FIELDS = { "Multiplier", "PercentMaxHealth", "PercentTargetHealth", "Power", "MinionLife", "HealthFraction" }
local POWER_TYPES = { Damage = true, Heal = true, Shield = true, Raise = true, Devour = true, Revive = true }

local function deepCopy(t)
	local out = {}
	for k, v in pairs(t) do
		out[k] = if type(v) == "table" then deepCopy(v) else v
	end
	return out
end

local function empty(boost)
	return boost == nil or next(boost) == nil
end

function SkillBoost.Apply(def, boost)
	if def == nil or empty(boost) then
		return def
	end
	local out = deepCopy(def)
	local power, duration, strength = boost.Power or 0, boost.Duration or 0, boost.Strength or 0
	for _, effect in ipairs(out.Effects or {}) do
		local per = effect.PerLevel
		if power ~= 0 and POWER_TYPES[effect.Type] then
			for _, field in ipairs(POWER_FIELDS) do
				if type(effect[field]) == "number" then
					effect[field] *= 1 + power
				end
				if per and type(per[field]) == "number" then
					per[field] *= 1 + power
				end
			end
		end
		if duration ~= 0 and (effect.Type == "ApplyStatus" or effect.Type == "Shield") and type(effect.Duration) == "number" then
			effect.Duration += duration
		end
		if strength ~= 0 and effect.Type == "ApplyStatus" then
			effect.Strength = (effect.Strength or 1) * (1 + strength)
			if per and type(per.Strength) == "number" then
				per.Strength *= 1 + strength
			end
		end
		if (boost.Count or 0) > 0 and effect.Type == "Raise" then
			effect.Count = (effect.Count or 1) + boost.Count
			effect.Max = (effect.Max or effect.Count) + boost.Count
		end
	end
	if (boost.Cooldown or 0) ~= 0 then
		local keep = 1 - math.clamp(boost.Cooldown, 0, 0.9)
		if type(out.Cooldown) == "number" then
			out.Cooldown *= keep
		end
		if type(out.MinCooldown) == "number" then
			out.MinCooldown *= keep
		end
		if type(out.CooldownPerLevel) == "number" then
			out.CooldownPerLevel *= keep
		end
	end
	return out
end

local function same(a, b)
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

function SkillBoost.Changes(def, boost)
	return not same(def, SkillBoost.Apply(def, boost))
end

return SkillBoost
