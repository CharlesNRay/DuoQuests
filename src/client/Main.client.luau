--[[
	Main (LocalScript)
	Location: StarterPlayer > StarterPlayerScripts > Client > Main

	Builds the UI on an reference-size layout (Kit.RefW x Kit.RefH) stretched to fill any screen, keeps a
	copy of the server's state, and redraws after every action or fight.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Kit = require(script.Parent.UI.Kit)
local Hud = require(script.Parent.UI.Hud)
local Screens = require(script.Parent.UI.Screens)
local Shops = require(script.Parent.UI.Shops)
local HeroScreen = require(script.Parent.UI.HeroScreen)
local MapScreen = require(script.Parent.UI.MapScreen)
local SkillsScreen = require(script.Parent.UI.SkillsScreen)
local LiveLog = require(script.Parent.UI.LiveLog)
Screens.Skills = SkillsScreen.Skills
Screens.Merchant = Shops.Merchant
Screens.Blacksmith = Shops.Blacksmith
Screens.Trainer = Shops.Trainer
Screens.PetStore = Shops.PetStore
Screens.RuneCarver = Shops.RuneCarver
Screens.Hero = HeroScreen.Hero
Screens.Map = MapScreen.Map
Screens.Quests = require(script.Parent.UI.QuestScreen).Quests
Screens.Battle = require(script.Parent.UI.BattleScreen).Battle
Screens.Guild = require(script.Parent.UI.GuildScreen).Guild
Screens.Premium = require(script.Parent.UI.PremiumScreen).Premium
Screens.Season = require(script.Parent.UI.SeasonScreen).Season
Screens.Cosmetics = require(script.Parent.UI.CosmeticsScreen).Cosmetics
Screens.Dev = require(script.Parent.UI.DevScreen).Dev
Screens.Codes = require(script.Parent.UI.CodesScreen).Codes
Screens.Store = require(script.Parent.UI.StoreScreen).Store
-- (2026-12-15, owner) the gold Market left the (Robux) Store: it is the Daily Store, its own stall on the plaza
Screens.DailyStore = require(script.Parent.UI.MarketScreen).Market
Screens.Character = require(script.Parent.UI.CharacterScreen).Character
local CosmeticsVisuals = require(script.Parent.Battle.CosmeticsVisuals)
CosmeticsVisuals.Init()
local World = require(Shared.World)
local Zones = require(Shared.Zones)
local Arenas = require(script.Parent.Battle.Arenas)
local Replay = require(script.Parent.Battle.Replay)
local Hub = require(script.Parent.Battle.Hub)
local Town = require(script.Parent.Battle.Town)
local Sound = require(script.Parent.Sound)
local Celebrate = require(script.Parent.UI.Celebrate)
local Tips = require(script.Parent.UI.Tips)
local WelcomeBack = require(script.Parent.UI.WelcomeBack)
local ActivitiesShared = require(Shared:WaitForChild("Activities"))
local FishingGame = require(script.Parent.UI.FishingGame)
local StagesModule = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Stages"))
local AbilitiesConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Abilities"))
local BossArena = require(script.Parent.Battle.BossArena)
local RunCards = require(script.Parent.UI.RunCards)
local PetFollower = require(script.Parent.Battle.PetFollower)
local BattleCamera = require(script.Parent.Battle.BattleCamera)
local ZoneLighting = require(script.Parent.Battle.ZoneLighting)
local StressTest = require(script.Parent.Battle.StressTest)

local folder = ReplicatedStorage:WaitForChild(Remotes.FolderName)
local api = folder:WaitForChild(Remotes.Api)
local push = folder:WaitForChild(Remotes.Push)

local StarterGui = game:GetService("StarterGui")
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false) -- we have our own rankings
end)
-- the class weapon is only a cosmetic: keep Roblox's hotbar (which would list it over our HUD) off
task.spawn(function()
	for _ = 1, 20 do
		if pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		end) then
			break
		end
		task.wait(0.5)
	end
end)

-- The UI fills the whole screen (below Roblox's top bar). A UIScale sizes everything for the
-- screen, and the root is stretched by the inverse so the edges really are the screen edges.
local gui = Kit.new("ScreenGui", { Name = "IdlePartyUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = false, Parent = Players.LocalPlayer:WaitForChild("PlayerGui") })
local root = Kit.new("Frame", { Name = "Root", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui })
local scale = Kit.new("UIScale", { Parent = root })
local hudScale = 1 -- the player's "HUD size" setting (Settings screen): scales the HUD only (hud:SetScale), not the panels
local function fit()
	local view = gui.AbsoluteSize
	local s = math.max(0.5, math.min(view.X / Kit.RefW, view.Y / Kit.RefH))
	scale.Scale = s
	root.Size = UDim2.fromOffset(view.X / s, view.Y / s)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
fit()
Kit.SetupTooltips(root, scale)

local hud = Hud.new(root)
local state
-- the combat log grows and shrinks with the HUD size setting too (it sits under the HUD's corner buttons)
local logLayer = Kit.frame({ Name = "LogLayer", Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, NoCorner = true, Parent = root })
local logScale = Kit.new("UIScale", { Scale = 1, Parent = logLayer })
local liveLog = LiveLog.new(logLayer, Screens.BuildLog, Screens.DamageMeter)
-- touch screens: where the log may stand, top and bottom in its own units (LiveLog:SetOpen)
liveLog.Area = function()
	local unit = math.max(0.01, scale.Scale * hudScale)
	local from = hud.Rails.mini
	if hud.BuffRow.Visible and #hud.BuffChips > 0 then
		from = hud.BuffRow -- running boosts sit under the buttons
	end
	if hud.Watching.Visible then -- the buttons are away: under the stage card, its timer and its tide note
		from = if hud.TideChip.Visible then hud.TideChip else hud.Fight
	end
	local top = from.AbsolutePosition.Y + from.AbsoluteSize.Y - root.AbsolutePosition.Y
	local view = gui.AbsoluteSize
	-- Roblox's jump button starts 90 pixels above the bottom on a phone, 210 on a tablet
	local jump = if math.min(view.X, view.Y) <= 500 then 90 else 210
	return top / unit + 4, (view.Y - jump) / unit - 6
end
if Kit.Touch then -- these move with the HUD size, the screen and watching: the log follows
	for _, part in ipairs({ hud.Rails.mini, hud.Fight, hud.TideChip }) do
		for _, property in ipairs({ "AbsolutePosition", "AbsoluteSize" }) do
			part:GetPropertyChangedSignal(property):Connect(function()
				liveLog:SetOpen(liveLog.Open)
			end)
		end
	end
	hud.Watching:GetPropertyChangedSignal("Visible"):Connect(function()
		liveLog:SetOpen(liveLog.Open)
	end)
end
local fighting = false
local arenas = Arenas.new(Players.LocalPlayer.UserId)

local stopWatching -- defined below; the Plaza button needs it
-- Teleports: "Home" stands you in front of your own arena (facing it); "Plaza" goes back to the fountain.
local function teleport(cframe)
	local character = Players.LocalPlayer.Character
	if character then
		character:PivotTo(cframe)
	end
end
local function goHome()
	local mine = arenas:MySlot()
	if not mine then
		return
	end
	local origin = arenas:OriginOf(mine) -- the lot's CFrame: its front (+Z) faces the plaza
	local spot = origin:PointToWorldSpace(Vector3.new(0, 4, 40))
	teleport(CFrame.lookAt(spot, Vector3.new(origin.X, spot.Y, origin.Z)))
end
local function goPlaza()
	local x, y, z = World.SpawnPosition()
	teleport(CFrame.lookAt(Vector3.new(x, y + 2, z), Vector3.new(World.PLAZA.X, y + 2, World.PLAZA.Z)))
end

-- Take the world snapshot: build/refresh every party's arena and aim the battle
-- camera at ours. The first time we know our slot we place the character.
local current, extra, call, body -- set below; declared here so the world callbacks can see them
local lastDrawn -- which panel was drawn last (so a redraw can keep its scroll position)
extra = {}
local lastWorld
local lastMapKey
local mapPinKey = function(snapshot)
	local parts = {}
	for _, party in ipairs(snapshot.Parties or {}) do
		table.insert(parts, party.Slot .. ":" .. (party.Stage or 0) .. ":" .. #(party.Members or {}))
	end
	return table.concat(parts, ",")
end
local watchingSlot = nil -- the lot whose fight the battle view shows (set by watch below; declared early for applyWorld)
local function applyWorld(snapshot)
	local applyStart = os.clock()
	lastWorld = snapshot
	extra.World = snapshot
	snapshot = StressTest.Merge(snapshot) -- Studio stress test: fake parties on the free lots (nil effect otherwise)
	arenas:Apply(snapshot)
	local mine = arenas:MySlot()
	-- keep the camera on your lot, unless you are watching someone else's fight (every world update used to pull the
	-- battle view back to your own fight a few seconds after you started watching another party)
	if mine and (watchingSlot == nil or watchingSlot == mine) then
		BattleCamera.SetTarget(arenas:OriginOf(mine))
	end
	local taken = {}
	for _, party in ipairs(snapshot.Parties or {}) do
		taken[party.Slot] = true
	end
	Hub.SetLots(taken)
	StressTest.Note(os.clock() - applyStart)
	-- keep the map's player pins current without redrawing it every few seconds for nothing
	local key = mapPinKey(snapshot)
	if key ~= lastMapKey then
		lastMapKey = key
		if current == "Map" and state then
			Screens.Map(body, state, call, extra)
		end
	end
end

local function refreshWorld()
	local ok, snapshot = api:InvokeServer("GetWorld")
	if ok and snapshot then
		applyWorld(snapshot)
	end
end

local function syncWorld()
	-- arenas follow the server's world snapshots; nothing to do per redraw
end
-- current: name of the open panel, or nil

-- every screen can pick its own panel size (reference units); the rest use the default
local PANEL_DEFAULT = Vector2.new(500, 286)
local PANEL_SIZES = {
	Map = Vector2.new(640, 298), Hero = Vector2.new(766, 392), Skills = Vector2.new(660, 344),
	Merchant = Vector2.new(560, 320), DailyStore = Vector2.new(640, 330), Blacksmith = Vector2.new(540, 292), Trainer = Vector2.new(540, 330), PetStore = Vector2.new(560, 330), RuneCarver = Vector2.new(640, 392), Wish = Vector2.new(640, 392), Store = Vector2.new(640, 336), Boss = Vector2.new(640, 310), Battle = Vector2.new(640, 330), Quests = Vector2.new(640, 330), Premium = Vector2.new(640, 330), Season = Vector2.new(640, 330), Cosmetics = Vector2.new(640, 330), Codes = Vector2.new(540, 300), Character = Vector2.new(640, 340), Guild = Vector2.new(720, 340), Dev = Vector2.new(640, 330), Party = Vector2.new(700, 330), Bag = Vector2.new(640, 330), BagPanel = Vector2.new(640, 330), Errands = Vector2.new(620, 330), Settings = Vector2.new(620, 392), Feedback = Vector2.new(640, 340), Talents = Vector2.new(660, 392), Collection = Vector2.new(660, 392), Dummy = Vector2.new(600, 300), Spar = Vector2.new(620, 330), Mercenary = Vector2.new(700, 340),
}
local SHOP_NPC = { Merchant = "Merchant", Blacksmith = "Blacksmith", Trainer = "Trainer", PetStore = "PetStore", RuneCarver = "RuneCarver", Wish = "Tree" }
local panel = Kit.frame({ Name = "Panel", Size = UDim2.new(0, 500, 0, 286), Position = UDim2.new(0.5, -250, 0, 42), BackgroundColor3 = Kit.Colors.Bg, Visible = false, ZIndex = 5, Parent = root })
Kit.new("UIStroke", { Color = Color3.fromRGB(12, 14, 24), Thickness = 2.5, Parent = panel })
Kit.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(196, 200, 220)), Rotation = 90, Parent = panel })
do -- header ribbon with a gold underline
	local header = Kit.frame({ Size = UDim2.new(1, 0, 0, 42), BackgroundColor3 = Color3.fromRGB(58, 66, 112), ZIndex = 1, Parent = panel })
	Kit.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 156, 190)), Rotation = 90, Parent = header })
	Kit.frame({ Size = UDim2.new(1, -4, 0, 2), Position = UDim2.fromOffset(2, 42), BackgroundColor3 = Color3.fromRGB(255, 196, 70), BackgroundTransparency = 0.25, ZIndex = 1, Parent = panel })
end
body = Kit.new("Frame", { Size = UDim2.new(1, -16, 1, -62), Position = UDim2.fromOffset(8, 50), BackgroundTransparency = 1, Parent = panel })
local title = Kit.label({ Size = UDim2.new(1, -70, 0, 36), Position = UDim2.fromOffset(14, 3), Text = "", TextSize = 20, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.5, Parent = panel })
local closeBtn = Kit.button({ Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -40, 0, 5), Text = "X", TextSize = 16, BackgroundColor3 = Color3.fromRGB(205, 72, 72), Parent = panel }, function()
	current = nil
	lastDrawn = nil
	panel.Visible = false
	Kit.HideTip()
end)
closeBtn.UICorner.CornerRadius = UDim.new(0, 16)
if Kit.Touch then
	-- Roblox draws its jump button and stick over the page: they covered Equip and the gear lock (iPhone 7, 2026-12-08)
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		game:GetService("GuiService").TouchControlsEnabled = not panel.Visible
	end)
	require(script.Parent.UI.TouchPrompts).Start()
end

-- guild screens read through here (no redraw), actions go through call()
function extra.Raw(action, ...)
	local ok, data = api:InvokeServer(action, ...)
	if not ok then
		task.wait(0.3)
		ok, data = api:InvokeServer(action, ...)
	end
	return ok, data
end
function extra.RefreshGuild()
	local ok, data = extra.Raw("GuildState")
	if ok and data then
		extra.Guild = data
	end
end

function extra.RefreshBoss()
	local ok, data = api:InvokeServer("BossState")
	if not ok then
		task.wait(0.3) -- the server rate-limits calls made back to back
		ok, data = api:InvokeServer("BossState")
	end
	if ok and data then
		extra.Boss = data
		extra.BossAt = os.clock()
	end
end

local offerPopup = nil
local menu -- the main menu (built below)
local tutorial -- the guided first session (built below)
local open -- defined below; the pop-up's shop button needs it
-- Red dots for the Hero page (owner 2026-12-06: a dot that leads all the way to the thing): which Hero tabs have
-- something waiting. Pets: a rank up ready or a pet new this visit (extra.NewPets, cleared when its card is opened).
local seenPets -- [petId] = true: pets owned when this visit started or already looked at
local function heroDots(st)
	local p = st.Player
	local dots = {}
	local gear = p.Gear
	if gear and gear.Inventory and gear.Equipped then
		for _, item in ipairs(gear.Inventory) do
			local okCmp, cmp = pcall(Tips.Compare, item, gear)
			if okCmp and cmp and cmp.Verdict == "Up" then
				dots.Gear = true
				break
			end
		end
	end
	if p.PetGear and p.PetGear.Ready then
		dots.Pets = true -- pet gear to wear (owner 2026-12-13: it was hard to find)
	end
	extra.NewPets = extra.NewPets or {}
	local firstLook = seenPets == nil
	seenPets = seenPets or {}
	for _, pet in ipairs(p.Pets or {}) do
		if pet.Owned then
			if firstLook then
				seenPets[pet.Id] = true
			elseif not seenPets[pet.Id] then
				seenPets[pet.Id] = true
				extra.NewPets[pet.Id] = true
			end
			if (pet.Rank or 1) < (pet.MaxRank or 1) and (pet.Copies or 0) >= (pet.RankCost or 1) then
				dots.Pets = true
			end
		else
			seenPets[pet.Id], extra.NewPets[pet.Id] = nil, nil -- gone (test cheat): new again when it comes back
		end
	end
	if next(extra.NewPets) then
		dots.Pets = true
	end
	dots.Skills = (p.SkillPicks or 0) > 0 or p.SkillReady == true
	dots.Talents = p.Talents ~= nil and p.Talents.Open and (p.Talents.Free or 0) > 0
	local para = p.ParagonInfo
	dots.Ascension = para ~= nil and para.Open and ((para.Free or 0) > 0 or (para.OpenPicks or 0) > 0)
	dots.Path = #(p.SubclassChoices or {}) > 0
	return dots
end
local function redraw()
	if not state then return end
	extra.State = state
	hud:Render(state)
	if state.Player.Cosmetics then
		CosmeticsVisuals.SetKill(state.Player.Cosmetics.Equipped.Kill)
	end
	-- a pop-up offer (the Subclass Pack at the subclass level) shows once, until the player closes it
	if state.Player.PremiumOffer == nil then
		-- the offer is gone (bought, closed, or another character is played now): take the pop-up down too
		-- (seen 2026-11-28: a level 1 character showed the deleted level 31 Mage's Subclass Pack pop-up)
		if offerPopup then
			pcall(function()
				offerPopup:Destroy()
			end)
		end
		offerPopup = nil
	elseif offerPopup == nil then
		offerPopup = require(script.Parent.UI.PremiumScreen).Popup(root, state, call, function(tab)
			extra.PremiumTab = tab
			extra.PremiumMsg = nil
			extra.StoreTab = "Premium"
			open("Store", "Store", true)
		end)
	end
	if menu and menu.Visible then
		menu:Render(state)
	end
	Hub.SetDailyReady(state.Player.Daily ~= nil and state.Player.Daily.CanClaim == true)
	Town.SetErrands(state.Player.Errands)
	Town.SetRelics(state.Player.Relics and state.Player.Relics.Found)
	-- expeditions: a sign over the Expedition Camp and a dot on the Battle button while one waits to be collected
	extra.Expedition = state.Player.Activities and state.Player.Activities.Expedition
	if extra.UpdateExpeditionReady then
		extra.UpdateExpeditionReady()
	end
	-- welcome back: what the party earned while you were away, and what is waiting (once per login, after the menu)
	if extra.CheckWelcome then
		extra.CheckWelcome()
	end
	-- sound settings come from the account once; after that the Settings screen owns them
	if not extra.SoundApplied then
		extra.SoundApplied = true
		Sound.Apply(state.Player.Settings)
		if state.Player.Settings and state.Player.Settings.HideBattleCard then
			arenas:SetCardHidden(true)
		end
		if state.Player.Settings and state.Player.Settings.HideErrands then
			Town.SetErrandsHidden(true)
		end
		Replay.HideAllyNumbers = state.Player.Settings ~= nil and state.Player.Settings.HideAllyNumbers == true
		Replay.HidePetNumbers = state.Player.Settings ~= nil and state.Player.Settings.HidePetNumbers == true
		local saved = state.Player.Settings and tonumber(state.Player.Settings.HudScale)
		if saved and extra.SetHudScale then
			extra.SetHudScale(saved)
		elseif Kit.Touch and extra.SetHudScale then
			extra.SetHudScale(1.2) -- phones and tablets start with a bigger HUD (Settings > HUD size changes it)
		end
	end
	-- level up: a big card, sparkles and a fanfare, wherever the player is
	local level = state.Player.Level
	if extra.LastLevel and level and level > extra.LastLevel then
		Sound.Play("LevelUp")
		Celebrate.Sparkle()
		-- talent points come from level 30 (class talent trees, Config/TalentTrees OpenLevel)
		local openAt = (state.Player.Talents and state.Player.Talents.OpenLevel) or 30
		local gained = math.max(0, level - math.max(extra.LastLevel, openAt - 1))
		local sub = if gained > 0 then ("+%d talent point%s to spend - open Hero > Talents"):format(gained, if gained == 1 then "" else "s") elseif level < openAt then ("Talent trees open at level %d"):format(openAt) else "Stronger!"
		Celebrate.Show(root, ("LEVEL %d!"):format(level), sub, Color3.fromRGB(255, 214, 90))
	end
	extra.LastLevel = level
	-- Paragon level up (past the level cap, Shared/Paragon): a smaller gold card
	local paragon = state.Player.Paragon
	if extra.LastParagon and paragon and paragon > extra.LastParagon then
		Sound.Play("LevelUp")
		local got = paragon - extra.LastParagon
		Celebrate.Show(root, ("ASCENSION %d!"):format(paragon), ("+%d Ascension point%s - open Hero > Ascension"):format(got, if got == 1 then "" else "s"), Color3.fromRGB(242, 193, 78))
	end
	extra.LastParagon = paragon
	-- one red dot on the Hero button for everything on the Hero page (its tabs carry their own dots)
	require(script.Parent.UI.Icons).SetClass(state.Player.ClassId) -- gear icons: the weapon follows the class
	local dots = heroDots(state)
	extra.HeroDots = dots
	hud:SetBadge("Hero", next(dots) ~= nil and (dots.Gear or dots.Pets or dots.Skills or dots.Talents or dots.Ascension or dots.Path) == true)
	if extra.RenderErrandTracker then
		extra.RenderErrandTracker(state.Player.Errands)
	end
	syncWorld()
	if current then
		if (current == "Boss" or current == "Battle") and extra.Boss == nil then
			extra.RefreshBoss()
		end
		if current == "Guild" and extra.Guild == nil then
			extra.RefreshGuild()
		end
		-- the player is typing in this panel (a guild name, a code, a chat line): a redraw would rebuild the box and
		-- throw the typing away, so wait; the next update (or the action they send) redraws it
		local focused = game:GetService("UserInputService"):GetFocusedTextBox()
		local typing = focused ~= nil and lastDrawn == current and focused:IsDescendantOf(body)
		-- redrawing a panel (after an upgrade, say) must not throw the player back to the top of its lists
		local saved
		if typing then
			-- skip this redraw
		elseif lastDrawn == current and not extra.SkillsScrollTop then
			saved = {}
			for _, d in ipairs(body:GetDescendants()) do
				if d:IsA("ScrollingFrame") then
					table.insert(saved, d.CanvasPosition)
				end
			end
		end
		if not typing then
			if lastDrawn ~= current then
				Kit.ScrollReset = true -- a different panel starts at the top
			end
			lastDrawn = current
			Screens[current](body, state, call, extra)
			extra.SkillsScrollTop = nil
		end
		if saved and #saved > 0 then
			local frames = {}
			for _, d in ipairs(body:GetDescendants()) do
				if d:IsA("ScrollingFrame") then
					table.insert(frames, d)
				end
			end
			local function restore()
				for i, frame in ipairs(frames) do
					if saved[i] and frame.Parent then
						frame.CanvasPosition = saved[i]
					end
				end
			end
			restore()
			-- the canvas size updates a frame later (AutomaticCanvasSize), so set it again once it has grown
			task.defer(restore)
			task.delay(0.05, restore)
		end
	end
end

local QUIET_ACTIONS = { SendFeedback = true, PlaytestRead = true, ChooseClass = true, MakeCharacter = true, PlayCharacter = true, CreateCharacter = true, RenameCharacter = true, UpdateCharacter = true, PartySocial = true } -- PartySocial: the Find & invite list says it could not load
-- feedback for claiming, buying and upgrading (2026-11-23, owner: "a sound effect or special effect when claiming things")
local CLAIM_FX = {
	ClaimDaily = "claim", ClaimQuest = "claim", ClaimWeeklyQuest = "claim", ClaimPass = "claim", ClaimStage = "claim",
	ExpeditionCollect = "claim", GuildClaimMission = "claim", GuildRaidClaim = "claim", Gift = "claim",
	ClaimQuestBonus = "big", ClaimWeeklyBonus = "big", ClaimAllStages = "big", BossClaim = "big", BossClaimWorld = "big", ClaimSeasonRewards = "big", RedeemCode = "big", BossHatch = "big",
	MarketBuy = "buy", BuyConsumable = "buy", BuyPetEgg = "buy", BuyPetGearCrate = "buy", BuyRunePouch = "buy", BuyCosmetic = "buy", BuyCosmeticBundle = "buy", BuyPremium = "buy", BuyPetWithShards = "buy",
	MercHire = "buy", MercQuality = "upgrade", MercFeed = "upgrade", MercRank = "power", PartyUseMercs = "claim",
	UpgradeGear = "upgrade", CarveRune = "upgrade", UpgradeBag = "upgrade", GuildBuy = "upgrade",
	LevelSlot = "power", RankUpSkill = "power", LevelUpSkill = "power", RankUpPet = "power", UpgradeSkill = "power", LevelPassiveSlot = "power", ConsumeSkillCopies = "power",
	SpendTalent = "power", AutoTalents = "power", SpendParagon = "power", AutoParagon = "power", UseConsumable = "power", UnlockSkillWithPick = "power", ChooseSubclass = "big",
}
local FX_LOOKS = {
	claim = { Sounds = { "Coins", "Reward" }, Color = Color3.fromRGB(255, 214, 90), Count = 14 },
	big = { Sounds = { "Coins", "Errand" }, Color = Color3.fromRGB(255, 214, 90), Count = 24, Sparkle = true },
	buy = { Sounds = { "Purchase" }, Color = Color3.fromRGB(120, 230, 140), Count = 10 },
	upgrade = { Sounds = { "Upgrade", "Reward" }, Color = Color3.fromRGB(255, 150, 70), Count = 16 },
	power = { Sounds = { "PowerUp" }, Color = Color3.fromRGB(130, 190, 255), Count = 14 },
}
-- plain words for common refusal codes (anything else shows the code)
local FRIENDLY = {
	NoPoints = "No talent points left.",
	Needed = "Talents further down need this point.",
	NoRank = "No points in that talent.",
	MaxRank = "Already at max rank.",
	Locked = "Not open yet.",
	-- mercenaries
	TooFar = "Step up to the Mercenary Captain in the Combat Arena.",
	RosterFull = "Your roster is full: dismiss someone first.",
	NotEnoughGold = "Not enough gold.",
	AtCap = "Already at max quality.",
	NotYourMerc = "Only the player whose mercenaries fill the seats edits them.",
	AlreadyYours = "Your mercenaries already fill the free seats.",
	Cooldown = "Wait a moment before switching mercenaries again.",
}
function call(action, ...)
	local ok, data = api:InvokeServer(action, ...)
	if action == "CreateCode" and ok then
		extra.Code = data
	end
	if not ok then
		warn("[IdlePartyQuest] " .. action .. " failed: " .. tostring(data))
		if QUIET_ACTIONS[action] then
			return ok, data -- the screen shows its own message
		end
		Kit.label({ Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 1, -20), Text = FRIENDLY[tostring(data)] or ("Could not do that: " .. tostring(data)), TextColor3 = Kit.Colors.Bad, Parent = body })
	else
		-- something claimed, bought or upgraded: a sound and a burst of stars where you clicked
		local fx = CLAIM_FX[action]
		if fx then
			local look = FX_LOOKS[fx]
			for _, name in ipairs(look.Sounds) do
				Sound.Play(name)
			end
			Celebrate.Burst(look.Color, look.Count)
			if look.Sparkle then
				Celebrate.Sparkle(look.Color)
			end
		end
		-- the server rate-limits back-to-back calls (0.1s), so a refresh sent right after an action can be
		-- refused: retry shortly instead of leaving the screen stale
		local fresh, newState
		for attempt = 1, 4 do
			fresh, newState = api:InvokeServer("GetState")
			if fresh then
				break
			end
			task.wait(0.12 * attempt)
		end
		if fresh then state = newState end
		redraw()
		if action == "Wish" and (...) == "Pet" and tutorial then
			tutorial:Opened("PetWish") -- after the refresh
		end
	end
	return ok, data
end

-- Centre the panel, slid up so the menu dock stays visible. While the tutorial card is out on the left, push the panel
-- right so the card does not cover it. Where both do not fit (a 16:9 screen is 860 wide) the card steps aside and the
-- step shows in the panel's title bar instead (tutorial.Crowded).
local TUTORIAL_CARD_RIGHT = 8 + 340 + 8 -- card x + width (Tutorial.luau WIDTH) + gap, in root units
local function placePanel()
	local w, h = panel.Size.X.Offset, panel.Size.Y.Offset
	local y = if h > 290 then 2 else 6
	local rootW = root.Size.X.Offset
	local left = rootW / 2 - w / 2
	if tutorial and tutorial.Shown and left < TUTORIAL_CARD_RIGHT and rootW - w - 8 >= TUTORIAL_CARD_RIGHT then
		left = TUTORIAL_CARD_RIGHT
	end
	panel.Position = UDim2.fromOffset(left, y)
end

function open(name, label, keep)
	if current == name and panel.Visible and not keep then
		current = nil
		lastDrawn = nil
		panel.Visible = false
		Kit.HideTip()
		return
	end
	current = name
	lastDrawn = nil
	if tutorial then
		tutorial:Opened(name)
		if name == "Hero" then
			tutorial:Opened(extra.HeroPage or "Hero") -- Hero opens on its last tab: that tab counts as opened too
		end
	end
	title.Text = label
	local size = PANEL_SIZES[name] or PANEL_DEFAULT
	panel.Size = UDim2.fromOffset(size.X, size.Y)
	placePanel()
	if not panel.Visible then
		Sound.Play("Open")
	end
	panel.Visible = true
	redraw()
end

local function inspect(userId)
	if userId <= 0 then
		return -- the starter ghost has no profile to show
	end
	if userId == Players.LocalPlayer.UserId then
		open("Party", "Party")
		return
	end
	local ok, info = api:InvokeServer("Inspect", userId)
	if ok and info then
		extra.Inspect = info
		open("Inspect", info.Name)
	end
end
arenas.OnInspect = inspect
arenas.OnBanner = function(text, color)
	hud:ShowBanner(text, color)
end
arenas.OnBossBar = function(what, name, frac, won)
	if BossArena.IsActive() then -- a world / season fight is on screen with its own bar: no second one from the home lot
		hud.BossView:Hide()
		return
	end
	hud:BossBar(what, name, frac, won)
end

-- other players' avatars can be clicked too
local function wireCharacter(player, character)
	if player == Players.LocalPlayer then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root and root:FindFirstChildOfClass("ClickDetector") == nil then
		local detector = Instance.new("ClickDetector")
		detector.MaxActivationDistance = 60
		detector.Parent = root
		detector.MouseClick:Connect(function()
			inspect(player.UserId)
		end)
	end
end
local function wirePlayer(player)
	if player.Character then
		task.spawn(wireCharacter, player, player.Character)
	end
	player.CharacterAdded:Connect(function(character)
		wireCharacter(player, character)
	end)
end
for _, player in ipairs(Players:GetPlayers()) do
	wirePlayer(player)
end
Players.PlayerAdded:Connect(wirePlayer)

local function showBoard(categoryId, keep)
	extra.BoardCategory = categoryId
	local ok, data = api:InvokeServer("GetLeaderboard", categoryId)
	extra.Board = if ok then data else nil
	open("Ranks", "Leaderboards", keep)
end
local function showSeason(keep)
	local ok, data = api:InvokeServer("GetSeasonRewards")
	extra.SeasonData = if ok then data else nil
	open("Season", "Season Rewards", keep)
end
PetFollower.new(function()
	local p = state and state.Player
	local ids = {}
	if p and p.ActivePet then
		table.insert(ids, p.ActivePet)
	end
	if p and p.SecondPet and p.SecondPet ~= p.ActivePet then
		table.insert(ids, p.SecondPet) -- VIP second pet: walks on your other side (PetFollower)
	end
	return ids
end)
extra.OpenPanel = function(name, label)
	open(name, label, true)
end
extra.RefreshSeason = function()
	showSeason(true)
end
-- Studio stress test (Test cheats): fill the free lots with fake parties replaying your latest fight
extra.Stress = function(n)
	if not RunService:IsStudio() then
		return false, "Studio only"
	end
	if n <= 0 then
		StressTest.Stop()
		return true, "stopped"
	end
	return StressTest.Start(n, {
		Arenas = arenas, UserId = Players.LocalPlayer.UserId, ApplyWorld = applyWorld,
		GetWorld = function() return lastWorld end,
		GetFight = function() return extra.LastFight end,
	})
end
extra.StressLine = function()
	return StressTest.Last
end
extra.OpenSeason = function()
	extra.SeasonMsg = nil
	showSeason()
end
extra.ShowBoard = function(categoryId)
	showBoard(categoryId, true)
end
hud.OnMap = function() open("Map", "World Map") end
hud.OnAdvance = function() call("Advance") end
hud.OnPartner = function(index)
	-- a teammate on the HUD opens their card on the Party screen (the Hero page shows only your own hero)
	extra.PartyMate = index or 1
	extra.PartySlot = 1
	extra.PartyPane = "Skills"
	open("Party", "Party", true)
end
hud.OnParty = function() open("Party", "Party", true) end
hud:AddButton("Hero", "dock", "🧙", "Hero", function() open("Hero", "Hero") end)
hud:AddButton("Party", "dock", "👥", "Party", function() open("Party", "Party") end)
Screens.Talents = require(script.Parent.UI.TalentScreen).Talents
Screens.Ascension = require(script.Parent.UI.AscensionScreen).Ascension
Screens.Path = require(script.Parent.UI.PathScreen).Path
-- Hero > Gear: the bag's gear view (worn pieces + drops) without the Stash tab
Screens.HeroGear = function(body, st, cl, ex)
	ex.BagTab, ex.BagOnly = "Gear", "Gear"
	Screens.Bag(body, st, cl, ex)
end
-- the Bag dock button: consumables only (Stash)
Screens.BagPanel = function(body, st, cl, ex)
	ex.BagTab, ex.BagOnly = "Stash", "Stash"
	Screens.Bag(body, st, cl, ex)
end
-- The Hero page (owner 2026-12-06): everything that shapes this hero in one place. Tabs down the left, each the full
-- screen. Skills, Pets and Talents left the dock for it (owner 2026-12-06); the Bag keeps consumables (Stash).
local HERO_PAGES = {
	{ "Hero", "🧙 Hero" }, { "Gear", "⚔️ Gear" }, { "Pets", "🐱 Pets" }, { "Skills", "📘 Skills" },
	{ "Talents", "✨ Talents" }, { "Ascension", "⭐ Ascension" }, { "Path", "🧭 Path" },
}
-- open the Store on the Premium shop (the Wishing Tree's "Buy" button)
function extra.OpenPremiumShop()
	extra.PremiumTab = "Shop"
	extra.PremiumMsg = nil
	extra.StoreTab = "Premium"
	open("Store", "Store", true)
end
-- open the Hero page at one of its tabs (tutorial, level-up cards, a "path waiting" hint)
function extra.OpenHero(page)
	extra.HeroPage = page
	open("Hero", "Hero", true)
	lastDrawn = nil
	redraw()
end
Screens.Hero = function(body, st, cl, ex)
	Kit.clear(body)
	local page = ex.HeroPage or "Hero"
	local dots = ex.HeroDots or {}
	local strip = Kit.frame({ Size = UDim2.new(0, 96, 1, 0), BackgroundTransparency = 1, NoCorner = true, Parent = body })
	for i, entry in ipairs(HERO_PAGES) do
		local on = entry[1] == page
		local b = Kit.button({ Size = UDim2.new(1, -6, 0, 38), Position = UDim2.fromOffset(0, (i - 1) * 43), Text = entry[2], TextSize = 13,
			BackgroundColor3 = if on then Kit.Colors.Accent else Kit.Colors.Panel, TextColor3 = if on then Color3.fromRGB(30, 24, 10) else Kit.Colors.Text, Parent = strip }, function()
			if tutorial then
				tutorial:Opened(entry[1]) -- also when this tab is already open (a tutorial step may start while it is)
			end
			if ex.HeroPage ~= entry[1] then
				ex.HeroPage = entry[1]
				lastDrawn = nil -- a new page: do not carry the old page's scroll positions over
				redraw()
			end
		end)
		ex.HeroTabs = ex.HeroTabs or {}
		ex.HeroTabs[entry[1]] = b -- the tutorial points at these
		if dots[entry[1]] then
			Kit.frame({ Size = UDim2.fromOffset(10, 10), Position = UDim2.new(1, -8, 0, -2), BackgroundColor3 = Kit.Colors.Bad, ZIndex = 4, Parent = b })
		end
	end
	local content = Kit.frame({ Size = UDim2.new(1, -100, 1, 0), Position = UDim2.fromOffset(100, 0), BackgroundTransparency = 1, NoCorner = true, Parent = body })
	local draw = if page == "Hero" then HeroScreen.Hero elseif page == "Gear" then Screens.HeroGear else Screens[page]
	draw(content, st, cl, ex)
end
-- the permanent collections (bestiary and class mastery), kept every season
hud:AddButton("Collection", "dock", "🏅", "Collection", function() open("Collection", "Collection") end)
Screens.Collection = require(script.Parent.UI.CollectionScreen).Collection

-- Studio only: one test panel with every cheat (levels, stages, gold, items, pets, dailies, world boss, premium).
if RunService:IsStudio() then
	hud:AddButton("Dev", "mini", "🧪", "Test cheats (Studio only)", function() open("Dev", "Test cheats") end)
end

hud:AddButton("Bag", "dock", "🎒", "Bag", function()
	open("BagPanel", "Bag") -- gear lives on Hero > Gear since 2026-12-06; the Bag is consumables
end)

-- the plaza: boards, chest and the two shop NPCs open the same screens as the dock
local function shopOpen(name, label)
	-- server checks the distance too; the prompt is only 14 studs wide, so this is just the screen
	open(name, label, true)
end
Hub.Build({
	Map = function() open("Map", "World Map", true) end,
	Ranks = function() showBoard(extra.BoardCategory or "Points") end,
	Season = function() extra.OpenSeason() end,
	Daily = function() open("Daily", "Daily Login", true) end,
	Merchant = function()
		extra.MerchantMode = nil -- the shopkeeper asks: Buy or Sell?
		shopOpen("Merchant", "Merchant")
	end,
	Blacksmith = function() shopOpen("Blacksmith", "Blacksmith - upgrade gear") end,
	Trainer = function() shopOpen("Trainer", "Skill Trainer - level your skills") end,
	PetStore = function()
		extra.PetStoreMode = nil
		shopOpen("PetStore", "Pet Store")
	end,
	DailyStore = function() open("DailyStore", "Daily Store", true) end,
	RuneCarver = function() shopOpen("RuneCarver", "Rune Carver - carve runes onto gear") end,
	Mercenary = function() extra.OpenMercs("Hire") end,
	Tree = function(bannerId) -- 2026-12-28: the pet eggs; an egg opens on its pets and odds (Inspect), then Hatch
		extra.WishEgg = bannerId
		extra.WishPool = bannerId
		extra.WishResults = nil
		open("Wish", "Pet Eggs", true)
	end,
	Store = function()
		extra.StoreTab = extra.StoreTab or "Premium"
		open("Store", "Premium Store", true)
	end,
})
-- places in and around town that open a screen: Dungeon Gate, Expedition Camp, Guild Board
Town.OnPlace = function(id)
	if id == "DungeonGate" then
		extra.BattleTab = "Dungeons"
		open("Battle", "Dungeons", true)
	elseif id == "ExpeditionCamp" then
		extra.BattleTab = "Expeditions"
		open("Battle", "Expeditions", true)
	elseif id == "GuildBoard" then
		extra.Guild = nil
		open("Guild", "Guild", true)
	elseif id == "Dummy" then
		extra.RunDummy()
	elseif id == "Ring" then
		extra.SparResult = nil
		extra.SparList = nil
		open("Spar", "Sparring Ring", true)
		task.spawn(function()
			local ok, list = api:InvokeServer("SparList")
			extra.SparList = if ok then list else {}
			if current == "Spar" then
				redraw()
			end
		end)
	elseif id == "PetPark" then
		task.spawn(function()
			local ok, data = api:InvokeServer("PetPlay")
			if ok and type(data) == "table" then
				Town.Say("PetPark", "Your pet had a great time! " .. table.concat(data.Lines or {}, ", "))
				Sound.Play("Reward")
				Celebrate.Sparkle(Color3.fromRGB(255, 170, 210))
			else
				Town.Say("PetPark", if data == "DoneToday" then "Your pet is tired out. Come back tomorrow!" elseif data == "NoPet" then "Bring a pet to play! (Pets screen)" else "Come closer to play.")
			end
		end)
	elseif tostring(id):sub(1, 5) == "Relic" then
		task.spawn(function()
			local ok, data = api:InvokeServer("TakeRelic", id)
			if ok and type(data) == "table" then
				Sound.Play(if data.All then "LevelUp" else "Reward")
				Celebrate.Sparkle(Color3.fromRGB(120, 230, 255))
				-- relics hide again every Monday (weekly per account since 2026-12-16): say so on the card
				local lines = table.clone(data.Lines or {})
				table.insert(lines, "(new relics every Monday)")
				Celebrate.Show(root, if data.All then "ALL RELICS FOUND!" else ("RELIC %d / %d"):format(data.Found, data.Total), table.concat(lines, "  "), Color3.fromRGB(120, 230, 255))
				local fresh, newState = api:InvokeServer("GetState")
				if fresh and newState then
					state = newState
					redraw()
				end
			end
		end)
	elseif id == "Pond" then
		FishingGame.Start(root, api, {
			Bobber = Town.Bobber,
			Sound = Sound.Play,
			StillNear = function()
				local character = Players.LocalPlayer.Character
				local r = character and character:FindFirstChild("HumanoidRootPart")
				return r ~= nil and World.NearSpot(r.Position.X, r.Position.Z, "Pond")
			end,
		})
	end
end
-- Mercenaries (docs/MERCENARIES.md): the Mercenary Captain opens the hire board, Party opens the roster.
-- The rows come from handler MercState (not part of GetState); the screen clears extra.Mercs after each action.
Screens.Mercenary = require(script.Parent.UI.MercenaryScreen).Mercenary
local mercsLoading = false
function extra.LoadMercs()
	if mercsLoading then
		return
	end
	mercsLoading = true
	task.spawn(function()
		local ok, data
		for attempt = 1, 4 do
			ok, data = api:InvokeServer("MercState")
			if ok then
				break
			end
			task.wait(0.15 * attempt)
		end
		mercsLoading = false
		if ok and type(data) == "table" then
			extra.Mercs = data
			if current == "Mercenary" then
				redraw()
			end
		end
	end)
end
function extra.OpenMercs(tab)
	extra.MercTab = tab
	extra.MercFeed, extra.MercDismiss = nil, nil
	extra.Mercs = nil
	open("Mercenary", "Mercenaries", true)
end
-- the sparring ring: pick an opponent, the server plays a two-bout duel, the screen shows how it went
Screens.Spar = require(script.Parent.UI.SparScreen).Spar
local sparRunning = false
function extra.RunSpar(key)
	if sparRunning then
		return
	end
	sparRunning = true
	extra.SparResult = { Pending = true }
	redraw()
	local ok, data = api:InvokeServer("SparFight", key)
	sparRunning = false
	if ok and type(data) == "table" then
		extra.SparResult = data
		local fresh, newState = api:InvokeServer("GetState")
		if fresh and newState then
			state = newState
		end
		-- watch the first bout in the arena, then the result card and the Sparring screen with both bouts
		local fight = data.Fight
		data.Fight = nil
		if fight and fight.Roster then
			current, lastDrawn = nil, nil
			panel.Visible = false
			extra.BossMusic = "Duel"
			local started = BossArena.Play({ Roster = fight.Roster, Events = fight.Events, Duration = fight.Duration, Won = data.Won, Label = "Duel vs " .. tostring(data.Opponent), Damage = data.MyDamage }, function()
				if data.Won then
					Celebrate.Burst(Color3.fromRGB(255, 140, 120), 22)
				end
				open("Spar", "Sparring Ring", true)
			end)
			if started then
				return
			end
		end
		Sound.Play(if data.Won then "Victory" else "Defeat")
	else
		extra.SparResult = { Error = if data == "TooFar" then "Step up to the sparring ring first." elseif data == "Busy" then "Catch your breath a moment..." else "Your opponent is gone." }
	end
	if current == "Spar" then
		redraw()
	end
end
-- the training dummy: your party hits it for 20 s on the server, the screen shows each hero's damage per second
Screens.Dummy = require(script.Parent.UI.DummyScreen).Dummy
local dummyRunning = false
local DUMMY_COOLDOWN = 8 -- seconds between tests (the server's limit in handlers.TrainDummy)
function extra.RunDummy()
	if dummyRunning then
		return
	end
	-- too soon: keep the last results on screen (the button counts down) instead of blanking them
	if extra.DummyReadyAt and os.clock() < extra.DummyReadyAt and extra.Dummy then
		return
	end
	dummyRunning = true
	local previous = extra.Dummy
	extra.Dummy = nil
	open("Dummy", "Training Dummy", true)
	local ok, data = api:InvokeServer("TrainDummy")
	dummyRunning = false
	if ok and type(data) == "table" then
		extra.Dummy = data
		extra.DummyReadyAt = os.clock() + DUMMY_COOLDOWN
		Sound.Play("Reward")
	elseif data == "Busy" and previous then
		extra.Dummy = previous -- the server still had us waiting: show the last results again
		extra.DummyReadyAt = math.max(extra.DummyReadyAt or 0, os.clock() + 2)
	else
		extra.Dummy = { Seconds = 0, Total = 0, Rows = {}, Best = 0, Error = if data == "TooFar" then "Step up to the training dummy first." elseif data == "Busy" then "The dummy is still wobbling - try again in a few seconds." else nil }
		extra.DummyReadyAt = os.clock() + 3
	end
	if current == "Dummy" then
		redraw()
	end
end

-- Town errands (docs/TOWN.md phase 2): prompts at the townsfolk and pick-up spots, the Notice Board opens the list,
-- and a small tracker shows the errand in hand.
do
	local tracker = Kit.frame({ Name = "ErrandTracker", Size = UDim2.fromOffset(280, 66), Position = UDim2.new(0, 8, 1, -180), BackgroundColor3 = Kit.Colors.Bg, BackgroundTransparency = 0.12, Visible = false, Parent = root })
	Kit.new("UIStroke", { Color = Color3.fromRGB(255, 196, 70), Thickness = 1.5, Parent = tracker })
	local head = Kit.label({ Size = UDim2.new(1, -16, 0, 20), Position = UDim2.fromOffset(8, 4), Text = "", TextSize = 14, Font = Enum.Font.GothamBold, TextColor3 = Kit.Colors.Accent, Parent = tracker })
	local body = Kit.label({ Size = UDim2.new(1, -16, 0, 38), Position = UDim2.fromOffset(8, 24), Text = "", TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Parent = tracker })
	local lastInfo = nil
	-- hide town tasks (owner 2026-12-01): the tracker's "x" or Settings > Town tasks; Settings shows them again
	Kit.button({ Name = "HideTasks", Size = UDim2.fromOffset(22, 20), Position = UDim2.new(1, -26, 0, 4), Text = "✕", TextSize = 12, BackgroundColor3 = Kit.Colors.PanelLight, Parent = tracker }, function()
		if extra.SetErrandsHidden then
			extra.SetErrandsHidden(true)
		end
	end)
	extra.RenderErrandTracker = function(info)
		lastInfo = info
		local active = info and info.Active
		tracker.Visible = active ~= nil and not Town.ErrandsHidden
		if active then
			head.Text = ("📜 %s  (%d/%d)"):format(active.Name, active.Step, active.Steps)
			body.Text = active.Text
		end
	end
	extra.ErrandsHidden = function()
		return Town.ErrandsHidden == true
	end
	extra.SetErrandsHidden = function(on)
		Town.SetErrandsHidden(on)
		extra.RenderErrandTracker(lastInfo)
		if on then
			hud:Notify("Town tasks hidden. Show them again in Settings.")
		end
		local values = table.clone(Sound.Settings())
		values.HudScale = hudScale
		extra.SaveSettings(values)
	end
	local busy = false
	local REFUSALS = { Busy = "Finish the errand you have first!", DoneToday = "Thanks again! Come back tomorrow.", Nothing = "Nothing I need today - try the Notice Board!" }
	Town.OnErrand = function(spotId)
		if busy then
			return
		end
		busy = true
		local ok, data = api:InvokeServer("Errand", spotId)
		if ok and type(data) == "table" then
			if data.Kind == "Started" then
				Town.Say(spotId, data.Line)
				Sound.Play("Pop")
			elseif data.Kind == "Done" then
				Town.Say(spotId, "Thank you! Here: " .. table.concat(data.Reward or {}, ", "))
				Sound.Play("Errand")
				Celebrate.Sparkle(Color3.fromRGB(150, 220, 255))
				Celebrate.Show(root, "ERRAND DONE!", table.concat(data.Reward or {}, "  +  "), Color3.fromRGB(150, 220, 255))
			else
				Town.Say(spotId, "Here you go!")
				Sound.Play("Pop")
			end
			local fresh, newState = api:InvokeServer("GetState")
			if fresh and newState then
				state = newState
				redraw()
			end
		elseif REFUSALS[data] then
			Town.Say(spotId, REFUSALS[data])
		end
		busy = false
	end
	Town.OnBoard = function()
		open("Errands", "Notice Board - town errands", true)
	end
end
hud:AddButton("Plaza", "travel", "⛲", "Plaza", function()
	if BattleCamera.IsBattleView() then
		stopWatching()
	end
	goPlaza()
end)
hud:AddButton("Home", "travel", "🏟", "Arena", function() -- the button key stays "Home"; players see Arena (owner 2026-12-01)
	goHome()
	if extra.WatchMine then
		extra.WatchMine()
	end
end)
hud:AddButton("Battle", "mini", "⚔️", "Battle: bosses, dungeons, expeditions", function()
	extra.BattleTab = nil
	open("Battle", "Battle")
end)
-- an expedition waiting to be collected: the camp sign (Town) and a dot on the Battle button. Rechecked every few
-- seconds too, so a run that ends while you play lights up without waiting for the next state.
function extra.ExpeditionName(id)
	for _, def in ipairs(ActivitiesShared.Expeditions) do
		if def.Id == id then
			return def.Name
		end
	end
	return "Your expedition"
end
function extra.UpdateExpeditionReady()
	local e = extra.Expedition
	local ready = e ~= nil and (e.Ready == true or (e.EndsAt or math.huge) <= os.time())
	hud:SetBadge("Battle", ready)
	Town.SetExpeditionReady(ready, if e then extra.ExpeditionName(e.Id) else nil)
end
task.spawn(function()
	while true do
		task.wait(5)
		extra.UpdateExpeditionReady()
	end
end)
hud:AddButton("Store", "mini", "🛍️", "Premium Store", function()
	extra.StoreTab = extra.StoreTab or "Premium"
	open("Store", "Premium Store")
end)
hud:AddButton("Quests", "mini", "📜", "Quests & Season Pass", function() open("Quests", "Quests & Season Pass") end)
hud:AddButton("Settings", "mini", "⚙️", "Settings (sound, HUD size, main menu)", function() open("Settings", "Settings") end)
Screens.Settings = require(script.Parent.UI.SettingsScreen).Settings
-- playtest feedback (and, for the owner, the playtest log): UI/FeedbackScreen, server Services/PlaytestService
hud:AddButton("Feedback", "mini", "📝", "Send feedback", function() open("Feedback", "Feedback") end)
Screens.Feedback = require(script.Parent.UI.FeedbackScreen).Feedback
extra.Where = function()
	if BattleCamera.IsBattleView() then
		return "battle view"
	end
	local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local p = root.Position
	-- the nearest district (World.Districts) or the plaza
	local best, bestD = "plaza", math.sqrt((p.X - World.PLAZA.X) ^ 2 + (p.Z - World.PLAZA.Z) ^ 2) - World.PLAZA.Radius
	for _, id in ipairs(World.DistrictOrder) do
		local x, z = World.DistrictPoint(id)
		local d = math.sqrt((p.X - x) ^ 2 + (p.Z - z) ^ 2) - World.Districts[id].Size
		if d < bestD then
			best, bestD = World.Districts[id].Name or id, d
		end
	end
	return ("%s (%d, %d)"):format(best, math.floor(p.X), math.floor(p.Z))
end
-- script errors on this client go to the playtest log (each message once, at most 10 per visit)
do
	local sent, count = {}, 0
	game:GetService("ScriptContext").Error:Connect(function(message, trace, source)
		local key = tostring(message)
		if sent[key] or count >= 10 then
			return
		end
		sent[key] = true
		count += 1
		local where = if typeof(source) == "Instance" then source:GetFullName() else nil
		task.spawn(pcall, function()
			api:InvokeServer("ReportError", key .. " | " .. tostring(trace or ""), where)
		end)
	end)
end
extra.HudScale = function()
	return hudScale
end
extra.SetHudScale = function(value)
	hudScale = math.clamp(math.floor((tonumber(value) or 1) * 10 + 0.5) / 10, 0.7, 1.3)
	hud:SetScale(hudScale)
	logScale.Scale = hudScale
	logLayer.Size = UDim2.fromScale(1 / hudScale, 1 / hudScale)
	liveLog:SetHeightScale(hudScale)
end
extra.SaveSettings = function(values)
	values.HideBattleCard = arenas.CardHidden == true
	values.HideErrands = Town.ErrandsHidden == true
	values.HideAllyNumbers = Replay.HideAllyNumbers == true
	values.HidePetNumbers = Replay.HidePetNumbers == true
	task.spawn(function()
		api:InvokeServer("SaveSettings", values)
	end)
end
-- Settings > Battle card (and the card's own Hide button)
extra.BattleCardHidden = function()
	return arenas.CardHidden == true
end
extra.SetBattleCardHidden = function(on)
	arenas:SetCardHidden(on)
end
arenas.OnCardHidden = function()
	local values = table.clone(Sound.Settings())
	values.HudScale = hudScale
	extra.SaveSettings(values)
	hud:Notify("Battle card hidden. Bring it back in Settings.")
end
Kit.OnClick = function()
	Sound.Play("Click")
end
-- the fight log lives in the battle view (its bar has a Log button)
hud.OnLog = function() open("Log", "Last Fight") end

-- party invite card (owner 2026-11-29): Join / No thanks; it goes away by itself after a minute
local inviteCard = nil
local function refreshState()
	task.spawn(function()
		local ok, fresh = api:InvokeServer("GetState")
		if ok and fresh then
			state = fresh
			redraw()
		end
	end)
end
local function showInvite(info)
	if inviteCard then
		inviteCard:Destroy()
	end
	local card = Kit.frame({ Size = UDim2.fromOffset(340, 118), Position = UDim2.new(0.5, -170, 0, 90), BackgroundColor3 = Kit.Colors.Panel, Parent = gui })
	card.ZIndex = 50
	inviteCard = card
	Kit.new("UIStroke", { Color = Kit.Colors.Accent, Thickness = 2, Parent = card })
	Kit.label({ Size = UDim2.new(1, -20, 0, 44), Position = UDim2.fromOffset(10, 8), RichText = true, TextSize = 14, Text = ("👥 <b>%s</b> invites you to their party%s."):format(tostring(info.Name), if info.ClassId then (" (%s Lv %d)"):format(tostring(info.ClassId), info.Level or 1) else ""), Parent = card })
	Kit.label({ Size = UDim2.new(1, -20, 0, 16), Position = UDim2.fromOffset(10, 50), TextSize = 11, TextColor3 = Kit.Colors.Dim, Text = "You fight together on one lot. You can leave any time.", Parent = card })
	local function close()
		if inviteCard == card then
			inviteCard = nil
		end
		card:Destroy()
	end
	Kit.button({ Size = UDim2.fromOffset(150, 32), Position = UDim2.fromOffset(10, 76), Text = "Join", BackgroundColor3 = Kit.Colors.Accent, TextColor3 = Color3.fromRGB(30, 24, 10), Parent = card }, function()
		close()
		local ok, reason = api:InvokeServer("PartyInviteAnswer", info.From, true)
		hud:Notify(if ok then ("You joined %s's party."):format(tostring(info.Name)) elseif reason == "AlreadyInParty" then "Leave your party first, then ask for a new invite." else ("Could not join: %s"):format(tostring(reason)))
		if ok then
			refreshState()
		end
	end)
	Kit.button({ Size = UDim2.fromOffset(150, 32), Position = UDim2.fromOffset(180, 76), Text = "No thanks", Parent = card }, function()
		close()
		api:InvokeServer("PartyInviteAnswer", info.From, false)
	end)
	task.delay(60, close)
end

-- A fight this client never got the start of (it was still loading, or out of range): join it part-way. Without this the
-- party just walked until the next fight began, up to a few minutes on boss stages.
task.spawn(function()
	while true do
		task.wait(4)
		local slot = arenas:MySlot()
		if slot and not fighting and not arenas:IsFighting(slot) then
			local ok, ran, cur = pcall(function()
				return api:InvokeServer("CurrentFight")
			end)
			if ok and ran and cur and cur.Arena and cur.Elapsed and not fighting and not arenas:IsFighting(slot) then
				arenas:Play(cur.Arena.Slot or slot, cur.Arena, nil, cur.Elapsed)
				if (cur.Arena.Slot or slot) == slot then
					hud:StartTimer(cur.Arena, cur.Elapsed)
				end
			end
		end
	end
end)

-- party dungeon runs (UI/RunCards): the card pick waits until the floor's replay closes
local runArenaOpen = false
local runPending -- the latest "Run" / "RunDone" view not shown yet: { Kind, View }
local function showRunPending()
	local pending = runPending
	if not pending or runArenaOpen then
		return
	end
	runPending = nil
	if pending.Kind == "Run" then
		RunCards.Pick(pending.View, function(index)
			local ok = api:InvokeServer("RunChoose", index)
			return ok
		end)
	else
		RunCards.Done(pending.View)
		local ok, fresh = api:InvokeServer("GetState")
		if ok and fresh then state = fresh end
	end
end

push.OnClientEvent:Connect(function(kind, info)
	if kind == "Run" or kind == "RunDone" then
		runPending = { Kind = kind, View = info }
		showRunPending()
		return
	end
	if kind == "PartyInvite" then
		showInvite(info)
	elseif kind == "PartyInvites" then -- invites that came in from another server (or while you were away)
		hud:Notify(("👥 %s invited you to a party. See Party > Find & invite."):format(tostring(info.From or "Someone")))
	elseif kind == "PartyNotice" then
		hud:Notify(tostring(info.Text))
		if info.Requests then -- someone asks to join: the Party button's dot and the open list follow
			extra.Social = nil
		end
		if info.Refresh or info.Requests then
			refreshState()
		end
	elseif kind == "World" then
		applyWorld(info)
	elseif kind == "Gift" then
		hud:Notify(("🎁 %s sent you %s %s x%d!"):format(tostring(info.From), tostring(info.Glyph), tostring(info.Item), info.Count or 1))
		task.spawn(function()
			local ok, fresh = api:InvokeServer("GetState")
			if ok and fresh then
				state = fresh
				redraw()
			end
		end)
	elseif kind == "Purchase" then
		-- a Robux purchase went through: refresh so the new Sunstones show
		task.spawn(function()
			local ok, fresh = api:InvokeServer("GetState")
			if ok and fresh then
				state = fresh
				redraw()
				hud:Notify("🔶 Thank you! Your Sunstones were added.")
			end
		end)
	elseif kind == "OpenBoss" then
		extra.BossTab = info
		extra.Boss = nil
		open("Boss", "Bosses", true)
	elseif kind == "BossEvent" then
		if info.Kind == "WorldStart" then
			hud:Notify(("👹 %s has appeared in the plaza! (%d min)"):format(info.Name, math.floor(info.Seconds / 60)))
		elseif info.Kind == "WorldEnd" then
			extra.BossMsg = ("Boss over! You dealt %d (%d tiers): %s"):format(info.Damage, info.Tiers, table.concat(info.Lines, ", "))
			extra.BossTab = "World"
			extra.Boss = nil
			local ok, fresh = api:InvokeServer("GetState")
			if ok and fresh then state = fresh end
			open("Boss", "Bosses", true)
		end
	elseif kind == "BossFight" then
		extra.BossMusic = info.Kind or "WorldBoss"
		local isRun = type(info.Label) == "string" and info.Label:find(" %- floor %d+ / %d+$") ~= nil -- a party dungeon run floor
		if isRun then
			RunCards.Close() -- the next floor started: a card was taken for you if you had not picked
			runArenaOpen = true
		end
		task.spawn(function()
			current, lastDrawn = nil, nil
			panel.Visible = false
			Kit.HideTip()
			liveLog:Play(info, 0.8)
			liveLog:SetOpen(false) -- the boss stands on the right where the meter sits; "+" opens it again
			hud:Notify("⚔ " .. tostring(info.Label) .. "!")
			hud.BossView:Hide() -- a home-lot stage boss bar may be up
			local started = BossArena.Play(info, function()
				local ok, fresh = api:InvokeServer("GetState")
				if ok and fresh then state = fresh end
				extra.Boss = nil
				extra.RefreshBoss()
				if isRun then
					runArenaOpen = false
					showRunPending()
					return
				end
				open("Battle", "Battle", true)
			end)
			if not started and isRun then
				runArenaOpen = false
				showRunPending()
			end
			if not started then
				hud:Notify(("You dealt %d damage to %s!"):format(info.Damage or 0, tostring(info.Label)))
				extra.Boss = nil
				extra.RefreshBoss()
			end
		end)
	elseif kind == "ArenaFight" then
		arenas:Play(info.Slot, info)
		-- watching another party: the combat log and damage meter follow their fight (owner 2026-11-29)
		if watchingSlot == info.Slot and info.Slot ~= arenas:MySlot() and BattleCamera.IsBattleView() then
			liveLog:Play(info, 0.8)
		end
	elseif kind == "Fight" then
		extra.LastFight = info
		if current == "Log" then
			redraw()
		end
		hud:OnFight(info)
		if watchingSlot == nil or watchingSlot == info.Slot or not BattleCamera.IsBattleView() then
			liveLog:Play(info, 0.8) -- (while you watch another party, the log shows theirs)
		end
		fighting = true
		arenas:Play(info.Slot, info, function()
			fighting = false
			if info.Won then
				Sound.Play(if info.Stage and StagesModule.IsBoss(info.Stage) then "BossClear" else "StageClear")
			end
			if info.Reward and info.Reward.Tutorial then
				hud:Notify(info.Reward.Tutorial)
			end
			-- the permanent collections: a bestiary tier reached, a class mastery level
			local notes = {}
			for _, r in ipairs(info.Bestiary or {}) do
				table.insert(notes, ("🐾 %s: %s %s%s"):format(r.Name, string.rep("★", r.Tier), r.TierName or "", if (r.Wishstones or 0) > 0 then (" (weekly hunt +%d Wishstones)"):format(r.Wishstones) else ""))
			end
			for _, id in ipairs(info.Reward and info.Reward.NewSkills or {}) do -- (2026-12-28) skills unlock with stage bosses
				local def = AbilitiesConfig[id]
				table.insert(notes, ("✨ New skill: %s! (Hero > Skills)"):format(def and def.DisplayName or id))
			end
			local up = info.Reward and info.Reward.MasteryUp
			if up then
				table.insert(notes, ("🏅 %s mastery %d!"):format(up.Class, up.Level))
			end
			for _, bond in ipairs(info.BondUps or {}) do -- season mechanic Bonds
				table.insert(notes, ("💞 Bond with %s: level %d!"):format(bond.Name or "?", bond.Level))
			end
			if #notes > 0 then
				hud:Notify(table.concat(notes, "   "))
				Sound.Play("Reward")
			end
			local ok, fresh = api:InvokeServer("GetState")
			if ok and fresh then
				state = fresh
			end
			redraw()
			refreshWorld()
		end)
	end
end)

-- animate the plaza, and shut a shop when you walk away from its NPC (the server refuses it anyway)
RunService.Heartbeat:Connect(function(dt)
	Hub.Update(dt)
	-- music follows what you are looking at: a boss arena (its own theme), your battle, or the town
	Sound.Music(if BossArena.IsActive() then (extra.BossMusic or "WorldBoss") elseif BattleCamera.IsBattleView() then "Stage" else "Town")
	local shop = current and SHOP_NPC[current]
	if shop then
		local character = Players.LocalPlayer.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if rootPart and not World.NearShop(rootPart.Position.X, rootPart.Position.Z, shop) then
			current = nil
			lastDrawn = nil
			panel.Visible = false
			Kit.HideTip()
		end
	end
end)

BattleCamera.Start()
BattleCamera.SetBattleView(false) -- start walking around, not in the fixed battle view
-- Camera: walk around, snap to your own battle, or watch someone else's.
-- the server sends other parties' fights only to players near the lot or watching it (ApiService WatchLot)
local function tellWatching(slot)
	task.spawn(function()
		pcall(function()
			api:InvokeServer("WatchLot", slot)
		end)
	end)
end

function stopWatching()
	if watchingSlot ~= nil then
		tellWatching(nil)
	end
	watchingSlot = nil
	local mine = arenas:MySlot()
	if mine then
		BattleCamera.SetTarget(arenas:OriginOf(mine))
	end
	BattleCamera.SetBattleView(false)
	ZoneLighting.Clear()
	hud:SetWatching(nil)
end

local watch
function watch(slot, origin)
	local mine = arenas:MySlot()
	watchingSlot = slot
	tellWatching(slot)
	current = nil
	lastDrawn = nil -- close any open panel; it would cover the fight
	panel.Visible = false
	Kit.HideTip()
	BattleCamera.SetTarget(origin)
	BattleCamera.SetBattleView(true)
	ZoneLighting.Apply(arenas:ThemeOf(slot)) -- the sky and light follow the zone of the fight you watch
	local label = "Your battle"
	if slot ~= mine then
		label = "Watching a battle"
		for _, party in ipairs(lastWorld and lastWorld.Parties or {}) do
			if party.Slot == slot and party.Members[1] then
				label = "Watching " .. party.Members[1].Name .. "'s party"
			end
		end
	end
	hud:SetWatching(label, stopWatching, if mine and slot ~= mine then function()
		watch(mine, arenas:OriginOf(mine))
	end else nil)
	if tutorial then
		tutorial:Opened("Watch") -- the tutorial step: watch a battle
	end
end
arenas.OnWatch = watch
-- the "welcome back" card: checked on every state and every 0.3 s (the state can arrive while the main menu is still
-- up, and the next one may be a while)
function extra.CheckWelcome()
	local claim = state and state.LastClaim
	if type(claim) == "table" and claim.At and extra.ShownClaimAt ~= claim.At and not (menu and menu.Visible) then
		extra.ShownClaimAt = claim.At
		local waiting = {}
		local e = extra.Expedition
		if e and (e.Ready or (e.EndsAt or math.huge) <= os.time()) then
			table.insert(waiting, { "🧭", (extra.ExpeditionName and extra.ExpeditionName(e.Id) or "Your expedition") .. " is back: collect it at the Expedition Camp" })
		end
		if state.Player.Daily and state.Player.Daily.CanClaim then
			table.insert(waiting, { "🎁", "Your daily chest is ready on the plaza" })
		end
		-- a new season started since the last visit (SeasonRollover): say so once, with last season's characters
		local news = state.SeasonNews
		if type(news) == "table" then
			for _, row in ipairs(news.Characters or {}) do
				table.insert(waiting, 1, { "📜", ("Season %d: %s reached level %d, stage %d"):format(news.From or 0, tostring(row.ClassId), row.Level or 1, row.HighestStage or 1) })
			end
			table.insert(waiting, 1, { "🎖", ("Season %d rewards: open the Season screen"):format(news.From or 0), function()
				if extra.OpenSeason then
					extra.OpenSeason()
				end
			end })
			if type(news.Boss) == "table" then -- season boss rewards they had not claimed (Bosses settle)
				if news.Boss.Items then
					table.insert(waiting, 1, { "🗿", "Unclaimed season boss rewards: paid to your hero" })
				end
				if news.Boss.EggPet then
					table.insert(waiting, 1, { "🥚", Screens.EggText(news.Boss.EggPet, news.Boss.EggResult) })
				end
			end
			table.insert(waiting, 1, { "🐱", "Your heroes keep everything: a new boss, pass and season board start" })
			table.insert(waiting, 1, { "🏆", ("Season %d has begun!"):format(news.To or 0) })
			Celebrate.Show(root, ("SEASON %d BEGINS!"):format(news.To or 0), "A new season boss, pass and prize", Color3.fromRGB(255, 214, 90))
			task.spawn(function()
				if not call("SeenSeasonNews") then -- refused when another call went out at the same moment (seen 2026-12-07)
					task.wait(1)
					call("SeenSeasonNews")
				end
			end)
		end
		if WelcomeBack.Worth(claim, waiting) then
			Sound.Play("Reward")
			WelcomeBack.Show(root, claim, waiting)
		end
	end
end
-- the battle card as a fixed panel: the fight you watch, or your own lot while you stand near it (Arenas:Focus).
-- It lives on the combat-log layer, so the HUD size setting scales it too.
arenas:SetScreenParent(logLayer)
task.spawn(function()
	while true do
		task.wait(0.3)
		local focus = nil
		if watchingSlot and BattleCamera.IsBattleView() then
			focus = watchingSlot
		else
			local mine = arenas:MySlot()
			local character = Players.LocalPlayer.Character
			local rootPart = character and character:FindFirstChild("HumanoidRootPart")
			if mine and rootPart then
				local origin = arenas:OriginOf(mine)
				local flat = Vector3.new(rootPart.Position.X - origin.Position.X, 0, rootPart.Position.Z - origin.Position.Z)
				if flat.Magnitude < World.ARENA_WIDTH * 0.9 then
					focus = mine
				end
			end
		end
		if BossArena.IsActive() then
			focus = nil -- a boss / dungeon / duel fight is on screen: the stage card would describe the wrong fight
		end
		if focus ~= arenas.FocusSlot then
			arenas:Focus(focus)
		end
		extra.CheckWelcome()
	end
end)
arenas.OnZone = function(slot, theme)
	if watchingSlot == slot and BattleCamera.IsBattleView() then
		ZoneLighting.Apply(theme)
	end
end
function extra.WatchMine()
	local mine = arenas:MySlot()
	if mine then
		watch(mine, arenas:OriginOf(mine))
	end
end

-- first state (the server may still be loading the profile)
for _ = 1, 40 do
	local ok, fresh = api:InvokeServer("GetState")
	if ok and fresh then
		state = fresh
		break
	end
	task.wait(0.5)
end
redraw()
refreshWorld()
-- everyone starts at the main menu: nobody spawns until they press Play on a character
menu = require(script.Parent.UI.MainMenu).new(root, call, extra, require(script.Parent.UI.CharacterScreen))
tutorial = require(script.Parent.UI.Tutorial).new(root, hud, call, function()
	-- never over a pop-up offer: "TAP HERE" stood on its Buy button (seen 2026-12-07)
	local offer = typeof(offerPopup) == "Instance" and offerPopup.Parent ~= nil
	return state, offer or (menu ~= nil and menu.Visible) -- the card stays up while a panel is open, so the "open this" and info steps can be read
end)
-- while the Hero page is open the tutorial points at the tab to tap (the Hero button would close the page)
tutorial.HeroTab = function(page)
	if not (panel.Visible and current == "Hero") then
		return nil
	end
	return extra.HeroTabs and extra.HeroTabs[page]
end
extra.RedrawAll = redraw
tutorial.Page = function() -- the page that is open now, or nil
	return if panel.Visible then current else nil
end
tutorial.Covers = function(target) -- the open page lies over this HUD button (a tall page hides the dock)
	if not panel.Visible or target == nil then
		return false
	end
	local c = target.AbsolutePosition + target.AbsoluteSize / 2 - panel.AbsolutePosition
	return c.X >= 0 and c.Y >= 0 and c.X <= panel.AbsoluteSize.X and c.Y <= panel.AbsoluteSize.Y
end
-- no room for the card beside the open panel: the card covered the Hero tabs it asks for (seen 2026-12-07)
tutorial.Crowded = function()
	return panel.Visible and root.Size.X.Offset - panel.Size.X.Offset - 8 < TUTORIAL_CARD_RIGHT
end
tutorial.Hint = Kit.label({ Name = "TutorialHint", Text = "", TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(255, 214, 110), TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = true, Visible = false, Parent = panel })
tutorial.PlaceHint = function()
	local x = 14 + title.TextBounds.X / math.max(scale.Scale, 0.01) + 16 -- right of the panel's title, left of its X
	tutorial.Hint.Position = UDim2.fromOffset(x, 3)
	tutorial.Hint.Size = UDim2.new(1, -x - 50, 0, 36)
end
if Kit.Touch then -- 12 is about 9 pixels on a small phone: as big as fits in the title bar
	tutorial.Hint.TextScaled = true
	Kit.new("UITextSizeConstraint", { MinTextSize = 8, MaxTextSize = 16, Parent = tutorial.Hint })
end
-- keep an open panel clear of the tutorial card as the card slides in/out or the screen resizes
tutorial.Card:GetPropertyChangedSignal("Visible"):Connect(placePanel)
root:GetPropertyChangedSignal("Size"):Connect(placePanel)
-- "Take me there" on a tutorial step: stop watching, then stand a few studs from that plaza spot, facing it
-- (inside its prompt range, so the player only has to press the prompt)
tutorial.At = function(spot) -- inside the Wishing Tree prompt's range (26, Battle/Hub) and not watching a fight
	local character = Players.LocalPlayer.Character
	if not (character and World.PlazaSpots[spot]) or BattleCamera.IsBattleView() then
		return false
	end
	local x, z = World.PlazaPoint(spot)
	local at = character:GetPivot().Position
	return (Vector3.new(at.X, 0, at.Z) - Vector3.new(x, 0, z)).Magnitude <= 22
end
tutorial.GoTo = function(spot)
	if not World.PlazaSpots[spot] then
		return
	end
	if BattleCamera.IsBattleView() then
		stopWatching()
	end
	local sx, sz = World.PlazaPoint(spot)
	local lx, lz = World.ShopLook(spot)
	local toCentre = Vector3.new(lx - sx, 0, lz - sz)
	local stand = Vector3.new(sx, 4, sz) + (if toCentre.Magnitude > 0 then toCentre.Unit * 14 else Vector3.new(0, 0, 14))
	teleport(CFrame.lookAt(stand, Vector3.new(sx, 4, sz)))
	-- turn the camera to look over the hero's shoulder at the spot, so its prompt is on screen
	task.defer(function()
		local cam = workspace.CurrentCamera
		if cam and cam.CameraType == Enum.CameraType.Custom then
			local spotPos = Vector3.new(sx, 6, sz)
			local away = stand - Vector3.new(sx, 4, sz)
			local eye = stand + (if away.Magnitude > 0 then away.Unit * 12 else Vector3.new(0, 0, 12)) + Vector3.new(0, 7, 0)
			cam.CFrame = CFrame.lookAt(eye, spotPos)
		end
	end)
end
extra.OpenMenu = function()
	current = nil
	lastDrawn = nil
	panel.Visible = false
	if state then
		menu:Show(state)
	end
end
if state then
	menu:Show(state)
end
