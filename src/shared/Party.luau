--[[
	Party (ModuleScript)
	Location: ReplicatedStorage > Shared > Party

	The rules of a party of up to four players (Party.MAX_MEMBERS), as pure functions on a plain "party record"
	table. A later PartyService saves the record to its own DataStore and calls
	these; nothing here touches Roblox APIs, so it is all headless-testable.

	Party record
	  PartyId, SeasonId
	  Members      { userId, ... } (1 to 4)
	  Companions   starter ghosts filling the empty seats, so every fight has Party.SEATS heroes (Party.SyncCompanions)
	  Stage        the stage the party is fighting now
	  Frontier     the furthest stage the party has unlocked
	  Farm         true while replaying an earlier stage picked on the map
	  Snapshots    { [tostring(userId)] = snapshot }   the "ghost" of each member
	  Pending      { [tostring(userId)] = AFK rewards waiting to be claimed }
	  LastActiveAt os.time of the last moment any member was online
	  History kept per snapshot lets the owner undo ghost loadout changes

	UltimateId   optional: the pair's chosen ultimate (Party.SetUltimate)

	Snapshot (a member's saved build, used as their ghost while offline)
	  UserId, Name, ClassId, SubclassId?, PetId?, PetLevel?, Gear (equipped items), Level, Frontier, SlotLevels, Owned, GhostLoadout,
	  History, SavedAt
	  GhostLoadout is separate from the player's own loadout. Either party member
	  can edit it (SetGhostLoadout), so partners never have to be online together
	  to swap in a skill a boss needs. It is only used while the owner is offline.
	  The ghost is NOT boosted by offline time: it is just the last snapshot.

	Flow
	  OpenSession   a member logs in: season check, AFK for the both-offline gap
	                is worked out and queued for BOTH members, snapshot refreshed
	  Claim         pay the member: partner-progress catch-up + queued AFK gains
	  OnlineTick    run one stage fight: online members fight with the partner's
	                ghost if they are offline; does nothing if nobody is online
	  RefreshSnapshot  call on logout and whenever a member changes their build

	Progress rules
	  * A party starts at the WEAKER member's frontier. A stronger player never
	    lifts it: they carry the weaker partner up until the pair can't climb.
	  * Online member(s) + ghost clear a new stage: the party Frontier moves, and
	    the offline partner is paid for those stages when they Claim.
	  * Both offline: the party never advances. AFK income is farmed on the stage
	    the party can clear, at reduced rate (see Config/Offline), and never
	    moves the frontier.
]]

local Offline = require(script.Parent.Offline)
local Progression = require(script.Parent.Progression)
local Skills = require(script.Parent.Skills)
local SkillProgress = require(script.Parent.SkillProgress)
local StageRunner = require(script.Parent.StageRunner)
local Pets = require(script.Parent.Pets)
local Power = require(script.Parent.Power)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local Subclasses = require(script.Parent.Subclasses)
local Passives = require(script.Parent.Passives)
local PassiveConfig = require(script.Parent.Config.Passives)
local Talents = require(script.Parent.Talents)
local Bestiary = require(script.Parent.Bestiary)
local ClassMastery = require(script.Parent.ClassMastery)
local Bonds = require(script.Parent.Bonds)
local Tides = require(script.Parent.Tides)
local Stages = require(script.Parent.Stages)
local TableUtil = require(script.Parent.Util.TableUtil)
local FIRST_BOSS_STAGE = require(script.Parent.Config.Stages).BossEvery -- stage 10: no farm hold up to it (see Party.OnlineTick)
local Ultimates = require(script.Parent.Ultimates)
local Classes = require(script.Parent.Config.Classes)
local AbilityConfig = require(script.Parent.Config.Abilities)
local Mercenaries = require(script.Parent.Mercenaries)
local MercConfig = require(script.Parent.Config.Mercenaries)

local Party = {}
Party.AUTO_RETRY_WINS = 12 -- wins on a stage held after a loss before the party tries the frontier again

-- Worn-down frontier (Config/Stages BossWear): health and attack factor for the party's frontier stage `stage`
-- (boss or not, since 2026-12-05). Losses wear it fast at first; from the first loss real time wears it too, so no
-- stage holds a party much past a day (owner 2026-12-05). `now` = os.time(); without it only losses count.
function Party.BossWearMult(party, stage, now)
	local cfg = require(script.Parent.Config.Stages).BossWear
	local wear = party.BossWear
	if not cfg or not wear or wear.Stage ~= stage then
		return 1
	end
	local cut = math.min(cfg.Max, cfg.PerLoss * (wear.Losses or 0))
	local timed = cfg.Time
	if timed and now and wear.Since then
		local hours = (now - wear.Since) / 3600 - timed.AfterHours
		if hours > 0 then
			local time = math.min(timed.Max, timed.PerHour * hours)
			if timed.TailMax and time >= timed.Max then -- past the cap: slower, up to TailMax
				time = math.min(timed.TailMax, timed.Max + (timed.TailPerHour or 0) * (hours - timed.Max / timed.PerHour))
			end
			cut = math.max(cut, time)
		end
	end
	return 1 - cut
end

-- After a fight: a loss on the frontier stage wears it down one step (and starts its clock), clearing it (or moving
-- on) clears the wear. Call before the frontier moves.
function Party.NoteBossResult(party, stage, won, now)
	if stage < (party.Frontier or 1) then
		return
	end
	if won then
		party.BossWear = nil
	elseif party.BossWear and party.BossWear.Stage == stage then
		party.BossWear.Losses = (party.BossWear.Losses or 0) + 1
		party.BossWear.Since = party.BossWear.Since or now
	else
		party.BossWear = { Stage = stage, Losses = 1, Since = now }
	end
end

Party.VERSION = 1
Party.HISTORY_LIMIT = 5
Party.COMPANION_ID = -1001 -- the first starter ghost's id; the others are -1002, -1003 (real user ids are positive; Studio's
-- local test players are -1, -2..., which clashed with the old -1..-3: "Duplicate entity id" and no fights. Old saves
-- are renumbered by SyncCompanions on load)
Party.MAX_MEMBERS = 4
Party.SEATS = 4 -- every fight has this many heroes: members (or their ghosts) plus companions in the empty seats

local function key(userId)
	return tostring(userId)
end

local function isMember(party, userId)
	return table.find(party.Members, userId) ~= nil
end

local function copyList(list)
	return table.clone(list)
end

-- frontierA / frontierB are the two players' own frontiers (default 1). The
-- party STARTS at the weaker one's frontier: the stronger player carries the
-- weaker one up from there, until the pair can't climb any further. The
-- stronger player earns the reduced replay rate on stages they already cleared.
function Party.New(partyId, seasonId, userIdA, userIdB, now, frontierA, frontierB)
	assert(userIdA ~= userIdB, "A party needs two different players")
	local start = math.min(frontierA or 1, frontierB or 1)
	return {
		Version = Party.VERSION,
		PartyId = partyId,
		SeasonId = seasonId,
		Members = { userIdA, userIdB },
		Stage = start,
		Frontier = start,
		Snapshots = {},
		Pending = {},
		LastActiveAt = now,
		CreatedAt = now,
		-- UltimateId is added when the pair picks one (see SetUltimate)
	}
end

-- A party that so far has one member (waiting for a partner). The member can
-- play and progress alone; AddMember turns it into a pair. It starts at `startStage` (the member's own
-- frontier), so leaving a party never sends anyone back to stage 1.
function Party.NewOpen(partyId, seasonId, userId, now, startStage)
	local start = math.max(1, math.floor(startStage or 1))
	return {
		Version = Party.VERSION,
		PartyId = partyId,
		SeasonId = seasonId,
		Members = { userId },
		Stage = start,
		Frontier = start,
		Snapshots = {},
		Pending = {},
		LastActiveAt = now,
		CreatedAt = now,
	}
end

-- room for another player
function Party.IsOpen(party)
	return #party.Members < Party.MAX_MEMBERS
end

-- Completes an open party. The pair starts at the WEAKER member's frontier
-- (the stronger player carries the weaker one up). The first member's frontier
-- comes from their saved snapshot; the newcomer's from their profile.
function Party.AddMember(party, userId, name, profile, now)
	assert(#party.Members < Party.MAX_MEMBERS, "Party is full")
	assert(not isMember(party, userId), "Already a member")
	local frontier = party.Frontier
	if #party.Members == 1 then
		local first = party.Snapshots[key(party.Members[1])]
		frontier = if first then first.Frontier else party.Frontier
	end
	table.insert(party.Members, userId)
	party.Snapshots[key(userId)] = Party.MakeSnapshot(profile, userId, name, nil, now)
	local start = math.min(frontier, profile.Season.HighestStage)
	party.Stage = start
	party.Frontier = start
	party.Pending[key(userId)] = nil
	party.Companion = nil -- (old saves kept one companion here)
	if party.Companions then -- a real player takes a companion's seat
		table.remove(party.Companions)
	end
	party.LastActiveAt = now
end

-- Removes a member and their saved ghost and unclaimed AFK. Returns how many
-- members are left (0 means the party should be deleted). Pay out the leaving
-- member with Claim first.
function Party.RemoveMember(party, userId)
	for index, memberId in ipairs(party.Members) do
		if memberId == userId then
			table.remove(party.Members, index)
			break
		end
	end
	local k = key(userId)
	party.Snapshots[k] = nil
	party.Pending[k] = nil
	if party.MercOwner == k then -- their mercenaries leave with them; the next online member's fill in
		party.MercOwner = nil
		party.Companions = nil
	end
	-- what SwitchCharacter kept for them: left behind, a member who came back was taken for a switched character and
	-- missed the stages the party cleared while they were away
	if party.Chars then
		party.Chars[k] = nil
	end
	if party.CatchFloor then
		party.CatchFloor[k] = nil
		if next(party.CatchFloor) == nil then
			party.CatchFloor = nil
		end
	end
	if party.CharStash then
		for stashKey in pairs(party.CharStash) do
			if stashKey:sub(1, #k + 1) == k .. ":" then
				party.CharStash[stashKey] = nil
			end
		end
		if next(party.CharStash) == nil then
			party.CharStash = nil
		end
	end
	return #party.Members
end

-- the other members (user ids), in party order
function Party.Others(party, userId)
	local out = {}
	for _, memberId in ipairs(party.Members) do
		if memberId ~= userId then
			table.insert(out, memberId)
		end
	end
	return out
end

-- the first other member, or nil (alone in the party, or not a member)
function Party.Partner(party, userId)
	if not isMember(party, userId) then
		return nil
	end
	return Party.Others(party, userId)[1]
end

-- A new season keeps the party's stage, frontier and companions (heroes stay forever since 2026-12-09); only the
-- season's own parts go: bond XP still waiting to be paid. Only forward: a record from a NEWER season (a Studio test
-- season that reached a real store, or a server behind the schedule) is left alone.
function Party.EnsureSeason(party, seasonId, _now)
	if (party.SeasonId or 0) >= seasonId then
		return false
	end
	party.SeasonId = seasonId
	for _, pending in pairs(party.Pending or {}) do
		if type(pending) == "table" then
			pending.Bonds = nil
		end
	end
	Party.RestartGhosts(party)
	return true
end

-- Snapshots ------------------------------------------------------------------

-- Builds a snapshot from a live profile. Keeps the partner-edited ghost loadout
-- (and its history) when it is still valid for the same class.
function Party.MakeSnapshot(profile, userId, name, previous, now)
	local season = profile.Season
	local classId = season.ClassId

	local owned = {}
	local path = season.Subclasses and season.Subclasses[classId] or nil
	for _, abilityId in ipairs(if path then Skills.Pool(classId, path) else Skills.AllSkills(classId)) do -- a path closes some
		if season.OwnedAbilities[abilityId] then
			owned[abilityId] = true
		end
	end

	local ghostLoadout, history = nil, {}
	if previous and previous.ClassId == classId then
		history = previous.History or {}
		if Skills.ValidateLoadout(classId, previous.GhostLoadout, owned, path) and #previous.GhostLoadout == Skills.SLOTS then
			ghostLoadout = copyList(previous.GhostLoadout)
		end
	end
	if ghostLoadout == nil then
		ghostLoadout = copyList(season.Loadouts[classId])
		history = {}
	end

	-- season mechanic Tides: the ghost's attuned skills follow the player's own until a party mate edits them
	local ghostAttune, attuneEdited = nil, nil
	if previous and previous.ClassId == classId and previous.AttuneEdited and previous.GhostAttune then
		ghostAttune, attuneEdited = table.clone(previous.GhostAttune), true
	elseif season.Attune and next(season.Attune) then
		ghostAttune = table.clone(season.Attune)
	end

	local petId, petLevel, petRank = Pets.Active(profile)
	local pet2Id, pet2Level, pet2Rank = Pets.Second(profile)
	return {
		UserId = userId,
		Name = name,
		ClassId = classId,
		IP = Power.Hero(profile).Total, -- shown on the partner's card
		PetId = petId,
		PetLevel = petLevel,
		PetRank = petRank,
		Pet2Id = pet2Id, -- Beastmaster: the second pet fights too (StatCalc ignores it for other paths)
		Pet2Level = pet2Level,
		Pet2Rank = pet2Rank,
		SubclassId = season.Subclasses and season.Subclasses[classId] or nil,
		Gear = TableUtil.DeepCopy((season.Equipment and season.Equipment.Equipped) or {}),
		CollectionMods = (function() -- the pet-collection bonus plus the VIP second pet's stats, so a ghost keeps both
			local mods = table.clone(Pets.Collection(profile).Mods)
			for _, mod in ipairs(Pets.SecondMods(profile)) do
				table.insert(mods, mod)
			end
			for _, mod in ipairs(Talents.Mods(profile)) do -- level-up talents travel with the ghost too
				table.insert(mods, mod)
			end
			for _, mod in ipairs(Bestiary.Mods(profile)) do -- and the permanent bestiary and class mastery bonuses
				table.insert(mods, mod)
			end
			for _, mod in ipairs(ClassMastery.Mods(profile, classId)) do
				table.insert(mods, mod)
			end
			for _, mod in ipairs(require(script.Parent.Weapon).Mods(profile, classId)) do -- account weapon imprints
				table.insert(mods, mod)
			end
			return mods
		end)(),
		Level = season.Level,
		TalentBoosts = SkillProgress.MergeBoosts(Talents.Boosts(profile), SkillProgress.Boosts(season)), -- talent tree skill upgrades + skill stars travel with the ghost too
		Bonds = if season.Bonds then table.clone(season.Bonds) else nil, -- season mechanic Bonds: a ghost keeps its bonds
		Frontier = season.HighestStage,
		SlotLevels = SkillProgress.SlotLevelsFor(season, season.Loadouts[classId], classId),
		SlotBonus = SkillProgress.SlotBonus(season, classId, #(season.Loadouts[classId] or {})),
		SkillLevels = SkillProgress.LevelMap(season),
		PassiveIds = copyList(season.PassiveLoadouts[classId] or {}), -- view only for the partner
		PassiveLevels = copyList(season.PassiveSlotLevels[classId] or {}),
		Owned = owned,
		GhostLoadout = ghostLoadout,
		GhostAttune = ghostAttune, -- { [abilityId] = element } (season mechanic Tides)
		AttuneEdited = attuneEdited,
		History = history,
		SavedAt = now,
		SeasonId = season.SeasonId, -- an older one drops last season's mechanic data (Party.RestartGhosts)
	}
end

-- The levels a snapshot's ghost fights its skills at, by slot (skill levels follow the SKILL, not the slot)
function Party.GhostLevels(snapshot)
	if snapshot.SkillLevels then
		return SkillProgress.WithBonus(SkillProgress.LevelsFor(snapshot.GhostLoadout, snapshot.SkillLevels), snapshot.SlotBonus)
	end
	return copyList(snapshot.SlotLevels or {})
end

-- Ghosts saved in an earlier season move into the party's season: the hero is kept (heroes stay forever since
-- 2026-12-09), like their owner's character at their next login (Shared/SeasonRollover); only last season's mechanic
-- data goes (bonds, Tides attunement). Changes party.Snapshots. The host only saves the snapshots of players it
-- manages, so this also runs on the stored record (PartyCore).
function Party.RestartGhosts(party)
	local seasonId = party.SeasonId or 1
	for _, old in pairs(party.Snapshots) do
		if (old.SeasonId or 1) < seasonId then -- snapshots saved before SeasonId existed are from season 1
			old.SeasonId = seasonId
			old.Bonds = nil
			old.GhostAttune, old.AttuneEdited = nil, nil
		end
	end
end

function Party.RefreshSnapshot(party, userId, name, profile, now)
	assert(isMember(party, userId), "Not a party member")
	party.Snapshots[key(userId)] = Party.MakeSnapshot(profile, userId, name, party.Snapshots[key(userId)], now)
end

-- Starter ghost companion ------------------------------------------------------
-- A party with only one member gets a ghost partner so a new player can fight with
-- a pair (and try the ghost features) before a real partner joins. It is a
-- Cleric (a Warrior for a Cleric player) that keeps pace with its owner: same
-- level and slot levels, and it takes a subclass path when the owner reaches the
-- unlock stage. Its skills can be edited like any ghost's. It earns no rewards, and
-- it disappears the moment a real partner joins.

local COMPANION_NAMES = { Cleric = "Mira", Warrior = "Brom", Mage = "Ilsa", Ranger = "Wren", Rogue = "Vex", Summoner = "Morrow" }
local COMPANION_PATHS = { Cleric = "Priest", Warrior = "Guardian", Mage = "Pyromancer", Ranger = "Sharpshooter", Rogue = "Assassin", Summoner = "SpiritCaller" }
-- companions take the first classes the party does not have yet, in this order: a healer, a tank, then damage
local COMPANION_ORDER = { "Cleric", "Warrior", "Mage", "Ranger", "Rogue", "Summoner" }

local function averageSlotLevel(levels)
	local total, count = 0, 0
	for _, level in ipairs(levels or {}) do
		total += level
		count += 1
	end
	return if count > 0 then math.max(1, math.floor(total / count)) else 1
end

-- Companions learn their path's skills as their owner levels (2026-12-03): one at the path pick, one more every
-- Party.COMPANION_SKILL_EVERY levels. Before this they kept the four class starters for good (the path skill they got was
-- never equipped), so a damage player's companion tank fell first in every lost fight and those paths stalled at
-- stage ~101-110 while Guardian players (their own tank) reached ~175 (BALANCE.md "Companion skill bars").
-- The bar is picked like the sim bot's player: role skills (Heal + Blessing, Taunt + Iron Skin), the best combo
-- (a finisher with its builders), then the newest path skills. A bar a player edited (History) is left alone.
Party.COMPANION_SKILL_EVERY = 10
local COMPANION_KEEP = { Cleric = { "Heal", "Blessing" }, Warrior = { "Taunt", "IronSkin" } }

function Party.CompanionLoadout(classId, subclassId, owned)
	local pool = Skills.Pool(classId, subclassId)
	local has = {}
	for order, id in ipairs(pool) do
		if owned[id] then
			has[id] = order
		end
	end
	local bar = {}
	local function add(id)
		if #bar < Skills.SLOTS and has[id] and not table.find(bar, id) then
			table.insert(bar, id)
		end
	end
	for _, id in ipairs(COMPANION_KEEP[classId] or {}) do
		add(id)
	end
	-- one skill that interrupts boss wind-ups (Config/BossMoves): Interrupts = true or a stun/freeze, newest first
	local interrupter, interrupterOrder = nil, 0
	for id, order in pairs(has) do
		local def = AbilityConfig[id]
		local yes = def and def.Interrupts == true
		for _, e in ipairs(def and def.Effects or {}) do
			if e.Type == "ApplyStatus" and (e.Status == "Stunned" or e.Status == "Frozen") and e.Target ~= "Self" then
				yes = true
			end
		end
		if yes and order > interrupterOrder then
			interrupter, interrupterOrder = id, order
		end
	end
	if interrupter then
		add(interrupter)
	end
	-- newest first (the path's skills come late in the pool)
	local sorted = {}
	for id in pairs(has) do
		table.insert(sorted, id)
	end
	table.sort(sorted, function(a, b)
		return has[a] > has[b]
	end)
	local bestCombo, bestCount = nil, 0
	for _, f in ipairs(sorted) do
		local def = AbilityConfig[f]
		local consume = nil
		for _, e in ipairs(def and def.Effects or {}) do
			if e.Consume then
				consume = e.Consume.Status
			end
		end
		if consume then
			local combo = {}
			for _, b in ipairs(sorted) do
				if b ~= f and not table.find(bar, b) and #combo < Skills.SLOTS - 1 - #bar then
					for _, e in ipairs(AbilityConfig[b] and AbilityConfig[b].Effects or {}) do
						if e.Type == "ApplyStatus" and e.Status == consume then
							table.insert(combo, b)
							break
						end
					end
				end
			end
			if #combo > bestCount then
				table.insert(combo, f)
				bestCombo, bestCount = combo, #combo - 1
			end
		end
	end
	for _, id in ipairs(bestCombo or {}) do
		add(id)
	end
	for _, id in ipairs(sorted) do
		add(id)
	end
	return bar
end

local function learnPathSkills(companion, level)
	if companion.SubclassId == nil then
		return
	end
	local chain = Subclasses.SkillIds(companion.SubclassId)
	local def = Subclasses.Defs[companion.SubclassId]
	local count = 1 + math.max(0, level - def.UnlockLevel) // Party.COMPANION_SKILL_EVERY
	for index = 1, math.min(count, #chain) do
		companion.Owned[chain[index]] = true
	end
	if #(companion.History or {}) == 0 then
		local bar = Party.CompanionLoadout(companion.ClassId, companion.SubclassId, companion.Owned)
		if #bar == Skills.SLOTS then
			companion.GhostLoadout = bar
		end
	end
end

-- Bring the companion's level, slots and path up to its owner's. `merc` (a Mercenaries record of the owner hero): the
-- seat is that mercenary (its own path, skills, ranks, pet and gear quality) instead of a plain companion.
local function followOwner(companion, ownerProfile, merc)
	local season = ownerProfile.Season
	local level = averageSlotLevel(SkillProgress.SlotLevelsFor(season, season.Loadouts[season.ClassId]))
	companion.Level = season.Level
	companion.Frontier = season.HighestStage
	companion.SkillLevels = nil -- the companion fights at its owner's average level
	-- it wears gear like its owner's (same slots, rarities, power and upgrades; a class-themed name is chosen by whoever shows it)
	companion.Gear = TableUtil.DeepCopy((season.Equipment and season.Equipment.Equipped) or {})
	for _, item in pairs(companion.Gear) do
		item.Id = "c" .. tostring(item.Id)
	end
	-- and keeps a pet of the owner's rarity, at the owner's pet level and rank (a different pet when one fits)
	local ownerPet, petLevel, petRank = Pets.Active(ownerProfile)
	companion.PetId, companion.PetLevel, companion.PetRank = nil, nil, nil
	if merc then
		-- a mercenary has its own pet (only it uses it), at the hero's level and the rank it was hired with
		ownerPet = nil
		if merc.PetId and Pets.Defs[merc.PetId] then
			companion.PetId, companion.PetLevel, companion.PetRank = merc.PetId, season.Level, merc.PetRank or 1
		end
		-- (2026-12-15, owner) its second pet comes along only while the hero has a second pet slot (VIP or Beastmaster):
		-- its stats count like a VIP support pet's, and it fights when the merc itself is a Beastmaster
		companion.Pet2Id, companion.Pet2Level, companion.Pet2Rank = nil, nil, nil
		if merc.Pet2Id and Pets.Defs[merc.Pet2Id] and merc.Pet2Id ~= merc.PetId and Pets.HasSecondSlot(ownerProfile) then
			companion.Pet2Id, companion.Pet2Level, companion.Pet2Rank = merc.Pet2Id, season.Level, merc.Pet2Rank or 1
		end
		companion.GearScale = math.clamp(merc.Quality or 1, 0.1, 1) -- its gear: a copy of the hero's at its quality
		companion.MercId, companion.MercRarity, companion.MercStarter = merc.Id, merc.Rarity, merc.Starter
		companion.BondKey = merc.BondKey
		companion.Name = merc.Name
	end
	if ownerPet then
		local rarity = Pets.Defs[ownerPet].Rarity
		local pick = ownerPet
		for id, def in pairs(Pets.Defs) do
			if id ~= ownerPet and def.Rarity == rarity and def.Wish == true and (pick == ownerPet or id < pick) then
				pick = id
			end
		end
		companion.PetId, companion.PetLevel, companion.PetRank = pick, petLevel, petRank
	end
	-- the owner's pet collection and bestiary bonuses, and the owner's talent points spent by the companion's own role
	-- (2026-11-28: companions had no talents, so a Warrior player's talented tank far outlasted every other class's
	-- companion tank and Warriors ran ~45 stages ahead at level 100)
	-- the owner's Paragon points count as an even split here (the owner's own split may not fit a companion's role)
	local mods = {}
	for _, mod in ipairs(Pets.Collection(ownerProfile).Mods) do
		if mod.Source ~= "Paragon" then
			table.insert(mods, mod)
		end
	end
	for _, mod in ipairs(require(script.Parent.Paragon).Mods(season, true)) do
		table.insert(mods, mod)
	end
	-- (2026-12-03) class talent trees: the companion fills its own class and path trees with the owner's points
	local companionPath = companion.SubclassId
	if merc then
		companionPath = Mercenaries.PathAt(merc, season.Level)
	elseif companionPath == nil then
		local pdef = Subclasses.Defs[COMPANION_PATHS[companion.ClassId]]
		companionPath = if pdef and season.Level >= pdef.UnlockLevel then pdef.Id else nil
	end
	local talentProfile = { Season = { Level = season.Level, ClassId = companion.ClassId, Subclasses = { [companion.ClassId] = companionPath } } }
	Talents.AutoSpend(talentProfile)
	for _, mod in ipairs(Talents.Mods(talentProfile)) do
		table.insert(mods, mod)
	end
	companion.TalentBoosts = Talents.Boosts(talentProfile)
	for _, mod in ipairs(Bestiary.Mods(ownerProfile)) do
		table.insert(mods, mod)
	end
	if companion.Pet2Id then -- the second pet's own stat bonuses (like Pets.SecondMods for a hero)
		for _, mod in ipairs(Pets.Mods(companion.Pet2Id, companion.Pet2Level, companion.Pet2Rank)) do
			table.insert(mods, mod)
		end
	end
	companion.CollectionMods = mods
	companion.PartySpirit = nil -- Party Spirit rewards playing with real people: companions add no ranks to it
	for index = 1, Skills.SLOTS do
		companion.SlotLevels[index] = level
	end
	if merc then
		companion.SubclassId = companionPath
		companion.Owned = table.clone(merc.Owned or {})
		if companionPath then
			companion.Owned[Subclasses.Defs[companionPath].Skills[1]] = true
		end
		companion.History = {} -- the bar comes from the merc record (the player edits it on the record)
		learnPathSkills(companion, season.Level)
		for id in pairs(companion.Owned) do -- path skills learned by level stay on the record (so the player can pick them)
			merc.Owned[id] = true
		end
		local bar = merc.Loadout
		if bar and #bar == Skills.SLOTS and Skills.ValidateLoadout(companion.ClassId, bar, companion.Owned, companionPath) then
			companion.GhostLoadout = table.clone(bar)
		end
		-- skill ranks bought for this merc add to each slot's level
		for index = 1, Skills.SLOTS do
			local id = companion.GhostLoadout and companion.GhostLoadout[index]
			local rank = id and merc.Ranks and merc.Ranks[id] or 0
			companion.SlotLevels[index] = Skills.ClampSkillLevel(level + rank) -- (2026-12-16: owner skill levels reach combat level 40)
		end
	else
		local pathId = COMPANION_PATHS[companion.ClassId]
		local def = Subclasses.Defs[pathId]
		if def and season.Level >= def.UnlockLevel and companion.SubclassId == nil then
			companion.SubclassId = pathId
			companion.Owned[def.Skills[1]] = true
		end
		learnPathSkills(companion, season.Level)
	end
	-- passives (2026-11-30, owner: companions a little weaker than a real player but close): as many as the owner can
	-- equip, its path's own first, then its class's combat ones, at the owner's average passive slot level. It had one
	-- passive at level 1, so a real partner pulled ~20-35 stages ahead by level 80 (6 at level 40).
	local frontier = season.HighestStage or 1
	local slots = Passives.SlotsAt(frontier)
	local pick = {}
	for _, id in ipairs(if companion.SubclassId then Subclasses.PassiveIds(companion.SubclassId) else {}) do
		if #pick < slots then
			table.insert(pick, id)
		end
	end
	for _, id in ipairs(Passives.Pool(companion.ClassId, companion.SubclassId)) do
		local pdef = PassiveConfig.Defs[id]
		if #pick < slots and not table.find(pick, id) and pdef and (pdef.Category == "Damage" or pdef.Category == "Defense" or pdef.Category == "Healing") and Passives.IsUnlocked(id, frontier) then
			table.insert(pick, id)
		end
	end
	local ownerLevels = (season.PassiveSlotLevels and season.PassiveSlotLevels[season.ClassId]) or {}
	local sum, count = 0, 0
	for _, value in pairs(ownerLevels) do
		sum += value
		count += 1
	end
	local passiveLevel = if count > 0 then math.floor(sum / count) else 1
	companion.PassiveIds, companion.PassiveLevels = pick, {}
	for index = 1, #pick do
		companion.PassiveLevels[index] = passiveLevel
	end
	companion.IP = Power.Companion(companion, ownerProfile) -- the IP it fights with (it was the blank level-1 hero's)
end

function Party.MakeCompanion(ownerProfile, now, classId, id, merc)
	classId = classId or (if ownerProfile.Season.ClassId == "Cleric" then "Warrior" else "Cleric")
	local fresh = ProfileTemplate.New()
	fresh.Season.ClassId = classId
	ProfileTemplate.GrantClassStarters(fresh.Season, classId) -- its starter skills and loadout (any class)
	local snapshot = Party.MakeSnapshot(fresh, id or Party.COMPANION_ID, (merc and merc.Name) or COMPANION_NAMES[classId] or "Companion", nil, now)
	snapshot.IsCompanion = true
	followOwner(snapshot, ownerProfile, merc)
	return snapshot
end

-- Call on a one-member party whenever its member is online. Creates the companion
-- if it is missing and keeps it level with its owner.
-- Fills the empty seats (Party.SEATS minus the members) with companions that follow `ownerProfile` (an online member),
-- each of a class nobody in the party has yet. Returns the companions list (it is kept on the party as Companions).
-- `classes` optional: the members' classes (default: read from their snapshots, plus the owner's).
function Party.SyncCompanions(party, ownerProfile, now, classes, ownerUserId)
	party.Companion = nil -- old saves kept a single companion here
	local need = math.max(0, Party.SEATS - #party.Members)
	-- (2026-12-14) mercenaries: the free seats belong to ONE member's mercs (party.MercOwner, the last to press "Use my
	-- mercenaries"). Without an owner id (old callers, tests) the given profile's hero is the owner.
	local ownerKey = if ownerUserId ~= nil then key(ownerUserId) else nil
	if party.MercOwner ~= nil and not isMember(party, tonumber(party.MercOwner) or party.MercOwner) then
		party.MercOwner = nil
	end
	if party.MercOwner == nil and ownerKey ~= nil then
		party.MercOwner = ownerKey
	end
	if ownerKey ~= nil and party.MercOwner ~= ownerKey then
		-- another member's mercs hold the seats: keep their snapshots (that member refreshes them while online)
		local kept = {}
		for _, companion in ipairs(party.Companions or {}) do
			if #kept < need then
				table.insert(kept, companion)
			end
		end
		party.Companions = if #kept > 0 then kept else nil
		return kept
	end
	-- the owner hero's roster (starters made from the party's old companions the first time, so edits survive)
	local m = ownerProfile.Season.Mercs
	if m == nil or not m.StartersMade then
		Mercenaries.Ensure(ownerProfile, party.Companions)
	end
	local previous = {}
	for _, companion in ipairs(party.Companions or {}) do
		if companion.MercId then
			previous[companion.MercId] = companion
		end
	end
	local list = {}
	for _, merc in ipairs(Mercenaries.PartyList(ownerProfile)) do
		if #list >= need then
			break
		end
		local old = previous[merc.Id]
		if old and #(old.History or {}) > 0 and old.GhostLoadout and Skills.ValidateLoadout(old.ClassId, old.GhostLoadout, old.Owned, old.SubclassId) then
			merc.Loadout = table.clone(old.GhostLoadout) -- the owner edited the seat's bar (Party.SetGhostLoadout): keep it on the merc
		end
		local snapshot
		if old and old.ClassId == merc.ClassId then
			snapshot = old -- keeps a teammate-free attunement (season mechanic Tides) and its id
		else
			snapshot = Party.MakeCompanion(ownerProfile, now, merc.ClassId, Party.COMPANION_ID - #list, merc)
		end
		table.insert(list, snapshot)
	end
	for index, companion in ipairs(list) do
		companion.UserId = Party.COMPANION_ID - (index - 1)
		local merc = Mercenaries.Get(ownerProfile, companion.MercId)
		followOwner(companion, ownerProfile, merc)
	end
	party.Companions = if #list > 0 then list else nil
	return list
end

-- "Use my mercenaries": this member's mercs take the free seats (at most once per UseCooldown seconds a party).
function Party.UseMercs(party, userId, profile, now)
	if not isMember(party, userId) then
		return false, "NotMember"
	end
	if party.MercOwner == key(userId) then
		return false, "AlreadyYours"
	end
	if party.MercUsedAt and now - party.MercUsedAt < MercConfig.UseCooldown then
		return false, "Cooldown"
	end
	party.MercOwner = key(userId)
	party.MercUsedAt = now
	party.Companions = nil
	Party.SyncCompanions(party, profile, now, nil, userId)
	return true
end

function Party.SyncCompanion(party, ownerProfile, now)
	return Party.SyncCompanions(party, ownerProfile, now)[1]
end

function Party.CompanionById(party, id)
	for _, companion in ipairs(party.Companions or {}) do
		if companion.UserId == id then
			return companion
		end
	end
	return nil
end

-- The fighters list with companions in the empty seats.
local function withCompanion(party, members)
	for _, companion in ipairs(party.Companions or {}) do
		if #members >= Party.SEATS then
			break
		end
		table.insert(members, { Id = key(companion.UserId), Name = companion.Name, Snapshot = companion })
	end
	return members
end

-- Either member may set the ghost loadout of either member (or of the starter companion). Only skills the
-- owner already owns can be used, and it must fill every slot. Nothing is
-- spent or unlocked.
function Party.SetGhostLoadout(party, editorUserId, targetUserId, abilityIds, now)
	local companion = Party.CompanionById(party, targetUserId)
	if not isMember(party, editorUserId) or not (isMember(party, targetUserId) or companion) then
		return false, "NotMember"
	end
	if companion and companion.MercId and party.MercOwner ~= key(editorUserId) then
		return false, "NotYourMerc" -- a mercenary belongs to one hero: only its owner edits it
	end
	local snapshot = companion or party.Snapshots[key(targetUserId)]
	if snapshot == nil then
		return false, "NoSnapshot"
	end
	local ok, reason = Skills.ValidateLoadout(snapshot.ClassId, abilityIds, snapshot.Owned, snapshot.SubclassId) -- the path closes some skills
	if not ok then
		return false, reason
	end
	if #abilityIds ~= Skills.SLOTS then
		return false, "NeedFullLoadout"
	end

	table.insert(snapshot.History, { By = editorUserId, At = now, Previous = copyList(snapshot.GhostLoadout) })
	while #snapshot.History > Party.HISTORY_LIMIT do
		table.remove(snapshot.History, 1)
	end
	snapshot.GhostLoadout = copyList(abilityIds)
	return true
end

-- Season mechanic Tides: either member may attune a skill of any member's ghost (or a companion's) to an element;
-- element nil clears it. Only skills the ghost owns.
function Party.SetGhostAttune(party, editorUserId, targetUserId, abilityId, element)
	local companion = Party.CompanionById(party, targetUserId)
	if not isMember(party, editorUserId) or not (isMember(party, targetUserId) or companion) then
		return false, "NotMember"
	end
	if companion and companion.MercId and party.MercOwner ~= key(editorUserId) then
		return false, "NotYourMerc"
	end
	local snapshot = companion or party.Snapshots[key(targetUserId)]
	if snapshot == nil then
		return false, "NoSnapshot"
	end
	if not (snapshot.Owned and snapshot.Owned[abilityId]) then
		return false, "NotOwned"
	end
	local map = snapshot.GhostAttune or {}
	local ok, reason = Tides.SetAttune(map, abilityId, element)
	if not ok then
		return false, reason
	end
	snapshot.GhostAttune = if next(map) then map else nil
	snapshot.AttuneEdited = true
	return true
end

-- One tap: the owner undoes the latest ghost loadout change.
function Party.RevertGhostLoadout(party, userId)
	local snapshot = party.Snapshots[key(userId)]
	if snapshot == nil then
		return false, "NoSnapshot"
	end
	local last = snapshot.History[#snapshot.History]
	if last == nil then
		return false, "NothingToRevert"
	end
	snapshot.GhostLoadout = copyList(last.Previous)
	table.remove(snapshot.History)
	return true
end

-- Party ultimate ------------------------------------------------------------------

-- The pair's ultimate options depend on both classes (Config/Ultimates). Either
-- member may change which unlocked one the party uses. Returns true or
-- false + reason: "NotMember", "NeedPair", "NoUltimate", "NotForPair", "Locked".
function Party.SetUltimate(party, userId, ultimateId)
	if not isMember(party, userId) then
		return false, "NotMember"
	end
	local classes = {}
	for _, memberId in ipairs(party.Members) do
		local snap = party.Snapshots[key(memberId)]
		if snap then table.insert(classes, snap.ClassId) end
	end
	for _, companion in ipairs(party.Companions or {}) do
		table.insert(classes, companion.ClassId)
	end
	if #classes < 2 then
		return false, "NeedPair"
	end
	local ok, reason = Ultimates.ValidateParty(classes, party.Frontier, ultimateId)
	if not ok then
		return false, reason
	end
	party.UltimateId = ultimateId
	return true
end

-- Stage selection -----------------------------------------------------------------

-- Either member picks any stage the party has already unlocked (1..Frontier) from
-- the world map. Picking an earlier stage means "farm it": the party keeps fighting
-- that stage after each win until someone picks another one. A loss steps back one
-- stage and holds there the same way (see OnTick). Picking the Frontier goes back to normal progression.
-- Returns true or false + reason: "NotMember", "BadStage", "Locked".
function Party.SetStage(party, userId, stage)
	if not isMember(party, userId) then
		return false, "NotMember"
	end
	if type(stage) ~= "number" or stage ~= math.floor(stage) or stage < 1 then
		return false, "BadStage"
	end
	if stage > party.Frontier then
		return false, "Locked"
	end
	party.Stage = stage
	party.Farm = if stage < party.Frontier then true else nil
	party.HoldWins = nil -- a stage picked by hand is farmed until the player moves on
	return true
end

-- Move one stage up from where the party is holding (never past the Frontier).
function Party.Advance(party, userId)
	return Party.SetStage(party, userId, party.Stage + 1)
end

-- Sessions and AFK --------------------------------------------------------------

local function ghostMembers(party)
	local members = {}
	for _, userId in ipairs(party.Members) do
		local snapshot = party.Snapshots[key(userId)]
		assert(snapshot ~= nil, "Missing snapshot for " .. key(userId))
		table.insert(members, { Id = key(userId), Name = snapshot.Name, Snapshot = snapshot })
	end
	return members
end

local function addPending(party, userId, reward, extra)
	local pending = party.Pending[key(userId)]
	if pending == nil then
		pending = { Gold = 0, XP = 0, Shards = 0, Fights = 0, Seconds = 0, Stage = 1 }
		party.Pending[key(userId)] = pending
	end
	pending.Gold += reward.Gold
	pending.XP += reward.XP
	pending.Shards += reward.Shards
	pending.Fights += extra.Fights
	pending.Seconds += extra.Seconds
	pending.Stage = extra.Stage
	if extra.Bonds then -- season mechanic Bonds: bond XP earned while away, paid at Claim
		pending.Bonds = pending.Bonds or {}
		for heroKey, xp in pairs(extra.Bonds) do
			pending.Bonds[heroKey] = (pending.Bonds[heroKey] or 0) + xp
		end
	end
end

-- Call when a member logs in. `partnerOnline` says whether the partner is
-- connected right now (then the party was active, so there is no both-offline
-- gap). Returns the AFK estimate that was queued, or nil.
function Party.OpenSession(party, seasonId, userId, name, profile, partnerOnline, now)
	assert(isMember(party, userId), "Not a party member")
	Party.EnsureSeason(party, seasonId, now)
	Party.RestartGhosts(party)

	local estimate = nil
	local gap = now - party.LastActiveAt
	if not partnerOnline and gap > 0 and #party.Members >= 1 and next(party.Snapshots) ~= nil then
		-- Every member's snapshot must exist to simulate the party; a party whose partner has never logged in cannot
		-- farm AFK yet. A solo player farms too (2026-11-24: it used to need 2 members, so solo players with
		-- companions earned nothing while away): the companions fill the empty seats.
		local complete = true
		for _, memberId in ipairs(party.Members) do
			if party.Snapshots[key(memberId)] == nil then
				complete = false
			end
		end
		if complete then
			if party.Companions == nil and #party.Members < Party.SEATS then
				-- records saved before 2026-11-27 lost their companions (PartyCore did not save them): without
				-- this the away fights would run with empty seats
				Party.SyncCompanions(party, profile, now, nil, userId)
			end
			local ghosts = withCompanion(party, ghostMembers(party))
			estimate = Offline.Estimate(
				ghosts,
				party.Stage,
				gap,
				StageRunner.UltimateFor(ghosts, party.Frontier, party.UltimateId)
			)
			if estimate then
				party.Stage = estimate.Stage -- the party "stays on whatever stage it can clear"
				local bondKeys = nil
				if Bonds.On(seasonId) then
					bondKeys = {}
					for _, ghost in ipairs(ghosts) do
						table.insert(bondKeys, Bonds.KeyOf(ghost))
					end
				end
				for _, memberId in ipairs(party.Members) do
					addPending(party, memberId, estimate.Rewards[key(memberId)], {
						Fights = estimate.Fights,
						Seconds = estimate.EffectiveSeconds,
						Stage = estimate.Stage,
						Bonds = bondKeys and Bonds.OfflineXP(key(memberId), bondKeys, estimate.Fights) or nil,
					})
				end
			end
		end
	end

	party.LastActiveAt = now
	Party.RefreshSnapshot(party, userId, name, profile, now)
	return estimate
end

-- Call when a member logs out (or before their server shuts down): saves their
-- build as the ghost and marks the party inactive from now if the partner is
-- offline too, so the both-offline gap starts at the right moment.
function Party.CloseSession(party, userId, name, profile, now)
	assert(isMember(party, userId), "Not a party member")
	Party.RefreshSnapshot(party, userId, name, profile, now)
	party.LastActiveAt = now
end

-- Characters (Shared/Characters) -----------------------------------------------------------
-- A player plays one character at a time but has one party record. The party's progress belongs to the character that
-- earned it (seen 2026-11-28: a brand-new character was paid the other character's away fights and caught up to the
-- party's stage 60 frontier, level 1 -> ~40). party.Chars[member] = the slot the party holds for them;
-- (slots are named by their stable Key, Shared/Characters, so deleting a character does not mix the others up)
-- party.CharStash["member:key"] = what a parked character left behind (its away pay, and in a solo party the stage,
-- frontier, companions, ultimate and farm flag). party.CatchFloor[member] = in a party with others, the frontier when a
-- character switched in: it is not paid the stages below it (it still earns from the fights it is in).

-- The slot the party holds for this member, before OpenSession refreshes the snapshot. Records saved before Chars
-- existed: the slot whose class matches the member's saved snapshot, else the active one.
function Party.HeldSlot(party, userId, profile)
	local held = party.Chars and party.Chars[key(userId)]
	if held then
		return held
	end
	local snap = party.Snapshots[key(userId)]
	local slots = profile.Permanent and profile.Permanent.Slots or {}
	local active = profile.Permanent and slots[profile.Permanent.ActiveSlot]
	if snap and active and snap.ClassId == active.ClassId then
		return active.Key or profile.Permanent.ActiveSlot
	end
	if snap then
		for index, slot in ipairs(slots) do
			if slot.ClassId == snap.ClassId then
				return slot.Key or index
			end
		end
		-- the saved ghost is a character that no longer exists (deleted): the party's progress is not this one's
		-- (seen 2026-11-28: a new Mage after deleting both old characters was caught up 90 stages)
		return "gone"
	end
	return active and (active.Key or profile.Permanent.ActiveSlot) or nil
end

-- Call after OpenSession and before Claim: `held` from HeldSlot, `slot` = the character now played (its profile).
-- Returns true when the character changed.
function Party.SwitchCharacter(party, userId, held, slot, profile)
	local k = key(userId)
	party.Chars = party.Chars or {}
	party.Chars[k] = slot
	if held == nil or slot == nil or held == slot then
		return false
	end
	party.CharStash = party.CharStash or {}
	local solo = #party.Members == 1
	local parked = { Pending = party.Pending[k] }
	if solo then
		parked.Stage, parked.Frontier, parked.Farm, parked.HoldWins = party.Stage, party.Frontier, party.Farm, party.HoldWins
		parked.UltimateId, parked.Companions = party.UltimateId, party.Companions
	end
	party.CharStash[k .. ":" .. held] = parked
	local back = party.CharStash[k .. ":" .. slot]
	party.CharStash[k .. ":" .. slot] = nil
	if next(party.CharStash) == nil then
		party.CharStash = nil
	end
	party.Pending[k] = back and back.Pending or nil
	local own = profile.Season.HighestStage or 1
	if solo then
		-- the party is this character's: its own frontier, where it last fought, its companions and ultimate
		party.Frontier = own
		party.Stage = math.clamp(back and back.Stage or own, 1, own)
		party.Farm = back and back.Farm or nil
		party.HoldWins = back and back.HoldWins or nil
		party.UltimateId = back and back.UltimateId or nil
		party.Companions = back and back.Companions or nil -- nil: rebuilt for the new class (SyncCompanions)
	else
		party.CatchFloor = party.CatchFloor or {}
		party.CatchFloor[k] = party.Frontier
	end
	return true
end

-- Away loot (Config/Offline Loot): gear and consumables for `fights` away fights on `stage`. Changes the profile.
-- -> { Gear = { item names kept }, Sold = n, SoldGold = gold, Items = { [consumableId] = count } } or nil
function Party.AwayLoot(profile, stage, fights, rand)
	rand = rand or math.random
	local OfflineConfig = require(script.Parent.Config.Offline)
	local GearConfig = require(script.Parent.Config.Gear)
	local Gear = require(script.Parent.Gear)
	local Consumables = require(script.Parent.Consumables)
	local ConsumablesConfig = require(script.Parent.Config.Consumables)
	local cfg = OfflineConfig.Loot
	if not cfg or not stage or (fights or 0) <= 0 then
		return nil
	end
	local season = profile.Season
	local classId = season.ClassId
	local bonuses = Passives.Rewards(classId, season.PassiveLoadouts and season.PassiveLoadouts[classId], season.PassiveSlotLevels and season.PassiveSlotLevels[classId])
	local equipped = (season.Equipment and season.Equipment.Equipped) or {}
	-- gear: how many drops the away fights made (replay chance), each rolled like a live drop that surely happened
	local count = math.min(cfg.MaxGearRolls, math.floor(fights * GearConfig.Drop.ReplayChance + rand()))
	local found = {}
	for _ = 1, count do
		local first = true
		local roll = function()
			if first then
				first = false
				return 0 -- the drop chance already passed
			end
			return rand()
		end
		local drop = Gear.RollDrop(stage, false, bonuses.ItemRarity, roll, Gear.SlotWeights(season.SlotDry))
		if drop then
			local probe = { Slot = drop.Slot, Rarity = drop.Rarity, Power = stage, Roll = drop.Roll }
			local upgrade = Gear.IsUpgrade(equipped, probe)
			Gear.NoteSlotDrop(season, drop.Slot, upgrade)
			table.insert(found, { Drop = drop, Upgrade = upgrade, Value = Gear.ItemPower(probe) })
		end
	end
	table.sort(found, function(a, b)
		if a.Upgrade ~= b.Upgrade then
			return a.Upgrade
		end
		return a.Value > b.Value
	end)
	-- the best upgrade for each item type is always kept, even past the bag size (owner 2026-12-03: a returning
	-- player gets their upgrades); other pieces fill free bag space up to KeepGear, the rest is sold
	local bestOfType = {}
	for _, entry in ipairs(found) do
		if entry.Upgrade and not bestOfType[entry.Drop.Slot] then
			bestOfType[entry.Drop.Slot] = entry
			entry.Drop.Keep = true
		end
	end
	local loot = { Gear = {}, Sold = 0, SoldGold = 0, Items = {} }
	local kept = 0
	for _, entry in ipairs(found) do
		if entry.Drop.Keep or kept < cfg.KeepGear then
			kept += 1
			local item, soldFor = Gear.Grant(profile, stage, entry.Drop)
			if soldFor then -- the bag was full
				loot.Sold += 1
				loot.SoldGold += soldFor
			else
				Gear.WearIfEmpty(profile, item)
				table.insert(loot.Gear, Gear.Name(item, classId))
			end
		else
			local gold = Gear.SellValue({ Rarity = entry.Drop.Rarity, Power = stage })
			season.Currencies.Gold += gold
			loot.Sold += 1
			loot.SoldGold += gold
		end
	end
	-- consumables: the expected number of drops, at most MaxConsumables
	local items = math.min(cfg.MaxConsumables, math.floor(fights * ConsumablesConfig.DropChance + rand()))
	for _ = 1, items do
		local first = true
		local id = Consumables.RollDrop(false, function()
			if first then
				first = false
				return 0
			end
			return rand()
		end)
		if id then
			Consumables.Grant(profile, id, 1)
			loot.Items[id] = (loot.Items[id] or 0) + 1
		end
	end
	if #loot.Gear == 0 and loot.Sold == 0 and next(loot.Items) == nil then
		return nil
	end
	return loot
end

-- Pays the member: first the stages the party cleared while they were away
-- (full frontier rewards, once each, because their own frontier moves up as
-- each is paid), then the queued AFK gains. Run it at login, before ticking.
function Party.Claim(party, userId, profile)
	assert(isMember(party, userId), "Not a party member")
	local season = profile.Season

	local catchUp = { Stages = 0, Gold = 0, XP = 0, Shards = 0, SkillPicks = 0, LevelsGained = 0 }
	-- a character that switched into a party with others is not paid the stages cleared before it came (SwitchCharacter)
	local floor = party.CatchFloor and party.CatchFloor[key(userId)]
	if floor and season.HighestStage >= floor then
		party.CatchFloor[key(userId)] = nil
		if next(party.CatchFloor) == nil then
			party.CatchFloor = nil
		end
		floor = nil
	end
	while floor == nil and season.HighestStage < party.Frontier do
		Bestiary.Record(profile, Bestiary.KillsForStage(season.HighestStage, 1), os.time()) -- one win per caught-up stage
		local summary = Progression.ApplyClear(profile, season.HighestStage)
		catchUp.Stages += 1
		catchUp.Gold += summary.Gold
		catchUp.XP += summary.XP
		catchUp.Shards += summary.Shards
		catchUp.SkillPicks += summary.SkillPicks
		catchUp.LevelsGained += summary.LevelsGained
	end

	local afk = party.Pending[key(userId)]
	party.Pending[key(userId)] = nil
	if afk then
		if (afk.Fights or 0) > 0 and afk.Stage then -- the bestiary counts away wins too
			Bestiary.Record(profile, Bestiary.KillsForStage(afk.Stage, afk.Fights), os.time())
		end
		season.Currencies.Gold += afk.Gold
		season.Currencies.Shards += afk.Shards
		if afk.Bonds and Bonds.On() then
			afk.BondUps = Bonds.AddXP(profile, afk.Bonds)
		end
		afk.LevelsGained = Progression.AddXP(season, afk.XP)
		afk.Level = season.Level
		-- away loot (owner 2026-12-03): gear and consumables from the away fights, paid with the rest
		if (afk.Fights or 0) > 0 and afk.Stage then
			afk.Loot = Party.AwayLoot(profile, afk.Stage, afk.Fights)
		end
	end

	return { CatchUp = catchUp, Afk = afk }
end

-- Running fights ---------------------------------------------------------------

-- online: list of { UserId, Name, Profile } for members who are connected.
-- Returns the fight outcome, or nil + "NoneOnline" if nobody is (the party
-- never advances while both are offline). Call Claim first so each online
-- member's frontier matches the party's.
function Party.OnlineTick(party, online, seed, now)
	if #online == 0 then
		return nil, "NoneOnline"
	end

	local byId = {}
	for _, member in ipairs(online) do
		assert(isMember(party, member.UserId), "Not a party member")
		byId[key(member.UserId)] = member
	end

	local members = {}
	for _, userId in ipairs(party.Members) do
		local live = byId[key(userId)]
		if live then
			table.insert(members, { Id = key(userId), Name = live.Name, Profile = live.Profile })
		else
			local snapshot = party.Snapshots[key(userId)]
			assert(snapshot ~= nil, "Missing ghost snapshot for " .. key(userId))
			table.insert(members, { Id = key(userId), Name = snapshot.Name, Snapshot = snapshot })
		end
	end

	if online[1] then
		-- the mercs' owner refreshes them while online; anyone online can stand in when the seats have no owner yet
		local owner = online[1]
		for _, member in ipairs(online) do
			if key(member.UserId) == party.MercOwner then
				owner = member
			end
		end
		Party.SyncCompanions(party, owner.Profile, now, nil, owner.UserId)
	end
	withCompanion(party, members)

	-- season mechanic Bonds: each hero gets its bond bonus with the others in the fight
	local bondsOn = Bonds.On()
	local bondKeys, bondNames = {}, {}
	if bondsOn then
		for _, member in ipairs(members) do
			local heroKey = Bonds.KeyOf(member)
			member.BondKey = heroKey
			table.insert(bondKeys, heroKey)
			bondNames[heroKey] = member.Name
		end
		for _, member in ipairs(members) do
			local bonds = if member.Profile then member.Profile.Season.Bonds else member.Snapshot and member.Snapshot.Bonds
			local mods = Bonds.Mods(bonds, member.BondKey, bondKeys)
			member.BondMods = if #mods > 0 then mods else nil
		end
	end

	local stage = party.Stage
	-- a frontier stage the party keeps losing on is worn down (Config/Stages BossWear)
	local wear = Party.BossWearMult(party, stage, now)
	-- season mechanic Tides: every zone's monsters carry its element, a rising zone's are tougher too
	local setup = nil
	if Tides.On() then
		setup = { Enemies = Tides.StageEnemies(stage, now, wear) }
	elseif wear < 1 then
		setup = { Enemies = Stages.NewEnemies(stage, wear) }
	end
	local outcome = StageRunner.Run(members, stage, seed, StageRunner.UltimateFor(members, party.Frontier, party.UltimateId), true, setup)
	Party.NoteBossResult(party, stage, outcome.Won, now)
	-- how worn the stage is now (shown after the fight): percent taken off, or nil
	local after = Party.BossWearMult(party, stage, now)
	outcome.BossWear = if after < 1 then math.floor((1 - after) * 100 + 0.5) else nil
	outcome.Tide = if Tides.Rising(stage, now) then true else nil
	if bondsOn and outcome.Won then
		for _, member in ipairs(online) do
			local ups = Bonds.Gain(member.Profile, key(member.UserId), bondKeys, bondNames)
			if #ups > 0 then
				outcome.BondUps = outcome.BondUps or {}
				for _, up in ipairs(ups) do
					up.Name = bondNames[up.Key]
				end
				outcome.BondUps[key(member.UserId)] = ups
			end
		end
	end
	-- the bestiary: every online member counts every kill of the fight (party kills count for everyone)
	local kills = Bestiary.CountKills(outcome.Events, outcome.Roster)
	for _, member in ipairs(online) do
		outcome.Bestiary = outcome.Bestiary or {}
		outcome.Bestiary[key(member.UserId)] = Bestiary.Record(member.Profile, kills, now)
	end
	-- every stage fight counts for "battle" missions, won or lost (guild daily missions, owner 2026-12-01)
	local Quests = require(script.Parent.Quests)
	for _, member in ipairs(online) do
		Quests.Record(member.Profile, "Fight", 1, now)
	end
	if outcome.Won and stage >= party.Frontier then
		party.Frontier = stage + 1
	end
	-- A loss steps back one stage and HOLDS there: the party keeps farming that stage until a
	-- member chooses to advance (map or Advance button), so it never grinds on a stage it cannot beat.
	-- (Before the first boss there is no hold: a brand-new player in the tutorial has not learned the Advance button,
	-- so the party simply tries again after stepping back.)
	if not outcome.Won and stage > FIRST_BOSS_STAGE then
		party.Farm = true
		party.HoldWins = 0 -- a hold after a loss (not a replay picked on the map): it retries on its own later
	end
	-- after AUTO_RETRY_WINS wins on the held stage the party tries the frontier again by itself (owner 2026-11-28
	-- playtest: a party held after one loss farmed stage 12 forever until someone pressed Advance)
	-- It goes straight back to the frontier (2026-12-05): a loss on the held stage steps back again, so a party carried
	-- past its strength by a worn frontier drifted down 15-20 stages and, retrying one stage up, never reached the
	-- worn frontier again (bot: 14 days stuck).
	local retry = false
	if outcome.Won and party.Farm == true and party.HoldWins ~= nil then
		party.HoldWins += 1
		if party.HoldWins >= Party.AUTO_RETRY_WINS then
			party.Farm, party.HoldWins = nil, nil
			retry = true
		end
	end
	local farming = party.Farm == true and outcome.Won and stage < party.Frontier
	party.Stage = if farming then stage elseif retry then math.max(outcome.NextStage, party.Frontier) else outcome.NextStage
	if party.Stage >= party.Frontier then
		party.Farm = nil
	end
	party.LastActiveAt = now
	return outcome
end

return Party
