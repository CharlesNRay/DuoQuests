--[[
	PremiumScreen (ModuleScript): the Premium shop.
	  PremiumScreen.Premium(container, state, call, extra)    extra.PremiumTab = "Shop" | "Sunstones"

	Shop tab: spend Sunstones (orange) on items. Wish ticket rows show their odds (item.OddsText) before purchase and are
	hidden for players Roblox restricts from paid random items. Sunstones tab: buy Sunstones with Robux (Developer Products).
]]
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Kit = require(script.Parent.Kit)
local PremiumConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Premium)
local C = Kit.Colors

local ORANGE = Color3.fromRGB(255, 165, 70)
local ORANGE_DARK = Color3.fromRGB(70, 44, 18)

local GOOD = Color3.fromRGB(130, 235, 150) -- brighter than the plain green, so it reads on the dark rows

local PremiumScreen = {}

local function commas(n)
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function listFrame(area)
	local scroll = Kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 4, Parent = area })
	Kit.new("UIListLayout", { Padding = UDim.new(0, 6), Parent = scroll })
	return scroll
end

local function shopTab(area, state, call, extra, redraw)
	local me = state.Player
	local scroll = listFrame(area)
	local balance = me.Sunstones or 0
	Kit.label({ Size = UDim2.new(1, -8, 0, 18), Text = ("You have 🔶 %s Sunstones. Wish rows show their odds."):format(commas(balance)), TextSize = 12, TextColor3 = ORANGE, Parent = scroll })
	if extra.PremiumMsg then
		Kit.label({ Size = UDim2.new(1, -8, 0, 18), Text = extra.PremiumMsg, TextSize = 12, TextColor3 = GOOD, Parent = scroll })
	end
	for _, item in ipairs(me.PremiumShop or {}) do
		if not item.Hidden then
			local soldOut = item.Left ~= nil and item.Left <= 0
			local oddsH = if item.OddsText then 30 else 0
			local row = Kit.frame({ Size = UDim2.new(1, -8, 0, 70 + oddsH), BackgroundColor3 = C.PanelLight, Parent = scroll })
			if item.OddsText then
				Kit.label({ Size = UDim2.new(1, -170, 0, 28), Position = UDim2.fromOffset(10, 68), Text = item.OddsText, TextSize = 10, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Text, Parent = row })
			end
			local nameLabel = Kit.label({ Size = UDim2.new(1, -170, 0, 20), Position = UDim2.fromOffset(10, 4), Text = item.Name .. (if item.Tag and not soldOut then ("   [" .. item.Tag .. "]") else ""), TextSize = 14, Font = Enum.Font.GothamBold, TextColor3 = if soldOut then C.Dim else ORANGE, Parent = row })
			Kit.label({ Size = UDim2.new(1, -170, 0, 32), Position = UDim2.fromOffset(10, 24), Text = item.Text .. (if item.Id == "PremiumPass" and PremiumConfig.EarlyAccess and PremiumConfig.EarlyAccess.Record then "  (Given back at launch.)" else ""), TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Dim, Parent = row })
			local limit = if item.Max then (if item.Per == "Account" then ("Once per account (%d/%d)"):format(item.Bought, item.Max) else ("%d/%d this season"):format(item.Bought, item.Max)) else "Unlimited"
			Kit.label({ Size = UDim2.new(1, -170, 0, 14), Position = UDim2.fromOffset(10, 54), Text = limit, TextSize = 10, TextColor3 = C.Dim, Parent = row })
			local can = item.Affordable and not soldOut
			-- the first tap asks "Sure?" (owner 2026-11-28: confirm before spending Sunstones); the second buys
			local confirming = extra.PremiumConfirm == item.Id and can
			local btn = Kit.button({ Size = UDim2.fromOffset(140, if confirming then 30 else 44), Position = UDim2.new(1, -150, 0.5, if confirming then -32 else -22), Text = if soldOut then "Sold out" elseif confirming then ("Sure? Buy ◆ " .. commas(item.Cost)) else ("◆ " .. commas(item.Cost)), TextSize = if confirming then 12 else nil, BackgroundColor3 = if confirming then C.Good elseif can then ORANGE else ORANGE_DARK, TextColor3 = if can then Color3.fromRGB(40, 24, 6) else C.Dim, Parent = row }, function()
				if soldOut then
					return
				end
				if not item.Affordable then
					extra.PremiumTab = "Sunstones"
					extra.PremiumMsg = nil
					redraw()
					return
				end
				if not confirming then
					extra.PremiumConfirm = item.Id
					extra.PremiumMsg = nil
					redraw()
					return
				end
				extra.PremiumConfirm = nil
				local ok = call("BuyPremium", item.Id)
				extra.PremiumMsg = if ok then ("Bought: " .. item.Name .. "!") else nil
				redraw()
			end)
			btn.Active = not soldOut
			if confirming then
				Kit.button({ Size = UDim2.fromOffset(140, 24), Position = UDim2.new(1, -150, 0.5, 4), Text = "Cancel", TextSize = 11, BackgroundColor3 = C.Panel, Parent = row }, function()
					extra.PremiumConfirm = nil
					redraw()
				end)
			end
		end
	end
end

local function packsTab(area, state, call, extra, redraw)
	local me = state.Player
	local scroll = listFrame(area)
	Kit.label({ Size = UDim2.new(1, -8, 0, 18), Text = "Sunstones are bought with Robux. The first time you buy each pack you get double.", TextSize = 12, TextColor3 = ORANGE, Parent = scroll })
	if PremiumConfig.EarlyAccess and PremiumConfig.EarlyAccess.Record then
		Kit.label({ Size = UDim2.new(1, -8, 0, 44), Text = PremiumConfig.EarlyAccess.Notice, TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Font = Enum.Font.GothamBold, TextColor3 = GOOD, Parent = scroll })
	end
	for _, pass in ipairs(me.Passes or {}) do
		local row = Kit.frame({ Size = UDim2.new(1, -8, 0, 66), BackgroundColor3 = C.PanelLight, Parent = scroll })
		Kit.new("UIStroke", { Color = C.Accent, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = row })
		Kit.label({ Size = UDim2.new(1, -170, 0, 20), Position = UDim2.fromOffset(10, 4), Text = "👑 " .. pass.Name .. "  (one time)", TextSize = 14, Font = Enum.Font.GothamBold, TextColor3 = C.Accent, Parent = row })
		Kit.label({ Size = UDim2.new(1, -170, 0, 36), Position = UDim2.fromOffset(10, 26), Text = pass.Text, TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Dim, Parent = row })
		local label = if pass.Owned then "Owned" elseif pass.Available then ("R$ %d"):format(pass.Robux) else ("R$ %d (soon)"):format(pass.Robux)
		local live = pass.Available and not pass.Owned
		Kit.button({ Size = UDim2.fromOffset(140, 40), Position = UDim2.new(1, -150, 0.5, -20), Text = label, BackgroundColor3 = if live then C.Accent else C.Panel, TextColor3 = if live then Color3.fromRGB(30, 24, 10) else C.Dim, Parent = row }, function()
			if live then
				call("BuyPass", pass.Id)
			end
		end)
	end
	for _, pack in ipairs(me.SunstonePacks or {}) do
		local row = Kit.frame({ Size = UDim2.new(1, -8, 0, 56), BackgroundColor3 = C.PanelLight, Parent = scroll })
		Kit.label({ Size = UDim2.new(1, -170, 0, 20), Position = UDim2.fromOffset(10, 6), Text = ("🔶 %s  -  %s"):format(commas(pack.Sunstones), pack.Name), TextSize = 14, Font = Enum.Font.GothamBold, TextColor3 = ORANGE, Parent = row })
		Kit.label({ Size = UDim2.new(1, -170, 0, 16), Position = UDim2.fromOffset(10, 30), Text = if pack.Off then "Sunstone packs open at launch (playtest progress is reset then)." elseif pack.Bonus > 0 then ("First purchase bonus: +%s Sunstones"):format(commas(pack.Bonus)) else "Thank you!", TextSize = 11, TextColor3 = if pack.Bonus > 0 then GOOD else C.Dim, Parent = row })
		Kit.button({ Size = UDim2.fromOffset(140, 40), Position = UDim2.new(1, -150, 0.5, -20), Text = if pack.Off then ("R$ %d (locked)"):format(pack.Robux) elseif pack.ProductId == 0 then ("R$ %d (soon)"):format(pack.Robux) else ("R$ %d"):format(pack.Robux), BackgroundColor3 = if pack.ProductId == 0 then ORANGE_DARK else ORANGE, TextColor3 = if pack.ProductId == 0 then C.Dim else Color3.fromRGB(40, 24, 6), Parent = row }, function()
			if pack.ProductId ~= 0 then
				MarketplaceService:PromptProductPurchase(Players.LocalPlayer, pack.ProductId)
			end
		end)
	end
end

-- The pop-up shown once when the player reaches a milestone (the subclass level): offer = state.Player.PremiumOffer.
-- Closing it (either button) tells the server, and the item is listed in the shop from then on.
-- openShop(tab) opens the Premium shop on that tab. Returns the pop-up frame.
function PremiumScreen.Popup(parent, state, call, openShop)
	local offer = state.Player.PremiumOffer
	if not offer then
		return nil
	end
	local backdrop = Kit.frame({ Name = "PremiumOffer", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 0.45, NoCorner = true, ZIndex = 20, Active = true, Parent = parent })
	local card = Kit.frame({ Size = UDim2.fromOffset(440, 250), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.Bg, ZIndex = 21, Parent = backdrop })
	Kit.new("UIStroke", { Color = ORANGE, Thickness = 2, Parent = card })
	Kit.label({ Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, 12), Text = offer.Title or "Subclass unlocked!", TextSize = 20, Font = Enum.Font.GothamBold, TextColor3 = ORANGE, ZIndex = 22, Parent = card })
	Kit.label({ Size = UDim2.new(1, -24, 0, 22), Position = UDim2.fromOffset(12, 42), Text = offer.Name, TextSize = 15, Font = Enum.Font.GothamBold, ZIndex = 22, Parent = card })
	Kit.label({ Size = UDim2.new(1, -24, 0, 80), Position = UDim2.fromOffset(12, 68), Text = offer.Text .. "\n\nYou can always find it later in the Premium shop.", TextSize = 13, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Dim, ZIndex = 22, Parent = card })
	local function close()
		backdrop:Destroy()
		call("DismissPremiumOffer", offer.Id)
	end
	local canBuy = (state.Player.Sunstones or 0) >= offer.Cost
	local sure = false -- the first tap asks "Sure?", the second buys
	local buyBtn
	buyBtn = Kit.button({ Size = UDim2.fromOffset(200, 46), Position = UDim2.new(0, 12, 1, -58), Text = if canBuy then ("Buy  ◆ " .. commas(offer.Cost)) else ("◆ " .. commas(offer.Cost) .. " - get Sunstones"), BackgroundColor3 = ORANGE, TextColor3 = Color3.fromRGB(40, 24, 6), ZIndex = 22, Parent = card }, function()
		if canBuy and not sure then
			sure = true
			buyBtn.Text = ("Sure? Buy 🔶 " .. commas(offer.Cost))
			buyBtn.BackgroundColor3 = C.Good
			return
		end
		if canBuy then
			backdrop:Destroy()
			call("BuyPremium", offer.Id)
			call("DismissPremiumOffer", offer.Id)
		else
			close()
			openShop("Sunstones")
		end
	end)
	Kit.button({ Size = UDim2.fromOffset(200, 46), Position = UDim2.new(1, -212, 1, -58), Text = "Not now", ZIndex = 22, Parent = card }, close)
	return backdrop
end

function PremiumScreen.Premium(container, state, call, extra)
	Kit.clear(container)
	local tab = extra.PremiumTab or "Shop"
	local function redraw()
		PremiumScreen.Premium(container, extra.State or state, call, extra)
	end
	for index, name in ipairs({ "Shop", "Sunstones" }) do
		Kit.button({ Size = UDim2.fromOffset(150, 28), Position = UDim2.fromOffset((index - 1) * 156, 0), Text = if name == "Shop" then "Premium shop" else "Get Sunstones", TextSize = 13, BackgroundColor3 = if name == tab then ORANGE else C.Panel, TextColor3 = if name == tab then Color3.fromRGB(40, 24, 6) else C.Text, Parent = container }, function()
			extra.PremiumTab = name
			redraw()
		end)
	end
	Kit.label({ Size = UDim2.fromOffset(200, 28), Position = UDim2.new(1, -204, 0, 0), Text = ("🔶 %s"):format(commas((state.Player.Sunstones or 0))), TextSize = 15, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = ORANGE, Parent = container })
	local area = Kit.frame({ Size = UDim2.new(1, 0, 1, -34), Position = UDim2.fromOffset(0, 34), BackgroundTransparency = 1, NoCorner = true, Parent = container })
	if tab == "Shop" then
		shopTab(area, state, call, extra, redraw)
	else
		packsTab(area, state, call, extra, redraw)
	end
end

return PremiumScreen
