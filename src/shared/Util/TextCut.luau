--[[
	TextCut (ModuleScript): TextCut(text, max) -> the first `max` bytes at most, never ending inside a character.

	Plain text:sub(1, max) can cut an accent or emoji in half. DataStores refuse text that is not valid UTF-8, so one such
	string makes the whole save (a guild, a day of the playtest log) fail.
]]
return function(text, max)
	if #text <= max then
		return text
	end
	local cut = max
	-- a byte 10xxxxxx continues a character: step back until the next byte starts a new one
	while cut > 0 and bit32.band(string.byte(text, cut + 1), 0xC0) == 0x80 do
		cut -= 1
	end
	return text:sub(1, cut)
end
