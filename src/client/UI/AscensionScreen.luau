--[[
	AscensionScreen (ModuleScript): Hero > Ascension (state.Player.ParagonInfo = Shared/Paragon.Info; code says Paragon).
	Header: level, title, XP bar, free points, Even split, Reset. Left: six star cards (+1 / +10 / All). Right: the
	milestone track (a pick of one of three perks every 10 levels up to 60, then Ascendant Stars) and the titles.

	  AscensionScreen.Ascension(container, state, call, extra)
]]
local Kit = require(script.Parent.Kit)
local C = Kit.Colors
local Short = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("NumberFormat")).Short

local AscensionScreen = {}

local GOLD = Color3.fromRGB(242, 193, 78)
local DARK = Color3.fromRGB(30, 24, 10)

local function pct(v)
	local p = v * 100
	if math.abs(p - math.floor(p + 0.5)) < 0.05 then
		return ("%d%%"):format(math.floor(p + 0.5))
	end
	return ("%.1f%%"):format(p)
end

local function starValue(st)
	return ("+%s %s"):format(pct(st.Value or 0), st.Short)
end

function AscensionScreen.Ascension(container, state, call)
	Kit.clear(container)
	local p = state.Player.ParagonInfo
	if not p then
		Kit.label({ Size = UDim2.new(1, 0, 0, 30), Text = "Loading...", TextColor3 = C.Dim, Parent = container })
		return
	end
	local free = if p.Open then (p.Free or 0) else 0

	-- header
	local head = Kit.frame({ Size = UDim2.new(1, -4, 0, 40), BackgroundColor3 = C.PanelLight, Parent = container })
	Kit.new("UIStroke", { Color = GOLD, Thickness = 1, Transparency = 0.5, Parent = head })
	Kit.label({ Size = UDim2.fromOffset(150, 22), Position = UDim2.fromOffset(10, 2), Text = ("⭐ ASCENSION %d"):format(p.Level or 0), TextSize = 15, Font = Enum.Font.GothamBlack, TextColor3 = GOLD, TextWrapped = false, Parent = head })
	local titleText = if p.Title then ("Title: %s"):format(p.Title) elseif p.NextTitle then ("Title at %d: %s"):format(p.NextTitle.Level, p.NextTitle.Name) else ""
	Kit.label({ Size = UDim2.fromOffset(150, 14), Position = UDim2.fromOffset(10, 23), Text = titleText, TextSize = 11, TextColor3 = if p.Title then C.Text else C.Dim, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = head })
	local bar = Kit.frame({ Size = UDim2.new(1, -460, 0, 14), Position = UDim2.fromOffset(166, 6), BackgroundColor3 = C.Bg, Parent = head })
	Kit.frame({ Size = UDim2.fromScale(math.clamp((p.XP or 0) / math.max(p.Need or 1, 1), 0, 1), 1), BackgroundColor3 = GOLD, Parent = bar })
	Kit.label({ Size = UDim2.fromScale(1, 1), Text = ("%s / %s XP"):format(Short(p.XP or 0), Short(p.Need or 0)), TextSize = 10, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3, Parent = bar })
	local status = if not p.Open then ("Opens at level %d"):format(p.OpenLevel or 90)
		elseif free > 0 then ("%d point%s to spend"):format(free, if free == 1 then "" else "s")
		elseif (p.OpenPicks or 0) > 0 then "A milestone perk to pick"
		else ("All %d points spent"):format(p.Level or 0)
	Kit.label({ Size = UDim2.new(1, -460, 0, 14), Position = UDim2.fromOffset(166, 22), Text = status, TextSize = 11, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if free > 0 or (p.OpenPicks or 0) > 0 then C.Accent else C.Dim, Parent = head })
	Kit.button({ Size = UDim2.fromOffset(130, 28), Position = UDim2.new(1, -280, 0.5, -14), Text = "Even split + picks", TextSize = 12, BackgroundColor3 = if free > 0 then C.Accent else C.Panel, TextColor3 = if free > 0 then DARK else C.Text, Parent = head }, function()
		if p.Open then
			call("AutoParagon")
		end
	end)
	Kit.button({ Size = UDim2.fromOffset(130, 28), Position = UDim2.new(1, -144, 0.5, -14), Text = "Reset points (free)", TextSize = 12, BackgroundColor3 = C.Panel, Parent = head }, function()
		call("ResetParagon")
	end)

	local body = Kit.frame({ Size = UDim2.new(1, -4, 1, -46), Position = UDim2.fromOffset(0, 46), BackgroundTransparency = 1, NoCorner = true, Parent = container })

	-- left: the six stars, 2 columns x 3 rows
	local left = Kit.frame({ Size = UDim2.new(0.55, -4, 1, 0), BackgroundTransparency = 1, NoCorner = true, Parent = body })
	local stars = p.Stats or {}
	local rowsN = math.ceil(#stars / 2)
	for i, st in ipairs(stars) do
		local col, rowI = (i - 1) % 2, math.floor((i - 1) / 2)
		local full = st.Max ~= nil and (st.Spent or 0) >= st.Max
		local card = Kit.frame({ Size = UDim2.new(0.5, -4, 1 / rowsN, -6), Position = UDim2.new(col * 0.5, if col == 1 then 4 else 0, rowI / rowsN, 0), BackgroundColor3 = C.Panel, Parent = left })
		Kit.new("UIStroke", { Color = if (st.Spent or 0) > 0 then GOLD else C.PanelLight, Thickness = 1.5, Transparency = if (st.Spent or 0) > 0 then 0.2 else 0.5, Parent = card })
		Kit.label({ Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(6, 8), Text = st.Glyph, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Parent = card })
		Kit.label({ Size = UDim2.new(1, -48, 0, 18), Position = UDim2.fromOffset(44, 6), Text = st.Name, TextSize = 14, Font = Enum.Font.GothamBlack, TextWrapped = false, Parent = card })
		Kit.label({ Size = UDim2.new(1, -48, 0, 14), Position = UDim2.fromOffset(44, 24), Text = if st.Max then ("%d/%d  %s"):format(st.Spent or 0, st.Max, starValue(st)) else ("%d pts  %s"):format(st.Spent or 0, starValue(st)), TextSize = 11, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = if (st.Spent or 0) > 0 then C.Good else C.Dim, Parent = card })
		Kit.Hover(card, function()
			return ("<b>%s %s</b>\nEach point: +%s %s%s"):format(st.Glyph, st.Name, pct(st.Per or 0), st.Short, if st.Max then ("\nUp to %d points (%s)."):format(st.Max, pct((st.Per or 0) * st.Max)) else "\nNo cap.")
		end)
		local can = free > 0 and not full
		for j, b in ipairs({ { "+1", 1 }, { "+10", 10 }, { "All", math.max(1, free) } }) do
			Kit.button({ Size = UDim2.new(1 / 3, -6, 0, 24), Position = UDim2.new((j - 1) / 3, 4, 1, -30), Text = if full and j == 1 then "Full" else b[1], TextSize = 12,
				BackgroundColor3 = if can then C.Accent else C.PanelLight, TextColor3 = if can then DARK else C.Dim, Parent = card }, function()
				if can then
					call("SpendParagon", st.Id, b[2])
				end
			end)
		end
	end

	-- right: milestone track
	local right = Kit.new("ScrollingFrame", { Size = UDim2.new(0.45, -4, 1, 0), Position = UDim2.new(0.55, 4, 0, 0), BackgroundColor3 = C.Panel, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = body })
	Kit.new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = right })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = right })
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 14), Parent = right })
	Kit.label({ LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 16), Text = "MILESTONES  ·  pick one perk each (swap free)", TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = GOLD, TextWrapped = false, Parent = right })
	for i, m in ipairs(p.Milestones or {}) do
		local row = Kit.frame({ LayoutOrder = i, Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = if m.Open then C.PanelLight else C.Bg, Parent = right })
		local waiting = m.Open and not m.Picked
		Kit.label({ Size = UDim2.fromOffset(34, 52), Position = UDim2.fromOffset(4, 0), Text = tostring(m.Level), TextSize = 16, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if m.Open then GOLD else C.Dim, Parent = row })
		if waiting then
			Kit.frame({ Size = UDim2.fromOffset(10, 10), Position = UDim2.fromOffset(2, 2), BackgroundColor3 = C.Bad, Parent = row })
		end
		local opts = Kit.frame({ Size = UDim2.new(1, -42, 1, -8), Position = UDim2.fromOffset(40, 4), BackgroundTransparency = 1, NoCorner = true, Parent = row })
		for j, o in ipairs(m.Options) do
			local on = m.Picked == j
			local b = Kit.button({ Size = UDim2.new(1 / 3, -4, 1, 0), Position = UDim2.fromScale((j - 1) / 3, 0), Text = "", AutoButtonColor = m.Open,
				BackgroundColor3 = if on then GOLD elseif m.Open then C.Panel else C.Bg, Parent = opts }, function()
				if m.Open and not on then
					call("PickParagon", m.Level, j)
				end
			end)
			Kit.label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 1), Text = o.Glyph, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = if m.Open then 0 else 0.5, Parent = b })
			Kit.label({ Size = UDim2.new(1, -4, 0, 25), Position = UDim2.fromOffset(2, 18), Text = o.Name, TextSize = 10, TextYAlignment = Enum.TextYAlignment.Top, LineHeight = 0.95, Font = Enum.Font.GothamBold, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if on then DARK elseif m.Open then C.Text else C.Dim, Parent = b })
			Kit.Hover(b, function()
				return ("<b>%s %s</b>  (Ascension %d)\n%s%s"):format(o.Glyph, o.Name, m.Level, o.Text, if on then "\n" .. Kit.tint("Picked", C.Good) elseif not m.Open then "\n" .. Kit.tint(("Opens at Ascension %d"):format(m.Level), C.Dim) else "")
			end)
		end
	end
	local last = p.Milestones and p.Milestones[#p.Milestones]
	local starsText = ("🌟 Ascendant Stars: %d  (+%d%% damage and health)\nOne every %d levels past %d."):format(p.AscendantStars or 0, p.AscendantStars or 0, p.StarEvery or 10, last and last.Level or 60)
	Kit.label({ LayoutOrder = 100, Size = UDim2.new(1, 0, 0, 30), Text = starsText, TextSize = 11, TextColor3 = C.Dim, Parent = right })
	Kit.label({ LayoutOrder = 101, Size = UDim2.new(1, 0, 0, 30), Text = "Titles: Ascended (10), Star-touched (25), Celestial (50), Eternal (100).", TextSize = 11, TextColor3 = C.Dim, Parent = right })

	if not p.Open then
		local cover = Kit.frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Bg, BackgroundTransparency = 0.2, ZIndex = 8, Parent = body })
		Kit.label({ Size = UDim2.new(1, -40, 1, 0), Position = UDim2.fromOffset(20, 0), ZIndex = 9, TextXAlignment = Enum.TextXAlignment.Center, TextSize = 13,
			Text = ("🔒 Ascension opens at level %d, with your advanced subclass.\n\nFrom then on your XP also fills Ascension levels (past the level cap it all goes there). Every level is a point for one of six stars, every 10 levels a perk to pick, and titles along the way. No cap."):format(p.OpenLevel or 90), Parent = cover })
	end
end

return AscensionScreen
