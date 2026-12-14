-- The big boss health bar (top centre of the screen): the boss's name and HP %, a white trail behind the red fill, and at the end
-- "your party dealt X% of its health". One module so the HUD (stage bosses) and the boss arena (world / season / guild bosses)
-- draw the very same bar: `local bar = BossBarView.new(parentGui, y)`, then `bar:Update("Start" | "Health" | "End", name, frac, won)`.

local TweenService = game:GetService("TweenService")

local Kit = require(script.Parent.Kit)

local BossBarView = {}
BossBarView.__index = BossBarView

function BossBarView.new(parent: Instance, y: number?)
	local self = setmetatable({ Token = 0 }, BossBarView)
	self.Frame = Kit.frame({ Size = UDim2.fromOffset(480, 46), Position = UDim2.new(0.5, -240, 0, y or 8), BackgroundTransparency = 1, NoCorner = true, Visible = false, ZIndex = 20, Parent = parent })
	self.Name = Kit.label({ Size = UDim2.new(1, 0, 0, 18), Text = "", TextSize = 15, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextColor3 = Color3.fromRGB(255, 225, 190), TextStrokeTransparency = 0.2, ZIndex = 21, Parent = self.Frame })
	local track = Kit.frame({ Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 20), BackgroundColor3 = Color3.fromRGB(18, 10, 14), ZIndex = 21, Parent = self.Frame })
	Kit.new("UIStroke", { Color = Color3.fromRGB(255, 190, 120), Thickness = 2, Parent = track })
	self.Chip = Kit.frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(240, 235, 225), ZIndex = 22, Parent = track })
	self.Fill = Kit.frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(200, 40, 50), ZIndex = 23, Parent = track })
	self.Text = Kit.label({ Size = UDim2.fromScale(1, 1), Text = "100%", TextSize = 15, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.2, ZIndex = 24, Parent = track })
	return self
end

local function pct(f: number): string
	-- never "0%" while it still lives, never "100%" once hurt
	local p = f * 100
	if p > 0 and p < 1 then
		return "<1%"
	end
	return ("%d%%"):format(if f < 1 and p > 99 then 99 else math.floor(p + 0.5))
end

function BossBarView:Hide()
	self.Token += 1
	self.Frame.Visible = false
end

function BossBarView:Update(what: string, name: string?, frac: number, won: boolean?)
	frac = math.clamp(frac or 0, 0, 1)
	if self.ChipTween and what ~= "Health" then
		self.ChipTween:Cancel() -- a start or an end sets the trail by hand
	end
	if what == "Start" then
		self.Token += 1
		self.Frame.Visible = true
		self.Name.Text = "👑 " .. tostring(name)
		self.Fill.Size = UDim2.fromScale(frac, 1)
		self.Chip.Size = UDim2.fromScale(frac, 1)
		self.Text.Text = pct(frac)
	elseif what == "Health" then
		TweenService:Create(self.Fill, TweenInfo.new(0.16), { Size = UDim2.fromScale(frac, 1) }):Play()
		self.Text.Text = pct(frac)
		-- the white trail follows the red fill a little behind it, smoothly (it used to wait for the hits to stop, which they never do)
		if self.ChipTween then
			self.ChipTween:Cancel()
		end
		self.ChipTween = TweenService:Create(self.Chip, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Size = UDim2.fromScale(frac, 1) })
		self.ChipTween:Play()
	elseif what == "End" then
		self.Token += 1
		local dealt = if won then 1 else math.clamp(1 - frac, 0, 1)
		self.Frame.Visible = true
		self.Fill.Size = UDim2.fromScale(frac, 1)
		self.Chip.Size = UDim2.fromScale(frac, 1)
		self.Text.Text = if won then "DEFEATED" else pct(frac)
		local dealtText = if won then "100%" else (if dealt > 0 and dealt < 0.01 then "<1%" else ("%d%%"):format(math.floor(dealt * 100 + 0.5)))
		self.Name.Text = ("%s  ·  your party dealt %s of its health"):format(tostring(name), dealtText)
		local token = self.Token
		task.delay(8, function()
			if self.Token == token then
				self.Frame.Visible = false
			end
		end)
	end
end

return BossBarView
