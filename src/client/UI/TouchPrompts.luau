--[[
	TouchPrompts (ModuleScript): phones and tablets only. A prompt ("Watch battle", "Talk"...) floats over its thing in the
	world, so standing on a pad it landed behind the HUD's bottom buttons and could not be tapped (Galaxy S25, 2026-12-08).
	While a prompt shows, it is lifted just enough to stay above them.

	  TouchPrompts.Start()
]]
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local TouchPrompts = {}

local LOWEST = 0.64 -- how far down the screen the middle of a prompt may be (the buttons start at about 0.8)

local function worldPoint(prompt)
	local parent = prompt.Parent
	if not parent then
		return nil
	elseif parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent:IsA("BasePart") then
		return parent.Position
	elseif parent:IsA("Model") then
		return parent:GetPivot().Position
	end
	return nil
end

function TouchPrompts.Start()
	local shown = {}
	ProximityPromptService.PromptShown:Connect(function(prompt)
		shown[prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		shown[prompt] = nil
		prompt.UIOffset = Vector2.zero
	end)
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera or next(shown) == nil then
			return
		end
		for prompt in pairs(shown) do
			local at = worldPoint(prompt)
			if at then
				local point = camera:WorldToViewportPoint(at)
				local lift = if point.Z > 0 then math.max(0, point.Y - camera.ViewportSize.Y * LOWEST) else 0
				lift = math.floor(lift / 4 + 0.5) * 4 -- small steps: no property change for every pixel
				if prompt.UIOffset.Y ~= lift then
					prompt.UIOffset = Vector2.new(0, lift) -- up is positive
				end
			else
				shown[prompt] = nil
			end
		end
	end)
end

return TouchPrompts
