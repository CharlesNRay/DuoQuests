--[[
	PetFollower (ModuleScript): your active pet trots behind you around town (flying pets hover, bob and flap).

	  PetFollower.new(getPetIds)    getPetIds() -> list of pet ids (usually one) to follow the local player
	The pets are local models (other players see no pet yet). They hide while a scripted camera is in use: the main menu,
	the boss arena, and any watched battle.
	Movement (2026-12-17): walking pets hop, lean into the step and waddle; standing still they breathe, sway, now and
	then look around or do a happy double hop. Rarity effects come from PetFx.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Models = require(script.Parent.Models)
local PetFx = require(script.Parent.PetFx)

local PetFollower = {}

local function prepare(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	model.PrimaryPart = model:FindFirstChild("Body") or model:FindFirstChildWhichIsA("BasePart")
	-- flying pets: remember each wing's place on the body so it can flap round its inner edge
	local wings = {}
	local pivot = model:GetPivot()
	-- how far the pivot (the body) sits above the model's lowest point: the pet's lowest point stands on the ground
	-- (2026-12-01: pets were placed by their body centre, so long legs sank into the floor: Stormhorn)
	local box, extents = model:GetBoundingBox()
	model:SetAttribute("GroundOffset", pivot.Position.Y - (box.Position.Y - extents.Y / 2))
	for _, d in ipairs(model:GetChildren()) do
		if d:IsA("BasePart") and d.Name == "Wing" then
			table.insert(wings, { Part = d, Rel = pivot:ToObjectSpace(d.CFrame), Side = d:GetAttribute("Side") or 1, Half = d.Size.X / 2 })
		end
	end
	return wings
end

-- Flying pets (Bird, Drake, Wisp: Models.Pet sets the Flies attribute) hover above the ground, drift up and down, tilt
-- into the way they fly and flap their wings: slow and lazy while idle, fast while following you.
local HOVER = 1.3 -- studs above where a walking pet stands (2.4 sat at chest height behind you and blocked the camera)
local function flyPose(pet, moving, t)
	local speed = math.clamp(moving / 16, 0, 1)
	local bob = math.sin(t * (1.6 + speed * 2) + pet.Phase) * (0.35 - speed * 0.15)
	local tilt = CFrame.Angles(math.rad(-12 * speed), 0, math.rad(math.sin(t * 1.3 + pet.Phase) * 6)) -- nose down when flying, a gentle sway
	return Vector3.new(0, HOVER + bob, 0), tilt, speed
end

local function flap(pet, t, speed)
	local base = pet.Model:GetPivot()
	local rate = 6 + speed * 10
	local amp = math.rad(18 + speed * 22)
	for _, wing in ipairs(pet.Wings) do
		local angle = math.sin(t * rate + pet.Phase) * amp
		-- turn round the wing's inner edge (the shoulder), up and down
		wing.Part.CFrame = base * wing.Rel * CFrame.new(-wing.Side * wing.Half, 0, 0) * CFrame.Angles(0, 0, wing.Side * angle) * CFrame.new(wing.Side * wing.Half, 0, 0)
	end
end

-- Walking pets: a hop per step, a lean forward while moving and a side-to-side waddle in time with the hops. Standing
-- still: slow breathing, a gentle sway, and now and then a little act (look round left and right, or a happy double hop).
local function groundPose(pet, t, moving)
	if pet.Trot then
		pet.Act = nil
		pet.NextAct = t + 2 + math.random() * 3
		local phase = t * 11 + pet.Phase
		local hop = math.abs(math.sin(phase)) * 0.5
		local lean = math.rad(-7 * math.clamp(moving / 16, 0, 1))
		local waddle = math.rad(math.sin(phase) * 6)
		local squash = math.rad(math.cos(phase * 2) * 3) -- nose dips as it lands
		return hop, CFrame.Angles(lean + squash, 0, waddle)
	end
	pet.NextAct = pet.NextAct or (t + 3 + math.random() * 4)
	if pet.Act == nil and t >= pet.NextAct then
		pet.Act = { Kind = if math.random() < 0.55 then "Look" else "Hop", Start = t }
	end
	local breathe = math.sin(t * 2 + pet.Phase) * 0.06
	local sway = math.rad(math.sin(t * 1.1 + pet.Phase) * 3)
	local lift, turn, pitch = breathe, 0, math.rad(math.sin(t * 2 + pet.Phase) * 1.5)
	local act = pet.Act
	if act then
		local k = t - act.Start
		if act.Kind == "Look" then -- turn the head-end left, hold, right, hold, back (2.4 s)
			local dur = 2.4
			if k >= dur then
				pet.Act = nil
			else
				local x = k / dur
				turn = math.rad(28) * math.sin(x * math.pi * 2) * math.sin(x * math.pi)
			end
		else -- two quick happy hops (0.8 s)
			local dur = 0.8
			if k >= dur then
				pet.Act = nil
			else
				lift += math.abs(math.sin(k / dur * math.pi * 2)) * 0.9
				pitch += math.rad(-8) * math.abs(math.sin(k / dur * math.pi * 2))
			end
		end
		if pet.Act == nil then
			pet.NextAct = t + 4 + math.random() * 6
		end
	end
	return lift, CFrame.Angles(pitch, turn, sway)
end

function PetFollower.new(getPetIds)
	local self = { Pets = {} }
	local folder = Instance.new("Folder")
	folder.Name = "IdlePartyPets"
	folder.Parent = workspace

	local function sync(ids)
		for i = 1, math.max(#ids, #self.Pets) do
			local want, have = ids[i], self.Pets[i]
			if have and have.Id ~= want then
				have.Model:Destroy()
				self.Pets[i] = nil
				have = nil
			end
			if want and not have then
				local model = PetFx.Apply(Models.Pet(want), want, "Town") -- rarity glow, sparkles, ring, tag (before prepare: it may scale)
				local wings = prepare(model)
				-- a second pet's name tag sits higher: walking sideways the two pets line up and the tags read as one
				-- ("ColCrownling", Studio 2026-12-19)
				local tag = if i > 1 then model:FindFirstChild("PetFxTag", true) else nil
				if tag and tag:IsA("BillboardGui") then
					tag.StudsOffsetWorldSpace += Vector3.new(0, 1.6 * (i - 1), 0)
				end
				model.Parent = folder
				self.Pets[i] = { Id = want, Model = model, Pos = nil, Phase = i * 1.7, Flies = model:GetAttribute("Flies") == true, Wings = wings, Tag = model:FindFirstChild("PetFxTag", true) }
			end
		end
	end

	RunService.Heartbeat:Connect(function(dt)
		local ok, ids = pcall(getPetIds)
		sync(if ok and type(ids) == "table" then ids else {})
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		local hidden = root == nil or (camera ~= nil and camera.CameraType == Enum.CameraType.Scriptable)
		for index, pet in pairs(self.Pets) do
			pet.Model.Parent = if hidden then nil else folder
			if not hidden and pet.Model.PrimaryPart then
				local side = if index % 2 == 1 then 1 else -1
				-- flyers keep further out to the side so they never hang between the camera and you
				local out = if pet.Flies then 3.6 else 2.6
				-- the second pet walks on your other side and a step further back, so two pets never share a spot
				local back = (if pet.Flies then 1.6 else 3.4) + math.floor((index - 1) / 2) * 2 + (if index % 2 == 0 then 1.2 else 0)
				local anchor = root.CFrame * CFrame.new(side * out, 0, back)
				-- the ground under you: below the root by the hip height (R15) or the legs (R6); the pet's lowest point stands on it
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				local drop = if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then humanoid.HipHeight + root.Size.Y / 2 else 3
				local groundY = root.Position.Y - drop + (pet.Model:GetAttribute("GroundOffset") or 0.4)
				local target = Vector3.new(anchor.Position.X, groundY, anchor.Position.Z)
				if pet.Pos == nil or (pet.Pos - target).Magnitude > 40 then
					pet.Pos = target -- first frame, or you teleported
				end
				local before = pet.Pos
				-- follow with a velocity that grows with the gap (none inside a small dead zone) and eases in, so walking
				-- slowly the pet keeps pace at a steady distance instead of stopping and lurching to catch up (it used to
				-- rest until 1.5 studs behind, then dash: jitter, owner 2026-12-06)
				local flat = Vector3.new(target.X - before.X, 0, target.Z - before.Z)
				local gap = flat.Magnitude
				local want = if gap > 0.3 then flat.Unit * math.min((gap - 0.3) * 4.5, 60) else Vector3.zero
				pet.Vel = (pet.Vel or Vector3.zero):Lerp(want, 1 - math.exp(-dt * 7))
				if pet.Vel.Magnitude < 0.05 and gap < 0.3 then
					pet.Vel = Vector3.zero
				end
				local nextPos = before + pet.Vel * dt
				pet.Pos = Vector3.new(nextPos.X, before.Y + (target.Y - before.Y) * (1 - math.exp(-dt * 8)), nextPos.Z)
				local step = Vector3.new(pet.Pos.X - before.X, 0, pet.Pos.Z - before.Z)
				pet.Speed = pet.Vel.Magnitude
				local moving = pet.Speed
				-- trot on/off with a gap between the two speeds, so it does not flicker between hop and idle
				pet.Trot = if pet.Trot then moving > 1.5 else moving > 4
				local t = os.clock()
				-- face the way it walks; standing still, face where you face. Turn smoothly (it used to stare at you,
				-- which spun it round when you walked up close)
				pet.Walks = if pet.Walks then moving > 0.8 else moving > 1.6
				local dir = if pet.Walks and step.Magnitude > 1e-5 then step.Unit else Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
				if dir.Magnitude > 1e-3 then
					local want = math.atan2(-dir.X, -dir.Z)
					local yaw = pet.Yaw or want
					local diff = (want - yaw + math.pi) % (2 * math.pi) - math.pi
					pet.Yaw = yaw + diff * (1 - math.exp(-dt * 6))
				end
				local face = CFrame.Angles(0, pet.Yaw or 0, 0)
				if pet.Flies then
					local lift, tilt, speed = flyPose(pet, moving, t)
					pet.Model:PivotTo(face * tilt + pet.Pos + lift)
					flap(pet, t, speed)
				else
					local lift, pose = groundPose(pet, t, moving)
					pet.Model:PivotTo(face * pose + pet.Pos + Vector3.new(0, lift, 0))
				end
				-- name tags only while the pets stand: walking, two pets line up toward the camera and the tags overlap
				if pet.Tag then
					pet.Tag.Enabled = not pet.Walks
				end
				-- the ring stays flat on the ground under the pet, whatever it does (hops, waddles, flies)
				PetFx.Spin(pet.Model, t, pet.Pos - Vector3.new(0, (pet.Model:GetAttribute("GroundOffset") or 0.4) - 0.05, 0))
			end
		end
	end)
	return self
end

return PetFollower
