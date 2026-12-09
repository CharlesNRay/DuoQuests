--[[
	SharedTotal (ModuleScript): one number that every server adds to (the season boss's damage, kept in a DataStore).

	Additions wait here and are written together. They leave the waiting pile before the write starts, so two writes at
	once (the loop and the server closing) never send the same damage twice, and they come back when a write fails.

	  local total = SharedTotal.new(value?)
	  total:Add(n)
	  total:Value()      -> the last shared value plus everything this server has not written yet
	  total:Sync(write)  -> true when it worked. write(n) adds n to the stored number and returns the new one, or nil when it
	                        failed (n can be 0: just read it). It may take time; errors count as a failure.
]]
local SharedTotal = {}
SharedTotal.__index = SharedTotal

function SharedTotal.new(value)
	return setmetatable({ Shared = value or 0, Waiting = 0, Sending = 0 }, SharedTotal)
end

function SharedTotal:Add(n)
	self.Waiting += n
end

function SharedTotal:Value()
	return self.Shared + self.Waiting + self.Sending
end

function SharedTotal:Sync(write)
	local n = self.Waiting
	self.Waiting -= n
	self.Sending += n
	local ok, result = pcall(write, n)
	self.Sending -= n
	if ok and type(result) == "number" then
		self.Shared = math.max(self.Shared, result) -- it only grows; a slow read must not bring an older value back
		return true
	end
	self.Waiting += n
	return false, result
end

return SharedTotal
