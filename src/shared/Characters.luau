--[[
	Characters (ModuleScript)
	Location: ReplicatedStorage > Shared > Characters

	The main menu's characters. A character is just a class choice with its own season progress (level, gear, skills,
	stage frontier, currencies). A player keeps up to Max(profile) of them (MAX, +2 with the "Extra Character Slots"
	Game Pass, Config/Premium) and picks one to play at the main menu.

	Saved in Permanent.Slots (a list) and Permanent.ActiveSlot (0 = none yet):
	  Slots[i] = { ClassId, Key, Season = <that character's season data, only while it is NOT the one being played> }
	  Key: a number that never changes for that character (slot numbers move down when one is deleted); the party record
	  keys a parked character's progress by it (Party.SwitchCharacter). Permanent.NextCharKey hands them out.
	profile.Season always holds the season data of the ACTIVE character, so the rest of the game needs no changes. Selecting
	another character stashes the current Season in its slot and loads the other one.

	Permanent.Character.Created is kept true while a character is active, so older checks keep working.

	  Characters.MAX                        -> 2 (without the pass)
	  Characters.Max(profile)               -> MAX + the slot passes' CharacterSlots (4 with one, 6 with both)
	  Characters.Ensure(profile)            -- migrates an old single-class profile into slot 1 (safe to call any time)
	  Characters.List(profile)              -> { { Slot, ClassId, Level, HighestStage, SubclassId?, Active } }
	  Characters.Create(profile, classId)   -> true, slot | false, "Full" | "BadClass"   (does not start playing it)
	  Characters.Select(profile, slot)      -> true | false, "BadSlot"   (makes it the active character)
	  Characters.Delete(profile, slot)      -> true | false, "BadSlot" | "PlayingIt"   (gone for good; not the one in play)
	  Characters.ActiveKey(profile)         -> the active character's Key, or nil
	  Characters.Active(profile)            -> slot number or 0
	  Characters.Enter(profile) / Characters.Entered(profile)   per-session: has the player pressed Play yet? (not saved)
]]

local ProfileTemplate = require(script.Parent.ProfileTemplate)
local SeasonClock = require(script.Parent.SeasonClock)
local Character = require(script.Parent.Character)
local Gear = require(script.Parent.Gear)
local Passes = require(script.Parent.Passes)
local SeasonMail = require(script.Parent.SeasonMail)

local Characters = {}

Characters.MAX = 2

function Characters.Max(profile)
	return Characters.MAX + (Passes.Perks(profile).CharacterSlots or 0)
end

local entered = setmetatable({}, { __mode = "k" }) -- [profile] = true once the player has picked a character this session

local function slots(profile)
	local p = profile.Permanent
	p.Slots = p.Slots or {}
	p.ActiveSlot = p.ActiveSlot or 0
	return p.Slots
end

function Characters.Ensure(profile)
	local list = slots(profile)
	local p = profile.Permanent
	if #list == 0 and Character.Get(profile).Created then
		list[1] = { ClassId = profile.Season.ClassId }
		p.ActiveSlot = 1
	end
	if p.ActiveSlot > #list then
		p.ActiveSlot = 0
	end
	-- an empty placeholder season (after deleting the last-played character) must still be well formed: the state the
	-- client gets reads its loadout (seen 2026-11-28: a blank game, ApiService buildState failed on a nil loadout)
	local season = profile.Season
	if season and season.ClassId and (season.Loadouts == nil or season.Loadouts[season.ClassId] == nil) then
		ProfileTemplate.GrantClassStarters(season, season.ClassId)
	end
	-- the path split (2026-11-29): a path picked before it may still have closed skills/passives equipped
	if season and season.ClassId and season.Subclasses and season.Subclasses[season.ClassId] then
		require(script.Parent.Subclasses).CleanLoadouts(profile, season.ClassId)
	end
	for _, slot in ipairs(list) do -- stable keys (older saves had none: they get 1, 2... in order)
		if slot.Key == nil then
			p.NextCharKey = (p.NextCharKey or 0) + 1
			slot.Key = p.NextCharKey
		end
	end
end

function Characters.ActiveKey(profile)
	Characters.Ensure(profile)
	local slot = profile.Permanent.Slots[profile.Permanent.ActiveSlot]
	return slot and slot.Key or nil
end

-- Deletes a character for good (its level, gear, skills and progress this season). The character being played cannot
-- be deleted; at the main menu before pressing Play the last-played one can (no character is active afterwards).
function Characters.Delete(profile, slot)
	Characters.Ensure(profile)
	local p = profile.Permanent
	local list = p.Slots
	if type(slot) ~= "number" or slot ~= math.floor(slot) or list[slot] == nil then
		return false, "BadSlot"
	end
	if slot == p.ActiveSlot then
		if Characters.Entered(profile) then
			return false, "PlayingIt"
		end
		table.remove(list, slot)
		p.ActiveSlot = 0
		profile.Season = ProfileTemplate.NewSeasonData(SeasonClock.CurrentId()) -- nothing active: an empty season until one is picked
		ProfileTemplate.GrantClassStarters(profile.Season, profile.Season.ClassId) -- (well formed: the state reads its loadout)
		if #list == 0 then
			Character.Get(profile).Created = false -- (Ensure would otherwise rebuild a slot from the empty season)
		end
		return true
	end
	table.remove(list, slot)
	if slot < p.ActiveSlot then
		p.ActiveSlot -= 1
	end
	return true
end

function Characters.Active(profile)
	Characters.Ensure(profile)
	return profile.Permanent.ActiveSlot
end

function Characters.Enter(profile)
	entered[profile] = true
end

function Characters.Entered(profile)
	return entered[profile] == true
end

function Characters.List(profile)
	Characters.Ensure(profile)
	local active = profile.Permanent.ActiveSlot
	local out = {}
	for index, slot in ipairs(profile.Permanent.Slots) do
		local season = if index == active then profile.Season else slot.Season
		season = season or {}
		table.insert(out, {
			Slot = index, ClassId = slot.ClassId, Level = season.Level or 1, HighestStage = season.HighestStage or 1,
			SubclassId = season.Subclasses and season.Subclasses[slot.ClassId] or nil, Active = index == active,
		})
	end
	return out
end

function Characters.Create(profile, classId)
	Characters.Ensure(profile)
	local list = profile.Permanent.Slots
	if #list >= Characters.Max(profile) then
		return false, "Full"
	end
	if not Character.Playable(profile, classId) then
		return false, "BadClass"
	end
	local season = ProfileTemplate.NewSeasonData(SeasonClock.CurrentId())
	season.ClassId = classId
	ProfileTemplate.GrantClassStarters(season, classId)
	profile.Permanent.UnlockedClasses[classId] = true
	profile.Permanent.NextCharKey = (profile.Permanent.NextCharKey or #list) + 1
	table.insert(list, { ClassId = classId, Key = profile.Permanent.NextCharKey, Season = season })
	return true, #list
end

function Characters.Select(profile, slot)
	Characters.Ensure(profile)
	local list = profile.Permanent.Slots
	if type(slot) ~= "number" or slot ~= math.floor(slot) or list[slot] == nil then
		return false, "BadSlot"
	end
	local active = profile.Permanent.ActiveSlot
	if slot ~= active then
		if active ~= 0 and list[active] then
			list[active].Season = profile.Season
		end
		profile.Season = list[slot].Season or ProfileTemplate.NewSeasonData(SeasonClock.CurrentId())
		list[slot].Season = nil
		profile.Season.ClassId = list[slot].ClassId
		profile.Permanent.ActiveSlot = slot
	end
	local c = Character.Get(profile)
	c.Created = true
	c.UseAvatar = true -- heroes wear the player's own Roblox avatar
	Gear.EnsureStarter(profile) -- every character owns a weapon
	Gear.FillEmpty(profile) -- empty slots take the best fitting piece from the bag
	SeasonMail.Deliver(profile) -- what last season still owed them
	return true
end

return Characters
