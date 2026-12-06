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
local PetDrafts = require(ReplicatedStorage:WaitForChild("Shared").Config.PetDrafts) -- designed, not in the game yet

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

local function eyes(model, root, offsetY, spread, forward, size)
	size = size or 0.4
	for _, side in ipairs({ -1, 1 }) do
		part(model, {
			Shape = Enum.PartType.Ball, Size = Vector3.new(size, size, size), Color = Color3.new(0, 0, 0),
			CFrame = root.CFrame * CFrame.new(side * spread, offsetY, forward),
		})
	end
end

-- An oval part: a Ball part in Roblox is always a perfect sphere whatever its Size, so a long body built from one came
-- out round and its legs and tail floated apart (Moonlynx, 2026-12-01). A block with a sphere mesh keeps its size.
local function oval(parent, props)
	local p = part(parent, props)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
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
			local arm = part(model, { Name = "Arm", Size = Vector3.new(s * 0.12, s * 0.4, s * 0.12), Color = c:Lerp(Color3.new(0, 0, 0), 0.15), CFrame = CFrame.new(side * s * 0.28, s * 0.55, 0) })
			arm:SetAttribute("Anim", "Arm")
			arm:SetAttribute("Hinge", Vector3.new(0, s * 0.16, 0))
			arm:SetAttribute("Side", side)
		end
		model.PrimaryPart = root
	elseif look.Shape == "Mushroom" then
		local root = part(model, { Name = "Body", Shape = Enum.PartType.Cylinder, Size = Vector3.new(s * 0.5, s * 0.35, s * 0.35), Color = Color3.fromRGB(240, 230, 210), CFrame = CFrame.new(0, s * 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)) })
		local cap = part(model, { Name = "Cap", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.9, s * 0.6, s * 0.9), Color = c, CFrame = CFrame.new(0, s * 0.7, 0) })
		cap:SetAttribute("Anim", "Squish")
		eyes(model, { CFrame = CFrame.new(0, s * 0.3, 0) }, 0, s * 0.08, -s * 0.17, s * 0.1) -- not from the stalk: it is turned 90 degrees, so its offsets went sideways
		model.PrimaryPart = root
	else -- Ball (slimes)
		local root = oval(model, { Name = "Body", Size = Vector3.new(s, s * 0.8, s), Color = c, Transparency = 0.1, Material = Enum.Material.Glass, CFrame = CFrame.new(0, s * 0.4, 0) })
		root:SetAttribute("Anim", "Squish")
		eyes(model, root, s * 0.1, s * 0.15, -s * 0.44, math.max(0.4, s * 0.1))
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

-- A pet's real model in a little 3D window (pet icons, the Wishing Tree banners, the pet detail card), so every picture
-- of a pet matches the pet you get (owner 2026-12-01). yaw turns it (radians); returns the frame and a setYaw function.
function Models.PetViewport(parent, petId, size, position, yaw)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "PetView"
	vp.Size = size or UDim2.fromScale(1, 1)
	vp.Position = position or UDim2.new()
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(185, 185, 195)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-1, -1.5, -0.6)
	vp.Parent = parent
	local model = Models.Pet(petId)
	model.Parent = vp
	local cf, extents = model:GetBoundingBox()
	local centre = cf.Position
	local dist = math.max(extents.Y, extents.X * 0.8, extents.Z * 0.8) * 1.75 -- wide wings should not shrink the pet to a dot
	local camera = Instance.new("Camera")
	camera.FieldOfView = 36
	camera.Parent = vp
	vp.CurrentCamera = camera
	local function setYaw(a)
		-- the camera circles the pet: 0 = a three-quarter view of its front (pets face -Z)
		local angle = math.rad(-38) + (a or 0)
		local offset = Vector3.new(math.sin(angle) * dist, dist * 0.32, -math.cos(angle) * dist)
		camera.CFrame = CFrame.lookAt(centre + offset, centre)
	end
	setYaw(yaw or 0)
	return vp, setYaw
end

function Models.Pet(petId)
	local def = petId and (PetConfig.Defs[petId] or PetDrafts.Defs[petId])
	local look = def and def.Look or { Shape = "Ball", Color = { 255, 180, 90 }, Size = 1.1 }
	local flies = look.Shape == "Bird" or look.Shape == "Drake" or look.Shape == "Wisp" or look.Shape == "Aurora" or look.Shape == "Phoenix" or look.Shape == "Jelly" -- PetFollower: these hover and bob
	local skipNeon = false -- the rebuilt shapes pick their own glowing parts (Glow would turn every part neon)
	local c = Color3.fromRGB(look.Color[1], look.Color[2], look.Color[3])
	local s = look.Size
	local model = Instance.new("Model")
	local root
	if look.Shape == "Cat" then
		-- (2026-12-05) an oval body: a Ball part is always round, so the long body came out a sphere and the tail floated
		root = oval(model, { Name = "Body", Size = Vector3.new(s, s * 0.9, s * 1.2), Color = c, CFrame = CFrame.new(0, s * 0.55, 0) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.22, s * 0.4, s * 0.15), Color = c, CFrame = root.CFrame * CFrame.new(side * s * 0.26, s * 0.45, -s * 0.2) })
		end
		part(model, { Name = "Tail", Size = Vector3.new(s * 0.2, s * 0.2, s * 0.7), Color = c:Lerp(Color3.new(1, 1, 1), 0.5), CFrame = root.CFrame * CFrame.new(0, s * 0.12, s * 0.8) })
		eyes(model, root, s * 0.12, s * 0.2, -s * 0.5, s * 0.16)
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
		eyes(model, root, s * 0.1, s * 0.2, -s * 0.42, s * 0.16)
	elseif look.Shape == "Bird" then
		root = oval(model, { Name = "Body", Size = Vector3.new(s * 0.9, s * 0.9, s), Color = c, CFrame = CFrame.new(0, s * 0.9, 0) })
		for _, side in ipairs({ -1, 1 }) do
			local wing = part(model, { Name = "Wing", Size = Vector3.new(s * 0.7, s * 0.12, s * 0.5), Color = c:Lerp(Color3.new(1, 1, 1), 0.3), CFrame = root.CFrame * CFrame.new(side * s * 0.7, s * 0.1, 0) * CFrame.Angles(0, 0, math.rad(side * 20)) })
			wing:SetAttribute("Side", side) -- PetFollower flaps it
		end
		part(model, { Size = Vector3.new(s * 0.18, s * 0.14, s * 0.3), Color = Color3.fromRGB(255, 160, 60), CFrame = root.CFrame * CFrame.new(0, 0, -s * 0.6) })
		part(model, { Name = "Tail", Size = Vector3.new(s * 0.25, s * 0.1, s * 0.5), Color = c:Lerp(Color3.new(1, 1, 1), 0.3), CFrame = root.CFrame * CFrame.new(0, -s * 0.05, s * 0.62) * CFrame.Angles(math.rad(12), 0, 0) })
		eyes(model, root, s * 0.09, s * 0.18, -s * 0.4, s * 0.14)
	elseif look.Shape == "Turtle" then
		-- (2026-12-05 fix) the shell was a Ball part (always round, 0.8 wide), so the head, eyes and side spikes floated
		-- in the air; now an oval shell, a head on a short neck, four stubby legs and spikes down the middle
		local skin = c:Lerp(Color3.fromRGB(200, 190, 120), 0.5)
		root = oval(model, { Name = "Body", Size = Vector3.new(s * 1.1, s * 0.7, s * 1.3), Color = c, CFrame = CFrame.new(0, s * 0.45, 0) })
		oval(model, { Size = Vector3.new(s * 1.16, s * 0.2, s * 1.36), Color = c:Lerp(Color3.new(0, 0, 0), 0.25), CFrame = CFrame.new(0, s * 0.33, 0) })
		local head = oval(model, { Size = Vector3.new(s * 0.42, s * 0.38, s * 0.48), Color = skin, CFrame = CFrame.new(0, s * 0.5, -s * 0.74) })
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				oval(model, { Size = Vector3.new(s * 0.26, s * 0.3, s * 0.26), Color = skin, CFrame = CFrame.new(x * s * 0.36, s * 0.15, z * s * 0.38) })
			end
		end
		if look.Spikes then
			for index = 1, 4 do
				part(model, { Size = Vector3.new(s * 0.1, s * 0.3, s * 0.1), Color = Color3.fromRGB(230, 220, 190), CFrame = CFrame.new(0, s * 0.82, (index - 2.5) * s * 0.26) * CFrame.Angles(math.rad(-15), 0, 0) })
			end
		end
		eyes(model, head, s * 0.06, s * 0.1, -s * 0.18, s * 0.09)
	elseif look.Shape == "Golem" then
		root = part(model, { Name = "Body", Size = Vector3.new(s * 0.9, s * 0.8, s * 0.7), Color = c, Material = Enum.Material.Slate, CFrame = CFrame.new(0, s * 0.7, 0) })
		part(model, { Size = Vector3.new(s * 0.6, s * 0.5, s * 0.55), Color = c:Lerp(Color3.new(1, 1, 1), 0.1), Material = Enum.Material.Slate, CFrame = root.CFrame * CFrame.new(0, s * 0.62, -s * 0.05) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.28, s * 0.6, s * 0.28), Color = c:Lerp(Color3.new(0, 0, 0), 0.2), Material = Enum.Material.Slate, CFrame = root.CFrame * CFrame.new(side * s * 0.58, -s * 0.05, 0) })
			part(model, { Size = Vector3.new(s * 0.3, s * 0.4, s * 0.3), Color = c:Lerp(Color3.new(0, 0, 0), 0.2), Material = Enum.Material.Slate, CFrame = root.CFrame * CFrame.new(side * s * 0.25, -s * 0.6, 0) })
			part(model, { Size = Vector3.new(s * 0.1, s * 0.1, s * 0.08), Color = Color3.fromRGB(150, 255, 150), Material = Enum.Material.Neon, CFrame = root.CFrame * CFrame.new(side * s * 0.12, s * 0.66, -s * 0.34) })
		end
	elseif look.Shape == "Drake" then
		-- (2026-12-01 rebuild) a proper little dragon: oval body (a Ball part is always round, so ovals are meshes),
		-- neck, horned head with a snout, two flapping wings, a tapering tail with a flame at the tip
		skipNeon = true
		local dark = c:Lerp(Color3.new(0, 0, 0), 0.3)
		local belly = c:Lerp(Color3.fromRGB(255, 210, 120), 0.55)
		root = oval(model, { Name = "Body", Size = Vector3.new(s * 0.7, s * 0.62, s * 1.15), Color = c, CFrame = CFrame.new(0, s * 0.9, 0) })
		oval(model, { Size = Vector3.new(s * 0.5, s * 0.4, s * 0.85), Color = belly, CFrame = root.CFrame * CFrame.new(0, -s * 0.14, -s * 0.05) })
		local neck = oval(model, { Size = Vector3.new(s * 0.3, s * 0.55, s * 0.3), Color = c, CFrame = root.CFrame * CFrame.new(0, s * 0.3, -s * 0.5) * CFrame.Angles(math.rad(35), 0, 0) })
		local head = oval(model, { Size = Vector3.new(s * 0.42, s * 0.38, s * 0.5), Color = c, CFrame = neck.CFrame * CFrame.Angles(math.rad(-35), 0, 0) * CFrame.new(0, s * 0.3, -s * 0.12) })
		oval(model, { Size = Vector3.new(s * 0.26, s * 0.2, s * 0.3), Color = c, CFrame = head.CFrame * CFrame.new(0, -s * 0.06, -s * 0.3) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.045, s * 0.22, s * 0.045), Color = dark:Lerp(Color3.new(0, 0, 0), 0.4), CFrame = head.CFrame * CFrame.new(side * s * 0.11, s * 0.2, s * 0.14) * CFrame.Angles(math.rad(-50), 0, math.rad(side * -12)) })
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.045, s * 0.045, s * 0.045), Color = Color3.fromRGB(255, 220, 70), Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(side * s * 0.13, s * 0.06, -s * 0.17) })
			-- the wing: a wide, thin membrane (PetFollower flaps parts named Wing round their inner edge)
			-- (2026-12-06, owner: wings at a weird angle, barely connected) hinged at the shoulder, inside the body's top,
			-- swept back a little and raised: the inner edge sits in the back, the tip out to the side
			local shoulder = root.CFrame * CFrame.new(side * s * 0.18, s * 0.2, -s * 0.08) * CFrame.Angles(0, math.rad(-side * 14), math.rad(side * 18))
			local wing = part(model, { Name = "Wing", Size = Vector3.new(s * 0.95, s * 0.04, s * 0.5), Color = dark, CFrame = shoulder * CFrame.new(side * s * 0.475, 0, s * 0.06) })
			wing:SetAttribute("Side", side)
			-- the wing's arm along the front edge (same inner edge, so it flaps with the membrane) and a claw at its tip
			local bone = part(model, { Name = "Wing", Size = Vector3.new(s * 0.95, s * 0.08, s * 0.08), Color = c, CFrame = shoulder * CFrame.new(side * s * 0.475, s * 0.02, -s * 0.17) })
			bone:SetAttribute("Side", side)
		end
		local seg = root.CFrame * CFrame.new(0, 0, s * 0.32) -- (2026-12-05) 0.55 left a gap between body and tail
		for i, w in ipairs({ 0.3, 0.22, 0.15 }) do
			seg = seg * CFrame.new(0, -s * 0.04, s * 0.28) * CFrame.Angles(math.rad(-8), 0, 0)
			oval(model, { Size = Vector3.new(s * w, s * w, s * 0.38), Color = if i == 3 then dark else c, CFrame = seg })
		end
		-- flame at the tip (orange round a yellow core) and spikes down the back
		oval(model, { Size = Vector3.new(s * 0.16, s * 0.16, s * 0.24), Color = Color3.fromRGB(255, 120, 30), Material = Enum.Material.Neon, Transparency = 0.15, CFrame = seg * CFrame.new(0, 0, s * 0.24) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.08, s * 0.08, s * 0.08), Color = Color3.fromRGB(255, 230, 120), Material = Enum.Material.Neon, CFrame = seg * CFrame.new(0, 0, s * 0.24) })
		for i = 0, 3 do
			part(model, { Size = Vector3.new(s * 0.03, s * 0.12, s * 0.12), Color = dark, CFrame = root.CFrame * CFrame.new(0, s * 0.31 - i * s * 0.02, -s * 0.25 + i * s * 0.22) * CFrame.Angles(math.rad(45), 0, 0) })
		end
	elseif look.Shape == "Aurora" then
		-- Aurora (2026-12-01 rebuild): a spirit of the northern lights: a bright core, a soft glow, and two crossed halos
		-- of beads in aurora colours (green, teal, violet)
		skipNeon = true
		root = part(model, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.5, s * 0.5, s * 0.5), Color = Color3.fromRGB(220, 255, 240), Material = Enum.Material.Neon, CFrame = CFrame.new(0, s * 1.0, 0) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.85, s * 0.85, s * 0.85), Color = Color3.fromRGB(60, 220, 170), Material = Enum.Material.Neon, Transparency = 0.75, CFrame = root.CFrame })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 1.3, s * 1.3, s * 1.3), Color = c, Material = Enum.Material.Neon, Transparency = 0.9, CFrame = root.CFrame })
		local colours = { Color3.fromRGB(40, 220, 120), Color3.fromRGB(30, 170, 255), Color3.fromRGB(160, 80, 255) } -- solid, saturated: neon beads washed out to white
		for ring = 1, 2 do
			local tilt = root.CFrame * CFrame.Angles(math.rad(if ring == 1 then 70 else -70), math.rad(if ring == 1 then 20 else -20), 0)
			for i = 1, 10 do
				local a = (i / 10) * math.pi * 2
				part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.1, s * 0.1, s * 0.1), Color = colours[(i + ring) % 3 + 1], Material = Enum.Material.Glass, CFrame = tilt * CFrame.new(math.cos(a) * s * 0.6, 0, math.sin(a) * s * 0.6) }):SetAttribute("Loose", true) -- a floating halo
			end
		end
		for i, x in ipairs({ -0.18, 0, 0.18 }) do -- three trailing wisps under it
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * (0.16 - i * 0.03), s * (0.16 - i * 0.03), s * (0.16 - i * 0.03)), Color = colours[i], Material = Enum.Material.Glass, Transparency = 0.1, CFrame = root.CFrame * CFrame.new(s * x, -s * (0.35 + i * 0.1), s * 0.15) }):SetAttribute("Loose", true)
		end
	elseif look.Shape == "Lynx" then
		-- Moonlynx (banner Legendary, 2026-12-01 rebuild): built standing on y = 0 from ovals, so it looks the same in the
		-- banner and following you. A long shadow cat, tufted ears, glowing eyes and a crescent on its brow.
		skipNeon = true
		local accent = Color3.fromRGB(look.Accent[1], look.Accent[2], look.Accent[3])
		local legColor = c:Lerp(Color3.new(0, 0, 0), 0.25)
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				oval(model, { Size = Vector3.new(s * 0.16, s * 0.56, s * 0.16), Color = legColor, CFrame = CFrame.new(x * s * 0.13, s * 0.28, z * s * 0.3) })
			end
		end
		root = oval(model, { Name = "Body", Size = Vector3.new(s * 0.48, s * 0.42, s * 0.95), Color = c, CFrame = CFrame.new(0, s * 0.55, 0) })
		local head = oval(model, { Size = Vector3.new(s * 0.42, s * 0.38, s * 0.4), Color = c, CFrame = CFrame.new(0, s * 0.78, -s * 0.52) })
		oval(model, { Size = Vector3.new(s * 0.2, s * 0.14, s * 0.16), Color = c:Lerp(Color3.new(1, 1, 1), 0.2), CFrame = head.CFrame * CFrame.new(0, -s * 0.07, -s * 0.18) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.09, s * 0.14, s * 0.04), Color = c, CFrame = head.CFrame * CFrame.new(side * s * 0.12, s * 0.21, 0) * CFrame.Angles(0, 0, math.rad(side * -18)) })
			part(model, { Size = Vector3.new(s * 0.025, s * 0.07, s * 0.025), Color = accent, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(side * s * 0.14, s * 0.31, 0) * CFrame.Angles(0, 0, math.rad(side * -18)) })
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.05, s * 0.05, s * 0.05), Color = accent, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(side * s * 0.09, s * 0.04, -s * 0.18) })
		end
		part(model, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(s * 0.02, s * 0.06, s * 0.06), Color = accent, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(0, s * 0.14, -s * 0.18) * CFrame.Angles(0, math.rad(90), 0) })
		-- the tail rises from the top of the rump (2026-12-05: it hung in the air behind the body)
		local tailFrom, tailTo = Vector3.new(0, s * 0.62, s * 0.36), Vector3.new(0, s * 0.95, s * 0.86)
		oval(model, { Name = "Tail", Size = Vector3.new(s * 0.1, s * 0.1, (tailTo - tailFrom).Magnitude + s * 0.08), Color = c, CFrame = CFrame.lookAt((tailFrom + tailTo) / 2, tailTo) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.09, s * 0.09, s * 0.09), Color = accent, Material = Enum.Material.Neon, CFrame = CFrame.new(tailTo + (tailTo - tailFrom).Unit * s * 0.04) })
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = accent, 6, 0.8
		light.Parent = head
	elseif look.Shape == "Stag" then
		-- Stormhorn (banner Legendary, 2026-12-01 rebuild): stands on y = 0; legs, oval body, neck, head, glowing antlers
		skipNeon = true
		local accent = Color3.fromRGB(look.Accent[1], look.Accent[2], look.Accent[3])
		local legColor = c:Lerp(Color3.fromRGB(120, 100, 80), 0.35)
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				oval(model, { Size = Vector3.new(s * 0.12, s * 0.74, s * 0.12), Color = legColor, CFrame = CFrame.new(x * s * 0.12, s * 0.37, z * s * 0.28) })
				part(model, { Size = Vector3.new(s * 0.13, s * 0.06, s * 0.15), Color = accent, Material = Enum.Material.Neon, CFrame = CFrame.new(x * s * 0.12, s * 0.03, z * s * 0.28) })
			end
		end
		root = oval(model, { Name = "Body", Size = Vector3.new(s * 0.5, s * 0.48, s * 1.0), Color = c, CFrame = CFrame.new(0, s * 0.82, 0) })
		oval(model, { Size = Vector3.new(s * 0.36, s * 0.36, s * 0.3), Color = Color3.new(1, 1, 1), CFrame = CFrame.new(0, s * 0.85, -s * 0.36) })
		oval(model, { Size = Vector3.new(s * 0.2, s * 0.5, s * 0.2), Color = c, CFrame = CFrame.new(0, s * 1.1, -s * 0.45) * CFrame.Angles(math.rad(-25), 0, 0) })
		local head = oval(model, { Size = Vector3.new(s * 0.28, s * 0.26, s * 0.46), Color = c, CFrame = CFrame.new(0, s * 1.34, -s * 0.6) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.1, s * 0.1, s * 0.1), Color = Color3.fromRGB(60, 50, 50), CFrame = head.CFrame * CFrame.new(0, -s * 0.03, -s * 0.24) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.06, s * 0.06, s * 0.06), Color = Color3.new(0, 0, 0), CFrame = head.CFrame * CFrame.new(side * s * 0.11, s * 0.05, -s * 0.1) })
			part(model, { Size = Vector3.new(s * 0.07, s * 0.15, s * 0.03), Color = c, CFrame = head.CFrame * CFrame.new(side * s * 0.17, s * 0.1, s * 0.12) * CFrame.Angles(0, 0, math.rad(side * -55)) })
			local beam = part(model, { Size = Vector3.new(s * 0.05, s * 0.45, s * 0.05), Color = accent, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(side * s * 0.1, s * 0.32, s * 0.08) * CFrame.Angles(math.rad(-10), 0, math.rad(side * -25)) })
			for index, y in ipairs({ -0.05, 0.12 }) do
				part(model, { Size = Vector3.new(s * 0.04, s * 0.2, s * 0.04), Color = accent, Material = Enum.Material.Neon, CFrame = beam.CFrame * CFrame.new(0, y * s, 0) * CFrame.Angles(math.rad(-40 + index * 10), 0, math.rad(side * 35)) * CFrame.new(0, s * 0.09, 0) })
			end
		end
		oval(model, { Size = Vector3.new(s * 0.14, s * 0.14, s * 0.12), Color = Color3.new(1, 1, 1), CFrame = CFrame.new(0, s * 0.92, s * 0.5) })
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = accent, 7, 0.8
		light.Parent = head
	elseif look.Shape == "Kitsune" then
		-- Kitsune (draft, 2026-12-06): a pale fox standing on y = 0, pointed ears and snout, three tails fanned up behind
		-- with a foxfire at each tip
		skipNeon = true
		local accent = Color3.fromRGB(look.Accent[1], look.Accent[2], look.Accent[3])
		local paw = c:Lerp(Color3.fromRGB(60, 50, 50), 0.5)
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				oval(model, { Size = Vector3.new(s * 0.14, s * 0.5, s * 0.14), Color = paw, CFrame = CFrame.new(x * s * 0.12, s * 0.25, z * s * 0.26) })
			end
		end
		root = oval(model, { Name = "Body", Size = Vector3.new(s * 0.44, s * 0.4, s * 0.86), Color = c, CFrame = CFrame.new(0, s * 0.54, 0) })
		local head = oval(model, { Size = Vector3.new(s * 0.4, s * 0.36, s * 0.38), Color = c, CFrame = CFrame.new(0, s * 0.78, -s * 0.46) })
		oval(model, { Size = Vector3.new(s * 0.16, s * 0.14, s * 0.26), Color = c, CFrame = head.CFrame * CFrame.new(0, -s * 0.06, -s * 0.2) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.06, s * 0.06, s * 0.06), Color = Color3.fromRGB(40, 30, 30), CFrame = head.CFrame * CFrame.new(0, -s * 0.05, -s * 0.33) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.1, s * 0.2, s * 0.05), Color = c, CFrame = head.CFrame * CFrame.new(side * s * 0.11, s * 0.2, 0) * CFrame.Angles(0, 0, math.rad(side * -15)) })
			part(model, { Size = Vector3.new(s * 0.05, s * 0.1, s * 0.03), Color = accent, CFrame = head.CFrame * CFrame.new(side * s * 0.12, s * 0.24, -s * 0.02) * CFrame.Angles(0, 0, math.rad(side * -15)) })
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.06, s * 0.06, s * 0.06), Color = Color3.fromRGB(40, 30, 30), CFrame = head.CFrame * CFrame.new(side * s * 0.09, s * 0.04, -s * 0.16) })
		end
		local tailFrom = Vector3.new(0, s * 0.6, s * 0.36)
		for _, lean in ipairs({ -1, 0, 1 }) do
			local tailTo = Vector3.new(lean * s * 0.32, s * (1.05 - math.abs(lean) * 0.08), s * 0.82)
			oval(model, { Name = "Tail", Size = Vector3.new(s * 0.14, s * 0.14, (tailTo - tailFrom).Magnitude + s * 0.1), Color = c, CFrame = CFrame.lookAt((tailFrom + tailTo) / 2, tailTo) })
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.13, s * 0.13, s * 0.13), Color = accent, Material = Enum.Material.Neon, CFrame = CFrame.new(tailTo + (tailTo - tailFrom).Unit * s * 0.05) })
		end
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = accent, 6, 0.8
		light.Parent = root
	elseif look.Shape == "Phoenix" then
		-- Cinderwing (draft, 2026-12-06): a phoenix chick; oval body, round head with a beak and a flame crest, wings
		-- hinged at the shoulders (flapped by PetFollower), three long tail plumes with glowing tips
		skipNeon = true
		local accent = Color3.fromRGB(look.Accent[1], look.Accent[2], look.Accent[3])
		local deep = c:Lerp(Color3.fromRGB(200, 40, 20), 0.5)
		root = oval(model, { Name = "Body", Size = Vector3.new(s * 0.56, s * 0.56, s * 0.8), Color = c, CFrame = CFrame.new(0, s * 0.9, 0) })
		oval(model, { Size = Vector3.new(s * 0.4, s * 0.36, s * 0.5), Color = accent, CFrame = root.CFrame * CFrame.new(0, -s * 0.1, -s * 0.12) })
		local head = oval(model, { Size = Vector3.new(s * 0.38, s * 0.36, s * 0.38), Color = c, CFrame = root.CFrame * CFrame.new(0, s * 0.3, -s * 0.3) })
		part(model, { Size = Vector3.new(s * 0.1, s * 0.08, s * 0.16), Color = Color3.fromRGB(255, 200, 60), CFrame = head.CFrame * CFrame.new(0, -s * 0.04, -s * 0.22) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.06, s * 0.06, s * 0.06), Color = Color3.fromRGB(30, 20, 20), CFrame = head.CFrame * CFrame.new(side * s * 0.1, s * 0.04, -s * 0.14) })
		end
		for i, lean in ipairs({ -1, 0, 1 }) do
			part(model, { Size = Vector3.new(s * 0.04, s * (0.2 - math.abs(lean) * 0.05), s * 0.06), Color = if i == 2 then accent else deep, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(0, s * 0.2, s * 0.02 + lean * s * 0.06) * CFrame.Angles(math.rad(lean * 25), 0, 0) })
		end
		for _, side in ipairs({ -1, 1 }) do
			local shoulder = root.CFrame * CFrame.new(side * s * 0.16, s * 0.16, -s * 0.06) * CFrame.Angles(0, math.rad(-side * 12), math.rad(side * 16))
			local wing = part(model, { Name = "Wing", Size = Vector3.new(s * 0.8, s * 0.05, s * 0.42), Color = deep, CFrame = shoulder * CFrame.new(side * s * 0.4, 0, s * 0.04) })
			wing:SetAttribute("Side", side)
			local tip = part(model, { Name = "Wing", Size = Vector3.new(s * 0.8, s * 0.06, s * 0.1), Color = accent, Material = Enum.Material.Neon, CFrame = shoulder * CFrame.new(side * s * 0.4, 0, s * 0.22) })
			tip:SetAttribute("Side", side)
		end
		local tailFrom = (root.CFrame * CFrame.new(0, -s * 0.02, s * 0.3)).Position
		for _, lean in ipairs({ -1, 0, 1 }) do
			local tailTo = tailFrom + Vector3.new(lean * s * 0.22, -s * 0.18, s * 0.72)
			oval(model, { Name = "Tail", Size = Vector3.new(s * 0.08, s * 0.05, (tailTo - tailFrom).Magnitude + s * 0.06), Color = deep, CFrame = CFrame.lookAt((tailFrom + tailTo) / 2, tailTo) })
			oval(model, { Size = Vector3.new(s * 0.14, s * 0.05, s * 0.2), Color = accent, Material = Enum.Material.Neon, CFrame = CFrame.lookAt(tailTo, tailTo + (tailTo - tailFrom)) })
		end
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = accent, 8, 0.9
		light.Parent = root
	elseif look.Shape == "Pup" then
		-- Packmaster (draft, 2026-12-06): a sturdy wolf pup on y = 0 with a glowing collar and a curled-up tail
		skipNeon = true
		local accent = Color3.fromRGB(look.Accent[1], look.Accent[2], look.Accent[3])
		local light = c:Lerp(Color3.new(1, 1, 1), 0.45)
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				oval(model, { Size = Vector3.new(s * 0.16, s * 0.42, s * 0.16), Color = c, CFrame = CFrame.new(x * s * 0.14, s * 0.21, z * s * 0.24) })
			end
		end
		root = oval(model, { Name = "Body", Size = Vector3.new(s * 0.5, s * 0.44, s * 0.78), Color = c, CFrame = CFrame.new(0, s * 0.5, 0) })
		oval(model, { Size = Vector3.new(s * 0.34, s * 0.3, s * 0.5), Color = light, CFrame = root.CFrame * CFrame.new(0, -s * 0.08, -s * 0.06) })
		local head = oval(model, { Size = Vector3.new(s * 0.44, s * 0.4, s * 0.42), Color = c, CFrame = CFrame.new(0, s * 0.78, -s * 0.4) })
		oval(model, { Size = Vector3.new(s * 0.22, s * 0.17, s * 0.24), Color = light, CFrame = head.CFrame * CFrame.new(0, -s * 0.07, -s * 0.2) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.07, s * 0.07, s * 0.07), Color = Color3.fromRGB(30, 25, 25), CFrame = head.CFrame * CFrame.new(0, -s * 0.03, -s * 0.32) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Size = Vector3.new(s * 0.11, s * 0.17, s * 0.06), Color = c, CFrame = head.CFrame * CFrame.new(side * s * 0.13, s * 0.21, s * 0.02) * CFrame.Angles(0, 0, math.rad(side * -12)) })
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.07, s * 0.07, s * 0.07), Color = accent, Material = Enum.Material.Neon, CFrame = head.CFrame * CFrame.new(side * s * 0.1, s * 0.05, -s * 0.17) })
		end
		-- the collar: a flat ring of beads round the neck, half inside the head and body
		for i = 0, 7 do
			local a = i * math.pi / 4
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.08, s * 0.08, s * 0.08), Color = accent, Material = Enum.Material.Neon, CFrame = CFrame.new(math.cos(a) * s * 0.16, s * 0.64 + math.sin(a) * s * 0.05, -s * 0.28 + math.sin(a) * s * 0.1) })
		end
		local tailFrom, tailTo = Vector3.new(0, s * 0.6, s * 0.34), Vector3.new(0, s * 0.92, s * 0.58)
		oval(model, { Name = "Tail", Size = Vector3.new(s * 0.14, s * 0.14, (tailTo - tailFrom).Magnitude + s * 0.1), Color = c, CFrame = CFrame.lookAt((tailFrom + tailTo) / 2, tailTo) })
		oval(model, { Size = Vector3.new(s * 0.12, s * 0.12, s * 0.12), Color = light, CFrame = CFrame.new(tailTo) })
	elseif look.Shape == "Jelly" then
		-- Glimmerjelly (draft, 2026-12-06): a floating jellyfish; a see-through bell with a glowing core, a frilled rim and
		-- six tentacles that start inside the bell
		skipNeon = true
		local accent = Color3.fromRGB(look.Accent[1], look.Accent[2], look.Accent[3])
		root = oval(model, { Name = "Body", Size = Vector3.new(s * 0.9, s * 0.6, s * 0.9), Color = c, Material = Enum.Material.Glass, Transparency = 0.25, CFrame = CFrame.new(0, s * 1.05, 0) })
		part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.34, s * 0.34, s * 0.34), Color = accent, Material = Enum.Material.Neon, Transparency = 0.2, CFrame = root.CFrame * CFrame.new(0, s * 0.02, 0) })
		oval(model, { Size = Vector3.new(s * 0.94, s * 0.12, s * 0.94), Color = c:Lerp(Color3.new(1, 1, 1), 0.3), Transparency = 0.2, CFrame = root.CFrame * CFrame.new(0, -s * 0.16, 0) })
		for _, side in ipairs({ -1, 1 }) do
			part(model, { Shape = Enum.PartType.Ball, Size = Vector3.new(s * 0.08, s * 0.08, s * 0.08), Color = Color3.fromRGB(30, 20, 50), CFrame = root.CFrame * CFrame.new(side * s * 0.13, s * 0.04, -s * 0.41) })
		end
		for i = 0, 5 do
			local a = i * math.pi / 3 + math.pi / 6
			local x, z = math.cos(a) * s * 0.24, math.sin(a) * s * 0.24
			local len = s * (0.62 + (i % 2) * 0.16)
			oval(model, { Size = Vector3.new(s * 0.07, len, s * 0.07), Color = if i % 2 == 0 then accent else c, Material = if i % 2 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic, Transparency = 0.15, CFrame = root.CFrame * CFrame.new(x, -s * 0.14 - len / 2, z) })
		end
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = accent, 8, 0.9
		light.Parent = root
	else
		root = oval(model, { Name = "Body", Size = Vector3.new(s, s * 0.9, s), Color = c, CFrame = CFrame.new(0, s * 0.55, 0) })
		eyes(model, root, s * 0.1, s * 0.2, -s * 0.44, s * 0.16)
	end
	if look.Glow then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d ~= root and not skipNeon then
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
