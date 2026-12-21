-- Run with lua5.1 tools/profile.lua. Synthetic, frame-free timings, not client FPS.
local S = {}
for _, name in ipairs({"Core", "Presentation"}) do
	assert(loadfile("JunkNTrunk/" .. name .. ".lua"))("JunkNTrunk", S)
end

local function memory()
	collectgarbage()
	return collectgarbage("count")
end

-- Estimate a compact Lua table literal, excluding indentation and WoW metadata.
local function bytes(value)
	if type(value) == "string" then return #string.format("%q", value) end
	if type(value) ~= "table" then return #tostring(value) end
	local size = 2
	for k, v in pairs(value) do size = size + bytes(k) + bytes(v) + 4 end
	return size
end

local function measure(n, fn)
	local start = os.clock()
	for _ = 1, n do fn() end
	return (os.clock() - start) * 1000 / n
end

S.Init({})
S.session = S.NewSession(0)
S.session.elapsed = 3600
local start = memory()
for i = 1, 50000 do
	local guid = ("Creature-0-123-0-123-12345-%010x"):format(i)
	local id = (i - 1) % 2000 + 1
	local link = ("|cff00ff00|Hitem:%d::::::::60:::::|h[Example item %d]|h|r"):format(id, id)
	S.CountSource(S.session, guid)
	S.RecordOnce(guid .. ":" .. id .. ":1:1", id, link, 1, 50, i)
	S.AddLoot(S.session, id, link, 1, 100)
	if i == 100 or i == 2000 or i == 50000 then
		local kb = memory() - start
		local size = (bytes(S.history) + bytes(S.session)) / 1024
		local trunk = measure(20, function() S.PaneModel("looted", false) end)
		local junk = measure(20, function() S.PaneModel("junk", false) end)
		local tick = measure(10000, S.ClockValues)
		local _, rate = S.ClockValues()
		assert(rate == 100 * i and S.session.mobs == i and S.history.seq == i)
		print(("%d sources, %d IDs/pane: %.0f KiB heap, ~%.0f KiB saved, Trunk %.3f ms, Junk %.3f ms, clock %.2f us")
			:format(i, id, kb, size, trunk, junk, tick * 1000))
	end
end
