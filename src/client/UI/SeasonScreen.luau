--[[
	SeasonScreen (ModuleScript): end-of-season rewards.
	  SeasonScreen.Season(container, state, call, extra)
	    extra.SeasonData     = reply of GetSeasonRewards (Main fetches it when the screen opens)
	    extra.RefreshSeason  = function() re-fetches it and redraws

	Shows finished seasons' rewards waiting to be claimed, the player's live standing and projected Sunstones,
	and every bracket (Top 10%..100%, the exact ranks, and the class awards). Only the season title is shown as text; a "?" icon
	explains how the rewards add up.
]]
local Kit = require(script.Parent.Kit)
local C = Kit.Colors

local ORANGE = Color3.fromRGB(255, 165, 70)
local GOOD = Color3.fromRGB(130, 235, 150)
local BLUE = Color3.fromRGB(120, 190, 255)

local SeasonScreen = {}

local function commas(n)
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function section(scroll, text)
	Kit.label({ Size = UDim2.new(1, -8, 0, 22), Text = text, TextSize = 14, Font = Enum.Font.GothamBold, TextColor3 = C.Accent, Parent = scroll })
end

local function bracketRow(scroll, left, right, highlight, extras)
	local hasExtras = extras ~= nil and #extras > 0
	local row = Kit.frame({ Size = UDim2.new(1, -8, 0, if hasExtras then 38 else 24), BackgroundColor3 = if highlight then Color3.fromRGB(70, 58, 24) else C.PanelLight, Parent = scroll })
	Kit.label({ Size = UDim2.new(0.5, -10, 0, 24), Position = UDim2.fromOffset(10, 0), Text = left, TextSize = 12, Font = if highlight then Enum.Font.GothamBold else Enum.Font.Gotham, TextColor3 = if highlight then ORANGE else C.Text, Parent = row })
	Kit.label({ Size = UDim2.new(0.5, -10, 0, 24), Position = UDim2.new(0.5, 0, 0, 0), Text = right, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = ORANGE, Parent = row })
	if hasExtras then
		Kit.label({ Size = UDim2.new(1, -20, 0, 14), Position = UDim2.fromOffset(10, 22), Text = table.concat(extras, "  -  "), TextSize = 10, TextColor3 = BLUE, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
	end
end

local function rewardText(r)
	local parts = { "🔶 " .. commas(r.Sunstones) }
	if r.Wishstones and r.Wishstones > 0 then
		table.insert(parts, "💎 " .. commas(r.Wishstones))
	end
	return table.concat(parts, "   ")
end

function SeasonScreen.Season(container, state, call, extra)
	Kit.clear(container)
	local data = extra.SeasonData
	local area = Kit.frame({ Name = "SeasonArea", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, NoCorner = true, Parent = container })
	local scroll = Kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = area })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 5), Parent = scroll })
	if not data then
		Kit.label({ Size = UDim2.new(1, -8, 0, 30), Text = "Season rewards are loading...", TextColor3 = C.Dim, Parent = scroll })
		return
	end

	-- finished seasons waiting to be claimed
	for _, pending in ipairs(data.Pending or {}) do
		local row = Kit.frame({ Size = UDim2.new(1, -8, 0, 74), BackgroundColor3 = Color3.fromRGB(34, 70, 44), Parent = scroll })
		local lines = {}
		for _, line in ipairs(pending.Reward.Lines) do
			table.insert(lines, ("%s +%d"):format(line.Label, line.Sunstones))
		end
		Kit.label({ Size = UDim2.new(1, -170, 0, 20), Position = UDim2.fromOffset(10, 4), Text = (pending.Name .. " is over - your reward is ready!"), TextSize = 14, Font = Enum.Font.GothamBold, TextColor3 = GOOD, Parent = row })
		Kit.label({ Size = UDim2.new(1, -170, 0, 34), Position = UDim2.fromOffset(10, 26), Text = ("🔶 %s Sunstones, 💎 %s Wishstones"):format(commas(pending.Reward.Sunstones), commas(pending.Reward.Wishstones)) .. (if #pending.Reward.Extras > 0 then "  +  " .. table.concat(pending.Reward.Extras, ", ") else ""), TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Dim, Parent = row })
		Kit.button({ Size = UDim2.fromOffset(140, 40), Position = UDim2.new(1, -150, 0.5, -20), Text = "Claim", BackgroundColor3 = GOOD, TextColor3 = Color3.fromRGB(10, 40, 18), Parent = row }, function()
			if call("ClaimSeasonRewards", pending.SeasonId) then
				extra.SeasonMsg = "Claimed! Sunstones added to your balance."
			else
				extra.SeasonMsg = "Could not claim yet - try again in a moment."
			end
			extra.RefreshSeason()
		end)
	end
	if extra.SeasonMsg then
		Kit.label({ Size = UDim2.new(1, -8, 0, 18), Text = extra.SeasonMsg, TextSize = 12, TextColor3 = GOOD, Parent = scroll })
	end

	-- title row: the season and a "?" that explains how rewards add up
	local live = data.Live or {}
	local pts = data.Points or {}
	local days = math.max(0, math.ceil(((data.Season.EndsAt or 0) - os.time()) / 86400))
	local head = Kit.frame({ Size = UDim2.new(1, -8, 0, 30), BackgroundTransparency = 1, NoCorner = true, Parent = scroll })
	Kit.label({ Size = UDim2.new(1, -44, 1, 0), Text = ("%s  -  ends in %d day%s"):format(data.Season.Name ~= "" and data.Season.Name or "This season", days, days == 1 and "" or "s"), TextSize = 16, Font = Enum.Font.GothamBold, TextColor3 = C.Accent, Parent = head })
	local help = Kit.button({ Name = "HelpIcon", Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -30, 0, 1), Text = "?", TextSize = 16, BackgroundColor3 = C.PanelLight, Parent = head })
	Kit.corner(14).Parent = help
	local helpText = ("<b>How season rewards work</b>\nRewards are cumulative: you earn your Top %% bracket, plus every rank row at or above your rank (rank 1 earns all of them), plus your class bracket on top.\nRanking is your season points: daily quests (%d each, %d for all three), weekly quests, new stages (%d each) and season boss challenges (%d each), up to %d a day, so everyone who plays daily can climb. %d points to be ranked. Your stage and level go on the all-time boards. Everything is paid in Sunstones, Wishstones, pets and cosmetics - earned, never random."):format(pts.Quest or 0, pts.QuestBonus or 0, pts.Frontier or 0, pts.SeasonBoss or 0, pts.DailyCap or 0, data.MinScore or 0)
	Kit.Hover(help, function()
		return helpText
	end)
	help.Activated:Connect(function() -- clicking (or tapping) opens the explanation right on the page, and again closes it
		Kit.HideTip()
		extra.SeasonHelp = not extra.SeasonHelp
		SeasonScreen.Season(container, state, call, extra)
	end)
	if extra.SeasonHelp then
		local box = Kit.frame({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.PanelLight, Parent = scroll })
		Kit.new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = box })
		Kit.label({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, RichText = true, Text = helpText, TextSize = 13, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, Parent = box })
	end
	local mine
	if live.Ranked then
		local bits = { ("%s season points"):format(commas(live.Score)), ("%s of %s players"):format(live.Percentile or "?", commas(live.Players or 0)) }
		if live.Rank then
			table.insert(bits, "overall rank #" .. live.Rank)
		end
		if live.ClassRank then
			table.insert(bits, ("rank #%d as %s"):format(live.ClassRank, live.ClassId))
		end
		mine = table.concat(bits, "  -  ") .. ("  -  about 🔶 %s now"):format(commas(live.Projected or 0))
	elseif (live.Score or 1) >= (data.MinScore or 1) then
		-- high enough, but the shared brackets are only updated about once a minute (SeasonResultsService)
		mine = ("%s season points - you will show up in the brackets within a few minutes."):format(commas(live.Score or 0))
	else
		mine = ("Earn %d season points to be ranked (you have %d; today %d / %d)."):format(data.MinScore or 0, live.Score or 0, pts.Today or 0, pts.DailyCap or 0)
	end
	local card = Kit.frame({ Size = UDim2.new(1, -8, 0, 28), BackgroundColor3 = C.Panel, Parent = scroll })
	Kit.label({ Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), Text = mine, TextSize = 12, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = BLUE, Parent = card })

	-- season mechanic Tides: this week's rising element, its zones and the class in the spotlight
	local tide = state.Player and state.Player.Tide
	if tide then
		local color = Color3.fromRGB(tide.Color[1], tide.Color[2], tide.Color[3])
		local hours = math.max(0, math.ceil(((tide.EndsAt or 0) - os.time()) / 3600))
		local box = Kit.frame({ Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.PanelLight, Parent = scroll })
		Kit.new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = box })
		Kit.new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = box })
		Kit.label({ Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 1, Text = ("%s this week  -  %s next in %s"):format(tide.Name, tide.Next, if hours > 48 then ("%d days"):format(math.ceil(hours / 24)) else ("%d h"):format(hours)), TextSize = 14, Font = Enum.Font.GothamBold, TextColor3 = color, Parent = box })
		Kit.label({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, TextWrapped = true, Text = ("Rising zones: %s. Their monsters have +%d%% health and attack, and every win there pays +%d%% gold, +%d%% XP and an extra rune roll."):format(table.concat(tide.Zones, ", "), math.floor(tide.Power * 100 + 0.5), math.floor(tide.GoldGain * 100 + 0.5), math.floor(tide.XPGain * 100 + 0.5)), TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Text, Parent = box })
		Kit.label({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, TextWrapped = true, Text = "Every zone's monsters carry an element. Attune your skills on the Skills screen (free, any time): 🟠 Fire beats ⚪ Frost, ⚪ Frost beats 🔵 Storm, 🔵 Storm beats 🟠 Fire. 🟣 Void monsters (no hero can attune Void) take extra damage from every attuned skill but hit every attuned hero harder. Attuned skills hit harder what they beat; monsters hit harder anyone attuned to an element they beat.", TextSize = 12, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Dim, Parent = box })
	end

	-- every bracket, so nobody is left guessing
	for _, row in ipairs(data.Brackets.Percentiles) do
		bracketRow(scroll, row.Label, rewardText(row), live.Percentile == row.Label, row.Extras)
	end
	for _, row in ipairs(data.Brackets.Ranks) do
		bracketRow(scroll, row.Label, rewardText(row), live.RankLabel == row.Label, row.Extras)
	end
	for _, row in ipairs(data.Brackets.ClassRanks) do
		bracketRow(scroll, row.Label, rewardText(row), false, row.Extras)
	end
end

return SeasonScreen
