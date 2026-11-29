--[[
	Models (ModuleScript): builds the 3D bodies used in battle.
	  Models.Hero(classId, look?) simple placeholder body (swapped for the player's
	                              real avatar when it loads, see Actor)
	  Models.Enemy(defId)         monster from simple shapes, looks in Config/Enemies
	  Models.Pet(petId)           small companion, looks from Config/Pets (nil = default)
	Every model is anchored, non-colliding, with a PrimaryPart. Placeholder
	shapes only: real assets replace these later without changing callers.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Enemies = require(ReplicatedStorage:WaitForChild("Shared").Config.Enemies)
local Minions = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Minions)
local PetConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.Pets)

local Creatures = require(script.Parent.Creatures)

local Models = {}

local CLASS_COLORS = {
	Warrior = Color3.fromRGB(214, 106, 80),
	Cleric = Color3.fromRGB(240, 220, 130),
	Mage = Color3.fromRGB(130, 130, 240),
	Ranger = Color3.fromRGB(110, 190, 100),
	Rogue = Color3.fromRGB(150, 110, 200),
	Summoner = Color3.fromRGB(100, 215, 195),
}

local function part(parent, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		p[key] = value
	end
	p.Parent = parent
	return p
end

local function eyes(model, root, offsetY, spread, forward)
	for _, side in ipairs({ -1, 1 }) do
		part(model, {
			Shape = Enum.PartType.Ball, Size = Vector3.new(0.4, 0.4, 0.4), Color = Color3.new(0, 0, 0),
			CFrame = root.CFrame * CFrame.new(side * spread, offsetY, forward),
		})
	end
end

-- look (optional) = { Skin, Hair, Outfit } as Color3: the character creator's choices
function Models.Hero(classId, look)
	local model = Instance.new("Model")
	local outfit = look and look.Outfit or CLASS_COLORS[classId] or Color3.fromRGB(200, 200, 200)
	local skin = look and look.Skin or Color3.fromRGB(245, 214, 180)
	local root = part(model, { Name = "Body", Size = Vector3.new(2, 2.4, 1), Color = outfit, CFrame = CFrame.new(0, 3, 0) })
	part(model, { Name = "Head", Shape = Enum.PartType.Ball, Size = Vector3.new(1.4, 1.4, 1.4), Color = skin, CFrame = CFrame.new(0, 4.8, 0) })
	part(model, { Name = "Legs", Size = Vector3.new(1.6, 1.8, 0.9), Color = look and outfit:Lerp(Color3.new(0, 0, 0), 0.45) or Color3.fromRGB(70, 74, 96), CFrame = CFrame.new(0, 1.0, 0) })
	if look then
		part(model, { Name = "Hair", Size = Vector3.new(1.5, 0.55, 1.5), Color = look.Hair, CFrame = CFrame.new(0, 5.4, 0) })
	end
	model.PrimaryPart = root
	return model
end

-- how a monster attacks: Look.Attack, else by body shape
local ATTACK_BY_SHAPE = { Beast = "Pounce", Bat = "Bite", Spider = "Bite", Skeleton = "Lunge", Elemental = "Cast", Golem = "Slam", Frog = "Pounce", Scorpion = "Bite", Crab = "Lunge", Wraith = "Cast", Bird = "Pounce", Serpent = "Bite", Ball = "Pounce", Mushroom = "Spin", Biped = "Lunge" }
function Models.AttackStyle(defId)
	local def = Enemies[defId] or Minions[defId]
	local look = def and def.Look
	return look and (look.Attack or ATTACK_BY_SHAPE[look.Shape]) or "Lunge"
end

-- optional look extras for any enemy (stage 101-200 monsters use them): Material ("Neon", "Glass", "Ice", "Foil"...)
-- and Transparency on the body (eyes stay as they are), Glow = { r, g, b } adds a light
local function finish(model, look)
	if not (look.Material or look.Transparency or look.Glow) then
		return model
	end
	local okMat, material = pcall(function()
		return look.Material and Enum.Material[look.Material]
	end)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 1 then
			local isEye = p.Color == Color3.new(0, 0, 0) or p.Material == Enum.Material.Neon and p.Size.Magnitude < (look.Size or 4) * 0.2
			if not isEye then
				if okMat and material then
					p.Material = material
				end
				if look.Transparency then
					p.Transparency = math.max(p.Transparency, look.Transparency)
				end
			end
		end
	end
	if look.Glow and model.PrimaryPart then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(look.Glow[1], look.Glow[2], look.Glow[3])
		light.Range = (look.Size or 4) * 2.2
		light.Brightness = 1.4
		light.Parent = model.PrimaryPart
	end
	return model
end

function Models.Enemy(defId)
	local def = Enemies[defId] or Minions[defId]
	local look = (def and def.Look) or { Shape = "Ball", Color = { 200, 80, 80 }, Size = 3 }
	local built = Creatures.Build(look)
	if built then
		return finish(built, look)
	end
	local c = Color3.fromRGB(look.Color[1], look.Color[2], look.Color[3])
	local s = look.Size
	local model = Instance.new("Model")

	if look.Shape == "Biped" then
		local root = part(model, { Name = "Body", Size = Vector3.new(s * 0.45, s * 0.5, s * 0.3), Color = c, CFrame = CFrame.new(0, s * 0.55, 0) })
		part(model, { Name = "Head", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.4, s * 0.4, s * 0.4), Color = c, CFrame = CFrame.new(0, s * 0.95, 0) })
		part(model, { Name = "Legs", Size = Vector3.new(s * 0.35, s * 0.3, s * 0.25), Color = c:Lerp(Color3.new(0, 0, 0), 0.4), CFrame = CFrame.new(0, s * 0.15, 0) })
		eyes(model, root, s * 0.4, s * 0.09, -s * 0.18)
		for _, side in ipairs({ -1, 1 }) do
			local arm = part(model, { Name = "Arm", Size = Vector3.new(s * 0.12, s * 0.4, s * 0.12), Color = c:Lerp(Color3.new(0, 0, 0), 0.15), CFrame = CFrame.new(side * s * 0.3, s * 0.55, 0) })
			arm:SetAttribute("Anim", "Arm")
			arm:SetAttribute("Hinge", Vector3.new(0, s * 0.16, 0))
			arm:SetAttribute("Side", side)
		end
		model.PrimaryPart = root
	elseif look.Shape == "Mushroom" then
		local root = part(model, { Name = "Body", Shape = Enum.PartType.Cylinder, Size = Vector3.new(s * 0.5, s * 0.35, s * 0.35), Color = Color3.fromRGB(240, 230, 210), CFrame = CFrame.new(0, s * 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)) })
		local cap = part(model, { Name = "Cap", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.9, s * 0.6, s * 0.9), Color = c, CFrame = CFrame.new(0, s * 0.7, 0) })
		cap:SetAttribute("Anim", "Squish")
		eyes(model, root, s * 0.25, s * 0.08, -s * 0.18)
		model.PrimaryPart = root
	else -- Ball (slimes)
		local root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s, s * 0.8, s), Color = c, Transparency = 0.1, Material = Enum.Material.Glass, CFrame = CFrame.new(0, s * 0.4, 0) })
		root:SetAttribute("Anim", "Squish")
		eyes(model, root, s * 0.1, s * 0.15, -s * 0.42)
		model.PrimaryPart = root
		if look.Crown then -- a little gold crown (welded so it squishes along)
			local crown = part(model, { Name = "Crown", Shape = Enum.PartType.Cylinder, Size = Vector3.new(s * 0.14, s * 0.32, s * 0.32), Color = Color3.fromRGB(255, 205, 70), Material = Enum.Material.Foil, CFrame = CFrame.new(0, s * 0.84, 0) * CFrame.Angles(0, 0, math.rad(90)) })
			for i = 0, 4 do
				local a = i * math.pi * 2 / 5
				part(model, { Name = "CrownPoint", Size = Vector3.new(s * 0.05, s * 0.1, s * 0.05), Color = Color3.fromRGB(255, 205, 70), Material = Enum.Material.Foil, CFrame = CFrame.new(math.cos(a) * s * 0.13, s * 0.95, math.sin(a) * s * 0.13) })
			end
			for _, p in ipairs(model:GetChildren()) do
				if p:IsA("BasePart") and p ~= root and (p.Name == "Crown" or p.Name == "CrownPoint") then
					local weld = Instance.new("WeldConstraint")
					weld.Part0, weld.Part1 = root, p
					weld.Parent = p
				end
			end
		end
		if look.Rainbow then -- the body shifts through the rainbow, with a glowing core and sparkles
			local core = part(model, { Name = "Core", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.5, s * 0.4, s * 0.5), Color = Color3.new(1, 1, 1), Material = Enum.Material.Neon, Transparency = 0.35, CanCollide = false, CFrame = CFrame.new(0, s * 0.4, 0) })
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = root, core
			weld.Parent = core
			local sparkles = Instance.new("Sparkles")
			sparkles.Parent = root
			local conn, placed
			conn = game:GetService("RunService").Heartbeat:Connect(function()
				if root:IsDescendantOf(workspace) then
					placed = true
				elseif placed then -- it was in the world and is gone now
					conn:Disconnect()
					return
				end
				local hue = (os.clock() * 0.15) % 1
				root.Color = Color3.fromHSV(hue, 0.55, 1)
				core.Color = Color3.fromHSV((hue + 0.5) % 1, 0.35, 1)
			end)
			model.Destroying:Connect(function()
				conn:Disconnect()
			end)
		end
	end
	return finish(model, look)
end

function Models.Pet(petId)
	local def = petId and PetConfig.Defs[petId]
	local look = def and def.Look or { Shape = "Ball", Color = { 255, 180, 90 }, Size = 1.1 }
	local flies = look.Shape == "Bird" or look.Shape == "Drake" or look.Shape == "Wisp" -- PetFollower: these hover and bob
	local c = Color3.fromRGB(look.Color[1], look.Color[2], look.Color[3])
	local s = look.Size
	local model = Instance.new("Model")
	local root
	if look.Shape == "Cat" then
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s, s * 0.9, s * 1.2), Color = c, CFrame = CFrame.new(0, s * 0.55, 0) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.22, s * 0.4, s * 0.15), Color = c, CFrame = root.CFrame * CFrame.new(side * s * 0.28, s * 0.5, -s * 0.2) })
		end
		part(model, { Name = "Tail", Size = Vector3.new(s * 0.2, s * 0.2, s * 0.8), Color = c:Lerp(Color3.new(1, 1, 1), 0.5), CFrame = root.CFrame * CFrame.new(0, s * 0.1, s * 0.9) })
		eyes(model, root, s * 0.12, s * 0.2, -s * 0.5)
	elseif look.Shape == "Wisp" then
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.8, s * 0.8, s * 0.8), Color = c, Material = Enum.Material.Neon, Transparency = 0.2, CFrame = CFrame.new(0, s * 1.2, 0) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 1.3, s * 1.3, s * 1.3), Color = c, Material = Enum.Material.Neon, Transparency = 0.8, CFrame = root.CFrame })
	elseif look.Shape == "Bunny" then
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s, s * 0.95, s), Color = c, CFrame = CFrame.new(0, s * 0.55, 0) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.2, s * 0.8, s * 0.14), Color = c, CFrame = root.CFrame * CFrame.new(side * s * 0.22, s * 0.85, 0) * CFrame.Angles(0, 0, math.rad(side * -8)) })
			part(model, { Size = Vector3.new(s * 0.1, s * 0.55, s * 0.05), Color = Color3.fromRGB(255, 180, 200), CFrame = root.CFrame * CFrame.new(side * s * 0.22, s * 0.85, -s * 0.06) * CFrame.Angles(0, 0, math.rad(side * -8)) })
		end
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.3, s * 0.3, s * 0.3), Color = Color3.new(1, 1, 1), CFrame = root.CFrame * CFrame.new(0, -s * 0.1, s * 0.5) })
		eyes(model, root, s * 0.1, s * 0.2, -s * 0.45)
	elseif look.Shape == "Bird" then
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.9, s * 0.9, s), Color = c, CFrame = CFrame.new(0, s * 0.9, 0) })
		for _, side in ipairs({ -1, 1 }) do
			local wing = part(model, { Name = "Wing", Size = Vector3.new(s * 0.7, s * 0.12, s * 0.5), Color = c:Lerp(Color3.new(1, 1, 1), 0.3), CFrame = root.CFrame * CFrame.new(side * s * 0.7, s * 0.1, 0) * CFrame.Angles(0, 0, math.rad(side * 20)) })
			wing:SetAttribute("Side", side) -- PetFollower flaps it
		end
		part(model, { Size = Vector3.new(s * 0.18, s * 0.14, s * 0.3), Color = Color3.fromRGB(255, 160, 60), CFrame = root.CFrame * CFrame.new(0, 0, -s * 0.6) })
		part(model, { Size = Vector3.new(s * 0.25, s * 0.1, s * 0.5), Color = c:Lerp(Color3.new(1, 1, 1), 0.3), CFrame = root.CFrame * CFrame.new(0, -s * 0.1, s * 0.75) })
		eyes(model, root, s * 0.09, s * 0.18, -s * 0.42)
	elseif look.Shape == "Turtle" then
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 1.2, s * 0.8, s * 1.4), Color = c, CFrame = CFrame.new(0, s * 0.55, 0) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.5, s * 0.45, s * 0.5), Color = c:Lerp(Color3.fromRGB(200, 190, 120), 0.5), CFrame = root.CFrame * CFrame.new(0, s * 0.05, -s * 0.8) })
		if look.Spikes then
			for index = 1, 5 do
				part(model, { Size = Vector3.new(s * 0.12, s * 0.4, s * 0.12), Color = Color3.fromRGB(230, 220, 190), CFrame = root.CFrame * CFrame.new((index - 3) * s * 0.22, s * 0.45, 0) })
			end
		end
		eyes(model, root, s * 0.08, s * 0.1, -s * 0.9)
	elseif look.Shape == "Golem" then
		root = part(model, { Name = "Body", Size = Vector3.new(s * 0.9, s * 0.8, s * 0.7), Color = c, Material = Enum.Material.Slate, CFrame = CFrame.new(0, s * 0.7, 0) })
		part(model, { Size = Vector3.new(s * 0.6, s * 0.5, s * 0.55), Color = c:Lerp(Color3.new(1, 1, 1), 0.1), Material = Enum.Material.Slate, CFrame = root.CFrame * CFrame.new(0, s * 0.62, -s * 0.05) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.28, s * 0.6, s * 0.28), Color = c:Lerp(Color3.new(0, 0, 0), 0.2), Material = Enum.Material.Slate, CFrame = root.CFrame * CFrame.new(side * s * 0.62, -s * 0.05, 0) })
			part(model, { Size = Vector3.new(s * 0.3, s * 0.4, s * 0.3), Color = c:Lerp(Color3.new(0, 0, 0), 0.2), Material = Enum.Material.Slate, CFrame = root.CFrame * CFrame.new(side * s * 0.25, -s * 0.6, 0) })
			part(model, { Size = Vector3.new(s * 0.1, s * 0.1, s * 0.08), Color = Color3.fromRGB(150, 255, 150), Material = Enum.Material.Neon, CFrame = root.CFrame * CFrame.new(side * s * 0.12, s * 0.66, -s * 0.34) })
		end
	elseif look.Shape == "Drake" then
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.9, s * 0.9, s * 1.5), Color = c, CFrame = CFrame.new(0, s * 0.9, 0) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.6, s * 0.55, s * 0.7), Color = c, CFrame = root.CFrame * CFrame.new(0, s * 0.35, -s * 0.9) })
		for _, side in ipairs({ -1, 1 }) do
			local wing = part(model, { Name = "Wing", Size = Vector3.new(s * 1.2, s * 0.08, s * 0.8), Color = c:Lerp(Color3.new(0, 0, 0), 0.25), CFrame = root.CFrame * CFrame.new(side * s * 0.9, s * 0.4, s * 0.1) * CFrame.Angles(0, math.rad(side * 15), math.rad(side * 25)) })
			wing:SetAttribute("Side", side)
			part(model, { Size = Vector3.new(s * 0.1, s * 0.3, s * 0.1), Color = Color3.fromRGB(240, 230, 200), CFrame = root.CFrame * CFrame.new(side * s * 0.2, s * 0.75, -s * 1.05) })
		end
		part(model, { Size = Vector3.new(s * 0.2, s * 0.2, s * 1.1), Color = c, CFrame = root.CFrame * CFrame.new(0, -s * 0.1, s * 1.2) })
		eyes(model, root, s * 0.07, s * 0.2, -s * 1.15)
	else
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s, s * 0.9, s), Color = c, CFrame = CFrame.new(0, s * 0.55, 0) })
		eyes(model, root, s * 0.1, s * 0.2, -s * 0.45)
	end
	if look.Glow then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d ~= root then
				d.Material = Enum.Material.Neon
			end
		end
		local glow = Instance.new("PointLight")
		glow.Color = c
		glow.Range = 10
		glow.Parent = root
	end
	model.PrimaryPart = root
	if flies then
		model:SetAttribute("Flies", true)
	end
	return model
end

return Models
