-- Frame-free projections. Row tables belong to the view, never to SavedVariables.
local _, S = ...

function S.SettingsSummary()
	local d = S.db
	return { enabled = d.enabled, report = d.report, debug = d.debug, threshold = S.character.threshold, source = d.source,
		keepQuality = d.keepQuality, keepUnpriced = d.keepUnpriced, gatherAll = d.gatherAll }
end

function S.FilterOffText()
	local enabled = S.BlizzardAutoloot()
	if enabled == nil or S.character.autoLootWas then return "off - check Blizzard Auto Loot." end
	return "off - Blizzard autoloot " .. (enabled and "on." or "off.")
end

function S.IsEnabled() return S.db.enabled end
function S.ThresholdText() return (S.FormatMoney(S.character.threshold):gsub(" ", "")) end
function S.SessionState() return S.session.state end

-- Narrow layouts only. Never round the underlying session or history values.
function S.CompactMoney(copper)
	local gold = copper / 10000
	if gold >= 1000000 then return ("%.1fM g"):format(gold / 1000000) end
	if gold >= 1000 then return ("%.1fk g"):format(gold / 1000) end
	if gold >= 1 then return ("%.2fg"):format(gold) end
	return (S.FormatMoney(copper):gsub(" ", ""))
end

-- The clock path must never build lists, sort or request item data.
function S.ClockValues()
	local session = S.session
	return S.FormatTime(session.elapsed), S.PerHour(S.SessionTotal(session), session.elapsed)
end

local function RuleRows(db, lookup)
	local rows = {}
	for _, rule in ipairs({ "keep", "skip" }) do
		for id in pairs(db[rule]) do
			local name, link = lookup(id)
			rows[#rows + 1] = { id = id, link = link, rule = rule, kind = "rule",
				sortName = (name or ("item " .. id)):lower() }
		end
	end
	table.sort(rows, function(a, b)
		if a.rule ~= b.rule then return a.rule == "keep" end
		if a.sortName ~= b.sortName then return a.sortName < b.sortName end
		return a.id < b.id
	end)
	return rows
end

local function Size(list)
	local n = 0
	for _ in pairs(list) do n = n + 1 end
	return n
end

-- Only six recent IDs can be displayed. Keep a bounded selection instead
-- of projecting and sorting a second full set of rows on every pickup.
S.STRIP_LIMIT = 6
local function Recent(items, totals)
	local rows, count, value = {}, 0, 0
	for id, item in pairs(items) do
		if totals then
			count, value = count + item.count, value + item.value
		end
		local order = item.order or 0
		local pos = math.min(#rows + 1, S.STRIP_LIMIT)
		local last = rows[pos]
		if not last or order > last.order or (order == last.order and id < last.id) then
			local entry = last or {}
			while pos > 1 do
				local prev = rows[pos - 1]
				if prev.order > order or (prev.order == order and prev.id < id) then break end
				rows[pos] = prev
				pos = pos - 1
			end
			entry.id, entry.order = id, order
			rows[pos] = entry
		end
	end
	return rows, count, value
end

function S.PaneModel(pane, collapsed, lookup)
	local db, session = S.db, S.session
	local model = { state = session.state, enabled = db.enabled, debug = db.debug }
	model.elapsed, model.rate = S.ClockValues()
	if pane == "rules" then
		model.keep, model.skip = Size(db.keep), Size(db.skip)
		if not collapsed then model.rows = RuleRows(db, lookup) end
	elseif collapsed then
		if pane == "junk" then
			local count, total = 0, 0
			for _, item in pairs(S.history.junk) do
				count, total = count + item.count, total + item.value
			end
			model.junkCount, model.junkValue = count, total
		end
	elseif pane == "junk" then
		model.rows, model.junkCount, model.junkValue = S.Rows()
		for _, row in ipairs(model.rows) do row.kind = "junk" end
		model.strip = Recent(session.items)
	else
		model.rows = S.LootRows(session)
		model.strip, model.junkCount, model.junkValue = Recent(S.history.junk, true)
		model.showStart = session.state == "idle" and #model.rows == 0
	end
	return model
end
