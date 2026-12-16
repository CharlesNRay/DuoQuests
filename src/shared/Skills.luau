--[[
	Skills (ModuleScript)
	Location: ReplicatedStorage > Shared > Skills

	Rules for owning, levelling and equipping skills. Pure functions with no
	Roblox APIs. The server uses these to validate every equip request, since
	the client may only ever ask: "equip these skills in this order".

	  Skills.SLOTS                      number of equipped skills (4)
	  Skills.MAX_SLOT_LEVEL             level cap for every slot (20)
	  Skills.ClampSlotLevel(n)          n limited to 1..MAX_SLOT_LEVEL
	  Skills.Pool(classId, subclassId?) the class's skills (plus the chosen subclass's, minus what it closes), lowest rarity first
	  Skills.AllSkills(classId)         every skill the class can ever hold, any subclass path
	  Skills.StarterAbilities(classId)  skills a new player owns (default loadout)
	  Skills.ValidateLoadout(classId, abilityIds, owned)
	                                    -> true, or false + reason
	      owned is a table keyed by ability id (Season.OwnedAbilities).
	      reasons: "NotAList", "TooMany", "Duplicate", "UnknownAbility",
	               "WrongClass", "NotOwned"

	A loadout is an ordered list; slot 1 has casting priority. LEVELS BELONG TO
	THE SLOT: a slot keeps its level when a different skill is put in it
	(Season.SlotLevels[classId][slotIndex]). Moving a skill to another slot
	changes its priority and gives it that slot's level.
]]

local Abilities = require(script.Parent.Config.Abilities)
local Classes = require(script.Parent.Config.Classes)
local Rarities = require(script.Parent.Config.Rarities)
local Subclasses = require(script.Parent.Subclasses)

local Skills = {}

Skills.SLOTS = 4
Skills.MAX_SLOT_LEVEL = 20 -- placeholder; raise as the game grows
Skills.MAX_LEVEL = 40 -- a skill's combat level = rank + tier bonus + slot level - 1

local function rarityOf(abilityId)
	local def = Abilities[abilityId]
	assert(def ~= nil, "Unknown ability: " .. tostring(abilityId))
	local rarity = Rarities[def.Rarity]
	assert(rarity ~= nil, "Ability has no valid Rarity: " .. tostring(abilityId))
	return rarity
end

function Skills.ClampSkillLevel(level)
	-- (2026-12-16) not rounded: a skill's combat level is fractional (SkillProgress.CombatLevel: level 120 = 40)
	local n = tonumber(level) or 1
	if n ~= n then
		n = 1
	end
	return math.clamp(n, 1, Skills.MAX_LEVEL)
end

function Skills.ClampSlotLevel(level)
	return math.clamp(math.floor(level or 1), 1, Skills.MAX_SLOT_LEVEL)
end

-- ids = base class pool + extra (subclass) skill ids, rarity sorted
local function sortedPool(class, extra)
	local entries = {}
	local all = table.clone(class.AbilityPool)
	for _, id in ipairs(extra) do
		table.insert(all, id)
	end
	for index, abilityId in ipairs(all) do
		table.insert(entries, { Id = abilityId, Order = rarityOf(abilityId).Order, Index = index })
	end
	table.sort(entries, function(a, b)
		if a.Order ~= b.Order then
			return a.Order < b.Order
		end
		return a.Index < b.Index
	end)

	local ids = {}
	for _, entry in ipairs(entries) do
		table.insert(ids, entry.Id)
	end
	return ids
end

function Skills.Pool(classId, subclassId)
	local class = Classes[classId]
	assert(class ~= nil, "Unknown class: " .. tostring(classId))
	local ids = sortedPool(class, if subclassId then Subclasses.SkillIds(subclassId) else {})
	if subclassId then -- the path closes the other style's class skills
		local closed = Subclasses.Closed(subclassId)
		local open = {}
		for _, id in ipairs(ids) do
			if not closed[id] then
				table.insert(open, id)
			end
		end
		ids = open
	end
	return ids
end

function Skills.AllSkills(classId)
	local class = Classes[classId]
	assert(class ~= nil, "Unknown class: " .. tostring(classId))
	return sortedPool(class, Subclasses.AllSkillIds(classId))
end

function Skills.StarterAbilities(classId)
	local class = Classes[classId]
	assert(class ~= nil, "Unknown class: " .. tostring(classId))
	return table.clone(class.DefaultLoadout)
end

function Skills.ValidateLoadout(classId, abilityIds, owned, subclassId)
	local class = Classes[classId]
	if class == nil then
		return false, "UnknownClass"
	end
	if type(abilityIds) ~= "table" then
		return false, "NotAList"
	end
	if #abilityIds > Skills.SLOTS then
		return false, "TooMany"
	end
	-- a plain list only: keys 1..n, no holes, nothing else (a remote can deliver { nil, "a", "b", "c" }, which ipairs
	-- below would not even look at; saved as is, it made the save or party record unsavable, 2026-12-14)
	local count = 0
	for k in pairs(abilityIds) do
		if type(k) ~= "number" or k % 1 ~= 0 or k < 1 or k > Skills.SLOTS then
			return false, "NotAList"
		end
		count += 1
	end
	for index = 1, count do
		if abilityIds[index] == nil then
			return false, "NotAList"
		end
	end

	local inPool = {}
	for _, id in ipairs(class.AbilityPool) do
		inPool[id] = true
	end
	-- subclass skills are allowed here; owning them is what the chosen path gates
	for _, id in ipairs(Subclasses.AllSkillIds(classId)) do
		inPool[id] = true
	end
	-- on a path: only what the path can use (no closed class skills, no other path's skills)
	if subclassId then
		inPool = {}
		for _, id in ipairs(Skills.Pool(classId, subclassId)) do
			inPool[id] = true
		end
	end

	local seen = {}
	for _, abilityId in ipairs(abilityIds) do
		if type(abilityId) ~= "string" or Abilities[abilityId] == nil then
			return false, "UnknownAbility"
		end
		if seen[abilityId] then
			return false, "Duplicate"
		end
		seen[abilityId] = true
		if not inPool[abilityId] then
			return false, "WrongClass"
		end
		if owned == nil or owned[abilityId] == nil then
			return false, "NotOwned"
		end
	end
	return true
end

return Skills
