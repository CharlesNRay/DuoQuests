--[[
	TideLook (ModuleScript, client)
	How the season mechanic Tides shows on monsters (Config/Tides, docs/SEASONS.md).

	  TideLook.Apply(model, element, rising)  tints the body toward the element's colour (stronger when the zone is
	                                          rising) and adds the element's aura (particles + light). Call again with
	                                          another element to swap (the Maelstrom turns); element nil clears it.
	  TideLook.Orbs(model, order, size)       four floating orbs round the body, one per element in `order`, each in
	                                          its element's style (the season 2 boss in the arena)
	  TideLook.Focus(model, element)          the orb of the current element swells and glows, the others dim
	  TideLook.Glyph(element) / Color(element) / Name(element)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Config.Tides)

local TideLook = {}

local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local function rgb(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

function TideLook.Color(element)
	local def = element and Config.Elements[element]
	return if def then rgb(def.Color) else Color3.new(1, 1, 1)
end

function TideLook.Glyph(element)
	local def = element and Config.Elements[element]
	return def and def.Glyph or ""
end

function TideLook.Name(element)
	local def = element and Config.Elements[element]
	return def and def.Short or ""
end

-- one particle recipe per element: fire licks upward, storm crackles, frost drifts down, void smoulders dark
local RECIPES = {
	Fire = { Texture = FIRE, Rate = 16, Life = { 0.4, 0.8 }, Speed = { 1.5, 3 }, Size = { 1.3, 0 }, Accel = Vector3.new(0, 5, 0), Light = 0.9, Colors = { { 255, 200, 90 }, { 255, 80, 20 } } },
	Storm = { Texture = SPARK, Rate = 12, Life = { 0.12, 0.3 }, Speed = { 7, 12 }, Size = { 0.7, 0 }, Light = 1, Spread = 180, Colors = { { 220, 240, 255 }, { 90, 160, 255 } } },
	Frost = { Texture = SPARK, Rate = 9, Life = { 1.2, 1.8 }, Speed = { 0.4, 1 }, Size = { 0.45, 0.25 }, Accel = Vector3.new(0, -1.6, 0), Light = 0.7, Spread = 180, Colors = { { 255, 255, 255 }, { 170, 225, 255 } } },
	Void = { Texture = SMOKE, Rate = 11, Life = { 0.8, 1.3 }, Speed = { 0.4, 1 }, Size = { 1.6, 0.2 }, Light = 0, Spread = 180, Colors = { { 120, 40, 200 }, { 20, 0, 40 } }, RotSpeed = 120 },
}

local function emitter(recipe, scale)
	local e = Instance.new("ParticleEmitter")
	e.Name = "TideAura"
	e.Texture = recipe.Texture
	e.Rate = recipe.Rate
	e.Lifetime = NumberRange.new(recipe.Life[1], recipe.Life[2])
	e.Speed = NumberRange.new(recipe.Speed[1], recipe.Speed[2])
	e.Size = NumberSequence.new(recipe.Size[1] * scale, recipe.Size[2] * scale)
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Color = ColorSequence.new(rgb(recipe.Colors[1]), rgb(recipe.Colors[2]))
	e.LightEmission = recipe.Light
	e.SpreadAngle = Vector2.new(recipe.Spread or 25, recipe.Spread or 25)
	e.Acceleration = recipe.Accel or Vector3.zero
	if recipe.RotSpeed then
		e.RotSpeed = NumberRange.new(-recipe.RotSpeed, recipe.RotSpeed)
		e.Rotation = NumberRange.new(0, 360)
	end
	return e
end

local function isEye(p, size)
	return p.Color == Color3.new(0, 0, 0) or (p.Material == Enum.Material.Neon and p.Size.Magnitude < size * 0.2)
end

function TideLook.Apply(model, element, rising)
	if not model then
		return
	end
	-- clear what an earlier call added
	for _, d in ipairs(model:GetDescendants()) do
		if d.Name == "TideAura" then
			d:Destroy()
		elseif d:IsA("BasePart") and d:GetAttribute("TideBase") then
			d.Color = d:GetAttribute("TideBase")
		end
	end
	local def = element and Config.Elements[element]
	if not def then
		return
	end
	local color = rgb(def.Color)
	local _, extent = model:GetBoundingBox()
	local size = math.max(extent.X, extent.Y, extent.Z)
	local amount = if rising then 0.45 else 0.22
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 1 and p.Name ~= "TideOrb" and not isEye(p, size) then
			if p:GetAttribute("TideBase") == nil then
				p:SetAttribute("TideBase", p.Color)
			end
			p.Color = p:GetAttribute("TideBase"):Lerp(color, amount)
		end
	end
	local root = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	if root then
		local recipe = RECIPES[element]
		local aura = emitter(recipe, math.clamp(size / 4, 0.6, 3))
		if not rising then
			aura.Rate = recipe.Rate * 0.5 -- every elemental monster shows its element; a rising one burns brighter
		end
		aura.Parent = root
		local light = Instance.new("PointLight")
		light.Name = "TideAura"
		light.Color = color
		light.Range = size * (if rising then 2.2 else 1.4)
		light.Brightness = if rising then 1.6 else 0.8
		light.Parent = root
	end
end

-- orb styles: a burning orb, a crackling neon orb, an ice orb with drifting snow, a black orb leaking purple smoke
local function styleOrb(orb, element, size)
	local def = Config.Elements[element]
	local color = rgb(def.Color)
	orb.Color = color
	orb.Material = Enum.Material.Neon
	if element == "Fire" then
		local fire = Instance.new("Fire")
		fire.Size = size * 1.4
		fire.Heat = size * 2
		fire.Color = Color3.fromRGB(255, 150, 40)
		fire.SecondaryColor = Color3.fromRGB(255, 60, 10)
		fire.Parent = orb
	elseif element == "Storm" then
		local sparks = emitter(RECIPES.Storm, size / 3)
		sparks.Name = "OrbFx"
		sparks.Parent = orb
	elseif element == "Frost" then
		orb.Material = Enum.Material.Ice
		orb.Transparency = 0.15
		local snow = emitter(RECIPES.Frost, size / 3)
		snow.Name = "OrbFx"
		snow.Parent = orb
	elseif element == "Void" then
		orb.Color = Color3.fromRGB(25, 5, 40)
		orb.Material = Enum.Material.SmoothPlastic
		local smoke = emitter(RECIPES.Void, size / 3)
		smoke.Name = "OrbFx"
		smoke.Parent = orb
	end
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = size * 4
	light.Brightness = 1
	light.Parent = orb
end

function TideLook.Orbs(model, order, size)
	local root = model and (model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart"))
	if not root then
		return
	end
	local cf, extent = model:GetBoundingBox()
	local radius = math.max(extent.X, extent.Z) * 0.65
	size = size or math.max(1, extent.Y * 0.14)
	for index, element in ipairs(order) do
		local angle = (index - 1) * math.pi / 2 + math.pi / 4
		local orb = Instance.new("Part")
		orb.Name = "TideOrb"
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.new(size, size, size)
		orb.Anchored, orb.CanCollide, orb.CanQuery, orb.CanTouch = true, false, false, false
		orb.CFrame = cf * CFrame.new(math.cos(angle) * radius, extent.Y * 0.25, math.sin(angle) * radius)
		orb:SetAttribute("Tide", element)
		orb:SetAttribute("OrbSize", size)
		styleOrb(orb, element, size)
		orb.Parent = model
	end
end

function TideLook.Focus(model, element)
	if not model then
		return
	end
	for _, orb in ipairs(model:GetChildren()) do
		if orb.Name == "TideOrb" then
			local on = orb:GetAttribute("Tide") == element
			local base = orb:GetAttribute("OrbSize") or orb.Size.X
			local center = orb.CFrame
			orb.Size = Vector3.one * base * (if on then 1.6 else 0.8)
			orb.CFrame = center
			for _, fx in ipairs(orb:GetChildren()) do
				if fx:IsA("PointLight") then
					fx.Brightness = if on then 3 else 0.4
				elseif fx:IsA("ParticleEmitter") or fx:IsA("Fire") then
					fx.Enabled = on
				end
			end
		end
	end
end

return TideLook
