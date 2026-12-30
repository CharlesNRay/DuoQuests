--[[
	ApiService (ModuleScript)
	Location: ServerScriptService > Server > Services > ApiService

	The doorway between the UI and the game rules. The client sends a request
	by name (Api:InvokeServer(action, ...)); the server checks the arguments,
	runs the same Economy / Party functions the tests cover, and answers
	(ok, data | reason). The client can only ask; it can never change its own
	data.

	Actions
	  GetState                          -> full UI state (see buildState)
	  EquipSkills(ids)                  -> ok | false, reason
	  LevelSlot(slotIndex)
	  Wish(kind, tierId, method, count) the Wishing Tree (kind Pet|Skill; method Ticket|Currency; count 1|10)
	  UnlockSkillWithPick(abilityId)    use a free pick
	  EquipPassives(ids)
	  LevelPassiveSlot(slotIndex)
	  SetUltimate(ultimateId)           the party's ultimate (either member)
	  GetLeaderboard(categoryId)        top rows + your own score, "Points", "Stage", "Level" or "Class_<class>"
	  GetSeasonRewards()                brackets, your live standing, and finished seasons' rewards waiting to be claimed
	  ClaimSeasonRewards(seasonId)      collect a finished season's reward (once)
	  ChooseClass(classId)   the class picker (once); starts auto-combat. Older: CreateCharacter(name, classId, look, useAvatar) / UpdateCharacter(look, useAvatar) / RenameCharacter(name)   the character creator (once; look free; rename costs Sunstones)
	  RedeemCode(text)   -> ok, { Success, Reason?, Lines? }   (wrong tries are limited: 5 a minute, then a short lock)
	  BuyCosmetic(id) / BuyCosmeticBundle(bundleId) / EquipCosmetic(slot, id|nil)   auras, kill effects, name colours, titles (Sunstones)
	  Inspect(userId)                   public card of a party member on this server
	  ChooseSubclass(subclassId)        pick a subclass path (once per season)
	  EquipGear(itemId, wornSlot?) / EquipBestGear() (highest Item Power of every type) / UnequipGear(slot) / SellGear(itemId)   equipment (8 worn slots)
	  UseConsumable(id, petId?) / BuyConsumable(id, count)   the Stash: boosts, pet food, Merchant supplies
	  ClaimDaily()                      today's login reward
	  ClaimQuest(index) / ClaimQuestBonus() / ClaimWeeklyQuest(index) / ClaimWeeklyBonus() / BuyPremium(itemId) / ClaimPass(level|"All")   daily quests and the season pass
	  EquipPet(petId)  the companion that follows you and its bonus
	  BuyPetWithShards(petId) / CondensePetShards(rarity|"All")   pet shards (duplicates past max rank)
	  SetStage(stage)                   pick any unlocked stage from the map (either member)
	  Advance()                         step up one stage after a loss held the party back
	  SetGhostLoadout(ids)              edit the PARTNER's ghost skills
	  Attune(abilityId, element?, targetUserId?) season mechanic Tides: attune a skill (yours, a ghost's or a companion's)
	  RevertMyGhost()                   undo the latest edit to MY ghost
	  CreateCode() / JoinByCode(code) / Leave()

	Push events to clients: see Shared/Remotes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Economy = require(Shared.Economy)
local PetGear = require(Shared.PetGear)
local Passives = require(Shared.Passives)
local Weapon = require(Shared.Weapon) -- the account weapon (2026-12-30)
local Progression = require(Shared.Progression)
local Skills = require(Shared.Skills)
local SkillProgress = require(Shared.SkillProgress)
local SkillUnlocks = require(Shared.SkillUnlocks)
local Party = require(Shared.Party)
local Pets = require(Shared.Pets)
local Power = require(Shared.Power)
local Gear = require(Shared.Gear)
local Consumables = require(Shared.Consumables)
local Gifts = require(Shared.Gifts)
local Runes = require(Shared.Runes)
local RunesConfig = require(Shared.Config.Runes)
local Wishing = require(Shared.Wishing)
local BossService = require(script.Parent.BossService)
local GuildService = require(script.Parent.GuildService)
local Hero = require(Shared.Hero)
local World = require(Shared.World)
local Daily = require(Shared.Daily)
local Quests = require(Shared.Quests)
local Premium = require(Shared.Premium)
local Passes = require(Shared.Passes)
local StageRewards = require(Shared.StageRewards)
local Subclasses = require(Shared.Subclasses)
local Abilities = require(Shared.Config.Abilities)

local DataService = require(script.Parent.DataService)
local PlaytestService = require(script.Parent.PlaytestService)
local PartyService = require(script.Parent.PartyService)
local WorldService = require(script.Parent.WorldService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local Leaderboards = require(Shared.Leaderboards)
local SeasonRewards = require(Shared.SeasonRewards)
local Cosmetics = require(Shared.Cosmetics)
local Codes = require(Shared.Codes)
local Classes = require(Shared.Config.Classes)
local Character = require(Shared.Character)
local Characters = require(Shared.Characters)
local Tutorial = require(Shared.Tutorial)
local Activities = require(Shared.Activities)
local DungeonRun = require(Shared.DungeonRun)
local TableUtil = require(Shared.Util.TableUtil)
local StageRunner = require(Shared.StageRunner)
local Errands = require(Shared.Errands)
local Talents = require(Shared.Talents)
local Paragon = require(Shared.Paragon)
local Bonds = require(Shared.Bonds)
local Tides = require(Shared.Tides)
local Bestiary = require(Shared.Bestiary)
local ClassMastery = require(Shared.ClassMastery)
local Fishing = require(Shared.Fishing)
local TrainingDummy = require(Shared.TrainingDummy)
local TownLeisure = require(Shared.TownLeisure)
local Sparring = require(Shared.Sparring)
local Market = require(Shared.Market)
local WeaponService = require(script.Parent.WeaponService)
local CharacterConfig = require(Shared.Config.Character)
local TextService = game:GetService("TextService")
local CodeList = require(script.Parent.Parent.Data.CodeList) -- server only: clients never see the list
local CosmeticConfig = require(Shared.Config.Cosmetics)
local SeasonRewardConfig = require(Shared.Config.SeasonRewards)
local SeasonClock = require(Shared.SeasonClock)
local SeasonPoints = require(Shared.SeasonPoints)
local SeasonConfig = require(Shared.Config.Seasons)
local SeasonRollover = require(Shared.SeasonRollover)
local SeasonResultsService = require(script.Parent.SeasonResultsService)
local RemoteArgs = require(Shared.Util.RemoteArgs)

local ApiService = {}

local MIN_INTERVAL = 0.1 -- seconds between requests from one player
local lastCall = {} -- [userId] = os.clock()
local readBucket = {} -- [userId] = { Tokens, At }: read-only calls
local READ_BURST, READ_RATE = 20, 10
local refusedSeen = {} -- [action] = true once a refusal was logged
local actionBusy = {} -- [userId] = true while one of that player's actions runs

local function isList(value, maxLength)
	if type(value) ~= "table" or #value > maxLength then
		return false
	end
	for key, item in pairs(value) do
		if type(key) ~= "number" or type(item) ~= "string" then
			return false
		end
	end
	return true
end

local function subclassChoices(profile, classId)
	local list = {}
	for _, def in ipairs(Subclasses.Available(profile, classId)) do
		local names = {}
		for _, skillId in ipairs(def.Skills) do
			table.insert(names, Abilities[skillId].DisplayName)
		end
		table.insert(list, { Id = def.Id, Name = def.DisplayName, Description = def.Description, Summary = Subclasses.Describe(def.Id), SkillNames = names })
	end
	return list
end

-- Shops only work when the player's character is standing at them.
local function nearShop(player, shop)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	return World.NearShop(root.Position.X, root.Position.Z, shop)
end

local function suppliesOf(profile)
	local rows = {}
	for _, id in ipairs(Consumables.Order) do
		local def = Consumables.Defs[id]
		local price = Consumables.Price(def, profile.Season.HighestStage)
		if price then
			table.insert(rows, { Id = id, Name = def.DisplayName, Glyph = def.Glyph, Description = def.Description, Price = price, Kind = def.Kind })
		end
	end
	return rows
end

local function heroSheetOf(profile)
	Characters.Ensure(profile) -- repairs an empty placeholder season (no character picked yet)
	local season = profile.Season
	local classId = season.ClassId
	local petId, petLevel, petRank = Pets.Active(profile)
	return Hero.Sheet({
		ClassId = classId,
		Level = season.Level,
		PassiveIds = season.PassiveLoadouts[classId],
		PassiveLevels = season.PassiveSlotLevels[classId],
		SubclassId = Subclasses.Current(profile, classId),
		Gear = (season.Equipment and season.Equipment.Equipped) or {},
		PetId = petId,
		PetLevel = petLevel,
		PetRank = petRank,
		ExtraMods = (function()
			local mods = table.clone(Pets.Collection(profile).Mods)
			for _, mod in ipairs(Talents.Mods(profile)) do
				table.insert(mods, mod)
			end
			for _, mod in ipairs(Bestiary.Mods(profile)) do
				table.insert(mods, mod)
			end
			for _, mod in ipairs(ClassMastery.Mods(profile, classId)) do
				table.insert(mods, mod)
			end
			for _, mod in ipairs(Weapon.Mods(profile, classId)) do -- account weapon imprints
				table.insert(mods, mod)
			end
			return mods
		end)(),
	})
end

local cosmeticsOf -- defined below
local characterOf -- defined below

-- Who you can gift to (2026-11-22): real players online on this server who share your party or your guild.
local function giftTargets(player, profile)
	local out, seen = {}, {}
	for _, mate in ipairs(PartyService.GetTeammates(player)) do
		local other = (not mate.IsCompanion) and Players:GetPlayerByUserId(mate.UserId)
		if other and DataService.GetProfile(other) then
			seen[other.UserId] = true
			table.insert(out, { UserId = other.UserId, Name = mate.Name, Via = "Party" })
		end
	end
	local myGuild = profile.Permanent.Guild and profile.Permanent.Guild.Id
	if myGuild then
		for _, other in ipairs(Players:GetPlayers()) do
			local theirs = other ~= player and not seen[other.UserId] and DataService.GetProfile(other)
			-- someone on the main menu with no hero (the last one deleted) has no bag: the gift would be lost
			if theirs and theirs.Permanent.Guild and theirs.Permanent.Guild.Id == myGuild and Characters.Active(theirs) > 0 then
				table.insert(out, { UserId = other.UserId, Name = other.DisplayName, Via = "Guild" })
			end
		end
	end
	return out
end

local function buildState(player)
	local profile = DataService.GetProfile(player)
	if not profile then
		return nil
	end
	local season = profile.Season
	local classId = season.ClassId
	SkillProgress.RetireSlotLevels(season) -- (2026-12-16) the old Skill Trainer slot levels: gold back once per character
	Weapon.Sync(profile) -- (2026-12-30) the account weapon: old saves move over, the hero's copy follows its level
	SkillUnlocks.Sync(profile) -- (2026-12-28) skills unlock with progress; old skill wish tickets / picks / copies convert

	local state = {
		Player = {
			UserId = player.UserId,
			Name = Character.DisplayName(profile, player.Name),
			ClassId = classId,
			Level = season.Level,
			XP = season.XP,
			XPNeeded = Progression.XPToNext(season.Level),
			Paragon = season.Paragon and season.Paragon.Level or 0,
			ParagonXP = season.Paragon and season.Paragon.XP or 0,
			ParagonNeed = Progression.ParagonXPToNext(season.Paragon and season.Paragon.Level or 0),
			ParagonOpen = Paragon.OpenLevel(),
			Gold = season.Currencies.Gold,
			Shards = season.Currencies.Shards,
			Wishstones = season.Currencies.Wishstones or 0,
			SkillPicks = season.Currencies.SkillPicks,
			Frontier = season.HighestStage,
			Runes = Runes.List(profile),
			RunePouch = RunesConfig.Pouch.Gold,
			RuneRollCost = Runes.RollCost(profile), -- gold for one rune roll at the Rune Carver (2026-12-01)
			Loadout = table.clone((season.Loadouts or {})[classId] or {}),
			Attune = if Tides.On() and season.Attune then table.clone(season.Attune) else nil, -- season mechanic Tides: attuned skills
			SlotLevels = SkillProgress.SlotLevelsFor(season, season.Loadouts[classId], classId),
			PetGear = PetGear.View(profile, os.time()),
			AutoSell = table.clone(profile.Permanent.AutoSell or {}), -- { Gear = rarity?, PetGear = rarity? }: that rarity and below sells as it drops
			SlotBase = table.clone((season.SlotLevels or {})[classId] or {}),
			SkillInfo = SkillProgress.Info(season),
			SkillTomes = season.Stash and season.Stash.SkillTome or 0,
			Weapon = Weapon.Info(profile), -- the account weapon (Hero > Gear)
			SkillCollection = (function() local c = SkillProgress.Collection(season) return { Levels = c.Levels, Percent = c.Percent } end)(),
			SkillReady = SkillProgress.AnyReady(season),
			SkillLocked = SkillUnlocks.Locked(profile), -- { [id] = stage to beat }
			NextSkill = SkillUnlocks.Next(profile),
			Owned = table.clone(season.OwnedAbilities or {}),
			PassiveIds = table.clone((season.PassiveLoadouts or {})[classId] or {}),
			PassiveLevels = table.clone((season.PassiveSlotLevels or {})[classId] or {}),
			PassiveSlots = Passives.SlotsAt(season.HighestStage),
			Pets = Pets.List(profile),
			IP = Power.Hero(profile),
			Tutorial = Tutorial.Of(profile),
			Activities = Activities.Of(profile, os.time()),
			Market = Market.Of(profile, os.time(), SeasonClock.CurrentId()),
			PetShards = Pets.Shards(profile),
			PetShardInfo = { PetCost = require(Shared.Config.Pets).Shards.PetCost, CondenseCost = require(Shared.Config.Pets).Shards.CondenseCost },
			PetCollection = (function() local c = Pets.Collection(profile) return { Points = c.Points, Percent = c.Percent } end)(),
			PetFoodOverflow = math.floor(profile.Permanent.PetFoodOverflow or 0), -- pet shard bar filled by food fed to capped pets
			GiftTargets = giftTargets(player, profile),
			GiftsLeft = Gifts.Left(profile, os.time()),
			Giftable = Gifts.Giftable,
			Wishing = { Pet = Wishing.Info(profile, "Pet") }, -- (skill wishes retired 2026-12-28)
			ActivePet = (Pets.Active(profile)),
			SecondPet = (Pets.Second(profile)), -- VIP second pet slot (nil when empty or not VIP)
			HasSecondPetSlot = Pets.HasSecondSlot(profile),
			SecondPetFights = Pets.SecondFights(profile), -- Beastmaster: the slot is free and that pet fights
			SubclassId = Subclasses.Current(profile, classId),
			SubclassChoices = subclassChoices(profile, classId),
			SubclassUnlockLevel = (Subclasses.Choices(classId, Subclasses.Current(profile, classId))[1] or {}).UnlockLevel,
			Gear = Gear.List(profile),
			Stash = Consumables.List(profile),
			Buffs = Consumables.Active(profile, os.time()),
			Supplies = suppliesOf(profile),
			Sheet = heroSheetOf(profile),
			Daily = Daily.Status(profile, os.time()),
			Quests = Quests.Daily(profile, os.time()),
			WeeklyQuests = Quests.Weekly(profile, os.time()),
			Pass = Quests.Pass(profile),
			Sunstones = Premium.Sunstones(profile),
			PremiumShop = Premium.List(profile),
			Passes = Passes.List(profile),
			StageClaims = StageRewards.ClaimedList(profile), -- a list of stage numbers
			Perks = Passes.Perks(profile),
			PremiumOffer = Premium.Offer(profile),
			SunstonePacks = Premium.Packs(profile),
			Cosmetics = cosmeticsOf(profile),
			Character = characterOf(profile),
			Errands = Errands.Status(profile, os.time()), -- town errands (docs/TOWN.md phase 2)
			Settings = profile.Permanent.Settings, -- sound sliders (client/Sound), nil = defaults
			CanReadLog = PlaytestService.CanRead(player), -- the Feedback screen shows the playtest log (Studio / the place's creator)
			Talents = Talents.Status(profile), -- level-up points (Shared/Talents)
			ParagonInfo = Paragon.Info(season), -- points past the level cap (Shared/Paragon)
			Bonds = if Bonds.On() then Bonds.List(profile) else nil, -- season mechanic Bonds (nil when this season has another)
			Tide = Tides.Status(os.time()), -- season mechanic Tides: the rising element this week (nil when off)
			Bestiary = Bestiary.Status(profile, os.time()), -- the permanent monster book (Shared/Bestiary)
			Mastery = ClassMastery.Status(profile), -- per-class mastery, kept every season (Shared/ClassMastery)
			Fishing = Fishing.Status(profile, Daily.DayNumber(os.time())), -- the fishing pond (catches left today, fish log)
			DummyBest = profile.Season.DummyBest or 0, -- best party DPS on the training dummy
			Relics = TownLeisure.Relics(profile, os.time()), -- hidden relics found this week (account)
			PetPlayed = TownLeisure.PetPlayed(profile, Daily.DayNumber(os.time())), -- the pet park today
			Sparring = Sparring.Stats(profile), -- duels won and lost in the sparring ring
		},
	}

	local party = PartyService.GetState(player)
	if party then
		party.Teammates = PartyService.GetTeammates(player)
		party.Partner = party.Teammates[1]
		party.Ultimate = PartyService.GetUltimateInfo(player)
		party.MyGhostEdits = PartyService.GetMyGhostHistory(player)
		party.Requests = PartyService.PendingRequests(player) -- join requests waiting for you (host): red dot on Party
		state.Party = party
	end
	state.LastClaim = PartyService.GetLastClaim(player)
	state.SeasonNews = profile.Permanent.SeasonNews -- the "new season" card (SeasonRollover), until SeenSeasonNews
	return state
end

-- The cosmetics screen's data: what is worn, and the list for each slot.
function cosmeticsOf(profile)
	local lists = {}
	for _, slot in ipairs(CosmeticConfig.Slots) do
		lists[slot] = Cosmetics.List(profile, slot)
	end
	return { Equipped = Cosmetics.Equipped(profile), Lists = lists, Slots = CosmeticConfig.Slots, Labels = CosmeticConfig.SlotLabels, Bundles = Cosmetics.Bundles(profile) }
end

-- Everyone's looks are shown from attributes on the player (the client draws the aura, name colour and title from them).
-- Character creator state for the client: what is saved plus every option (the lists are in Config/Character).
function characterOf(profile)
	local c = Character.Get(profile)
	local classes = {}
	for _, classId in ipairs({ "Warrior", "Cleric", "Mage", "Ranger", "Rogue", "Summoner" }) do
		local def = Classes[classId]
		if def then
			local paths = {}
			for _, sub in ipairs(Subclasses.Choices(classId, nil)) do
				table.insert(paths, { Id = sub.Id, Name = sub.DisplayName, Text = sub.Description })
			end
			table.insert(classes, {
				Paths = paths,
				Id = classId, Name = def.DisplayName or classId, Role = def.Role, Blurb = def.Blurb, WeaponName = def.Weapon and def.Weapon.Name, WeaponText = def.Weapon and def.Weapon.Text,
				Playable = Character.Playable(profile, classId),
			})
		end
	end
	return {
		Created = c.Created, Name = c.Name, Look = c.Look, UseAvatar = c.UseAvatar, Renames = c.Renames,
		RenameCost = CharacterConfig.RenameCost, Classes = classes,
		MaxCharacters = Characters.Max(profile), SlotPass = (function() -- the next slot pass this account lacks (Owned once it has them all)
			local PremiumCfg = require(Shared.Config.Premium)
			for _, id in ipairs({ "CharacterSlots", "CharacterSlots2" }) do
				if not Passes.Has(profile, id) then
					local def = PremiumCfg.Passes[id]
					return { Id = id, Owned = false, Robux = def.Robux, Extra = def.Perks.CharacterSlots }
				end
			end
			return { Owned = true }
		end)(), Characters = Characters.List(profile), Active = Characters.Active(profile), InGame = Characters.Entered(profile),
		NameMin = CharacterConfig.Name.Min, NameMax = CharacterConfig.Name.Max,
		Skins = CharacterConfig.Skins, Hairs = CharacterConfig.HairColors, Outfits = CharacterConfig.Outfits,
	}
end

function ApiService.ApplyLook(player, profile)
	local look = Cosmetics.Look(profile)
	player:SetAttribute("CosAura", look.Aura)
	player:SetAttribute("CosKill", look.Kill)
	player:SetAttribute("CosName", look.Name)
	player:SetAttribute("CosTitle", look.Title)
	-- the character creator's look: the fight scene draws heroes from these (the plaza avatar is the player's own)
	local c = Character.Get(profile)
	if c.Created then
		local colors = Character.Colors(profile)
		player:SetAttribute("CharName", Character.DisplayName(profile, player.DisplayName))
		player:SetAttribute("CharAvatar", c.UseAvatar)
		player:SetAttribute("CharSkin", Color3.fromRGB(table.unpack(colors.Skin)))
		player:SetAttribute("CharHair", Color3.fromRGB(table.unpack(colors.Hair)))
		player:SetAttribute("CharOutfit", Color3.fromRGB(table.unpack(colors.Outfit)))
		task.spawn(WeaponService.Give, player, profile.Season.ClassId) -- the class weapon on their Roblox character
	end
end

-- After a build change, the partner's ghost of this player must match.
local function afterBuildChange(player)
	PartyService.RefreshSnapshot(player)
end


local handlers = {}

function handlers.GetWorld()
	return true, WorldService.Snapshot()
end

-- Arena fights of other parties only go to players who can see them (bandwidth: every fight is ~2.5 KB/s, a full
-- server sent ~37 KB/s to each client). A player sees a lot when their character is near it, or while their battle
-- view watches it (the camera is there, the character may not be). The client draws fights within 170 studs of the
-- camera (Arenas WATCH_DISTANCE); the server margin covers the walking camera's zoom.
local ARENA_SEND_DISTANCE = 300
local watchingLot = {} -- [userId] = slot the player's battle view shows (WatchLot), nil = none

function handlers.WatchLot(player, _, slot)
	if slot ~= nil and (type(slot) ~= "number" or slot ~= math.floor(slot) or slot < 1 or slot > World.LOT_LIMIT) then
		return false, "BadArgs"
	end
	watchingLot[player.UserId] = slot
	return true
end

-- The fight each party is playing now, so a client that missed its start (still loading, or the lot was out of range)
-- can join it part-way instead of watching the party walk until the next one.
local currentFights = {} -- [partyId] = { Arena = payload, At = os.clock() }

function handlers.CurrentFight(player)
	local partyId = PartyService.PartyIdOf(player)
	local cur = partyId and currentFights[partyId]
	if not cur then
		return true, nil
	end
	local elapsed = os.clock() - cur.At
	if elapsed >= (cur.Arena.Duration or 0) - 1 then
		return true, nil
	end
	return true, { Arena = cur.Arena, Elapsed = elapsed }
end

local function seesLot(player, slot)
	if slot == nil then
		return false
	end
	if watchingLot[player.UserId] == slot then
		return true
	end
	local character = player.Character
	local root = character and character.PrimaryPart
	if root == nil then
		return true -- no body yet (loading, main menu): keep the old behaviour rather than miss a fight
	end
	local x, _, z = World.ArenaOrigin(slot)
	local pos = root.Position
	return (Vector2.new(pos.X - x, pos.Z - z)).Magnitude <= ARENA_SEND_DISTANCE
end

function handlers.Inspect(_, _, userId)
	if type(userId) ~= "number" then
		return false, "BadArgs"
	end
	local info = PartyService.GetInspect(userId)
	if not info then
		return false, "NotHere"
	end
	return true, info
end

function handlers.GetLeaderboard(player, _, categoryId)
	if type(categoryId) ~= "string" or not Leaderboards.IsCategory(categoryId) then
		return false, "BadArgs"
	end
	return true, LeaderboardService.Get(categoryId, player.UserId)
end

function handlers.GetState(player)
	return true, buildState(player)
end

function handlers.EquipSkills(player, profile, ids)
	if not isList(ids, Skills.SLOTS) then
		return false, "BadArgs"
	end
	local ok, reason = Economy.Equip(profile, profile.Season.ClassId, ids)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

-- Skills grow by hand (2026-12-16): gold buys a level, a Skill Tome gives one at once; never past the hero's level.
-- 2026-12-28: spare copies buy STARS ("Star"; "Copy" and nil are the old names for it). how = "Gold" | "Tome" | "Star".
-- "Gold" takes n (1..10, or "Max" = as many as the gold and the hero's level allow).
function handlers.LevelUpSkill(player, profile, abilityId, how, n)
	if type(abilityId) ~= "string" or (how ~= nil and how ~= "Gold" and how ~= "Copy" and how ~= "Tome" and how ~= "Star") then
		return false, "BadArgs"
	end
	local ok, reason
	if how == "Gold" then
		local times = if n == "Max" then 200 elseif type(n) == "number" and n == math.floor(n) then math.clamp(n, 1, 10) else 1
		local done = 0
		for _ = 1, times do
			local step, why = SkillProgress.LevelUpGold(profile, abilityId)
			if not step then
				reason = why
				break
			end
			done += 1
		end
		ok = done > 0
		if ok then
			reason = done
		end
	elseif how == "Tome" then
		ok, reason = SkillProgress.UseTome(profile, abilityId)
	else
		ok, reason = SkillProgress.StarUp(profile, abilityId)
	end
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

-- the account weapon (2026-12-30): spend Weapon Ore, n levels (1..1000) or "Max"
function handlers.WeaponLevelUp(player, profile, n)
	local ok, levels, ore = Weapon.LevelUp(profile, n)
	if ok then
		afterBuildChange(player)
		return true, { Levels = levels, Ore = ore, Level = Weapon.Level(profile) }
	end
	return false, levels
end

function handlers.RankUpSkill(player, profile, abilityId)
	if type(abilityId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = SkillProgress.RankUp(profile, abilityId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.ConsumeSkillCopies(player, profile, abilityId, rarity)
	if type(abilityId) ~= "string" or (rarity ~= nil and type(rarity) ~= "string") then
		return false, "BadArgs"
	end
	local ok, reason = SkillProgress.Consume(profile, abilityId, rarity or "All")
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.UpgradeSkill(player, profile, abilityId)
	if type(abilityId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = SkillProgress.Upgrade(profile, abilityId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

-- Pets: spend banked duplicate copies on a rank.
function handlers.RankUpPet(player, profile, petId)
	if type(petId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = Pets.RankUp(profile, petId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

-- Wishing Tree: pet and skill wishes (the only way to get most pets; skills are unlocked by wishing or free picks).
function handlers.Wish(player, profile, kind, tierId, method, count)
	if type(kind) ~= "string" or type(tierId) ~= "string" or type(method) ~= "string" or type(count) ~= "number" then
		return false, "BadArgs"
	end
	if not nearShop(player, "Tree") then
		return false, "TooFar"
	end
	local ok, data = Wishing.Wish(profile, kind, tierId, method, count)
	if ok then
		Quests.Record(profile, "Wish", #data.Results)
		afterBuildChange(player)
	end
	return ok, data
end

-- Guilds (shared across servers, see GuildService)
local playBossFight -- defined below with the boss handlers; the guild raid uses it too
local function guildCall(player, fn, ...)
	local ok, data = fn(...)
	if ok then
		afterBuildChange(player)
	end
	return ok, data
end
function handlers.GuildState(player, profile) return GuildService.State(player, profile) end
function handlers.GuildSearch(player, profile, query) return GuildService.Search(player, profile, query) end
function handlers.GuildCreate(player, profile, name, tag, open) return guildCall(player, GuildService.Create, player, profile, name, tag, open) end
function handlers.GuildJoin(player, profile, id) return guildCall(player, GuildService.Join, player, profile, id) end
function handlers.GuildLeave(player, profile, successorId) return guildCall(player, GuildService.Leave, player, profile, successorId) end
function handlers.GuildInvite(player, profile, userId) return GuildService.Invite(player, profile, userId) end
function handlers.GuildInviteAnswer(player, profile, guildId, accept) return guildCall(player, GuildService.AnswerInvite, player, profile, guildId, accept == true) end
function handlers.GuildNewsSeen(player, profile) return GuildService.NewsSeen(player, profile) end
function handlers.GuildKick(player, profile, userId) return GuildService.Kick(player, profile, userId) end
function handlers.GuildRank(player, profile, userId, rank) return GuildService.SetRank(player, profile, userId, rank) end
function handlers.GuildTransfer(player, profile, userId) return GuildService.Transfer(player, profile, userId) end
function handlers.GuildApprove(player, profile, userId, accept) return GuildService.Approve(player, profile, userId, accept) end
function handlers.GuildInfo(player, profile, fields) return GuildService.SetInfo(player, profile, fields) end
function handlers.GuildChat(player, profile, text) return GuildService.Chat(player, profile, text) end
function handlers.GuildBuy(player, profile, upgradeId) return guildCall(player, GuildService.Buy, player, profile, upgradeId) end
function handlers.GuildClaimMission(player, profile, kind, index) return GuildService.ClaimMission(player, profile, kind, index) end
function handlers.GuildClaimMissionBonus(player, profile, kind) return GuildService.ClaimMissionBonus(player, profile, kind) end
function handlers.GuildRaid(player, profile)
	return GuildService.RaidChallenge(player, profile, PartyService.GetTeamSnapshots(player), function(fight, label, damage)
		playBossFight(player, fight, label, damage, nil, "GuildRaid")
	end)
end
function handlers.GuildRaidClaim(player, profile, which) return GuildService.RaidClaim(player, profile, which) end
function handlers.GuildKillClaim(player, profile, which) return GuildService.KillClaim(player, profile, which) end
function handlers.GuildWish(player, profile, count) return guildCall(player, GuildService.Wish, player, profile, count) end

-- Bosses: the world boss (this server, timed) and the season boss (all servers).
function handlers.BossState(player, profile)
	return true, BossService.GetState(player, profile)
end

-- Only what the client needs to replay a fight as animation.
local REPLAYED = { Damage = true, Heal = true, Cast = true, Death = true, Revive = true, Ultimate = true, End = true, Spawn = true, Telegraph = true, Interrupt = true, TimeEnrage = true, Status = true, StatusEnd = true, Wave = true }
local pushRemote

-- A boss challenge is a real fight in YOUR arena: the party's normal fights pause, you (and anyone near) watch it.
function playBossFight(player, fight, label, damage, extraInfo, kind)
	local partyState = PartyService.GetState(player)
	local slot = partyState and WorldService.SlotOf(partyState.PartyId)
	if not slot then
		return
	end
	local events = {}
	for _, event in ipairs(fight.Events or {}) do
		if REPLAYED[event.Type] then
			table.insert(events, event)
		end
	end
	PartyService.HoldFights(player, fight.Duration + 14)
	local payload = { Slot = slot, PartyId = partyState.PartyId, Stage = partyState.Stage, Won = fight.Won, Duration = fight.Duration, Roster = fight.Roster, Events = events, Label = label, Damage = damage, Extra = extraInfo, Kind = kind } -- Kind picks the music
	-- the fight is played in a private boss arena on the challenger's screen, so nobody else watches it
	pushRemote:FireClient(player, "BossFight", payload)
end

function handlers.BossChallenge(player, profile, which)
	if which ~= "World" and which ~= "Season" then
		return false, "BadArgs"
	end
	local ok, data = BossService.Challenge(player, profile, which, PartyService.GetTeamSnapshots(player))
	if ok then
		local fight = data.Fight
		data.Fight = nil
		if fight then
			playBossFight(player, fight, data.Label, data.Damage, nil, if which == "World" then "WorldBoss" else "SeasonBoss")
		end
		afterBuildChange(player)
	end
	return ok, data
end

function handlers.MarketBuy(player, profile, id)
	if type(id) ~= "string" then
		return false, "BadArgs"
	end
	local ok, lines = Market.Buy(profile, id, os.time(), SeasonClock.CurrentId())
	if ok then
		afterBuildChange(player)
	end
	return ok, lines
end

-- Dungeons and expeditions (see Shared/Activities). A dungeon run plays its last floor in the boss arena.
function handlers.DungeonRun(player, profile, id)
	if type(id) ~= "string" then
		return false, "BadArgs"
	end
	local members = { { Id = tostring(player.UserId), Name = player.Name, Profile = profile } }
	for _, mate in ipairs(PartyService.GetTeamSnapshots(player)) do
		table.insert(members, { Id = mate.Id, Name = mate.Name, Snapshot = mate.Snapshot })
	end
	local ok, result = Activities.RunDungeon(profile, members, id, math.random(1, 1e9), os.time(), true, PartyService.UltimateIdOf(player))
	if ok then
		local fight = result.Fight
		result.Fight = nil
		if fight then
			playBossFight(player, fight, result.Name, 0, { Floors = result.Floors, Cleared = result.Cleared, Lines = result.Lines }, "Dungeon")
		end
		afterBuildChange(player)
	end
	return ok, result
end

-- Party dungeon runs (Shared/DungeonRun, docs/DUNGEON_RUNS.md, 2026-12-28): floors one after another, a card pick between
-- floors (boon or loot) for every player of the party who is on this server. The fights play in the boss arena.
local runs = {} -- [runKey] = { Run, Leader (Player), Players = { Player... }, Ultimate, WaitUntil, ChooseBy, Done }
local runOf = {} -- [userId] = runKey
local RUN_REPLAY_PAD = 6 -- seconds after a floor's replay before its cards count down

local function runKeyOf(player)
	local partyId = PartyService.PartyIdOf(player)
	return if partyId then "p:" .. tostring(partyId) else "u:" .. tostring(player.UserId)
end

local function pushRun(entry, kind, extraFor)
	for _, p in ipairs(entry.Players) do
		if p.Parent and pushRemote then
			local view = DungeonRun.View(entry.Run, tostring(p.UserId))
			if extraFor then
				view.Lines = extraFor[p.UserId]
			end
			pushRemote:FireClient(p, kind, view)
		end
	end
end

local function runMembers(entry)
	local leader = entry.Leader
	local inRun = {}
	for _, p in ipairs(entry.Players) do
		inRun[tostring(p.UserId)] = p
	end
	local members = {}
	local leaderProfile = DataService.GetProfile(leader)
	if leaderProfile then
		table.insert(members, { Id = tostring(leader.UserId), Name = leader.Name, Profile = TableUtil.DeepCopy(leaderProfile), RunKey = tostring(leader.UserId) })
	end
	for _, mate in ipairs(PartyService.GetTeamSnapshots(leader)) do
		local p = inRun[mate.Id]
		local profile = p and p.Parent and DataService.GetProfile(p)
		if profile then
			table.insert(members, { Id = mate.Id, Name = p.Name, Profile = TableUtil.DeepCopy(profile), RunKey = mate.Id })
		else
			table.insert(members, { Id = mate.Id, Name = mate.Name, Snapshot = mate.Snapshot })
		end
	end
	return members
end

local function payRun(entry, player, leaving)
	local profile = DataService.GetProfile(player)
	if not profile then
		return {}
	end
	local lines = DungeonRun.Payout(profile, entry.Run, tostring(player.UserId), os.time(), leaving)
	afterBuildChange(player)
	return lines
end

local function fightRunFloor(entry)
	local run = entry.Run
	local members = runMembers(entry)
	if #members == 0 then
		entry.Done = true
		return
	end
	local frontier = 0
	for _, m in ipairs(members) do
		frontier = math.max(frontier, if m.Profile then m.Profile.Season.HighestStage else 0)
	end
	local dungeon = Activities.Dungeon(run.DungeonId)
	local ultimate = StageRunner.UltimateFor(members, math.max(frontier, dungeon.Stage), entry.Ultimate)
	local outcome = DungeonRun.Fight(run, members, math.random(1, 1e9), true, ultimate)
	local label = ("%s - floor %d / %d"):format(dungeon.Name, run.Floor, run.Floors)
	local fight = { Roster = outcome.Roster, Events = outcome.Events, Duration = outcome.Duration, Won = outcome.Won }
	for _, p in ipairs(entry.Players) do
		if p.Parent then
			playBossFight(p, fight, label, 0, nil, "Dungeon")
		end
	end
	DungeonRun.AfterFloor(run, outcome.Won)
	entry.WaitUntil = os.clock() + (outcome.Duration or 0) + RUN_REPLAY_PAD
	entry.ChooseBy = entry.WaitUntil + DungeonRun.Config.ChoiceSeconds
	if run.State == "Choose" then
		pushRun(entry, "Run")
	else
		-- the run is over: pay now (a player may leave while the replay plays), tell them when the replay is done
		entry.Lines = {}
		for _, p in ipairs(entry.Players) do
			if p.Parent then
				entry.Lines[p.UserId] = payRun(entry, p)
			end
		end
	end
end

local function endRun(key)
	local entry = runs[key]
	if not entry then
		return
	end
	runs[key] = nil
	for _, p in ipairs(entry.Players) do
		if runOf[p.UserId] == key then
			runOf[p.UserId] = nil
		end
	end
end

local function tickRuns()
	local t = os.clock()
	for key, entry in pairs(runs) do
		local run = entry.Run
		if entry.Done then
			endRun(key)
		elseif run.State == "Choose" then
			if t >= entry.WaitUntil and (DungeonRun.AllChosen(run) or t >= entry.ChooseBy) then
				DungeonRun.AutoChoose(run)
				DungeonRun.NextFloor(run)
				local ok, err = pcall(fightRunFloor, entry)
				if not ok then
					warn("[IdlePartyQuest] dungeon run floor failed: " .. tostring(err))
					run.State = "Lost"
					entry.WaitUntil = t
					entry.Lines = {}
					for _, p in ipairs(entry.Players) do
						if p.Parent then
							entry.Lines[p.UserId] = payRun(entry, p)
						end
					end
				end
			end
		elseif run.State == "Lost" or run.State == "Cleared" then
			if t >= entry.WaitUntil then
				pushRun(entry, "RunDone", entry.Lines)
				endRun(key)
			end
		end
	end
end
ApiService._TickRuns = tickRuns

function handlers.RunStart(player, profile, id)
	if type(id) ~= "string" then
		return false, "BadArgs"
	end
	local dungeon = Activities.Dungeon(id)
	if not dungeon then
		return false, "BadArgs"
	end
	if not Activities.Unlocked(profile, dungeon) then
		return false, "Locked"
	end
	local key = runKeyOf(player)
	if runs[key] or runOf[player.UserId] then
		return false, "Busy"
	end
	if Activities.Of(profile, os.time()).Keys <= 0 then
		return false, "NoKeys"
	end
	-- everyone of the party on this server (in a hero, not busy elsewhere) comes along; a mate with no key helps for free
	local players = { player }
	for _, mate in ipairs(PartyService.GetTeammates(player)) do
		local other = (not mate.IsCompanion) and Players:GetPlayerByUserId(mate.UserId)
		local theirs = other and other ~= player and DataService.GetProfile(other)
		if theirs and not runOf[other.UserId] and Characters.Active(theirs) > 0 then
			table.insert(players, other)
		end
	end
	local list = {}
	for _, p in ipairs(players) do
		local prof = DataService.GetProfile(p)
		table.insert(list, { Key = tostring(p.UserId), Paid = prof ~= nil and Activities.SpendKey(prof, os.time()) })
	end
	local run = DungeonRun.New(id, list, math.random(1, 1e9))
	local entry = { Run = run, Leader = player, Players = players, Ultimate = PartyService.UltimateIdOf(player) }
	runs[key] = entry
	for _, p in ipairs(players) do
		runOf[p.UserId] = key
		if p ~= player and pushRemote then
			pushRemote:FireClient(p, "PartyNotice", { Text = ("%s started a run: %s! You are in."):format(player.Name, dungeon.Name) })
		end
	end
	local ok, err = pcall(fightRunFloor, entry)
	if not ok then
		warn("[IdlePartyQuest] dungeon run start failed: " .. tostring(err))
		for _, p in ipairs(players) do -- nothing was fought: every key spent on it comes back
			local rp = run.Players[tostring(p.UserId)]
			local prof = rp and rp.Paid and DataService.GetProfile(p)
			if prof then
				Activities.RefundKey(prof)
			end
		end
		endRun(key)
		return false, "ServerError"
	end
	afterBuildChange(player)
	return true, DungeonRun.View(run, tostring(player.UserId))
end

function handlers.RunChoose(player, _, index)
	local key = runOf[player.UserId]
	local entry = key and runs[key]
	if not entry then
		return false, "NoRun"
	end
	if type(index) ~= "number" then
		return false, "BadArgs"
	end
	local ok, card = DungeonRun.Choose(entry.Run, tostring(player.UserId), math.floor(index))
	if not ok then
		return false, card
	end
	return true, DungeonRun.View(entry.Run, tostring(player.UserId))
end

function handlers.RunState(player)
	local key = runOf[player.UserId]
	local entry = key and runs[key]
	return true, entry and DungeonRun.View(entry.Run, tostring(player.UserId)) or nil
end

-- leaving the server mid-run: paid what was earned so far, the others go on
local function leaveRun(player)
	local key = runOf[player.UserId]
	local entry = key and runs[key]
	runOf[player.UserId] = nil
	if not entry then
		return
	end
	pcall(payRun, entry, player, true)
	for i, p in ipairs(entry.Players) do
		if p == player then
			table.remove(entry.Players, i)
			break
		end
	end
	entry.Run.Players[tostring(player.UserId)] = nil
	if #entry.Players == 0 then
		endRun(key)
	elseif entry.Leader == player then
		entry.Leader = entry.Players[1]
	end
end

function handlers.ExpeditionStart(_, profile, id)
	return Activities.StartExpedition(profile, id, os.time())
end

function handlers.ExpeditionCollect(player, profile)
	local ok, lines = Activities.CollectExpedition(profile, os.time())
	if ok then
		afterBuildChange(player)
	end
	return ok, lines
end

function handlers.BossClaim(player, profile, thresholdId)
	if type(thresholdId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, data = BossService.Claim(player, profile, thresholdId)
	if ok then
		afterBuildChange(player)
	end
	return ok, data
end

function handlers.BossClaimWorld(player, profile, which)
	if which ~= "All" and type(which) ~= "number" then
		return false, "BadArgs"
	end
	local ok, data = BossService.ClaimWorld(player, profile, which)
	if ok then
		afterBuildChange(player)
	end
	return ok, data
end

function handlers.BossHatch(player, profile)
	local ok, petId, result = BossService.Hatch(player, profile)
	if not ok then
		return false, petId
	end
	afterBuildChange(player)
	return true, { Pet = petId, Result = result }
end

function handlers.UnlockSkillWithPick(player, profile, abilityId)
	if type(abilityId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = Economy.UnlockAbilityWithPick(profile, profile.Season.ClassId, abilityId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.EquipPassives(player, profile, ids)
	if not isList(ids, Passives.SLOTS) then
		return false, "BadArgs"
	end
	local ok, reason = Economy.EquipPassives(profile, profile.Season.ClassId, ids)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.LevelPassiveSlot(player, profile, slotIndex)
	if type(slotIndex) ~= "number" then
		return false, "BadArgs"
	end
	local ok, reason = Economy.LevelPassiveSlot(profile, profile.Season.ClassId, slotIndex)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

-- Pet shards: buy a pet (or a copy of one) of a rarity, and condense shards into the next rarity.
function handlers.BuyPetWithShards(player, profile, petId)
	if type(petId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = Pets.BuyWithShards(profile, petId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.CondensePetShards(_, profile, rarity)
	if type(rarity) ~= "string" then
		return false, "BadArgs"
	end
	return Pets.Condense(profile, rarity)
end

function handlers.EquipPet(player, profile, petId)
	if type(petId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = Pets.Equip(profile, petId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.UnequipPet(player, profile, petId)
	if type(petId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = Pets.Unequip(profile, petId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.FavoritePet(_, profile, petId, on)
	if type(petId) ~= "string" or type(on) ~= "boolean" then
		return false, "BadArgs"
	end
	return Pets.SetFavorite(profile, petId, on)
end

-- VIP second pet slot (petId "" empties it); the client no longer uses it (Equip fills slot 2 by itself)
function handlers.EquipSecondPet(player, profile, petId)
	if type(petId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = Pets.EquipSecond(profile, petId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.EquipGear(player, profile, itemId, wornSlot)
	if type(itemId) ~= "string" or (wornSlot ~= nil and type(wornSlot) ~= "string") then
		return false, "BadArgs"
	end
	local ok, reason = Gear.Equip(profile, itemId, wornSlot)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.EquipBestGear(player, profile)
	local ok, changed = Gear.EquipBest(profile)
	if ok and changed > 0 then
		afterBuildChange(player)
	end
	return ok, changed
end

function handlers.UnequipGear(player, profile, slotName)
	if type(slotName) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = Gear.Unequip(profile, slotName)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

-- Selling and upgrading only happen at the Merchant, the Blacksmith and the Skill Trainer in the plaza.
function handlers.SellGear(player, profile, itemId)
	if type(itemId) ~= "string" then
		return false, "BadArgs"
	end
	if not nearShop(player, "Merchant") then
		return false, "TooFar"
	end
	return Gear.Sell(profile, itemId)
end

-- the star on a gear piece: locked items are never sold (anywhere, any time)
function handlers.LockGear(_, profile, itemId, on)
	if type(itemId) ~= "string" then
		return false, "BadArgs"
	end
	return Gear.SetLocked(profile, itemId, on == true)
end

function handlers.SellBulk(player, profile, mode)
	if type(mode) ~= "string" and not isList(mode, 5) then
		return false, "BadArgs"
	end
	if not nearShop(player, "Merchant") then
		return false, "TooFar"
	end
	local ok, count, gold = Gear.SellBulk(profile, mode)
	if ok then
		afterBuildChange(player)
	end
	return ok, if ok then { Count = count, Gold = gold } else count
end

function handlers.UpgradeBag(player, profile)
	if not nearShop(player, "Merchant") then
		return false, "TooFar"
	end
	local ok, data = Gear.UpgradeBag(profile)
	if ok then
		afterBuildChange(player)
	end
	return ok, data
end

-- Pet gear: wearing it works anywhere; buying it only at the Pet Store in the plaza
function handlers.EquipPetGear(player, profile, pieceId)
	local ok, reason = PetGear.Equip(profile, pieceId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.UnequipPetGear(player, profile, slot)
	local ok, reason = PetGear.Unequip(profile, slot)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

-- (2026-12-13) no selling piece by piece: the Pet Store sells every piece of ONE rarity at once (favorites stay)
function handlers.SellPetGearRarity(player, profile, rarity)
	if type(rarity) ~= "string" then
		return false, "BadArgs"
	end
	if not nearShop(player, "PetStore") then
		return false, "TooFar"
	end
	return PetGear.SellRarity(profile, rarity)
end

-- (2026-12-15) auto-sell new drops of a rarity and below. kind "Gear" | "PetGear", rarity "" = off
function handlers.SetAutoSell(_, profile, kind, rarity)
	if (kind ~= "Gear" and kind ~= "PetGear") or type(rarity) ~= "string" then
		return false, "BadArgs"
	end
	local order = if kind == "Gear" then Gear.AutoSellOrder else PetGear.Config.Rarities
	if rarity ~= "" and (table.find(order, rarity) == nil or rarity == "Legendary") then
		return false, "BadRarity"
	end
	profile.Permanent.AutoSell = profile.Permanent.AutoSell or {}
	profile.Permanent.AutoSell[kind] = if rarity == "" then nil else rarity
	return true
end

function handlers.FavoritePetGear(player, profile, pieceId, on)
	if type(pieceId) ~= "string" then
		return false, "BadArgs"
	end
	return PetGear.SetFavorite(profile, pieceId, on == true)
end

function handlers.BuyPetBag(player, profile)
	if not nearShop(player, "PetStore") then
		return false, "TooFar"
	end
	return PetGear.BuyBagUpgrade(profile)
end

function handlers.BuyPetGearCrate(player, profile, crateId)
	if type(crateId) ~= "string" then
		return false, "BadArgs"
	end
	if not nearShop(player, "PetStore") then
		return false, "TooFar"
	end
	return PetGear.BuyCrate(profile, crateId)
end

function handlers.BuyPetEgg(player, profile)
	if not nearShop(player, "PetStore") then
		return false, "TooFar"
	end
	return PetGear.BuyEgg(profile, os.time())
end

-- The Skill Trainer levels a skill SLOT (the level stays with the slot when you swap the skill in it)
function handlers.LevelSlot(player, profile, slotIndex)
	if type(slotIndex) ~= "number" then
		return false, "BadArgs"
	end
	return false, "Retired" -- (2026-12-16) slot levels are gone: skills level with gold themselves (LevelUpSkill "Gold")
end

-- Runes: carve one onto a gear piece (anywhere, from the Bag); buy a random one at the Blacksmith.
function handlers.CarveRune(player, profile, itemId, key, confirm)
	if type(itemId) ~= "string" or type(key) ~= "string" then
		return false, "BadArgs"
	end
	if not nearShop(player, "RuneCarver") then
		return false, "TooFar"
	end
	local ok, data = Runes.Carve(profile, itemId, key, confirm == true)
	if ok then
		afterBuildChange(player)
	end
	return ok, data
end

-- gold rune rolls at the Rune Carver (owner 2026-12-01): roll, then keep the new rune or the old one
function handlers.RuneRoll(player, profile, itemId)
	if type(itemId) ~= "string" then
		return false, "BadArgs"
	end
	if not nearShop(player, "RuneCarver") then
		return false, "TooFar"
	end
	return Runes.RollOnItem(profile, itemId)
end

function handlers.RuneChoose(player, profile, itemId, keepNew)
	if type(itemId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, rune = Runes.ChooseRoll(profile, itemId, keepNew == true)
	if ok then
		afterBuildChange(player)
	end
	return ok, rune
end

-- Mercenaries (docs/MERCENARIES.md): the board and hiring at the Mercenary NPC; the roster is managed anywhere.
-- Every change rebuilds the party seats when they are this player's (PartyService.RefreshMercs).
local Mercenaries = require(Shared.Mercenaries)

local function mercsChanged(player, profile, ok, data)
	if ok then
		PartyService.RefreshMercs(player, profile)
	end
	return ok, data
end

function handlers.MercState(player, profile)
	PartyService.RefreshMercs(player, profile) -- the first look turns the old companions into starter mercs
	return true, Mercenaries.Rows(profile, os.time())
end

function handlers.MercHire(player, profile, index)
	if type(index) ~= "number" or index ~= index or index % 1 ~= 0 then
		return false, "BadArgs"
	end
	if not nearShop(player, "Mercenary") then
		return false, "TooFar"
	end
	PartyService.RefreshMercs(player, profile)
	return mercsChanged(player, profile, Mercenaries.Hire(profile, index, os.time()))
end

function handlers.MercRefresh(player, profile)
	if not nearShop(player, "Mercenary") then
		return false, "TooFar"
	end
	return Mercenaries.Refresh(profile, os.time())
end

function handlers.MercDismiss(player, profile, mercId)
	if type(mercId) ~= "string" then
		return false, "BadArgs"
	end
	return mercsChanged(player, profile, Mercenaries.Dismiss(profile, mercId))
end

function handlers.MercSetParty(player, profile, ids)
	if type(ids) ~= "table" then
		return false, "BadArgs"
	end
	return mercsChanged(player, profile, Mercenaries.SetParty(profile, ids))
end

function handlers.MercLoadout(player, profile, mercId, ids)
	if type(mercId) ~= "string" or type(ids) ~= "table" then
		return false, "BadArgs"
	end
	return mercsChanged(player, profile, Mercenaries.SetLoadout(profile, mercId, ids))
end

function handlers.MercQuality(player, profile, mercId)
	if type(mercId) ~= "string" then
		return false, "BadArgs"
	end
	return mercsChanged(player, profile, Mercenaries.RaiseQuality(profile, mercId))
end

function handlers.MercFeed(player, profile, mercId, itemIds)
	if type(mercId) ~= "string" or type(itemIds) ~= "table" then
		return false, "BadArgs"
	end
	return mercsChanged(player, profile, Mercenaries.Feed(profile, mercId, itemIds))
end

function handlers.MercRank(player, profile, mercId, abilityId)
	if type(mercId) ~= "string" or type(abilityId) ~= "string" then
		return false, "BadArgs"
	end
	return mercsChanged(player, profile, Mercenaries.RankSkill(profile, mercId, abilityId))
end

function handlers.PartyUseMercs(player, profile)
	PartyService.RefreshMercs(player, profile)
	return PartyService.UseMercs(player, profile)
end

function handlers.BuyRunePouch(player, profile)
	if not nearShop(player, "RuneCarver") then
		return false, "TooFar"
	end
	return Runes.BuyPouch(profile)
end

function handlers.UpgradeGear(player, profile, itemId)
	if type(itemId) ~= "string" then
		return false, "BadArgs"
	end
	if not nearShop(player, "Blacksmith") then
		return false, "TooFar"
	end
	local ok, result = Gear.Upgrade(profile, itemId)
	if ok then
		afterBuildChange(player)
	end
	return ok, result
end

-- The Stash: use a boost, feed a pet, buy supplies at the Merchant.
function handlers.UseConsumable(player, profile, id, petId, force)
	if type(id) ~= "string" or (petId ~= nil and type(petId) ~= "string") then
		return false, "BadArgs"
	end
	local ok, result = Consumables.Use(profile, id, os.time(), petId, force == true)
	if ok then
		if petId then
			Quests.Record(profile, "Feed", 1)
		end
		afterBuildChange(player)
	end
	return ok, result
end

function handlers.Gift(player, profile, targetUserId, itemId, count)
	if type(targetUserId) ~= "number" or type(itemId) ~= "string" then
		return false, "BadArgs"
	end
	local allowed = false
	for _, t in ipairs(giftTargets(player, profile)) do
		if t.UserId == targetUserId then allowed = true end
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	local targetProfile = target and DataService.GetProfile(target)
	if not allowed or not targetProfile then
		return false, "NotReachable" -- must be online here and in your party or guild
	end
	local ok, result = Gifts.Give(profile, targetProfile, itemId, count, os.time())
	if ok and pushRemote then
		local def = Consumables.Defs[itemId]
		pushRemote:FireClient(target, "Gift", { From = player.DisplayName, Item = def and def.DisplayName or itemId, Glyph = def and def.Glyph or "🎁", Count = math.floor(count or 0) })
	end
	return ok, result
end

function handlers.BuyConsumable(player, profile, id, count)
	if type(id) ~= "string" or (count ~= nil and type(count) ~= "number") then
		return false, "BadArgs"
	end
	local isPetFood = Consumables.Defs[id] ~= nil and Consumables.Defs[id].Kind == "PetFood"
	-- pet food is sold only at the Pet Store, everything else only at the Merchant
	if not nearShop(player, if isPetFood then "PetStore" else "Merchant") then
		return false, "TooFar"
	end
	return Consumables.Buy(profile, id, count)
end

-- Studio-only cheat panel (HUD 🧪 "Test"): every test shortcut goes through here.
local DEV_ACTIONS = {}
function DEV_ACTIONS.Gold(profile, n)
	profile.Season.Currencies.Gold += 50000000 * n
	return ("+%dM gold"):format(50 * n)
end
function DEV_ACTIONS.Items(profile)
	local c = profile.Season.Currencies
	c.Shards += 6000
	c.Wishstones = (c.Wishstones or 0) + 60
	for _, id in ipairs(Consumables.Order) do
		Consumables.Grant(profile, id, if id == "PetWish" or id == "SkillWish" then 12 else 3)
	end
	for i = 1, 12 do
		local t = Gear.DropTypes[(i - 1) % #Gear.DropTypes + 1]
		Gear.Grant(profile, math.max(5, profile.Season.HighestStage) + i, { Slot = t, Rarity = if i % 5 == 0 then "Epic" elseif i % 2 == 0 then "Rare" else "Common" })
	end
	return "Shards, wishes, boosts and 12 gear"
end
function DEV_ACTIONS.StageGear(profile)
	-- an Epic piece of every type at the current frontier (two rings), then wear the best
	local stage = profile.Season.HighestStage
	for _, t in ipairs(Gear.DropTypes) do
		for _ = 1, if t == "Ring" then 2 else 1 do
			Gear.Grant(profile, stage, { Slot = t, Rarity = "Epic", Roll = 1 })
		end
	end
	local _, changed = Gear.EquipBest(profile)
	return ("Epic stage %d gear, %d pieces worn"):format(stage, changed or 0)
end
function DEV_ACTIONS.Level(profile, n)
	for _ = 1, n do
		Progression.AddXP(profile.Season, Progression.XPToNext(profile.Season.Level))
	end
	return "Level " .. profile.Season.Level
end
function DEV_ACTIONS.Paragon(profile, n)
	-- straight to the Paragon level (90) first, then n Paragon levels' worth of XP
	local season = profile.Season
	while season.Level < Paragon.OpenLevel() do
		Progression.AddXP(season, Progression.XPToNext(season.Level))
	end
	season.Paragon = season.Paragon or { Level = 0, XP = 0 }
	for _ = 1, n do
		Progression.AddXP(season, Progression.ParagonXPToNext(season.Paragon.Level) - season.Paragon.XP)
	end
	return "Ascension " .. season.Paragon.Level
end
function DEV_ACTIONS.Stage(profile, n, player)
	-- clears each stage like a real win (rewards, XP, frontier quests), then moves the party there
	local season = profile.Season
	local target = season.HighestStage + n
	while season.HighestStage < target do
		Progression.ApplyClear(profile, season.HighestStage)
	end
	PartyService.DevSetFrontier(player, season.HighestStage)
	return ("Stage %d, level %d"):format(season.HighestStage, season.Level)
end
function DEV_ACTIONS.Pets(profile)
	local PetConfig = require(Shared.Config.Pets)
	profile.Permanent.Pets = profile.Permanent.Pets or {}
	local acc = Pets.Account(profile)
	for _, petId in ipairs(PetConfig.Order) do
		profile.Permanent.Pets[petId] = true
		acc.PetLevels[petId] = PetConfig.MaxLevel -- shown capped at the hero's level
	end
	return "All pets, max level (capped at your level)"
end
function DEV_ACTIONS.Daily(profile)
	local a = profile.Permanent.Activities
	if type(a) == "table" then
		a.Day = 0 -- refills dungeon keys and daily bonuses on the next read
	end
	Activities.Of(profile, os.time()) -- moves an old account-held expedition onto this character
	if profile.Season.Expedition then
		profile.Season.Expedition.EndsAt = 0
	end
	profile.Season.Gifts = nil
	if profile.Season.Errands then
		profile.Season.Errands.Day = -1 -- town errands come back on the next read
	end
	return "Dungeon keys, daily bonuses, town errands and gift limits reset; expedition ready"
end
function DEV_ACTIONS.WorldBoss()
	local ok, reason = BossService.DevStartWorld()
	return if ok then "World boss is up" else nil, reason
end
function DEV_ACTIONS.Wishes(profile, n)
	-- Wishstones (every wish costs 3-8) plus Skill and Pet Wish tickets
	local c = profile.Season.Currencies
	c.Wishstones = (c.Wishstones or 0) + 500 * n
	Consumables.Grant(profile, "SkillWish", 25 * n)
	Consumables.Grant(profile, "PetWish", 25 * n)
	return ("+%d Wishstones, +%d Skill and Pet Wish tickets"):format(500 * n, 25 * n)
end
function DEV_ACTIONS.Sunstones(profile)
	Premium.AddSunstones(profile, 1000)
	return "+1,000 Sunstones"
end
-- Studio now saves to the live game data, so test purchases stay on the account: this clears them (and the packs'
-- first-time bonuses come back)
function DEV_ACTIONS.ClearSunstones(profile)
	Premium.AddSunstones(profile, 0) -- makes sure the account table exists
	local a = profile.Permanent.Premium
	a.Sunstones = 0
	a.PacksBought = {}
	return "Sunstones reset to 0 (first-time pack bonuses back)"
end
function DEV_ACTIONS.VipPass(profile)
	local owned = profile.Permanent.Passes or {}
	profile.Permanent.Passes = owned
	owned.VIP = if owned.VIP then nil else true
	return if owned.VIP then "VIP pass on" else "VIP pass off"
end
function DEV_ACTIONS.SlotPass(profile)
	local owned = profile.Permanent.Passes or {}
	profile.Permanent.Passes = owned
	-- cycles 2 -> 4 -> 6 -> 2 slots (both slot passes)
	if not owned.CharacterSlots then
		owned.CharacterSlots = true
	elseif not owned.CharacterSlots2 then
		owned.CharacterSlots2 = true
	else
		owned.CharacterSlots, owned.CharacterSlots2 = nil, nil
	end
	return ("Character slot passes: %d slots"):format(2 + (if owned.CharacterSlots then 2 else 0) + (if owned.CharacterSlots2 then 2 else 0))
end
function DEV_ACTIONS.Premium(profile)
	local owned = not Quests.Pass(profile).Premium
	Quests.SetPremium(profile, owned)
	return if owned then "Premium pass on" else "Premium pass off"
end

-- the playtest log (Services/PlaytestService): tester feedback, client errors, and the owner's reader
function handlers.SendFeedback(player, profile, topic, text, where)
	return PlaytestService.Feedback(player, profile, topic, text, where)
end
function handlers.ReportError(player, profile, text, where)
	return PlaytestService.ClientError(player, profile, text, where)
end
function handlers.PlaytestRead(player, _, days)
	if not PlaytestService.CanRead(player) then
		return false, "Forbidden"
	end
	return true, PlaytestService.Read(days)
end

function DEV_ACTIONS.NewSeason(profile, _, player)
	-- ends this season now and starts the next, for this Studio server only (memory: no real DataStore is touched and
	-- no profile is saved until Studio stops); counts your character for the ending season first
	local old = SeasonClock.CurrentId()
	local newId = SeasonClock.StartNext()
	SeasonResultsService.ReportNow(old, profile, player.UserId)
	SeasonResultsService.Results(old) -- freeze it now, while it holds only this score
	SeasonRollover.Apply(profile, newId, os.time())
	-- re-enter the party: it follows the new season (Party.EnsureSeason)
	PartyService.OnPlayerLeaving(player)
	PartyService.OnPlayerReady(player, profile)
	return ("Season %d started (test, not saved). Season %d rewards are on the Season screen."):format(newId, old)
end
function DEV_ACTIONS.FreshAccount(profile)
	-- no pets and the tutorial from step 1, like a new player. Only in the test season: there the profile is never saved,
	-- so the account's real pets come back when Studio stops
	if not SeasonClock.IsTest() then
		return nil, "start the test season first"
	end
	local perm = profile.Permanent
	Pets.Account(profile) -- folds pet levels an old save kept in Season into the account first
	for _, key in ipairs({ "PetLevels", "PetXP", "PetRanks", "PetCopies", "PetShards", "PetFoodOverflow", "PetGear", "ActivePet", "SecondPet", "PetFavorites" }) do
		perm[key] = nil
	end
	perm.Pets = {}
	perm.Tutorial = { Step = 1, Done = false, Rewarded = false }
	return "No pets, tutorial at step 1 (test season, not saved)"
end
function handlers.Dev(player, profile, action, n)
	if not game:GetService("RunService"):IsStudio() then
		return false, "Forbidden"
	end
	local fn = type(action) == "string" and DEV_ACTIONS[action]
	if not fn then
		return false, "BadArgs"
	end
	n = if type(n) == "number" then math.clamp(math.floor(n), 1, 100) else 1
	local text, reason = fn(profile, n, player)
	if text == nil then
		return false, reason
	end
	afterBuildChange(player)
	return true, text
end

-- the guided first session: the client moves through the steps, the server keeps the place and pays once
function handlers.TutorialAdvance(_, profile, step)
	return Tutorial.Advance(profile, step)
end

function handlers.TutorialSkip(_, profile)
	return Tutorial.Skip(profile)
end

function handlers.TutorialFinish(_, profile)
	return Tutorial.Finish(profile)
end

function handlers.TutorialComplete(_, profile, step)
	return Tutorial.Complete(profile, step)
end

function handlers.ClaimDaily(_, profile)
	return Daily.Claim(profile, os.time())
end

-- Daily quests and the season pass
function handlers.ClaimQuest(_, profile, index)
	if type(index) ~= "number" then
		return false, "BadArgs"
	end
	return Quests.ClaimQuest(profile, index, os.time())
end

function handlers.ClaimQuestBonus(_, profile)
	return Quests.ClaimBonus(profile, os.time())
end

function handlers.ClaimWeeklyQuest(_, profile, index)
	if type(index) ~= "number" then
		return false, "BadArgs"
	end
	return Quests.ClaimWeekly(profile, index, os.time())
end

function handlers.ClaimWeeklyBonus(_, profile)
	return Quests.ClaimWeeklyBonus(profile, os.time())
end

function handlers.ClaimPass(_, profile, level, track)
	if level == "All" then
		local claimed = Quests.ClaimAllPass(profile)
		return claimed > 0, if claimed > 0 then claimed else "NothingToClaim"
	end
	if type(level) ~= "number" then
		return false, "BadArgs"
	end
	return Quests.ClaimPass(profile, level, if track == "Premium" then "Premium" else "Free")
end

-- The Premium shop: spend Sunstones on fixed-content items (never wishes or tickets).
function handlers.BuyPremium(player, profile, itemId)
	if type(itemId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, data = Premium.Buy(profile, itemId)
	if ok then
		if itemId == "PremiumPass" then
			-- early access: remember the pass (kept through the launch reset, given back at launch)
			task.spawn(function()
				require(script.Parent.EarlyAccessService).RecordPass(player.UserId)
			end)
		end
		afterBuildChange(player)
	end
	return ok, data
end

-- Game Pass (VIP): opens Roblox's purchase prompt. Ownership is granted by PremiumService when the purchase finishes.
function handlers.BuyPass(player, _, passId)
	if type(passId) ~= "string" then
		return false, "BadArgs"
	end
	local def = require(Shared.Config.Premium).Passes[passId]
	if not def then
		return false, "BadPass"
	end
	if def.GamePassId == 0 then
		return false, "NotAvailable" -- the pass does not exist in the creator dashboard yet
	end
	game:GetService("MarketplaceService"):PromptGamePassPurchase(player, def.GamePassId)
	return true
end

-- The player closed a pop-up offer (the Subclass Pack): from now on it is listed in the shop.
function handlers.DismissPremiumOffer(_, profile, itemId)
	if type(itemId) ~= "string" then
		return false, "BadArgs"
	end
	return Premium.DismissOffer(profile, itemId)
end

-- End-of-season rewards. Live standing is cached for a minute (it reads the shared boards).
local liveCache = nil
local function liveResults()
	if liveCache == nil or os.clock() - liveCache.At > 120 then
		local results = SeasonResultsService.Live()
		if results then
			liveCache = { At = os.clock(), Results = results }
		end
	end
	return liveCache and liveCache.Results or nil
end

local function describe(standing)
	return {
		Ranked = standing.Ranked, Score = standing.Score, Percent = standing.Percent, Rank = standing.Rank,
		ClassRank = standing.ClassRank, ClassId = standing.ClassId,
		Percentile = standing.Percentile and standing.Percentile.Label or nil,
		RankLabel = standing.RankReward and standing.RankReward.Label or nil,
	}
end

function handlers.GetSeasonRewards(player, profile)
	local seasonId = SeasonClock.CurrentId()
	local out = { Brackets = SeasonRewards.Brackets(seasonId), MinScore = SeasonRewardConfig.MinScore, Pending = {} }
	local season = SeasonClock.Def(seasonId)
	out.Season = { Id = seasonId, Name = season and season.Name or "", EndsAt = season and season.EndsAt or 0 }
	local score = SeasonPoints.Get(profile, seasonId)
	local today, cap = SeasonPoints.Today(profile)
	local p = SeasonConfig.Points
	out.Points = { Today = today, DailyCap = cap, Quest = p.Quest, QuestBonus = p.QuestBonus, Frontier = p.Frontier, SeasonBoss = p.SeasonBoss }
	local results = liveResults()
	if results then
		local standing = SeasonRewards.Standing(results, { UserId = player.UserId, Score = score, ClassId = profile.Season.ClassId })
		out.Live = describe(standing)
		out.Live.Projected = SeasonRewards.Reward(standing, seasonId).Sunstones
		out.Live.Players = results.Total
	else
		out.Live = { Ranked = false, Score = score }
	end
	for _, id in ipairs(SeasonClock.Ids()) do
		local def = SeasonClock.Def(id)
		if SeasonResultsService.Ended(id) and not SeasonRewards.Claimed(profile, id) then
			local final = SeasonResultsService.Results(id)
			if final then
				local info = SeasonResultsService.InfoFor(player.UserId, id, final, profile)
				local standing = info and SeasonRewards.Standing(final, info)
				if standing and standing.Ranked then
					local reward = SeasonRewards.Reward(standing, id)
					table.insert(out.Pending, { SeasonId = id, Name = def.Name, Standing = describe(standing), Reward = reward })
				end
			end
		end
	end
	table.sort(out.Pending, function(a, b)
		return a.SeasonId < b.SeasonId
	end)
	return true, out
end

function handlers.SeenSeasonNews(_, profile)
	SeasonRollover.SeenNews(profile)
	return true
end

function handlers.ClaimSeasonRewards(player, profile, seasonId)
	if type(seasonId) ~= "number" or SeasonClock.Def(seasonId) == nil then
		return false, "BadArgs"
	end
	if not SeasonResultsService.Ended(seasonId) then
		return false, "NotOver"
	end
	local final = SeasonResultsService.Results(seasonId)
	if not final then
		return false, "Unavailable"
	end
	local info = SeasonResultsService.InfoFor(player.UserId, seasonId, final, profile)
	if not info then
		return false, "Unavailable"
	end
	local ok, reward = SeasonRewards.Claim(profile, seasonId, final, info)
	if ok then
		ApiService.ApplyLook(player, profile) -- new titles may be worn straight away
	end
	return ok, reward
end

local codeTries = {} -- [userId] = { Wrong = n, Since = t, LockedUntil = t }

-- Roblox's text filter: a name it would hide (#####) is refused. Studio has no filter access, so it passes there; in
-- the live game a failed filter call refuses the name (it let every name through unfiltered, against Roblox's rules)
local function filterOk(player, text)
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		return game:GetService("RunService"):IsStudio()
	end
	return result == text
end

-- Main menu: make a character (just a class choice, up to Characters.Max(profile)). It does not start playing it.
function handlers.MakeCharacter(player, profile, classId)
	if type(classId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, result = Characters.Create(profile, classId)
	if not ok then
		return false, result
	end
	return true, result
end

-- Main menu: play a character. The first time this session it spawns the player's avatar and joins their party;
-- switching later re-joins the party as the other character (only when nobody else is online in it).
-- one character action at a time per player: a switch waits on the party save (OnPlayerLeaving), and a second switch
-- sent during that wait ran the party join twice
local characterBusy = {} -- [userId] = true while PlayCharacter / DeleteCharacter runs
local function withCharacterLock(player, fn, ...)
	if characterBusy[player.UserId] then
		return false, "Busy"
	end
	characterBusy[player.UserId] = true
	local results = table.pack(pcall(fn, ...))
	characterBusy[player.UserId] = nil
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n)
end

local playCharacter
function handlers.PlayCharacter(player, profile, slot)
	return withCharacterLock(player, playCharacter, player, profile, slot)
end
function playCharacter(player, profile, slot)
	if type(slot) ~= "number" then
		return false, "BadArgs"
	end
	local wasIn = Characters.Entered(profile)
	local before = Characters.Active(profile)
	if wasIn and before ~= slot and PartyService.OnlineCount(player) > 1 then
		return false, "LeavePartyFirst"
	end
	local switching = wasIn and before ~= slot
	if type(slot) ~= "number" or (profile.Permanent.Slots or {})[slot] == nil then
		return false, "BadSlot"
	end
	if switching then
		PartyService.OnPlayerLeaving(player) -- saves the ghost of the character being left, before its season is swapped out
	end
	local ok, reason = Characters.Select(profile, slot)
	if not ok then
		return false, reason
	end
	Characters.Enter(profile)
	if not wasIn or switching then
		PartyService.OnPlayerReady(player, profile)
	end
	ApiService.ApplyLook(player, profile)
	if player.Character == nil then
		task.spawn(function()
			pcall(function()
				player:LoadCharacter()
			end)
			ApiService.ApplyLook(player, profile) -- the weapon needs the new avatar
		end)
	end
	afterBuildChange(player)
	return true
end

-- Main menu: delete a character for good (not the one being played). The menu asks the player to confirm first.
function handlers.DeleteCharacter(player, profile, slot)
	if type(slot) ~= "number" then
		return false, "BadArgs"
	end
	return withCharacterLock(player, Characters.Delete, profile, slot)
end

-- Older clients: choosing a class makes a character and plays it.
function handlers.ChooseClass(player, profile, classId)
	local ok, slot = handlers.MakeCharacter(player, profile, classId)
	if not ok then
		return false, slot
	end
	return handlers.PlayCharacter(player, profile, slot)
end

function handlers.CreateCharacter(player, profile, name, classId, look, useAvatar)
	if type(name) ~= "string" or type(classId) ~= "string" or (look ~= nil and type(look) ~= "table") then
		return false, "BadArgs"
	end
	if Character.Get(profile).Created then
		return false, "AlreadyCreated"
	end
	local valid, cleaned = Character.CheckName(name)
	if not valid then
		return false, cleaned
	end
	if not filterOk(player, cleaned) then
		return false, "Blocked"
	end
	local ok, reason = Character.Create(profile, cleaned, classId, look, useAvatar)
	if ok then
		ApiService.ApplyLook(player, profile)
		PartyService.RenamePlayer(player, Character.DisplayName(profile, player.Name))
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.UpdateCharacter(player, profile, look, useAvatar)
	if type(look) ~= "table" then
		return false, "BadArgs"
	end
	local ok, reason = Character.SetLook(profile, look, useAvatar)
	if ok then
		ApiService.ApplyLook(player, profile)
	end
	return ok, reason
end

function handlers.RenameCharacter(player, profile, name)
	if type(name) ~= "string" then
		return false, "BadArgs"
	end
	local valid, cleaned = Character.CheckName(name)
	if not valid then
		return false, cleaned
	end
	if not filterOk(player, cleaned) then
		return false, "Blocked"
	end
	local ok, cost = Character.Rename(profile, cleaned, Premium)
	if ok then
		ApiService.ApplyLook(player, profile)
		PartyService.RenamePlayer(player, Character.DisplayName(profile, player.Name))
	end
	return ok, cost
end

function handlers.RedeemCode(player, profile, text)
	if type(text) ~= "string" then
		return false, "BadArgs"
	end
	local now = os.time()
	local t = codeTries[player.UserId]
	if t == nil or now - t.Since > 60 then
		t = { Wrong = 0, Since = now, LockedUntil = 0 }
		codeTries[player.UserId] = t
	end
	if now < t.LockedUntil then
		return true, { Success = false, Reason = "Slow", Wait = t.LockedUntil - now }
	end
	local ok, result = Codes.Redeem(profile, text, now, CodeList)
	if ok then
		return true, { Success = true, Lines = result.Lines }
	end
	if result == "Invalid" or result == "Empty" then
		t.Wrong += 1
		if t.Wrong >= 5 then
			t.LockedUntil = now + 30
			t.Wrong = 0
		end
	end
	return true, { Success = false, Reason = result }
end

function handlers.BuyCosmetic(player, profile, id)
	if type(id) ~= "string" then
		return false, "BadArgs"
	end
	local ok, data = Cosmetics.Buy(profile, id)
	if ok then
		ApiService.ApplyLook(player, profile)
	end
	return ok, data
end

function handlers.BuyCosmeticBundle(player, profile, bundleId)
	if type(bundleId) ~= "string" then
		return false, "BadArgs"
	end
	return Cosmetics.BuyBundle(profile, bundleId)
end

function handlers.EquipCosmetic(player, profile, slot, id)
	if type(slot) ~= "string" or (id ~= nil and type(id) ~= "string") then
		return false, "BadArgs"
	end
	local ok, reason = Cosmetics.Equip(profile, slot, id)
	if ok then
		ApiService.ApplyLook(player, profile)
	end
	return ok, reason
end

function handlers.ChooseSubclass(player, profile, subclassId)
	if type(subclassId) ~= "string" then
		return false, "BadArgs"
	end
	local ok, reason = Subclasses.Choose(profile, profile.Season.ClassId, subclassId)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.Advance(player, _)
	return PartyService.Advance(player)
end

-- Map rewards: every cleared stage leaves one reward to collect (boss stages always include wishes)
function handlers.ClaimStage(player, profile, stage)
	local ok, data = StageRewards.Claim(profile, stage)
	if ok then
		afterBuildChange(player)
	end
	return ok, data
end

function handlers.ClaimAllStages(player, profile)
	local ok, data = StageRewards.ClaimAll(profile)
	if ok and data.Count > 0 then
		afterBuildChange(player)
	end
	return ok, data
end

function handlers.SetStage(player, _, stage)
	if type(stage) ~= "number" then
		return false, "BadArgs"
	end
	return PartyService.SetStage(player, stage)
end

function handlers.SetUltimate(player, _, ultimateId)
	if type(ultimateId) ~= "string" then
		return false, "BadArgs"
	end
	return PartyService.SetUltimate(player, ultimateId)
end

-- targetUserId: which teammate's ghost (optional: the first teammate)
function handlers.SetGhostLoadout(player, _, ids, targetUserId)
	if not isList(ids, Skills.SLOTS) then
		return false, "BadArgs"
	end
	local target = nil
	for _, mate in ipairs(PartyService.GetTeammates(player)) do
		if target == nil or mate.UserId == targetUserId then
			target = mate
		end
		if mate.UserId == targetUserId then
			break
		end
	end
	if not target then
		return false, "NoPartner"
	end
	return PartyService.SetGhostLoadout(player, target.UserId, ids)
end

-- Season mechanic Tides: attune one skill to an element (element nil clears it). targetUserId: a teammate's ghost or
-- a companion (optional: your own hero). Free, any time, only while the season runs Tides.
function handlers.Attune(player, profile, abilityId, element, targetUserId)
	if not Tides.On() then
		return false, "NotThisSeason"
	end
	if type(abilityId) ~= "string" or (element ~= nil and type(element) ~= "string") then
		return false, "BadArgs"
	end
	if targetUserId == nil or targetUserId == player.UserId then
		local season = profile.Season
		if not season.OwnedAbilities[abilityId] then
			return false, "NotOwned"
		end
		season.Attune = season.Attune or {}
		local ok, reason = Tides.SetAttune(season.Attune, abilityId, element)
		if ok and next(season.Attune) == nil then
			season.Attune = nil
		end
		return ok, reason
	end
	if type(targetUserId) ~= "number" then
		return false, "BadArgs"
	end
	return PartyService.SetGhostAttune(player, targetUserId, abilityId, element)
end

function handlers.RevertMyGhost(player)
	return PartyService.RevertGhostLoadout(player)
end

function handlers.CreateCode(player)
	return PartyService.CreateCode(player)
end

function handlers.JoinByCode(player, _, code)
	if type(code) ~= "string" or #code > 12 then
		return false, "BadArgs"
	end
	return PartyService.JoinByCode(player, code)
end

-- Party screen "Find & invite" tab (owner 2026-11-29): the party board of every server, invites that wait for offline
-- players (friends, guild mates, anyone you saw), joining any party by id (PartyService)
function handlers.PartySocial(player, profile)
	local guild = {}
	local okG, list = pcall(GuildService.MemberList, player, profile)
	if okG and type(list) == "table" then
		guild = list
	end
	return PartyService.Social(player, { Guild = guild })
end

function handlers.PartyListed(player, _, on)
	return PartyService.SetListed(player, on == true)
end

-- board parties are asked to join (owner 2026-11-30): the host accepts or declines in Party > Find & invite
local lastRequest = {} -- [userId] = os.clock()
function handlers.PartyRequestJoin(player, profile, partyId)
	if type(partyId) ~= "string" then
		return false, "BadArgs"
	end
	if os.clock() - (lastRequest[player.UserId] or -math.huge) < 2 then
		return false, "Slow down"
	end
	lastRequest[player.UserId] = os.clock()
	local ok, info = PartyService.RequestJoin(player, partyId, profile)
	if not ok then
		return false, info
	end
	local host = info.HostId and Players:GetPlayerByUserId(info.HostId)
	if host then -- on this server: tell them at once (other servers' hosts hear within a minute)
		pushRemote:FireClient(host, "PartyNotice", { Text = ("👥 %s asks to join your party. Answer in Party > Find & invite."):format(player.DisplayName), Requests = true })
	end
	return true
end

function handlers.PartyRequestCancel(player, _, partyId)
	return PartyService.CancelRequest(player, partyId)
end

function handlers.PartyRequestAnswer(player, profile, fromUserId, accept)
	local ok, request, joinedNow = PartyService.AnswerRequest(player, fromUserId, accept == true, profile)
	if not ok then
		return false, request
	end
	local asker = Players:GetPlayerByUserId(fromUserId)
	if asker then
		pushRemote:FireClient(asker, "PartyNotice", {
			Text = if not accept then ("%s's party said no to your request."):format(player.DisplayName)
				elseif joinedNow then ("✓ %s accepted: you joined their party!"):format(player.DisplayName)
				else ("✓ %s accepted your request. Leave your party to join theirs (Party > Find & invite)."):format(player.DisplayName),
			Refresh = joinedNow,
			Requests = true, -- their "Your requests" list changed: the open Party screen reloads it
		})
	end
	return true, { Joined = joinedNow }
end

local lastInvite = {} -- [userId] = os.clock()
function handlers.PartyInvite(player, profile, targetUserId)
	if type(targetUserId) ~= "number" or targetUserId == player.UserId or targetUserId <= 0 then
		return false, "BadArgs"
	end
	if os.clock() - (lastInvite[player.UserId] or -math.huge) < 2 then
		return false, "Slow down"
	end
	lastInvite[player.UserId] = os.clock()
	local ok, invite = PartyService.Invite(player, targetUserId, profile)
	if not ok then
		return false, invite
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	if target then -- on this server: the invite card shows at once
		pushRemote:FireClient(target, "PartyInvite", { From = player.UserId, Name = player.DisplayName, ClassId = invite.ClassId, Level = invite.Level })
	end
	return true
end

function handlers.PartyInviteAnswer(player, _, fromUserId, accept)
	if type(fromUserId) ~= "number" then
		return false, "BadArgs"
	end
	local ok, result = PartyService.AnswerInvite(player, fromUserId, accept == true)
	local inviter = Players:GetPlayerByUserId(fromUserId)
	if ok and inviter then
		pushRemote:FireClient(inviter, "PartyNotice", {
			Text = if accept then ("%s joined your party!"):format(player.DisplayName) else ("%s said no to your party invite."):format(player.DisplayName),
			Refresh = accept == true,
		})
	end
	return ok, if ok then nil else result
end

-- Town errands: press the prompt at an errand spot (an NPC, the tavern, the hay pile, the cat ...). The player must be there.
function handlers.Errand(player, profile, spotId)
	if type(spotId) ~= "string" or not World.TownSpots[spotId] then
		return false, "BadArgs"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not World.NearSpot(root.Position.X, root.Position.Z, spotId) then
		return false, "TooFar"
	end
	return Errands.Interact(profile, spotId, os.time(), math.random)
end

-- Town activities (docs/TOWN.md phases 3-4): the fishing pond and the training dummy. You must stand at them.
local fishCasts = {} -- [userId] = the cast in the water (server clock)
local dummyUsed = {} -- [userId] = os.clock() of the last dummy test

local function nearSpot(player, spotId)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and World.NearSpot(root.Position.X, root.Position.Z, spotId)
end

function handlers.FishCast(player)
	if not nearSpot(player, "Pond") then
		return false, "TooFar"
	end
	local cast, info = Fishing.Cast(os.clock(), math.random)
	fishCasts[player.UserId] = cast
	return true, info
end

function handlers.FishReel(player, profile, elapsed)
	local cast = fishCasts[player.UserId]
	fishCasts[player.UserId] = nil
	return Fishing.Reel(profile, cast, os.clock(), Daily.DayNumber(os.time()), math.random, if type(elapsed) == "number" then elapsed else nil)
end

function handlers.PetPlay(player, profile)
	if not nearSpot(player, "PetPark") then
		return false, "TooFar"
	end
	local ok, info = TownLeisure.PetPlay(profile, Daily.DayNumber(os.time()))
	if ok then
		afterBuildChange(player)
	end
	return ok, info
end

function handlers.TakeRelic(player, profile, id)
	if type(id) ~= "string" or not World.TownSpots[id] then
		return false, "BadArgs"
	end
	if not nearSpot(player, id) then
		return false, "TooFar"
	end
	return TownLeisure.TakeRelic(profile, id, os.time())
end

-- Sparring ring: duel another hero on this server, or one of your party's companions (Shared/Sparring).
local sparUsed = {}

local function sparOpponents(player)
	local list, seen = {}, {}
	for _, other in ipairs(Players:GetPlayers()) do
		local otherProfile = other ~= player and DataService.GetProfile(other)
		if otherProfile and otherProfile.Season.ClassId then
			seen[tostring(other.UserId)] = true
			table.insert(list, { Key = "p:" .. other.UserId, Name = Character.DisplayName(otherProfile, other.Name), ClassId = otherProfile.Season.ClassId, Level = otherProfile.Season.Level, Kind = "Player" })
		end
	end
	for _, mate in ipairs(PartyService.GetTeamSnapshots(player)) do
		if not seen[mate.Id] and mate.Snapshot then
			table.insert(list, { Key = "c:" .. mate.Id, Name = mate.Name, ClassId = mate.Snapshot.ClassId, Level = mate.Snapshot.Level, Kind = if tonumber(mate.Id) and tonumber(mate.Id) < 0 then "Companion" else "Partner" })
		end
	end
	return list
end

function handlers.SparList(player)
	return true, sparOpponents(player)
end

function handlers.SparFight(player, profile, key)
	if type(key) ~= "string" then
		return false, "BadArgs"
	end
	if not nearSpot(player, "Ring") then
		return false, "TooFar"
	end
	local last = sparUsed[player.UserId]
	if last and os.clock() - last < 5 then
		return false, "Busy"
	end
	local them
	if key:sub(1, 2) == "p:" then
		local other = Players:GetPlayerByUserId(tonumber(key:sub(3)) or 0)
		local otherProfile = other and other ~= player and DataService.GetProfile(other)
		if otherProfile then
			them = { Id = tostring(other.UserId), Name = Character.DisplayName(otherProfile, other.Name), Profile = otherProfile }
		end
	elseif key:sub(1, 2) == "c:" then
		for _, mate in ipairs(PartyService.GetTeamSnapshots(player)) do
			if mate.Id == key:sub(3) then
				them = mate
			end
		end
	end
	if not them then
		return false, "NoOpponent"
	end
	sparUsed[player.UserId] = os.clock()
	local me = { Id = tostring(player.UserId), Name = Character.DisplayName(profile, player.Name), Profile = profile }
	local duel = Sparring.Duel(me, them, math.random(1, 1000000))
	-- only what the client needs to replay the first bout as animation
	local events = {}
	for _, event in ipairs(duel.Fight.Events or {}) do
		if REPLAYED[event.Type] then
			table.insert(events, event)
		end
	end
	duel.Fight.Events = events
	duel.Lines = Sparring.Record(profile, duel.Won, Daily.DayNumber(os.time()))
	duel.Opponent = them.Name
	duel.Stats = Sparring.Stats(profile)
	return true, duel
end

function handlers.TrainDummy(player, profile)
	if not nearSpot(player, "Dummy") then
		return false, "TooFar"
	end
	local last = dummyUsed[player.UserId]
	if last and os.clock() - last < 8 then
		return false, "Busy"
	end
	dummyUsed[player.UserId] = os.clock()
	local members = { { Id = tostring(player.UserId), Name = Character.DisplayName(profile, player.Name), Profile = profile } }
	for _, mate in ipairs(PartyService.GetTeamSnapshots(player)) do
		table.insert(members, mate)
	end
	local result = TrainingDummy.Run(members, profile.Season.HighestStage or 1, math.random(1, 1000000), PartyService.UltimateIdOf(player))
	result.Best = TrainingDummy.Record(profile, result.Total)
	return true, result
end

-- Talents: class talent trees (Shared/Talents, Config/TalentTrees). Spending changes the hero's stats and skills, so
-- the party's fights pick it up. option (1 or 2) picks or swaps a choice node.
function handlers.SpendTalent(player, profile, id, option)
	if type(id) ~= "string" or #id > 60 then
		return false, "BadArgs"
	end
	local ok, err, why = Talents.Spend(profile, id, if option == 1 or option == 2 then option else nil)
	if ok then
		afterBuildChange(player)
	end
	return ok, why or err
end

-- one rank back (only when the rest of the tree stays legal)
function handlers.RemoveTalent(player, profile, id)
	if type(id) ~= "string" or #id > 60 then
		return false, "BadArgs"
	end
	local ok, err = Talents.Remove(profile, id)
	if ok then
		afterBuildChange(player)
	end
	return ok, err
end

function handlers.ResetTalents(player, profile)
	Talents.Reset(profile)
	afterBuildChange(player)
	return true
end

-- Paragon points (Shared/Paragon): spend count points on a stat, auto-split, or take them all back (free)
function handlers.SpendParagon(player, profile, statId, count)
	local ok, result = Paragon.Spend(profile.Season, statId, count)
	if ok then
		afterBuildChange(player)
	end
	return ok, result
end

function handlers.AutoParagon(player, profile)
	local n = Paragon.AutoSpend(profile.Season) -- also picks open milestones
	afterBuildChange(player)
	return true, n
end

-- Ascension milestone perk (Shared/Paragon MILESTONES): pick or swap one of three, free
function handlers.PickParagon(player, profile, tier, option)
	local ok, reason = Paragon.Pick(profile.Season, tier, option)
	if ok then
		afterBuildChange(player)
	end
	return ok, reason
end

function handlers.ResetParagon(player, profile)
	local n = Paragon.Reset(profile.Season)
	if n > 0 then
		afterBuildChange(player)
	end
	return true, n
end

function handlers.AutoTalents(player, profile)
	local n = Talents.AutoSpend(profile)
	if n > 0 then
		afterBuildChange(player)
	end
	return true, n
end

-- Sound settings: { Master, Music, Effects, Interface, SavedMaster } each 0..1, kept with the account.
function handlers.SaveSettings(_, profile, values)
	if type(values) ~= "table" then
		return false, "BadArgs"
	end
	local clean = {}
	for _, key in ipairs({ "Master", "Music", "Effects", "Interface", "SavedMaster" }) do
		local v = tonumber(values[key])
		if v then
			clean[key] = math.clamp(math.floor(v * 100 + 0.5) / 100, 0, 1)
		end
	end
	local hud = tonumber(values.HudScale)
	if hud and hud == hud then
		clean.HudScale = math.clamp(math.floor(hud * 10 + 0.5) / 10, 0.7, 1.3) -- the HUD size slider
	end
	clean.HideBattleCard = if values.HideBattleCard == true then true else nil -- Settings > Battle card
	clean.HideErrands = if values.HideErrands == true then true else nil -- Settings > Town tasks (tracker + ! markers)
	clean.HideAllyNumbers = if values.HideAllyNumbers == true then true else nil -- Settings > Battle numbers
	clean.HidePetNumbers = if values.HidePetNumbers == true then true else nil
	profile.Permanent.Settings = clean
	return true
end

function handlers.ErrandAbandon(_, profile)
	return Errands.Abandon(profile, os.time())
end

function handlers.Leave(player)
	return PartyService.Leave(player)
end

local PROFILE_FREE = { GetState = true, GetWorld = true, Inspect = true, GetLeaderboard = true, CreateCode = true, JoinByCode = true, Leave = true, PartySocial = true, PartyListed = true, PartyRequestCancel = true, PartyInviteAnswer = true, RevertMyGhost = true }

-- Tells a client its Sunstones changed (a Robux purchase just went through) so it refreshes its screen.
function ApiService.PushState(player)
	if pushRemote then
		pushRemote:FireClient(player, "Purchase", {})
	end
end

function ApiService.Init()
	local folder = Instance.new("Folder")
	folder.Name = Remotes.FolderName
	folder.Parent = ReplicatedStorage

	local api = Instance.new("RemoteFunction")
	api.Name = Remotes.Api
	api.Parent = folder

	local push = Instance.new("RemoteEvent")
	push.Name = Remotes.Push
	push.Parent = folder

	WorldService.Init(push)
	BossService.Init(push, DataService.GetProfile)
	GuildService.Init(DataService.GetProfile, afterBuildChange)
	GuildService.SetNotifier(function(target, text) -- guild invites and "you lead the guild now" (2026-12-01)
		pushRemote:FireClient(target, "PartyNotice", { Text = text })
	end)

	api.OnServerInvoke = function(player, action, ...)
		local now = os.clock()
		-- cheap read-only calls are not throttled, so a refresh right after an action is never refused
		local readOnly = action == "GetState" or action == "BossState" or action == "GuildState" or action == "GuildSearch" or action == "GetWorld" or action == "ReportError" or action == "WatchLot" or action == "CurrentFight" or action == "RunState" -- ReportError has its own limit
		if not readOnly then
			if lastCall[player.UserId] and now - lastCall[player.UserId] < MIN_INTERVAL then
				return false, "TooFast"
			end
			lastCall[player.UserId] = now
		else
			-- read-only calls get a roomy bucket (a burst of 20, then 10 a second): a normal client never meets it, a
			-- modified one cannot spam GetState (it builds the whole state) to load the server
			local bucket = readBucket[player.UserId]
			if bucket == nil then
				bucket = { Tokens = READ_BURST, At = now }
				readBucket[player.UserId] = bucket
			end
			bucket.Tokens = math.min(READ_BURST, bucket.Tokens + (now - bucket.At) * READ_RATE)
			bucket.At = now
			if bucket.Tokens < 1 then
				return false, "TooFast"
			end
			bucket.Tokens -= 1
		end

		local handler = type(action) == "string" and handlers[action] or nil
		if handler == nil then
			return false, "UnknownAction"
		end
		-- NaN / infinite numbers, huge strings or deep tables never reach a handler (RemoteArgs: a NaN count made Gold NaN)
		local argsOk, argsWhy = RemoteArgs.Safe(...)
		if not argsOk then
			if not refusedSeen[action] then -- once per action per server: a real client call refused by mistake shows up
				refusedSeen[action] = true
				warn(("[ApiService] refused %s arguments from %s: %s"):format(action, player.Name, tostring(argsWhy)))
			end
			return false, "BadArgs"
		end
		if action == "GetState" or action == "GetWorld" or action == "Inspect" or action == "GetLeaderboard" then
			return handler(player, nil, ...)
		end
		local profile = DataService.GetProfile(player)
		if not profile then
			return false, "NoProfile"
		end
		-- one action at a time per player: handlers that wait on the network (text filter, DataStore, MemoryStore) let a
		-- second quick request pass the same checks (two guilds made, gold spent twice); later ones wait their turn
		if not readOnly then
			local waited = 0
			while actionBusy[player.UserId] do
				if waited > 10 or player.Parent == nil then
					return false, "Busy"
				end
				waited += task.wait(0.05)
			end
			actionBusy[player.UserId] = true
		end
		local ok, result, extra = xpcall(handler, debug.traceback, player, profile, ...)
		if not readOnly then
			actionBusy[player.UserId] = nil
		end
		if not ok then
			warn("[ApiService] " .. tostring(action) .. " failed: " .. tostring(result))
			PlaytestService.ServerError(tostring(result), "handler " .. tostring(action))
			return false, "ServerError"
		end
		return result, extra
	end

	pushRemote = push
	local function replayEvents(outcome)
		local events = {}
		for _, event in ipairs(outcome.Events or {}) do
			if REPLAYED[event.Type] then
				table.insert(events, event)
			end
		end
		return events
	end

	PartyService.SetRequestListener(function(target, kind, data)
		if kind == "Joined" then
			push:FireClient(target, "PartyNotice", { Text = ("✓ %s accepted your request: you joined their party!"):format(tostring(data.FromName)), Refresh = true })
		elseif kind == "Requests" then
			local newest = data[#data]
			push:FireClient(target, "PartyNotice", { Text = ("👥 %s asks to join your party. Answer in Party > Find & invite."):format(tostring(newest and newest.FromName or "Someone")), Requests = true })
		end
	end)
	PartyService.SetInviteListener(function(target, invites)
		push:FireClient(target, "PartyInvites", { Count = #invites, From = invites[1] and invites[1].FromName })
	end)
	PartyService.SetFightListener(function(record, outcome, onlineList, waitSeconds)
		local events = replayEvents(outcome)
		-- everyone else on the server sees the fight in its arena
		local isMember = {}
		for _, member in ipairs(onlineList) do
			isMember[member.UserId] = true
		end
		local slot = WorldService.SlotOf(record.PartyId)
		local arena = { Slot = slot, PartyId = record.PartyId, Stage = outcome.Stage, Won = outcome.Won, Duration = outcome.Duration, Roster = outcome.Roster, Events = events }
		currentFights[record.PartyId] = { Arena = arena, At = os.clock() }
		for _, other in ipairs(Players:GetPlayers()) do
			if not isMember[other.UserId] and seesLot(other, slot) then
				push:FireClient(other, "ArenaFight", arena)
			end
		end

		for _, member in ipairs(onlineList) do
			local player = Players:GetPlayerByUserId(member.UserId)
			if player then
				local reward = outcome.Rewards and outcome.Rewards[tostring(member.UserId)]
				-- a skipped tutorial pays its wishes when the first boss falls: tell the player what arrived
				local tutorialText = nil
				if reward and reward.TutorialReward then
					local parts = {}
					for id, count in pairs(reward.TutorialReward) do
						local def = Consumables.Defs[id]
						table.insert(parts, ("%d %s%s"):format(count, if def then def.DisplayName else id, if count > 1 then "es" else ""))
					end
					table.sort(parts)
					tutorialText = "🎁 First boss beaten! Tutorial reward: " .. table.concat(parts, " + ") .. ". Spend them at the Wishing Tree."
				end
				push:FireClient(player, "Fight", {
					Slot = slot,
					Stage = outcome.Stage,
					Won = outcome.Won,
					TimedOut = outcome.TimedOut,
					BossWear = outcome.BossWear, -- percent the frontier boss is worn down after this loss (Party.BossWearMult)
					Duration = outcome.Duration,
					NextStage = outcome.NextStage,
					Wait = waitSeconds,
					Roster = outcome.Roster,
					Events = events,
					Reward = reward and { Gold = reward.Gold, XP = reward.XP, Shards = reward.Shards, Wishstones = reward.Wishstones, Item = reward.Item and Gear.Name(reward.Item, member.Profile and member.Profile.Season.ClassId) or nil, Pets = reward.PetsGained, Tutorial = tutorialText, Rune = reward.Rune, Lucky = reward.LuckyFind, MasteryUp = reward.MasteryUp, NewSkills = reward.NewSkills } or nil,
					Bestiary = outcome.Bestiary and outcome.Bestiary[tostring(member.UserId)] or nil, -- bestiary tiers this fight reached
					BondUps = outcome.BondUps and outcome.BondUps[tostring(member.UserId)] or nil, -- season mechanic Bonds: { { Name, Level } }
				})
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastCall[player.UserId] = nil
		watchingLot[player.UserId] = nil
		readBucket[player.UserId] = nil
		codeTries[player.UserId] = nil
		fishCasts[player.UserId] = nil
		dummyUsed[player.UserId] = nil
		sparUsed[player.UserId] = nil
		lastRequest[player.UserId] = nil
		lastInvite[player.UserId] = nil
		characterBusy[player.UserId] = nil
		actionBusy[player.UserId] = nil
		leaveRun(player)
	end)
	task.spawn(function() -- party dungeon runs: card timers and the next floor
		while true do
			task.wait(0.5)
			local ok, err = pcall(tickRuns)
			if not ok then
				warn("[IdlePartyQuest] dungeon runs: " .. tostring(err))
			end
		end
	end)
end

return ApiService
