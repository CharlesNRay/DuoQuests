--[[
	Screens (ModuleScript): Skills, Passives, Ultimate and Party panels.
	Each is a function (container, state, call) that redraws itself. `call`
	is call(action, ...) -> ok, data|reason and refreshes the state after.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Abilities = require(Shared.Config.Abilities)
local Power = require(Shared.Power)
local NumberFormat = require(Shared.Util.NumberFormat)
local PassiveCfg = require(Shared.Config.Passives)
local UltCfg = require(Shared.Config.Ultimates)
local ClassCfg = require(Shared.Config.Classes)
local RuneCfg = require(Shared.Config.Runes)
local AbilityStats = require(Shared.Combat.AbilityStats)
local Passives = require(Shared.Passives)
local Skills = require(Shared.Skills)
local FightStats = require(Shared.FightStats)
local PetsLib = require(Shared.Pets)
local Zones = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Zones)
local Stages = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Stages)
local TweenService = game:GetService("TweenService")
local Short = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Util.NumberFormat).Short
local Kit = require(script.Parent.Kit)
local Icons = require(script.Parent.Icons)
local Tips = require(script.Parent.Tips)
local C = Kit.Colors

local Screens = {}

local function list(container)
	Kit.clear(container)
	local scroll = Kit.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = container,
	})
	Kit.new("UIListLayout", { Padding = UDim.new(0, 6), Parent = scroll })
	return scroll
end

local function row(parent, height)
	return Kit.frame({ Size = UDim2.new(1, -8, 0, height or 64), BackgroundColor3 = C.PanelLight, Parent = parent })
end

-- gear numbers can be small early on: show one decimal under 10
local function num(value)
	if value < 10 then
		return ("%.1f"):format(value)
	end
	return tostring(math.floor(value + 0.5))
end

local function minutes(seconds)
	return if seconds >= 3600 then ("%.1fh"):format(seconds / 3600) else ("%d min"):format(math.ceil(seconds / 60))
end

local function statsText(ability, level)
	local parts = {}
	for _, r in ipairs(AbilityStats.Rows(ability, level)) do
		table.insert(parts, r.Label .. " " .. r.Value)
	end
	return table.concat(parts, "  |  ")
end

local function msg(container, text)
	Kit.label({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 1, -20), Text = text, TextColor3 = C.Accent, Parent = container })
end

-- Skills -------------------------------------------------------------------
function Screens.Skills(container, state, call)
	local me = state.Player
	local scroll = list(container)
	Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = "Equipped (tap a skill below to swap in, order = priority)", TextColor3 = C.Dim, Parent = scroll })
	local equipped = table.clone(me.Loadout)

	for slot, id in ipairs(equipped) do
		local def = Abilities[id]
		local r = row(scroll, 70)
		local icon = Icons.Skill(r, def, { Size = UDim2.fromOffset(48, 48), Position = UDim2.fromOffset(8, 11), Level = me.SlotLevels[slot] })
		Kit.Hover(r, function() return Tips.Skill(def, me.SlotLevels[slot], nil) end)
		Kit.label({ Size = UDim2.new(1, -210, 0, 20), Position = UDim2.fromOffset(64, 4), Text = ("%d. %s  Lv %d"):format(slot, def.DisplayName, me.SlotLevels[slot]), TextColor3 = Icons.SkillNameColor(def), Font = Enum.Font.GothamBold, Parent = r })
		Kit.label({ Size = UDim2.new(1, -210, 0, 40), Position = UDim2.fromOffset(64, 24), Text = statsText(def, me.SlotLevels[slot]), TextSize = 12, TextColor3 = C.Dim, Parent = r })
		if slot > 1 then
			Kit.button({ Size = UDim2.fromOffset(44, 44), Position = UDim2.new(1, -150, 0.5, -22), Text = "Up", Parent = r }, function()
				equipped[slot], equipped[slot - 1] = equipped[slot - 1], equipped[slot]
				call("EquipSkills", equipped)
			end)
		end
	end

	-- subclass: pick a path when one is offered, otherwise show the chosen one
	local SubclassRules = require(Shared.Subclasses)
	if #(me.SubclassChoices or {}) > 0 then
		Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = "Choose your path! This is permanent.", TextColor3 = C.Accent, Font = Enum.Font.GothamBold, Parent = scroll })
		for _, choice in ipairs(me.SubclassChoices) do
			local r = row(scroll, 92)
			Kit.label({ Size = UDim2.new(1, -130, 0, 20), Position = UDim2.fromOffset(8, 4), Text = choice.Name, Font = Enum.Font.GothamBold, TextColor3 = C.Accent, Parent = r })
			Kit.label({ Size = UDim2.new(1, -130, 0, 64), Position = UDim2.fromOffset(8, 24), Text = choice.Description .. "\n" .. choice.Summary .. "\nNew skills: " .. table.concat(choice.SkillNames, ", "), TextSize = 12, TextColor3 = C.Dim, Parent = r })
			Kit.button({ Size = UDim2.fromOffset(110, 44), Position = UDim2.new(1, -118, 0.5, -22), Text = "Choose", BackgroundColor3 = C.Accent, Parent = r }, function()
				call("ChooseSubclass", choice.Id)
			end)
		end
	elseif me.SubclassId then
		local def = SubclassRules.Defs[me.SubclassId]
		Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = ("Path: %s  (%s)"):format(def.DisplayName, SubclassRules.Describe(me.SubclassId)), TextColor3 = C.Accent, TextSize = 13, Parent = scroll })
	elseif me.SubclassUnlockLevel then
		Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = ("Reach level %d to choose a subclass path."):format(me.SubclassUnlockLevel), TextColor3 = C.Dim, TextSize = 13, Parent = scroll })
	end

	Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = "Your skills", TextColor3 = C.Dim, Parent = scroll })
	for _, id in ipairs(Skills.Pool(me.ClassId, me.SubclassId)) do
		local def = Abilities[id]
		local isOwned = me.Owned[id] == true
		local isEquipped = table.find(equipped, id) ~= nil
		local r = row(scroll, 60)
		Icons.Skill(r, def, { Size = UDim2.fromOffset(42, 42), Position = UDim2.fromOffset(8, 9), Locked = not isOwned })
		Kit.Hover(r, function() return Tips.Skill(def, 1) end)
		Kit.label({ Size = UDim2.new(1, -180, 0, 20), Position = UDim2.fromOffset(58, 4), Text = def.DisplayName .. (isEquipped and "  (equipped)" or ""), TextColor3 = Icons.SkillNameColor(def), Font = Enum.Font.GothamBold, Parent = r })
		Kit.label({ Size = UDim2.new(1, -180, 0, 32), Position = UDim2.fromOffset(58, 24), Text = def.Description or "", TextSize = 12, TextColor3 = C.Dim, Parent = r })
		if isOwned and not isEquipped then
			Kit.button({ Size = UDim2.fromOffset(100, 44), Position = UDim2.new(1, -108, 0.5, -22), Text = "Equip in 4", Parent = r }, function()
				equipped[#equipped] = id
				call("EquipSkills", equipped)
			end)
		elseif not isOwned then
			Kit.button({ Size = UDim2.fromOffset(100, 44), Position = UDim2.new(1, -108, 0.5, -22), Text = "Unlock (pick)", Parent = r }, function()
				call("UnlockSkillWithPick", id)
			end)
		end
	end
end

-- Passives -----------------------------------------------------------------
function Screens.Passives(container, state, call)
	local me = state.Player
	local scroll = list(container)
	Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = ("Slots unlocked: %d of %d"):format(me.PassiveSlots, Passives.SLOTS), TextColor3 = C.Dim, Parent = scroll })
	local equipped = table.clone(me.PassiveIds)
	for slot = 1, Passives.SLOTS do
		local id = equipped[slot]
		local r = row(scroll, 56)
		if slot > me.PassiveSlots then
			Kit.label({ Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0), Text = "Slot " .. slot .. " locked (reach a later stage)", TextColor3 = C.Dim, Parent = r })
		else
			local def = id and PassiveCfg.Defs[id]
			local level = me.PassiveLevels[slot] or 1
			Kit.label({ Size = UDim2.new(1, -110, 1, 0), Position = UDim2.fromOffset(8, 0), Text = def and ("%d. %s  Lv %d\n%s"):format(slot, def.DisplayName, level, def.Description) or ("Slot " .. slot .. ": empty"), Parent = r })
			Kit.button({ Size = UDim2.fromOffset(92, 44), Position = UDim2.new(1, -100, 0.5, -22), Text = "Level\n" .. require(Shared.Economy).PassiveSlotLevelCost(level) .. "g", Parent = r }, function()
				call("LevelPassiveSlot", slot)
			end)
		end
	end
	Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = "Available (tap to put in the first free or last slot)", TextColor3 = C.Dim, Parent = scroll })
	for _, id in ipairs(Passives.Pool(me.ClassId, me.SubclassId)) do
		local def = PassiveCfg.Defs[id]
		local unlocked = Passives.IsUnlocked(id, me.Frontier)
		local r = row(scroll, 52)
		Kit.Hover(r, function() return Tips.Passive(def, 1) end)
		Kit.label({ Size = UDim2.new(1, -110, 1, 0), Position = UDim2.fromOffset(8, 0), Text = ("%s  [%s]\n%s"):format(def.DisplayName, def.Category, unlocked and def.Description or ("Unlocks at stage " .. def.UnlockStage)), TextColor3 = unlocked and C.Text or C.Dim, Parent = r })
		if unlocked and not table.find(equipped, id) then
			Kit.button({ Size = UDim2.fromOffset(92, 44), Position = UDim2.new(1, -100, 0.5, -22), Text = "Equip", Parent = r }, function()
				local slot = math.min(#equipped + 1, me.PassiveSlots)
				equipped[slot] = id
				call("EquipPassives", equipped)
			end)
		end
	end
end

-- Gear (worn pieces + set collection) and Bag (everything acquired) ---------
local function tabs(scroll, current, options, onPick)
	local bar = row(scroll, 44)
	for index, option in ipairs(options) do
		Kit.button({
			Size = UDim2.fromOffset(150, 36), Position = UDim2.fromOffset(4 + (index - 1) * 158, 4), Text = option,
			BackgroundColor3 = if current == option then C.Accent else C.Panel, TextColor3 = if current == option then C.Bg else C.Text, Parent = bar,
		}, function()
			onPick(option)
		end)
	end
end


local WORN_ORDER = { "Helmet", "Amulet", "Armor", "Weapon", "Pants", "Ring1", "Ring2", "Boots" }

function Screens.Gear(container, state, call)
	local gear = state.Player.Gear
	local scroll = list(container)
	for _, slotName in ipairs(WORN_ORDER) do
		local item = gear.Equipped[slotName]
		local r = row(scroll, 56)
		if item then
			Icons.Item(r, item, { Size = UDim2.fromOffset(40, 40), Position = UDim2.fromOffset(8, 8) })
			Kit.Hover(r, function() return Tips.Item(item, gear) end)
			Kit.label({ Size = UDim2.new(1, -170, 1, 0), Position = UDim2.fromOffset(58, 0), Text = ("%s%s   [%s]\n%s%s   -   IP %s"):format(item.Name, (item.Upgrade or 0) > 0 and ("  +" .. item.Upgrade) or "", slotName, item.StatText, if item.SecondText then ", " .. item.SecondText else "", Short(item.ItemPower or 0)), TextColor3 = Kit.rarityColor(if item.SetId then "Set" else item.Rarity), Parent = r })
			if not item.Account then -- the account weapon never comes off
				Kit.button({ Size = UDim2.fromOffset(92, 40), Position = UDim2.new(1, -100, 0.5, -20), Text = "Unequip", Parent = r }, function()
					call("UnequipGear", slotName)
				end)
			end
		else
			Kit.label({ Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0), Text = slotName .. ": empty  (open the Bag to equip something)", TextColor3 = C.Dim, Parent = r })
		end
	end
	-- set bonuses come from the set pieces you are WEARING; every dungeon drops its own set (2026-12-02)
	local any = false
	for _, set in ipairs(gear.Sets or {}) do
		if set.Worn >= 1 then
			any = true
			local r = row(scroll, 76)
			Kit.label({ Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0), Text = ("%s  (%d worn)%s\n%d: %s\n%d: %s"):format(set.Name, set.Worn, if set.Dungeon then "  -  " .. set.Dungeon else "", set.Need1, set.Bonus2, set.Need2, set.Bonus4), TextColor3 = if set.Worn >= set.Need1 then C.Set else C.Dim, TextSize = 12, TextWrapped = true, Parent = r })
		end
	end
	if not any then
		Kit.label({ Size = UDim2.new(1, 0, 0, 36), Text = "Set pieces drop from dungeons: each dungeon has its own set. Wear 2, 4 or 5 pieces of one set for bonuses.", TextColor3 = C.Dim, TextSize = 12, TextWrapped = true, Parent = scroll })
	end
end

-- The Stash: consumables. Select one, then use it (boost) or feed it to a pet.
local function stashTab(container, state, call, extra)
	local me = state.Player
	local rows = me.Stash or {}
	local sel = extra.StashSel
	local selRow
	for _, r in ipairs(rows) do
		if r.Id == sel then
			selRow = r
		end
	end
	if not selRow then
		selRow = rows[1]
		extra.StashSel = selRow and selRow.Id
	end

	local gridHolder = Kit.new("ScrollingFrame", {
		Size = UDim2.new(0.55, -4, 1, -36), Position = UDim2.fromOffset(0, 36), BackgroundTransparency = 1, BorderSizePixel = 0,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, Parent = container,
	})
	local detail = Kit.frame({ Size = UDim2.new(0.45, -4, 1, -36), Position = UDim2.new(0.55, 4, 0, 36), BackgroundColor3 = Color3.fromRGB(30, 33, 50), Parent = container })

	if #rows == 0 then
		detail.Visible = false
		gridHolder.Visible = false
		Kit.label({ Size = UDim2.new(1, 0, 0, 70), Position = UDim2.fromOffset(0, 40), TextWrapped = true, Text = "Your stash is empty.\nFights, bosses and the world boss drop boosts, pet food and wish tickets. The Merchant sells supplies.", TextColor3 = C.Dim, TextSize = 13, TextYAlignment = Enum.TextYAlignment.Top, Parent = container })
		return
	end
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingTop = UDim.new(0, 2), Parent = gridHolder })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(54, 54), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = gridHolder })
	for index, r in ipairs(rows) do
		local tile = Kit.frame({ BackgroundColor3 = C.PanelLight, LayoutOrder = index, Parent = gridHolder })
		Kit.new("UIStroke", { Color = if r.Id == extra.StashSel then Color3.new(1, 1, 1) else Kit.rarityColor(r.Rarity), Thickness = if r.Id == extra.StashSel then 3 else 2, Parent = tile })
		Kit.label({ Size = UDim2.fromScale(1, 1), Text = r.Glyph, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 1, Parent = tile })
		Kit.label({ Size = UDim2.fromOffset(30, 14), Position = UDim2.new(1, -32, 1, -16), Text = "x" .. r.Count, TextSize = 12, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, ZIndex = 3, Parent = tile })
		local click = Kit.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 6, Parent = tile })
		click.Activated:Connect(function()
			extra.StashSel = r.Id
			Screens.Bag(container, state, call, extra)
		end)
	end

	if not selRow then
		return
	end
	Kit.label({ Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 6), Text = ("%s  %s  x%d"):format(selRow.Glyph, selRow.Name, selRow.Count), TextSize = 15, Font = Enum.Font.GothamBold, TextColor3 = Kit.rarityColor(selRow.Rarity), Parent = detail })
	Kit.label({ Size = UDim2.new(1, -16, 0, 50), Position = UDim2.fromOffset(8, 30), Text = selRow.Description, TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top, Parent = detail })
	-- gifting (2026-11-22): everyday items can go to a party member or guild mate online on this server
	local giftable = (me.Giftable or {})[selRow.Id] == true
	if giftable then
		local gifting = extra.StashGift == selRow.Id
		Kit.button({ Size = UDim2.fromOffset(64, 22), Position = UDim2.new(1, -72, 0, 6), Text = if gifting then "Back" else "🎁 Gift", TextSize = 11, BackgroundColor3 = if gifting then C.Panel else C.Accent, TextColor3 = if gifting then C.Text else Color3.fromRGB(30, 24, 10), ZIndex = 3, Parent = detail }, function()
			extra.StashGift = if gifting then nil else selRow.Id
			Screens.Bag(container, state, call, extra)
		end)
		if gifting then
			local left = me.GiftsLeft or { Send = 0, Receive = 0 }
			Kit.label({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 84), Text = ("Give one to (you can send %d more today):"):format(left.Send), TextSize = 11, TextColor3 = C.Dim, Parent = detail })
			local targets = me.GiftTargets or {}
			if #targets == 0 then
				Kit.label({ Size = UDim2.new(1, -16, 0, 44), Position = UDim2.fromOffset(8, 104), Text = "Nobody to gift to here. Party members and guild mates who are online on this server show up here.", TextSize = 11, TextColor3 = C.Dim, TextYAlignment = Enum.TextYAlignment.Top, Parent = detail })
			end
			local y = 104
			for _, t in ipairs(targets) do
				if y < 200 then
					Kit.button({ Size = UDim2.new(1, -16, 0, 26), Position = UDim2.fromOffset(8, y), Text = ("%s  (%s)"):format(t.Name, t.Via), TextSize = 12, BackgroundColor3 = C.PanelLight, Parent = detail }, function()
						call("Gift", t.UserId, selRow.Id, 1)
					end)
					y += 30
				end
			end
			return
		end
	end
	if selRow.Kind == "Buff" then
		-- using a boost adds its time up to a cap: warn first so nothing is wasted
		local remaining = 0
		for _, buff in ipairs(me.Buffs or {}) do
			if buff.Id == selRow.Id then
				remaining = buff.Remaining
			end
		end
		local cap = selRow.MaxStack or 7200
		local wasted = remaining + (selRow.Duration or 0) - cap
		local confirming = extra.StashConfirm == selRow.Id
		if wasted > 0 then
			Kit.label({ Size = UDim2.new(1, -16, 0, 34), Position = UDim2.new(0, 8, 1, -86), Text = ("Careful: %s of this boost would be wasted (the cap is %s)."):format(minutes(wasted), minutes(cap)), TextSize = 11, TextColor3 = C.Bad, Parent = detail })
		end
		Kit.button({ Size = UDim2.new(1, -16, 0, 34), Position = UDim2.new(0, 8, 1, -44), Text = if wasted <= 0 then "Use now" elseif confirming then "Tap again to use anyway" else "Use now (wastes time)", BackgroundColor3 = if wasted > 0 then C.Bad else C.Up, Parent = detail }, function()
			if wasted > 0 and not confirming then
				extra.StashConfirm = selRow.Id
				Screens.Bag(container, state, call, extra)
				return
			end
			extra.StashConfirm = nil
			call("UseConsumable", selRow.Id, nil, true)
		end)
	elseif selRow.Kind == "PetFood" then
		Kit.label({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 84), Text = "Feed to:", TextSize = 11, TextColor3 = C.Dim, Parent = detail })
		-- every owned pet, your active (and second) pet first, then the rarest: the list used to stop after the first
		-- three in collection order, so the pet you actually use was often not there (seen 2026-11-27)
		local RARITY = { Legendary = 5, Epic = 4, Rare = 3, Uncommon = 2, Common = 1 }
		local feedable = {}
		for _, pet in ipairs(me.Pets or {}) do
			if pet.Owned then
				table.insert(feedable, pet)
			end
		end
		local function weight(pet)
			return (if pet.Active then 1000 elseif pet.Id == me.SecondPet then 900 else 0) + (RARITY[pet.Rarity] or 0) * 10
		end
		table.sort(feedable, function(a, b)
			local wa, wb = weight(a), weight(b)
			if wa ~= wb then
				return wa > wb
			end
			if a.Level ~= b.Level then
				return a.Level > b.Level
			end
			return a.Name < b.Name
		end)
		local list = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -8, 1, -108), Position = UDim2.fromOffset(8, 100), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = detail })
		Kit.new("UIListLayout", { Padding = UDim.new(0, 4), Parent = list })
		for _, pet in ipairs(feedable) do
			-- a pet at its cap (your level) still eats: the food becomes pet shard progress (2026-11-22)
			local full = pet.Level >= (pet.MaxLevel or 10)
			local tagText = if pet.Active then "  (active)" elseif pet.Id == me.SecondPet then "  (2nd)" else ""
			local feed = Kit.button({ Size = UDim2.new(1, -8, 0, 26), Text = ("%s  Lv %d%s%s"):format(pet.Name, pet.Level, tagText, if full then "  (max: -> shards)" else ""), TextSize = 12, BackgroundColor3 = C.PanelLight, TextColor3 = if full then C.Accent else C.Text, Parent = list }, function()
				call("UseConsumable", selRow.Id, pet.Id)
			end)
			if full then
				Kit.Hover(feed, function() return ("%s is at your level (Lv %d), so this food fills the pet shard bar instead (%s): every 16,000 XP of food = 1 %s pet shard."):format(pet.Name, pet.Level, me.PetFoodOverflow and ("%d / 16000"):format(me.PetFoodOverflow) or "0 / 16000", pet.Rarity) end)
			end
		end
	else
		Kit.label({ Size = UDim2.new(1, -16, 0, 40), Position = UDim2.new(0, 8, 1, -50), Text = if selRow.Kind == "Tome" then "Use it on a skill in Hero > Skills." elseif selRow.Kind == "Ore" then "Spend it on your weapon in Hero > Gear." else "Spend it at the Wishing Tree in the plaza.", TextSize = 12, TextColor3 = C.Accent, Parent = detail })
	end
end

-- the account weapon (2026-12-30, Shared/Weapon): level with Weapon Ore, see the form's imprints
local function weaponPane(detail, info, state, call)
	local w = state.Player.Weapon
	if w == nil then
		return
	end
	local lines = {}
	table.insert(lines, ("<b>Weapon level %d</b>%s"):format(w.Level, if w.Effective < w.Level then (" (this hero uses %d: its level caps it)"):format(w.Effective) else ""))
	table.insert(lines, ("⛏ Weapon Ore: %s"):format(Short(w.Ore or 0)))
	if w.Cost then
		table.insert(lines, ("Next level: %d ore  -  Attack %s -> %s"):format(w.Cost, Short(math.floor(w.Attack or 0)), Short(math.floor(w.NextAttack or 0))))
	else
		table.insert(lines, Kit.tint(("At your hero's level (%d): level the hero to raise it further."):format(w.HeroLevel), C.Dim))
	end
	if w.Floor then
		table.insert(lines, Kit.tint("Keeps the strength of your old weapon until its level passes it.", C.Dim))
	end
	table.insert(lines, Kit.tint("One weapon for the whole account: every hero uses it in its own class form. Ore: new stages, stage bosses, dungeon floors.", C.Dim))
	table.insert(lines, "<b>Imprints of this form</b>")
	for _, imp in ipairs(w.Imprints or {}) do
		local text = ("%s %s (level %d): %s"):format(imp.Icon or "", imp.Name, imp.Level, imp.Text)
		table.insert(lines, if imp.Open then Kit.tint(text, C.Good) else Kit.tint(text .. "  - locked", C.Dim))
	end
	Kit.label({ Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, RichText = true, Text = table.concat(lines, "\n"), TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Parent = info })
	local can = w.Cost ~= nil and (w.Ore or 0) >= w.Cost
	Kit.button({ Size = UDim2.new(0.6, -14, 0, 30), Position = UDim2.new(0, 10, 1, -38), Text = if w.Cost then ("Level up (%d ⛏)"):format(w.Cost) else "At hero level", TextSize = 13, BackgroundColor3 = if can then C.Accent else C.PanelLight, TextColor3 = if can then Color3.fromRGB(30, 24, 10) else C.Dim, Parent = detail }, function()
		call("WeaponLevelUp", 1)
	end)
	Kit.button({ Size = UDim2.new(0.4, -6, 0, 30), Position = UDim2.new(0.6, 0, 1, -38), Text = "Max", TextSize = 13, BackgroundColor3 = if can then C.Good else C.PanelLight, TextColor3 = if can then C.Bg else C.Dim, Parent = detail }, function()
		call("WeaponLevelUp", "Max")
	end)
end

function Screens.Bag(container, state, call, extra)
	local gear = state.Player.Gear
	extra = extra or {}
	local tab = extra.BagTab or "Gear"
	Kit.clear(container)
	-- header: tabs, count, view toggle (extra.BagOnly: Hero > Gear or the Bag dock button show one view, no tabs)
	if extra.BagOnly then
		tab = extra.BagOnly
	end
	for index, name in ipairs(if extra.BagOnly then {} else { "Gear", "Stash" }) do
		Kit.button({ Size = UDim2.fromOffset(86, 30), Position = UDim2.fromOffset((index - 1) * 92, 0), Text = name, BackgroundColor3 = if tab == name then C.Accent else C.Panel, TextColor3 = if tab == name then C.Bg else C.Text, Parent = container }, function()
			extra.BagTab = name
			Screens.Bag(container, state, call, extra)
		end)
	end
	if tab == "Stash" then
		stashTab(container, state, call, extra)
		return
	end
	-- header: count, Equip best
	local count = Kit.label({ Size = UDim2.new(1, -404, 0, 30), Position = UDim2.fromOffset(184, 0), TextWrapped = false, TextScaled = false, Text = ("Bag %d/%d"):format(#gear.Inventory, gear.Cap), TextColor3 = C.Dim, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Parent = container })
	Kit.Hover(count, function() return "Worn pieces first (W), then the bag, strongest first. ▲ = better than what you wear. Sell spare gear at the Merchant." end)
	Kit.button({ Name = "EquipBest", Size = UDim2.fromOffset(110, 30), Position = UDim2.new(1, -110, 0, 0), Text = "Equip best", BackgroundColor3 = C.Good, TextColor3 = C.Bg, Parent = container }, function()
		call("EquipBestGear")
	end)
	-- worn pieces first, then the bag
	local entries = {}
	for _, slotName in ipairs(WORN_ORDER) do
		local item = gear.Equipped[slotName]
		if item then
			table.insert(entries, { Item = item, Worn = slotName })
		end
	end
	for _, item in ipairs(gear.Inventory) do
		table.insert(entries, { Item = item })
	end
	if #entries == 0 then
		Kit.label({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 40), Text = "Empty. Win fights to find gear.", TextColor3 = C.Dim, Parent = container })
		return
	end
	local chosen = nil
	for _, entry in ipairs(entries) do
		if entry.Item.Id == extra.BagSel then
			chosen = entry
		end
	end
	chosen = chosen or entries[1]

	-- card grid on the left
	local grid = Kit.new("ScrollingFrame", { Size = UDim2.new(0.56, -8, 1, -38), Position = UDim2.fromOffset(0, 36), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = container })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(62, 74), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingLeft = UDim.new(0, 3), PaddingBottom = UDim.new(0, 16), Parent = grid })
	for index, entry in ipairs(entries) do
		local item = entry.Item
		local cmp = if entry.Worn then { Verdict = "Worn" } else Tips.Compare(item, gear)
		local isSel = item.Id == chosen.Item.Id
		local color = Kit.rarityColor(if item.SetId then "Set" else item.Rarity)
		local card = Kit.button({ LayoutOrder = index, Text = "", BackgroundColor3 = if isSel then C.Panel elseif entry.Worn then Color3.fromRGB(40, 46, 70) else C.PanelLight, Parent = grid }, function()
			extra.BagSel = item.Id
			Screens.Bag(container, state, call, extra)
		end)
		Kit.new("UIStroke", { Color = if isSel then C.Accent else color, Thickness = if isSel then 3 else 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
		Icons.Item(card, item, { Size = UDim2.fromOffset(40, 40), Position = UDim2.new(0.5, -20, 0, 6) })
		Kit.label({ Size = UDim2.new(1, -4, 0, 14), Position = UDim2.fromOffset(2, 52), Text = Short(item.ItemPower or 0) .. (if (item.Upgrade or 0) > 0 then (" +" .. item.Upgrade) else ""), TextSize = 11, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = color, Parent = card })
		if entry.Worn then
			Kit.label({ Size = UDim2.fromOffset(16, 14), Position = UDim2.fromOffset(3, 2), Text = "W", TextSize = 10, Font = Enum.Font.GothamBold, TextColor3 = C.Accent, ZIndex = 3, Parent = card })
		elseif cmp.Verdict == "Up" then
			Kit.label({ Size = UDim2.fromOffset(16, 14), Position = UDim2.fromOffset(3, 2), Text = "▲", TextSize = 12, TextColor3 = C.Good, ZIndex = 3, Parent = card })
		elseif cmp.Verdict == "Down" then
			Kit.label({ Size = UDim2.fromOffset(16, 14), Position = UDim2.fromOffset(3, 2), Text = "▼", TextSize = 11, TextColor3 = C.Bad, ZIndex = 3, Parent = card })
		end
		if item.Rune then
			-- a rolled rune shows as a diamond in its rarity colour; an old carved stone keeps its glyph
			local glyph = if item.Rune.Value then "◆" else ((RuneCfg.Stats[item.Rune.Stat] or {}).Glyph or "?")
			Kit.label({ Size = UDim2.fromOffset(18, 16), Position = UDim2.new(1, -20, 0, 2), Text = glyph, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Kit.rarityColor(item.Rune.Tier), ZIndex = 3, Parent = card })
		end
		if item.Locked then
			Kit.label({ Size = UDim2.fromOffset(16, 14), Position = UDim2.new(1, -18, 0, 40), Text = "★", TextSize = 13, TextColor3 = C.Accent, ZIndex = 3, Parent = card })
		end
	end

	-- detail pane on the right
	local detail = Kit.frame({ Size = UDim2.new(0.44, -4, 1, -38), Position = UDim2.new(0.56, 0, 0, 36), BackgroundColor3 = C.Panel, Parent = container })
	local item = chosen.Item
	Icons.Item(detail, item, { Size = UDim2.fromOffset(48, 48), Position = UDim2.fromOffset(10, 10) })
	local info = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -76, 1, -54), Position = UDim2.fromOffset(66, 8), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = detail })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = info })

	Kit.label({ Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, RichText = true, Text = Tips.Item(item, gear), TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top, Parent = info })
	if item.Account then
		weaponPane(detail, info, state, call)
		return
	end
	-- the star: a locked piece is never sold (owner 2026-12-01)
	local star = Kit.button({ Size = UDim2.fromOffset(44, 30), Position = UDim2.new(1, -54, 1, -38), Text = if item.Locked then "★" else "☆", TextSize = 18, BackgroundColor3 = if item.Locked then C.Accent else C.PanelLight, TextColor3 = if item.Locked then Color3.fromRGB(30, 24, 10) else C.Text, Parent = detail }, function()
		call("LockGear", item.Id, not item.Locked)
	end)
	Kit.Hover(star, function()
		return if item.Locked then "Locked: never sold. Click to unlock." else "Lock it: a locked piece is never sold, not even by Sell all."
	end)
	-- bottom row: Equip / Unequip (runes are carved at the Rune Carver)
	if chosen.Worn then
		Kit.button({ Size = UDim2.new(1, -74, 0, 30), Position = UDim2.new(0, 10, 1, -38), Text = "Unequip", TextSize = 13, BackgroundColor3 = C.PanelLight, Parent = detail }, function()
			call("UnequipGear", chosen.Worn)
		end)
	else
		local better = Tips.Compare(item, gear).Verdict == "Up"
		Kit.button({ Size = UDim2.new(1, -74, 0, 30), Position = UDim2.new(0, 10, 1, -38), Text = if better then "Equip  ▲" else "Equip", TextSize = 13, BackgroundColor3 = if better then C.Accent else C.PanelLight, TextColor3 = if better then Color3.fromRGB(30, 24, 10) else C.Text, Parent = detail }, function()
			call("EquipGear", item.Id)
		end)
	end
	Kit.label({ Size = UDim2.new(1, -6, 0, 16), LayoutOrder = 2, Text = "Runes are carved at the Rune Carver in the plaza.", TextSize = 11, TextColor3 = C.Dim, Parent = info })
end

-- Combat log: the last fight, with times, so a hard boss can be studied -------
local function clock(t)
	return ("%d:%04.1f"):format(math.floor(t / 60), t % 60)
end

local function buildLog(fight, everyHit)
	local names, teams, petNames = {}, {}, {}
	for _, entry in ipairs(fight.Roster or {}) do
		names[entry.Id] = entry.Name
		teams[entry.Id] = entry.Team
		local petDef = entry.PetId and PetsLib.Defs[entry.PetId]
		if petDef then
			petNames[entry.Id] = petDef.DisplayName .. " (" .. entry.Name .. "'s pet)"
		end
	end
	for _, e in ipairs(fight.Events or {}) do
		if e.Type == "Spawn" and e.Entity then
			names[e.Entity.Id] = e.Entity.Name
			teams[e.Entity.Id] = e.Entity.Team
		end
	end
	local function who(id)
		local name = names[id] or tostring(id)
		return Kit.tint(name, if teams[id] == "Party" then C.Rare else C.Bad)
	end
	-- a pet's skill is cast by its owner in the sim, but it reads as the pet acting
	local function whoFor(id, abilityId)
		if type(abilityId) == "string" and abilityId:sub(1, 4) == "Pet_" and petNames[id] then
			return Kit.tint(petNames[id], C.Good)
		end
		return who(id)
	end
	local function ability(id)
		local def = Abilities[id] or (UltCfg.Defs and UltCfg.Defs[id])
		return def and def.DisplayName or tostring(id)
	end

	local lines, bigHits, times = {}, {}, {}
	local function add(t, text)
		table.insert(times, t)
		table.insert(lines, ("%s  %s"):format(Kit.tint(clock(t), C.Dim), text))
	end
	for _, e in ipairs(fight.Events or {}) do
		local t = e.T or 0
		local kind = e.Type
		if kind == "Cast" then
			add(t, ("%s casts %s (Lv %d)"):format(whoFor(e.Source, e.Ability), Kit.tint(ability(e.Ability), C.Accent), e.Level or 1))
		elseif kind == "Telegraph" then
			table.insert(bigHits, clock(t + (e["In"] or 0)))
			add(t, ("%s  %s winds up %s - lands in %.1fs"):format(Kit.tint("WARNING", C.Bad), who(e.Source), Kit.tint(ability(e.Ability), C.Bad), e["In"] or 0))
		elseif kind == "Interrupt" then
			add(t, ("%s interrupts %s"):format(who(e.Source), Kit.tint(ability(e.Ability), C.Good or C.Accent)))
		elseif kind == "Spawn" and e.Entity then
			add(t, ("%s summons %s"):format(who(e.Source), who(e.Entity.Id)))
		elseif kind == "Ultimate" then
			add(t, Kit.tint("ULTIMATE: " .. ability(e.Ability), Kit.Colors.Epic))
		elseif kind == "Death" then
			add(t, ("%s falls"):format(who(e.Target)))
		elseif kind == "Revive" then
			add(t, ("%s is revived"):format(who(e.Target)))
		elseif kind == "Status" and everyHit then
			add(t, ("%s gets %s (%.0fs)"):format(who(e.Target), e.Status, e.Duration or 0))
		elseif kind == "StatusEnd" and e.Reason == "Consumed" then
			-- a finisher used up the combo layers (shown in both log views, so combos can be checked after a fight)
			local mark = tostring(e.Status):gsub("(%l)(%u)", "%1 %2")
			add(t, ("%s  %d %s used up on %s"):format(Kit.tint(("COMBO x%d!"):format(e.Stacks or 1), Kit.Colors.Epic), e.Stacks or 1, mark, who(e.Target)))
		elseif kind == "StatusEnd" and everyHit then
			add(t, ("%s loses %s%s"):format(who(e.Target), e.Status, e.Reason == "Broken" and " (shield broken)" or ""))
		elseif kind == "Damage" then
			local isBasic = e.Tag == "BasicAttack"
			local enemySource = teams[e.Source] ~= "Party"
			local fromPet = type(e.Tag) == "string" and e.Tag:sub(1, 4) == "Pet_"
			if everyHit or fromPet or (enemySource and not isBasic) then
				local absorbed = (e.Absorbed or 0) > 0 and ("  (" .. math.floor(e.Absorbed + 0.5) .. " absorbed)") or ""
				add(t, ("%s hits %s for %d%s%s%s"):format(whoFor(e.Source, e.Tag), who(e.Target), math.floor((e.Amount or 0) + 0.5), e.Crit and " CRIT" or "", isBasic and "" or (" [" .. ability(e.Tag) .. "]"), absorbed))
			end
		elseif kind == "Heal" and (everyHit or (type(e.Tag) == "string" and e.Tag:sub(1, 4) == "Pet_")) and (e.Amount or 0) > 0 then
			add(t, ("%s heals %s for %s%s"):format(whoFor(e.Source, e.Tag), who(e.Target), Short(e.Amount or 0), e.Tag and e.Tag ~= "BasicAttack" and (" [" .. ability(e.Tag) .. "]") or ""))
		elseif kind == "End" then
			add(t, Kit.tint(if e.Winner == "Party" then "Victory" else "Defeat", if e.Winner == "Party" then C.Good else C.Bad))
		end
	end
	return lines, bigHits, times
end
Screens.BuildLog = buildLog

-- Damage meter: one bar per hero, pet and minion group, players in their own colours -----
function Screens.DamageMeter(parent, stats, widthScale)
	local top = stats.Rows[1] and math.max(stats.Rows[1].Damage, 1) or 1
	Kit.label({
		Size = UDim2.new(1, -8, 0, 18), RichText = true, TextSize = 12, TextColor3 = C.Dim,
		Text = ("%s %s  -  %s DPS"):format(stats.Title or "Party damage", Kit.tint(Short(stats.Total), C.Text), Kit.tint(Short(stats.Dps), C.Accent)),
		Parent = parent, LayoutOrder = 0,
	})
	for i, r in ipairs(stats.Rows) do
		local color = FightStats.PlayerColor(r.Color)
		local fill = if r.Kind == "Enemy" then Color3.fromRGB(220, 80, 80) elseif r.Kind == "Hero" then color else color:Lerp(Color3.new(1, 1, 1), 0.35)
		local bar = Kit.frame({ Size = UDim2.new(1, -8, 0, 22), BackgroundColor3 = Color3.fromRGB(26, 30, 48), LayoutOrder = i, Parent = parent })
		Kit.frame({ Size = UDim2.new(math.max(r.Damage / top, 0.01), 0, 1, 0), BackgroundColor3 = fill, BackgroundTransparency = if r.Kind == "Hero" then 0.25 else 0.5, Parent = bar })
		local prefix = if r.Kind == "Pet" then "🐾 " elseif r.Kind == "Minion" then "💀 " elseif r.Kind == "Enemy" then "👹 " else ""
		Kit.label({ Size = UDim2.new(0.62, 0, 1, 0), Position = UDim2.fromOffset(6, 0), Text = prefix .. r.Name, TextSize = 12, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = bar })
		Kit.label({ Size = UDim2.new(0.38, -8, 1, 0), Position = UDim2.new(0.62, 0, 0, 0), TextXAlignment = Enum.TextXAlignment.Right, TextSize = 12, TextWrapped = false, Text = ("%s/s  %d%%"):format(require(Shared.Util.NumberFormat).Short(r.Dps), math.floor(r.Share * 100 + 0.5)), Parent = bar })
	end
end

function Screens.Log(container, state, call, extra)
	local scroll = list(container)
	local fight = extra and extra.LastFight
	if not (fight and fight.Events) then
		Kit.label({ Size = UDim2.new(1, 0, 0, 40), Text = "No fight recorded yet. Win or lose one and it shows up here.", TextColor3 = C.Dim, Parent = scroll })
		return
	end
	local everyHit = extra.LogAll == true
	local head = row(scroll, 74)
	local result = if fight.Won then Kit.tint("Cleared", C.Good) elseif fight.TimedOut then Kit.tint("Timed out", C.Bad) else Kit.tint("Defeated", C.Bad)
	local lines, bigHits = buildLog(fight, everyHit)
	Kit.label({
		Size = UDim2.new(1, -170, 1, -6), Position = UDim2.fromOffset(8, 3), RichText = true, TextSize = 13,
		Text = ("Stage %d  -  %s  -  %s\n%s"):format(fight.Stage or 0, result, clock(fight.Duration or 0), #bigHits > 0 and ("Boss big hits land at: " .. table.concat(bigHits, ", ") .. "\nTime a shield BEFORE, a heal AFTER.") or "Skills cast in slot order as soon as they are ready."),
		Parent = head,
	})
	Kit.button({ Size = UDim2.fromOffset(150, 44), Position = UDim2.new(1, -158, 0.5, -22), Text = everyHit and "Show key moments" or "Show every hit", Parent = head }, function()
		extra.LogAll = not everyHit
		Screens.Log(container, state, call, extra)
	end)
	local meter = Kit.frame({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, NoCorner = true, Parent = scroll })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = meter })
	Screens.DamageMeter(meter, FightStats.Compute(fight))
	local sources = Kit.frame({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, NoCorner = true, Parent = scroll })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sources })
	Screens.DamageMeter(sources, FightStats.Sources(fight))
	local shown = 0
	for _, text in ipairs(lines) do
		shown += 1
		if shown > 400 then
			Kit.label({ Size = UDim2.new(1, -8, 0, 20), Text = "... log trimmed", TextColor3 = C.Dim, Parent = scroll })
			break
		end
		Kit.label({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, RichText = true, TextSize = 12, Text = text, Parent = scroll })
	end
end

-- Daily --------------------------------------------------------------------
-- A seven day login calendar: one card per day with what it pays, ticked once claimed, today lit up. The cycle repeats and
-- missing a day starts it again at day 1.
function Screens.Daily(container, state, call)
	local daily = state.Player.Daily
	local scroll = list(container)
	local head = row(scroll, 74)
	local text = if daily.CanClaim then ("Day %d reward is ready!"):format(daily.NextDay) else ("Claimed today. Come back tomorrow for day %d."):format(daily.NextDay % #daily.Week + 1)
	Kit.label({ Size = UDim2.new(1, -190, 0, 28), Position = UDim2.fromOffset(10, 6), Text = text, TextSize = 17, Font = Enum.Font.GothamBold, TextColor3 = if daily.CanClaim then C.Accent else C.Text, Parent = head })
	Kit.label({ Size = UDim2.new(1, -190, 0, 36), Position = UDim2.fromOffset(10, 34), Text = ("Login streak: %d day%s. The week repeats; missing a day starts it again at day 1."):format(daily.Streak, daily.Streak == 1 and "" or "s"), TextSize = 12, TextColor3 = C.Dim, Parent = head })
	if daily.CanClaim then
		Kit.button({ Size = UDim2.fromOffset(160, 44), Position = UDim2.new(1, -170, 0.5, -22), Text = "Claim day " .. daily.NextDay, BackgroundColor3 = C.Accent, TextColor3 = Color3.fromRGB(30, 24, 10), Parent = head }, function()
			call("ClaimDaily")
		end)
	end

	local grid = Kit.frame({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, NoCorner = true, Parent = scroll })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(112, 118), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	for _, entry in ipairs(daily.Week) do
		local today, done = entry.State == "Today", entry.State == "Claimed"
		local card = Kit.frame({ BackgroundColor3 = if today then Color3.fromRGB(70, 58, 26) elseif done then Color3.fromRGB(26, 44, 34) else C.Panel, LayoutOrder = entry.Day, Parent = grid })
		Kit.new("UIStroke", { Color = if today then C.Accent elseif done then C.Good else Color3.fromRGB(70, 76, 104), Thickness = if today then 3 else 1, Parent = card })
		Kit.label({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 4), Text = ("Day %d"):format(entry.Day), TextSize = 13, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if today then C.Accent else C.Text, Parent = card })
		local lines = { ("💰 %s"):format(tostring(entry.Reward.Gold)) }
		if (entry.Reward.Wishstones or 0) > 0 then
			table.insert(lines, ("🌠 %d wishstones"):format(entry.Reward.Wishstones))
		end
		if (entry.Reward.SkillPicks or 0) > 0 then
			table.insert(lines, ("🎁 %d skill pick"):format(entry.Reward.SkillPicks))
		end
		Kit.label({ Size = UDim2.new(1, -8, 0, 62), Position = UDim2.fromOffset(4, 26), Text = table.concat(lines, "\n"), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Parent = card })
		Kit.label({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 1, -24), Text = if done then "✅ Claimed" elseif today then "Today" else "", TextSize = 12, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if done then C.Good else C.Accent, Parent = card })
	end
end

-- Errands (the Notice Board at the Town Gate) ------------------------------------
-- state.Player.Errands = Shared/Errands.Status: today's town errands, who gives each, the reward and where it stands.
function Screens.Errands(container, state, call)
	local info = state.Player.Errands
	local scroll = list(container)
	if not info then
		Kit.label({ Size = UDim2.new(1, 0, 0, 30), Text = "Loading...", TextColor3 = C.Dim, Parent = scroll })
		return
	end
	local head = row(scroll, 52)
	Kit.label({ Size = UDim2.new(1, -150, 0, 24), Position = UDim2.fromOffset(10, 4), Text = ("Town errands today: %d / %d done"):format(info.DoneCount, info.Total), TextSize = 17, Font = Enum.Font.GothamBold, TextColor3 = C.Accent, Parent = head })
	Kit.label({ Size = UDim2.new(1, -150, 0, 20), Position = UDim2.fromOffset(10, 28), Text = "Talk to townsfolk with a yellow ! to start one. New errands every day.", TextSize = 12, TextColor3 = C.Dim, TextWrapped = true, Parent = head })
	if info.Active then
		Kit.button({ Size = UDim2.fromOffset(130, 34), Position = UDim2.new(1, -140, 0.5, -17), Text = "Drop errand", BackgroundColor3 = C.Panel, Parent = head }, function()
			call("ErrandAbandon")
		end)
	end
	for _, e in ipairs(info.List) do
		local r = row(scroll, 64)
		local done, active = e.State == "Done", e.State == "Active"
		Kit.new("UIStroke", { Color = if active then C.Accent elseif done then C.Good else Color3.fromRGB(70, 76, 104), Thickness = if active then 2 else 1, Parent = r })
		Kit.label({ Size = UDim2.new(1, -200, 0, 22), Position = UDim2.fromOffset(10, 4), Text = e.Name .. "  -  " .. e.GiverName, TextSize = 15, Font = Enum.Font.GothamBold, TextColor3 = if done then C.Dim else C.Text, Parent = r })
		local sub = e.Blurb
		if active and info.Active then
			sub = ("Step %d/%d: %s"):format(info.Active.Step, info.Active.Steps, info.Active.Text)
		end
		Kit.label({ Size = UDim2.new(1, -200, 0, 34), Position = UDim2.fromOffset(10, 26), Text = sub, TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = if active then C.Accent else C.Dim, Parent = r })
		Kit.label({ Size = UDim2.fromOffset(180, 36), Position = UDim2.new(1, -190, 0, 4), Text = "🌠 " .. table.concat(e.Reward, "\n"), TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top, TextXAlignment = Enum.TextXAlignment.Right, Parent = r })
		Kit.label({ Size = UDim2.fromOffset(180, 18), Position = UDim2.new(1, -190, 1, -22), Text = if done then "Done today" elseif active then "In progress" else "Ready", TextSize = 12, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = if done then C.Good elseif active then C.Accent else C.Text, Parent = r })
	end
	-- the other things to do round town
	local relics = state.Player.Relics
	local fishing = state.Player.Fishing
	local more = row(scroll, 64)
	Kit.label({ Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 4), Text = "More to do in town", TextSize = 15, Font = Enum.Font.GothamBold, Parent = more })
	Kit.label({
		Size = UDim2.new(1, -20, 0, 36), Position = UDim2.fromOffset(10, 24), TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Dim, Parent = more,
		Text = ("💎 Relics found: %d / %d (hidden round town, new every Monday)   🎣 Paid catches left today: %d   🐾 Pet park: %s"):format(
			relics and relics.Count or 0, relics and relics.Total or 10, fishing and fishing.Left or 0, if state.Player.PetPlayed then "played today" else "ready"),
	})
end

-- Ranks --------------------------------------------------------------------
-- extra.Board = reply of GetLeaderboard, extra.BoardCategory = "Points"|"Stage"|"Level"|"Class_<class>",
-- extra.ShowBoard(categoryId) switches tabs.
function Screens.Ranks(container, _, _, extra)
	local Leaderboards = require(Shared.Leaderboards)
	local scroll = list(container)
	-- three tabs per row: Season points, All-time stage, All-time level, then one per class (season points as it)
	local PER_ROW = 3
	local tabs
	for index, category in ipairs(Leaderboards.Categories) do
		local col = (index - 1) % PER_ROW
		if col == 0 then
			tabs = row(scroll, 44)
		end
		Kit.button({
			Size = UDim2.fromOffset(150, 36), Position = UDim2.fromOffset(4 + col * 158, 4), Text = category.Name,
			BackgroundColor3 = if extra.BoardCategory == category.Id then C.Accent else C.Panel, Parent = tabs,
		}, function()
			if extra.ShowBoard then
				extra.ShowBoard(category.Id)
			end
		end)
	end
	local board = extra.Board
	if not board then
		Kit.label({ Size = UDim2.new(1, 0, 0, 30), Text = "Loading...", TextColor3 = C.Dim, Parent = scroll })
		return
	end
	if #board.Rows == 0 then
		Kit.label({ Size = UDim2.new(1, 0, 0, 30), Text = "No scores yet. Check back in a minute.", TextColor3 = C.Dim, Parent = scroll })
	end
	for _, entry in ipairs(board.Rows) do
		local r = row(scroll, 32)
		local mine = entry.UserId == game:GetService("Players").LocalPlayer.UserId
		Kit.label({ Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0), Text = ("%d.  %s   %s"):format(entry.Rank, entry.Name, Leaderboards.Format(extra.BoardCategory, entry.Value)), TextColor3 = mine and C.Accent or C.Text, Parent = r })
	end
	if board.Mine and board.Mine.Value then
		Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = ("You: %s%s"):format(Leaderboards.Format(extra.BoardCategory, board.Mine.Value), board.Mine.Rank and ("  (rank " .. board.Mine.Rank .. ")") or "  (not in the top list yet)"), TextColor3 = C.Dim, Parent = scroll })
	end
end

-- Inspect ------------------------------------------------------------------
-- Public card for another player (state is not used; extra.Inspect is the reply
-- of the server's Inspect action).
function Screens.Inspect(container, _, _, extra)
	local info = extra and extra.Inspect
	local scroll = list(container)
	if not info then
		Kit.label({ Size = UDim2.new(1, 0, 0, 30), Text = "Nobody selected.", TextColor3 = C.Dim, Parent = scroll })
		return
	end
	local PetConfig = require(Shared.Config.Pets)
	local pet = info.PetId and PetConfig.Defs[info.PetId]
	local zone = Zones.ForStage(info.PartyStage or 1)
	local head = row(scroll, 92)
	local lines = {
		("%s  -  %s  Lv %d%s"):format(info.Name, info.ClassId, info.Level, info.Online and "" or "  (ghost)"),
		("Pet: %s"):format(pet and ("%s  Lv %d  (%s)"):format(pet.DisplayName, info.PetLevel or 1, require(Shared.Pets).Describe(info.PetId, info.PetLevel)) or "none"),
		("Party is on %s, stage %d (furthest %d)"):format(zone.Name, info.PartyStage or 1, info.PartyFrontier or 1),
		info.Partner and ("Partner: %s (%s Lv %d)"):format(info.Partner.Name, info.Partner.ClassId, info.Partner.Level) or "Partner: none",
	}
	Kit.label({ Size = UDim2.new(1, -16, 1, -8), Position = UDim2.fromOffset(8, 4), Text = table.concat(lines, "\n"), Parent = head })
	Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = "Skills", TextColor3 = C.Dim, Parent = scroll })
	for slot, id in ipairs(info.Loadout or {}) do
		local def = Abilities[id]
		if def then
			local r = row(scroll, 34)
			Kit.label({ Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0), Text = ("%d. %s  Lv %d"):format(slot, def.DisplayName, info.SlotLevels[slot] or 1), TextColor3 = Icons.SkillNameColor(def), Parent = r })
		end
	end
	if #(info.PassiveIds or {}) > 0 then
		local names = {}
		for _, id in ipairs(info.PassiveIds) do
			table.insert(names, PassiveCfg.Defs[id] and PassiveCfg.Defs[id].DisplayName or id)
		end
		Kit.label({ Size = UDim2.new(1, 0, 0, 22), Text = "Passives: " .. table.concat(names, ", "), TextColor3 = C.Dim, TextSize = 13, Parent = scroll })
	end
end

-- Pets ---------------------------------------------------------------------
-- Pet gear: four slots (open as the active pet levels) and the bag of pieces
function Screens.PetGear(container, state, call, extra)
	Kit.clear(container)
	local g = state.Player.PetGear
	if not g then
		return
	end
	local PetGearConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.PetGear)
	local function statText(piece)
		return ("+%.1f%% %s"):format(piece.Value * 100, (PetGearConfig.StatUnits[piece.Stat] or {}).Label or piece.Stat)
	end
	local function pieceText(piece)
		return ("%s %s\n%s"):format(Kit.tint(piece.Rarity, Kit.rarityColor(piece.Rarity)), piece.Kind, statText(piece))
	end
	Kit.button({ Size = UDim2.fromOffset(110, 24), Position = UDim2.fromOffset(0, 0), Text = "◀ Pets", TextSize = 12, BackgroundColor3 = C.Panel, Parent = container }, function()
		extra.PetsView = nil
		Screens.Pets(container, state, call, extra)
	end)
	Kit.label({ Size = UDim2.new(1, -120, 0, 24), Position = UDim2.fromOffset(120, 0), Text = ("Pet gear makes your PET stronger. Your pet is Lv %d; more slots open as it levels."):format(g.PetLevel), TextSize = 12, TextColor3 = C.Dim, Parent = container })
	for slot = 1, #g.Kinds do
		local open = slot <= g.Open
		local piece = g.Equipped[g.Kinds[slot]]
		local tile = Kit.button({ Size = UDim2.new(0.25, -6, 0, 78), Position = UDim2.new((slot - 1) * 0.25, 0, 0, 30), Text = "", BackgroundColor3 = if open then C.PanelLight else C.Panel, Parent = container }, function()
			if piece then
				call("UnequipPetGear", slot)
			end
		end)
		Kit.new("UIStroke", { Color = if piece then Kit.rarityColor(piece.Rarity) else C.Dim, Thickness = if piece then 2 else 1, Transparency = if open then 0 else 0.6, Parent = tile })
		Kit.label({ Size = UDim2.new(1, -4, 0, 16), Position = UDim2.fromOffset(2, 3), Text = (PetGearConfig.KindGlyph[g.Kinds[slot]] or "") .. " " .. g.Kinds[slot], TextSize = 12, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if open then C.Text else C.Dim, Parent = tile })
		if not open then
			Kit.label({ Size = UDim2.new(1, -4, 0, 40), Position = UDim2.fromOffset(2, 24), Text = ("🔒\nPet Lv %d"):format(g.SlotNeeds[slot]), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Dim, Parent = tile })
		elseif piece then
			Kit.label({ Size = UDim2.new(1, -6, 0, 50), Position = UDim2.fromOffset(3, 22), RichText = true, Text = pieceText(piece) .. "\n<font size=\"9\">tap to remove</font>", TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Text, Parent = tile })
		else
			Kit.label({ Size = UDim2.new(1, -4, 0, 40), Position = UDim2.fromOffset(2, 28), Text = "empty", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Dim, Parent = tile })
		end
	end
	-- filter by kind (owner 2026-12-13)
	local filter = extra.PetGearFilter
	local chips = { false, table.unpack(g.Kinds) }
	for index, kind in ipairs(chips) do
		local on = (kind or nil) == filter
		Kit.button({ Size = UDim2.new(1 / #chips, -4, 0, 22), Position = UDim2.new((index - 1) / #chips, 0, 0, 112), Text = if kind then (PetGearConfig.KindGlyph[kind] or "") .. " " .. kind else "All", TextSize = 11, BackgroundColor3 = if on or (filter == nil and kind == false) then C.Accent else C.Panel, TextColor3 = if on or (filter == nil and kind == false) then Color3.fromRGB(30, 24, 10) else C.Text, Parent = container }, function()
			extra.PetGearFilter = kind or nil
			Screens.PetGear(container, state, call, extra)
		end)
	end
	Kit.label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 138), Text = ("Bag  %d / %d   -   the Pet Store sells crates, sells by rarity and makes the bag bigger. Heart a piece to keep it."):format(#g.Bag, g.BagSize), TextSize = 11, TextColor3 = C.Dim, Parent = container })
	local scroll = Kit.new("ScrollingFrame", { Name = "PetGearBag", Size = UDim2.new(1, 0, 1, -160), Position = UDim2.fromOffset(0, 158), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = container })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	-- favorites first, then rarity, then the biggest value
	local rankOf = { Legendary = 4, Epic = 3, Rare = 2, Common = 1 }
	local list = {}
	for _, piece in ipairs(g.Bag) do
		if filter == nil or piece.Kind == filter then
			table.insert(list, piece)
		end
	end
	table.sort(list, function(a, b)
		if (a.Favorite == true) ~= (b.Favorite == true) then
			return a.Favorite == true
		end
		if rankOf[a.Rarity] ~= rankOf[b.Rarity] then
			return rankOf[a.Rarity] > rankOf[b.Rarity]
		end
		return a.Value > b.Value
	end)
	for index, piece in ipairs(list) do
		local slot
		for i, kind in ipairs(g.Kinds) do
			if kind == piece.Kind then slot = i end
		end
		local locked = slot > g.Open
		local worn = g.Equipped[piece.Kind]
		local better = worn ~= nil and worn.Stat == piece.Stat and piece.Value > worn.Value
		local r = Kit.frame({ Size = UDim2.new(1, -8, 0, 40), BackgroundColor3 = C.PanelLight, LayoutOrder = index, Parent = scroll })
		Kit.new("UIStroke", { Color = Kit.rarityColor(piece.Rarity), Thickness = 1.5, Parent = r })
		Kit.label({ Size = UDim2.new(1, -150, 1, 0), Position = UDim2.fromOffset(8, 0), RichText = true, Text = ("%s %s  %s%s\n%s"):format(PetGearConfig.KindGlyph[piece.Kind] or "", Kit.tint(piece.Rarity .. " " .. piece.Kind, Kit.rarityColor(piece.Rarity)), if locked then "(slot locked)" else "", if better then "  ▲ better than worn" else "", statText(piece)), TextSize = 12, TextColor3 = C.Text, Parent = r })
		local eq = Kit.button({ Size = UDim2.fromOffset(78, 30), Position = UDim2.new(1, -118, 0.5, -15), Text = if locked then "🔒 Locked" else "Wear", TextSize = 12, BackgroundColor3 = if locked then C.Panel else C.Accent, TextColor3 = if locked then C.Dim else Color3.fromRGB(30, 24, 10), Parent = r }, function()
			if not locked then
				call("EquipPetGear", piece.Id)
			end
		end)
		eq.Active = not locked
		if locked then
			Kit.Hover(eq, function() return ("The %s slot opens when your pet reaches Lv %d (it is Lv %d)."):format(piece.Kind, g.SlotNeeds[slot] or 0, g.PetLevel) end)
		end
		local heart = Kit.button({ Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -36, 0.5, -15), Text = if piece.Favorite then "❤️" else "🤍", TextSize = 14, BackgroundColor3 = C.Panel, Parent = r }, function()
			call("FavoritePetGear", piece.Id, not piece.Favorite)
		end)
		Kit.Hover(heart, function() return "Favorites are kept when you sell pet gear by rarity at the Pet Store." end)
	end
	if #list == 0 then
		Kit.label({ Size = UDim2.new(1, 0, 0, 40), Text = if #g.Bag == 0 then "No pet gear yet. Visit the Pet Store." else "No pet gear of this kind in your bag.", TextColor3 = C.Dim, TextSize = 13, Parent = scroll })
	end
end

function Screens.Pets(container, state, call, extra)
	if extra.PetsView == "Gear" then
		return Screens.PetGear(container, state, call, extra)
	end
	Kit.clear(container)
	local pets = table.clone(state.Player.Pets or {})
	local rankOf = { Legendary = 4, Epic = 3, Rare = 2, Common = 1 }
	table.sort(pets, function(a, b)
		if a.Owned ~= b.Owned then
			return a.Owned
		end
		-- worn pets first (slot 1, then 2), then the favorites (owner 2026-12-12), then rarity and name
		local slotA, slotB = a.Slot or 9, b.Slot or 9
		if slotA ~= slotB then
			return slotA < slotB
		end
		if (a.Favorite == true) ~= (b.Favorite == true) then
			return a.Favorite == true
		end
		if rankOf[a.Rarity] ~= rankOf[b.Rarity] then
			return rankOf[a.Rarity] > rankOf[b.Rarity]
		end
		return a.Name < b.Name
	end)
	local selected
	for _, pet in ipairs(pets) do
		if pet.Id == extra.PetSel and pet.Owned then
			selected = pet
		end
	end
	if not selected then
		for _, pet in ipairs(pets) do
			if pet.Active then
				selected = pet
			end
		end
		selected = selected or (pets[1] and pets[1].Owned and pets[1]) or nil
	end

	-- slim shard strip across the top
	local shards, info, coll = state.Player.PetShards or {}, state.Player.PetShardInfo or { PetCost = 30, CondenseCost = 10 }, state.Player.PetCollection
	local strip = Kit.frame({ Size = UDim2.new(1, -8, 0, 30), Position = UDim2.fromOffset(0, 0), BackgroundColor3 = C.Panel, Parent = container })
	local parts = {}
	for _, rarity in ipairs({ "Common", "Rare", "Epic", "Legendary" }) do
		table.insert(parts, ("%s %d"):format(Kit.tint(rarity:sub(1, 1), Kit.rarityColor(rarity)), shards[rarity] or 0))
	end
	local bonus = if coll then ("  |  +%.1f%%"):format(coll.Percent or 0) else "" -- the collection bonus; "Collection" did not fit beside the buttons
	local shardLabel = Kit.label({ Size = UDim2.new(1, -240, 1, 0), Position = UDim2.fromOffset(10, 0), RichText = true, TextSize = 12, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, ClipsDescendants = true, Text = ("<b>Shards</b>  %s%s"):format(table.concat(parts, "   "), bonus), Parent = strip })
	Kit.Hover(shardLabel, function()
		return ("Spare copies of max-rank pets become shards.\n%d shards buy a pet of that rarity; %d condense into 1 of the next rarity.%s"):format(info.PetCost, info.CondenseCost, if coll then ("\nCollection bonus: +%.1f%% from every pet you own."):format(coll.Percent or 0) else "")
	end)
	local gearBtn = Kit.button({ Size = UDim2.fromOffset(84, 22), Position = UDim2.new(1, -226, 0, 4), Text = "Pet gear", TextSize = 12, BackgroundColor3 = C.PanelLight, Parent = strip }, function()
		extra.PetsView = "Gear"
		Screens.Pets(container, state, call, extra)
	end)
	if state.Player.PetGear and state.Player.PetGear.Ready then
		Kit.frame({ Size = UDim2.fromOffset(10, 10), Position = UDim2.new(1, -8, 0, -3), BackgroundColor3 = C.Bad, ZIndex = 4, Parent = gearBtn }) -- something to wear
	end
	Kit.button({ Size = UDim2.fromOffset(120, 22), Position = UDim2.new(1, -130, 0, 4), Text = "Condense all", TextSize = 12, BackgroundColor3 = C.Accent, TextColor3 = Color3.fromRGB(30, 24, 10), Parent = strip }, function()
		call("CondensePetShards", "All")
	end)

	-- card grid on the left
	local grid = Kit.new("ScrollingFrame", { Size = UDim2.new(0.56, -8, 1, -38), Position = UDim2.fromOffset(0, 36), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = container })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(78, 92), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingLeft = UDim.new(0, 3), PaddingBottom = UDim.new(0, 16), Parent = grid }) -- scroll a little past the last row (owner 2026-12-06: it sat on the border)
	for index, pet in ipairs(pets) do
		local isSel = selected ~= nil and pet.Id == selected.Id
		local color = Kit.rarityColor(pet.Rarity)
		local card = Kit.button({ LayoutOrder = index, Text = "", BackgroundColor3 = if pet.Owned then C.PanelLight else C.Panel, Parent = grid }, function()
			if pet.Owned then
				extra.PetSel = pet.Id
				if extra.NewPets and extra.NewPets[pet.Id] then
					extra.NewPets[pet.Id] = nil -- looked at: no longer new
					if extra.RedrawAll then
						extra.RedrawAll() -- the dots on the Pets tab and the Hero button go out too
						return
					end
				end
				Screens.Pets(container, state, call, extra)
			end
		end)
		Kit.new("UIStroke", { Color = if pet.Slot then C.Accent else color, Thickness = if isSel or pet.Slot then 3 else 1.5, Transparency = if pet.Owned then 0 else 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
		-- red dot: a rank up is ready, or the pet is new this visit (Main heroDots)
		local isNew = extra.NewPets ~= nil and extra.NewPets[pet.Id] == true
		if pet.Owned and (isNew or ((pet.Rank or 1) < (pet.MaxRank or 1) and (pet.Copies or 0) >= (pet.RankCost or 1))) then
			Kit.frame({ Size = UDim2.fromOffset(12, 12), Position = UDim2.new(1, -10, 0, -2), BackgroundColor3 = C.Bad, ZIndex = 6, Parent = card })
			if isNew then
				Kit.label({ Size = UDim2.fromOffset(30, 12), Position = UDim2.new(1, -40, 0, 2), Text = "NEW", TextSize = 9, Font = Enum.Font.GothamBlack, TextColor3 = C.Bad, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 6, Parent = card })
			end
		end
		if pet.Owned then
			Icons.Pet(card, pet.Id, { Size = UDim2.fromOffset(46, 46), Position = UDim2.new(0.5, -23, 0, 6) })
			Kit.label({ Size = UDim2.new(1, -4, 0, 14), Position = UDim2.fromOffset(2, 54), Text = pet.Name, TextSize = 11, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = color, Parent = card })
			Kit.label({ Size = UDim2.new(1, -4, 0, 12), Position = UDim2.fromOffset(2, 70), Text = ("Lv %d  %s"):format(pet.Level, string.rep("★", pet.Rank or 1)), TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Dim, Parent = card })
			if pet.Slot == 1 then
				Kit.label({ Size = UDim2.fromOffset(26, 14), Position = UDim2.fromOffset(3, 2), Text = "1st", TextSize = 10, Font = Enum.Font.GothamBold, TextColor3 = C.Accent, TextWrapped = false, Parent = card })
			elseif pet.Slot == 2 then
				Kit.label({ Size = UDim2.fromOffset(26, 14), Position = UDim2.fromOffset(3, 2), Text = "2nd", TextSize = 10, Font = Enum.Font.GothamBold, TextColor3 = C.Accent, TextWrapped = false, Parent = card })
			end
			if pet.Favorite then
				-- the favorite mark sits beside the worn mark (or in the corner when the pet is not worn)
				Kit.label({ Size = UDim2.fromOffset(16, 14), Position = UDim2.fromOffset(if pet.Slot == 2 or pet.Slot == 1 then 30 else 3, 2), Text = "❤️", TextSize = 11, Parent = card })
			end
			if (pet.RankCost or 1) <= (pet.Copies or 0) and (pet.Rank or 1) < (pet.MaxRank or 1) then
				Kit.label({ Size = UDim2.fromOffset(16, 14), Position = UDim2.new(1, -19, 0, 2), Text = "▲", TextSize = 12, TextColor3 = Color3.fromRGB(130, 235, 150), Parent = card })
			end
		else
			Icons.Pet(card, pet.Id, { Size = UDim2.fromOffset(46, 46), Position = UDim2.new(0.5, -23, 0, 6), Locked = true, Milestone = pet.UnlockStage ~= nil, LockText = if pet.UnlockStage then ("Stg " .. pet.UnlockStage) else nil })
			Kit.label({ Size = UDim2.new(1, -4, 0, 14), Position = UDim2.fromOffset(2, 54), Text = pet.Name, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Dim, Parent = card })
			Kit.label({ Size = UDim2.new(1, -4, 0, 12), Position = UDim2.fromOffset(2, 70), Text = if pet.UnlockStage then ("Clear stage %d"):format(pet.UnlockStage) else "Wishing Tree", TextSize = 9, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Dim, Parent = card })
		end
	end

	-- detail pane on the right
	local detail = Kit.frame({ Size = UDim2.new(0.44, -4, 1, -38), Position = UDim2.new(0.56, 0, 0, 36), BackgroundColor3 = C.Panel, Parent = container })
	if not selected then
		Kit.label({ Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), Text = "No pets yet. Make a wish at the Wishing Tree.", TextColor3 = C.Dim, TextSize = 13, Parent = detail })
		return
	end
	local pet = selected
	local color = Kit.rarityColor(pet.Rarity)
	Icons.Pet(detail, pet.Id, { Size = UDim2.fromOffset(54, 54), Position = UDim2.fromOffset(10, 10) })
	Kit.label({ Size = UDim2.new(1, -114, 0, 22), Position = UDim2.fromOffset(72, 10), Text = pet.Name, TextSize = 17, Font = Enum.Font.GothamBold, TextColor3 = color, Parent = detail })
	Kit.label({ Size = UDim2.new(1, -78, 0, 16), Position = UDim2.fromOffset(72, 32), Text = ("%s  |  Lv %d / %d"):format(pet.Rarity, pet.Level, pet.MaxLevel), TextSize = 12, TextColor3 = C.Dim, Parent = detail })
	Kit.label({ Size = UDim2.new(1, -170, 0, 16), Position = UDim2.fromOffset(72, 48), Text = string.rep("★", pet.Rank or 1) .. string.rep("☆", (pet.MaxRank or 1) - (pet.Rank or 1)), TextSize = 13, TextColor3 = C.Accent, Parent = detail })
	-- Favorite toggle (owner 2026-12-12): favorites list right after the worn pets and carry a heart
	local favBtn = Kit.button({
		Size = UDim2.fromOffset(26, 22), Position = UDim2.new(1, -34, 0, 8),
		Text = if pet.Favorite then "❤️" else "🤍", TextSize = 13,
		BackgroundColor3 = if pet.Favorite then C.Accent else C.PanelLight, TextColor3 = if pet.Favorite then Color3.fromRGB(30, 24, 10) else C.Text, Parent = detail,
	}, function()
		call("FavoritePet", pet.Id, not pet.Favorite)
	end)
	Kit.Hover(favBtn, function()
		return if pet.Favorite then "Favorite (click to remove). Favorites get a heart and are listed right after the pets you are wearing." else "Mark as a favorite: it gets a heart and is listed right after the pets you are wearing."
	end)
	-- the slots are a note, not a button: Equip fills the first free slot by itself
	local slotNote = Kit.label({
		Size = UDim2.fromOffset(84, 16), Position = UDim2.new(1, -92, 0, 50), TextSize = 10, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center,
		Text = if state.Player.HasSecondPetSlot == true then "2 pet slots" else "🔒 2nd slot", Parent = detail,
	})
	Kit.Hover(slotNote, function()
		if state.Player.SecondPetFights then
			return "Beastmaster: two pet slots. Both pets fight, and both count for your stats."
		end
		return if state.Player.HasSecondPetSlot == true then "Two pet slots: Equip fills the free one. With both full, it replaces slot 2. Only your first pet fights (a Beastmaster's second pet fights too)." else "VIP: a second pet slot. Its stat bonuses count too (only your first pet fights). Beastmasters get the slot free."
	end)
	Kit.label({ Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(10, 70), Text = ("IP %s"):format(NumberFormat.Short(Power.Pet(pet.Id, pet.Level, pet.Rank))), TextSize = 14, Font = Enum.Font.GothamBold, Parent = detail })
	-- the description and pet skill scroll in the space between the IP line and the buttons, so nothing hides behind them
	local info = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -14, 1, -148), Position = UDim2.fromOffset(10, 90), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = detail })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = info })
	Kit.label({ Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Text = pet.Text or "", TextSize = 11, TextColor3 = C.Dim, TextYAlignment = Enum.TextYAlignment.Top, Parent = info })
	if pet.Skill then
		Kit.label({ Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, RichText = true, TextSize = 11, TextYAlignment = Enum.TextYAlignment.Top, Text = ("<b>%s</b> (Lv %d)%s\n%s"):format(pet.Skill.Name, pet.Rank or 1, if PetsLib.Role(pet.Id) then "  ·  " .. PetsLib.Role(pet.Id) .. " pet" else "", pet.Skill.Text), Parent = info })
	end
	local maxed = (pet.Rank or 1) >= (pet.MaxRank or 1)
	Kit.label({ Size = UDim2.new(1, -20, 0, 16), Position = UDim2.new(0, 10, 1, -56), TextSize = 11, TextColor3 = C.Dim, Text = if maxed then "Max rank - spare copies become shards" else ("Copies %d / %d for the next rank"):format(pet.Copies or 0, pet.RankCost or 1), Parent = detail })
	local canRank = not maxed and (pet.Copies or 0) >= (pet.RankCost or 1)
	-- Rank up and Equip share one row at the bottom
	local rankBtn = Kit.button({ Size = UDim2.new(0.5, -14, 0, 28), Position = UDim2.new(0, 10, 1, -36), Text = if maxed then "Max rank" elseif canRank then "Rank up!" else "Rank up", TextSize = 13, BackgroundColor3 = if canRank then C.Accent else C.PanelLight, TextColor3 = if canRank then Color3.fromRGB(30, 24, 10) else C.Dim, Parent = detail }, function()
		if canRank then
			call("RankUpPet", pet.Id)
		end
	end)
	rankBtn.Active = canRank
	local worn = pet.Slot ~= nil
	local equipBtn = Kit.button({ Size = UDim2.new(0.5, -14, 0, 28), Position = UDim2.new(0.5, 4, 1, -36), Text = if worn then "Unequip" else "Equip", TextSize = 13, BackgroundColor3 = if worn then C.PanelLight else C.Accent, TextColor3 = if worn then C.Text else Color3.fromRGB(30, 24, 10), Parent = detail }, function()
		call(if worn then "UnequipPet" else "EquipPet", pet.Id)
	end)
	Kit.Hover(equipBtn, function()
		if worn then
			return "Take this pet off. You can wear no pet at all."
		end
		return if state.Player.HasSecondPetSlot == true then "Wear this pet in the free slot. With both slots full it replaces slot 2." else "Wear this pet (it replaces the one you wear now)."
	end)
end

-- Wishing Tree --------------------------------------------------------------
local WISH_THEMES = {
	Pet = {
		Title = "🥚  PET EGGS", Sub = "Hatch an egg  -  find a loyal friend  🐾", C1 = Color3.fromRGB(26, 92, 78), C2 = Color3.fromRGB(122, 196, 98),
		Card = Color3.fromRGB(24, 44, 40), Panel = Color3.fromRGB(18, 34, 32), Stroke = Color3.fromRGB(110, 214, 150), Mark = "🌳",
	},
	Skill = {
		Title = "📜  THE ARCANE ARCHIVE", Sub = "Skill wishes  -  learn a new technique  ✨", C1 = Color3.fromRGB(58, 38, 140), C2 = Color3.fromRGB(70, 140, 230),
		Card = Color3.fromRGB(34, 30, 64), Panel = Color3.fromRGB(24, 22, 48), Stroke = Color3.fromRGB(166, 146, 255), Mark = "📜",
	},
}
local WISH_RARITIES = { "Legendary", "Epic", "Rare", "Common" }

-- what a wish tier can give, grouped by the rarity of the pull: { { Rarity, Ids = {...} } }
local function wishPool(kind, tier, state)
	local groups = {}
	if kind == "Pet" then
		local PetCfg = require(Shared.Config.Pets)
		for _, rarity in ipairs(WISH_RARITIES) do
			if tier.Odds[rarity] then
				local ids = {}
				if rarity == "Legendary" and tier.Featured then
					ids = table.clone(tier.Featured) -- a banner's Legendary pulls are only its featured pair
				else
					for _, id in ipairs(PetCfg.Order) do
						local def = PetCfg.Defs[id]
						if def and def.Wish and def.Rarity == rarity then
							table.insert(ids, id)
						end
					end
				end
				table.insert(groups, { Rarity = rarity, Ids = ids })
			end
		end
	else
		local SkillsMod = require(Shared.Skills)
		local ids = {}
		for _, id in ipairs(SkillsMod.Pool(state.Player.ClassId, state.Player.SubclassId)) do
			if Abilities[id] then
				table.insert(ids, id)
			end
		end
		table.insert(groups, { Rarity = "Common", Ids = ids, NoRarity = true }) -- one list: skills have no rarity
	end
	return groups
end

local function wishPoolOverlay(container, kind, tier, state, theme, onClose)
	local overlay = Kit.frame({ Name = "WishPool", Size = UDim2.fromScale(1, 1), BackgroundColor3 = theme.Panel, ZIndex = 20, Parent = container })
	Kit.new("UIStroke", { Color = theme.Stroke, Thickness = 2, Parent = overlay })
	Kit.label({ Size = UDim2.new(1, -90, 0, 24), Position = UDim2.fromOffset(10, 4), Text = (if kind == "Pet" then "Inside the %s egg:" else "%s can give:"):format(tier.Name), TextSize = 16, Font = Enum.Font.GothamBold, TextColor3 = theme.Stroke, ZIndex = 21, Parent = overlay })
	Kit.button({ Size = UDim2.fromOffset(70, 26), Position = UDim2.new(1, -78, 0, 4), Text = if kind == "Pet" then "Hatch ▶" else "Back", TextSize = 13, ZIndex = 21, Parent = overlay }, onClose)
	local scroll = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -16, 1, -36), Position = UDim2.fromOffset(8, 32), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, ZIndex = 21, Parent = overlay })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 6), Parent = scroll })
	if kind == "Skill" then
		Kit.label({ Size = UDim2.new(1, -8, 0, 28), Text = "Every skill below has the same chance on each wish. Spare copies of a skill you own give it STARS (Hero > Skills); Skill Shards buy a copy of the one you want.", TextSize = 11, TextColor3 = C.Dim, ZIndex = 22, Parent = scroll })
	end
	for _, group in ipairs(wishPool(kind, tier, state)) do
		if not group.NoRarity then
			Kit.label({ Size = UDim2.new(1, -8, 0, 18), Text = ("%s  -  %s%%"):format(group.Rarity, tostring(tier.Odds[group.Rarity])), TextSize = 13, Font = Enum.Font.GothamBold, TextColor3 = Kit.rarityColor(group.Rarity), ZIndex = 22, Parent = scroll })
		end
		local grid = Kit.frame({ Size = UDim2.new(1, -8, 0, 0), BackgroundTransparency = 1, NoCorner = true, AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 22, Parent = scroll })
		Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(44, 44), CellPadding = UDim2.fromOffset(5, 5), Parent = grid })
		if #group.Ids == 0 then
			Kit.label({ Size = UDim2.new(1, 0, 0, 18), Text = "Nothing here yet.", TextSize = 11, TextColor3 = C.Dim, ZIndex = 22, Parent = grid })
		end
		for _, id in ipairs(group.Ids) do
			local cell = Kit.frame({ BackgroundTransparency = 1, NoCorner = true, ZIndex = 22, Parent = grid })
			if kind == "Pet" then
				local def = require(Shared.Config.Pets).Defs[id]
				local tile = Icons.Pet(cell, id, { Size = UDim2.fromOffset(44, 44), Position = UDim2.new() })
				Kit.Hover(tile, function() return ("<b>%s</b>\n%s: %s"):format(def.DisplayName, (def.Skill and def.Skill.Name) or "Skill", (def.Skill and def.Skill.Text) or "") end)
			else
				local def = Abilities[id]
				local tile = Icons.Skill(cell, def, { Size = UDim2.fromOffset(44, 44), Position = UDim2.new() })
				Kit.Hover(tile, function() return Tips.Skill(def, 1) end)
			end
		end
	end
end

local ODDS_SHORT = { Common = "C", Rare = "R", Epic = "E", Legendary = "L" }

-- a featured Legendary on a pet banner: its 3D model in a little window, name under it, skill on hover (owner 2026-12-01)
local function bannerPet(parent, petId, position, size, onOpen)
	local PetCfg = require(Shared.Config.Pets)
	local def = PetCfg.Defs[petId]
	local frame = Kit.button({ Size = size, Position = position, Text = "", BackgroundColor3 = Color3.fromRGB(14, 16, 26), Parent = parent }, function()
		if onOpen then
			onOpen(petId)
		end
	end)
	Kit.new("UIStroke", { Color = Kit.rarityColor("Legendary"), Thickness = 1, Transparency = 0.3, Parent = frame })
	local ok, vp, setYaw = pcall(function()
		return require(script.Parent.Parent.Battle.Models).PetViewport(frame, petId, UDim2.new(1, 0, 1, -16), UDim2.new())
	end)
	if ok and setYaw then
		-- a slow turn, so the banner shows the whole pet (owner 2026-12-01)
		task.spawn(function()
			local start = os.clock()
			while vp.Parent do
				setYaw((os.clock() - start) * 0.6)
				task.wait(1 / 30)
			end
		end)
	end
	Kit.label({ Size = UDim2.new(1, -4, 0, 16), Position = UDim2.new(0, 2, 1, -16), Text = (def and def.DisplayName or petId) .. "  ⓘ", TextSize = 11, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Kit.rarityColor("Legendary"), Parent = frame })
	Kit.Hover(frame, function()
		return ("<b>%s</b>  (Legendary)\n%s: %s\nClick for everything about it."):format(def and def.DisplayName or petId, (def and def.Skill and def.Skill.Name) or "Skill", (def and def.Skill and def.Skill.Text) or "")
	end)
	return frame
end

-- what a pet skill does, in numbers: "640% damage to your target (+40% per rank), far harder below 35% health; Exposed 6 s"
local TARGET_TEXT = { Primary = "your target", AllEnemies = "every enemy", AllAllies = "the whole party", LowestAlly = "the most hurt ally", Self = "you" }
local function petSkillLines(petId)
	local ability = Abilities["Pet_" .. petId]
	if not ability then
		return {}
	end
	local lines = { ("Every %ds (%ds when fully ranked)"):format(ability.Cooldown or 0, math.max(ability.MinCooldown or 0, (ability.Cooldown or 0) + (ability.CooldownPerLevel or 0) * 5)) }
	for _, e in ipairs(ability.Effects or {}) do
		local who = TARGET_TEXT[e.Target] or tostring(e.Target)
		local per = e.PerLevel or {}
		if e.Type == "Damage" then
			local text = ("%d%% damage to %s (+%d%% per rank)"):format(math.floor((e.Multiplier or 0) * 100 + 0.5), who, math.floor((per.Multiplier or 0) * 100 + 0.5))
			if e.Execute then
				text ..= (", %d%% harder below %d%% health"):format(math.floor((e.Execute.Mult - 1) * 100 + 0.5), math.floor(e.Execute.Below * 100 + 0.5))
			end
			table.insert(lines, text)
		elseif e.Type == "Heal" then
			table.insert(lines, ("Heals %s for %d%% of attack + %d%% of max health"):format(who, math.floor((e.Multiplier or 0) * 100 + 0.5), math.floor((e.PercentMaxHealth or 0) * 100 + 0.5)))
		elseif e.Type == "Shield" then
			table.insert(lines, ("Shields %s for %d%% of attack + %d%% of max health, %ds"):format(who, math.floor((e.Multiplier or 0) * 100 + 0.5), math.floor((e.PercentMaxHealth or 0) * 100 + 0.5), e.Duration or 0))
		elseif e.Type == "ApplyStatus" then
			local status = require(Shared.Config.Statuses)[e.Status]
			table.insert(lines, ("%s on %s for %.1fs%s"):format((status and status.DisplayName) or e.Status, who, e.Duration or 0, if status and status.Description then " (" .. status.Description .. ")" else ""))
		end
	end
	return lines
end

-- the pet detail card on a banner: drag the model to turn it; everything the pet does
local function petDetailOverlay(container, petId, onClose)
	local PetCfg = require(Shared.Config.Pets)
	local def = PetCfg.Defs[petId]
	local overlay = Kit.frame({ Name = "PetDetail", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(16, 18, 30), ZIndex = 20, Parent = container })
	Kit.new("UIStroke", { Color = Kit.rarityColor("Legendary"), Thickness = 2, Parent = overlay })
	Kit.button({ Size = UDim2.fromOffset(70, 26), Position = UDim2.new(1, -78, 0, 6), Text = "Back", TextSize = 13, ZIndex = 22, Parent = overlay }, onClose)
	local view = Kit.frame({ Size = UDim2.new(0.42, -8, 1, -16), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = Color3.fromRGB(10, 12, 20), ZIndex = 21, Parent = overlay })
	local ok, vp, setYaw = pcall(function()
		return require(script.Parent.Parent.Battle.Models).PetViewport(view, petId, UDim2.new(1, 0, 1, -20), UDim2.new())
	end)
	Kit.label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 1, -20), Text = "Drag to turn it", TextSize = 11, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22, Parent = view })
	if ok and setYaw then
		vp.ZIndex = 21
		local yaw, dragging, lastX, idleSince = 0, false, 0, os.clock()
		vp.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging, lastX = true, input.Position.X
			end
		end)
		vp.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging, idleSince = false, os.clock()
			end
		end)
		vp.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				yaw += (input.Position.X - lastX) * 0.015
				lastX = input.Position.X
				setYaw(yaw)
			end
		end)
		task.spawn(function()
			local last = os.clock()
			while vp.Parent do
				local now = os.clock()
				if not dragging and now - idleSince > 1.5 then -- turns by itself when you let go
					yaw += (now - last) * 0.5
					setYaw(yaw)
				end
				last = now
				task.wait(1 / 30)
			end
		end)
	end
	local info = Kit.new("ScrollingFrame", { Size = UDim2.new(0.58, -12, 1, -44), Position = UDim2.new(0.42, 4, 0, 36), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, ZIndex = 21, Parent = overlay })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = info })
	local order = 0
	local function line(text, size, color, bold)
		order += 1
		Kit.label({ Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, RichText = true, TextWrapped = true, Text = text, TextSize = size or 12, TextColor3 = color or C.Text, Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham, ZIndex = 22, Parent = info })
	end
	Kit.label({ Size = UDim2.new(0.58, -90, 0, 26), Position = UDim2.new(0.42, 4, 0, 6), Text = (def and def.DisplayName or petId), TextSize = 20, Font = Enum.Font.GothamBlack, TextColor3 = Kit.rarityColor("Legendary"), ZIndex = 22, Parent = overlay })
	line(("LEGENDARY %s PET  ·  only from its banner"):format(string.upper(PetsLib.Role(petId) or "")), 11, Kit.rarityColor("Legendary"), true)
	line("<b>Stats</b> (they add to your hero)", 13)
	line("Level 1, rank 1:  " .. PetsLib.Describe(petId, 1, 1), 11, C.Dim)
	line(("Level %d, rank %d:  %s"):format(PetCfg.MaxLevel, PetCfg.MaxRank, PetsLib.Describe(petId, PetCfg.MaxLevel, PetCfg.MaxRank)), 11, C.Good)
	line(("<b>Skill: %s</b>"):format(def and def.Skill and def.Skill.Name or "?"), 13)
	line(def and def.Skill and def.Skill.Text or "", 11, C.Dim)
	for _, text in ipairs(petSkillLines(petId)) do
		line("•  " .. text, 11)
	end
	line("<b>Pet strike</b>", 13)
	line(("It also strikes on its own every %.1fs, scaled by its rarity and rank. Duplicates rank it up (up to rank %d): +%d%% stats and +1 skill level each."):format(PetCfg.Strike.Cooldown, PetCfg.MaxRank, math.floor(PetCfg.RankBonus * 100 + 0.5)), 11, C.Dim)
	return overlay
end
function Screens.Wish(container, state, call, extra)
	Kit.clear(container)
	extra = extra or {}
	local kind = "Pet" -- (skill wishes retired 2026-12-28)
	extra.WishKind = kind
	local info = state.Player.Wishing and state.Player.Wishing[kind]
	if not info then
		return
	end
	local function redraw()
		Screens.Wish(container, extra.State or state, call, extra)
	end
	for index, name in ipairs({ "Pet" }) do -- (skill wishes retired 2026-12-28)
		Kit.button({ Size = UDim2.fromOffset(130, 28), Position = UDim2.fromOffset((index - 1) * 136, 0), Text = name .. " wishes", TextSize = 13, BackgroundColor3 = if name == kind then C.Accent else C.Panel, TextColor3 = if name == kind then Color3.fromRGB(30, 24, 10) else C.Text, Parent = container }, function()
			extra.WishKind = name
			extra.WishResults = nil
			extra.WishPool = nil
			extra.PetDetail = nil
			redraw()
		end)
	end
	local pay = extra.WishPay or "Ticket"
	Kit.label({ Size = UDim2.fromOffset(40, 28), Position = UDim2.fromOffset(272, 0), Text = "Pay:", TextSize = 12, TextColor3 = C.Dim, Parent = container })
	for index, method in ipairs({ "Ticket", "Currency" }) do
		local text = if method == "Ticket" then ("%s tickets (%d)"):format(kind, info.Tickets) else ("%s (%d)"):format(info.CurrencyName, info.Currency)
		Kit.button({ Size = UDim2.fromOffset(102, 28), Position = UDim2.fromOffset(306 + (index - 1) * 106, 0), Text = text, TextSize = 12, TextWrapped = false, BackgroundColor3 = if method == pay then C.Up else C.Panel, Parent = container }, function()
			extra.WishPay = method
			redraw()
		end)
	end

	-- more wish tickets in the Premium shop (2026-12-09), only when the shop sells them to this player (not in regions
	-- that restrict paid random items: those rows come back Hidden)
	local sells = false
	for _, row in ipairs(state.Player.PremiumShop or {}) do
		if row.OddsText and not row.Hidden then
			sells = true
		end
	end
	if sells and extra.OpenPremiumShop then
		Kit.button({ Size = UDim2.new(1, -520, 0, 28), Position = UDim2.fromOffset(520, 0), Text = "◆ Buy wishes", TextSize = 12, TextWrapped = false, BackgroundColor3 = Color3.fromRGB(255, 165, 70), TextColor3 = Color3.fromRGB(40, 24, 6), Parent = container }, function()
			extra.OpenPremiumShop()
		end)
	end

	-- the banner: it matches the side you are on (green and leafy for pets, violet and starry for skills)
	local theme = WISH_THEMES[kind]
	local banner = Kit.frame({ Name = "WishBanner", Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 34), BackgroundColor3 = Color3.new(1, 1, 1), ClipsDescendants = true, Parent = container })
	local gradient = Kit.new("UIGradient", { Color = ColorSequence.new(theme.C1, theme.C2), Parent = banner })
	Kit.new("UIStroke", { Color = theme.Stroke, Thickness = 2, Transparency = 0.2, Parent = banner })
	TweenService:Create(gradient, TweenInfo.new(3.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Offset = Vector2.new(0.35, 0) }):Play()
	Kit.label({ Size = UDim2.new(0.55, 0, 1, 0), Position = UDim2.fromOffset(14, 0), Text = theme.Title, TextSize = 19, Font = Enum.Font.GothamBlack, TextWrapped = false, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.5, Parent = banner })
	Kit.label({ Size = UDim2.new(0.45, -14, 1, 0), Position = UDim2.new(0.55, 0, 0, 0), Text = theme.Sub, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, TextColor3 = Color3.fromRGB(240, 250, 240), TextStrokeTransparency = 0.6, Parent = banner })
	for i, glyph in ipairs({ "✨", "✨", "✨" }) do
		Kit.label({ Size = UDim2.fromOffset(16, 16), Position = UDim2.new(0.5 + (i - 2) * 0.12, 0, 0, 4 + (i % 2) * 14), Text = glyph, TextSize = 12, TextColor3 = Color3.fromRGB(255, 255, 220), TextTransparency = 0.35, TextStrokeTransparency = 1, Parent = banner })
	end

	-- left: the three tiers
	local left = Kit.new("ScrollingFrame", { Size = UDim2.new(0, 336, 1, -80), Position = UDim2.fromOffset(0, 80), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = container }) -- pet banners are taller: it scrolls if the panel is short
	local function wish(tier, count)
		extra.WishResults = nil
		if extra.WishAnim and extra.WishAnim.Parent then
			extra.WishAnim:Destroy()
		end
		local ok, data = call("Wish", kind, tier.Id, pay, count)
		if ok then
			-- the results are stored first, so any redraw shows them; the animation plays over the panel and lifts to reveal them
			extra.WishResults = { Kind = kind, Rows = data.Results }
			redraw()
			local panel = container.Parent
			if panel and not extra.WishAnimOff then
				extra.WishAnim = require(script.Parent.WishAnim).Play(panel, kind, data.Results, function()
					extra.WishAnim = nil
				end)
			end
		end
	end
	local cardY = 0
	for _, tier in ipairs(info.Tiers) do
		if extra.WishEgg and tier.Id ~= extra.WishEgg then
			continue -- opened at one egg: only that egg (the tree shows them all)
		end
		local featured = tier.Featured and #tier.Featured > 0
		local card = Kit.frame({ Size = UDim2.new(1, -6, 0, if featured then 128 else 62), Position = UDim2.fromOffset(0, cardY), BackgroundColor3 = theme.Card, Parent = left })
		cardY += (if featured then 128 else 62) + 6
		if featured then -- the two Legendary pets this banner can give, side by side under the header
			for i, petId in ipairs(tier.Featured) do
				bannerPet(card, petId, UDim2.new((i - 1) * 0.5, 6, 0, 56), UDim2.new(0.5, -9, 0, 68), function(id)
					extra.PetDetail = id
					redraw()
				end)
			end
		end
		Kit.new("UIStroke", { Color = theme.Stroke, Thickness = 1, Transparency = 0.55, Parent = card })
		local odds = {}
		for _, r in ipairs(if kind == "Skill" then {} else { "Common", "Rare", "Epic", "Legendary" }) do
			if tier.Odds[r] then
				table.insert(odds, Kit.tint(("%s %d%%"):format(ODDS_SHORT[r], tier.Odds[r]), Kit.rarityColor(r)))
			end
		end
		if kind == "Skill" then
			table.insert(odds, "Any skill of your class, equal chance")
		end
		local cost = if pay == "Ticket" then ("%d ticket"):format(tier.Tickets) else ("%s %s"):format(Short(tier.Cost), info.CurrencyName)
		Kit.button({ Name = "PoolButton", Size = UDim2.fromOffset(56, 20), Position = UDim2.new(1, -206, 0, 5), Text = if kind == "Pet" then "🔍 Inside" else "📖 Pool", TextSize = 11, BackgroundColor3 = theme.C1, Parent = card }, function()
			extra.WishPool = tier.Id
			redraw()
		end)
		Kit.label({ Size = UDim2.new(1, -214, 0, 20), Position = UDim2.fromOffset(8, 4), Text = tier.Name, TextSize = 14, Font = Enum.Font.GothamBold, TextColor3 = if tier.Unlocked then C.Text else C.Dim, Parent = card })
		Kit.label({ Size = UDim2.new(1, -150, 0, 34), Position = UDim2.fromOffset(8, 24), RichText = true, TextSize = 11, Text = if tier.Unlocked then (table.concat(odds, "  ") .. "\n" .. cost .. " each") else ("Reach stage %d to unlock"):format(tier.UnlockStage), TextColor3 = C.Dim, Parent = card })
		if not tier.Unlocked then
			card.BackgroundColor3 = Color3.fromRGB(22, 23, 34)
			Kit.label({ Size = UDim2.fromOffset(60, 50), Position = UDim2.new(1, -66, 0.5, -25), Text = "🔒", TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, TextColor3 = Color3.fromRGB(255, 190, 170), Parent = card })
		end
		if tier.Unlocked then
			local canOne = (pay == "Ticket" and info.Tickets >= tier.Tickets) or (pay == "Currency" and info.Currency >= tier.Cost)
			local canTen = (pay == "Ticket" and info.Tickets >= tier.Tickets * 10) or (pay == "Currency" and info.Currency >= tier.Cost * 10)
			local b1 = Kit.button({ Size = UDim2.fromOffset(64, 46), Position = UDim2.new(1, -140, 0, 6), Text = if kind == "Pet" then "Hatch\nx1" else "Wish\nx1", TextSize = 12, BackgroundColor3 = if canOne then C.Up else C.Panel, Parent = card }, function()
				wish(tier, 1)
			end)
			local b10 = Kit.button({ Size = UDim2.fromOffset(64, 46), Position = UDim2.new(1, -70, 0, 6), Text = if kind == "Pet" then "Hatch\nx10" else "Wish\nx10", TextSize = 12, BackgroundColor3 = if canTen then C.Accent else C.Panel, TextColor3 = if canTen then Color3.fromRGB(30, 24, 10) else C.Text, Parent = card }, function()
				wish(tier, 10)
			end)
			b1.Active, b10.Active = canOne, canTen
		end
	end
	if extra.PetDetail and kind == "Pet" then
		petDetailOverlay(container, extra.PetDetail, function()
			extra.PetDetail = nil
			redraw()
		end)
	end
	if extra.WishPool then
		for _, tier in ipairs(info.Tiers) do
			if tier.Id == extra.WishPool then
				wishPoolOverlay(container, kind, tier, extra.State or state, theme, function()
					extra.WishPool = nil
					redraw()
				end)
			end
		end
	end
	local pityText = if kind == "Skill" then "Every skill of your class and path has the same chance."
		else ("Guaranteed: Rare+ within %d wishes, Epic+ within %d%s (shared by both banners)"):format(info.LeftRare, info.LeftEpic, info.LeftLegendary and (", Legendary within " .. info.LeftLegendary) or "")
	if kind == "Skill" then
		pityText ..= ("\n%d skills not found yet - spare copies give stars"):format(info.Remaining or 0)
	end
	
	-- right: what you just got
	local right = Kit.frame({ Size = UDim2.new(1, -338, 1, -80), Position = UDim2.fromOffset(338, 80), BackgroundColor3 = theme.Panel, ClipsDescendants = true, Parent = container })
	Kit.new("UIStroke", { Color = theme.Stroke, Thickness = 1, Transparency = 0.5, Parent = right })
	Kit.label({ Size = UDim2.fromOffset(150, 150), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -6, 1, 10), Text = theme.Mark, TextSize = 110, TextTransparency = 0.88, TextStrokeTransparency = 1, TextXAlignment = Enum.TextXAlignment.Center, Parent = right })
	Kit.label({ Size = UDim2.new(1, -12, 0, 30), Position = UDim2.new(0, 6, 1, -32), Text = pityText, TextSize = 10, TextColor3 = C.Dim, TextYAlignment = Enum.TextYAlignment.Bottom, Parent = right })
	local res = extra.WishResults
	if not res or res.Kind ~= kind then
		Kit.label({ Size = UDim2.new(1, -16, 0, 80), Position = UDim2.fromOffset(8, 8), Text = if kind == "Pet" then "Hatch an egg for a companion. A duplicate is saved as a copy - spend copies on the Pets page to rank a pet up." else "Wish for skills. Every skill of your class has the same chance. A spare copy of a skill you own is saved; press Level up on the Skills page to spend copies.", TextColor3 = C.Dim, TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top, Parent = right })
		return
	end
	local grid = Kit.frame({ Size = UDim2.new(1, -12, 1, -46), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, NoCorner = true, Parent = right })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(48, 68), CellPadding = UDim2.fromOffset(3, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	for index, rowData in ipairs(res.Rows) do
		local cell = Kit.frame({ BackgroundTransparency = 1, NoCorner = true, LayoutOrder = index, Parent = grid })
		local tile
		if kind == "Pet" then
			tile = Icons.Pet(cell, rowData.Id, { Size = UDim2.fromOffset(48, 48), Position = UDim2.fromOffset(0, 0) })
		else
			local def = Abilities[rowData.Id]
			tile = Icons.Skill(cell, def, { Size = UDim2.fromOffset(48, 48), Position = UDim2.fromOffset(0, 0) })
			Kit.Hover(tile, function() return Tips.Skill(def, 1) end)
		end
		local shown = if kind == "Pet" then (require(Shared.Config.Pets).Defs[rowData.Id] or {}).DisplayName else (Abilities[rowData.Id] or {}).DisplayName
		Kit.label({ Size = UDim2.new(1, 4, 0, 10), Position = UDim2.fromOffset(-2, 46), Text = shown or "", TextSize = 9, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 3, Parent = cell })
		tile.BackgroundTransparency = 1
		TweenService:Create(tile, TweenInfo.new(0.25 + index * 0.06), { BackgroundTransparency = 0 }):Play()
		Kit.label({ Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 55), Text = if rowData.New then "NEW!" elseif rowData.Copies then "+1 copy" elseif rowData.Shard then "+1 shard" else ("+%s xp"):format(Short(rowData.DupXP or 0)), TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextColor3 = if rowData.New then (if kind == "Pet" then Kit.rarityColor(rowData.Rarity) else C.Good) else C.Dim, Font = Enum.Font.GothamBold, Parent = cell })
	end
end

-- Ultimate -----------------------------------------------------------------
local function ultimateRows(scroll, state, call)
	local info = state.Party and state.Party.Ultimate
	if not info then
		Kit.label({ Size = UDim2.new(1, 0, 0, 40), Text = "Join a party to unlock a party ultimate.", TextColor3 = C.Dim, Parent = scroll })
		return
	end
	for _, id in ipairs(info.Options) do
		local def = UltCfg.Defs[id]
		local unlocked = info.Frontier >= def.UnlockStage
		local r = row(scroll, 64)
		Icons.Ultimate(r, def, { Size = UDim2.fromOffset(44, 44), Position = UDim2.fromOffset(8, 10), Locked = not unlocked })
		Kit.Hover(r, function() return Tips.Ultimate(def, 1) end)
		Kit.label({ Size = UDim2.new(1, -170, 1, 0), Position = UDim2.fromOffset(60, 0), Text = ("%s%s\n%s"):format(def.DisplayName, info.Chosen == id and "  (equipped)" or "", unlocked and def.Description or ("Unlocks at stage " .. def.UnlockStage)), TextColor3 = Kit.rarityColor(def.Rarity), Parent = r })
		if unlocked and info.Chosen ~= id then
			Kit.button({ Size = UDim2.fromOffset(92, 44), Position = UDim2.new(1, -100, 0.5, -22), Text = "Equip", Parent = r }, function()
				call("SetUltimate", id)
			end)
		end
	end
end

function Screens.Ultimate(container, state, call)
	ultimateRows(list(container), state, call)
end

-- Party --------------------------------------------------------------------
-- Card layout: member cards down the left (you + up to 3 teammates), a detail pane on the right with
-- the picked teammate's skills (reorder, swap from the skills they own) or the party ultimate.
local CLASS_GLYPH = { Warrior = "🛡️", Cleric = "✨", Mage = "🔮", Ranger = "🏹", Rogue = "🗡️", Summoner = "👻" }
local ROLE_COLOR = { Tank = Color3.fromRGB(110, 170, 255), Healer = Color3.fromRGB(130, 235, 150), Damage = Color3.fromRGB(255, 130, 110) }
local DARK_TEXT = Color3.fromRGB(30, 24, 10)

local function memberCard(parent, order, info, selected, onClick)
	local classDef = ClassCfg[info.ClassId]
	local role = classDef and classDef.Role or "Damage"
	local card = Kit.button({ Size = UDim2.new(1, -6, 0, 52), LayoutOrder = order, Text = "", BackgroundColor3 = if selected then C.Panel else C.PanelLight, Parent = parent }, onClick)
	Kit.new("UIStroke", { Color = if selected then C.Accent else ROLE_COLOR[role], Thickness = if selected then 3 else 1.2, Transparency = if selected then 0 else 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
	local badge = Kit.frame({ Size = UDim2.fromOffset(38, 38), Position = UDim2.fromOffset(7, 7), BackgroundColor3 = ROLE_COLOR[role], Parent = card })
	Kit.label({ Size = UDim2.fromScale(1, 1), Text = CLASS_GLYPH[info.ClassId] or "?", TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, Parent = badge })
	Kit.label({ Size = UDim2.new(1, -58, 0, 18), Position = UDim2.fromOffset(52, 6), Text = info.Name, TextSize = 13, Font = Enum.Font.GothamBold, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = card })
	local tagColor = if info.Tag == "online" or info.Tag == "you" then C.Good elseif info.Tag == "companion" then ROLE_COLOR.Tank else C.Dim
	Kit.label({ Size = UDim2.new(1, -58, 0, 16), Position = UDim2.fromOffset(52, 27), RichText = true, Text = ("%s Lv %d  %s"):format(classDef and classDef.DisplayName or info.ClassId, info.Level or 1, Kit.tint(info.Tag, tagColor)), TextSize = 11, TextColor3 = C.Dim, Parent = card })
	return card
end

local function partyLobby(container, call)
	local card = Kit.frame({ Size = UDim2.new(1, -8, 0, 170), BackgroundColor3 = C.PanelLight, Parent = container })
	Kit.label({ Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 6), Text = "Play in a party of up to 4: make a code and share it, or enter a friend's. Empty seats are filled by companions.", TextSize = 13, Parent = card })
	Kit.button({ Size = UDim2.fromOffset(160, 44), Position = UDim2.fromOffset(10, 54), Text = "Create code", BackgroundColor3 = C.Accent, TextColor3 = DARK_TEXT, Parent = card }, function()
		call("CreateCode")
	end)
	local box = Kit.new("TextBox", { Size = UDim2.fromOffset(160, 44), Position = UDim2.fromOffset(10, 108), PlaceholderText = "Enter code", Text = "", BackgroundColor3 = C.Panel, TextColor3 = C.Text, Font = Enum.Font.GothamBold, TextSize = 16, ClearTextOnFocus = false, Parent = card })
	Kit.corner(8).Parent = box
	Kit.button({ Size = UDim2.fromOffset(90, 44), Position = UDim2.fromOffset(178, 108), Text = "Join", Parent = card }, function()
		call("JoinByCode", box.Text)
	end)
end

local function ghostSkills(pane, call, extra, mate, redraw)
	local ghost = table.clone(mate.GhostLoadout or {})
	local levels = mate.SlotLevels or {}
	local slot = math.clamp(extra.PartySlot or 1, 1, math.max(1, #ghost))
	Kit.label({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 4), Text = "Their skills in cast order. Pick one, then move it or swap in another skill they own.", TextSize = 11, TextColor3 = C.Dim, Parent = pane })
	local bar = Kit.frame({ Size = UDim2.new(1, -16, 0, 56), Position = UDim2.fromOffset(8, 22), BackgroundTransparency = 1, NoCorner = true, Parent = pane })
	Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), Parent = bar })
	for index, id in ipairs(ghost) do
		local def = Abilities[id]
		if def then
			local t = Icons.Skill(bar, def, { Size = UDim2.fromOffset(50, 50), Level = levels[index] or 1 })
			local border = t:FindFirstChildOfClass("UIStroke")
			if index == slot and border then
				border.Color, border.Thickness = C.Accent, 3
			end
			Kit.label({ Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(3, 1), Text = tostring(index), TextSize = 10, Font = Enum.Font.GothamBold, ZIndex = 5, Parent = t })
			Kit.Hover(t, function() return Tips.Skill(def, levels[index] or 1) end)
			local click = Kit.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 6, Parent = t })
			click.Activated:Connect(function()
				extra.PartySlot = index
				redraw()
			end)
		end
	end
	local def = Abilities[ghost[slot] or ""]
	if not def then
		return
	end
	-- the picked skill: name and move buttons
	Kit.label({ Size = UDim2.new(1, -200, 0, 20), Position = UDim2.fromOffset(8, 82), Text = ("%d. %s  Lv %d"):format(slot, def.DisplayName, levels[slot] or 1), TextSize = 13, Font = Enum.Font.GothamBold, TextColor3 = Icons.SkillNameColor(def), Parent = pane })
	local function move(to)
		ghost[slot], ghost[to] = ghost[to], ghost[slot]
		extra.PartySlot = to
		call("SetGhostLoadout", ghost, mate.UserId)
	end
	local left = Kit.button({ Size = UDim2.fromOffset(84, 24), Position = UDim2.new(1, -184, 0, 80), Text = "◀ Earlier", TextSize = 11, BackgroundColor3 = if slot > 1 then C.PanelLight else C.Panel, TextColor3 = if slot > 1 then C.Text else C.Dim, Parent = pane }, function()
		if slot > 1 then
			move(slot - 1)
		end
	end)
	left.Active = slot > 1
	local right = Kit.button({ Size = UDim2.fromOffset(84, 24), Position = UDim2.new(1, -94, 0, 80), Text = "Later ▶", TextSize = 11, BackgroundColor3 = if slot < #ghost then C.PanelLight else C.Panel, TextColor3 = if slot < #ghost then C.Text else C.Dim, Parent = pane }, function()
		if slot < #ghost then
			move(slot + 1)
		end
	end)
	right.Active = slot < #ghost
	-- the skills they own but have not slotted: click one to put it in the picked slot
	local spare = {}
	for ownedId in pairs(mate.Owned or {}) do
		if Abilities[ownedId] and not table.find(ghost, ownedId) then
			table.insert(spare, ownedId)
		end
	end
	table.sort(spare, function(a, b) return Abilities[a].DisplayName < Abilities[b].DisplayName end)
	Kit.label({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 108), Text = if #spare > 0 then ("Swap %s for:"):format(def.DisplayName) else "They own no other skills to swap in.", TextSize = 11, TextColor3 = C.Dim, Parent = pane })
	local grid = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -16, 1, -160), Position = UDim2.fromOffset(8, 126), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = pane })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(44, 44), CellPadding = UDim2.fromOffset(6, 6), Parent = grid })
	for _, id in ipairs(spare) do
		local sdef = Abilities[id]
		local t = Icons.Skill(grid, sdef, { Size = UDim2.fromOffset(44, 44) })
		Kit.Hover(t, function() return Tips.Skill(sdef, 1) end)
		local click = Kit.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 6, Parent = t })
		click.Activated:Connect(function()
			ghost[slot] = id
			call("SetGhostLoadout", ghost, mate.UserId)
		end)
	end
	local passiveNames = {}
	for _, id in ipairs(mate.PassiveIds or {}) do
		table.insert(passiveNames, PassiveCfg.Defs[id] and PassiveCfg.Defs[id].DisplayName or id)
	end
	local passives = if #passiveNames > 0 then table.concat(passiveNames, ", ") else "none"
	Kit.label({ Size = UDim2.new(1, -16 - (if mate.CanRevert then 150 else 0), 0, 26), Position = UDim2.new(0, 8, 1, -30), Text = "Passives: " .. passives, TextSize = 11, TextColor3 = C.Dim, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = pane })
	if mate.CanRevert then
		Kit.button({ Size = UDim2.fromOffset(140, 26), Position = UDim2.new(1, -148, 1, -30), Text = "Undo partner's edit", TextSize = 11, Parent = pane }, function()
			call("RevertMyGhost")
		end)
	end
end

local function ultimatePane(pane, state, call, extra, redraw)
	local info = state.Party and state.Party.Ultimate
	if not info then
		Kit.label({ Size = UDim2.new(1, -16, 0, 40), Position = UDim2.fromOffset(8, 4), Text = "Join a party to unlock a party ultimate.", TextColor3 = C.Dim, Parent = pane })
		return
	end
	-- (heights fit the text: the lines were cut off, owner 2026-11-28)
	Kit.label({ Size = UDim2.new(1, -16, 0, 28), Position = UDim2.fromOffset(8, 4), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Fires on its own when the shared gauge fills. The options depend on the classes in the party.", TextSize = 11, TextColor3 = C.Dim, Parent = pane })
	local sel = extra.PartyUlt
	if not sel or not table.find(info.Options, sel) then
		sel = info.Chosen or info.Options[1]
	end
	local grid = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -16, 0, 54), Position = UDim2.fromOffset(8, 34), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = pane })
	Kit.new("UIGridLayout", { CellSize = UDim2.fromOffset(44, 44), CellPadding = UDim2.fromOffset(6, 6), Parent = grid })
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingLeft = UDim.new(0, 3), Parent = grid })
	for _, id in ipairs(info.Options) do
		local def = UltCfg.Defs[id]
		local unlocked = info.Frontier >= def.UnlockStage
		local t = Icons.Ultimate(grid, def, { Size = UDim2.fromOffset(44, 44), Locked = not unlocked })
		local border = t:FindFirstChildOfClass("UIStroke")
		if border and (id == sel or id == info.Chosen) then
			border.Color, border.Thickness = if id == sel then C.Accent else C.Good, 3
		end
		Kit.Hover(t, function() return Tips.Ultimate(def, 1) end)
		local click = Kit.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 6, Parent = t })
		click.Activated:Connect(function()
			extra.PartyUlt = id
			redraw()
		end)
	end
	local def = UltCfg.Defs[sel]
	if not def then
		return
	end
	local unlocked = info.Frontier >= def.UnlockStage
	Kit.label({ Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 92), TextTruncate = Enum.TextTruncate.AtEnd, Text = def.DisplayName .. (if info.Chosen == sel then "  (equipped)" else ""), TextSize = 15, Font = Enum.Font.GothamBold, TextColor3 = Kit.rarityColor(def.Rarity), Parent = pane })
	Kit.label({ Size = UDim2.new(1, -16, 1, -160), Position = UDim2.fromOffset(8, 116), TextWrapped = true, Text = if unlocked then (def.Description or "") else ("Unlocks at stage %d."):format(def.UnlockStage), TextSize = 12, TextColor3 = C.Dim, TextYAlignment = Enum.TextYAlignment.Top, Parent = pane })
	local canEquip = unlocked and info.Chosen ~= sel
	local b = Kit.button({ Size = UDim2.new(1, -16, 0, 30), Position = UDim2.new(0, 8, 1, -38), Text = if info.Chosen == sel then "Equipped" elseif unlocked then "Equip" else "Locked", TextSize = 13, BackgroundColor3 = if canEquip then C.Accent else C.PanelLight, TextColor3 = if canEquip then DARK_TEXT else C.Dim, Parent = pane }, function()
		if canEquip then
			call("SetUltimate", sel)
		end
	end)
	b.Active = canEquip
end

-- Season mechanic Bonds: your bond level with every hero you have won fights beside (Shared/Bonds)
local BondsConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Bonds)
local function bondsPane(pane, rows)
	local scroll = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = pane })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	Kit.label({ Size = UDim2.new(1, -6, 0, 44), LayoutOrder = 0, TextWrapped = true, TextSize = 12, TextColor3 = C.Dim, TextYAlignment = Enum.TextYAlignment.Top,
		Text = ("This season: win fights together to build a bond. Each bond level gives +%s%% Attack and Health while that hero fights beside you (max level %d). Companions bond at half speed."):format(tostring(BondsConfig.PerLevel * 100), BondsConfig.MaxLevel), Parent = scroll })
	if #rows == 0 then
		Kit.label({ Size = UDim2.new(1, -6, 0, 24), LayoutOrder = 1, Text = "No bonds yet: win a fight with your party.", TextSize = 12, Parent = scroll })
		return
	end
	for index, row in ipairs(rows) do
		local r = Kit.frame({ Size = UDim2.new(1, -6, 0, 40), LayoutOrder = index, BackgroundColor3 = C.PanelLight, Parent = scroll })
		Kit.label({ Size = UDim2.new(0.5, -8, 0, 20), Position = UDim2.fromOffset(8, 2), Text = ("%s %s%s"):format(BondsConfig.Glyph, row.Name, if row.Companion then "  (companion)" else ""), TextSize = 13, Font = Enum.Font.GothamBold, TextTruncate = Enum.TextTruncate.AtEnd, Parent = r })
		Kit.label({ Size = UDim2.new(0.5, -8, 0, 20), Position = UDim2.new(0.5, 0, 0, 2), Text = ("Level %d   +%s%%"):format(row.Level, tostring(row.Level * BondsConfig.PerLevel * 100)), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = C.Accent, Parent = r })
		local bar = Kit.frame({ Size = UDim2.new(1, -16, 0, 8), Position = UDim2.fromOffset(8, 26), BackgroundColor3 = C.Panel, Parent = r })
		local fill = if row.Need then math.clamp(row.Into / row.Need, 0, 1) else 1
		Kit.frame({ Size = UDim2.fromScale(fill, 1), BackgroundColor3 = Color3.fromRGB(240, 110, 170), Parent = bar })
		Kit.Hover(r, function()
			-- bond XP, not wins: a win with a companion gives half, an away win a twentieth (seen in Studio 2026-11-28)
			return if row.Need
				then ("%d / %d bond XP to level %d\nA win together: +%s (%s while you are away)"):format(row.Into, row.Need, row.Level + 1,
					tostring(BondsConfig.XPPerWin * (if row.Companion then BondsConfig.CompanionShare else 1)),
					tostring(BondsConfig.XPPerWin * BondsConfig.OfflineShare * (if row.Companion then BondsConfig.CompanionShare else 1)))
				else "Max level"
		end)
	end
end

-- "Find & invite" (owner 2026-11-29): your code (selectable, to copy) and a box for a friend's code, invites waiting for
-- you, the party board of every server (filters: needs your role, near your stage, online now), and people to invite
-- (players here, Roblox friends, guild mates: online or offline, the invite waits for them). Companions only fill
-- seats nobody takes.
local SOCIAL_FILTERS = {
	{ Id = "Role", Label = "Needs my role" },
	{ Id = "Near", Label = "Near my stage" },
	{ Id = "Online", Label = "Online now" },
}
local function socialPane(pane, state, call, extra, redraw)
	local data = extra.Social
	local me = state.Player
	local scroll = Kit.new("ScrollingFrame", { Size = UDim2.new(1, -8, 1, -8), Position = UDim2.fromOffset(4, 4), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = pane })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 2), Parent = scroll })
	local order = 0
	local function nextOrder()
		order += 1
		return order
	end
	local function heading(text)
		Kit.label({ Size = UDim2.new(1, 0, 0, 18), LayoutOrder = nextOrder(), Text = text, TextSize = 13, Font = Enum.Font.GothamBold, TextColor3 = C.Accent, Parent = scroll })
	end
	local function note(text)
		Kit.label({ Size = UDim2.new(1, 0, 0, 16), LayoutOrder = nextOrder(), Text = text, TextSize = 11, TextColor3 = C.Dim, Parent = scroll })
	end
	local function row(height)
		return Kit.frame({ Size = UDim2.new(1, 0, 0, height or 30), LayoutOrder = nextOrder(), BackgroundTransparency = 1, NoCorner = true, Parent = scroll })
	end
	local function refresh()
		local ok, fresh = call("PartySocial")
		if ok then
			extra.Social = fresh
			extra.SocialFails = nil
		else
			-- a refused load used to retry the same frame, forever (seen 2026-12-07: "TooFast (x4)" right after leaving a
			-- party); wait a little, and stop after a few tries
			extra.SocialFails = (extra.SocialFails or 0) + 1
			extra.SocialFailAt = os.clock()
			task.wait(0.6)
		end
		redraw()
	end
	if not data then
		local gaveUp = (extra.SocialFails or 0) >= 4 and os.clock() - (extra.SocialFailAt or 0) < 15
		Kit.label({ Size = UDim2.new(1, 0, 0, 20), LayoutOrder = nextOrder(), Text = if gaveUp then "Could not load the list. Try again in a few seconds." else "Loading...", TextColor3 = C.Dim, Parent = scroll })
		if not gaveUp then
			task.defer(refresh)
		end
		return
	end
	local inParty = (data.Size or 1) > 1
	local myRole = (ClassCfg[me.ClassId] and ClassCfg[me.ClassId].Role) or "Damage"
	local myStage = me.Frontier or (state.Party and state.Party.Frontier) or 1
	local function ago(at)
		local secs = math.max(0, (data.Now or os.time()) - (at or 0))
		if secs < (data.OnlineSeconds or 150) then
			return "online", C.Good
		elseif secs < 3600 then
			return ("seen %dm ago"):format(secs // 60), C.Dim
		elseif secs < 86400 then
			return ("seen %dh ago"):format(secs // 3600), C.Dim
		end
		return ("seen %dd ago"):format(secs // 86400), C.Dim
	end

	-- your code, and a friend's code
	heading("Party code")
	local codeRow = row(30)
	if data.Open then
		Kit.button({ Size = UDim2.fromOffset(100, 28), Text = if extra.Code then "New code" else "Show code", TextSize = 12, BackgroundColor3 = C.Accent, TextColor3 = DARK_TEXT, Parent = codeRow }, function()
			local ok, code = call("CreateCode")
			if ok then
				extra.Code = code
			end
			redraw()
		end)
		if extra.Code then
			-- Roblox games cannot write to the clipboard: the code sits in a box you can select and copy (Ctrl+C)
			local box = Kit.new("TextBox", { Size = UDim2.fromOffset(100, 28), Position = UDim2.fromOffset(106, 0), Text = extra.Code, TextEditable = false, ClearTextOnFocus = false, BackgroundColor3 = C.PanelLight, TextColor3 = C.Text, Font = Enum.Font.GothamBold, TextSize = 16, Parent = codeRow })
			Kit.corner(6).Parent = box
		end
	else
		Kit.label({ Size = UDim2.fromOffset(206, 28), Text = "Your party is full (4 of 4).", TextSize = 12, TextColor3 = C.Dim, Parent = codeRow })
	end
	local joinBox = Kit.new("TextBox", { Size = UDim2.fromOffset(110, 28), Position = UDim2.new(1, -176, 0, 0), PlaceholderText = "Friend's code", Text = extra.JoinText or "", BackgroundColor3 = C.PanelLight, TextColor3 = C.Text, Font = Enum.Font.GothamBold, TextSize = 14, ClearTextOnFocus = false, Parent = codeRow })
	Kit.corner(6).Parent = joinBox
	joinBox:GetPropertyChangedSignal("Text"):Connect(function()
		extra.JoinText = joinBox.Text
	end)
	Kit.button({ Size = UDim2.fromOffset(60, 28), Position = UDim2.new(1, -62, 0, 0), Text = "Join", TextSize = 12, BackgroundColor3 = C.Accent, TextColor3 = DARK_TEXT, Parent = codeRow }, function()
		if call("JoinByCode", joinBox.Text) then
			extra.Social, extra.JoinText = nil, nil
		end
	end)
	note(if inParty then "Codes work on any server. To join another party, leave yours first." else "Codes work on any server. Select your code and press Ctrl+C to copy it.")

	-- invites waiting for you
	if #(data.Invites or {}) > 0 then
		heading(("Invites for you (%d)"):format(#data.Invites))
		for _, invite in ipairs(data.Invites) do
			local r = row(30)
			local def = ClassCfg[invite.ClassId or ""]
			local what = if invite.Approved then Kit.tint("accepted your request (leave your party to join)", C.Good) else Kit.tint(("%s Lv %d, %s"):format(def and def.DisplayName or "?", invite.Level or 1, (ago(invite.At))), C.Dim)
			Kit.label({ Size = UDim2.new(1, -170, 1, 0), RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Text = ("👥 %s   %s"):format(tostring(invite.FromName), what), TextSize = 12, Parent = r })
			Kit.button({ Size = UDim2.fromOffset(76, 26), Position = UDim2.new(1, -160, 0, 2), Text = "Join", TextSize = 12, BackgroundColor3 = C.Accent, TextColor3 = DARK_TEXT, Parent = r }, function()
				if call("PartyInviteAnswer", invite.From, true) then
					extra.Social = nil
				end
			end)
			Kit.button({ Size = UDim2.fromOffset(76, 26), Position = UDim2.new(1, -80, 0, 2), Text = "No thanks", TextSize = 12, Parent = r }, function()
				call("PartyInviteAnswer", invite.From, false)
				refresh()
			end)
		end
	end

	-- players asking to join your party (the host answers; owner 2026-11-30)
	local requests = data.Requests or {}
	if #requests > 0 then
		heading(("Asking to join your party (%d)"):format(#requests))
		for _, request in ipairs(requests) do
			local r = row(30)
			local def = ClassCfg[request.ClassId or ""]
			Kit.label({ Size = UDim2.new(1, -170, 1, 0), RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Text = ("🙋 %s   %s"):format(tostring(request.FromName), Kit.tint(("%s %s Lv %d"):format(CLASS_GLYPH[request.ClassId] or "", def and def.DisplayName or "?", request.Level or 1), C.Dim)), TextSize = 12, Parent = r })
			if data.IsHost then
				Kit.button({ Size = UDim2.fromOffset(76, 26), Position = UDim2.new(1, -160, 0, 2), Text = "Accept", TextSize = 12, BackgroundColor3 = C.Good, TextColor3 = DARK_TEXT, Parent = r }, function()
					call("PartyRequestAnswer", request.From, true)
					refresh()
				end)
				Kit.button({ Size = UDim2.fromOffset(76, 26), Position = UDim2.new(1, -80, 0, 2), Text = "Decline", TextSize = 12, Parent = r }, function()
					call("PartyRequestAnswer", request.From, false)
					refresh()
				end)
			else
				Kit.label({ Size = UDim2.fromOffset(156, 26), Position = UDim2.new(1, -160, 0, 2), Text = "waiting for the host", TextSize = 11, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Right, Parent = r })
			end
		end
		note(if data.IsHost then "Accepted players join as soon as they are online (and not in another party)." else "Only the party's host can accept or decline.")
	end
	local sent = data.Sent or {}
	local sentTo = {}
	if #sent > 0 then
		heading(("Your requests (%d)"):format(#sent))
		for _, item in ipairs(sent) do
			sentTo[item.PartyId] = true
			local r = row(28)
			Kit.label({ Size = UDim2.new(1, -110, 1, 0), RichText = true, Text = ("⏳ %s's party   %s"):format(tostring(item.HostName), Kit.tint("pending, waiting for the host", C.Dim)), TextSize = 12, Parent = r })
			Kit.button({ Size = UDim2.fromOffset(100, 24), Position = UDim2.new(1, -102, 0, 2), Text = "Cancel", TextSize = 12, Parent = r }, function()
				call("PartyRequestCancel", item.PartyId)
				refresh()
			end)
		end
	end

	-- the party board (every server)
	heading("Find a party")
	local listRow = row(30)
	Kit.button({ Size = UDim2.fromOffset(190, 28), Text = if data.Listed then "✓ My party is listed" else "List my party", TextSize = 12, BackgroundColor3 = if data.Listed then C.Good else C.PanelLight, TextColor3 = if data.Listed then DARK_TEXT else C.Text, Parent = listRow }, function()
		call("PartyListed", not data.Listed)
		refresh()
	end)
	Kit.label({ Size = UDim2.new(1, -198, 1, 0), Position = UDim2.fromOffset(198, 0), Text = "Listed parties show here for players on every server.", TextSize = 11, TextColor3 = C.Dim, Parent = listRow })
	extra.SocialFilters = extra.SocialFilters or {}
	local filterRow = row(28)
	Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), Parent = filterRow })
	for _, f in ipairs(SOCIAL_FILTERS) do
		local on = extra.SocialFilters[f.Id] == true
		Kit.button({ Size = UDim2.fromOffset(120, 26), Text = (if on then "✓ " else "") .. (if f.Id == "Role" then ("Needs a %s"):format(myRole) else f.Label), TextSize = 12, BackgroundColor3 = if on then C.Accent else C.PanelLight, TextColor3 = if on then DARK_TEXT else C.Text, Parent = filterRow }, function()
			extra.SocialFilters[f.Id] = not on or nil
			redraw()
		end)
	end
	local shown = {}
	for _, party in ipairs(data.Parties or {}) do
		local roles = {}
		for _, m in ipairs(party.Members or {}) do
			roles[m.Role or "Damage"] = (roles[m.Role or "Damage"] or 0) + 1
		end
		local needsMe = if myRole == "Damage" then (roles.Damage or 0) < 2 else (roles[myRole] or 0) == 0
		local near = math.abs((party.Frontier or 1) - myStage) <= math.max(10, myStage * 0.2)
		local online = (data.Now or 0) - (party.At or 0) < (data.OnlineSeconds or 150)
		if (not extra.SocialFilters.Role or needsMe) and (not extra.SocialFilters.Near or near) and (not extra.SocialFilters.Online or online) then
			table.insert(shown, { Party = party, Score = math.abs((party.Frontier or 1) - myStage) - (if needsMe then 1000 else 0) - (if online then 500 else 0) })
		end
	end
	table.sort(shown, function(a, b)
		return a.Score < b.Score -- the best fit first: needs your role, online, then nearest stage
	end)
	if #shown == 0 then
		note(if #(data.Parties or {}) == 0 then "No open parties yet. List yours so others can find you, or invite people below." else "No party fits these filters. Turn one off to see more.")
	elseif inParty then
		note("Leave your party to ask to join another one.")
	end
	for index, item in ipairs(shown) do
		if index > 25 then
			break
		end
		local party = item.Party
		local r = row(34)
		local names = {}
		for _, m in ipairs(party.Members or {}) do
			table.insert(names, ("%s %s %d"):format(CLASS_GLYPH[m.ClassId] or "", m.Name, m.Level or 1))
		end
		local status, statusColor = ago(party.At)
		Kit.label({ Size = UDim2.new(1, -110, 1, 0), RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Text = ("%s   %s"):format(table.concat(names, ", "), Kit.tint(("%d/4, stage %d, %s"):format(#(party.Members or {}), party.Frontier or 1, status), statusColor)), TextSize = 12, Parent = r })
		if sentTo[party.PartyId] then
			Kit.label({ Size = UDim2.fromOffset(100, 28), Position = UDim2.new(1, -102, 0, 3), Text = "⏳ Pending", TextSize = 12, TextColor3 = C.Dim, Parent = r })
		elseif not inParty then
			Kit.button({ Size = UDim2.fromOffset(100, 28), Position = UDim2.new(1, -102, 0, 3), Text = "Ask to join", TextSize = 12, BackgroundColor3 = C.Accent, TextColor3 = DARK_TEXT, Parent = r }, function()
				call("PartyRequestJoin", party.PartyId)
				refresh()
			end)
		end
	end

	-- people to invite: here, friends, guild (an invite waits for someone offline)
	local function inviteRows(title, people, describe)
		heading(title)
		if #people == 0 then
			note("Nobody here yet.")
			return
		end
		for index, p in ipairs(people) do
			if index > 30 then
				break
			end
			local r = row(28)
			Kit.label({ Size = UDim2.new(1, -110, 1, 0), RichText = true, Text = ("%s   %s"):format(p.Name, Kit.tint(describe(p), C.Dim)), TextSize = 12, Parent = r })
			if data.Open and not p.SameParty then
				local sent = extra.Invited and extra.Invited[p.UserId]
				Kit.button({ Size = UDim2.fromOffset(100, 24), Position = UDim2.new(1, -102, 0, 2), Text = if sent then "Invited" else "Invite", TextSize = 12, BackgroundColor3 = if sent then C.PanelLight else C.Accent, TextColor3 = if sent then C.Dim else DARK_TEXT, Parent = r }, function()
					if call("PartyInvite", p.UserId) then
						extra.Invited = extra.Invited or {}
						extra.Invited[p.UserId] = true
						redraw()
					end
				end)
			end
		end
	end
	inviteRows("On this server", data.Players or {}, function(p)
		local def = ClassCfg[p.ClassId]
		local where = if p.SameParty then "in your party" elseif (p.PartySize or 1) > 1 then ("in a party of %d"):format(p.PartySize) else "solo"
		return ("%s %s Lv %d, %s"):format(CLASS_GLYPH[p.ClassId] or "", def and def.DisplayName or p.ClassId, p.Level or 1, where)
	end)
	inviteRows("Roblox friends", data.Friends or {}, function(p)
		return if p.Here then "on this server" else "friend"
	end)
	if #(data.Guild or {}) > 0 then
		inviteRows("Guild mates", data.Guild, function(p)
			return ("Lv %d"):format(p.Level or 1)
		end)
	end
	local foot = row(30)
	Kit.button({ Size = UDim2.fromOffset(86, 26), Position = UDim2.new(1, -88, 0, 2), Text = "Refresh", TextSize = 12, Parent = foot }, refresh)
end

function Screens.Party(container, state, call, extra)
	Kit.clear(container)
	extra = extra or {}
	local party = state.Party
	if not party then
		partyLobby(container, call)
		return
	end
	local function redraw()
		Screens.Party(container, extra.State or state, call, extra)
	end
	-- top strip: stage, code, buttons
	local strip = Kit.frame({ Size = UDim2.new(1, -8, 0, 32), BackgroundColor3 = C.Panel, Parent = container })
	local codeText = if extra.Code then ("   Code: <b>%s</b>"):format(extra.Code) else ""
	Kit.label({ Size = UDim2.new(1, -260, 1, 0), Position = UDim2.fromOffset(10, 0), RichText = true, Text = ("Stage %d   Frontier %d%s"):format(party.Stage, party.Frontier, codeText), TextSize = 13, Parent = strip })
	if party.IsOpen then
		Kit.button({ Size = UDim2.fromOffset(130, 24), Position = UDim2.new(1, -226, 0, 4), Text = "Show join code", TextSize = 12, BackgroundColor3 = C.Accent, TextColor3 = DARK_TEXT, Parent = strip }, function()
			local ok, code = call("CreateCode")
			if ok then
				extra.Code = code
			end
		end)
	end
	Kit.button({ Size = UDim2.fromOffset(86, 24), Position = UDim2.new(1, -92, 0, 4), Text = "Leave", TextSize = 12, BackgroundColor3 = C.Bad, Parent = strip }, function()
		call("Leave")
	end)

	-- member cards on the left: you, then up to three teammates
	local mates = party.Teammates or (party.Partner and { party.Partner }) or {}
	local pick = math.clamp(extra.PartyMate or 1, 1, math.max(1, #mates))
	local paneTab = if #mates == 0 and extra.PartyPane ~= "Bonds" and extra.PartyPane ~= "Find" and extra.PartyPane ~= "Ultimate" then "Find" else (extra.PartyPane or "Skills")
	local cards = Kit.new("ScrollingFrame", { Size = UDim2.new(0, 220, 1, -38), Position = UDim2.fromOffset(0, 38), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = container })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = cards })
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingLeft = UDim.new(0, 3), Parent = cards })
	local me = state.Player
	memberCard(cards, 0, { Name = me.Name, ClassId = me.ClassId, Level = me.Level, Tag = "you" }, false, function() end)
	for index, mate in ipairs(mates) do
		local tag = if mate.Merc then "mercenary" elseif mate.IsCompanion then "companion" elseif mate.Online then "online" else "ghost"
		memberCard(cards, index, { Name = mate.Name, ClassId = mate.ClassId, Level = mate.Level, Tag = tag }, index == pick and paneTab == "Skills", function()
			extra.PartyMate = index
			extra.PartySlot = 1
			extra.PartyPane = "Skills"
			redraw()
		end)
	end
	if #mates == 0 then
		Kit.label({ Size = UDim2.new(1, -6, 0, 40), LayoutOrder = 10, Text = "Waiting for players to join (up to 4).", TextSize = 12, TextColor3 = C.Dim, Parent = cards })
	end
	-- mercenaries (docs/MERCENARIES.md): whose fill the free seats; the last player to press "Use my mercenaries" wins
	do
		local box = Kit.frame({ Size = UDim2.new(1, -6, 0, if (party.Seats or 1) > 1 then 86 else 54), LayoutOrder = 20, BackgroundColor3 = C.Panel, Parent = cards })
		local whose = if party.MercsMine or (party.Seats or 1) <= 1 then "your" elseif party.MercOwnerName then (party.MercOwnerName .. "'s") else "a teammate's"
		Kit.label({ Size = UDim2.new(1, -10, 0, 18), Position = UDim2.fromOffset(5, 2), Text = ("Free seats: %s mercenaries"):format(whose), TextSize = 11, TextColor3 = C.Dim, TextTruncate = Enum.TextTruncate.AtEnd, Parent = box })
		Kit.button({ Size = UDim2.new(1, -10, 0, 28), Position = UDim2.fromOffset(5, 22), Text = "⚔ My mercenaries", TextSize = 12, BackgroundColor3 = C.PanelLight, Parent = box }, function()
			if extra.OpenMercs then
				extra.OpenMercs("Roster")
			end
		end)
		if (party.Seats or 1) > 1 then
			local mine = party.MercsMine == true
			Kit.button({ Size = UDim2.new(1, -10, 0, 28), Position = UDim2.fromOffset(5, 54), Text = if mine then "Your mercenaries are in" else "Use my mercenaries", TextSize = 12, BackgroundColor3 = if mine then C.Panel else C.Accent, TextColor3 = if mine then C.Dim else DARK_TEXT, Parent = box }, function()
				if not mine then
					call("PartyUseMercs")
				end
			end)
		end
	end

	-- right pane: their skills / party ultimate
	local bondRows = state.Player.Bonds
	if paneTab == "Bonds" and not bondRows then
		paneTab = if #mates == 0 then "Ultimate" else "Skills"
	end
	for index, name in ipairs(if bondRows then { "Skills", "Ultimate", "Bonds", "Find" } else { "Skills", "Ultimate", "Find" }) do
		Kit.button({ Size = UDim2.fromOffset(112, 26), Position = UDim2.fromOffset(228 + (index - 1) * 116, 38), Text = if name == "Skills" then "Their skills" elseif name == "Bonds" then BondsConfig.Glyph .. " Bonds" elseif name == "Find" then "👥 Find & invite" else "Party ultimate", TextSize = 12, BackgroundColor3 = if name == paneTab then C.Accent else C.Panel, TextColor3 = if name == paneTab then DARK_TEXT else C.Text, Parent = container }, function()
			extra.PartyPane = name
			if name == "Find" then
				extra.Social = nil -- fetch a fresh list
			end
			redraw()
		end)
	end
	local pane = Kit.frame({ Size = UDim2.new(1, -236, 1, -72), Position = UDim2.fromOffset(228, 70), BackgroundColor3 = C.Panel, Parent = container })
	if paneTab == "Ultimate" then
		ultimatePane(pane, state, call, extra, redraw)
	elseif paneTab == "Bonds" then
		bondsPane(pane, bondRows)
	elseif paneTab == "Find" then
		socialPane(pane, state, call, extra, redraw)
	else
		ghostSkills(pane, call, extra, mates[pick], redraw)
	end
end

-- Map: the world map lives in MapScreen.luau (Main sets Screens.Map = MapScreen.Map).

Screens.Msg = msg
-- Bosses: the timed world boss (this server) and the season boss (every server) ---------------------
local function clock(seconds)
	seconds = math.max(0, math.floor(seconds))
	if seconds >= 86400 then
		return ("%dd %dh"):format(seconds // 86400, (seconds % 86400) // 3600)
	elseif seconds >= 3600 then
		return ("%dh %02dm"):format(seconds // 3600, (seconds % 3600) // 60)
	end
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

function Screens.Boss(container, state, call, extra)
	Kit.clear(container)
	extra = extra or {}
	local boss = extra.Boss
	if not boss then
		Kit.label({ Size = UDim2.fromScale(1, 1), Text = "Loading...", TextColor3 = C.Dim, Parent = container })
		return
	end
	local age = os.clock() - (extra.BossAt or os.clock())
	local tab = extra.BossTab or "World"
	local function redraw()
		Screens.Boss(container, state, call, extra)
	end
	local function refresh()
		if extra.RefreshBoss then
			extra.RefreshBoss()
		end
		redraw()
	end
	for index, name in ipairs({ "World", "Season" }) do
		local label = if name == "World" then "World boss" else "Season boss"
		Kit.button({ Size = UDim2.fromOffset(130, 28), Position = UDim2.fromOffset((index - 1) * 136, 0), Text = label, TextSize = 13, BackgroundColor3 = if name == tab then C.Accent else C.Panel, TextColor3 = if name == tab then Color3.fromRGB(30, 24, 10) else C.Text, Parent = container }, function()
			extra.BossTab = name
			extra.BossMsg = nil
			redraw()
		end)
	end

	local left = Kit.frame({ Size = UDim2.new(0, 250, 1, -34), Position = UDim2.fromOffset(0, 34), BackgroundColor3 = C.PanelLight, Parent = container })
	local right = Kit.frame({ Size = UDim2.new(1, -258, 1, -34), Position = UDim2.fromOffset(258, 34), BackgroundTransparency = 1, NoCorner = true, Parent = container })
	local scroll = Kit.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = right,
	})
	Kit.new("UIListLayout", { Padding = UDim.new(0, 4), Parent = scroll })
	local function tierRow(name, rewards, status, color)
		local r = Kit.frame({ Size = UDim2.new(1, -8, 0, 44), BackgroundColor3 = Color3.fromRGB(30, 33, 50), Parent = scroll })
		Kit.label({ Size = UDim2.new(1, -90, 0, 18), Position = UDim2.fromOffset(8, 3), Text = name, TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = color, Parent = r })
		Kit.label({ Size = UDim2.new(1, -90, 0, 20), Position = UDim2.fromOffset(8, 21), Text = table.concat(rewards, ", "), TextSize = 10, TextColor3 = C.Dim, TextWrapped = true, Parent = r })
		return r, status
	end
	-- a "Claim all" row above the milestones: how many are ready, and one button for all of them
	local function claimAllBar(ready, canClaim, onClick)
		local bar = Kit.frame({ Size = UDim2.new(1, -8, 0, 34), BackgroundColor3 = Color3.fromRGB(26, 29, 44), Parent = scroll })
		Kit.label({ Size = UDim2.new(1, -120, 1, 0), Position = UDim2.fromOffset(8, 0), Text = if ready > 0 then ("%d reward%s ready"):format(ready, if ready == 1 then "" else "s") else "Milestone rewards", TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = if ready > 0 then C.Good else C.Dim, TextWrapped = false, Parent = bar })
		local on = ready > 0 and canClaim
		local btn = Kit.button({ Size = UDim2.fromOffset(100, 26), Position = UDim2.new(1, -106, 0.5, -13), Text = "Claim all", TextSize = 12, BackgroundColor3 = if on then C.Accent else C.Panel, TextColor3 = if on then Color3.fromRGB(30, 24, 10) else C.Dim, Parent = bar }, onClick)
		btn.Active = on
	end
	local msg = extra.BossMsg
	local function note(text, y)
		Kit.label({ Size = UDim2.new(1, -16, 0, 44), Position = UDim2.new(0, 8, 1, y or -50), Text = text or "", TextSize = 11, TextColor3 = C.Accent, TextWrapped = true, Parent = left })
	end

	if tab == "World" then
		local w = boss.World
		Kit.label({ Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 6), Text = "👹 " .. w.Name, TextSize = 16, Font = Enum.Font.GothamBold, Parent = left })
		if w.Active then
			local left_s = w.EndsIn - age
			Kit.label({ Size = UDim2.new(1, -16, 0, 34), Position = UDim2.fromOffset(8, 30), Text = ("It is roaming the plaza!\nEnds in %s"):format(clock(left_s)), TextSize = 12, TextColor3 = C.Good, TextWrapped = true, Parent = left })
			Kit.label({ Size = UDim2.new(1, -16, 0, 34), Position = UDim2.fromOffset(8, 68), Text = ("Your best fight: %s damage\nChallenges: %d"):format(Short(w.Damage), w.Challenges), TextSize = 12, Parent = left })
			local wait = math.max(0, w.CooldownLeft - age)
			local can = wait <= 0
			local text = if wait > 0 then ("Ready in %ds"):format(math.ceil(wait)) else "Battle!"
			local b = Kit.button({ Size = UDim2.new(1, -16, 0, 40), Position = UDim2.fromOffset(8, 110), Text = text, TextSize = 15, BackgroundColor3 = if can then C.Accent else C.Panel, TextColor3 = if can then Color3.fromRGB(30, 24, 10) else C.Text, Parent = left }, function()
				local ok, data = call("BossChallenge", "World")
				extra.BossMsg = if ok then nil else ("Could not challenge: " .. tostring(data))
				refresh()
			end)
			b.Active = can
			Kit.label({ Size = UDim2.new(1, -16, 0, 40), Position = UDim2.fromOffset(8, 156), Text = if msg then "" else "A very hard fight in your arena: your party battles it until it falls. Only your best fight counts. Claim milestones any time; what is left is paid when the timer ends.", TextSize = 10, TextColor3 = C.Dim, TextWrapped = true, Parent = left })
		else
			Kit.label({ Size = UDim2.new(1, -16, 0, 60), Position = UDim2.fromOffset(8, 34), Text = ("Not here right now.\nNext one in about %s"):format(clock(w.NextIn - age)), TextSize = 13, TextColor3 = C.Dim, TextWrapped = true, Parent = left })
		end
		note(msg)
		-- milestone rewards: what each one gives and whether you reached it (no damage numbers, no flavour names)
		local ready = 0
		for _, tier in ipairs(w.Tiers) do
			if tier.Id <= w.Reached and not tier.Claimed then
				ready += 1
			end
		end
		claimAllBar(ready, w.Active, function()
			local ok, data = call("BossClaimWorld", "All")
			extra.BossMsg = if ok then ("Claimed all %d milestone%s!"):format(ready, if ready == 1 then "" else "s") else ("Could not claim: " .. tostring(data))
			refresh()
		end)
		for _, tier in ipairs(w.Tiers) do
			local reached = tier.Id <= w.Reached
			local status = if tier.Claimed then "Claimed" elseif reached then "Reached" else "Locked"
			local r = tierRow(("Milestone %d  -  %s"):format(tier.Id, status), tier.Rewards, reached, if tier.Claimed then C.Dim elseif reached then C.Good else C.Text)
			if reached and not tier.Claimed then
				local btn = Kit.button({ Size = UDim2.fromOffset(64, 30), Position = UDim2.new(1, -72, 0.5, -15), Text = "Claim", TextSize = 12, BackgroundColor3 = if w.Active then C.Accent else C.Panel, TextColor3 = Color3.fromRGB(30, 24, 10), Parent = r }, function()
					local ok, data = call("BossClaimWorld", tier.Id)
					extra.BossMsg = if ok then ("Claimed: " .. table.concat(data, ", ")) else ("Could not claim: " .. tostring(data))
					refresh()
				end)
				btn.Active = w.Active
			end
		end
	else
		local s = boss.Season
		Kit.label({ Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 6), Text = "🗿 " .. s.Name, TextSize = 16, Font = Enum.Font.GothamBold, Parent = left })
		local bar = Kit.frame({ Size = UDim2.new(1, -16, 0, 16), Position = UDim2.fromOffset(8, 32), BackgroundColor3 = Color3.fromRGB(20, 22, 30), Parent = left })
		Kit.frame({ Size = UDim2.fromScale(math.clamp(s.Fraction, 0, 1), 1), BackgroundColor3 = if s.Dead then C.Dim else C.Good, Parent = bar })
		Kit.label({ Size = UDim2.new(1, -16, 0, 30), Position = UDim2.fromOffset(8, 52), Text = if s.Dead then "Defeated! Thank you, everyone." else ("%d%% health  -  all servers\nIt withers away in %s"):format(math.ceil(s.Fraction * 100), clock(s.EndsIn - age)), TextSize = 11, TextColor3 = C.Dim, TextWrapped = true, Parent = left })
		Kit.label({ Size = UDim2.new(1, -16, 0, 34), Position = UDim2.fromOffset(8, 84), Text = ("Your best fight: %s damage\nChallenges: %d  (need %s to share rewards)"):format(Short(s.Damage), s.Challenges, Short(s.MinContribution)), TextSize = 11, TextWrapped = true, Parent = left })
		local wait = math.max(0, s.CooldownLeft - age)
		local can = wait <= 0 and not s.Dead
		local text = if s.Dead then "Defeated" elseif wait > 0 then ("Ready in %ds"):format(math.ceil(wait)) else "Battle!"
		local b = Kit.button({ Size = UDim2.new(1, -16, 0, 36), Position = UDim2.fromOffset(8, 124), Text = text, TextSize = 14, BackgroundColor3 = if can then C.Accent else C.Panel, TextColor3 = if can then Color3.fromRGB(30, 24, 10) else C.Text, Parent = left }, function()
			local ok, data = call("BossChallenge", "Season")
			extra.BossMsg = if ok then nil else ("Could not challenge: " .. tostring(data))
			refresh()
		end)
		b.Active = can
		if s.Egg then
			Kit.button({ Size = UDim2.new(1, -16, 0, 32), Position = UDim2.fromOffset(8, 166), Text = "🥚 Hatch the Season Boss Egg", TextSize = 13, BackgroundColor3 = C.Up, Parent = left }, function()
				local ok, data = call("BossHatch")
				extra.BossMsg = if ok then Screens.EggText(data.Pet, data.Result) else ("Could not hatch: " .. tostring(data))
				refresh()
			end)
		end
		note(msg, -44)
		local ready = 0
		for _, t in ipairs(s.Thresholds) do
			if t.Reached and not t.Claimed then
				ready += 1
			end
		end
		claimAllBar(ready, s.Challenges >= s.MinContribution, function()
			local lines = {}
			for _, t in ipairs(s.Thresholds) do
				if t.Reached and not t.Claimed then
					local ok, data = call("BossClaim", t.Id)
					if ok then
						for _, line in ipairs(data) do
							table.insert(lines, line)
						end
					else
						extra.BossMsg = if data == "NoContribution" then "Challenge the boss at least once to share the rewards." else "Could not claim: " .. tostring(data)
						break
					end
				end
			end
			if #lines > 0 then
				extra.BossMsg = ("Claimed all %d reward%s!"):format(ready, if ready == 1 then "" else "s")
			end
			refresh()
		end)
		for _, t in ipairs(s.Thresholds) do
			local status = if t.Claimed then "Claimed" elseif t.Reached then "Ready" else "Locked"
			local color = if t.Claimed then C.Dim elseif t.Reached then C.Good else C.Text
			local r = tierRow(("%s  -  %s"):format(t.Name, status), t.Rewards, t.Reached, color)
			if t.Reached and not t.Claimed then
				local btn = Kit.button({ Size = UDim2.fromOffset(64, 30), Position = UDim2.new(1, -72, 0.5, -15), Text = "Claim", TextSize = 12, BackgroundColor3 = if s.Challenges >= s.MinContribution then C.Accent else C.Panel, TextColor3 = Color3.fromRGB(30, 24, 10), Parent = r }, function()
					local ok, data = call("BossClaim", t.Id)
					extra.BossMsg = if ok then ("Claimed: " .. table.concat(data, ", ")) else (if data == "NoContribution" then "Challenge the boss at least once to share the rewards." else "Could not claim: " .. tostring(data))
					refresh()
				end)
				btn.Active = true
			end
		end
	end
end

-- what a season boss egg gave (Bosses.Hatch); short: it is also one line of the welcome card
function Screens.EggText(petId, result)
	local def = require(Shared.Config.Pets).Defs[petId]
	local name = def and def.DisplayName or tostring(petId)
	if result == "Copy" then
		return ("Boss egg: another %s (a copy to rank it up)"):format(name)
	elseif result == "Shard" then
		return ("Boss egg: %s is full, +1 %s pet shard"):format(name, def and def.Rarity or "")
	end
	return ("Boss egg hatched: %s! See Hero > Pets"):format(name)
end

return Screens
