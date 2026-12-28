--[[
	Icons (ModuleScript): small generated icons, no image assets.

	  Icons.SkillKind(def)                  -> "Damage"|"AoE"|"Heal"|"Shield"|"Revive"|"Taunt"|"Buff"
	  Icons.Skill(parent, def, props)       -> Frame: coloured tile + glyph, rarity border,
	                                           optional level badge. props: Size, Position, Level, Stars (0-5, gold stars on top), Tier (border colour = the tier you hold), Badge ("!" ready mark),
	                                           Locked (greys it out)
	  Icons.PetSkill(parent, petId, props)  -> tile for a pet's own skill (Level = the pet's rank)
	  Icons.Ultimate(parent, def, props)    -> same look for a party ultimate
	  Icons.Item(parent, item, props)       -> tile for a gear piece (slot glyph, rarity/set border)
]]
local Statuses = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Statuses)
local Kit = require(script.Parent.Kit)

local Icons = {}

local KIND_COLORS = {
	Damage = Color3.fromRGB(176, 66, 60),
	AoE = Color3.fromRGB(206, 108, 48),
	Heal = Color3.fromRGB(56, 156, 98),
	Shield = Color3.fromRGB(58, 108, 190),
	Revive = Color3.fromRGB(190, 176, 100),
	Taunt = Color3.fromRGB(140, 86, 60),
	Buff = Color3.fromRGB(160, 130, 48),
	Ultimate = Color3.fromRGB(120, 70, 190),
}
local KIND_GLYPHS = { Damage = "⚔", AoE = "💥", Heal = "💚", Shield = "🛡", Revive = "✨", Taunt = "📣", Buff = "▲", Ultimate = "★" }
-- owner 2026-12-13: plain gear icons. Armor is a shirt, the helmet is drawn (no helmet emoji renders: the rescue-worker one looked
-- like a paramedic hat), and a weapon follows the class you play (dagger for the Rogue, bow for the Ranger...)
local SLOT_GLYPHS = { Weapon = "⚔", Armor = "👕", Helmet = "", Pants = "👖", Boots = "👢", Ring = "💍", Amulet = "📿" }
local CLASS_WEAPON_GLYPHS = { Warrior = "⚔", Cleric = "🔨", Mage = "🔮", Ranger = "🏹", Rogue = "🗡", Summoner = "📖" }
Icons.ClassId = nil -- set by Main to the class of the hero on screen
function Icons.SetClass(classId)
	Icons.ClassId = classId
end

function Icons.SkillKind(def)
	local first = def.Effects and def.Effects[1]
	if not first then
		return "Buff"
	end
	local kind = first.Type
	if kind == "Damage" then
		return if first.Target == "AllEnemies" then "AoE" else "Damage"
	elseif kind == "Heal" then
		return "Heal"
	elseif kind == "Shield" then
		return "Shield"
	elseif kind == "Revive" then
		return "Revive"
	elseif kind == "ApplyStatus" then
		local status = Statuses[first.Status]
		if status and status.Flags and status.Flags.Taunting then
			return "Taunt"
		end
		for _, mod in ipairs(status and status.Mods or {}) do
			if mod.Stat == "Defense" or mod.Stat == "DamageTaken" or mod.Stat == "MaxHealth" then
				return "Shield"
			end
		end
		return "Buff"
	end
	return "Buff"
end

function Icons.KindColor(kind)
	return KIND_COLORS[kind] or KIND_COLORS.Buff
end

local function tile(parent, color, glyph, border, props)
	props = props or {}
	local f = Kit.frame({
		Size = props.Size or UDim2.fromOffset(40, 40), Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.new(0, 0),
		BackgroundColor3 = if props.Locked then Color3.fromRGB(60, 62, 74) else color, LayoutOrder = props.LayoutOrder or 0, Parent = parent,
	})
	Kit.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150)), Parent = f })
	Kit.new("UIStroke", { Color = border, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
	if props.Image then
		-- an uploaded game-icons.net picture (Config/IconLooks Image): white symbol, the tile colour shows behind it
		Kit.new("ImageLabel", {
			Name = "Glyph", Size = UDim2.fromScale(0.82, 0.82), Position = UDim2.fromScale(0.5, 0.47), AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1, Image = props.Image, ScaleType = Enum.ScaleType.Fit,
			ImageTransparency = if props.Locked then 0.5 else 0, Parent = f,
		})
	else
		Kit.label({
			Size = UDim2.fromScale(1, 1), Text = glyph, TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamBlack,
			TextScaled = true, TextTransparency = if props.Locked then 0.5 else 0, Parent = f,
		})
		Kit.new("UITextSizeConstraint", { MaxTextSize = (props and props.GlyphMax) or 26, MinTextSize = 8, Parent = f:FindFirstChildOfClass("TextLabel") }) -- GlyphMax: a bigger glyph (Skills screen)
	end
	if props.Band and not props.Locked then
		-- the class band: a strip in the class colour along the bottom, so a class's skills read as one family
		local band = Kit.frame({ Size = UDim2.new(1, -8, 0, 5), Position = UDim2.new(0, 4, 1, -7), BackgroundColor3 = props.Band, ZIndex = 1, NoCorner = true, Parent = f })
		Kit.corner(2).Parent = band
	end
	if props.Locked and props.Milestone then
		-- locked behind a milestone (a stage to reach): dark veil, a big padlock and what unlocks it
		Kit.frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 8, 14), BackgroundTransparency = 0.3, ZIndex = 4, Parent = f })
		local lock = Kit.label({ Size = UDim2.fromScale(1, 0.62), Position = UDim2.fromScale(0, 0.04), Text = "🔒", TextXAlignment = Enum.TextXAlignment.Center, TextScaled = true, ZIndex = 5, Parent = f })
		Kit.new("UITextSizeConstraint", { MaxTextSize = 24, MinTextSize = 8, Parent = lock })
		local stroke = f:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = Color3.fromRGB(200, 90, 80)
		end
		if props.LockText then
			Kit.label({ Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 1, -13), Text = props.LockText, TextSize = 10, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(255, 190, 170), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 6, Parent = f })
		end
	end
	if props.Badge then
		-- a "ready" mark: something here can be ranked up or upgraded
		local b = Kit.label({ Size = UDim2.fromOffset(16, 16), Position = props.BadgePos or UDim2.new(1, -13, 0, -5), Text = props.Badge, TextSize = 12, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 0, BackgroundColor3 = Kit.Colors.Bad, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 7, Parent = f })
		Kit.corner(8).Parent = b
	end
	if props.Stars and props.Stars > 0 and not props.Locked then
		-- skill stars (2026-12-28): small gold stars along the top edge (5 = awakened, brighter)
		local starLabel = Kit.label({
			Size = UDim2.new(1, 0, 0, 11), Position = UDim2.fromOffset(0, 1), Text = string.rep("★", props.Stars), TextSize = 10,
			Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 3,
			TextColor3 = if props.Stars >= 5 then Color3.fromRGB(255, 236, 120) else Color3.fromRGB(255, 200, 70), Parent = f,
		})
		Kit.new("UIStroke", { Color = Color3.fromRGB(40, 24, 0), Thickness = 1, Parent = starLabel })
	end
	if props.Level then
		Kit.label({
			Size = UDim2.fromOffset(22, 14), Position = UDim2.new(1, -22, 1, -14), Text = tostring(props.Level), TextSize = 11,
			Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, ZIndex = 2, Parent = f,
		})
	end
	return f
end


-- every skill, status, ultimate, pet skill and passive has its own glyph and colour (Config/IconLooks, generated and checked
-- for duplicates by tools/icons/icons.py)
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local Looks = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.IconLooks)
local function lookOf(list, key)
	local own = key and list[key]
	if own then
		return { rgb(own.Color[1], own.Color[2], own.Color[3]), own.Glyph }
	end
	return nil
end
Icons.LookOf = lookOf
Icons.Looks = Looks
local function classBand(classId)
	local c = classId and Looks.Classes and Looks.Classes[classId]
	if not c then
		return nil
	end
	-- a brighter version of the class colour, so the band shows on the tinted tile
	local col = Color3.fromRGB(c.Color[1], c.Color[2], c.Color[3])
	return col:Lerp(Color3.new(1, 1, 1), 0.15)
end
Icons.ClassBand = classBand

local function withBand(props, classId)
	local band = classBand(classId)
	if not band then
		return props
	end
	local p = table.clone(props or {})
	p.Band = p.Band or band
	return p
end

-- the colour a skill's NAME is written in (owner 2026-12-13: no rarity colours, one colour per class: a Rogue's skills are all purple)
function Icons.SkillNameColor(def)
	local classId = def and (def.Class or (Looks.Skills[def.Id] and Looks.Skills[def.Id].Class))
	local c = classId and Looks.Classes and Looks.Classes[classId]
	if not c then
		return Kit.Colors.Text
	end
	return Color3.fromRGB(c.Color[1], c.Color[2], c.Color[3]):Lerp(Color3.new(1, 1, 1), 0.45)
end

function Icons.Skill(parent, def, props)
	local kind = Icons.SkillKind(def)
	local own = lookOf(Looks.Skills, def.Id)
	props = withBand(props, def.Class or (Looks.Skills[def.Id] and Looks.Skills[def.Id].Class))
	local image = Looks.Skills[def.Id] and Looks.Skills[def.Id].Image
	if image and not (props and props.Image) then
		props = table.clone(props or {})
		props.Image = image
	end
	return tile(parent, if own then own[1] else KIND_COLORS[kind], if own then own[2] else KIND_GLYPHS[kind], Icons.SkillNameColor(def):Lerp(Color3.new(0, 0, 0), 0.25), props) -- the border follows the class too (no skill rarity)
end

-- Passives: each its own glyph and colour (Config/IconLooks); an unknown one falls back to its category. A nil def is an empty slot.
local PASSIVE_LOOK = {
	Damage = { Color3.fromRGB(190, 80, 70), "⚔" }, Defense = { Color3.fromRGB(80, 120, 190), "🛡" },
	Healing = { Color3.fromRGB(80, 170, 110), "✚" }, Gold = { Color3.fromRGB(200, 165, 60), "💰" },
	XP = { Color3.fromRGB(120, 100, 200), "★" }, Rarity = { Color3.fromRGB(190, 110, 170), "✨" },
}
function Icons.Passive(parent, def, props)
	local look = (def and lookOf(Looks.Passives, def.Id)) or PASSIVE_LOOK[def and def.Category or ""] or { Color3.fromRGB(70, 74, 96), "+" }
	props = withBand(props, def and (def.Class or (Looks.Passives[def.Id] and Looks.Passives[def.Id].Class)))
	local image = def and Looks.Passives[def.Id] and Looks.Passives[def.Id].Image
	if image and not (props and props.Image) then
		props = table.clone(props or {})
		props.Image = image
	end
	return tile(parent, look[1], look[2], if def then Color3.fromRGB(235, 225, 190) else Color3.fromRGB(110, 116, 140), props)
end

-- Pets: a tile tinted by the pet's colour with a glyph for its shape; border = rarity.
local PET_GLYPHS = { Ball = "●", Cat = "🦊", Wisp = "✨", Bunny = "🐰", Bird = "🐦", Turtle = "🐢", Drake = "🐉", Golem = "🗿" }
function Icons.Pet(parent, petId, props)
	local PetConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Pets)
	local def = PetConfig.Defs[petId]
	local look = def and def.Look or { Shape = "Ball", Color = { 120, 120, 130 } }
	local color = Color3.fromRGB(look.Color[1], look.Color[2], look.Color[3])
	-- the pet's own 3D model in the tile (owner 2026-12-01: the glyphs did not look like the pets); glyph if that fails
	local f = tile(parent, color:Lerp(Color3.fromRGB(30, 34, 50), 0.6), "", Kit.rarityColor(def and def.Rarity), props)
	local ok = pcall(function()
		local Models = require(script.Parent.Parent.Battle.Models)
		local vp = Models.PetViewport(f, petId, UDim2.fromScale(0.94, 0.94), UDim2.fromScale(0.03, 0.03))
		vp.ZIndex = 1
		if props and props.Locked then
			vp.ImageTransparency = 0.55
		end
	end)
	if not ok then
		local label = f:FindFirstChildOfClass("TextLabel")
		if label then
			label.Text = PET_GLYPHS[look.Shape] or "●"
		end
	end
	return f
end

-- Pet skills: bordered by the pet's rarity, with the pet's rank as the level badge.
function Icons.PetSkill(parent, petId, props)
	local PetConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Pets)
	local def = PetConfig.Defs[petId]
	local look = def and def.Skill and lookOf(Looks.PetSkills, def.Skill.Name)
	return tile(parent, if look then look[1] else KIND_COLORS.Buff, if look then look[2] else KIND_GLYPHS.Buff, Kit.rarityColor(def and def.Rarity), props)
end

function Icons.Ultimate(parent, def, props)
	local own = def and lookOf(Looks.Ultimates, def.Id)
	return tile(parent, if own then own[1] else KIND_COLORS.Ultimate, if own then own[2] else KIND_GLYPHS.Ultimate, Kit.rarityColor(def and def.Rarity or "Epic"), props)
end

-- a plain helmet drawn from frames: a dome, a face guard with a visor slit, a rim and a small crest
local function drawHelmet(f, rarityColor)
	local steel, dark = Color3.fromRGB(196, 202, 214), Color3.fromRGB(120, 126, 142)
	local function part(x, y, w, h, color, round, z)
		local p = Kit.frame({ Size = UDim2.fromScale(w, h), Position = UDim2.fromScale(x, y), BackgroundColor3 = color, NoCorner = true, ZIndex = z or 2, Parent = f })
		if round then
			Kit.new("UICorner", { CornerRadius = round, Parent = p })
		end
		return p
	end
	part(0.46, 0.07, 0.08, 0.2, rarityColor, UDim.new(0.5, 0), 2) -- crest
	part(0.2, 0.16, 0.6, 0.6, steel, UDim.new(0.5, 0), 2) -- dome
	part(0.2, 0.46, 0.6, 0.32, steel, UDim.new(0.12, 0), 2) -- face guard
	part(0.28, 0.54, 0.44, 0.07, Color3.fromRGB(30, 32, 44), nil, 3) -- visor slit
	part(0.46, 0.62, 0.08, 0.14, dark, nil, 3) -- nose guard
	part(0.15, 0.76, 0.7, 0.07, dark, UDim.new(0.4, 0), 3) -- rim
end

function Icons.Item(parent, item, props)
	local color = Kit.Colors.PanelLight
	local border = if item.SetId then Kit.Colors.Set else Kit.rarityColor(item.Rarity)
	local glyph = SLOT_GLYPHS[item.Slot] or "?"
	if item.Slot == "Weapon" then
		glyph = CLASS_WEAPON_GLYPHS[(props and props.ClassId) or Icons.ClassId or ""] or glyph
	end
	local f = tile(parent, color, glyph, border, props)
	if item.Slot == "Helmet" then
		drawHelmet(f, border)
	end
	return f
end

return Icons
