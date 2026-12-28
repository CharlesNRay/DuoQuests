--[[
	WishAnim (ModuleScript): the wishing sequence.
	  WishAnim.Play(parent, kind, rows, onDone) -> overlay Frame
	    parent   the Wishing Tree panel (the overlay covers it)
	    kind     "Pet" | "Skill"
	    rows     the wish results ({ Id, Rarity, New?, Upgrade?, Copies?, DupXP? })
	    onDone   called when the player closes it (or it closes itself)

	A star (pets: an egg, 2026-12-28) falls into the tree's light, pulses and shakes (its colour hints at the best thing you got), rings spread,
	then it bursts and the results flip face-up one at a time, rarest last. Rare and better pull a sparkle burst,
	Legendary also flashes gold and shakes the stage. Tap anywhere to skip ahead; tap again to close.

	Sound (Config/Audio Wish*): a falling shimmer, a charge that rises in pitch with the best rarity, a burst, a flip per
	card (plus a ding for Rare, chimes for Epic). Legendary: the music dips, a heartbeat and a drum roll build up, then a
	deep boom and an orchestra hit with choir; a NEW Legendary adds a harp sweep and a fanfare.
]]
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Short = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Util.NumberFormat).Short
local Kit = require(script.Parent.Kit)
local Sound = require(script.Parent.Parent.Sound)
local Icons = require(script.Parent.Icons)
local Abilities = require(Shared.Config.Abilities)
local PetConfig = require(Shared.Config.Pets)

local WishAnim = {}

local RANK = { Common = 1, Rare = 2, Epic = 3, Legendary = 4 }
local WHITE = Color3.fromRGB(255, 255, 255)
local showcase -- defined below Play's helpers

local function tween(inst, time, props, style, direction)
	local t = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- little diamonds that fly out from a point (offsets are pixels from the centre of `stage`)
local function sparkles(stage, cx, cy, color, count, distance, life)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + math.random() * 0.5
		local far = distance * (0.6 + math.random() * 0.6)
		local size = math.random(5, 10)
		local p = Kit.new("Frame", {
			Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45, BorderSizePixel = 0,
			BackgroundColor3 = if i % 3 == 0 then WHITE else color, Position = UDim2.new(0.5, cx, 0.5, cy), ZIndex = 35, Parent = stage,
		})
		tween(p, life, { Position = UDim2.new(0.5, cx + math.cos(angle) * far, 0.5, cy + math.sin(angle) * far), BackgroundTransparency = 1, Rotation = 225, Size = UDim2.fromOffset(2, 2) })
		task.delay(life + 0.05, function()
			p:Destroy()
		end)
	end
end

-- an expanding ring
local function ring(stage, cx, cy, color, size, life)
	local r = Kit.new("Frame", { Size = UDim2.fromOffset(20, 20), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Position = UDim2.new(0.5, cx, 0.5, cy), ZIndex = 33, Parent = stage })
	Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = r })
	local stroke = Kit.new("UIStroke", { Color = color, Thickness = 3, Parent = r })
	tween(r, life, { Size = UDim2.fromOffset(size, size) })
	tween(stroke, life, { Transparency = 1, Thickness = 1 })
	task.delay(life + 0.05, function()
		r:Destroy()
	end)
end

local function look(kind, row)
	if kind == "Pet" then
		return (PetConfig.Defs[row.Id] or {}).DisplayName or row.Id
	end
	return (Abilities[row.Id] or {}).DisplayName or row.Id
end

local function tagText(row)
	if row.New then
		return "NEW!"
	elseif row.Upgrade then
		return "▲ " .. tostring(row.Rarity)
	elseif row.Copies then
		return "+1 copy ★"
	end
	if row.Shard then
		return "+" .. tostring(row.Shards or 1) .. " shard"
	end
	return ("+%s xp"):format(Short(row.DupXP or 0))
end

-- The big pet reveal: rays, the pet's 3D model turning, its name and rarity. Waits until done() is true or 3.5 s.
showcase = function(stage, row, done)
	local Models = require(script.Parent.Parent.Battle.Models)
	local color = Kit.rarityColor(row.Rarity)
	local legend = row.Rarity == "Legendary"
	local box = Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(4, 6, 14), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 41, Parent = stage })
	tween(box, 0.25, { BackgroundTransparency = 0.12 })
	-- light rays: thin wedges round the centre, turning slowly
	local rays = Kit.new("Frame", { Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -14), BackgroundTransparency = 1, ZIndex = 42, Parent = box })
	local count = if legend then 14 else 10
	for i = 1, count do
		local ray = Kit.new("Frame", { Size = UDim2.fromOffset(if legend then 26 else 18, 420), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = (i - 1) * 180 / count, BackgroundColor3 = if i % 2 == 0 and legend then WHITE else color, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 42, Parent = rays })
		Kit.new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) }), Rotation = 90, Parent = ray })
		tween(ray, 0.35, { BackgroundTransparency = if legend then 0.55 else 0.7 })
	end
	local glow = Kit.new("Frame", { Size = UDim2.fromOffset(0, 0), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -14), BackgroundColor3 = color, BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = 42, Parent = box })
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = glow })
	tween(glow, 0.4, { Size = UDim2.fromOffset(150, 150) }, Enum.EasingStyle.Back)
	local holder = Kit.new("Frame", { Size = UDim2.fromOffset(190, 190), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -14), BackgroundTransparency = 1, ZIndex = 43, Parent = box })
	local okView, vp, setYaw = pcall(Models.PetViewport, holder, row.Id)
	if okView and vp then
		vp.ZIndex = 43
		vp.Size = UDim2.fromScale(0.2, 0.2)
		vp.Position = UDim2.fromScale(0.4, 0.4)
		tween(vp, 0.45, { Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0, 0) }, Enum.EasingStyle.Back)
	end
	local def = PetConfig.Defs[row.Id] or {}
	Kit.label({ Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 0.5, 84), Text = def.DisplayName or row.Id, TextSize = 24, Font = Enum.Font.GothamBlack, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 44, Parent = box })
	local sub = string.upper(tostring(row.Rarity)) .. (if row.New then "  ·  NEW!" else "")
	Kit.label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 0.5, 110), Text = sub, TextSize = 15, Font = Enum.Font.GothamBold, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 44, Parent = box })
	local t0 = os.clock()
	local conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - t0
		rays.Rotation = t * (if legend then 22 else 14)
		glow.BackgroundTransparency = 0.55 + math.sin(t * 3) * 0.1
		if okView and setYaw then
			setYaw(t * 1.1)
		end
	end)
	if legend then
		sparkles(box, 0, -14, color, 26, 170, 1.1)
		ring(box, 0, -14, WHITE, 240, 0.8)
	end
	while not done() and os.clock() - t0 < 3.5 do
		task.wait(0.05)
	end
	conn:Disconnect()
	tween(box, 0.2, { BackgroundTransparency = 1 })
	for _, d in ipairs(box:GetDescendants()) do
		if d:IsA("ViewportFrame") then
			tween(d, 0.2, { ImageTransparency = 1 })
		elseif d:IsA("GuiObject") then
			tween(d, 0.2, { BackgroundTransparency = 1 })
			if d:IsA("TextLabel") then
				tween(d, 0.2, { TextTransparency = 1 })
			end
		end
	end
	task.wait(0.2)
	box:Destroy()
end

function WishAnim.Play(parent, kind, rows, onDone)
	local best = "Common"
	for _, row in ipairs(rows) do
		if (RANK[row.Rarity] or 1) > RANK[best] then
			best = row.Rarity
		end
	end
	local bestColor = Kit.rarityColor(best)
	-- the first time a Legendary is found is the big moment: a longer, quieter build-up and a held reveal
	local firstLegend = false
	for _, row in ipairs(rows) do
		if row.Rarity == "Legendary" and row.New then
			firstLegend = true
		end
	end
	-- rarest last, so the best one is the finale
	local order = {}
	for index, row in ipairs(rows) do
		table.insert(order, { Row = row, Index = index })
	end
	table.sort(order, function(a, b)
		local ra, rb = RANK[a.Row.Rarity] or 1, RANK[b.Row.Rarity] or 1
		if ra ~= rb then
			return ra < rb
		end
		return a.Index < b.Index
	end)

	local overlay = Kit.new("Frame", { Name = "WishAnim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = if kind == "Pet" then Color3.fromRGB(6, 20, 18) else Color3.fromRGB(14, 10, 32), BackgroundTransparency = 0.04, BorderSizePixel = 0, ZIndex = 30, ClipsDescendants = true, Active = true, Parent = parent })
	Kit.new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = overlay })
	local stage = Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 31, Parent = overlay })
	local flash = Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 38, Parent = overlay })
	local hint = Kit.label({ Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 1, -26), Text = "Tap to skip", TextSize = 12, TextColor3 = Kit.Colors.Dim, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 39, Parent = overlay })
	local catcher = Kit.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 45, Parent = overlay })

	local skipped, finished, closed = false, false, false
	local held = {} -- long sounds (charge, heartbeat, drum roll) stopped at the burst, on skip and on close
	local function hold(s)
		if s then
			table.insert(held, s)
		end
		return s
	end
	local function stopHeld(fade)
		for _, s in ipairs(held) do
			Sound.Stop(s, fade or 0.25)
		end
		table.clear(held)
	end
	local function pause(seconds)
		if not skipped and overlay.Parent then
			task.wait(seconds)
		end
	end
	local function alive()
		return overlay.Parent ~= nil and not closed
	end
	local function close()
		if closed then
			return
		end
		closed = true
		stopHeld(0.2)
		overlay:Destroy()
		if onDone then
			onDone()
		end
	end
	catcher.Activated:Connect(function()
		if finished then
			close()
		else
			skipped = true
			stopHeld(0.15)
		end
	end)

	task.spawn(function()
		-- 1. a star falls into the light, building up
		local orb = Kit.new("Frame", { Size = UDim2.fromOffset(18, 18), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45, BackgroundColor3 = WHITE, BorderSizePixel = 0, Position = UDim2.new(0.5, 0, -0.1, 0), ZIndex = 34, Parent = stage })
		local glow = Kit.new("UIStroke", { Color = Color3.fromRGB(150, 210, 255), Thickness = 3, Parent = orb })
		local egg = kind == "Pet" -- 2026-12-28: pets hatch from eggs: the falling star is an egg (an oval, upright)
		if egg then
			orb.Rotation = 0
			orb.Size = UDim2.fromOffset(24, 31)
			Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = orb })
		end
		if not skipped then
			Sound.Play("WishFall")
			tween(orb, 0.85, { Position = UDim2.new(0.5, 0, 0.5, -10) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			for i = 1, 8 do
				if skipped or not alive() then
					break
				end
				local trail = Kit.new("Frame", { Size = UDim2.fromOffset(8, 8), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45, BackgroundColor3 = Color3.fromRGB(170, 220, 255), BorderSizePixel = 0, Position = orb.Position + UDim2.fromOffset(math.random(-8, 8), 0), ZIndex = 33, Parent = stage })
				tween(trail, 0.5, { BackgroundTransparency = 1, Size = UDim2.fromOffset(2, 2), Position = trail.Position + UDim2.fromOffset(math.random(-12, 12), 20) })
				task.delay(0.55, function()
					trail:Destroy()
				end)
				pause(0.1)
			end
		end
		if not alive() then
			return
		end
		-- 2. it gathers power: it grows, shakes and its colour moves towards the best result
		orb.Position = UDim2.new(0.5, 0, 0.5, -10)
		if not skipped then
			hold(Sound.Play("WishCharge", { Pitch = 0.85 + 0.1 * RANK[best] }))
			tween(orb, 1.1, { Size = if egg then UDim2.fromOffset(50, 64) else UDim2.fromOffset(58, 58), BackgroundColor3 = bestColor }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween(glow, 1.1, { Color = bestColor, Thickness = 8 })
			for i = 1, 3 do
				ring(stage, 0, -10, bestColor, 150 + i * 40, 0.5)
				for _ = 1, 3 do
					if skipped or not alive() then
						break
					end
					orb.Position = UDim2.new(0.5, math.random(-4, 4), 0.5, -10 + math.random(-4, 4))
					pause(0.06)
				end
				pause(0.1)
			end
		end
		if not alive() then
			return
		end
		-- 2b. first Legendary: everything goes quiet, the light turns gold and slowly beats
		if firstLegend and not skipped then
			local gold = Kit.Colors.Legendary
			Sound.Duck(9, 0.15)
			stopHeld(0.6)
			hold(Sound.Play("WishHeart"))
			hint.Text = "..."
			tween(overlay, 0.6, { BackgroundColor3 = Color3.fromRGB(14, 10, 4) })
			tween(orb, 1.2, { BackgroundColor3 = gold, Size = if egg then UDim2.fromOffset(62, 80) else UDim2.fromOffset(74, 74) })
			tween(glow, 1.2, { Color = gold, Thickness = 12 })
			for beat = 1, 4 do
				if skipped or not alive() then
					break
				end
				ring(stage, 0, -10, gold, 120 + beat * 60, 0.9)
				orb.Position = UDim2.new(0.5, math.random(-2, 2), 0.5, -10 + math.random(-2, 2))
				pause(0.28 - beat * 0.04)
				sparkles(stage, 0, -10, gold, 4 + beat * 2, 40 + beat * 20, 0.8)
				pause(0.55 - beat * 0.08)
			end
			-- one held breath, then a very fast flicker before the burst
			if not skipped then
				hold(Sound.Play("WishDrumRoll"))
			end
			pause(0.6)
			for _ = 1, 6 do
				if skipped or not alive() then
					break
				end
				flash.BackgroundColor3 = gold
				flash.BackgroundTransparency = 0.7
				pause(0.04)
				flash.BackgroundTransparency = 1
				pause(0.04)
			end
			hint.Text = "Tap to skip"
		end
		if not alive() then
			return
		end
		-- 3. burst
		orb:Destroy()
		stopHeld(0.15)
		Sound.Play("WishBurst", { Pitch = 0.9 + 0.05 * RANK[best] })
		if RANK[best] >= 4 then
			Sound.Play("WishBoom")
		end
		flash.BackgroundColor3 = if RANK[best] >= 4 then Kit.Colors.Legendary else WHITE
		flash.BackgroundTransparency = if RANK[best] >= 3 then 0.2 else 0.55
		tween(flash, 0.45, { BackgroundTransparency = 1 })
		ring(stage, 0, -10, bestColor, 260, 0.6)
		sparkles(stage, 0, -10, bestColor, 18 + RANK[best] * 4, 150, 0.8)
		pause(0.35)
		if not alive() then
			return
		end

		-- 4. the results flip face-up one by one
		local n = #order
		local cols = math.min(n, 5)
		local rowsCount = math.ceil(n / cols)
		local big = n == 1
		local cw, ch = if big then 120 else 70, if big then 150 else 92
		local gap = 8
		local totalW = cols * (cw + gap) - gap
		local totalH = rowsCount * (ch + gap) - gap
		hint.Text = "Tap to skip"
		for i, entry in ipairs(order) do
			if not alive() then
				return
			end
			local row = entry.Row
			local rarity = row.Rarity or "Common"
			local color = Kit.rarityColor(rarity)
			local col, rowIndex = (i - 1) % cols, (i - 1) // cols
			local cx = -totalW / 2 + col * (cw + gap) + cw / 2
			local cy = -totalH / 2 + rowIndex * (ch + gap) + ch / 2 - 6
			local card = Kit.new("Frame", { Size = UDim2.fromOffset(cw, ch), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, cx, 0.5, cy - 30), BackgroundColor3 = Color3.fromRGB(34, 38, 60), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 36, Parent = stage })
			Kit.new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = card })
			local stroke = Kit.new("UIStroke", { Color = Kit.Colors.Common, Thickness = 2, Parent = card })
			local back = Kit.label({ Size = UDim2.fromScale(1, 1), Text = "?", TextSize = if big then 56 else 36, Font = Enum.Font.GothamBlack, TextColor3 = Kit.Colors.Dim, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 37, Parent = card })
			-- face (built now, shown after the flip)
			local face = Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 37, Parent = card })
			local icon = cw - 18
			local props = { Size = UDim2.fromOffset(icon, icon), Position = UDim2.fromOffset(9, 8), Tier = rarity }
			if kind == "Pet" then
				Icons.Pet(face, row.Id, props)
			else
				local def = Abilities[row.Id]
				if def then
					Icons.Skill(face, def, props)
				end
			end
			Kit.label({ Size = UDim2.new(1, -4, 0, 14), Position = UDim2.fromOffset(2, ch - 38), Text = look(kind, row), TextSize = if big then 13 else 10, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 38, Parent = face })
			Kit.label({ Size = UDim2.new(1, -4, 0, 16), Position = UDim2.fromOffset(2, ch - 22), Text = tagText(row), TextSize = if big then 13 else 11, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextColor3 = if row.New or row.Upgrade then color else Kit.Colors.Dim, ZIndex = 38, Parent = face })

			-- drop in, then flip
			tween(card, 0.18, { Position = UDim2.new(0.5, cx, 0.5, cy) }, Enum.EasingStyle.Back)
			pause(0.2)
			if alive() and rarity == "Legendary" and row.New and not skipped then
				-- the card trembles face-down with a gold edge before it turns over
				stroke.Color = Kit.Colors.Legendary
				stroke.Thickness = 4
				back.TextColor3 = Kit.Colors.Legendary
				Sound.Duck(7, 0.15)
				hold(Sound.Play("WishDrumRoll"))
				for beat = 1, 3 do
					if skipped or not alive() then
						break
					end
					ring(stage, cx, cy, Kit.Colors.Legendary, cw + 80, 0.7)
					pause(0.45)
				end
				pause(0.35)
			end
			if alive() then
				tween(card, 0.1, { Size = UDim2.fromOffset(0, ch) })
				pause(0.1)
				if alive() then
					stopHeld(0.1)
					Sound.Play("WishFlip")
					if RANK[rarity] == 2 then
						Sound.Play("WishRare")
					elseif RANK[rarity] == 3 then
						Sound.Play("WishEpic")
					elseif RANK[rarity] >= 4 then
						Sound.Play("WishBoom")
						Sound.Play("WishLegendary")
						if row.New then
							Sound.Play("WishHarp")
							Sound.Play("WishFanfare")
						end
					end
					back.Visible = false
					face.Visible = true
					stroke.Color = color
					stroke.Thickness = if RANK[rarity] >= 2 then 3 else 2
					tween(card, 0.22, { Size = UDim2.fromOffset(cw, ch) }, Enum.EasingStyle.Back)
					if RANK[rarity] >= 2 then
						ring(stage, cx, cy, color, cw + 60, 0.5)
						sparkles(stage, cx, cy, color, 6 + RANK[rarity] * 3, 60 + RANK[rarity] * 14, 0.7)
					end
					if RANK[rarity] >= 4 then
						flash.BackgroundColor3 = Kit.Colors.Legendary
						flash.BackgroundTransparency = 0.45
						tween(flash, 0.6, { BackgroundTransparency = 1 })
						if row.New then
							flash.BackgroundTransparency = 0.1
							tween(flash, 1.1, { BackgroundTransparency = 1 })
							sparkles(stage, cx, cy, Kit.Colors.Legendary, 36, 190, 1.2)
							ring(stage, cx, cy, WHITE, cw + 220, 0.9)
							Kit.label({ Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0, 10), Text = "✨  NEW LEGENDARY  ✨", TextSize = 20, Font = Enum.Font.GothamBlack, TextColor3 = Kit.Colors.Legendary, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 40, Parent = stage })
						end
						for _ = 1, if row.New then 10 else 5 do
							if skipped or not alive() then
								break
							end
							stage.Position = UDim2.fromOffset(math.random(-5, 5), math.random(-5, 5))
							pause(0.04)
						end
						stage.Position = UDim2.new()
					end
				end
			end
			pause(if n > 5 then 0.1 else 0.22)
		end
		if not alive() then
			return
		end
		-- 5. pet showcase (2026-12-17): the best Epic or Legendary pet turns slowly in front of spinning light rays, so a
		-- big pull shows the real pet, not only a card. Shown after a skip too when it is NEW; a tap (or 3.5 s) ends it.
		if kind == "Pet" then
			local star = order[#order] and order[#order].Row
			if star and RANK[star.Rarity] and RANK[star.Rarity] >= 3 and (not skipped or star.New) then
				skipped = false
				showcase(stage, star, function()
					return skipped or not alive()
				end)
				if not alive() then
					return
				end
			end
		end
		finished = true
		hint.Text = "Tap to continue"
		hint.TextColor3 = Kit.Colors.Text
		-- closes by itself quickly, so the Wish buttons underneath are never blocked for long (the results stay in the panel)
		task.delay(1.6, function()
			if alive() then
				close()
			end
		end)
	end)

	return overlay
end

return WishAnim
