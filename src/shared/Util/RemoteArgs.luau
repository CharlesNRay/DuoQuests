--[[
	RemoteArgs (ModuleScript)

	Checks what a client sent before any handler sees it (ApiService.OnServerInvoke). A client can send any
	number, and `type(n) == "number"` is true for NaN and infinity: a NaN count reached Consumables.Buy as
	`Gold -= price * NaN`, after which Gold was NaN and every `Gold < price` check was false (everything free).
	So every number anywhere in the arguments must be finite, strings must be valid UTF-8, strings and tables have a size cap, and tables
	cannot nest deeply (no handler takes more than a list or a flat settings table).

	RemoteArgs.Safe(...) -> true | false, reason
]]

local RemoteArgs = {}

RemoteArgs.MAX_STRING = 4000 -- feedback text is capped lower by PlaytestLog; this only stops huge payloads
RemoteArgs.MAX_DEPTH = 3
RemoteArgs.MAX_KEYS = 400 -- total table entries across all arguments

local function finite(n)
	return n == n and n ~= math.huge and n ~= -math.huge
end

local function check(value, depth, budget)
	local kind = type(value)
	if kind == "number" then
		if not finite(value) then
			return false, "BadNumber"
		end
	elseif kind == "string" then
		if #value > RemoteArgs.MAX_STRING then
			return false, "TooLong"
		end
		if utf8.len(value) == nil then -- not real text: a DataStore refuses it, and everything saved with it
			return false, "BadText"
		end
	elseif kind == "table" then
		if depth >= RemoteArgs.MAX_DEPTH then
			return false, "TooDeep"
		end
		for key, item in pairs(value) do
			budget.n += 1
			if budget.n > RemoteArgs.MAX_KEYS then
				return false, "TooBig"
			end
			local ok, reason = check(key, depth + 1, budget)
			if not ok then
				return false, reason
			end
			ok, reason = check(item, depth + 1, budget)
			if not ok then
				return false, reason
			end
		end
	end
	return true
end

function RemoteArgs.Safe(...)
	local budget = { n = 0 }
	for i = 1, select("#", ...) do
		local ok, reason = check((select(i, ...)), 0, budget)
		if not ok then
			return false, reason
		end
	end
	return true
end

return RemoteArgs
