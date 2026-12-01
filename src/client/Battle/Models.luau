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
	elseif look.Shape == "Lynx" then
		-- Moonlynx (banner Legendary): a long shadow cat, tufted ears, glowing eyes and a crescent moon on its brow
		local accent = Color3.fromRGB(look.Accent[1], look.Accent[2], look.Accent[3])
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.8, s * 0.75, s * 1.5), Color = c, CFrame = CFrame.new(0, s * 0.6, 0) })
		local head = part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.62, s * 0.56, s * 0.6), Color = c, CFrame = root.CFrame * CFrame.new(0, s * 0.3, -s * 0.78) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.14, s * 0.34, s * 0.1), Color = c, CFrame = head.CFrame * CFrame.new(side * s * 0.18, s * 0.34, 0) * CFrame.Angles(0, 0, math.rad(side * -12)) })
			part(model, { Size = Vector3.new(s * 0.05, s * 0.18, s * 0.05), Color = accent, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(side * s * 0.21, s * 0.56, 0) * CFrame.Angles(0, 0, math.rad(side * -12)) })
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.1, s * 0.1, s * 0.06), Color = accent, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(side * s * 0.13, s * 0.04, -s * 0.28) })
			for _, z in ipairs({ -0.5, 0.5 }) do
				part(model, { Size = Vector3.new(s * 0.16, s * 0.42, s * 0.16), Color = c:Lerp(Color3.new(0, 0, 0), 0.25), CFrame = root.CFrame * CFrame.new(side * s * 0.24, -s * 0.36, z * s) })
			end
		end
		part(model, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(s * 0.04, s * 0.16, s * 0.16), Color = accent, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(0, s * 0.2, -s * 0.26) * CFrame.Angles(0, math.rad(90), 0) })
		part(model, { Name = "Tail", Size = Vector3.new(s * 0.14, s * 0.14, s * 0.9), Color = c, CFrame = root.CFrame * CFrame.new(0, s * 0.25, s * 1.05) * CFrame.Angles(math.rad(25), 0, 0) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.2, s * 0.2, s * 0.2), Color = accent, Material = Enum.Material.Neon, CFrame = root.CFrame * CFrame.new(0, s * 0.45, s * 1.45) })
	elseif look.Shape == "Stag" then
		-- Stormhorn (banner Legendary): a pale stag with lightning-blue antlers and hooves
		local accent = Color3.fromRGB(look.Accent[1], look.Accent[2], look.Accent[3])
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.75, s * 0.75, s * 1.4), Color = c, CFrame = CFrame.new(0, s * 0.95, 0) })
		part(model, { Size = Vector3.new(s * 0.26, s * 0.6, s * 0.26), Color = c, CFrame = root.CFrame * CFrame.new(0, s * 0.42, -s * 0.6) * CFrame.Angles(math.rad(-20), 0, 0) })
		local head = part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.4, s * 0.38, s * 0.62), Color = c, CFrame = root.CFrame * CFrame.new(0, s * 0.78, -s * 0.86) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.14, s * 0.12, s * 0.12), Color = Color3.fromRGB(60, 50, 50), CFrame = head.CFrame * CFrame.new(0, -s * 0.04, -s * 0.31) })
		for _, side in ipairs({ -1, 1 }) do
			-- antlers: a main beam and two tines each side, glowing
			local beam = part(model, { Size = Vector3.new(s * 0.06, s * 0.55, s * 0.06), Color = accent, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(side * s * 0.14, s * 0.4, s * 0.06) * CFrame.Angles(math.rad(-15), 0, math.rad(side * -28)) })
			for index, y in ipairs({ 0.05, 0.22 }) do
				part(model, { Size = Vector3.new(s * 0.05, s * 0.24, s * 0.05), Color = accent, Material = Enum.Material.Neon, CFrame = beam.CFrame * CFrame.new(0, y * s, 0) * CFrame.Angles(math.rad(-50 + index * 10), 0, math.rad(side * 40)) * CFrame.new(0, s * 0.1, 0) })
			end
			part(model, { Size = Vector3.new(s * 0.08, s * 0.16, s * 0.04), Color = c, CFrame = head.CFrame * CFrame.new(side * s * 0.2, s * 0.1, s * 0.12) * CFrame.Angles(0, 0, math.rad(side * -60)) })
			for _, z in ipairs({ -0.45, 0.45 }) do
				local leg = part(model, { Size = Vector3.new(s * 0.12, s * 0.62, s * 0.12), Color = c:Lerp(Color3.fromRGB(120, 100, 80), 0.3), CFrame = root.CFrame * CFrame.new(side * s * 0.2, -s * 0.6, z * s) })
				part(model, { Size = Vector3.new(s * 0.14, s * 0.08, s * 0.14), Color = accent, Material = Enum.Material.Neon, CFrame = leg.CFrame * CFrame.new(0, -s * 0.33, 0) })
			end
		end
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.22, s * 0.22, s * 0.18), Color = Color3.new(1, 1, 1), CFrame = root.CFrame * CFrame.new(0, s * 0.15, s * 0.7) })
		eyes(model, head, s * 0.06, s * 0.12, -s * 0.24)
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
