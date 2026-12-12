--[[
	EarlyAccessService (ModuleScript)
	Location: ServerScriptService > Server > Services > EarlyAccessService

	The early access ledger (Shared/EarlyAccess): what each player paid Robux for during the early access run, kept in its
	OWN DataStore whose name does NOT start with Config/DataStores.Prefix, so changing the Prefix at the official launch
	(which starts every save from nothing) leaves it alone. At launch (Config/Premium.EarlyAccess.Redeem) a player's first
	load pays it out once.

	  EarlyAccessService.RecordPack(userId, purchaseId, pack, bonus) -> true | false   (false: not written, do not grant yet)
	  EarlyAccessService.RecordPass(userId)                          (the Premium Season Pass was bought with Sunstones)
	  EarlyAccessService.Redeem(player, profile, saveNow)            (launch: pay the ledger out once, then mark it claimed)

	Studio keeps the ledger in memory (real DataStores are never touched from Studio).
]]
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EarlyAccess = require(Shared.EarlyAccess)
local Config = require(Shared.Config.Premium)

local STORE_NAME = "IPQ_EarlyAccess" -- never uses Config/DataStores.Prefix: it has to survive the launch reset
local TRIES = 4

local EarlyAccessService = {}

local memory = {} -- Studio
local store = nil
local function getStore()
	if store == nil and not RunService:IsStudio() then
		store = DataStoreService:GetDataStore(STORE_NAME)
	end
	return store
end

-- apply(ledger) edits the ledger and returns false to leave it unchanged; true when the write went through (or nothing to change)
local function update(userId, apply)
	local key = tostring(userId)
	if RunService:IsStudio() then
		memory[key] = memory[key] or EarlyAccess.New()
		apply(memory[key])
		return true
	end
	for attempt = 1, TRIES do
		local ok = pcall(function()
			getStore():UpdateAsync(key, function(old)
				local ledger = old or EarlyAccess.New()
				if apply(ledger) == false then
					return nil
				end
				return ledger
			end)
		end)
		if ok then
			return true
		end
		task.wait(attempt * 2)
	end
	warn(("[IdlePartyQuest] early access ledger write failed for user %s"):format(key))
	return false
end

local function read(userId)
	local key = tostring(userId)
	if RunService:IsStudio() then
		return true, memory[key]
	end
	for attempt = 1, TRIES do
		local ok, value = pcall(function()
			return getStore():GetAsync(key)
		end)
		if ok then
			return true, value
		end
		task.wait(attempt * 2)
	end
	return false, nil
end

function EarlyAccessService.RecordPack(userId, purchaseId, pack, bonus)
	return update(userId, function(ledger)
		EarlyAccess.AddPurchase(ledger, purchaseId, pack, bonus) -- a repeated id changes nothing (still counts as written)
	end)
end

function EarlyAccessService.RecordPass(userId)
	if not Config.EarlyAccess.Record then
		return true
	end
	return update(userId, function(ledger)
		EarlyAccess.AddPass(ledger)
	end)
end

-- Launch: pay the ledger out once. The profile flag stops a second payout on this save; the ledger flag stops it on another.
function EarlyAccessService.Redeem(player, profile, saveNow)
	if not Config.EarlyAccess.Redeem or profile.Permanent.EarlyAccessClaimed then
		return false
	end
	local ok, ledger = read(player.UserId)
	if not ok then
		return false -- try again at the next visit: nothing is lost
	end
	if ledger == nil or ledger.Claimed then
		profile.Permanent.EarlyAccessClaimed = true
		return false
	end
	local paid, info = EarlyAccess.Redeem(profile, ledger)
	if not paid then
		profile.Permanent.EarlyAccessClaimed = true
		return false
	end
	if saveNow then
		saveNow(player)
	end
	update(player.UserId, function(l)
		l.Claimed = true
	end)
	print(("[IdlePartyQuest] early access refund for %s: %d Sunstones, pass %s"):format(player.Name, info.Owed, tostring(info.Pass)))
	return true, info
end

return EarlyAccessService
