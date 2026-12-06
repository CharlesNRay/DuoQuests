--[[
	TalentScreen (ModuleScript): class talent trees (state.Player.Talents = Shared/Talents.Status; Config/TalentTrees).
	The class tree (left) and the path tree (right), 6 rows x 3 columns each, and an info pane for the selected talent.
	Click a talent: a point in it (or select a choice); right click: a point back. The info pane has the same buttons
	(touch) and the two options of a choice. Rows open at GateEvery points in the rows above; the path tree after
	PathAt points in the class tree. Prototype: branding/mockups/talent_tree_v2.html.

	  TalentScreen.Talents(container, state, call, extra)    extra.TalentSel = the selected node id,
	                                                          extra.ParagonView = the Paragon page (state.Player.ParagonInfo)
	Paragon (2026-12-06): levels past the cap, a point each, spent on Attack / Health / Defense (Shared/Paragon).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Kit = require(script.Parent.Kit)
local IconLooks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("IconLooks"))
local C = Kit.Colors
local Short = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("NumberFormat")).Short

local TalentScreen = {}

local GOLD = Color3.fromRGB(242, 193, 78)
local LOCKED = Color3.fromRGB(60, 66, 84)
local SAMPLE = Color3.fromRGB(20, 24, 34)

local function rgb(t, fallback)
	return if t then Color3.fromRGB(t[1], t[2], t[3]) else fallback
end

local function lookOf(id)
	return IconLooks.Skills[id] or IconLooks.Passives[id] or IconLooks.Statuses[id]
end

-- the talent's picture (uploaded image, or its glyph until one exists)
local function icon(parent, id, props)
	local look = lookOf(id)
	if look and look.Image then
		local img = Kit.new("ImageLabel", { Image = look.Image, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop, Parent = parent })
		for k, v in pairs(props or {}) do
			img[k] = v
		end
		return img
	end
	return Kit.label({ Text = look and look.Glyph or "★", TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = parent })
end

local function findNode(info, id)
	for _, t in ipairs({ info.ClassTree, info.PathTree }) do
		for _, n in ipairs(t and t.Nodes or {}) do
			if n.Id == id then
				return n, t
			end
		end
	end
	return nil
end

local function kindText(n)
	if n.Kind == "Stat" then
		return ("Talent · %d rank%s"):format(n.Max, if n.Max == 1 then "" else "s")
	elseif n.Kind == "Skill" then
		return "Skill upgrade"
	elseif n.Kind == "Choice" then
		return "Choice · pick one"
	end
	return "Capstone · pick one"
end

-- one tree: nodes on a 3 x 6 grid with lines from each talent to the one it needs
local function drawTree(parent, tree, info, call, extra, redraw, rows)
	local color = rgb(tree.Color, C.Accent)
	local box = Kit.frame({ Size = parent.Size, Position = parent.Position, BackgroundColor3 = C.Panel, Parent = parent.Parent })
	parent:Destroy()
	Kit.new("UIStroke", { Color = color, Thickness = 1, Transparency = 0.5, Parent = box })
	Kit.label({ Size = UDim2.new(1, -12, 0, 18), Position = UDim2.fromOffset(8, 2), Text = string.upper(tree.Name), TextSize = 13, Font = Enum.Font.GothamBlack, TextColor3 = color, Parent = box })
	local cap = 0
	for _, n in ipairs(tree.Nodes) do
		cap += n.Max
	end
	Kit.label({ Size = UDim2.new(0, 70, 0, 18), Position = UDim2.new(1, -76, 0, 2), Text = ("%d / %d"):format(tree.Spent, cap), TextSize = 11, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Right, Parent = box })
	local area = Kit.frame({ Size = UDim2.new(1, -4, 1, -32), Position = UDim2.fromOffset(2, 20), BackgroundTransparency = 1, NoCorner = true, Parent = box })
	local GUTTER = 22
	local function cx(col)
		return UDim.new((col + 0.5) / 3, GUTTER * (1 - (col + 0.5) / 3))
	end
	local function cy(row)
		return (row - 0.5) / rows
	end
	-- row gates: the points the rows above need
	for r = 1, rows do
		local need = (r - 1) * (info.GateEvery or 5)
		local have = 0
		for _, n in ipairs(tree.Nodes) do
			if n.Row < r then
				have += n.Rank
			end
		end
		Kit.label({ Size = UDim2.new(0, GUTTER, 0, 14), Position = UDim2.new(0, 0, cy(r), -7), Text = (if have >= need then "" else "🔒") .. tostring(need), TextSize = 9, Font = Enum.Font.GothamBold, TextColor3 = if have >= need then C.Dim else LOCKED, TextXAlignment = Enum.TextXAlignment.Center, Parent = area })
	end
	local byId = {}
	for _, n in ipairs(tree.Nodes) do
		byId[n.Id] = n
	end
	-- lines (drawn first, under the tiles): straight down, or down-across-down
	for _, n in ipairs(tree.Nodes) do
		local p = n.Parent and byId[n.Parent]
		if p then
			local lit = p.Rank > 0
			local col = if lit then (if n.Rank > 0 then GOLD else color) else LOCKED
			local function seg(x1, y1, x2, y2)
				local f = Kit.frame({ BackgroundColor3 = col, NoCorner = true, BorderSizePixel = 0, ZIndex = 1, Parent = area })
				if x1.Scale == x2.Scale and x1.Offset == x2.Offset then
					f.Size = UDim2.new(0, 2, y2 - y1, 0)
					f.Position = UDim2.new(x1.Scale, x1.Offset - 1, y1, 0)
				else
					local left, right = if x1.Scale < x2.Scale then x1 else x2, if x1.Scale < x2.Scale then x2 else x1
					f.Size = UDim2.new(right.Scale - left.Scale, right.Offset - left.Offset + 2, 0, 2)
					f.Position = UDim2.new(left.Scale, left.Offset - 1, y1, -1)
				end
			end
			local ax, bx = cx(p.Col), cx(n.Col)
			local ay, by = cy(p.Row), cy(n.Row)
			if p.Col == n.Col then
				seg(ax, ay, bx, by)
			else
				local mid = (ay + by) / 2
				seg(ax, ay, ax, mid)
				seg(ax, mid, bx, mid)
				seg(bx, mid, bx, by)
			end
		end
	end
	-- tiles
	for _, n in ipairs(tree.Nodes) do
		local size = if n.Kind == "Capstone" then 34 else 28
		local tile = Kit.new("TextButton", {
			Name = n.Id, Text = "", AutoButtonColor = false, BackgroundColor3 = SAMPLE, BorderSizePixel = 0, ZIndex = 3,
			Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(cx(n.Col).Scale, cx(n.Col).Offset, cy(n.Row), -5), Parent = area,
		})
		Kit.new("UICorner", { CornerRadius = if n.Kind == "Stat" then UDim.new(0.5, 0) elseif n.Kind == "Skill" then UDim.new(0, 6) else UDim.new(0.3, 0), Parent = tile })
		local stroke = if n.State == "max" then GOLD elseif n.State == "some" then C.Good elseif n.State == "open" then color else LOCKED
		Kit.new("UIStroke", { Color = stroke, Thickness = if n.Kind == "Choice" or n.Kind == "Capstone" then 3 else 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = tile })
		if extra.TalentSel == n.Id then
			Kit.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1, Transparency = 0.2, Parent = Kit.frame({ Size = UDim2.new(1, 6, 1, 6), Position = UDim2.fromOffset(-3, -3), BackgroundTransparency = 1, ZIndex = 2, Parent = tile }) })
		end
		local pic = icon(tile, n.Icon)
		pic.ZIndex = 3
		Kit.new("UICorner", { CornerRadius = if n.Kind == "Stat" then UDim.new(0.5, 0) else UDim.new(0, 5), Parent = pic })
		if n.State == "locked" then
			if pic:IsA("ImageLabel") then
				pic.ImageTransparency = 0.65
			elseif pic:IsA("TextLabel") then
				pic.TextTransparency = 0.6
			end
		end
		Kit.label({
			Size = UDim2.fromOffset(28, 11), Position = UDim2.new(1, -14, 1, -6), BackgroundTransparency = 0.1, BackgroundColor3 = Color3.fromRGB(10, 12, 18),
			Text = ("%d/%d"):format(n.Rank, n.Max), TextSize = 9, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4,
			TextColor3 = if n.State == "max" then GOLD elseif n.State == "some" then C.Good else C.Dim, Parent = tile,
		})
		Kit.label({
			Size = UDim2.new(0, 76, 0, 11), Position = UDim2.new(0.5, -38, 1, 3), Text = n.Name, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = if n.State == "locked" then LOCKED else C.Dim, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4, Parent = tile,
		})
		Kit.Hover(tile, function()
			local lines = { ("<b>%s</b>  %s"):format(n.Name, kindText(n)) }
			if n.Options then
				for i, o in ipairs(n.Options) do
					table.insert(lines, ("%s%s: %s"):format(if n.Pick == i then "✓ " else "", o.Name, o.Text))
				end
			else
				if n.Now then table.insert(lines, Kit.tint("Now: " .. n.Now, C.Good)) end
				if n.Next then table.insert(lines, (if n.Rank > 0 then "Next: " else "") .. n.Next) end
			end
			if n.Why then table.insert(lines, Kit.tint(n.Why, C.Bad)) end
			return table.concat(lines, "\n")
		end)
		tile.Activated:Connect(function()
			extra.TalentSel = n.Id
			if n.Options then
				redraw() -- a choice opens in the info pane
			elseif n.Rank < n.Max and not n.Why then
				call("SpendTalent", n.Id)
			else
				redraw()
			end
		end)
		tile.MouseButton2Click:Connect(function()
			extra.TalentSel = n.Id
			call("RemoveTalent", n.Id)
		end)
	end
	return box
end

local function drawInfo(pane, info, call, extra)
	local n = extra.TalentSel and findNode(info, extra.TalentSel)
	if not n then
		Kit.label({ Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(8, 8), Text = "Talents", TextSize = 15, Font = Enum.Font.GothamBlack, Parent = pane })
		Kit.label({
			Size = UDim2.new(1, -16, 1, -36), Position = UDim2.fromOffset(8, 30), TextYAlignment = Enum.TextYAlignment.Top, TextSize = 12, TextColor3 = C.Dim,
			Text = ("Click a talent to spend a point, right click to take one back. Rows open every %d points; your path tree opens after %d points in the class tree.\n\nCircle: a stat. Square: upgrades one of your skills. Gold rim: pick one of two (swap any time).\n\nReset is free."):format(info.GateEvery or 5, info.PathAt or 20),
			Parent = pane,
		})
		return
	end
	local head = Kit.frame({ Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = SAMPLE, Parent = pane })
	icon(head, n.Icon)
	Kit.label({ Size = UDim2.new(1, -56, 0, 18), Position = UDim2.fromOffset(48, 6), Text = n.Name, TextSize = 14, Font = Enum.Font.GothamBlack, TextScaled = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = pane })
	Kit.label({ Size = UDim2.new(1, -56, 0, 14), Position = UDim2.fromOffset(48, 24), Text = kindText(n) .. ("  ·  %d/%d"):format(n.Rank, n.Max), TextSize = 10, TextColor3 = C.Dim, Parent = pane })
	local y = 48
	local function line(text, color, h)
		Kit.label({ Size = UDim2.new(1, -16, 0, h or 30), Position = UDim2.fromOffset(8, y), Text = text, TextSize = 12, TextColor3 = color or C.Text, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Parent = pane })
		y += (h or 30) + 2
	end
	if n.Options then
		for i, o in ipairs(n.Options) do
			local picked = n.Pick == i
			local b = Kit.button({ Size = UDim2.new(1, -16, 0, 58), Position = UDim2.fromOffset(8, y), Text = "", BackgroundColor3 = if picked then Color3.fromRGB(70, 62, 30) else C.PanelLight, Parent = pane }, function()
				call("SpendTalent", n.Id, i)
			end)
			if picked then
				Kit.new("UIStroke", { Color = GOLD, Thickness = 2, Parent = b })
			end
			local ic = Kit.frame({ Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(6, 6), BackgroundColor3 = SAMPLE, Parent = b })
			icon(ic, o.Icon)
			Kit.label({ Size = UDim2.new(1, -40, 0, 14), Position = UDim2.fromOffset(36, 4), Text = (if picked then "✓ " else "") .. o.Name, TextSize = 12, Font = Enum.Font.GothamBold, Parent = b })
			Kit.label({ Size = UDim2.new(1, -40, 0, 34), Position = UDim2.fromOffset(36, 20), Text = o.Text, TextSize = 11, TextColor3 = C.Dim, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Parent = b })
			y += 62
		end
		line(if n.Rank > 0 then "Click the other option to swap (free)." else "Click an option to take it (1 point).", C.Dim, 30)
	else
		if n.Now then line("Now: " .. n.Now, C.Good) end
		if n.Next then line((if n.Rank > 0 then "Next: " else "Rank 1: ") .. n.Next) end
		if n.Rank >= n.Max then line("Maxed.", GOLD, 16) end
	end
	if n.Why then line(n.Why, C.Bad) end
	if not n.Options and n.Rank < n.Max then
		local can = not n.Why and info.Free > 0
		Kit.button({ Size = UDim2.new(0.5, -12, 0, 28), Position = UDim2.new(0, 8, 1, -36), Text = "+1", BackgroundColor3 = if can then C.Accent else C.Panel, TextColor3 = if can then Color3.fromRGB(30, 24, 10) else C.Dim, Parent = pane }, function()
			call("SpendTalent", n.Id)
		end)
	end
	if n.Rank > 0 then
		Kit.button({ Size = UDim2.new(0.5, -12, 0, 28), Position = UDim2.new(0.5, 4, 1, -36), Text = "-1", BackgroundColor3 = C.Panel, Parent = pane }, function()
			call("RemoveTalent", n.Id)
		end)
	end
end

local function pct(v)
	local p = v * 100
	return if p >= 10 then ("%.0f%%"):format(p) else ("%.1f%%"):format(p)
end

-- the Paragon page: level, XP bar and what a point does on the left, a row per stat on the right
local function drawParagon(body, p, call)
	local left = Kit.frame({ Size = UDim2.new(0.4, -4, 1, 0), BackgroundColor3 = C.Panel, Parent = body })
	Kit.new("UIStroke", { Color = GOLD, Thickness = 1, Transparency = 0.4, Parent = left })
	Kit.label({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 8), Text = "ASCENSION", TextSize = 13, Font = Enum.Font.GothamBlack, TextColor3 = GOLD, Parent = left })
	Kit.label({ Size = UDim2.new(1, -16, 0, 44), Position = UDim2.fromOffset(8, 24), Text = tostring(p.Level), TextSize = 40, Font = Enum.Font.GothamBlack, TextColor3 = C.Text, Parent = left })
	local bar = Kit.frame({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 74), BackgroundColor3 = C.Bg, Parent = left })
	local frac = math.clamp((p.XP or 0) / math.max(p.Need or 1, 1), 0, 1)
	Kit.frame({ Size = UDim2.fromScale(frac, 1), BackgroundColor3 = GOLD, Parent = bar })
	Kit.label({ Size = UDim2.fromScale(1, 1), Text = ("%s / %s XP"):format(Short(p.XP or 0), Short(p.Need or 0)), TextSize = 10, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3, Parent = bar })
	local text
	if not p.Open then
		text = ("🔒 Ascension opens at level %d, with your advanced subclass.\n\nFrom then on your XP also fills Ascension levels, and past the level cap it all goes there. Every Ascension level is a point to spend on Attack, Health or Defense, with no cap."):format(p.OpenLevel or 120)
	else
		text = ("Every Ascension level is one point, with no cap.\n\nA spent point: +%s to its stat.\nA point left unspent: +%s to Attack, Health and Defense each.\n\nReset is free."):format(pct(p.PerPoint or 0), pct(p.Unspent or 0))
	end
	Kit.label({ Size = UDim2.new(1, -16, 1, -104), Position = UDim2.fromOffset(8, 98), Text = text, TextSize = 12, TextColor3 = C.Dim, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Parent = left })

	local right = Kit.frame({ Size = UDim2.new(0.6, -4, 1, 0), Position = UDim2.new(0.4, 4, 0, 0), BackgroundTransparency = 1, NoCorner = true, Parent = body })
	local n = #(p.Stats or {})
	for i, st in ipairs(p.Stats or {}) do
		local spent = (p.Spent and p.Spent[st.Id]) or 0
		local bonus = spent * (p.PerPoint or 0) + (p.Free or 0) * (p.Unspent or 0)
		local row = Kit.frame({ Size = UDim2.new(1, 0, 1 / n, -6), Position = UDim2.new(0, 0, (i - 1) / n, 0), BackgroundColor3 = C.Panel, Parent = right })
		Kit.label({ Size = UDim2.fromOffset(44, 44), Position = UDim2.new(0, 8, 0.5, -22), Text = st.Glyph, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Parent = row })
		Kit.label({ Size = UDim2.new(1, -250, 0, 20), Position = UDim2.new(0, 60, 0.5, -20), Text = st.Name, TextSize = 16, Font = Enum.Font.GothamBlack, Parent = row })
		Kit.label({ Size = UDim2.new(1, -250, 0, 16), Position = UDim2.new(0, 60, 0.5, 2), Text = ("%d point%s  ·  +%s"):format(spent, if spent == 1 then "" else "s", pct(bonus)), TextSize = 12, TextColor3 = if bonus > 0 then C.Good else C.Dim, Parent = row })
		local can = p.Open and (p.Free or 0) > 0
		for j, b in ipairs({ { "+1", 1 }, { "+10", 10 }, { "All", math.max(1, p.Free or 0) } }) do
			Kit.button({ Size = UDim2.fromOffset(54, 30), Position = UDim2.new(1, -8 - (4 - j) * 60 + 6, 0.5, -15), Text = b[1], TextSize = 13,
				BackgroundColor3 = if can then C.Accent else C.Panel, TextColor3 = if can then Color3.fromRGB(30, 24, 10) else C.Dim, Parent = row }, function()
				if can then
					call("SpendParagon", st.Id, b[2])
				end
			end)
		end
	end
end

function TalentScreen.Talents(container, state, call, extra)
	extra = extra or {}
	Kit.clear(container)
	local info = state.Player.Talents
	if not info or not info.ClassTree then
		Kit.label({ Size = UDim2.new(1, 0, 0, 30), Text = "Loading...", TextColor3 = C.Dim, Parent = container })
		return
	end
	local function redraw()
		TalentScreen.Talents(container, state, call, extra)
	end
	-- header: points, auto-spend, reset (and the Paragon page switch)
	local head = Kit.frame({ Size = UDim2.new(1, -4, 0, 30), BackgroundColor3 = C.PanelLight, Parent = container })
	local para = state.Player.ParagonInfo
	-- two fixed tabs on the left (owner 2026-12-06: the one button that swapped its text hid that there were two pages)
	local textX = 10
	if para then
		textX = 226
		local paraFree = para.Open and (para.Free or 0) > 0
		local talentFree = info.Open and (info.Free or 0) > 0
		local function tab(x, text, on, dot, view)
			local b = Kit.button({ Size = UDim2.fromOffset(104, 24), Position = UDim2.new(0, x, 0.5, -12), Text = text, TextSize = 12,
				BackgroundColor3 = if on then GOLD else C.Panel, TextColor3 = if on then Color3.fromRGB(30, 24, 10) else C.Text, Parent = head }, function()
				if extra.ParagonView ~= view then
					extra.ParagonView = view
					redraw()
				end
			end)
			if dot and not on then
				Kit.frame({ Size = UDim2.fromOffset(10, 10), Position = UDim2.new(1, -8, 0, -2), BackgroundColor3 = C.Bad, Parent = b })
			end
		end
		tab(6, "✨ Talents", not extra.ParagonView, talentFree, false)
		tab(114, "⭐ Ascension " .. (para.Level or 0), extra.ParagonView == true, paraFree, true)
	end
	if para and extra.ParagonView then
		local t = if not para.Open then ("Opens at level %d"):format(para.OpenLevel or 120)
			elseif (para.Free or 0) > 0 then ("⭐ %d point%s to spend"):format(para.Free, if para.Free == 1 then "" else "s")
			else ("All %d points spent"):format(para.Level or 0)
		Kit.label({ Size = UDim2.new(1, -textX - 230, 1, 0), Position = UDim2.fromOffset(textX, 0), Text = t, TextTruncate = Enum.TextTruncate.AtEnd, TextSize = 13, Font = Enum.Font.GothamBold, TextColor3 = if (para.Free or 0) > 0 and para.Open then C.Accent else C.Text, Parent = head })
		Kit.button({ Size = UDim2.fromOffset(104, 24), Position = UDim2.new(1, -220, 0.5, -12), Text = "Even split", TextSize = 12, BackgroundColor3 = C.Panel, Parent = head }, function()
			call("AutoParagon")
		end)
		Kit.button({ Size = UDim2.fromOffset(104, 24), Position = UDim2.new(1, -110, 0.5, -12), Text = "Reset (free)", TextSize = 12, BackgroundColor3 = C.Panel, Parent = head }, function()
			call("ResetParagon")
		end)
		local body = Kit.frame({ Size = UDim2.new(1, -4, 1, -36), Position = UDim2.fromOffset(0, 36), BackgroundTransparency = 1, NoCorner = true, Parent = container })
		drawParagon(body, para, call)
		return
	end
	local headText
	if not info.Open then
		headText = ("Opens at level %d, with your path"):format(info.OpenLevel or 30)
	elseif info.Free > 0 then
		headText = ("✨ %d point%s to spend"):format(info.Free, if info.Free == 1 then "" else "s")
	else
		headText = ("All %d points spent"):format(info.Total)
	end
	Kit.label({ Size = UDim2.new(1, -textX - 230, 1, 0), Position = UDim2.fromOffset(textX, 0), Text = headText, TextTruncate = Enum.TextTruncate.AtEnd, TextSize = 13, Font = Enum.Font.GothamBold, TextColor3 = if info.Free > 0 then C.Accent else C.Text, Parent = head })
	Kit.button({ Size = UDim2.fromOffset(104, 24), Position = UDim2.new(1, -220, 0.5, -12), Text = "Auto-spend", TextSize = 12, BackgroundColor3 = if info.Free > 0 then C.Accent else C.Panel, TextColor3 = if info.Free > 0 then Color3.fromRGB(30, 24, 10) else C.Text, Parent = head }, function()
		call("AutoTalents")
	end)
	Kit.button({ Size = UDim2.fromOffset(104, 24), Position = UDim2.new(1, -110, 0.5, -12), Text = "Reset (free)", TextSize = 12, BackgroundColor3 = C.Panel, Parent = head }, function()
		extra.TalentSel = nil
		call("ResetTalents")
	end)

	local rows = 6
	for _, t in ipairs({ info.ClassTree, info.PathTree }) do
		for _, n in ipairs(t and t.Nodes or {}) do
			rows = math.max(rows, n.Row)
		end
	end
	local body = Kit.frame({ Size = UDim2.new(1, -4, 1, -36), Position = UDim2.fromOffset(0, 36), BackgroundTransparency = 1, NoCorner = true, Parent = container })
	local slotA = Kit.frame({ Size = UDim2.new(0.35, -4, 1, 0), Position = UDim2.fromScale(0, 0), BackgroundTransparency = 1, Parent = body })
	drawTree(slotA, info.ClassTree, info, call, extra, redraw, rows)
	local slotB = Kit.frame({ Size = UDim2.new(0.35, -4, 1, 0), Position = UDim2.new(0.35, 2, 0, 0), BackgroundTransparency = 1, Parent = body })
	if info.PathTree then
		local box = drawTree(slotB, info.PathTree, info, call, extra, redraw, rows)
		if info.PathTree.Locked then
			local cover = Kit.frame({ Size = UDim2.new(1, 0, 1, -20), Position = UDim2.fromOffset(0, 20), BackgroundColor3 = C.Bg, BackgroundTransparency = 0.25, ZIndex = 8, Parent = box })
			Kit.label({ Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), Text = ("🔒 %s tree\nSpend %d points in the %s tree to open it (%d / %d)."):format(info.PathTree.Name, info.PathAt or 20, info.ClassTree.Name, info.ClassTree.Spent, info.PathAt or 20), TextSize = 12, TextColor3 = C.Text, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 9, Parent = cover })
		end
	else
		local box = Kit.frame({ Size = slotB.Size, Position = slotB.Position, BackgroundColor3 = C.Panel, Parent = body })
		slotB:Destroy()
		Kit.label({ Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), Text = "🔒 Path tree\nChoose your path at level 30 to open its talents.", TextSize = 12, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, Parent = box })
	end
	local pane = Kit.frame({ Size = UDim2.new(0.3, -4, 1, 0), Position = UDim2.new(0.7, 4, 0, 0), BackgroundColor3 = C.Panel, Parent = body })
	drawInfo(pane, info, call, extra)
end

return TalentScreen
