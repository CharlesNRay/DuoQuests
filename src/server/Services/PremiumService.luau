--[[
	PremiumService (ModuleScript)
	Location: ServerScriptService > Server > Services > PremiumService

	Robux -> Sunstones. Each pack in Config/Premium is a Developer Product; Roblox calls ProcessReceipt after a purchase.
	We grant the Sunstones, record the receipt (so a repeated receipt never pays twice), save the profile, and only then
	report the purchase as granted. If anything is not ready we answer NotProcessedYet and Roblox asks again later.

	  PremiumService.Init(getProfile)
	  PremiumService.Grant(profile, productId, purchaseId) -> "Granted" | "NotProcessedYet"   (pure part, used by tests)
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Premium)
local Premium = require(Shared.Premium)
local Passes = require(Shared.Passes)
local PolicyService = game:GetService("PolicyService")
local EarlyAccessService = require(script.Parent.EarlyAccessService)

local PremiumService = {}

local packByProduct = {}
for _, pack in ipairs(Config.Packs) do
	if pack.ProductId ~= 0 then
		packByProduct[pack.ProductId] = pack
	end
end

local MAX_RECEIPTS = 200 -- remembered purchase ids per player (old ones drop off)

-- Adds the pack's Sunstones once per purchase id.
function PremiumService.Grant(profile, productId, purchaseId)
	local pack = packByProduct[productId]
	if not pack then
		return "NotProcessedYet"
	end
	local account = profile.Permanent.Premium
	if account == nil then
		Premium.AddSunstones(profile, 0) -- creates the account table
		account = profile.Permanent.Premium
	end
	account.Receipts = account.Receipts or {}
	local id = tostring(purchaseId)
	if account.Receipts[id] then
		return "Granted" -- already paid out for this purchase
	end
	local ok = Premium.AddPack(profile, pack.Id)
	if not ok then
		return "NotProcessedYet"
	end
	account.Receipts[id] = os.time()
	local count, oldest, oldestAt = 0, nil, math.huge
	for key, at in pairs(account.Receipts) do
		count += 1
		if at < oldestAt then
			oldest, oldestAt = key, at
		end
	end
	if count > MAX_RECEIPTS and oldest then
		account.Receipts[oldest] = nil
	end
	return "Granted"
end

-- Roblox restricts "paid random items" for some players (by region): the season pass items are not sold to them.
-- Restricted until Roblox has answered, and for the visit when it never does (Studio: allowed, so they can be tested).
function PremiumService.SyncPolicy(player, profile, onChanged)
	if RunService:IsStudio() then
		return
	end
	Premium.RestrictRandom(profile, true)
	for attempt = 1, 4 do
		local ok, info = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok and info then
			if info.ArePaidRandomItemsRestricted == false then
				Premium.RestrictRandom(profile, false)
				if onChanged and player.Parent then
					onChanged(player)
				end
			end
			return
		end
		warn(("[IdlePartyQuest] policy check failed for %s: %s"):format(player.Name, tostring(info)))
		if player.Parent == nil then
			return
		end
		task.wait(10 * attempt)
	end
end

-- Passes bought during this visit: Roblox can keep answering "not owned" for a while (it remembers the answer it gave at
-- the join), and a check that was still retrying took a pass away that had just been paid for.
local boughtNow = setmetatable({}, { __mode = "k" }) -- [player] = { [passId] = true }

-- Matches the profile's passes to what Roblox says the player owns (ignores passes with no id yet): grants owned ones and,
-- in the live game, removes ones the player no longer owns (a refund). Studio keeps them: test purchases and the
-- Test cheats toggles are not real ownership. A failed check changes nothing.
-- Returns changed (a pass was granted or removed) and failed (Roblox could not be asked for some pass).
function PremiumService.SyncPasses(player, profile)
	local live = not RunService:IsStudio()
	local changed, failed = false, false
	for id, def in pairs(Config.Passes) do
		if def.GamePassId ~= 0 then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, def.GamePassId)
			end)
			if not ok then
				failed = true
				warn(("[IdlePartyQuest] pass check failed for %s (%s): %s"):format(player.Name, id, tostring(owns)))
			elseif owns and not Passes.Has(profile, id) then
				Passes.Grant(profile, id)
				changed = true
			elseif owns == false and live and Passes.Has(profile, id) and not (boughtNow[player] and boughtNow[player][id]) then
				Passes.Revoke(profile, id)
				changed = true
			end
		end
	end
	return changed, failed
end

function PremiumService.Init(getProfile, saveNow, onGranted)
	local function syncWhenReady(player)
		task.spawn(function()
			for _ = 1, 240 do -- (a slow load: a rejoin waits for the last visit's save)
				if player.Parent == nil then
					return
				end
				local profile = getProfile(player)
				if profile then
					task.spawn(function() -- launch: pay out the early access ledger once (Config/Premium.EarlyAccess.Redeem)
						local paid = EarlyAccessService.Redeem(player, profile, saveNow)
						if paid and onGranted and player.Parent then
							onGranted(player)
						end
					end)
					task.spawn(PremiumService.SyncPolicy, player, profile, onGranted)
					-- the first check runs after the first state was sent: push a fresh state when it changed
					-- something (the VIP pet slot showed locked until the next refresh); retry a failed check
					for attempt = 1, 3 do
						local changed, failed = PremiumService.SyncPasses(player, profile)
						if changed and onGranted and player.Parent then
							onGranted(player)
						end
						if not failed or player.Parent == nil then
							return
						end
						task.wait(10 * attempt)
					end
					return
				end
				task.wait(0.5)
			end
		end)
	end
	Players.PlayerAdded:Connect(syncWhenReady)
	for _, player in ipairs(Players:GetPlayers()) do
		syncWhenReady(player)
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, purchased)
		if not purchased then
			return
		end
		local profile = getProfile(player)
		for id, def in pairs(Config.Passes) do
			if def.GamePassId == gamePassId then
				boughtNow[player] = boughtNow[player] or {}
				boughtNow[player][id] = true
			end
			if profile and def.GamePassId == gamePassId then
				Passes.Grant(profile, id)
				saveNow(player)
				if onGranted then
					onGranted(player)
				end
			end
		end
	end)
	MarketplaceService.ProcessReceipt = function(receipt)
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		if not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local profile = getProfile(player)
		if not profile then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		-- early access: write the purchase to the ledger FIRST (it survives the launch reset); if that fails nothing is granted
		-- yet and Roblox asks again. A purchase that is already granted on this save (a retry) is in the ledger already.
		local pack = packByProduct[receipt.ProductId]
		if pack and Config.EarlyAccess.Record then
			local account = profile.Permanent.Premium
			local seen = account and account.Receipts and account.Receipts[tostring(receipt.PurchaseId)]
			if not seen then
				local firstTime = not (account and account.PacksBought and account.PacksBought[pack.Id])
				if not EarlyAccessService.RecordPack(receipt.PlayerId, receipt.PurchaseId, pack, if firstTime then pack.FirstBonus else 0) then
					return Enum.ProductPurchaseDecision.NotProcessedYet
				end
			end
		end
		local result = PremiumService.Grant(profile, receipt.ProductId, receipt.PurchaseId)
		if result ~= "Granted" then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if not saveNow(player) then
			return Enum.ProductPurchaseDecision.NotProcessedYet -- not saved yet: Roblox will call again and the receipt id keeps it from paying twice
		end
		if onGranted then
			onGranted(player)
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
end

return PremiumService
