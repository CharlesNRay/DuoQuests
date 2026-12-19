--[[
	PetFx (ModuleScript): rarity effects on a pet model, so a Legendary looks like a Legendary at a glance (owner 2026-12-17).

	  PetFx.Apply(model, petId, mode)   call BEFORE the model is placed (it may scale it); returns the model
	    mode "Town"  your follower: everything below, Legendaries 1.25x bigger, a rarity tag over Epic+
	    mode "Arena" pets in fights: light + sparkles only (many fights can play at once), no size change
	  PetFx.Spin(model, t)              turns the Legendary ground ring (PetFollower calls it every frame)

	  Rare       a few faint sparkles (town only)
	  Epic       a soft glow in the pet's colour + sparkles
	  Legendary  a brighter glow, glowing eyes, sparkles + rising motes in its colour and gold, a ring of light under it,
	             a trail while it moves
	Particles and lights do not draw in ViewportFrames (pet icons), so this is only used on pets in the world.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetConfig = require(Shared.Config.Pets)
local PetDrafts = require(Shared.Config.PetDrafts)

local PetFx = {}

local GOLD = Color3.fromRGB(255, 200, 70)
local EPIC = Color3.fromRGB(190, 110, 255)
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local LEGENDARY_SCALE = 1.25
local RARITY_TEXT = { Epic = "EPIC", Legendary = "★ LEGENDARY ★" }

local function defOf(petId)
	return petId and (PetConfig.Defs[petId] or PetDrafts.Defs[petId])
end

local function lowGraphics()
	local ok, quality = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	return ok and quality ~= 0 and quality <= 3 -- 0 = Automatic
end

-- the pet's own colour, lifted a little so it reads as light
local function accentOf(def)
	local c = def and def.Look and def.Look.Color
	local base = if c then Color3.fromRGB(c[1], c[2], c[3]) else GOLD
	return base:Lerp(Color3.new(1, 1, 1), 0.25)
end

local function sparkles(parent, color, rate, size, speed, life)
	local e = Instance.new("ParticleEmitter")
	e.Name = "PetFxSparkle"
	e.Texture = SPARKLE
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Brightness = 1.5
	e.LightInfluence = 0
	e.Rate = rate
	e.Lifetime = NumberRange.new(life * 0.7, life)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-90, 90)
	-- born on the body's surface, not at its centre: from the centre they died inside a big body (Thornback's shell
	-- hid every Epic sparkle, Studio 2026-12-19)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	e.Parent = parent
	return e
end

-- small motes that drift straight up out of the ring
local function motes(parent, color, rate, width)
	local e = Instance.new("ParticleEmitter")
	e.Name = "PetFxMotes"
	e.Texture = SPARKLE
	e.Color = ColorSequence.new(color, GOLD)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Rate = rate
	e.Lifetime = NumberRange.new(1.2, 1.8)
	e.Speed = NumberRange.new(1.5, 2.6)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(8, 8)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18 * width), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = parent
	return e
end

local function light(parent, color, brightness, range)
	if parent:FindFirstChildWhichIsA("PointLight") then
		return -- the model already glows (Look.Glow, Jelly)
	end
	local l = Instance.new("PointLight")
	l.Name = "PetFxLight"
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Shadows = false
	l.Parent = parent
end

-- the pet's eyes: the small black balls Models.eyes makes
local function glowEyes(model, color)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("Part") and p.Shape == Enum.PartType.Ball and p.Color == Color3.new(0, 0, 0) and p.Size.X < 0.5 then
			p.Material = Enum.Material.Neon
			p.Color = color
		end
	end
end

local function trail(body, color, width)
	local a0 = Instance.new("Attachment")
	a0.Name = "PetFxTrail0"
	a0.Position = Vector3.new(0, width * 0.3, 0)
	a0.Parent = body
	local a1 = Instance.new("Attachment")
	a1.Name = "PetFxTrail1"
	a1.Position = Vector3.new(0, -width * 0.3, 0)
	a1.Parent = body
	local t = Instance.new("Trail")
	t.Name = "PetFxTrail"
	t.Attachment0, t.Attachment1 = a0, a1
	t.Color = ColorSequence.new(color, GOLD)
	t.LightEmission = 1
	t.Lifetime = 0.35
	t.MinLength = 0.1
	t.FaceCamera = true
	t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	t.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.1) })
	t.Parent = body
end

-- Epic: three small neon orbs that circle the pet (PetFx.Spin moves them)
local function orbs(model, color, accent, width)
	local _, extents = model:GetBoundingBox()
	for i = 1, 3 do
		local orb = Instance.new("Part")
		orb.Name = "PetFxOrb"
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.one * math.clamp(0.14 * width, 0.18, 0.4)
		orb.Material = Enum.Material.Neon
		orb.Color = if i == 2 then accent:Lerp(color, 0.5) else color
		orb.Anchored, orb.CanCollide, orb.CanQuery, orb.CanTouch, orb.CastShadow = true, false, false, false, false
		orb:SetAttribute("Radius", width * 0.55 + 0.4)
		orb:SetAttribute("Height", extents.Y * 0.55)
		orb.Parent = model
	end
end

-- a flat glowing ring at the pet's feet (a flying pet gets it under its hover point: a little magic circle)
local function ring(model, color, radius)
	local box, extents = model:GetBoundingBox()
	local bottom = box.Position - Vector3.new(0, extents.Y / 2 - 0.05, 0)
	local ringPart = Instance.new("Part")
	ringPart.Name = "PetFxRing"
	ringPart.Shape = Enum.PartType.Cylinder
	ringPart.Size = Vector3.new(0.06, radius * 2, radius * 2)
	ringPart.CFrame = CFrame.new(bottom) * CFrame.Angles(0, 0, math.rad(90))
	ringPart.Material = Enum.Material.Neon
	ringPart.Color = color
	ringPart.Transparency = 0.62
	ringPart.Anchored, ringPart.CanCollide, ringPart.CanQuery, ringPart.CanTouch, ringPart.CastShadow = true, false, false, false, false
	ringPart.Parent = model
	-- a brighter rim: a slightly bigger, thinner disc would hide the inner glow, so the rim is 8 small sparks round the edge
	for i = 0, 7 do
		local a = i * math.pi / 4
		local spark = Instance.new("Part")
		spark.Name = "PetFxSpark"
		spark.Shape = Enum.PartType.Ball
		spark.Size = Vector3.new(0.16, 0.16, 0.16) * radius
		spark.CFrame = CFrame.new(bottom + Vector3.new(math.cos(a) * radius, 0.05, math.sin(a) * radius))
		spark.Material = Enum.Material.Neon
		spark.Color = if i % 2 == 0 then GOLD else color
		spark.Anchored, spark.CanCollide, spark.CanQuery, spark.CanTouch, spark.CastShadow = true, false, false, false, false
		spark.Parent = model
	end
	-- the motes rise from a flat invisible box (the disc is a Cylinder lying on its side: its "Top" points sideways)
	local base = Instance.new("Part")
	base.Name = "PetFxMoteBase"
	base.Size = Vector3.new(radius * 1.6, 0.05, radius * 1.6)
	base.CFrame = CFrame.new(bottom)
	base.Transparency = 1
	base.Anchored, base.CanCollide, base.CanQuery, base.CanTouch, base.CastShadow = true, false, false, false, false
	base.Parent = model
	motes(base, color, 5, radius)
	return ringPart
end

local function tag(model, body, rarity, name, color)
	local text = RARITY_TEXT[rarity]
	if text == nil then
		return
	end
	local _, extents = model:GetBoundingBox()
	local gui = Instance.new("BillboardGui")
	gui.Name = "PetFxTag"
	gui.Size = UDim2.fromOffset(140, 34)
	gui.StudsOffsetWorldSpace = Vector3.new(0, extents.Y * 0.5 + 1.2, 0)
	gui.MaxDistance = 45
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Adornee = body
	gui.Parent = body
	local function label(y, h, str, size, col, font)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.new(1, 0, 0, h)
		l.Position = UDim2.fromOffset(0, y)
		l.Text = str
		l.TextSize = size
		l.Font = font
		l.TextColor3 = col
		l.TextStrokeTransparency = 0.35
		l.TextStrokeColor3 = Color3.new(0, 0, 0)
		l.Parent = gui
		return l
	end
	label(0, 18, name, 15, Color3.new(1, 1, 1), Enum.Font.GothamBold)
	label(18, 14, text, 11, color, Enum.Font.GothamBlack)
end

function PetFx.Apply(model, petId, mode)
	local def = defOf(petId)
	local body = model and (model.PrimaryPart or model:FindFirstChild("Body"))
	if def == nil or body == nil then
		return model
	end
	local rarity = def.Rarity
	local town = mode == "Town"
	local low = lowGraphics()
	local accent = accentOf(def)
	if rarity == "Legendary" and town then
		model:ScaleTo(model:GetScale() * LEGENDARY_SCALE)
	end
	local _, extents = model:GetBoundingBox()
	local width = math.clamp(math.max(extents.X, extents.Z), 1, 4)
	model:SetAttribute("PetRarity", rarity)
	if rarity == "Rare" then
		if town and not low then
			sparkles(body, Color3.fromRGB(190, 220, 255), 1.5, 0.4 * width, 0.8, 1.1)
		end
	elseif rarity == "Epic" then
		light(body, accent:Lerp(EPIC, 0.4), 0.7, 6 + width * 2)
		if not low or town then
			-- a saturated purple: accent:Lerp(EPIC) came out grey for green pets, and grey glow vanishes on light ground
			sparkles(body, EPIC, if town then 5 else 1.5, (if town then 0.6 else 0.45) * width, 1.2, 1.2)
		end
		if town then
			-- the particles alone were invisible by day in Studio (2026-12-19): three small neon orbs circle the pet
			orbs(model, EPIC, accent, width)
			tag(model, body, rarity, def.DisplayName or petId, EPIC)
		end
	elseif rarity == "Legendary" then
		light(body, accent:Lerp(GOLD, 0.35), 1.3, 9 + width * 2)
		glowEyes(model, accent:Lerp(Color3.new(1, 1, 1), 0.3))
		sparkles(body, accent, if town then 6 else 2.5, 0.65 * width, 1.6, 1.3)
		if town then
			if not low then
				sparkles(body, GOLD, 3, 0.45 * width, 2.2, 1)
				trail(body, accent, width)
			end
			ring(model, accent, width * 0.75)
			tag(model, body, rarity, def.DisplayName or petId, GOLD)
		end
	end
	return model
end

-- the Legendary ring: kept flat at `ground` (a point on the ground under the pet), its sparks circle slowly and the disc
-- pulses. Call after the model is moved.
function PetFx.Spin(model, t, ground)
	-- Epic orbs: circle at mid height, bobbing a little out of step
	local k = 0
	for _, orb in ipairs(model:GetChildren()) do
		if orb.Name == "PetFxOrb" and ground then
			local radius, height = orb:GetAttribute("Radius") or 1, orb:GetAttribute("Height") or 1
			local a = k * (2 * math.pi / 3) + t * 1.4
			orb.CFrame = CFrame.new(ground + Vector3.new(math.cos(a) * radius, height + math.sin(t * 2.6 + k * 2) * 0.18, math.sin(a) * radius))
			k += 1
		end
	end
	local ringPart = model:FindFirstChild("PetFxRing")
	if ringPart == nil then
		return
	end
	local at = ground or ringPart.Position
	-- a little above the ground point and less see-through: at 0.78 it was nearly invisible on the light plaza stone (Studio 2026-12-19)
	ringPart.CFrame = CFrame.new(at + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ringPart.Transparency = 0.62 + math.sin(t * 2.2) * 0.06
	local base = model:FindFirstChild("PetFxMoteBase")
	if base then
		base.CFrame = CFrame.new(at)
	end
	local radius = ringPart.Size.Y / 2
	local i = 0
	for _, spark in ipairs(model:GetChildren()) do
		if spark.Name == "PetFxSpark" then
			local a = i * math.pi / 4 + t * 0.6
			spark.CFrame = CFrame.new(at + Vector3.new(math.cos(a) * radius, 0.05, math.sin(a) * radius))
			i += 1
		end
	end
end

return PetFx
