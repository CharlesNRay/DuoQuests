--[[
	EarlyAccess (ModuleScript, pure rules)
	Location: ReplicatedStorage > Shared > EarlyAccess

	UNUSED since 2026-12-14 (owner: no reset at the official launch; Config/Premium.EarlyAccess Record and Redeem are off).
	Kept in case a reset is ever needed. The original plan (owner 2026-12-12): progress resets at the official launch (Config/DataStores Prefix changes), but
	what a player paid Robux for is given back. Every Sunstone pack bought with Robux is written to a LEDGER that lives in
	its own DataStore (Services/EarlyAccessService, a name that does NOT use the Prefix, so the reset leaves it alone).
	At launch (Config/Premium.EarlyAccess.Redeem = true) each player's first load pays the ledger out once.

	Ledger { Purchases = { { Id, Pack, Robux, Sunstones, Bonus } }, PassBought = bool, Claimed = bool }

	  EarlyAccess.New()                          -> an empty ledger
	  EarlyAccess.AddPurchase(ledger, id, pack, bonus) -> true | false (a repeated purchase id, or the ledger is full)
	  EarlyAccess.AddPass(ledger)                -> the player bought the Premium Season Pass with Sunstones
	  EarlyAccess.Owed(ledger)                   -> Sunstones to give back: what each pack gave, or what the same Robux buys
	                                                at today's pack (a price change only ever adds), plus the first-purchase bonus
	  EarlyAccess.Redeem(profile, ledger)        -> true, { Sunstones, Pass } | false, "AlreadyClaimed" | "Empty"
	                                                gives the Sunstones back and the Premium Season Pass again (its price comes
	                                                out of the refund: pass + refund = exactly what was paid, nothing twice)
]]
local Config = require(script.Parent.Config.Premium)
local Premium = require(script.Parent.Premium)

local EarlyAccess = {}

EarlyAccess.MAX_PURCHASES = 200
local PASS_ITEM = "PremiumPass"

function EarlyAccess.New()
	return { Purchases = {}, PassBought = false, Claimed = false }
end

function EarlyAccess.AddPurchase(ledger, id, pack, bonus)
	id = tostring(id)
	for _, entry in ipairs(ledger.Purchases) do
		if entry.Id == id then
			return false
		end
	end
	if #ledger.Purchases >= EarlyAccess.MAX_PURCHASES then
		return false
	end
	table.insert(ledger.Purchases, { Id = id, Pack = pack.Id, Robux = pack.Robux, Sunstones = pack.Sunstones, Bonus = math.max(0, bonus or 0) })
	return true
end

function EarlyAccess.AddPass(ledger)
	ledger.PassBought = true
end

local function packById(id)
	for _, pack in ipairs(Config.Packs) do
		if pack.Id == id then
			return pack
		end
	end
	return nil
end

function EarlyAccess.Owed(ledger)
	local total = 0
	for _, entry in ipairs(ledger.Purchases) do
		local owed = entry.Sunstones
		local pack = packById(entry.Pack)
		if pack and pack.Robux > 0 then
			-- a price change: the same Robux buys what the pack gives today, if that is more (never less)
			owed = math.max(owed, math.floor(entry.Robux * pack.Sunstones / pack.Robux))
		end
		total += owed + entry.Bonus
	end
	return total
end

local function passCost()
	for _, item in ipairs(Config.Items) do
		if item.Id == PASS_ITEM then
			return item.Cost
		end
	end
	return 0
end

function EarlyAccess.Redeem(profile, ledger)
	if ledger == nil or ledger.Claimed or profile.Permanent.EarlyAccessClaimed then
		return false, "AlreadyClaimed"
	end
	if #ledger.Purchases == 0 and not ledger.PassBought then
		return false, "Empty"
	end
	local owed = EarlyAccess.Owed(ledger)
	Premium.AddSunstones(profile, owed)
	local gotPass = false
	if ledger.PassBought then
		-- the pass comes back, and its price comes out of the refund (if the refund was smaller than the price, the player
		-- still gets the pass: nothing is ever lost)
		local cost = passCost()
		Premium.AddSunstones(profile, math.max(0, cost - Premium.Sunstones(profile)))
		gotPass = Premium.GrantFree(profile, PASS_ITEM) == true
		if gotPass then
			Premium.SpendSunstones(profile, cost)
		end
	end
	profile.Permanent.EarlyAccessClaimed = true
	return true, { Sunstones = Premium.Sunstones(profile), Pass = gotPass, Owed = owed }
end

return EarlyAccess
