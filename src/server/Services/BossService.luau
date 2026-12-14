--[[
	BossService (ModuleScript)
	Location: ServerScriptService > Server > Services > BossService

	Runs the two boss events (rules in Shared/Bosses, data in Shared/Config/Bosses).

	  BossService.Init(push, getProfile)
	  BossService.GetState(player, profile)       -> table for the client's Boss window
	  BossService.Challenge(player, profile, which)  "World" | "Season" -> true, { Damage, ... } | false, reason
	  BossService.Claim(player, profile, id)      -> true, lines | false, reason
	  BossService.Hatch(player, profile)          -> true, petId | false, reason

	WORLD BOSS  a giant that stands by the plaza on a timer; everyone challenges it as often as they like and their best fight
	            counts; at the end of its timer players get every damage tier that best reached (this server only).
	SEASON BOSS shared by all servers: each server batches its players' IMPROVEMENTS on their personal best and adds them to one
	            DataStore counter every few seconds (UpdateAsync); the shared total is the boss's permanent
	            health loss. In Studio (no DataStore access) it falls back to a local counter.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local STORE_PREFIX = require(Shared.Config.DataStores).Prefix -- every DataStore name starts with it (Config/DataStores)
local Bosses = require(Shared.Bosses)
local World = require(Shared.World)
local Quests = require(Shared.Quests)
local SeasonPoints = require(Shared.SeasonPoints)
local Cfg = require(Shared.Config.Bosses)
local SeasonClock = require(Shared.SeasonClock)
local SharedTotal = require(Shared.Util.SharedTotal)

local BossService = {}

local IS_STUDIO = RunService:IsStudio()
local WORLD = Cfg.World
local SEASON = Cfg.Season -- replaced in Init by this season's own boss (Bosses.SeasonCfg)

local push, getProfile
local worldModel, colossusModel, hpLabel
local rng = Random.new()

-- world boss state ----------------------------------------------------------------------------------
local world = { Active = false, StartsAt = 0, EndsAt = 0, Best = {}, Strikes = {}, LastStrike = {}, Claimed = {} } -- Best = each player's best fight { Damage, Frontier }

local function firstSpawn() return IS_STUDIO and WORLD.StudioFirstSpawn or WORLD.FirstSpawnSeconds end
local function interval() return IS_STUDIO and WORLD.StudioInterval or WORLD.IntervalSeconds end
local function duration() return IS_STUDIO and WORLD.StudioDuration or WORLD.DurationSeconds end

-- season boss state ---------------------------------------------------------------------------------
local season = SharedTotal.new() -- the damage of every server; a new season starts a new one
local lastSeasonChallenge = {}
local store

-- The season can change while this server runs (SeasonClock): a new season brings a fresh boss.
local seasonIdNow = SeasonClock.CurrentId()
local rebuildSeasonBoss -- set below buildColossus: the new season's own boss replaces the old one
local function seasonId()
	local id = SeasonClock.CurrentId()
	if id ~= seasonIdNow then
		seasonIdNow = id
		season = SharedTotal.new() -- the sync loop reads the new season's shared total; a write still running ends in the old one
		if rebuildSeasonBoss then
			task.defer(rebuildSeasonBoss)
		end
	end
	return id
end
local function seasonInfo()
	return SeasonClock.Def(seasonId())
end

local function glowPart(parent, name, size, position, color, shape, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = material or Enum.Material.Slate
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

-- Models --------------------------------------------------------------------------------------------

local function buildWorldBoss()
	local c = WORLD.Look.Color
	local color = Color3.fromRGB(c[1], c[2], c[3])
	local h = WORLD.Look.Height
	local model = Instance.new("Model")
	model.Name = "WorldBoss"
	local root = glowPart(model, "Body", Vector3.new(h * 0.5, h * 0.55, h * 0.35), Vector3.new(0, h * 0.55, 0), color)
	root.Shape = Enum.PartType.Block
	model.PrimaryPart = root
	local function limb(name, size, offset)
		local part = glowPart(model, name, size, root.Position + offset, color:Lerp(Color3.new(0, 0, 0), 0.2))
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = part
		weld.Parent = part
		part.Anchored = false
		return part
	end
	limb("Head", Vector3.new(h * 0.32, h * 0.3, h * 0.3), Vector3.new(0, h * 0.42, 0))
	-- (2026-12-05) arms touch the body (they hung 0.03 h beside it) and legs stand on the ground (they sank 0.17 h into it)
	limb("ArmL", Vector3.new(h * 0.16, h * 0.5, h * 0.16), Vector3.new(-h * 0.33, 0, 0))
	limb("ArmR", Vector3.new(h * 0.16, h * 0.5, h * 0.16), Vector3.new(h * 0.33, 0, 0))
	limb("LegL", Vector3.new(h * 0.18, h * 0.3, h * 0.18), Vector3.new(-h * 0.14, -h * 0.39, 0))
	limb("LegR", Vector3.new(h * 0.18, h * 0.3, h * 0.18), Vector3.new(h * 0.14, -h * 0.39, 0))
	for _, side in ipairs({ -1, 1 }) do
		local eye = limb("Eye", Vector3.new(h * 0.06, h * 0.06, h * 0.04), Vector3.new(side * h * 0.08, h * 0.45, -h * 0.16))
		eye.Color = Color3.fromRGB(255, 80, 60)
		eye.Material = Enum.Material.Neon
	end
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(240, 60)
	tag.StudsOffsetWorldSpace = Vector3.new(0, h * 0.5, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = 250 -- drawn through walls: only near the boss field (400 still reached the homes street and the plaza)
	tag.Adornee = root
	tag.Parent = root
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 220, 120)
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = "👹 " .. WORLD.Name
	label.Parent = tag
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Challenge"
	prompt.ObjectText = WORLD.Name
	prompt.MaxActivationDistance = h * 0.9
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(player)
		push:FireClient(player, "OpenBoss", "World")
	end)
	model.Parent = workspace
	return model
end

local function buildColossus()
	local c = SEASON.Look.Color
	local color = Color3.fromRGB(c[1], c[2], c[3])
	local h = SEASON.Look.Height
	local model = Instance.new("Model")
	model.Name = "SeasonBoss"
	local origin = Vector3.new(World.BossSpots.Season.X, 0, World.BossSpots.Season.Z) -- the Boss Field outside the Town Gate
	local altar = glowPart(model, "Altar", Vector3.new(34, 3, 34), origin + Vector3.new(0, 1.5, 0), Color3.fromRGB(110, 110, 118))
	local body = glowPart(model, "Body", Vector3.new(h * 0.45, h * 0.45, h * 0.3), origin + Vector3.new(0, 3 + h * 0.35, 0), color)
	model.PrimaryPart = body
	-- the head sits on the body (it floated 4 studs above it at Height 90) and legs stand on the altar (the body hung
	-- 11 studs over it; seen in Studio 2026-11-28)
	glowPart(model, "Head", Vector3.new(h * 0.22, h * 0.2, h * 0.2), origin + Vector3.new(0, 3 + h * 0.67, 0), color:Lerp(Color3.new(1, 1, 1), 0.1))
	for _, side in ipairs({ -1, 1 }) do
		glowPart(model, "Leg", Vector3.new(h * 0.15, h * 0.15, h * 0.17), origin + Vector3.new(side * h * 0.12, 3 + h * 0.07, 0), color:Lerp(Color3.new(0, 0, 0), 0.25))
	end
	glowPart(model, "ArmL", Vector3.new(h * 0.14, h * 0.42, h * 0.14), origin + Vector3.new(-h * 0.29, 3 + h * 0.35, 0), color:Lerp(Color3.new(0, 0, 0), 0.2)) -- 0.3 left a gap by the body
	glowPart(model, "ArmR", Vector3.new(h * 0.14, h * 0.42, h * 0.14), origin + Vector3.new(h * 0.29, 3 + h * 0.35, 0), color:Lerp(Color3.new(0, 0, 0), 0.2))
	local look = SEASON.Look
	local e = look.EyeColor or { 150, 255, 150 }
	local eyeColor = Color3.fromRGB(e[1], e[2], e[3])
	for _, side in ipairs({ -1, 1 }) do
		local eye = glowPart(model, "Eye", Vector3.new(h * 0.04, h * 0.04, h * 0.03), origin + Vector3.new(side * h * 0.05, 3 + h * 0.69, -h * 0.1), eyeColor, nil, Enum.Material.Neon)
		eye.Name = "Eye"
	end
	-- season extras (Config/Seasons Boss.Look)
	if look.Cracks then -- glowing cracks down the chest
		for i, crack in ipairs({ { -0.06, 0.48, 0.18, 12 }, { 0.05, 0.38, 0.14, -18 }, { -0.02, 0.27, 0.16, 8 } }) do
			local part = glowPart(model, "Crack" .. i, Vector3.new(h * 0.025, h * crack[3], h * 0.02), origin + Vector3.new(h * crack[1], 3 + h * crack[2], -h * 0.151), eyeColor, nil, Enum.Material.Neon)
			part.Orientation = Vector3.new(0, 0, crack[4])
		end
	end
	if look.Chains then -- broken shackles on both wrists, each trailing a snapped chain
		local metal = Color3.fromRGB(95, 92, 105)
		for _, side in ipairs({ -1, 1 }) do
			local wrist = origin + Vector3.new(side * h * 0.29, 3 + h * 0.16, 0)
			local cuff = glowPart(model, "Shackle", Vector3.new(h * 0.06, h * 0.2, h * 0.2), wrist, metal, Enum.PartType.Cylinder, Enum.Material.Metal)
			cuff.Orientation = Vector3.new(0, 0, 90)
			for link = 1, 6 do
				local part = glowPart(model, "Link", Vector3.new(h * 0.025, h * 0.05, h * 0.035), wrist + Vector3.new(side * link * h * 0.012, -link * h * 0.035, -link * h * 0.01), metal, nil, Enum.Material.Metal)
				part.Orientation = Vector3.new(0, if link % 2 == 0 then 90 else 0, side * 10)
			end
		end
		-- the snapped halves of a great chain lie on the altar
		for i = 1, 5 do
			local part = glowPart(model, "Fallen", Vector3.new(2.2, 1.2, 3.2), origin + Vector3.new(-12 + i * 4, 3.4, 12 - (i % 2) * 2), metal, nil, Enum.Material.Metal)
			part.Orientation = Vector3.new(0, i * 37, if i % 2 == 0 then 90 else 0)
		end
	end
	if look.Orbs then -- four glowing orbs, one per tide, floating round the shoulders, each in its element's style
		local order = SEASON.TideCycle and SEASON.TideCycle.Order or {}
		local size = h * 0.09
		for index, orb in ipairs(look.Orbs) do
			local angle = (index - 1) * math.pi / 2 + math.pi / 4
			local part = glowPart(model, "Orb", Vector3.new(size, size, size), origin + Vector3.new(math.cos(angle) * h * 0.38, 3 + h * 0.62, math.sin(angle) * h * 0.3), Color3.fromRGB(orb[1], orb[2], orb[3]), Enum.PartType.Ball, Enum.Material.Neon)
			part.Name = "Orb"
			local element = order[index]
			local light = Instance.new("PointLight")
			light.Color = part.Color
			light.Range = size * 3
			light.Brightness = 2
			light.Parent = part
			local function particles(texture, rate, life, speed, sz, colorA, colorB, accel, emission)
				local e = Instance.new("ParticleEmitter")
				e.Texture = texture
				e.Rate = rate
				e.Lifetime = NumberRange.new(life * 0.6, life)
				e.Speed = NumberRange.new(speed * 0.5, speed)
				e.SpreadAngle = Vector2.new(180, 180)
				e.Size = NumberSequence.new(sz, 0)
				e.Color = ColorSequence.new(colorA, colorB)
				e.Acceleration = accel or Vector3.zero
				e.LightEmission = emission or 1
				e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
				e.Parent = part
			end
			if element == "Fire" then -- a burning orb
				local fire = Instance.new("Fire")
				fire.Size = size * 1.2
				fire.Heat = 12
				fire.Color = Color3.fromRGB(255, 150, 40)
				fire.SecondaryColor = Color3.fromRGB(255, 60, 10)
				fire.Parent = part
			elseif element == "Storm" then -- crackling sparks
				particles("rbxasset://textures/particles/sparkles_main.dds", 30, 0.3, size * 2, size * 0.25, Color3.fromRGB(230, 245, 255), Color3.fromRGB(90, 160, 255))
			elseif element == "Frost" then -- an ice orb shedding snow
				part.Material = Enum.Material.Ice
				part.Transparency = 0.15
				particles("rbxasset://textures/particles/sparkles_main.dds", 14, 2.5, size * 0.3, size * 0.15, Color3.new(1, 1, 1), Color3.fromRGB(170, 225, 255), Vector3.new(0, -3, 0), 0.6)
			elseif element == "Void" then -- a black orb leaking purple smoke
				part.Color = Color3.fromRGB(25, 5, 40)
				part.Material = Enum.Material.SmoothPlastic
				particles("rbxasset://textures/particles/smoke_main.dds", 12, 1.6, size * 0.3, size * 0.6, Color3.fromRGB(140, 50, 220), Color3.fromRGB(20, 0, 40), Vector3.new(0, 1, 0), 0)
			end
		end
	end
	if look.Material then
		for _, part in ipairs(model:GetChildren()) do
			if part:IsA("BasePart") and (part.Name == "Body" or part.Name == "Head" or part.Name == "ArmL" or part.Name == "ArmR" or part.Name == "Leg") then
				part.Material = Enum.Material[look.Material]
			end
		end
	end
	for _, part in ipairs(model:GetChildren()) do
		part.Anchored = true
	end
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(300, 70)
	tag.StudsOffsetWorldSpace = Vector3.new(0, h * 0.55, 0)
	tag.AlwaysOnTop = true
	tag.MaxDistance = 250 -- drawn through walls: only near the boss field (400 still reached the homes street and the plaza)
	tag.Adornee = body
	tag.Parent = body
	hpLabel = Instance.new("TextLabel")
	hpLabel.Size = UDim2.fromScale(1, 1)
	hpLabel.BackgroundTransparency = 1
	hpLabel.TextColor3 = eyeColor:Lerp(Color3.new(1, 1, 1), 0.45)
	hpLabel.TextStrokeTransparency = 0.3
	hpLabel.Font = Enum.Font.GothamBold
	hpLabel.TextScaled = true
	hpLabel.Text = SEASON.Name
	hpLabel.Parent = tag
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Challenge"
	prompt.ObjectText = SEASON.Name
	prompt.MaxActivationDistance = 40
	prompt.RequiresLineOfSight = false
	prompt.Parent = altar
	prompt.Triggered:Connect(function(player)
		push:FireClient(player, "OpenBoss", "Season")
	end)
	-- built facing -Z; turn it to face the town (it showed its back to players coming out of the gate)
	model:PivotTo(CFrame.lookAt(body.Position, Vector3.new(0, body.Position.Y, 0)))
	model.Parent = workspace
	return model
end

rebuildSeasonBoss = function()
	SEASON = Bosses.SeasonCfg(SeasonClock.Def(SeasonClock.CurrentId()))
	if colossusModel then
		colossusModel:Destroy()
		colossusModel = buildColossus()
	end
end

-- Season health -------------------------------------------------------------------------------------

local function seasonNow()
	return os.time()
end

local function seasonHealth()
	return Bosses.SeasonHealth(SEASON, season:Value(), seasonNow(), seasonInfo().StartsAt, seasonInfo().EndsAt)
end

local function refreshColossus()
	local _, fraction = seasonHealth()
	if hpLabel then
		hpLabel.Text = fraction > 0 and ("%s  %d%%"):format(SEASON.Name, math.ceil(fraction * 100)) or (SEASON.Name .. " - defeated")
	end
	if colossusModel then
		for _, part in ipairs(colossusModel:GetChildren()) do
			if part.Name == "Eye" then
				part.Transparency = fraction > 0 and 0 or 1
			end
		end
	end
end

local function syncSeason()
	local key = "S" .. seasonId() -- first: at a season switch this replaces `season`
	if not store then
		return -- Studio: the damage waits on this server and still counts (SharedTotal:Value)
	end
	local ok, err = season:Sync(function(delta)
		if delta == 0 then
			return store:GetAsync(key) or 0 -- nothing to add: every idle server wrote this one key every 20 s
		end
		return store:UpdateAsync(key, function(old)
			return (old or 0) + delta
		end)
	end)
	if not ok then
		warn("[BossService] season boss damage not written yet: " .. tostring(err)) -- it waits for the next try
	end
end

-- World boss loop -----------------------------------------------------------------------------------

local function startWorldEvent()
	world.Active = true
	world.StartsAt = os.time()
	world.EndsAt = world.StartsAt + duration()
	world.Best, world.Strikes, world.LastStrike, world.Claimed = {}, {}, {}, {}
	if worldModel then
		worldModel.Parent = workspace
	end
	push:FireAllClients("BossEvent", { Kind = "WorldStart", Name = WORLD.Name, Seconds = duration() })
end

-- Pays the world boss milestones a player reached and has not claimed yet: all of them, or just `onlyId`.
-- (Claims live in server memory with the event: world.Claimed[userId][tierId]; the event end pays whatever is left.)
local function payWorldTiers(userId, profile, best, onlyId)
	local frontier = profile.Season.HighestStage
	local claimed = world.Claimed[userId]
	if not claimed then
		claimed = {}
		world.Claimed[userId] = claimed
	end
	local lines, count = {}, 0
	for _, tier in ipairs(Bosses.TiersReached(WORLD, best.Damage, best.Frontier)) do -- as it was when they fought
		if not claimed[tier.Id] and (onlyId == nil or onlyId == tier.Id) then
			claimed[tier.Id] = true
			count += 1
			for _, line in ipairs(Bosses.GrantRewards(profile, tier.Rewards, frontier)) do
				table.insert(lines, line)
			end
		end
	end
	return lines, count
end

local function endWorldEvent()
	world.Active = false
	if worldModel then
		worldModel.Parent = nil
	end
	for userId, best in pairs(world.Best) do
		local player = Players:GetPlayerByUserId(userId)
		local profile = player and getProfile(player)
		if profile then
			-- what was not claimed during the event is paid now, so nobody loses a milestone
			local lines, count = payWorldTiers(userId, profile, best, nil)
			push:FireClient(player, "BossEvent", { Kind = "WorldEnd", Damage = best.Damage, Tiers = #Bosses.TiersReached(WORLD, best.Damage, best.Frontier), Lines = lines, Paid = count })
		end
	end
	push:FireAllClients("BossEvent", { Kind = "WorldGone" })
end

-- API -----------------------------------------------------------------------------------------------

local function describeTiers(profile, userId)
	local frontier = profile.Season.HighestStage
	local scale = Bosses.DamageScale(frontier)
	local claimed = world.Claimed[userId] or {}
	local list = {}
	for _, tier in ipairs(WORLD.Tiers) do
		table.insert(list, { Id = tier.Id, Name = tier.Name, Need = math.floor(tier.Damage * scale), Rewards = Bosses.Describe(tier.Rewards), Claimed = claimed[tier.Id] == true })
	end
	return list
end

function BossService.GetState(player, profile)
	local now = os.time()
	local my = world.Best[player.UserId]
	local sinceStrike = os.clock() - (world.LastStrike[player.UserId] or -1e9)
	local worldState = {
		Name = WORLD.Name,
		Active = world.Active,
		EndsIn = world.Active and math.max(0, world.EndsAt - now) or 0,
		NextIn = (not world.Active) and math.max(0, (world.NextAt or now) - now) or 0,
		Damage = my and my.Damage or 0, -- your best fight
		Challenges = world.Strikes[player.UserId] or 0,
		CooldownLeft = math.max(0, math.ceil(WORLD.ChallengeCooldown - sinceStrike)),
		Tiers = describeTiers(profile, player.UserId),
		Reached = if my then #Bosses.TiersReached(WORLD, my.Damage, my.Frontier) else 0,
	}

	local hp, fraction = seasonHealth()
	local record = Bosses.Record(profile, seasonId())
	local thresholds = {}
	local crossed = {}
	for _, t in ipairs(Bosses.SeasonCrossed(SEASON, fraction)) do
		crossed[t.Id] = true
	end
	for _, t in ipairs(SEASON.Thresholds) do
		table.insert(thresholds, {
			Id = t.Id, Name = t.Name, Pct = t.Pct, Reached = crossed[t.Id] == true,
			Claimed = record.Claimed[t.Id] == true, Rewards = Bosses.Describe(t.Rewards),
		})
	end
	local seasonState = {
		Name = SEASON.Name,
		Health = math.floor(hp),
		MaxHealth = SEASON.MaxHealth,
		Fraction = fraction,
		Dead = hp <= 0,
		EndsIn = math.max(0, seasonInfo().EndsAt - now),
		Damage = record.Best, -- your best fight: the part of the boss's health you have taken
		Challenges = record.Challenges,
		CooldownLeft = math.max(0, math.ceil(SEASON.ChallengeCooldown - (os.clock() - (lastSeasonChallenge[player.UserId] or -1e9)))),
		Egg = record.Egg,
		Hatched = record.Hatched,
		Thresholds = thresholds,
		EggPet = SEASON.EggPet,
		MinContribution = SEASON.MinContribution,
	}
	return { World = worldState, Season = seasonState }
end

-- the party ultimate the player's party picked (PartyService is required late: the services load each other)
local function partyUltimate(player)
	local ok, id = pcall(function()
		return require(script.Parent.PartyService).UltimateIdOf(player)
	end)
	return if ok then id else nil
end

local function runFight(profile, player, cfg, frontier, team)
	local members = { { Id = tostring(player.UserId), Name = player.Name, Profile = profile } }
	for _, mate in ipairs(team or {}) do
		table.insert(members, { Id = mate.Id, Name = mate.Name, Snapshot = mate.Snapshot })
	end
	local damage, _, fight = Bosses.Challenge(members, cfg, frontier, rng:NextInteger(1, 1e9), true, partyUltimate(player))
	return damage, fight
end

function BossService.Challenge(player, profile, which, team)
	local frontier = profile.Season.HighestStage
	if which == "World" then
		if not world.Active then
			return false, "NotActive"
		end
		local userId = player.UserId
		if os.clock() - (world.LastStrike[userId] or -1e9) < WORLD.ChallengeCooldown then
			return false, "Cooldown"
		end
		world.LastStrike[userId] = os.clock()
		world.Strikes[userId] = (world.Strikes[userId] or 0) + 1
		local damage, fight = runFight(profile, player, WORLD, frontier, team)
		Quests.Record(profile, "Strike", 1)
		local best = Bosses.BetterFight(world.Best[userId], damage, frontier) -- only your best fight counts
		world.Best[userId] = best
		return true, { Damage = damage, Best = best.Damage, Total = best.Damage, Reached = #Bosses.TiersReached(WORLD, best.Damage, best.Frontier), Fight = fight, Label = WORLD.Name }
	elseif which == "Season" then
		local _, fraction = seasonHealth()
		if fraction <= 0 then
			return false, "Defeated"
		end
		if os.clock() - (lastSeasonChallenge[player.UserId] or -1e9) < SEASON.ChallengeCooldown then
			return false, "Cooldown"
		end
		lastSeasonChallenge[player.UserId] = os.clock()
		local damage, fight = runFight(profile, player, SEASON, frontier, team)
		Quests.Record(profile, "Strike", 1)
		SeasonPoints.Add(profile, "SeasonBoss", 1)
		-- only a new personal best moves the boss, and only by the improvement
		local gain = Bosses.RecordBest(profile, seasonId(), math.floor(damage))
		season:Add(gain)
		refreshColossus()
		local _, after = seasonHealth()
		local record = Bosses.Record(profile, seasonId())
		return true, { Damage = math.floor(damage), Best = record.Best, Gain = gain, Fraction = after, Fight = fight, Label = SEASON.Name }
	end
	return false, "BadArgs"
end

function BossService.Claim(player, profile, thresholdId)
	local _, fraction = seasonHealth()
	return Bosses.Claim(profile, seasonId(), SEASON, thresholdId, fraction, profile.Season.HighestStage)
end

-- Claim world boss milestones now (one tier id, or "All"); it must be the live event and you must have fought it.
function BossService.ClaimWorld(player, profile, which)
	if not world.Active then
		return false, "NotActive"
	end
	local best = world.Best[player.UserId]
	if not best then
		return false, "NotReached"
	end
	local onlyId = nil
	if which ~= "All" then
		onlyId = tonumber(which)
		if not onlyId then
			return false, "BadArgs"
		end
	end
	local lines, count = payWorldTiers(player.UserId, profile, best, onlyId)
	if count == 0 then
		return false, "NothingToClaim"
	end
	return true, lines
end

function BossService.Hatch(player, profile)
	return Bosses.Hatch(profile, seasonId(), SEASON)
end

-- Studio cheat: start the world boss now (it ends on its normal timer).
function BossService.DevStartWorld()
	if not IS_STUDIO then
		return false, "Forbidden"
	end
	if world.Active then
		return false, "AlreadyActive"
	end
	startWorldEvent()
	return true
end

function BossService.Init(pushRemote, profileGetter)
	push, getProfile = pushRemote, profileGetter
	worldModel = buildWorldBoss()
	local spot = Vector3.new(World.BossSpots.World.X, WORLD.Look.Height * 0.55, World.BossSpots.World.Z)
	worldModel:PivotTo(CFrame.lookAt(spot, Vector3.new(0, spot.Y, 0))) -- the Boss Field, facing the town
	worldModel.Parent = nil
	SEASON = Bosses.SeasonCfg(SeasonClock.Def(SeasonClock.CurrentId())) -- this season's own boss (Config/Seasons Boss)
	colossusModel = buildColossus()

	if not IS_STUDIO then
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(STORE_PREFIX .. "SeasonBoss")
		end)
		store = ok and result or nil
	end
	if store then
		local ok, value = pcall(function()
			return store:GetAsync("S" .. seasonId())
		end)
		season = SharedTotal.new(if ok and type(value) == "number" then value else 0)
	end
	refreshColossus()

	task.spawn(function() -- season sync
		while true do
			task.wait(SEASON.SyncSeconds)
			syncSeason()
			refreshColossus()
		end
	end)

	task.spawn(function() -- world event schedule
		world.NextAt = os.time() + firstSpawn()
		while true do
			task.wait(1)
			if not world.Active and os.time() >= world.NextAt then
				startWorldEvent()
			elseif world.Active and os.time() >= world.EndsAt then
				endWorldEvent()
				world.NextAt = os.time() + interval()
			end
		end
	end)

	game:BindToClose(function()
		if season.Waiting ~= 0 then
			syncSeason()
		end
	end)
end

return BossService
