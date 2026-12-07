--[[
	PathScreen (ModuleScript): Hero > Path (owner 2026-12-06: the path changes skills, passives, talents and stats, so it
	belongs on the Hero page, not inside Skills). Shows the path chain so far, then the next choice: one card per path
	with its strengths chart (Config/PathRatings), what it adds, what it closes and its stat changes. Picking takes two
	clicks (it is permanent for the season). Before the level, the cards show as a preview.

	  PathScreen.Path(container, state, call, extra)    extra.PathConfirm = the path id waiting for its second click
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Kit = require(script.Parent.Kit)
local CharacterScreen = require(script.Parent.CharacterScreen)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Subclasses = require(Shared.Subclasses)
local Abilities = require(Shared.Config.Abilities)
local PassiveCfg = require(Shared.Config.Passives)
local Classes = require(Shared.Config.Classes)
local PathRatings = require(Shared.Config.PathRatings)
local C = Kit.Colors

local PathScreen = {}

local GOLD = Color3.fromRGB(242, 193, 78)
local DARK = Color3.fromRGB(30, 24, 10)

local function names(ids, lookup)
	local out = {}
	for _, id in ipairs(ids) do
		table.insert(out, lookup(id))
	end
	return table.concat(out, ", ")
end

local function abilityName(id)
	return Abilities[id] and Abilities[id].DisplayName or id
end

local function passiveName(id)
	return PassiveCfg.Defs[id] and PassiveCfg.Defs[id].DisplayName or id
end

-- only what this tier itself closes (Subclasses.Closed walks the whole chain: an advanced path listed what its first
-- path had already closed, seen 2026-12-07 on Swordsaint)
local function closedText(id)
	local def = Subclasses.Defs[id] or {}
	local list = {}
	for _, skill in ipairs(def.Closes or {}) do
		table.insert(list, abilityName(skill))
	end
	for _, passive in ipairs(def.ClosesPassives or {}) do
		table.insert(list, passiveName(passive) .. " (passive)")
	end
	table.sort(list)
	return table.concat(list, ", ")
end

local function classColor(classId)
	return C[classId] or C.Accent -- Kit.Colors has a colour per class id
end

function PathScreen.Path(container, state, call, extra)
	Kit.clear(container)
	local me = state.Player
	local classId = me.ClassId
	local current = me.SubclassId
	local level = me.Level or 1
	local color = classColor(classId)

	-- top strip: the chain so far (class > path > advanced path)
	local strip = Kit.frame({ Size = UDim2.new(1, -4, 0, 34), BackgroundColor3 = C.PanelLight, Parent = container })
	local chain = { (Classes[classId] and Classes[classId].DisplayName) or classId }
	for _, def in ipairs(current and Subclasses.Chain(current) or {}) do
		table.insert(chain, def.DisplayName)
	end
	Kit.label({ Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), RichText = true, TextSize = 14, Font = Enum.Font.GothamBold, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd,
		Text = table.concat(chain, Kit.tint("  ›  ", C.Dim)), TextColor3 = C.Text, Parent = strip })

	local nextChoices = Subclasses.Choices(classId, current)
	local body = Kit.frame({ Size = UDim2.new(1, -4, 1, -40), Position = UDim2.fromOffset(0, 40), BackgroundTransparency = 1, NoCorner = true, Parent = container })

	if #nextChoices == 0 then
		-- every path tier taken: show the current path in full
		local def = Subclasses.Defs[current]
		local card = Kit.frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Panel, Parent = body })
		Kit.new("UIStroke", { Color = GOLD, Thickness = 1.5, Transparency = 0.3, Parent = card })
		local lines = {}
		for _, d in ipairs(Subclasses.Chain(current)) do
			table.insert(lines, ("<b>%s</b> (level %d)\n%s\n%s\nSkills: %s"):format(d.DisplayName, d.UnlockLevel or 0, d.Description or "", Kit.tint(Subclasses.Describe(d.Id), C.Dim), names(d.Skills or {}, abilityName)))
		end
		Kit.label({ Size = UDim2.new(1, -170, 1, -16), Position = UDim2.fromOffset(10, 8), RichText = true, TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = table.concat(lines, "\n\n") .. "\n\n" .. Kit.tint("Your full path is chosen for this season.", C.Good), Parent = card })
		local tier1 = Subclasses.Chain(current)[1]
		if tier1 and PathRatings.Ratings[tier1.Id] then
			CharacterScreen.Radar(card, 140, UDim2.new(1, -150, 0, 10), PathRatings.Ratings[tier1.Id], color, nil, nil, true)
		end
		return
	end

	local unlock = nextChoices[1].UnlockLevel or 30
	local open = level >= unlock
	local note = if open then "★ Choose your path - permanent this season. It changes your skills, passives, talent tree and stats."
		else ("Preview: you choose at level %d (you are level %d)."):format(unlock, level)
	Kit.label({ Size = UDim2.new(1, 0, 0, 16), Text = note, TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = if open then C.Accent else C.Dim, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = body })
	local n = #nextChoices
	for i, def in ipairs(nextChoices) do
		local card = Kit.frame({ Size = UDim2.new(1 / n, -6, 1, -22), Position = UDim2.new((i - 1) / n, if i > 1 then 6 else 0, 0, 22), BackgroundColor3 = C.Panel, Parent = body })
		Kit.new("UIStroke", { Color = if extra.PathConfirm == def.Id then GOLD else color, Thickness = if extra.PathConfirm == def.Id then 2.5 else 1.2, Transparency = 0.2, Parent = card })
		Kit.label({ Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 6), Text = def.DisplayName, TextSize = 18, Font = Enum.Font.GothamBlack, TextColor3 = color, TextWrapped = false, Parent = card })
		local ratings = PathRatings.Ratings[def.Id]
		local textW = if ratings then -128 else -16
		if ratings then
			CharacterScreen.Radar(card, 112, UDim2.new(1, -118, 0, 4), ratings, color, nil, nil, true)
		end
		local closes = closedText(def.Id)
		local passives = names(def.Passives or {}, passiveName) -- this tier's own (PassiveIds walks the chain)
		local text = ("%s\n%s\n\n<b>New skills:</b> %s%s%s"):format(def.Description or "", Kit.tint(Subclasses.Describe(def.Id), C.Dim), names(def.Skills or {}, abilityName),
			if passives ~= "" then "\n<b>New passives:</b> " .. passives else "",
			if closes ~= "" then "\n" .. Kit.tint("Closes: " .. closes, Color3.fromRGB(255, 140, 140)) else "")
		local scroll = Kit.new("ScrollingFrame", { Size = UDim2.new(1, textW, 1, -74), Position = UDim2.fromOffset(8, 30), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = card })
		Kit.label({ Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, RichText = true, TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = text, Parent = scroll })
		if open then
			local confirming = extra.PathConfirm == def.Id
			Kit.button({ Size = UDim2.new(1, -16, 0, 32), Position = UDim2.new(0, 8, 1, -40), Text = if confirming then ("Confirm %s (permanent this season)"):format(def.DisplayName) else ("Choose %s"):format(def.DisplayName), TextSize = 13,
				BackgroundColor3 = if confirming then C.Good else C.Accent, TextColor3 = DARK, Parent = card }, function()
				if confirming then
					extra.PathConfirm = nil
					call("ChooseSubclass", def.Id)
				else
					extra.PathConfirm = def.Id
					PathScreen.Path(container, state, call, extra)
				end
			end)
		else
			Kit.label({ Size = UDim2.new(1, -16, 0, 32), Position = UDim2.new(0, 8, 1, -40), Text = ("🔒 Level %d"):format(def.UnlockLevel or unlock), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Dim, Parent = card })
		end
	end
end

return PathScreen
