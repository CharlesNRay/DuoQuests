--[[
	SeasonMail (ModuleScript)
	Location: ReplicatedStorage > Shared > SeasonMail

	Things a player is owed from a season that is over, waiting for a hero of the new season to receive them:
	season prize Wishstones claimed before the switch (SeasonRollover) and season boss rewards nobody claimed (Bosses).
	They wait in Permanent.SeasonMail = { Season = first season that may receive it, Gold, Wishstones, Items = { [id] = n } },
	because at the switch there may be no hero in play (the last-played one was deleted): what was paid then was lost.

	  SeasonMail.Add(profile, seasonId, { Gold?, Wishstones?, Items? })
	  SeasonMail.Deliver(profile) -> true when the active hero received something (safe to call any time)
	      called by SeasonRollover.Apply and by Characters.Select
]]

local Consumables = require(script.Parent.Consumables)

local SeasonMail = {}

function SeasonMail.Add(profile, seasonId, what)
	local perm = profile.Permanent
	local mail = perm.SeasonMail or { Season = seasonId, Gold = 0, Wishstones = 0, Items = {} }
	perm.SeasonMail = mail
	mail.Season = math.max(mail.Season, seasonId)
	mail.Gold += what.Gold or 0
	mail.Wishstones += what.Wishstones or 0
	for id, count in pairs(what.Items or {}) do
		mail.Items[id] = (mail.Items[id] or 0) + count
	end
end

local function heroActive(profile)
	local perm = profile.Permanent
	local slots = perm.Slots or {}
	if #slots == 0 then -- an old save from before the character slots: its one hero is the active one
		return perm.Character ~= nil and perm.Character.Created == true
	end
	return slots[perm.ActiveSlot or 0] ~= nil
end

function SeasonMail.Deliver(profile)
	local mail = profile.Permanent.SeasonMail
	if mail == nil or not heroActive(profile) or (profile.Season.SeasonId or 0) < mail.Season then
		return false
	end
	profile.Permanent.SeasonMail = nil
	local currencies = profile.Season.Currencies
	currencies.Gold += mail.Gold
	currencies.Wishstones = (currencies.Wishstones or 0) + mail.Wishstones
	for id, count in pairs(mail.Items) do
		if count > 0 then
			Consumables.Grant(profile, id, count)
		end
	end
	return true
end

return SeasonMail
