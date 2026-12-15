--[[
	MercenaryScreen (ModuleScript): hire mercenaries at the Mercenary Captain and manage this hero's roster
	(docs/MERCENARIES.md). extra.Mercs = Mercenaries.Rows from handler MercState (nil = load it: extra.LoadMercs()),
	extra.MercTab = "Hire" | "Roster", extra.MercSel = the chosen roster merc id, extra.MercFeed = feed view open.
	Every action clears extra.Mercs first so the screen reloads what the server now holds.

	  MercenaryScreen.Mercenary(container, state, call, extra)
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Short = require(Shared.Util.NumberFormat).Short
local Abilities = require(Shared.Config.Abilities)
local Classes = require(Shared.Config.Classes)
local SubclassConfig = require(Shared.Config.Subclasses)
local PetConfig = require(Shared.Config.Pets)
local Kit = require(script.Parent.Kit)
local Icons = require(script.Parent.Icons)
local C = Kit.Colors
local DARK_TEXT = Color3.fromRGB(30, 24, 10)

local CLASS_GLYPH = { Warrior = "🛡️", Cleric = "✨", Mage = "🔮", Ranger = "🏹", Rogue = "🗡️", Summoner = "👻" }

local MercenaryScreen = {}

local function pct(q)
	return ("%d%%"):format(math.floor((q or 0) * 100 + 0.5))
end

local function classLine(m)
	local class = Classes[m.ClassId]
	local path = m.Path or m.PathId
	local pathDef = path and SubclassConfig.Defs[path]
	local text = (CLASS_GLYPH[m.ClassId] or "") .. " " .. (class and class.DisplayName or tostring(m.ClassId))
	if pathDef then
		text ..= " - " .. pathDef.DisplayName
	end
	return text
end

local function petLine(m)
	local def = PetConfig.Defs[m.PetId]
	return ("%s (rank %d)"):format(def and def.DisplayName or tostring(m.PetId), m.PetRank or 1)
end

-- the second pet: it only comes along while the hero has a second pet slot (VIP or the Beastmaster path)
local function pet2Line(m, open)
	if not m.Pet2Id then
		return ""
	end
	local def = PetConfig.Defs[m.Pet2Id]
	local name = ("%s (rank %d)"):format(def and def.DisplayName or tostring(m.Pet2Id), m.Pet2Rank or 1)
	return if open then ("2nd pet: " .. name) else ("🔒 2nd pet: " .. name .. " - needs a 2nd pet slot")
end

local function skillCount(owned)
	local n = 0
	for _ in pairs(owned or {}) do
		n += 1
	end
	return n
end

function MercenaryScreen.Mercenary(container, state, call, extra)
	Kit.clear(container)
	extra = extra or {}
	local data = extra.Mercs
	if not data then
		Kit.label({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 10), Text = "The captain looks over the roster...", TextColor3 = C.Dim, Parent = container })
		if extra.LoadMercs then
			extra.LoadMercs()
		end
		return
	end
	local function redraw()
		MercenaryScreen.Mercenary(container, extra.State or state, call, extra)
	end
	-- every change: drop the cached rows (the screen reloads them), then ask the server
	local function act(action, ...)
		extra.Mercs = nil
		local ok, res = call(action, ...)
		if not extra.Mercs and extra.LoadMercs then
			extra.LoadMercs()
		end
		return ok, res
	end

	local tab = extra.MercTab or (if #data.Roster == 0 then "Hire" else "Roster")
	local gold = state.Player.Gold or 0
	-- tabs and gold
	for index, name in ipairs({ "Roster", "Hire" }) do
		Kit.button({ Size = UDim2.fromOffset(150, 28), Position = UDim2.fromOffset((index - 1) * 156, 0), Text = if name == "Roster" then ("⚔ My mercenaries (%d/%d)"):format(#data.Roster, data.Size) else "📜 Hire board", TextSize = 13, BackgroundColor3 = if name == tab then C.Accent else C.Panel, TextColor3 = if name == tab then DARK_TEXT else C.Text, Parent = container }, function()
			extra.MercTab = name
			extra.MercFeed = nil
			redraw()
		end)
	end
	Kit.label({ Size = UDim2.new(1, -320, 0, 28), Position = UDim2.fromOffset(316, 0), Text = ("Gold %s   -   in your party: %d / %d"):format(Short(gold), #data.Party, data.PartySize), TextSize = 12, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Right, Parent = container })

	if tab == "Hire" then
		-- the board: today's offers; hiring happens at the captain (the server checks)
		local note = Kit.label({ Size = UDim2.new(1, -150, 0, 30), Position = UDim2.fromOffset(0, 34), TextWrapped = true, TextSize = 11, TextColor3 = C.Dim, Text = "Mercenaries level with your hero and wear a copy of your gear at their quality. New offers every day. Hire at the Mercenary Captain in the Combat Arena.", Parent = container })
		note.TextXAlignment = Enum.TextXAlignment.Left
		local refreshText = if (data.RefreshPrice or 0) <= 0 then "New offers (free)" else ("New offers  %sg"):format(Short(data.RefreshPrice))
		Kit.button({ Size = UDim2.fromOffset(140, 28), Position = UDim2.new(1, -142, 0, 34), Text = refreshText, TextSize = 12, BackgroundColor3 = C.PanelLight, Parent = container }, function()
			act("MercRefresh")
		end)
		if #data.Board == 0 then
			Kit.label({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 80), Text = "No one left to hire today.", TextColor3 = C.Dim, Parent = container })
			return
		end
		local count = #data.Board
		local w = 1 / count
		for index, offer in ipairs(data.Board) do
			local card = Kit.frame({ Size = UDim2.new(w, -8, 1, -72), Position = UDim2.new(w * (index - 1), 0, 0, 70), BackgroundColor3 = C.Panel, Parent = container })
			Kit.new("UIStroke", { Color = Kit.rarityColor(offer.Rarity), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
			Kit.label({ Size = UDim2.new(1, -12, 0, 20), Position = UDim2.fromOffset(6, 4), Text = offer.Name, TextSize = 15, Font = Enum.Font.GothamBold, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
			Kit.label({ Size = UDim2.new(1, -12, 0, 16), Position = UDim2.fromOffset(6, 24), RichText = true, Text = Kit.tint(offer.Rarity, Kit.rarityColor(offer.Rarity)), TextSize = 12, Font = Enum.Font.GothamBold, Parent = card })
			Kit.label({ Size = UDim2.new(1, -12, 0, 16), Position = UDim2.fromOffset(6, 40), Text = classLine(offer), TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
			Icons.Pet(card, offer.PetId, { Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(6, 60) })
			Kit.label({ Size = UDim2.new(1, -60, 0, 44), Position = UDim2.fromOffset(54, 60), TextWrapped = true, Text = "Pet: " .. petLine(offer) .. "\n" .. pet2Line(offer, data.Pet2Slot), TextSize = 10, TextColor3 = C.Text, Parent = card })
			Kit.label({ Size = UDim2.new(1, -12, 0, 48), Position = UDim2.fromOffset(6, 108), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = ("Gear quality %s\n%d skills known"):format(pct(offer.Quality), skillCount(offer.Owned)), TextSize = 12, Parent = card })
			local canPay = gold >= (offer.Price or 0)
			Kit.button({ Size = UDim2.new(1, -12, 0, 32), Position = UDim2.new(0, 6, 1, -38), Text = ("Hire  %sg"):format(Short(offer.Price or 0)), TextSize = 13, BackgroundColor3 = if canPay then C.Accent else C.PanelLight, TextColor3 = if canPay then DARK_TEXT else C.Dim, Parent = card }, function()
				local ok, hired = act("MercHire", offer.Index)
				if ok then
					extra.MercTab = "Roster"
					extra.MercSel = if type(hired) == "table" then hired.Id else extra.MercSel -- show the one just hired
				end
			end)
		end
		return
	end

	-- roster: list on the left, the chosen merc on the right
	if #data.Roster == 0 then
		Kit.label({ Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 50), TextWrapped = true, Text = "No mercenaries yet. Hire some at the Mercenary Captain in the Combat Arena.", TextColor3 = C.Dim, Parent = container })
		return
	end
	local chosen = data.Roster[1]
	for _, m in ipairs(data.Roster) do
		if m.Id == extra.MercSel then
			chosen = m
		end
	end
	local list = Kit.new("ScrollingFrame", { Size = UDim2.new(0, 210, 1, -36), Position = UDim2.fromOffset(0, 36), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = container })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 4), Parent = list })
	for _, m in ipairs(data.Roster) do
		local sel = m == chosen
		local b = Kit.button({ Size = UDim2.new(1, -6, 0, 40), Text = "", BackgroundColor3 = if sel then C.PanelLight else C.Panel, Parent = list }, function()
			extra.MercSel = m.Id
			extra.MercFeed = nil
			extra.MercDismiss = nil
			redraw()
		end)
		Kit.new("UIStroke", { Color = if sel then C.Accent else Kit.rarityColor(m.Rarity), Thickness = if sel then 2 else 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
		Kit.label({ Size = UDim2.new(1, -12, 0, 18), Position = UDim2.fromOffset(6, 2), Text = (if m.InParty then "✓ " else "") .. m.Name, TextSize = 13, Font = Enum.Font.GothamBold, TextColor3 = if m.InParty then C.Good else C.Text, TextTruncate = Enum.TextTruncate.AtEnd, Parent = b })
		Kit.label({ Size = UDim2.new(1, -12, 0, 16), Position = UDim2.fromOffset(6, 20), RichText = true, Text = classLine(m) .. "  " .. Kit.tint(if m.Starter then "Starter" else m.Rarity, Kit.rarityColor(m.Rarity)), TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd, Parent = b })
	end

	local m = chosen
	local pane = Kit.frame({ Size = UDim2.new(1, -218, 1, -36), Position = UDim2.fromOffset(216, 36), BackgroundColor3 = C.Panel, Parent = container })
	Kit.label({ Size = UDim2.new(1, -140, 0, 22), Position = UDim2.fromOffset(8, 4), RichText = true, Text = ("<b>%s</b>  %s"):format(m.Name, Kit.tint(if m.Starter then "Starter" else m.Rarity, Kit.rarityColor(m.Rarity))), TextSize = 15, Parent = pane })
	Kit.label({ Size = UDim2.new(1, -140, 0, 16), Position = UDim2.fromOffset(8, 26), Text = classLine(m) .. "   Pet: " .. petLine(m), TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd, Parent = pane })
	if m.Pet2Id then
		Kit.label({ Size = UDim2.new(1, -16, 0, 14), Position = UDim2.fromOffset(8, 40), Text = pet2Line(m, data.Pet2Slot), TextSize = 10, TextColor3 = if data.Pet2Slot then C.Text else C.Dim, TextTruncate = Enum.TextTruncate.AtEnd, Parent = pane })
	end
	-- in the party or not
	local partyFull = #data.Party >= data.PartySize
	Kit.button({ Size = UDim2.fromOffset(124, 26), Position = UDim2.new(1, -130, 0, 6), Text = if m.InParty then "Take out of party" elseif partyFull then "Party is full" else "Put in party", TextSize = 12, BackgroundColor3 = if m.InParty then C.PanelLight elseif partyFull then C.Panel else C.Accent, TextColor3 = if m.InParty or partyFull then C.Text else DARK_TEXT, Parent = pane }, function()
		local ids = {}
		for _, id in ipairs(data.Party) do
			if id ~= m.Id then
				table.insert(ids, id)
			end
		end
		if not m.InParty then
			if partyFull then
				return
			end
			table.insert(ids, m.Id)
		end
		act("MercSetParty", ids)
	end)

	if extra.MercFeed then
		-- feed gear: each piece from the bag raises the quality (locked pieces are kept)
		Kit.label({ Size = UDim2.new(1, -96, 0, 30), Position = UDim2.fromOffset(8, 56), TextWrapped = true, TextSize = 11, Text = ("Feed a piece from your bag to raise %s's gear quality (now %s, up to %s). The piece is gone after. Locked pieces cannot be fed."):format(m.Name, pct(m.Quality), pct(m.Cap)), Parent = pane })
		Kit.button({ Size = UDim2.fromOffset(70, 24), Position = UDim2.new(1, -78, 0, 58), Text = "Back", TextSize = 12, Parent = pane }, function()
			extra.MercFeed = nil
			redraw()
		end)
		local scroll = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -12, 1, -94), Position = UDim2.fromOffset(6, 90), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = pane })
		Kit.new("UIListLayout", { Padding = UDim.new(0, 3), Parent = scroll })
		local any = false
		for _, item in ipairs((state.Player.Gear or {}).Inventory or {}) do
			if not item.Locked then
				any = true
				local r = Kit.frame({ Size = UDim2.new(1, -6, 0, 34), BackgroundColor3 = C.PanelLight, Parent = scroll })
				Icons.Item(r, item, { Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(3, 3) })
				Kit.label({ Size = UDim2.new(1, -120, 1, 0), Position = UDim2.fromOffset(36, 0), RichText = true, Text = Kit.tint(item.Name .. ((item.Upgrade or 0) > 0 and ("  +" .. item.Upgrade) or ""), Kit.rarityColor(item.Rarity)), TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd, Parent = r })
				Kit.button({ Size = UDim2.fromOffset(70, 26), Position = UDim2.new(1, -74, 0, 4), Text = "Feed", TextSize = 12, BackgroundColor3 = C.Accent, TextColor3 = DARK_TEXT, Parent = r }, function()
					act("MercFeed", m.Id, { item.Id })
				end)
			end
		end
		if not any then
			Kit.label({ Size = UDim2.new(1, 0, 0, 30), Text = "No unlocked gear in your bag.", TextColor3 = C.Dim, Parent = scroll })
		end
		return
	end

	-- gear quality: a bar, a gold step, or feed gear
	local qy = 56
	Kit.label({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, qy), Text = ("Gear quality %s of yours (max %s)"):format(pct(m.Quality), pct(m.Cap)), TextSize = 12, Font = Enum.Font.GothamBold, Parent = pane })
	local bar = Kit.frame({ Size = UDim2.new(1, -16, 0, 8), Position = UDim2.fromOffset(8, qy + 18), BackgroundColor3 = C.Bg, Parent = pane })
	Kit.frame({ Size = UDim2.new(math.clamp((m.Quality or 0) / math.max(0.01, m.Cap or 1), 0, 1), 0, 1, 0), BackgroundColor3 = C.Good, Parent = bar })
	local atCap = (m.Quality or 0) >= (m.Cap or 1) - 1e-6
	Kit.button({ Size = UDim2.new(0.5, -12, 0, 26), Position = UDim2.fromOffset(8, qy + 30), Text = if atCap then "At max quality" else ("+1%%  %sg"):format(Short(m.QualityPrice or 0)), TextSize = 12, BackgroundColor3 = if atCap or gold < (m.QualityPrice or 0) then C.PanelLight else C.Accent, TextColor3 = if atCap or gold < (m.QualityPrice or 0) then C.Dim else DARK_TEXT, Parent = pane }, function()
		if not atCap then
			act("MercQuality", m.Id)
		end
	end)
	Kit.button({ Size = UDim2.new(0.5, -12, 0, 26), Position = UDim2.new(0.5, 4, 0, qy + 30), Text = "Feed gear...", TextSize = 12, BackgroundColor3 = if atCap then C.PanelLight else C.Bg, TextColor3 = if atCap then C.Dim else C.Text, Parent = pane }, function()
		if not atCap then
			extra.MercFeed = true
			redraw()
		end
	end)

	-- skills: rank up with gold (the bar is edited in Party > Their skills while the merc fights)
	local sy = qy + 62
	Kit.label({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, sy), Text = "Skills (edit the bar in Party > Their skills)", TextSize = 12, Font = Enum.Font.GothamBold, Parent = pane })
	local scroll = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -12, 1, -(sy + 18) - 36), Position = UDim2.fromOffset(6, sy + 18), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = pane })
	Kit.new("UIGridLayout", { CellSize = UDim2.new(0.5, -4, 0, 32), CellPadding = UDim2.fromOffset(4, 3), SortOrder = Enum.SortOrder.Name, Parent = scroll })
	local ids = {}
	for id in pairs(m.Owned or {}) do
		table.insert(ids, id)
	end
	table.sort(ids)
	local onBar = {}
	for _, id in ipairs(m.Loadout or {}) do
		onBar[id] = true
	end
	for index, id in ipairs(ids) do
		local def = Abilities[id]
		local info = (m.Ranks or {})[id] or { Rank = 0 }
		local cell = Kit.frame({ Name = ("%03d"):format(index), BackgroundColor3 = C.PanelLight, Parent = scroll })
		if def then
			Icons.Skill(cell, def, { Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(3, 3) })
		end
		Kit.label({ Size = UDim2.new(1, -96, 1, 0), Position = UDim2.fromOffset(32, 0), RichText = true, TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd, Text = ("%s%s\n%s"):format(if onBar[id] then "● " else "", def and def.DisplayName or id, Kit.tint(("rank %d / %d"):format(info.Rank or 0, info.MaxRank or 10), C.Dim)), Parent = cell })
		local price = info.Price
		local maxed = price == nil
		Kit.button({ Size = UDim2.fromOffset(60, 24), Position = UDim2.new(1, -62, 0, 4), Text = if maxed then "Max" else (Short(price) .. "g"), TextSize = 11, BackgroundColor3 = if maxed or gold < (price or 0) then C.Panel else C.Accent, TextColor3 = if maxed or gold < (price or 0) then C.Dim else DARK_TEXT, Parent = cell }, function()
			if not maxed then
				act("MercRank", m.Id, id)
			end
		end)
	end

	-- dismiss (two clicks)
	local confirm = extra.MercDismiss == m.Id
	Kit.button({ Size = UDim2.fromOffset(150, 26), Position = UDim2.new(1, -156, 1, -32), Text = if confirm then "Click again to dismiss" else "Dismiss", TextSize = 12, BackgroundColor3 = if confirm then C.Bad else C.PanelLight, Parent = pane }, function()
		if confirm then
			extra.MercDismiss = nil
			extra.MercSel = nil
			act("MercDismiss", m.Id)
		else
			extra.MercDismiss = m.Id
			redraw()
		end
	end)
end

return MercenaryScreen
