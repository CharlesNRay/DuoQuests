--[[
	Shops (ModuleScript): the plaza NPC screens. The server only accepts these actions while
	you stand near the NPC (World.SHOP_RANGE), and Main closes the panel when you walk away.

	  Shops.Merchant(container, state, call, extra)   sell bagged gear, one piece or in bulk
	  Shops.Blacksmith(container, state, call, extra) upgrade worn or bagged gear with gold
	  Shops.PetStore(container, state, call, extra)   eggs, pet gear crates and pet food
	  Shops.Trainer(container, state, call, extra)    level the skill slots with gold
	  Shops.RuneCarver(container, state, call, extra) carve runes onto gear, buy rune pouches
]]
local Short = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Util.NumberFormat).Short
local Kit = require(script.Parent.Kit)
local Icons = require(script.Parent.Icons)
local Tips = require(script.Parent.Tips)
local Gear = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Gear)
local GearConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Gear)
local C = Kit.Colors

local Shops = {}

local function list(container, top)
	Kit.clear(container)
	local scroll = Kit.new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, -top), Position = UDim2.fromOffset(0, top), BackgroundTransparency = 1, BorderSizePixel = 0,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, Parent = container,
	})
	Kit.new("UIListLayout", { Padding = UDim.new(0, 6), Parent = scroll })
	return scroll
end

local function row(parent, height)
	return Kit.frame({ Size = UDim2.new(1, -10, 0, height), BackgroundColor3 = C.PanelLight, Parent = parent })
end

local function nameOf(item)
	return item.Name .. ((item.Upgrade or 0) > 0 and ("  +" .. item.Upgrade) or "")
end

local function fmt(v)
	if v < 10 then
		return ("%.1f"):format(v)
	end
	return tostring(math.floor(v + 0.5))
end

local function gold(state)
	return state.Player.Gold
end

-- Merchant -----------------------------------------------------------------
-- Buy (a bigger bag) or Sell (bagged gear, one piece, by rarity, or auto-sell as it drops). Worn gear is never in the bag.
-- (2026-12-15, owner) talking to a shopkeeper asks first: Buy or Sell? extra[key] holds the choice (Main clears it when
-- the shopkeeper is talked to). Returns the mode, or nil after drawing the question.
local function askMode(container, extra, key, buyText, sellText, redraw)
	local mode = extra[key]
	if mode == "Buy" or mode == "Sell" then
		return mode
	end
	Kit.clear(container) -- (the panel can still hold the last page drawn in it)
	Kit.label({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 20), Text = "\"What would you like to do?\"", TextSize = 18, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, Parent = container })
	for index, choice in ipairs({ { "Buy", "🛒 Buy", buyText }, { "Sell", "💰 Sell", sellText } }) do
		local b = Kit.button({ Size = UDim2.new(0.5, -24, 0, 110), Position = UDim2.new((index - 1) * 0.5, 12, 0, 64), Text = choice[2] .. "\n" .. choice[3], TextSize = 16, BackgroundColor3 = if index == 1 then C.Up else C.Accent, TextColor3 = if index == 1 then C.Text else C.Bg, Parent = container }, function()
			extra[key] = choice[1]
			redraw()
		end)
		b.TextWrapped = true
	end
	return nil
end

-- the Buy | Sell switch at the top right of a shop page
local function modeTabs(container, extra, key, redraw)
	for index, name in ipairs({ "Buy", "Sell" }) do
		local on = extra[key] == name
		Kit.button({ Size = UDim2.fromOffset(56, 26), Position = UDim2.new(1, -118 + (index - 1) * 60, 0, 0), Text = name, TextSize = 12, BackgroundColor3 = if on then C.Accent else C.Panel, TextColor3 = if on then C.Bg else C.Text, Parent = container }, function()
			extra[key] = name
			redraw()
		end)
	end
end

-- "Auto-sell drops: [Off] [Common -] ..." (that rarity and below; upgrades for your worn slots are kept)
local function autoSellRow(parent, y, state, call, kind, rarities)
	local current = ((state.Player.AutoSell or {})[kind]) or ""
	local options = { "" }
	for _, rarity in ipairs(rarities) do
		if rarity ~= "Legendary" then
			table.insert(options, rarity)
		end
	end
	for index, rarity in ipairs(options) do
		local on = current == rarity
		local b = Kit.button({ Size = UDim2.new(1 / #options, -4, 0, 24), Position = UDim2.new((index - 1) / #options, 0, 0, y), Text = if rarity == "" then "Off" else rarity .. (if index > 2 then " & below" else ""), TextSize = 10, TextWrapped = false, BackgroundColor3 = if on then C.PanelLight else C.Panel, TextColor3 = if rarity == "" then C.Text else Kit.rarityColor(rarity), Parent = parent }, function()
			call("SetAutoSell", kind, rarity)
		end)
		if on then
			Kit.new("UIStroke", { Color = C.Accent, Thickness = 2, Parent = b })
		end
		Kit.Hover(b, function()
			return if rarity == "" then "Auto-sell is off: nothing sells by itself." else ("New drops that are %s or lower sell the moment they drop. Upgrades for what you wear, set pieces and lucky finds are always kept."):format(rarity)
		end)
	end
end

function Shops.Merchant(container, state, call, extra)
	container:SetAttribute("ScrollKey", "Merchant") -- Kit.KeepScroll: its own redraws keep the list where it was
	extra = extra or {}
	local function redraw()
		Kit.clear(container)
		Shops.Merchant(container, extra.State or state, call, extra)
	end
	-- Buy = a bigger bag; Sell = your gear (supplies are gone: no timed boosts in an idle game, owner 2026-12-15)
	local mode = askMode(container, extra, "MerchantMode", "a bigger gear bag", "gear from your bag\n(worn gear is never sold)", redraw)
	if mode == nil then
		return
	end
	local tab = if mode == "Buy" then "Bag" else "Sell"
	local gear = state.Player.Gear
	local scroll = list(container, if tab == "Sell" then 108 else 44)
	Kit.label({ Size = UDim2.new(0.3, 0, 0, 40), Text = ("Gold: %s\nBag %d/%d"):format(Short(gold(state)), #gear.Inventory, gear.Cap), TextColor3 = C.Accent, TextSize = 13, Parent = container })
	modeTabs(container, extra, "MerchantMode", redraw)
	if tab == "Bag" then
		local cost = gear.BagCost
		Kit.label({ Size = UDim2.new(1, 0, 0, 44), Text = ("Your bag holds %d pieces of gear (%d in use).\nEach upgrade adds %d slots."):format(gear.Cap, #gear.Inventory, gear.BagStep or 5), TextColor3 = C.Text, TextSize = 14, TextWrapped = true, Parent = scroll })
		if cost then
			local can = gold(state) >= cost
			local b = Kit.button({ Size = UDim2.new(1, -8, 0, 46), Text = ("Upgrade bag  (+%d slots)  -  %s gold"):format(gear.BagStep or 5, Short(cost)), TextSize = 15, BackgroundColor3 = if can then C.Up else C.Panel, TextColor3 = if can then C.Text else C.Dim, Parent = scroll }, function()
				if can then
					call("UpgradeBag")
				end
			end)
			b.Active = can
		else
			Kit.label({ Size = UDim2.new(1, 0, 0, 30), Text = "Your bag is as big as it gets.", TextColor3 = C.Good, TextSize = 14, Parent = scroll })
		end
		return
	end

	-- ticked rarities are sold by the one Sell button (set pieces and upgraded gear are always kept)
	local RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
	extra.SellRarities = extra.SellRarities or { Common = true }
	local picked, count, goldTotal = {}, 0, 0
	for _, rarity in ipairs(RARITIES) do
		if extra.SellRarities[rarity] then
			table.insert(picked, rarity)
		end
	end
	for _, item in ipairs(gear.Inventory) do
		if extra.SellRarities[item.Rarity] and not item.SetId and (item.Upgrade or 0) == 0 and not item.Locked then
			count += 1
			goldTotal += item.SellValue or 0
		end
	end
	local can = count > 0
	local sellButton = Kit.button({ Size = UDim2.new(0.36, -4, 0, 34), Position = UDim2.new(0.31, 0, 0, 0), Text = if can then ("Sell (%d items)\n+%sg"):format(count, Short(goldTotal)) else "Sell\n(none ticked)", TextSize = 12, BackgroundColor3 = if can then C.Accent else C.Panel, TextColor3 = if can then C.Bg else C.Dim, Parent = container }, function()
		if can then
			call("SellBulk", picked)
		end
	end)
	sellButton.Active = can
	for index, rarity in ipairs(RARITIES) do
		local on = extra.SellRarities[rarity] == true
		Kit.button({ Size = UDim2.new(0.2, -4, 0, 28), Position = UDim2.new((index - 1) * 0.2, 0, 0, 40), Text = (if on then "☑ " else "☐ ") .. rarity, TextSize = 12, TextWrapped = false, TextColor3 = Kit.rarityColor(rarity), BackgroundColor3 = if on then C.PanelLight else C.Panel, Parent = container }, function()
			extra.SellRarities[rarity] = if on then nil else true
			Kit.KeepScroll(container, "Merchant", function() Shops.Merchant(container, state, call, extra) end) -- ticking a box keeps your place in the list
		end)
	end

	do -- auto-sell sits under the ticked rarities, its label inside a strip of its own
		local strip = Kit.frame({ Size = UDim2.new(1, -110, 0, 26), Position = UDim2.fromOffset(110, 74), BackgroundTransparency = 1, NoCorner = true, Parent = container })
		Kit.label({ Size = UDim2.fromOffset(106, 24), Position = UDim2.fromOffset(0, 74), Text = "Auto-sell drops:", TextSize = 11, TextColor3 = C.Dim, TextWrapped = false, Parent = container })
		autoSellRow(strip, 0, state, call, "Gear", RARITIES)
	end

	local shown = 0
	for _, item in ipairs(gear.Inventory) do
		shown += 1
		local cmp = Tips.Compare(item, gear)
		local r = row(scroll, 54)
		r.LayoutOrder = shown
		Icons.Item(r, item, { Size = UDim2.fromOffset(42, 42), Position = UDim2.fromOffset(8, 6) })
		Kit.Hover(r, function() return Tips.Item(item, gear) end)
		local mark = if cmp.Verdict == "Up" then "  ▲ better than worn" elseif cmp.Verdict == "Down" then "  ▼ worse than worn" else ""
		Kit.label({ Size = UDim2.new(1, -206, 1, 0), Position = UDim2.fromOffset(60, 0), Text = ("%s%s\n%s  %s%s  (IP %s)"):format(nameOf(item), mark, item.Slot, item.StatText, if item.SecondText then ", " .. item.SecondText else "", Short(item.ItemPower or 0)), TextColor3 = if cmp.Verdict == "Up" then C.Good else C.Text, TextSize = 13, Parent = r })
		Kit.button({ Size = UDim2.fromOffset(34, 40), Position = UDim2.new(1, -142, 0.5, -20), Text = if item.Locked then "★" else "☆", TextSize = 18, BackgroundColor3 = if item.Locked then C.Accent else C.Panel, TextColor3 = if item.Locked then Color3.fromRGB(30, 24, 10) else C.Text, Parent = r }, function()
			call("LockGear", item.Id, not item.Locked)
		end)
		local sellOne = Kit.button({ Size = UDim2.fromOffset(96, 40), Position = UDim2.new(1, -102, 0.5, -20), Text = if item.Locked then "Locked" else "Sell " .. item.SellValue .. "g", BackgroundColor3 = C.Panel, TextColor3 = if item.Locked then C.Dim else C.Text, Parent = r }, function()
			if not item.Locked then
				call("SellGear", item.Id)
			end
		end)
		sellOne.Active = not item.Locked
	end
	if shown == 0 then
		Kit.label({ Size = UDim2.new(1, 0, 0, 60), Text = "\"Nothing to sell? Come back with loot!\"\nWin fights to find gear. Worn gear is never sold here.", TextColor3 = C.Dim, Parent = scroll })
	else
		Kit.label({ Size = UDim2.new(1, 0, 0, 34), Text = "Ticked sales keep set pieces and upgraded items. ★ locked pieces are never sold, not even by Sell all.", TextColor3 = C.Dim, TextSize = 12, Parent = scroll })
		-- Sell all: everything in the bag that is not locked (worn gear is never in the bag). Click twice.
		local allCount, allGold = 0, 0
		for _, it in ipairs(gear.Inventory) do
			if not it.Locked then
				allCount += 1
				allGold += it.SellValue or 0
			end
		end
		local armed = extra.SellAllArmed == true
		local allButton = Kit.button({ Size = UDim2.new(1, -8, 0, 36), Text = if allCount == 0 then "Sell all (everything is locked)" elseif armed then ("Click again: sell %d items for %sg"):format(allCount, Short(allGold)) else ("Sell all unlocked (%d items, +%sg)"):format(allCount, Short(allGold)), TextSize = 13, BackgroundColor3 = if armed then C.Bad else C.PanelLight, Parent = scroll }, function()
			if allCount == 0 then
				return
			end
			if armed then
				extra.SellAllArmed = nil
				call("SellBulk", "All")
			else
				extra.SellAllArmed = true
				Kit.KeepScroll(container, "Merchant", function() Shops.Merchant(container, state, call, extra) end) -- arming Sell all keeps your place (the confirm click missed it)
			end
		end)
		allButton.LayoutOrder = shown + 2
	end
end

-- Blacksmith ---------------------------------------------------------------
local SLOT_ORDER = Gear.WornSlots

function Shops.Blacksmith(container, state, call)
	local gear = state.Player.Gear
	local scroll = list(container, 26)
	local up = GearConfig.Upgrade
	local cap = gear.UpgradeCap or up.MaxLevel
	local capText = if up.LevelCap and cap < up.LevelCap.Max then ("upgrades open to +%d (one more every %d hero levels past %d, up to +%d)"):format(cap, up.LevelCap.Every, up.LevelCap.From, up.LevelCap.Max) else ("upgrades open to +%d"):format(cap)
	Kit.label({ Size = UDim2.new(1, 0, 0, 24), Text = ("Gold: %s   -   %s"):format(Short(gold(state)), capText), TextColor3 = C.Accent, TextSize = 13, Parent = container })

	local function block(item, where)
		local cost = item.UpgradeCost
		local r = row(scroll, 58)
		Icons.Item(r, item, { Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(8, 7) })
		Kit.Hover(r, function() return Tips.Item(item, gear) end)
		local pips = ("%d/%d"):format(item.Upgrade or 0, item.MaxUpgrade or 10)
		local detail
		if cost then
			detail = ("%s  ->  %s  (%s)"):format(item.StatText, Gear.FormatStat(item.Stat, item.NextValue), pips)
		else
			detail = ("%s   MAX (%s)"):format(item.StatText, pips)
		end
		Kit.label({ Size = UDim2.new(1, -160, 1, 0), Position = UDim2.fromOffset(60, 0), Text = ("%s   -   %s\n%s"):format(where, nameOf(item), detail), TextColor3 = C.Text, TextSize = 13, Parent = r })
		if cost then
			local can = gold(state) >= cost
			local b = Kit.button({ Size = UDim2.fromOffset(112, 42), Position = UDim2.new(1, -118, 0.5, -21), Text = "Upgrade\n" .. Short(cost) .. "g", BackgroundColor3 = if can then C.Up else C.Panel, TextColor3 = if can then C.Text else C.Dim, Parent = r }, function()
				if can then
					call("UpgradeGear", item.Id)
				end
			end)
			b.Active = can
		else
			local atTop = not up.LevelCap or (item.Upgrade or 0) >= up.LevelCap.Max
			Kit.label({ Size = UDim2.fromOffset(112, 40), Position = UDim2.new(1, -118, 0.5, -20), Text = if atTop then "Maxed" else "Max for\nyour level", TextSize = 12, TextColor3 = C.Good, TextXAlignment = Enum.TextXAlignment.Center, Parent = r })
		end
	end

	-- (2026-12-15, owner) the Blacksmith upgrades your gear SLOTS: only what you wear is listed, and a new piece you put on
	-- in that slot keeps the level
	local any = false
	Kit.label({ Size = UDim2.new(1, 0, 0, 20), Text = "Upgrades belong to the slot: a new piece worn there keeps them.", TextColor3 = C.Dim, TextSize = 12, Parent = scroll })
	for _, slot in ipairs(SLOT_ORDER) do
		local item = gear.Equipped[slot]
		if item then
			any = true
			block(item, slot .. " slot")
		end
	end
	if not any then
		Kit.label({ Size = UDim2.new(1, 0, 0, 50), Text = "\"Wear some gear and I will work on its slot.\"", TextColor3 = C.Dim, Parent = scroll })
	end
end

-- Skill Trainer ---------------------------------------------------------------
-- (2026-12-16, owner) gold levels a SKILL up to your hero's level (slot levels are gone, their gold was refunded). A Skill
-- Tome is a level at once (Hero > Skills); spare copies give stars there (2026-12-28).
function Shops.Trainer(container, state, call)
	local me = state.Player
	local Abilities = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Abilities)
	local scroll = list(container, 40)
	Kit.label({ Size = UDim2.new(1, 0, 0, 38), Text = ("Gold: %s   📘 Skill Tomes: %d\nGold levels a skill up to your level (%d). Your bar skills first."):format(Short(gold(state)), me.SkillTomes or 0, me.Level or 1), TextColor3 = C.Accent, TextSize = 13, TextWrapped = true, Parent = container })
	local info = me.SkillInfo or {}
	local ids, onBar = {}, {}
	for _, id in ipairs(me.Loadout or {}) do
		if info[id] then
			table.insert(ids, id)
			onBar[id] = true
		end
	end
	local rest = {}
	for id in pairs(info) do
		if not onBar[id] then
			table.insert(rest, id)
		end
	end
	table.sort(rest, function(a, b)
		local la, lb = info[a].Rank or 1, info[b].Rank or 1
		if la ~= lb then
			return la > lb
		end
		return a < b
	end)
	for _, id in ipairs(rest) do
		table.insert(ids, id)
	end
	for _, id in ipairs(ids) do
		local def, row_ = Abilities[id], info[id]
		local r = row(scroll, 60)
		if def then
			Icons.Skill(r, def, { Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(8, 8), Level = row_.Rank })
			Kit.Hover(r, function() return Tips.Skill(def, row_.CombatLevel or 1) end)
		end
		Kit.label({ Size = UDim2.new(1, -240, 1, 0), Position = UDim2.fromOffset(60, 0), Text = ("%s%s\nLv %d / %d"):format(def and def.DisplayName or id, if onBar[id] then "  (on your bar)" else "", row_.Rank or 1, row_.Cap or 1), TextColor3 = C.Text, TextSize = 13, Parent = r })
		if (row_.Rank or 1) >= (row_.Cap or 1) then
			Kit.label({ Size = UDim2.fromOffset(170, 40), Position = UDim2.new(1, -176, 0.5, -20), Text = if (row_.Rank or 1) >= (row_.MaxRank or 120) then "Maxed" else "At your level", TextColor3 = C.Good, TextXAlignment = Enum.TextXAlignment.Center, Parent = r })
		else
			local can = row_.CanGold == true
			local b = Kit.button({ Size = UDim2.fromOffset(104, 42), Position = UDim2.new(1, -176, 0.5, -21), Text = "Train\n" .. Short(row_.GoldCost or 0) .. "g", BackgroundColor3 = if can then C.Up else C.Panel, TextColor3 = if can then C.Text else C.Dim, Parent = r }, function()
				if can then
					call("LevelUpSkill", id, "Gold", 1)
				end
			end)
			b.Active = can
			local m = Kit.button({ Size = UDim2.fromOffset(60, 42), Position = UDim2.new(1, -66, 0.5, -21), Text = "Max", BackgroundColor3 = if can then C.Up else C.Panel, TextColor3 = if can then C.Text else C.Dim, Parent = r }, function()
				if can then
					call("LevelUpSkill", id, "Gold", "Max")
				end
			end)
			m.Active = can
			Kit.Hover(m, function() return "As many levels as your gold buys, up to your level." end)
		end
	end
end

-- Pet Store ---------------------------------------------------------------------
-- Eggs (Pet Wish tickets), pet gear crates and pet food. Wear the gear on the Pets screen.
-- what the last crate gave, shown in the header for a few seconds (the screen redraws after every buy)
local lastPull -- { Text = rich text, At = os.clock() }
local PULL_SHOW_SECONDS = 12

local function pullText(piece)
	local PetGearConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.PetGear)
	local stat = ("+%.1f%% %s"):format(piece.Value * 100, (PetGearConfig.StatUnits[piece.Stat] or {}).Label or piece.Stat)
	return ("Got: %s %s  %s"):format(PetGearConfig.KindGlyph[piece.Kind] or "", Kit.tint(piece.Rarity .. " " .. piece.Kind, Kit.rarityColor(piece.Rarity)), stat)
end

-- remember what a buy gave and write it into the header call() has just redrawn
local function showPull(container, text)
	lastPull = { Text = text, At = os.clock() }
	local header = container:FindFirstChild("PetStoreHeader")
	if header then
		header.Text = (header.Text:match("^Gold: [^ ]+") or "") .. "   -   " .. text
	end
end

function Shops.PetStore(container, state, call, extra)
	extra = extra or {}
	local function redraw()
		Kit.clear(container)
		Shops.PetStore(container, extra.State or state, call, extra)
	end
	-- (2026-12-15, owner) Buy: eggs, crates, the bag, food. Sell: pet gear by rarity, auto-sell, favorites. Worn pet gear is
	-- not in the bag, so it is never sold.
	local mode = askMode(container, extra, "PetStoreMode", "eggs, gear crates,\npet food, a bigger bag", "pet gear from your bag\n(worn gear is never sold)", redraw)
	if mode == nil then
		return
	end
	local me = state.Player
	local g = me.PetGear
	local scroll = list(container, if mode == "Sell" then 92 else 30)
	modeTabs(container, extra, "PetStoreMode", redraw)
	local goldText = ("Gold: %s   Pet gear bag %d/%d"):format(Short(gold(state)), #g.Bag, g.BagSize)
	local function headerText()
		if lastPull and os.clock() - lastPull.At < PULL_SHOW_SECONDS then
			return goldText .. "   -   " .. lastPull.Text
		end
		return goldText
	end
	Kit.label({ Name = "PetStoreHeader", Size = UDim2.new(1, -124, 0, 24), RichText = true, Text = headerText(), TextColor3 = C.Accent, TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, Parent = container })
	local function offer(glyph, name, desc, price, buttonText, action, enabled)
		local r = row(scroll, 60)
		Kit.label({ Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(8, 8), Text = glyph, TextSize = 28, TextXAlignment = Enum.TextXAlignment.Center, Parent = r })
		Kit.label({ Size = UDim2.new(1, -170, 1, 0), Position = UDim2.fromOffset(60, 0), Text = name .. "\n" .. desc, TextColor3 = C.Text, TextSize = 12, TextWrapped = true, Parent = r })
		local can = enabled and gold(state) >= price
		local b = Kit.button({ Size = UDim2.fromOffset(104, 42), Position = UDim2.new(1, -110, 0.5, -21), Text = buttonText .. "\n" .. Short(price) .. "g", TextSize = 12, BackgroundColor3 = if can then C.Up else C.Panel, TextColor3 = if can then C.Text else C.Dim, Parent = r }, function()
			if can then
				action()
			end
		end)
		b.Active = can
	end

	if mode == "Buy" then
		offer("🥚", "Pet Egg", ("A Pet Wish: hatch it at the Wishing Tree.  %d left today"):format(g.EggsLeft), g.EggPrice, "Buy", function()
			local ok = call("BuyPetEgg")
			if ok then
				showPull(container, "Got: 🥚 a Pet Wish - hatch it at the Wishing Tree")
			end
		end, g.EggsLeft > 0)
		for _, crate in ipairs(g.Crates) do
			local odds = {}
			for _, rarity in ipairs({ "Common", "Rare", "Epic", "Legendary" }) do
				table.insert(odds, ("%s %d%%"):format(rarity:sub(1, 1), crate.Odds[rarity] or 0))
			end
			local full = #g.Bag >= g.BagSize
			local text = if full
				then ("Pet gear bag full (%d/%d): sell some (Sell) or wear some (Hero > Pets) first."):format(#g.Bag, g.BagSize)
				else "One piece of pet gear.  " .. table.concat(odds, "  ")
			offer(crate.Glyph, crate.Name, text, crate.Price, "Open", function()
				local ok, piece = call("BuyPetGearCrate", crate.Id)
				if ok and type(piece) == "table" and piece.Kind then
					showPull(container, pullText(piece) .. (if piece.AutoSold then ("  (auto-sold %sg)"):format(Short(piece.AutoSold)) else ""))
				end
			end, not full)
		end
		for _, item in ipairs(me.Supplies or {}) do
			if item.Kind == "PetFood" then
				offer(item.Glyph, item.Name, item.Description, item.Price, "Buy", function() call("BuyConsumable", item.Id, 1) end, true)
			end
		end
		if g.BagNext then
			offer("🎒", "Bigger gear bag", ("Pet gear bag +%d slots (now %d)"):format(g.BagStep or 10, g.BagSize), g.BagNext, "Upgrade", function()
				call("BuyPetBag")
			end, true)
		else
			Kit.label({ Size = UDim2.new(1, -8, 0, 22), Text = ("Pet gear bag is at its largest (%d)."):format(g.BagSize), TextSize = 12, TextColor3 = C.Dim, Parent = scroll })
		end
		return
	end

	-- Sell: every piece of one rarity at once (hearted pieces stay), auto-sell, and the bag with hearts
	local counts = {}
	for _, piece in ipairs(g.Bag) do
		if not piece.Favorite then
			counts[piece.Rarity] = (counts[piece.Rarity] or 0) + 1
		end
	end
	local rarities = { "Common", "Rare", "Epic", "Legendary" }
	Kit.label({ Size = UDim2.fromOffset(110, 26), Position = UDim2.fromOffset(0, 28), Text = "Sell all:", TextSize = 11, TextColor3 = C.Dim, TextWrapped = false, Parent = container })
	local sellStrip = Kit.frame({ Size = UDim2.new(1, -110, 0, 28), Position = UDim2.fromOffset(110, 28), BackgroundTransparency = 1, NoCorner = true, Parent = container })
	for index, rarity in ipairs(rarities) do
		local n = counts[rarity] or 0
		local b = Kit.button({ Size = UDim2.new(0.25, -4, 0, 26), Position = UDim2.new((index - 1) * 0.25, 0, 0, 0), Text = ("%s x%d"):format(rarity, n), TextSize = 11, BackgroundColor3 = if n > 0 then C.Panel else C.PanelLight, TextColor3 = if n > 0 then Kit.rarityColor(rarity) else C.Dim, Parent = sellStrip }, function()
			if n > 0 then
				local ok, goldGot = call("SellPetGearRarity", rarity) -- (call passes back two values: the count is the button's own)
				if ok then
					showPull(container, ("Sold %d %s pieces for %sg"):format(n, rarity, Short(goldGot or 0)))
				end
			end
		end)
		b.Active = n > 0
		if n > 0 and g.SellValues then
			Kit.Hover(b, function() return ("Sells %d %s pieces for %sg in all (hearted pieces stay)."):format(n, rarity, Short(n * (g.SellValues[rarity] or 0))) end)
		end
	end
	Kit.label({ Size = UDim2.fromOffset(110, 26), Position = UDim2.fromOffset(0, 60), Text = "Auto-sell drops:", TextSize = 11, TextColor3 = C.Dim, TextWrapped = false, Parent = container })
	local autoStrip = Kit.frame({ Size = UDim2.new(1, -110, 0, 26), Position = UDim2.fromOffset(110, 60), BackgroundTransparency = 1, NoCorner = true, Parent = container })
	autoSellRow(autoStrip, 0, state, call, "PetGear", rarities)
	local PetGearConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.PetGear)
	for index, piece in ipairs(g.Bag) do
		local r = row(scroll, 40)
		r.LayoutOrder = index
		local stat = ("+%.1f%% %s"):format(piece.Value * 100, (PetGearConfig.StatUnits[piece.Stat] or {}).Label or piece.Stat)
		Kit.label({ Size = UDim2.new(1, -120, 1, 0), Position = UDim2.fromOffset(10, 0), RichText = true, Text = ("%s %s  %s"):format(PetGearConfig.KindGlyph[piece.Kind] or "", Kit.tint(piece.Rarity .. " " .. piece.Kind, Kit.rarityColor(piece.Rarity)), stat), TextSize = 12, Parent = r })
		local b = Kit.button({ Size = UDim2.fromOffset(40, 30), Position = UDim2.new(1, -46, 0.5, -15), Text = if piece.Favorite then "♥" else "♡", TextSize = 18, BackgroundColor3 = if piece.Favorite then C.Bad else C.Panel, Parent = r }, function()
			call("FavoritePetGear", piece.Id, not piece.Favorite)
		end)
		Kit.Hover(b, function() return if piece.Favorite then "Hearted: never sold. Click to un-heart." else "Heart it to keep it out of every sale." end)
	end
	if #g.Bag == 0 then
		Kit.label({ Size = UDim2.new(1, 0, 0, 40), Text = "No pet gear in your bag. Worn pet gear is never sold.", TextColor3 = C.Dim, TextSize = 12, Parent = scroll })
	end
end

-- Rune Carver ----------------------------------------------------------------
-- Left: your gear (worn first). Right: the chosen piece's rune and every rune you own; tap one to carve it.
-- Replacing a higher-tier rune asks first. The rune pouch is sold here too.
local RuneCfg = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Runes)
local RuneRank = {}
for index, tier in ipairs(RuneCfg.Tiers) do
	RuneRank[tier] = index
end
local lastPouch = nil -- what the last rune pouch gave
function Shops.RuneCarver(container, state, call, extra)
	extra = extra or {}
	local gear = state.Player.Gear
	local runes = state.Player.Runes or {}
	Kit.clear(container)
	local function redraw()
		Shops.RuneCarver(container, extra.State or state, call, extra)
	end
	local RunesLib = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Runes)
	-- "roll 87% - high": how good the roll is inside its rarity (owner 2026-12-15: so you know what you have)
	local function quality(rune)
		local q = RunesLib.RollQuality(rune)
		if q == nil then
			return ""
		end
		local word = if q >= 0.98 then "perfect!" elseif q >= 0.75 then "high" elseif q >= 0.35 then "mid" else "low"
		local color = if q >= 0.98 then C.Accent elseif q >= 0.75 then C.Good elseif q >= 0.35 then C.Text else C.Dim
		return "   " .. Kit.tint(("roll %d%% - %s"):format(math.floor(q * 100 + 0.5), word), color)
	end
	local function runeLine(rune)
		if not rune then
			return Kit.tint("no rune", C.Dim)
		end
		return Kit.tint(((RuneCfg.Stats[rune.Stat] or {}).Glyph or "◆") .. " " .. tostring(rune.Label), Kit.rarityColor(rune.Tier)) .. quality(rune)
	end

	-- top: what a roll costs and its odds
	local price = state.Player.RuneRollCost or 0
	local top = row(container, 44)
	local odds = {}
	for _, r in ipairs(RuneCfg.Roll.Rarities) do
		table.insert(odds, Kit.tint(("%s %d%%"):format(r, RuneCfg.Roll.Weights[r]), Kit.rarityColor(r)))
	end
	Kit.label({ Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(10, 0), RichText = true, TextSize = 11, TextWrapped = true, Text = ("<b>Runes belong to the gear SLOT</b>: a new piece you wear there keeps it. A roll costs <b>%sg</b> (gold %s).\n%s"):format(Short(price), Short(gold(state)), table.concat(odds, "  ")), Parent = top })

	-- left: your worn slots only (owner 2026-12-15)
	local entries = {}
	for _, slotName in ipairs(Gear.WornSlots) do
		local item = gear.Equipped[slotName]
		if item then
			table.insert(entries, { Item = item, Slot = slotName })
		end
	end
	if #entries == 0 then
		Kit.label({ Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 54), Text = "\"Wear some gear and I will carve power into its slot.\"", TextColor3 = C.Dim, Parent = container })
		return
	end
	local chosen = entries[1]
	for _, entry in ipairs(entries) do
		if entry.Slot == extra.CarveSlot then
			chosen = entry
		end
	end
	local left = Kit.new("ScrollingFrame", { Size = UDim2.new(0.46, -6, 1, -52), Position = UDim2.fromOffset(0, 52), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = container })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 4), Parent = left })
	for _, entry in ipairs(entries) do
		local item = entry.Item
		local isSel = entry == chosen
		local b = Kit.button({ Size = UDim2.new(1, -8, 0, 40), Text = "", BackgroundColor3 = if isSel then C.Panel else C.PanelLight, Parent = left }, function()
			extra.CarveSlot, extra.CarveConfirm = entry.Slot, nil
			redraw()
		end)
		if isSel then
			Kit.new("UIStroke", { Color = C.Accent, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
		end
		Icons.Item(b, item, { Size = UDim2.fromOffset(32, 32), Position = UDim2.fromOffset(4, 4) })
		Kit.label({ Size = UDim2.new(1, -44, 1, 0), Position = UDim2.fromOffset(40, 0), RichText = true, TextSize = 11, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Text = ("<b>%s</b>%s\n%s"):format(entry.Slot, if item.RunePending then Kit.tint("  (new roll)", C.Accent) else "", runeLine(item.Rune)), Parent = b })
	end

	-- right: the slot's rune, the roll button, and the last roll with Exchange (the screen stays put while you roll)
	local item = chosen.Item
	local right = Kit.frame({ Size = UDim2.new(0.54, -4, 1, -52), Position = UDim2.new(0.46, 4, 0, 52), BackgroundColor3 = C.Panel, Parent = container })
	Kit.label({ Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(8, 4), RichText = true, TextSize = 12, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Text = ("<b>%s slot</b>  -  %s"):format(chosen.Slot, nameOf(item)), Parent = right })
	Kit.label({ Size = UDim2.new(1, -16, 0, 14), Position = UDim2.fromOffset(8, 24), Text = "Current rune", TextSize = 10, TextColor3 = C.Dim, Parent = right })
	local cur = Kit.frame({ Size = UDim2.new(1, -16, 0, 30), Position = UDim2.fromOffset(8, 38), BackgroundColor3 = C.PanelLight, Parent = right })
	if item.Rune then
		Kit.new("UIStroke", { Color = Kit.rarityColor(item.Rune.Tier), Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = cur })
	end
	Kit.label({ Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(8, 0), RichText = true, TextSize = 12, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Text = runeLine(item.Rune), Parent = cur })
	Kit.label({ Size = UDim2.new(1, -16, 0, 14), Position = UDim2.fromOffset(8, 72), Text = "New roll", TextSize = 10, TextColor3 = C.Dim, Parent = right })
	local pend = item.RunePending
	local new = Kit.frame({ Size = UDim2.new(1, -16, 0, 30), Position = UDim2.fromOffset(8, 86), BackgroundColor3 = C.PanelLight, Parent = right })
	if pend then
		Kit.new("UIStroke", { Color = Kit.rarityColor(pend.Tier), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = new })
	end
	Kit.label({ Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(8, 0), RichText = true, TextSize = 12, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Text = if pend then runeLine(pend) else Kit.tint("roll to see one", C.Dim), Parent = new })
	local canRoll = gold(state) >= price
	local roll = Kit.button({ Size = UDim2.new(0.5, -12, 0, 36), Position = UDim2.fromOffset(8, 124), Text = ("🎲 Roll rune\n%sg"):format(Short(price)), TextSize = 12, BackgroundColor3 = if canRoll then C.Accent else C.Panel, TextColor3 = if canRoll then Color3.fromRGB(30, 24, 10) else C.Dim, Parent = right }, function()
		if canRoll then
			call("RuneRoll", item.Id)
		end
	end)
	roll.Active = canRoll
	local swap = Kit.button({ Size = UDim2.new(0.5, -12, 0, 36), Position = UDim2.new(0.5, 4, 0, 124), Text = "⇄ Exchange", TextSize = 13, BackgroundColor3 = if pend then C.Up else C.Panel, TextColor3 = if pend then C.Text else C.Dim, Parent = right }, function()
		if pend then
			call("RuneChoose", item.Id, true)
		end
	end)
	swap.Active = pend ~= nil
	Kit.Hover(swap, function() return "Swap the slot's rune with the new roll. The rune you take off waits as the new roll, so you can swap back until you roll again." end)
	Kit.label({ Size = UDim2.new(1, -16, 0, 28), Position = UDim2.fromOffset(8, 164), TextSize = 10, TextWrapped = true, TextColor3 = C.Dim, Text = "Rolling again replaces the new roll, never the current rune. Stats: any your class can use.", Parent = right })
	if #runes == 0 then
		return
	end
	-- rune stones from before 2026-12-01 can still be carved
	local confirmKey = extra.CarveConfirm
	if confirmKey then
		local newRow
		for _, r in ipairs(runes) do
			if r.Key == confirmKey then
				newRow = r
			end
		end
		Kit.label({ Size = UDim2.new(1, -16, 1, -50), Position = UDim2.fromOffset(8, 6), RichText = true, TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top, Text = ("%s\n%s\n\nwill be replaced by\n%s\n\nThe old rune is lost."):format(Kit.tint("Replace a higher-tier rune?", C.Bad), Kit.tint(item.Rune and item.Rune.Label or "?", Kit.rarityColor(item.Rune and item.Rune.Tier or "Common")), Kit.tint(newRow and newRow.Label or "?", Kit.rarityColor(newRow and newRow.Tier or "Common"))), Parent = right })
		Kit.button({ Size = UDim2.new(0.5, -12, 0, 30), Position = UDim2.new(0, 8, 1, -38), Text = "Replace", TextSize = 13, BackgroundColor3 = C.Bad, Parent = right }, function()
			extra.CarveConfirm = nil
			call("CarveRune", item.Id, confirmKey, true)
		end)
		Kit.button({ Size = UDim2.new(0.5, -12, 0, 30), Position = UDim2.new(0.5, 4, 1, -38), Text = "Cancel", TextSize = 13, BackgroundColor3 = C.PanelLight, Parent = right }, function()
			extra.CarveConfirm = nil
			redraw()
		end)
		return
	end
	Kit.label({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 196), TextSize = 11, TextColor3 = C.Accent, Text = "Your old rune stones (carve one onto it):", Parent = right })
	local pick = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -8, 1, -216), Position = UDim2.fromOffset(4, 214), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = right })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 3), Parent = pick })
	if #runes == 0 then
		Kit.label({ Size = UDim2.new(1, -6, 0, 40), Text = "No rune stones.", TextSize = 11, TextColor3 = C.Dim, Parent = pick })
	end
	for _, r in ipairs(runes) do
		local b = Kit.button({ Size = UDim2.new(1, -6, 0, 30), RichText = true, Text = ("%s %s  x%d   - carve"):format(r.Glyph or "", Kit.tint(r.Label, Kit.rarityColor(r.Tier)), r.Count), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = C.PanelLight, Parent = pick }, function()
			local oldRank = item.Rune and RuneRank[item.Rune.Tier] or 0
			if oldRank > (RuneRank[r.Tier] or 0) then
				extra.CarveConfirm = r.Key
				redraw()
			else
				call("CarveRune", item.Id, r.Key, false)
			end
		end)
		Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 8), Parent = b })
	end
end

return Shops
