-- Only personal loot receipts and party shares are earnings. A wallet change
-- can include trades, sales or other income in the same frame.
local _, S = ...

local function Escape(text)
	return (text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

-- Compile the client's localized format once. In guild messages argument 1
-- is the player's share even if the translation prints argument 2 first.
local function Pattern(format, token)
	if type(format) ~= "string" then return end
	local parts, pos, index, captured = {}, 1, 0, false
	while true do
		local start, stop, number = format:find("%%(%d*)%$?" .. token, pos)
		if not start then break end
		parts[#parts + 1] = Escape(format:sub(pos, start - 1))
		index = index + 1
		if (tonumber(number) or index) == 1 then
			parts[#parts + 1] = token == "s" and "(.+)" or "(%d+)"
			captured = true
		else
			parts[#parts + 1] = ".-"
		end
		pos = stop + 1
	end
	if not captured then return end
	parts[#parts + 1] = Escape(format:sub(pos))
	return table.concat(parts)
end

local receipts, units = {}, {}
for _, key in ipairs({ "LOOT_MONEY_SPLIT_GUILD", "YOU_LOOT_MONEY_GUILD", "LOOT_MONEY_SPLIT", "YOU_LOOT_MONEY" }) do
	local pattern = Pattern(_G[key], "s")
	if pattern then receipts[#receipts + 1] = "^" .. pattern .. "$" end
end
for key, copper in pairs({ GOLD_AMOUNT = 10000, SILVER_AMOUNT = 100, COPPER_AMOUNT = 1 }) do
	local pattern = Pattern(_G[key], "d")
	if pattern then units[pattern] = copper end
end

function S.LootCopper(message)
	if (issecretvalue and issecretvalue(message)) or type(message) ~= "string" then return end
	for _, pattern in ipairs(receipts) do
		local amount = message:match(pattern)
		if amount then
			local total = 0
			for unit, multiplier in pairs(units) do
				local count = amount:match(unit)
				if count then
					total = total + tonumber(count) * multiplier
					amount = amount:gsub(unit, "", 1)
				end
			end
			-- Reject partial parses, including unrecognized extra amounts.
			if total > 0 and not amount:find("%d") then return total end
			return
		end
	end
end
