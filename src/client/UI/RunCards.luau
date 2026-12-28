--[[
	RunCards (ModuleScript): the party dungeon run screens (Shared/DungeonRun, 2026-12-28).
	  RunCards.Pick(view, choose)  the card pick after a won floor: three cards (boon or loot), a countdown, what you hold.
	                               choose(index) -> ok, view (the server call); the screen closes after a pick.
	  RunCards.Done(view)          the run is over: floors won and everything it paid.
	  RunCards.Close()
]]
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Kit = require(script.Parent.Kit)
local Sound = require(script.Parent.Parent.Sound)

local RunCards = {}
local gui

local BOON = Color3.fromRGB(120, 190, 255)
local LOOT = Color3.fromRGB(255, 205, 90)
local PANEL = Color3.fromRGB(16, 19, 32)

function RunCards.Close()
	if gui then
		gui:Destroy()
		gui = nil
	end
end

local function screen()
	RunCards.Close()
	gui = Instance.new("ScreenGui")
	gui.Name = "IdlePartyRunCards"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 62
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	Kit.frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, NoCorner = true, Parent = gui })
	local root = Kit.frame({ Size = UDim2.fromOffset(640, 360), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, NoCorner = true, Parent = gui })
	local camera = workspace.CurrentCamera
	local fit = math.min(1, (camera.ViewportSize.X - 20) / 640, (camera.ViewportSize.Y - 20) / 360)
	Kit.new("UIScale", { Scale = math.max(0.5, fit), Parent = root })
	return root
end

local function held(root, view, y)
	local parts = {}
	for _, b in ipairs(view.Boons or {}) do
		table.insert(parts, b.Icon .. " " .. b.Name)
	end
	local loot = {}
	for _, l in ipairs(view.Loot or {}) do
		table.insert(loot, l.Icon .. " " .. l.Name)
	end
	local text = ("Boons: %s     Loot: %s"):format(if #parts > 0 then table.concat(parts, ", ") else "none", if #loot > 0 then table.concat(loot, ", ") else "none")
	Kit.label({ Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, y), Text = text, TextSize = 12, TextColor3 = Color3.fromRGB(200, 206, 226), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Parent = root })
end

function RunCards.Pick(view, choose)
	if not view or not view.Offer or view.Chosen then
		return
	end
	local root = screen()
	Kit.label({ Size = UDim2.new(1, 0, 0, 30), Text = ("%s  -  floor %d / %d cleared!"):format(view.Name or "Dungeon", view.Won or 0, view.Floors or 0), TextSize = 22, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(96, 214, 130), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, Parent = root })
	local sub = Kit.label({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 32), Text = "Pick one: a BOON helps your hero for the rest of the run, LOOT is yours when the run ends.", TextSize = 13, TextColor3 = Color3.fromRGB(220, 224, 240), TextXAlignment = Enum.TextXAlignment.Center, Parent = root })
	if view.Paid == false then
		sub.Text = "You came without a key: boons help the party, loot cards pay nothing."
	end
	local n = #view.Offer
	local w, gap = 196, 18
	local left = (640 - (n * w + (n - 1) * gap)) / 2
	local picked = false
	for i, card in ipairs(view.Offer) do
		local colour = if card.Kind == "Boon" then BOON else LOOT
		local f = Kit.button({ Size = UDim2.fromOffset(w, 210), Position = UDim2.fromOffset(left + (i - 1) * (w + gap), 64), Text = "", BackgroundColor3 = PANEL, Parent = root }, function()
			if picked then
				return
			end
			picked = true
			Sound.Play("Click")
			local ok = choose(i)
			if ok then
				RunCards.Close()
			else
				picked = false
			end
		end)
		Kit.new("UIStroke", { Color = colour, Thickness = 2, Parent = f })
		Kit.label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 8), Text = string.upper(card.Kind), TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = colour, TextXAlignment = Enum.TextXAlignment.Center, Parent = f })
		Kit.label({ Size = UDim2.new(1, 0, 0, 64), Position = UDim2.fromOffset(0, 30), Text = card.Icon, TextSize = 52, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, Parent = f })
		Kit.label({ Size = UDim2.new(1, -16, 0, 24), Position = UDim2.fromOffset(8, 104), Text = card.Name, TextSize = 17, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, Parent = f })
		Kit.label({ Size = UDim2.new(1, -16, 0, 60), Position = UDim2.fromOffset(8, 132), Text = card.Text, TextSize = 13, TextColor3 = Color3.fromRGB(200, 206, 226), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, Parent = f })
		f.Position += UDim2.fromOffset(0, 30)
		TweenService:Create(f, TweenInfo.new(0.35 + i * 0.08, Enum.EasingStyle.Back), { Position = f.Position - UDim2.fromOffset(0, 30) }):Play()
	end
	held(root, view, 286)
	local timer = Kit.label({ Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 322), Text = "", TextSize = 12, TextColor3 = Color3.fromRGB(160, 166, 190), TextXAlignment = Enum.TextXAlignment.Center, Parent = root })
	local mine = gui
	task.spawn(function()
		local left2 = 30
		while gui == mine and left2 > 0 do
			timer.Text = ("Next floor when everyone has picked (a card is taken for you in %d s)"):format(left2)
			task.wait(1)
			left2 -= 1
		end
		if gui == mine then
			RunCards.Close()
		end
	end)
end

function RunCards.Done(view)
	if not view then
		return
	end
	local root = screen()
	local cleared = view.State == "Cleared"
	local accent = if cleared then Color3.fromRGB(96, 214, 130) else Color3.fromRGB(235, 160, 90)
	Kit.label({ Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 20), Text = if cleared then "DUNGEON CLEARED!" else "RUN OVER", TextSize = 28, Font = Enum.Font.GothamBlack, TextColor3 = accent, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, Parent = root })
	Kit.label({ Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 58), Text = ("%s  -  floors won %d / %d"):format(view.Name or "Dungeon", view.Won or 0, view.Floors or 0), TextSize = 15, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, Parent = root })
	local lines = view.Lines or {}
	local text = if #lines > 0 then table.concat(lines, "\n") else "Nothing this time."
	local box = Kit.frame({ Size = UDim2.fromOffset(420, 170), Position = UDim2.fromOffset(110, 92), BackgroundColor3 = PANEL, Parent = root })
	Kit.new("UIStroke", { Color = accent, Thickness = 1.5, Parent = box })
	Kit.label({ Size = UDim2.new(1, -20, 1, -16), Position = UDim2.fromOffset(10, 8), Text = "You got:\n" .. text, TextSize = 13, TextColor3 = Color3.fromRGB(220, 224, 240), TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, Parent = box })
	held(root, view, 268)
	Kit.button({ Size = UDim2.fromOffset(200, 36), Position = UDim2.fromOffset(220, 310), Text = "Continue", TextSize = 15, BackgroundColor3 = accent, TextColor3 = Color3.fromRGB(10, 24, 14), Parent = root }, function()
		RunCards.Close()
	end)
	Sound.Play(if cleared then "Victory" else "Defeat")
end

return RunCards
