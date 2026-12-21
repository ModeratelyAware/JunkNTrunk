-- JunkNTrunk core: settings, money parsing and the loot decision. No frames here, so it can be tested.
local addonName, S = ...
S.name = addonName
S.title = "Junk 'n' Trunk"

S.defaultThreshold = 10000 -- copper per stack, saved separately for each character
S.defaults = {
	enabled = true,
	source = "max",      -- "max" (higher of vendor and AH), "vendor" or "ah"
	keepQuality = 3,     -- always loot this quality and up (3 = rare); false = off
	keepUnpriced = true, -- loot items we can't price
	report = true,       -- print what was left behind
	gatherAll = true,    -- mining, herbalism, skinning, fishing and disenchanting loot everything
	keep = {},           -- [itemID] = true: always loot
	skip = {},           -- [itemID] = true: never loot
	minimap = {},        -- { angle, hide }
	window = {},         -- { point, relativePoint, x, y, width, height, shown, collapsed }
}

function S.RuleFor(id)
	if S.db.skip[id] then return "skip" end
	if S.db.keep[id] then return "keep" end
end

function S.ValidSource(source)
	return source == "max" or source == "vendor" or source == "ah"
end

function S.ValidQuality(q)
	return q == false or (type(q) == "number" and q >= 0 and q <= 5 and q % 1 == 0)
end

function S.ValidThreshold(copper)
	return type(copper) == "number" and copper >= 0 and copper % 1 == 0
end

function S.Init(db, history, character)
	db = type(db) == "table" and db or {}
	for k, v in pairs(S.defaults) do
		if db[k] == nil or (type(v) == "table" and type(db[k]) ~= "table") then
			if type(v) == "table" then db[k] = {} else db[k] = v end
		end
	end
	if not S.ValidSource(db.source) then db.source = S.defaults.source end
	if not S.ValidQuality(db.keepQuality) then db.keepQuality = S.defaults.keepQuality end
	S.character = character or {}
	if not S.ValidThreshold(S.character.threshold) then S.character.threshold = S.defaultThreshold end
	S.history = type(history) == "table" and history or {}
	if type(S.history.junk) ~= "table" then S.history.junk = {} end
	S.db = db
	return db
end

-- "1g50s", "75s", "2g", "1.5g", "300" (copper), "3c". Returns copper or nil.
function S.ParseMoney(text)
	if type(text) ~= "string" then return nil end
	text = text:lower():gsub("%s+", "")
	if text == "" then return nil end
	if text:match("^%d+$") then return tonumber(text) end
	local total, rest = 0, text
	local mult = { g = 10000, s = 100, c = 1 }
	while rest ~= "" do
		local num, unit, after = rest:match("^(%d+%.?%d*)([gsc])(.*)$")
		if not num then return nil end
		total = total + tonumber(num) * mult[unit]
		rest = after
	end
	return math.floor(total + 0.5)
end

function S.FormatMoney(copper)
	copper = math.floor(copper or 0)
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local out = {}
	if g > 0 then out[#out + 1] = g .. "g" end
	if s > 0 then out[#out + 1] = s .. "s" end
	if c > 0 or #out == 0 then out[#out + 1] = c .. "c" end
	return table.concat(out, " ")
end

-- Unit price from the chosen source. vendor/ah may be nil. Returns price or nil when unknown.
function S.UnitValue(vendor, ah, source)
	if vendor == 0 then vendor = nil end
	if ah == 0 then ah = nil end
	if source == "vendor" then return vendor end
	if source == "ah" then return ah end
	if vendor and ah then return math.max(vendor, ah) end
	return vendor or ah
end

-- Whole-stack value by the chosen source, or nil when unpriced. Grey (poor) items are vendor trash: an AH
-- price for one is a stray listing, so only the vendor price counts.
local function StackValue(item, source)
	local unit = S.UnitValue(item.vendor, item.ah, item.quality == 0 and "vendor" or source)
	return unit and unit * math.max(1, item.quantity or 1) or nil
end

function S.ItemValue(item, db)
	return StackValue(item, (db or S.db).source)
end

-- Looted value for the session and gold per hour: always the higher of vendor and AH, whatever the filtering
-- source is set to. Greys stay vendor-only (stray AH listings).
function S.LootValue(item)
	return StackValue(item, "max")
end

-- item = { id, quantity, quality, quest, vendor, ah }. Returns loot?, reason, value. A nil decision defers a price-dependent item.
function S.Decide(item, db)
	db = db or S.db
	local id = item.id
	if id and db.skip[id] then return false, "skip list" end
	if id and db.keep[id] then return true, "keep list" end
	if item.quest then return true, "quest" end
	if db.keepQuality and item.quality and item.quality >= db.keepQuality then return true, "quality" end
	-- Trunk may still need the other price to finish valuing a pickup.
	local filterReady = (db.source == "vendor" and item.waitingFor == "auction")
		or (db.source == "ah" and item.quality ~= 0 and item.ah and item.ah > 0)
	if item.waitingFor and not filterReady then return nil, "waiting for price" end
	local value = S.ItemValue(item, db)
	if not value then
		if db.keepUnpriced then return true, "no price" end
		return false, "no price"
	end
	if value > S.character.threshold then return true, "value", value end
	return false, "value", value
end

-- Log of items left behind, summed per item.
function S.Record(id, link, quantity, value, now, history)
	history = history or S.history
	if not id then return end
	local r = history.junk[id]
	if not r then r = { count = 0, times = 0, value = 0 }; history.junk[id] = r end
	r.link = link or r.link
	r.count = r.count + math.max(1, quantity or 1)
	r.times = r.times + 1
	r.value = r.value + (value or 0)
	r.last = now or 0
	history.seq = (history.seq or 0) + 1
	r.order = history.seq -- newest first; several items can share a second
	return r
end

-- Rows for the window, most recent first, and the totals: rows, items, value.
function S.Rows(history)
	history = history or S.history
	local rows, items, value = {}, 0, 0
	for id, r in pairs(history.junk) do
		rows[#rows + 1] = { id = id, link = r.link, count = r.count, times = r.times, value = r.value, order = r.order or 0 }
		items, value = items + r.count, value + r.value
	end
	table.sort(rows, function(a, b)
		if a.order ~= b.order then return a.order > b.order end
		return a.id < b.id
	end)
	return rows, items, value
end

function S.ClearLog(history)
	history = history or S.history
	history.recent = nil
	history.seq = 0
	for k in pairs(history.junk) do history.junk[k] = nil end
end

-- Per-character FIFO for skipped stacks only. Expire on access, never on a
-- tracking tick. Reopening a source does not extend its first-seen deadline.
local MAX_RECENT, RECENT_SECONDS = 1000, 15 * 60

local function AlreadySkipped(history, key, now)
	local recent = history.recent
	if type(recent) ~= "table" or type(recent.keys) ~= "table" or type(recent.first) ~= "table" then
		recent = { keys = {}, first = {}, head = 1, size = 0 }
		history.recent = recent
	end
	local keys, first = recent.keys, recent.first
	while recent.size > 0 do
		local oldest = keys[recent.head]
		local stamp = first[oldest]
		if now >= stamp and now - stamp < RECENT_SECONDS then break end
		first[oldest], keys[recent.head] = nil, nil
		recent.head = recent.head % MAX_RECENT + 1
		recent.size = recent.size - 1
	end
	if first[key] then return true end
	local tail = (recent.head + recent.size - 1) % MAX_RECENT + 1
	if recent.size == MAX_RECENT then
		first[keys[tail]] = nil
		recent.head = recent.head % MAX_RECENT + 1
	else
		recent.size = recent.size + 1
	end
	keys[tail], first[key] = key, now
	return false
end

-- Keys include source GUID, item, quantity and stack occurrence.
-- Unknown sources are always counted. Trunk credits pickups independently.
function S.RecordOnce(key, id, link, quantity, value, now, history)
	history = history or S.history
	now = now or (time and time()) or 0
	if key and AlreadySkipped(history, key, now) then return nil, true end
	return S.Record(id, link, quantity, value, now, history), false
end

---------------------------------------------------------------------------
-- Session: what was looted, for how long (per character, JunkNTrunkCharDB.session)
---------------------------------------------------------------------------

local MAX_GAP = 60 -- seconds; a longer gap between ticks (logout, loading) isn't counted

function S.NewSession(now)
	-- state: "idle" (not started: nothing is tracked), "running" or "paused"
	return { state = "idle", started = now, last = now, elapsed = 0, money = 0, itemValue = 0, items = {}, sources = {}, mobs = 0 }
end

-- Adds the time since the last tick while running.
function S.Tick(sess, now)
	local gap = now - (sess.last or now)
	if sess.state == "running" and gap > 0 and gap <= MAX_GAP then sess.elapsed = sess.elapsed + gap end
	sess.last = now
end

function S.Running(sess) return sess ~= nil and sess.state == "running" end

-- Sessions from before states: a paused flag, else running.
function S.UpgradeSession(sess)
	if sess.state == nil then sess.state = sess.paused and "paused" or "running" end
	sess.paused = nil
	sess.items = sess.items or {}
	sess.sources = sess.sources or {}
	sess.money = sess.money or 0
	sess.elapsed = sess.elapsed or 0
	sess.mobs = sess.mobs or 0
	-- Rebuild derived data once on load, including sessions saved by older versions.
	sess.itemValue = 0
	for _, item in pairs(sess.items) do
		sess.itemValue = sess.itemValue + item.value
	end
	return sess
end

-- Idle or paused -> running; running -> paused.
function S.ToggleSession(sess, now)
	S.Tick(sess, now)
	if sess.state == "running" then
		sess.state = "paused"
	else
		if sess.state == "idle" then sess.started = now end
		sess.state = "running"
	end
	sess.last = now
end

function S.AddMoney(sess, copper)
	if copper and copper > 0 then sess.money = sess.money + copper end
end

function S.AddLoot(sess, id, link, quantity, value)
	if not id then return end
	local r = sess.items[id]
	if not r then r = { count = 0, value = 0 }; sess.items[id] = r end
	r.link = link or r.link
	r.count = r.count + math.max(1, quantity or 1)
	r.value = r.value + (value or 0)
	sess.itemValue = sess.itemValue + (value or 0)
	sess.seq = (sess.seq or 0) + 1
	r.order = sess.seq
end

-- A mob corpse counts once however often it's opened. Returns true the first time.
function S.CountSource(sess, guid)
	if not guid or sess.sources[guid] then return false end
	if not (guid:match("^Creature%-") or guid:match("^Vehicle%-")) then return false end
	sess.sources[guid] = true
	sess.mobs = sess.mobs + 1
	return true
end

-- Full Trunk rows are sorted by value. The folded pane selects recent IDs separately.
function S.LootRows(sess)
	local rows, items, value = {}, 0, 0
	for id, r in pairs(sess.items) do
		rows[#rows + 1] = { id = id, link = r.link, count = r.count, value = r.value, kind = "looted" }
		items, value = items + r.count, value + r.value
	end
	-- By value; items worth nothing (quest items, mostly) go last, A to Z by name.
	local function name(r) return (r.link and r.link:match("%[(.-)%]") or ""):lower() end
	table.sort(rows, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		elseif a.value == 0 then
			local na, nb = name(a), name(b)
			if na ~= nb then return na < nb end
		end
		return a.id < b.id
	end)
	return rows, items, value
end

function S.SessionTotal(sess)
	return sess.money + sess.itemValue
end

-- Per hour, or nil for the first minute (the rate jumps around too much to mean anything).
function S.PerHour(amount, elapsed)
	if not elapsed or elapsed < 60 then return nil end
	return math.floor(amount * 3600 / elapsed + 0.5)
end

function S.FormatTime(seconds)
	seconds = math.floor(seconds or 0)
	local h, m = math.floor(seconds / 3600), math.floor(seconds / 60) % 60
	if h > 0 then return ("%dh %02dm"):format(h, m) end
	return ("%dm %02ds"):format(m, seconds % 60)
end
