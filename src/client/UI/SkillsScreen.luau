--[[
	SkillsScreen (ModuleScript): the Skills page, icons first.

	  SkillsScreen.Skills(container, state, call, extra)
	    extra.SkillSel   { Slot = n } an equipped skill is selected, or { Id = abilityId } one from the pool;
                     { PSlot = n } a passive slot, or { PId = passiveId, Target = slot } one from the passive pool
    Passives live here too: they are skills that are always on and do not use the four skill slots.

	Tabs   You, then one per teammate (up to 3). A teammate's tab edits their ghost skills (reorder, swap in skills they own).
	Left   the four equipped skills (cast order, left to right; DRAG to reorder, or drag a skill from the
	       pool onto a slot), passive slots, then a scrolling pool of unlocked and locked skills
	Right  the selected skill: everything about it, plus its actions (level up, equip, unlock)
	Needs a panel of about 640 x 320 (Main gives it that).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Abilities = require(Shared.Config.Abilities)
local UltCfg = require(Shared.Config.Ultimates)
local Classes = require(Shared.Config.Classes)
local Economy = require(Shared.Economy)
local Skills = require(Shared.Skills)
local Subclasses = require(Shared.Subclasses)
local PassiveCfg = require(Shared.Config.Passives)
local Passives = require(Shared.Passives)
local TideConfig = require(Shared.Config.Tides)
local Kit = require(script.Parent.Kit)
local Icons = require(script.Parent.Icons)
local Tips = require(script.Parent.Tips)
local Short = require(Shared.Util.NumberFormat).Short
local SkillCfg = require(Shared.Config.SkillProgress)
local StarCfg, ShopCfg = SkillCfg.Stars, SkillCfg.ShardShop

-- what `upto` stars add over `from` stars, as text ("+12% power, cooldown -10%"); "" when nothing
local function starBoostText(upto, from)
	local sum = {}
	for i = (from or 0) + 1, math.min(upto or 0, StarCfg.Max) do
		for k, v in pairs(StarCfg.Boosts[i] or {}) do
			sum[k] = (sum[k] or 0) + v
		end
	end
	local parts = {}
	if sum.Power then table.insert(parts, ("+%d%% power"):format(math.floor(sum.Power * 100 + 0.5))) end
	if sum.Cooldown then table.insert(parts, ("cooldown -%d%%"):format(math.floor(sum.Cooldown * 100 + 0.5))) end
	if sum.Duration then table.insert(parts, ("effects +%gs"):format(sum.Duration)) end
	if sum.Strength then table.insert(parts, ("effects +%d%% stronger"):format(math.floor(sum.Strength * 100 + 0.5))) end
	if (upto or 0) >= StarCfg.Max and (from or 0) < StarCfg.Max and (from or 0) == StarCfg.Max - 1 then table.insert(parts, 1, "AWAKENED") end
	return table.concat(parts, ", ")
end
local C = Kit.Colors
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local SkillsScreen = {}

local MAIN_W, DETAIL_W = 388, 232
local GAP = 6

local function panelFrame(parent, x, w)
	return Kit.frame({ Size = UDim2.new(0, w, 1, 0), Position = UDim2.fromOffset(x, 0), BackgroundColor3 = Color3.fromRGB(30, 33, 50), Parent = parent })
end

local lastDragEnd = 0

-- Makes an icon tile clickable and draggable. onDrop(pointer) is called with the pointer in screen
-- space when a drag ends; a click (no real movement) calls onClick.
-- A finger on the skill list scrolls it and never drags: a swipe that ended on a slot would equip that skill (touch
-- players tap a skill, then Equip). The equipped slots can be dragged with a finger too.
local function attach(tile, def, selected, onClick, drag, makeGhost)
	local stroke = tile:FindFirstChildOfClass("UIStroke")
	if selected and stroke then
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Thickness = 3
	end
	local button = Kit.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 6, Parent = tile })
	button.Activated:Connect(function()
		if os.clock() - lastDragEnd > 0.25 then
			onClick()
		end
	end)
	if not drag then
		return
	end
	button.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if touch and tile:FindFirstAncestor("SkillPool") then
			return
		end
		local function pointerOf(i)
			return Vector2.new(i.Position.X, i.Position.Y) + GuiService:GetGuiInset()
		end
		local start = pointerOf(input)
		local ghost
		local root = tile:FindFirstAncestor("Root")
		local uiScale = root and root:FindFirstChildOfClass("UIScale")
		local moveConn, endConn
		moveConn = UserInputService.InputChanged:Connect(function(i)
			if (touch and i ~= input) or (not touch and i.UserInputType ~= Enum.UserInputType.MouseMovement) then
				return -- another finger (the movement stick) must not move or drop this one
			end
			local pointer = pointerOf(i)
			if not ghost and root and (pointer - start).Magnitude > 8 then
				ghost = if makeGhost then makeGhost(root) else Icons.Skill(root, def, { Size = UDim2.fromOffset(52, 52) })
				ghost.ZIndex = 50
				for _, d in ipairs(ghost:GetDescendants()) do
					if d:IsA("GuiObject") then
						d.ZIndex = 51
					end
				end
				ghost.BackgroundTransparency = 0.15
				tile.BackgroundTransparency = 0.6
			end
			if ghost then
				local s = uiScale and uiScale.Scale or 1
				ghost.Position = UDim2.fromOffset((pointer - root.AbsolutePosition).X / s - 26, (pointer - root.AbsolutePosition).Y / s - 26)
			end
		end)
		endConn = UserInputService.InputEnded:Connect(function(i)
			if (touch and i ~= input) or (not touch and i.UserInputType ~= Enum.UserInputType.MouseButton1) then
				return
			end
			moveConn:Disconnect()
			endConn:Disconnect()
			if ghost then
				ghost:Destroy()
				lastDragEnd = os.clock()
				if tile.Parent then
					tile.BackgroundTransparency = 0
				end
				drag(pointerOf(i))
			end
		end)
	end)
end

local function actionButton(parent, text, y, color, onClick)
	return Kit.button({ Size = UDim2.new(1, -16, 0, 28), Position = UDim2.new(0, 8, 0, y), Text = text, TextSize = 13, BackgroundColor3 = color or C.PanelLight, Parent = parent }, onClick)
end

local function slotUnlockText(slot)
	for _, u in ipairs(PassiveCfg.SlotUnlocks) do
		if u.Slots >= slot then
			return "Stage " .. tostring(u.Stage)
		end
	end
	return "Locked"
end

-- Icon props for a skill the player owns: border = the tier they hold, a mark when something can be pressed
local function skillProps(me, id, extra)
	local info = (me.SkillInfo or {})[id]
	local props = extra or {}
	if info then
		if info.CanStar then -- the same as the red dot on the tab (SkillProgress.AnyReady): a star is ready
			props.Badge = "★"
		end
		props.Stars = info.Stars
	end
	return props
end

local function inside(frame, point)
	if not (frame and frame.Parent) then
		return false
	end
	local p, sz = frame.AbsolutePosition, frame.AbsoluteSize
	-- AbsolutePosition ignores the top inset; pointers here include it
	local inset = GuiService:GetGuiInset()
	p += inset
	return point.X >= p.X and point.X <= p.X + sz.X and point.Y >= p.Y and point.Y <= p.Y + sz.Y
end

local function note(parent, text, y, h)
	Kit.label({ Size = UDim2.new(1, -16, 0, h or 26), Position = UDim2.new(0, 8, 1, y), Text = text, TextSize = 11, TextColor3 = C.Dim, Parent = parent })
end

function SkillsScreen.Skills(container, state, call, extra)
	Kit.clear(container)
	extra = extra or {}
	local me = state.Player
	-- teammates: other members (their ghosts) and companions; extra.SkillsMate picks which one the "Partner" tab shows
	local mates = (state.Party and (state.Party.Teammates or (state.Party.Partner and { state.Party.Partner }))) or {}
	local mateIndex = math.clamp(extra.SkillsMate or 1, 1, math.max(1, #mates))
	local partner = mates[mateIndex]
	local tab = extra.SkillsTab or "You"
	if tab == "Partner" and not partner then
		tab = "You"
	end
	local isPartner = tab == "Partner"
	local function redraw()
		SkillsScreen.Skills(container, state, call, extra)
	end

	-- tabs
	local tabs = { { Name = "You", Label = "You" } }
	for index, mate in ipairs(mates) do
		table.insert(tabs, { Name = "Partner", Mate = index, Label = mate.Name })
	end
	if #mates == 0 then
		table.insert(tabs, { Name = "Partner", Label = "Partner" })
	end
	local x = 0
	for _, t in ipairs(tabs) do
		local enabled = t.Name == "You" or mates[t.Mate or 1] ~= nil
		local on = t.Name == tab and (t.Name == "You" or t.Mate == mateIndex)
		local width = if t.Name == "You" then 60 else 100
		local b = Kit.button({ Size = UDim2.fromOffset(width, 24), Position = UDim2.fromOffset(x, 0), Text = t.Label, TextSize = 12, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, BackgroundColor3 = if on then C.Accent else C.Panel, TextColor3 = if on then Color3.fromRGB(30, 24, 10) elseif enabled then C.Text else C.Dim, Parent = container }, function()
			if enabled and not on then
				extra.SkillsTab = t.Name
				extra.SkillsMate = t.Mate
				extra.SkillSel = nil
				redraw()
			end
		end)
		b.Active = enabled
		x += width + 6
	end
	-- which list leads the pool: clicking Skills or Passives puts that kind at the top
	local focus = extra.SkillsFocus or "Skills"
	if isPartner then
		focus = "Skills"
	end
	for index, name in ipairs({ "Skills", "Passives" }) do
		local on = name == focus
		local b = Kit.button({ Size = UDim2.fromOffset(86, 24), Position = UDim2.new(1, -(2 - index + 1) * 90 + 4, 0, 0), Text = (if name == "Skills" then "📘 " else "✨ ") .. name, TextSize = 12, BackgroundColor3 = if on then C.Accent else C.Panel, TextColor3 = if on then Color3.fromRGB(30, 24, 10) else C.Text, Parent = container }, function()
			extra.SkillsFocus = name
			extra.SkillSel = if name == "Skills" then { Slot = 1 } else { PSlot = 1 }
			extra.SkillsScrollTop = true
			Kit.ScrollReset = true
			redraw()
		end)
		b.Active = not isPartner
	end
	if not partner then
		Kit.label({ Size = UDim2.new(1, -440, 0, 24), Position = UDim2.fromOffset(246, 0), Text = "Join a party to edit a partner's skills.", TextSize = 11, TextColor3 = C.Dim, TextWrapped = false, Parent = container })
	end
	local area = Kit.frame({ Size = UDim2.new(1, 0, 1, -30), Position = UDim2.fromOffset(0, 30), BackgroundTransparency = 1, NoCorner = true, Parent = container })

	-- whose skills are on screen
	local equipped = table.clone(if isPartner then (partner.GhostLoadout or {}) else me.Loadout)
	local levels = if isPartner then (partner.SlotLevels or {}) else me.SlotLevels
	local ownedSet = if isPartner then (partner.Owned or {}) else me.Owned
	-- Changes show instantly (the local state is updated and the screen redrawn first); the server call
	-- follows in the background and its reply refreshes everything again.
	local function save(ids)
		if isPartner then
			partner.GhostLoadout = table.clone(ids)
		else
			me.Loadout = table.clone(ids)
		end
		redraw()
		task.spawn(function()
			if isPartner then
				call("SetGhostLoadout", ids, partner.UserId)
			else
				call("EquipSkills", ids)
			end
		end)
	end

	local sel = extra.SkillSel
	if not sel or (sel.Slot and not equipped[sel.Slot]) then
		sel = { Slot = 1 }
		extra.SkillSel = sel
	end
	local isPassive = not isPartner and (sel.PSlot ~= nil or sel.PId ~= nil)
	local pEquipped = table.clone(me.PassiveIds or {})
	local function equipPassives()
		me.PassiveIds = table.clone(pEquipped)
		redraw()
		task.spawn(function()
			call("EquipPassives", pEquipped)
		end)
	end
	-- season mechanic Tides: skills attuned to an element (yours or the ghost's on screen)
	local tidesOn = me.Tide ~= nil
	local attuneMap = if isPartner then (partner.GhostAttune or {}) else (me.Attune or {})
	local function attune(id, element)
		attuneMap[id] = element
		if isPartner then
			partner.GhostAttune = attuneMap
		else
			me.Attune = attuneMap
		end
		redraw()
		task.spawn(function()
			call("Attune", id, element, if isPartner then partner.UserId else nil)
		end)
	end
	local selectedId = if sel.Slot then equipped[sel.Slot] else sel.Id
	local selectedDef = selectedId and Abilities[selectedId]

	-- LEFT: slots, passives, pool ------------------------------------------------
	local main = Kit.frame({ Size = UDim2.new(0, MAIN_W, 1, 0), BackgroundTransparency = 1, NoCorner = true, Parent = area })
	Kit.label({ Size = UDim2.fromOffset(230, 14), Text = "CAST ORDER  (drag to reorder)", TextSize = 11, TextColor3 = C.Dim, Font = Enum.Font.GothamBold, TextWrapped = false, Parent = main })
	local slotTiles = {}
	local passiveTiles = {}
	local function dropOnPassive(pointer)
		for slot, frame in pairs(passiveTiles) do
			if inside(frame, pointer) then
				return slot
			end
		end
	end
	local function ghostOf(pdef)
		return function(root)
			return Icons.Passive(root, pdef, { Size = UDim2.fromOffset(46, 46) })
		end
	end
	local function dropOnSlot(pointer)
		for slot, frame in pairs(slotTiles) do
			if inside(frame, pointer) then
				return slot
			end
		end
	end
	for slot = 1, Skills.SLOTS do -- the slot plates sit behind the icons, so an empty slot is still a place to drop a skill
		local plate = Kit.frame({ Size = UDim2.fromOffset(56, 56), Position = UDim2.fromOffset((slot - 1) * 58 - 2, 14), BackgroundColor3 = Color3.fromRGB(20, 22, 36), Parent = main })
		Kit.new("UIStroke", { Color = if sel and sel.Slot == slot then Color3.new(1, 1, 1) else Color3.fromRGB(70, 76, 104), Thickness = 1.5, Parent = plate })
		if not equipped[slot] and not isPartner then
			slotTiles[slot] = plate
			Kit.label({ Size = UDim2.fromScale(1, 1), Text = "+", TextSize = 26, TextColor3 = Color3.fromRGB(90, 98, 130), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, Parent = plate })
			local hit = Kit.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Parent = plate })
			hit.Activated:Connect(function()
				extra.SkillSel = { Target = math.min(slot, #equipped + 1) }
				redraw()
			end)
		end
	end
	for slot, id in ipairs(equipped) do
		local def = Abilities[id]
		if def then
			local tile = Icons.Skill(main, def, skillProps(me, id, { Size = UDim2.fromOffset(52, 52), Position = UDim2.fromOffset((slot - 1) * 58, 16), Level = if isPartner then levels[slot] else (((me.SkillInfo or {})[id] or {}).Rank or levels[slot]), GlyphMax = 38, BadgePos = UDim2.new(0, -4, 1, -13) })) -- bottom left: the X covers the top right corner
			slotTiles[slot] = tile
			if not isPartner and #equipped > 1 then -- unequip
				local x = Kit.button({ Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset((slot - 1) * 58 + 36, 8), Text = "X", TextSize = 10, BackgroundColor3 = C.Down, ZIndex = 12, Parent = main }, function()
					table.remove(equipped, slot)
					extra.SkillSel = { Slot = math.min(slot, #equipped) }
					save(equipped)
				end)
				x.Active = true
				Kit.Hover(x, function() return "Unequip this skill" end)
			end
			Kit.Hover(tile, function() return Tips.Skill(def, levels[slot] or 1) end)
			attach(tile, def, sel.Slot == slot, function()
				extra.SkillSel = { Slot = slot }
				redraw()
			end, function(pointer)
				local to = dropOnSlot(pointer)
				if to and to ~= slot then
					equipped[slot], equipped[to] = equipped[to], equipped[slot]
					extra.SkillSel = { Slot = to }
					save(equipped)
				end
			end)
			Kit.label({ Size = UDim2.fromOffset(12, 12), Position = UDim2.fromOffset(3 + (slot - 1) * 58, 17), Text = tostring(slot), TextSize = 10, TextWrapped = false, TextColor3 = C.Dim, ZIndex = 8, Parent = main })
			local el = tidesOn and attuneMap[id] and TideConfig.Elements[attuneMap[id]]
			if el then -- the attuned element's glyph in the slot's corner
				Kit.label({ Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(36 + (slot - 1) * 58, 52), Text = el.Glyph, TextSize = 13, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 12, Parent = main })
			end
		end
	end

	-- passives (yours only; the partner's are shown on the Hero page)
	if not isPartner then
		Kit.label({ Size = UDim2.fromOffset(150, 14), Position = UDim2.fromOffset(244, 0), Text = "PASSIVES", TextSize = 11, TextColor3 = C.Dim, Font = Enum.Font.GothamBold, Parent = main })
		for slot = 1, Passives.SLOTS do
			local locked = slot > (me.PassiveSlots or 0)
			local pdef = not locked and PassiveCfg.Defs[pEquipped[slot]] or nil
			local tile = Icons.Passive(main, pdef, { Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(244 + (slot - 1) * 50, 20), Level = if pdef then (me.PassiveLevels or {})[slot] else nil, Locked = locked, Milestone = locked, LockText = if locked then slotUnlockText(slot) else nil })
			if pdef then
				Kit.Hover(tile, function() return Tips.Passive(pdef, (me.PassiveLevels or {})[slot] or 1) end)
			end
			passiveTiles[slot] = tile
			if pdef then
				local x = Kit.button({ Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(244 + (slot - 1) * 50 + 32, 14), Text = "X", TextSize = 9, BackgroundColor3 = C.Down, ZIndex = 12, Parent = main }, function()
					table.remove(pEquipped, slot)
					extra.SkillSel = { PSlot = math.max(1, math.min(slot, #pEquipped)) }
					equipPassives()
				end)
				Kit.Hover(x, function() return "Unequip this passive" end)
			end
			attach(tile, nil, sel.PSlot == slot, function()
				extra.SkillSel = { PSlot = slot }
				redraw()
			end, if pdef then function(pointer)
				local to = dropOnPassive(pointer)
				if to and to ~= slot and to <= (me.PassiveSlots or 0) and to <= #pEquipped then
					pEquipped[slot], pEquipped[to] = pEquipped[to], pEquipped[slot]
					extra.SkillSel = { PSlot = to }
					equipPassives()
				end
			end else nil, if pdef then ghostOf(pdef) else nil)
		end
	else
		Kit.label({ Size = UDim2.fromOffset(140, 50), Position = UDim2.fromOffset(244, 18), Text = "Edits here change how your partner's ghost fights. Level-ups happen on their side.", TextSize = 10, TextColor3 = C.Dim, Parent = main })
	end

	local poolY = 72
	if not isPartner then
		-- the path pick lives on Hero > Path since 2026-12-06 (owner: it changes more than skills)
		if #(me.SubclassChoices or {}) > 0 then
			Kit.label({ Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, poolY), Text = "★ A path is waiting: Hero > Path", TextSize = 11, TextColor3 = C.Accent, Font = Enum.Font.GothamBold, Parent = main })
			poolY += 18
		end
	end

	local pool = Kit.new("ScrollingFrame", {
		Name = "SkillPool", -- attach() looks for this name
		Size = UDim2.new(1, 0, 1, -poolY), Position = UDim2.fromOffset(0, poolY), BackgroundColor3 = Color3.fromRGB(24, 27, 42), BorderSizePixel = 0,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, ScrollingDirection = Enum.ScrollingDirection.Y, Parent = main,
	})
	Kit.corner(8).Parent = pool
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 6), Parent = pool })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = pool })
	local order = 0
	local function nextOrder()
		order += 1
		return order
	end
	local function section(text)
		Kit.label({ Size = UDim2.new(1, 0, 0, 14), Text = text, TextSize = 11, TextColor3 = C.Dim, Font = Enum.Font.GothamBold, LayoutOrder = nextOrder(), Parent = pool })
	end
	local function iconGrid()
		local g = Kit.frame({ Size = UDim2.new(1, 0, 0, 10), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, NoCorner = true, LayoutOrder = nextOrder(), Parent = pool })
		Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(48, 48), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = g })
		return g
	end

	local owned, locked = {}, {}
	if isPartner then
		for id in pairs(ownedSet) do
			if Abilities[id] and not table.find(equipped, id) then
				table.insert(owned, id)
			end
		end
		table.sort(owned)
	else
		for _, id in ipairs(Skills.Pool(me.ClassId, me.SubclassId)) do
			if Abilities[id] and not table.find(equipped, id) then
				table.insert(if ownedSet[id] then owned else locked, id)
			end
		end
	end
	local function levelOf(id)
		local info = (me.SkillInfo or {})[id]
		return info and info.Level or 0
	end
	table.sort(owned, function(a, b)
		if levelOf(a) ~= levelOf(b) then
			return levelOf(a) > levelOf(b)
		end
		return a < b
	end)
	if not isPartner and me.SkillCollection then
		-- the skill collection (2026-12-15): every level of every owned skill adds Attack and Health, worn or not
		local col = me.SkillCollection
		local line = Kit.label({ Size = UDim2.new(1, 0, 0, 16), RichText = true, TextSize = 11, LayoutOrder = nextOrder(), Parent = pool,
			Text = ("📚 Skill collection: %d levels  %s"):format(col.Levels or 0, Kit.tint(("+%.1f%% Attack and Health"):format(col.Percent or 0), C.Good)) })
		Kit.Hover(line, function()
			return "Every level above 1 of every skill you own adds Attack and Health, worn or not. Gold levels skills; spare copies give them stars."
		end)
	end
	section((if isPartner then "THEIR SKILLS" else "UNLOCKED") .. (if Kit.Touch then "  (tap one, then Equip)" else "  (drag onto a slot)"))
	if #owned == 0 then
		Kit.label({ Size = UDim2.new(1, 0, 0, 16), Text = if isPartner then "Everything they own is equipped" else "Everything you own is equipped", TextSize = 11, TextColor3 = C.Dim, LayoutOrder = nextOrder(), Parent = pool })
	else
		local g = iconGrid()
		for _, id in ipairs(owned) do
			local def = Abilities[id]
			local tile = Icons.Skill(g, def, if isPartner then { GlyphMax = 34 } else skillProps(me, id, { Level = (me.SkillInfo or {})[id] and (me.SkillInfo[id].Rank or me.SkillInfo[id].Level) or nil, GlyphMax = 34 }))
			Kit.Hover(tile, function() return Tips.Skill(def, if isPartner then 1 else ((me.SkillInfo or {})[id] or {}).Level or 1) end)
			attach(tile, def, sel.Id == id, function()
				extra.SkillSel = { Id = id, Target = sel.Slot or sel.Target }
				redraw()
			end, function(pointer)
				local to = dropOnSlot(pointer)
				if to then
					to = math.min(to, #equipped + 1)
					equipped[to] = id
					extra.SkillSel = { Slot = to }
					save(equipped)
				end
			end)
		end
	end
	if #locked > 0 then
		section("LOCKED")
		local g = iconGrid()
		for _, id in ipairs(locked) do
			local def = Abilities[id]
			local tile = Icons.Skill(g, def, { Locked = true, GlyphMax = 34 })
			Kit.Hover(tile, function() return Tips.Skill(def, 1) end)
			attach(tile, def, sel.Id == id, function()
				extra.SkillSel = { Id = id }
				redraw()
			end)
		end
	end
	-- the path split (2026-11-29): class skills and passives your path closes stay owned but cannot be used
	if not isPartner and me.SubclassId then
		local closedSkills = {}
		for id in pairs(Subclasses.Closed(me.SubclassId)) do
			if Abilities[id] and ownedSet[id] then
				table.insert(closedSkills, id)
			end
		end
		local closedPassives = {}
		for id in pairs(Subclasses.ClosedPassives(me.SubclassId)) do
			if PassiveCfg.Defs[id] then
				table.insert(closedPassives, id)
			end
		end
		table.sort(closedSkills)
		table.sort(closedPassives)
		if #closedSkills + #closedPassives > 0 then
			section("CLOSED BY YOUR PATH")
			local g = iconGrid()
			for _, id in ipairs(closedSkills) do
				local def = Abilities[id]
				local tile = Icons.Skill(g, def, { Locked = true, GlyphMax = 34 })
				Kit.Hover(tile, function()
					return Tips.Skill(def, 1) .. "\n<i>Your path closes this skill. It stays in your collection.</i>"
				end)
			end
			for _, id in ipairs(closedPassives) do
				local pdef = PassiveCfg.Defs[id]
				local tile = Icons.Passive(g, pdef, { Locked = true, GlyphMax = 34 })
				Kit.Hover(tile, function()
					return ("<b>%s</b>\n%s\n<i>Your path closes this passive.</i>"):format(pdef.DisplayName, pdef.Description)
				end)
			end
		end
	end
	if not isPartner then
		if focus == "Passives" then
			order = -1000 -- the passive list leads the pool when the Passives tab is picked
		end
		section("PASSIVES")
		local g = iconGrid()
		local any = false
		local passivePool = table.clone(Passives.Pool(me.ClassId, me.SubclassId))
		table.sort(passivePool, function(a, b) -- unlocked first, then by the stage that opens them
			local ua, ub = Passives.IsUnlocked(a, me.Frontier), Passives.IsUnlocked(b, me.Frontier)
			if ua ~= ub then
				return ua
			end
			return (PassiveCfg.Defs[a].UnlockStage or 1) < (PassiveCfg.Defs[b].UnlockStage or 1)
		end)
		for _, id in ipairs(passivePool) do
			if not table.find(pEquipped, id) then
				any = true
				local pdef = PassiveCfg.Defs[id]
				local open = Passives.IsUnlocked(id, me.Frontier)
				local tile = Icons.Passive(g, pdef, { Locked = not open, Milestone = not open, LockText = if open then nil else ("Stage " .. tostring(pdef.UnlockStage or 1)) })
				Kit.Hover(tile, function() return Tips.Passive(pdef, 1) end)
				attach(tile, nil, sel.PId == id, function()
					extra.SkillSel = { PId = id, Target = sel.PSlot or sel.Target }
					redraw()
				end, if open then function(pointer)
					local to = dropOnPassive(pointer)
					if to and to <= (me.PassiveSlots or 0) then
						to = math.min(to, #pEquipped + 1)
						pEquipped[to] = id
						extra.SkillSel = { PSlot = to }
						equipPassives()
					end
				end else nil, ghostOf(pdef))
			end
		end
		if not any then
			Kit.label({ Size = UDim2.new(1, 0, 0, 16), Text = "Every passive is equipped", TextSize = 11, TextColor3 = C.Dim, Parent = g })
		end
	end

	-- RIGHT: the selected skill ---------------------------------------------------
	local right = panelFrame(area, MAIN_W + GAP, DETAIL_W)
	if isPassive then
		local pdef, slot
		if sel.PSlot then
			slot = sel.PSlot
			pdef = if slot <= (me.PassiveSlots or 0) then PassiveCfg.Defs[pEquipped[slot]] else nil
		else
			pdef = PassiveCfg.Defs[sel.PId]
		end
		if not pdef then
			local text = "Empty passive slot.\nPick an unlocked passive from the list to put in it."
			if slot and slot > (me.PassiveSlots or 0) then
				local unlock
				for _, u in ipairs(PassiveCfg.SlotUnlocks) do
					if u.Slots >= slot and not unlock then
						unlock = u.Stage
					end
				end
				text = ("Passive slot %d is locked.\nReach stage %s to open it."):format(slot, tostring(unlock or "?"))
			end
			Kit.label({ Size = UDim2.new(1, -16, 0, 60), Position = UDim2.fromOffset(8, 8), Text = text, TextColor3 = C.Dim, TextYAlignment = Enum.TextYAlignment.Top, Parent = right })
			return
		end
		local plevel = if slot then (me.PassiveLevels or {})[slot] or 1 else 1
		local lines = { Tips.Passive(pdef, plevel) }
		for _, r in ipairs(Passives.Rows(pdef.Id, plevel)) do
			table.insert(lines, Kit.tint(r.Label .. ": ", C.Dim) .. tostring(r.Value))
		end
		Kit.label({ Size = UDim2.new(1, -16, 1, -72), Position = UDim2.fromOffset(8, 6), Text = table.concat(lines, "\n"), RichText = true, TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top, Parent = right })
		if slot then
			local cost = Economy.PassiveSlotLevelCost(plevel)
			actionButton(right, cost and ("Level up  -  " .. cost .. "g") or "Max level", 0, C.Up, function()
				if cost then
					call("LevelPassiveSlot", slot)
				end
			end).Position = UDim2.new(0, 8, 1, -96)
			actionButton(right, "Unequip", 0, C.Down, function()
				table.remove(pEquipped, slot)
				extra.SkillSel = { PSlot = math.max(1, math.min(slot, #pEquipped)) }
				equipPassives()
			end).Position = UDim2.new(0, 8, 1, -62)
			note(right, "Pick an unlocked passive to swap it in.", -30)
		elseif Passives.IsUnlocked(pdef.Id, me.Frontier) then
			local target = math.clamp(sel.Target or (#pEquipped + 1), 1, math.min(#pEquipped + 1, math.max(me.PassiveSlots or 1, 1)))
			local swapOut = PassiveCfg.Defs[pEquipped[target]]
			actionButton(right, ("Equip in passive slot %d"):format(target), 0, C.Up, function()
				pEquipped[target] = pdef.Id
				extra.SkillSel = { PSlot = target }
				equipPassives()
			end).Position = UDim2.new(0, 8, 1, -64)
			note(right, swapOut and ("Replaces " .. swapOut.DisplayName .. ". Select a passive slot first to choose which.") or "Goes in the first free slot.", -34, 30)
		else
			note(right, ("Unlocks when you reach stage %d."):format(pdef.UnlockStage or 1), -48)
		end
		return
	end
	if not selectedDef then
		Kit.label({ Size = UDim2.new(1, -16, 0, 40), Position = UDim2.fromOffset(8, 8), Text = "Pick a skill to see its details.", TextColor3 = C.Dim, Parent = right })
		return
	end
	local isEquipped = sel.Slot ~= nil
	local isOwned = ownedSet[selectedId] == true
	local info = if isPartner then nil else (me.SkillInfo or {})[selectedId]
	local level = if isEquipped then (levels[sel.Slot] or 1) elseif info and info.CombatLevel then info.CombatLevel else 1
	local header = ""
	if info and isOwned then
		-- (2026-12-16) a skill levels up to the hero's level: gold, a spare copy or a Skill Tome
		header = ("%s\n"):format(Kit.tint(("Level %d / %d  (your level caps it)"):format(info.Rank, info.Cap or info.MaxRank), C.Dim))
		local stars = info.Stars or 0
		local starLine = Kit.tint(string.rep("★", stars) .. string.rep("☆", (info.MaxStars or 5) - stars), Color3.fromRGB(255, 200, 70))
		local boost = starBoostText(stars)
		header ..= ("%s  %s\n"):format(starLine, Kit.tint(if boost ~= "" then boost else "no stars yet", C.Dim))
	end
	local attuneRow = tidesOn and isEquipped
	local bottom = (if isOwned and not isPartner then 160 elseif not isOwned and not isPartner then 136 else 104)
	Kit.label({ Size = UDim2.new(1, -16, 1, -(bottom + (if attuneRow then 30 else 0))), Position = UDim2.fromOffset(8, 6), Text = header .. Tips.Skill(selectedDef, level), RichText = true, TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top, Parent = right })
	if attuneRow then
		-- attune this skill: None, then each element (free, any time, this season only)
		local choices = { false }
		for _, id in ipairs(TideConfig.Attunable) do -- (Void is for monsters only)
			table.insert(choices, id)
		end
		local current = attuneMap[selectedId]
		for index, element in ipairs(choices) do
			local def = element and TideConfig.Elements[element]
			local on = (element or nil) == current
			local color = if def then Color3.fromRGB(def.Color[1], def.Color[2], def.Color[3]) else C.Panel
			local b = Kit.button({ Size = UDim2.new(1 / #choices, -3, 0, 24), Position = UDim2.new((index - 1) / #choices, if index == 1 then 8 else 4, 1, -(bottom + 28)), Text = if def then def.Glyph .. def.Short else "None", TextSize = 10, BackgroundColor3 = if on then color:Lerp(Color3.new(0, 0, 0), 0.35) else C.Panel, TextColor3 = if on then Color3.new(1, 1, 1) else C.Text, Parent = right }, function()
				attune(selectedId, element or nil)
			end)
			if on then
				Kit.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b }) -- Border: on a button it outlined the letters
			end
			Kit.Hover(b, function()
				if not def then
					return "No element: plain damage against everything."
				end
				local beats, weakTo, hitBy = {}, {}, {}
				for _, other in ipairs(TideConfig.Order) do
					local name = TideConfig.Elements[other].Short
					if TideConfig.Beats[element][other] then
						table.insert(beats, name)
					end
					if TideConfig.Beats[other][element] then
						table.insert(hitBy, name)
						if not TideConfig.Beats[element][other] then
							table.insert(weakTo, name)
						end
					end
				end
				local a = TideConfig.Attune
				local lines = { ("<b>%s %s</b>"):format(def.Glyph, def.Short), ("▲ +%d%% damage vs %s monsters"):format(math.floor((a.Strong - 1) * 100 + 0.5), table.concat(beats, ", ")) }
				if #weakTo > 0 then
					table.insert(lines, ("▼ %d%% damage vs %s monsters"):format(math.floor((a.Weak - 1) * 100 + 0.5), table.concat(weakTo, ", ")))
				end
				table.insert(lines, ("%s monsters hit you +%d%% harder while this skill is equipped"):format(table.concat(hitBy, ", "), math.floor((a.Exposed - 1) * 100 + 0.5)))
				return table.concat(lines, "\n")
			end)
		end
	end

	-- 2026-12-28: Skill Shards buy a copy of this skill (unlocks it when not owned); spare copies salvage into shards
	local function shardButtons(y, ownedRow)
		local shards = me.Shards or 0
		local inPool = table.find(Skills.Pool(me.ClassId, me.SubclassId), selectedId) ~= nil
		local maxed = info and info.StarCost == nil
		local canBuy = inPool and not maxed and shards >= ShopCfg.CopyCost
		local buyBtn = actionButton(right, ("💠 Buy copy  %s"):format(Short(ShopCfg.CopyCost)), 0, if canBuy then C.Up else C.Panel, function()
			if canBuy then
				call("BuySkillCopy", selectedId)
			end
		end)
		buyBtn.Size = UDim2.new(if ownedRow then 0.5 else 1, if ownedRow then -10 else -16, 0, 28)
		buyBtn.Position = UDim2.new(0, 8, 1, y)
		buyBtn.Active = canBuy
		Kit.Hover(buyBtn, function()
			local why = if not inPool then "\nNot in your wish pool (your path closes it)." elseif maxed then "\nThis skill has every star." else ""
			return ("Skill Shards buy one copy of THIS skill%s. You have %s shards.\nShards come from every stage you clear, quests and the daily gift, and from salvaging copies.%s"):format(
				if ownedRow then " (a spare copy, for its stars)" else " (unlocks it)", Short(shards), why)
		end)
		if ownedRow then
			local canSalvage = info and info.CanSalvage
			local salBtn = actionButton(right, ("Salvage copies  +%s"):format(Short((info and info.Copies or 0) * ShopCfg.SalvageShards)), 0, if canSalvage then C.Down else C.Panel, function()
				if canSalvage then
					call("SalvageSkillCopies", selectedId, "All")
				end
			end)
			salBtn.Size = UDim2.new(0.5, -6, 0, 28)
			salBtn.Position = UDim2.new(0.5, -2, 1, y)
			salBtn.Active = canSalvage == true
			Kit.Hover(salBtn, function() return ("Turn every spare copy of this skill into %d Skill Shards each. Use it on skills you do not play, then buy copies of the ones you do."):format(ShopCfg.SalvageShards) end)
		end
	end

	-- 2026-12-16 (owner): gold levels a skill up to your level; a Skill Tome is a level at once
	local function progressButtons()
		if not info then
			return
		end
		local atCap = info.Rank >= (info.Cap or info.MaxRank)
		local goldText
		if info.Rank >= info.MaxRank then
			goldText = "Max level"
		elseif atCap then
			goldText = "At your level"
		else
			goldText = ("Level up  %sg"):format(Short(info.GoldCost or 0))
		end
		local goldBtn = actionButton(right, goldText, 0, if info.CanGold then C.Up else C.Panel, function()
			if info.CanGold then
				call("LevelUpSkill", selectedId, "Gold", 1)
			end
		end)
		goldBtn.Size = UDim2.new(0.62, -10, 0, 28)
		goldBtn.Position = UDim2.new(0, 8, 1, -150)
		goldBtn.Active = info.CanGold == true
		Kit.Hover(goldBtn, function() return "Gold raises the skill one level, up to your hero's level. Each level costs a bit more." end)
		local maxBtn = actionButton(right, "Max", 0, if info.CanGold then C.Up else C.Panel, function()
			if info.CanGold then
				call("LevelUpSkill", selectedId, "Gold", "Max")
			end
		end)
		maxBtn.Size = UDim2.new(0.38, -6, 0, 28)
		maxBtn.Position = UDim2.new(0.62, -2, 1, -150)
		maxBtn.Active = info.CanGold == true
		Kit.Hover(maxBtn, function() return "As many levels as your gold buys, up to your hero's level." end)
		-- 2026-12-28: spare copies buy STARS (gold cannot)
		local starText = if info.StarCost == nil then "★ All stars" else ("★ Star up  %d / %d"):format(info.Copies or 0, info.StarCost)
		local starBtn = actionButton(right, starText, 0, if info.CanStar then C.Up else C.Panel, function()
			if info.CanStar then
				call("LevelUpSkill", selectedId, "Star")
			end
		end)
		starBtn.Size = UDim2.new(0.5, -10, 0, 28)
		starBtn.Position = UDim2.new(0, 8, 1, -118)
		starBtn.Active = info.CanStar == true
		Kit.Hover(starBtn, function()
			local lines = { "<b>Skill stars</b>: spare copies of this skill (skill wishes, or bought with shards) buy stars. Gold cannot." }
			for i = 1, StarCfg.Max do
				local mark = if i <= (info.Stars or 0) then "★" else "☆"
				table.insert(lines, ("%s %d: %s  (%d copies)"):format(mark, i, starBoostText(i, i - 1), StarCfg.Copies[i]))
			end
			table.insert(lines, ("With every star, more copies pay %d shards each."):format(SkillCfg.CopyShards))
			return table.concat(lines, "\n")
		end)
		local tomeBtn = actionButton(right, ("📘 Use tome (%d)"):format(info.Tomes or 0), 0, if info.CanTome then C.Up else C.Panel, function()
			if info.CanTome then
				call("LevelUpSkill", selectedId, "Tome")
			end
		end)
		tomeBtn.Size = UDim2.new(0.5, -6, 0, 28)
		tomeBtn.Position = UDim2.new(0.5, -2, 1, -118)
		tomeBtn.Active = info.CanTome == true
		Kit.Hover(tomeBtn, function() return "A Skill Tome gives one level to ANY skill below your hero's level. Tomes come from stage bosses (first clear), dungeon full clears and the daily quest bonus." end)
		shardButtons(-86, true)
	end

	if isEquipped then
		if not isPartner then
			progressButtons()
		end
		if not isPartner and #equipped > 1 then
			actionButton(right, "Unequip", 0, C.Down, function()
				table.remove(equipped, sel.Slot)
				extra.SkillSel = { Slot = math.min(sel.Slot, #equipped) }
				save(equipped)
			end).Position = UDim2.new(0, 8, 1, -50)
		end
		note(right, "Drag icons to reorder them.", -20, 18)
	elseif isOwned then
		local target = math.clamp(sel.Target or (#equipped + 1), 1, math.min(#equipped + 1, Skills.SLOTS))
		local swapOut = Abilities[equipped[target]]
		if not isPartner then
			progressButtons()
		end
		actionButton(right, if swapOut then ("Equip in slot %d (swap)"):format(target) else ("Equip in slot %d"):format(target), 0, C.Up, function()
			equipped[target] = selectedId
			extra.SkillSel = { Slot = target }
			save(equipped)
		end).Position = UDim2.new(0, 8, 1, -50)
		note(right, swapOut and ("Replaces " .. swapOut.DisplayName .. (if Kit.Touch then "." else ". Or drag the icon onto any slot.")) or "", -20, 18)
	else
		local picks = me.SkillPicks or 0
		if not isPartner then
			shardButtons(-130, false)
		end
		actionButton(right, ("Unlock with a pick  (%d)"):format(picks), 0, C.Up, function()
			call("UnlockSkillWithPick", selectedId)
		end).Position = UDim2.new(0, 8, 1, -98)
		note(right, ("Win it at the Wishing Tree in the plaza (you have %d skill tickets)."):format(((state.Player.Wishing and state.Player.Wishing.Skill) or {}).Tickets or 0), -64, 56)
	end
end

return SkillsScreen
