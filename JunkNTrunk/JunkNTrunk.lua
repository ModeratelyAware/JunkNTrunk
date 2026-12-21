-- JunkNTrunk: does the autolooting itself so it can leave cheap items on the corpse.
-- Blizzard's autoloot (and Leatrix Plus "Faster looting") takes everything before an addon can choose,
-- so while JunkNTrunk is on it turns the autoLootDefault cvar off and puts it back when you turn JunkNTrunk off.
-- Hold the autoloot key (Shift by default) to loot everything, as usual.
local addonName, S = ...
local LOOT_ITEM = (Enum and Enum.LootSlotType and Enum.LootSlotType.Item) or 1

function S.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff" .. S.title .. "|r: " .. msg) end
local Print = S.Print

local lastNode, nodeWindow
local function IsSecret(v) return issecretvalue and issecretvalue(v) end

-- Trade goods herb (9) and metal & stone (7): loot of these from anything but a mob corpse is a gather, even
-- when the gather spell wasn't recognised (Tauren herb gathering) or the herb comes in its own window
-- (Cultivation's extra herb, which may have no world-object source).
local TRADEGOODS = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
local NODE_SUBCLASS = { [9] = true, [7] = true }


-- One loot window. This client fires LOOT_READY and LOOT_OPENED, each sometimes twice, so every event
-- rescans and each slot is decided once (seen). Looted slots wait in pending until LOOT_SLOT_CLEARED;
-- when none are left, JunkNTrunk closes the window, leaving the skipped items on the corpse.
local seen, pending, skipped = {}, {}, {}
local closeTimer, bagsFull, finished, held = nil, false, false, false
local gathering -- nil until this window's first slot is seen, then true/false
local slotInfo = {} -- [slot] = { id, link, quantity, value, left, counted }: for the session's Looted list
local lootOpen = false
local occurrences, baselines, waiting = {}, {}, {}
local closeRevision = 0
local bypass = false
local left = 0 -- items left behind in this window (closing), reported or not
local scanning = false -- slots clearing mid-scan must not finish before every slot is decided
local windowGen = 0 -- a delayed close only applies to the window it was meant for
local LOOT_NONE = (Enum and Enum.LootSlotType and Enum.LootSlotType.None) or 0

-- Only unknown distribution rules block the entire window. Known methods
-- reserve individual slots in LootSafety, leaving ordinary loot eligible.
local manualLoot = false
local function ManualWindow()
	if manualLoot then return true end
	if S.LootMethod() == "manual" then
		manualLoot = true
		finished = true
		if closeTimer then closeTimer:Cancel(); closeTimer = nil end
	end
	return manualLoot
end

local function Reset()
	manualLoot, bypass = false, false
	-- Cancel decisions only. Confirmed pickups can finish valuation after close.
	for _, info in pairs(waiting) do S.CancelPrice(info) end
	wipe(occurrences); wipe(baselines); wipe(waiting)
	if closeTimer then closeTimer:Cancel(); closeTimer = nil end
	wipe(seen); wipe(pending); wipe(skipped)
	bagsFull, finished, held, scanning = false, false, false, false
	left = 0
	gathering, nodeWindow = nil, nil
	wipe(slotInfo)
	windowGen = windowGen + 1
end

local function Finish()
	if finished or next(waiting) then return end
	finished = true
	if closeTimer then closeTimer:Cancel(); closeTimer = nil end
	if #skipped > 0 and S.db.report then Print("left " .. table.concat(skipped, ", ")) end
	wipe(skipped)
	-- Close only when what's left is what JunkNTrunk chose to leave. Anything else (locked, a roll) stays for you.
	if left == 0 or held then return end
	-- Next frame: closing inside the first LOOT_READY can leave the frame half open.
	local gen, revision = windowGen, closeRevision
	C_Timer.After(0, function()
		if not S.db.enabled or gen ~= windowGen or revision ~= closeRevision or held or ManualWindow() then return end
		local count = GetNumLootItems()
		for slot = 1, count do
			-- A late slot may have appeared since LOOT_READY. Leave it accessible.
			local kind = GetLootSlotType(slot)
			if kind and kind ~= LOOT_NONE then
				local item = slotInfo[slot]
				if not (item and item.left and S.SameSlot(slot, item)) then return end
			end
		end
		if count > 0 then CloseLoot() end
	end)
end

-- Debug: printed, and kept in JunkNTrunkDB.settings.debugLog (last 300 lines) so it can be read after a /reload.
local function Debug(msg)
	if not S.db.debug then return end
	Print("|cff999999" .. msg .. "|r")
	local log = S.db.debugLog or {}
	S.db.debugLog = log
	log[#log + 1] = date("%H:%M:%S ") .. msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
	while #log > 300 do table.remove(log, 1) end
end
S.Debug = Debug


-- Identify nodes before the group quality cutoff is applied. A material
-- alone can enable the price bypass, but a chest can contain ore too.
local function IsGatherWindow(spell)
	if not S.db.gatherAll then return false end
	if IsFishingLoot and IsFishingLoot() then return true, "fishing", true end
	local nodeCast = spell == 2575 or spell == 1245608 or spell == 2366
	local material, source
	for slot = 1, GetNumLootItems() do
		if GetLootSlotType(slot) == LOOT_ITEM then
			local guid, ambiguous = S.SlotSource(slot)
			if ambiguous or (source and guid and source ~= guid) then return false end
			if guid and not guid:match("^GameObject%-") then
				return spell == 8617, "skinning"
			end
			source = guid or source
			if not spell and not material and not (source and source == lastNode) then
				local get = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
				local link = GetLootSlotLink(slot)
				if get and not IsSecret(link) and link then
					local _, _, _, _, _, class, sub = get(link)
					material = not IsSecret(class) and not IsSecret(sub) and class == TRADEGOODS and NODE_SUBCLASS[sub]
				end
			end
		end
	end
	if nodeCast or (source and source == lastNode) then
		lastNode = source
		return true, "gathering node", true
	end
	if spell and not source then return true, "gather cast" end
	if material then return true, "node items", not source end
	return false
end

-- Personal containers and Pick Pocket can be tracked, but never auto-closed.
local function BypassWindow()
	bypass, finished, held = true, true, true
	if closeTimer then closeTimer:Cancel(); closeTimer = nil end
	wipe(pending)
end

-- A queued retry or close belongs to the policy in force when the window
-- opened. Leave this window to the player after an edit, even after off/on.
function S.OnLootPolicyChanged()
	if not lootOpen then return end
	BypassWindow()
	for _, info in pairs(waiting) do
		S.CancelPrice(info)
	end
	wipe(waiting)
end

local Scan
local function CaptureSlot(slot, kind, method, running)
	local old = slotInfo[slot]
	if old and not old.missingLink then
		if not S.SameSlot(slot, old, method) then
			old.manual, held = true, true
			if waiting[slot] then S.CancelPrice(old) end
			pending[slot], waiting[slot] = nil, nil
		end
		return
	end

	local info = S.ReadSlot(slot, kind, method, nil, nodeWindow)
	if old then
		if not S.ResolvedLinkMatches(old, info) then
			old.manual, old.missingLink, held, waiting[slot] = true, nil, true, nil
			return
		end
		if info.missingLink then return end
		waiting[slot] = nil
	end
	slotInfo[slot] = info
	if info.container then BypassWindow() end
	if not bypass and not info.node and info.quest and info.id and S.db.skip[info.id] then info.manual = true end
	-- A later LOOT_OPENED can add slots after a skipped-only LOOT_READY.
	closeRevision = closeRevision + 1
	if not bypass then finished = false end
	if info.manual then
		held = true
		if S.db.debug then
			Debug(("slot %d manual (method=%s quality=%s node=%s source=%s)"):format(
				slot, method, tostring(info.quality), tostring(info.node), tostring(info.guid)))
		end
		return
	end

	if info.missingLink then
		waiting[slot] = info
		local gen = windowGen
		C_Timer.After(0.3, function()
			if gen ~= windowGen or waiting[slot] ~= info or bypass or not S.db.enabled then return end
			Scan("PRICE_READY")
			if waiting[slot] == info then
				info.manual, info.missingLink, held, waiting[slot] = true, nil, true, nil
			end
		end)
		return
	end
	if info.guid and info.id then
		local key = info.guid .. ":" .. info.id .. ":" .. tostring(info.quantity)
		occurrences[key] = (occurrences[key] or 0) + 1
		info.key = key .. ":" .. occurrences[key]
	end
	if not running then return end
	info.session = S.session
	info.observe = bypass or not S.db.enabled
	S.CountSource(S.session, info.guid)
	if kind == LOOT_ITEM then
		S.ObserveInventory(info, baselines)
		local ok, err = pcall(S.PriceItem, info)
		if not ok then info.priceError = err end
	end
end

local function Capture()
	local running = S.Running(S.session)
	if not running and not S.db.enabled then return end
	local method = S.LootMethod()
	for slot = 1, GetNumLootItems() do
		local kind = GetLootSlotType(slot)
		if kind and kind ~= LOOT_NONE then CaptureSlot(slot, kind, method, running) end
	end
end

-- Multiple slots can clear in one frame. Rebuild the visible list once.
local refreshPending = false
local function LootChanged()
	if refreshPending or not S.OnChanged then return end
	refreshPending = true
	C_Timer.After(0, function()
		refreshPending = false
		S.Changed()
	end)
end

local function StorePickup(info)
	if info.session ~= S.session then return end
	S.AddLoot(info.session, info.id, info.link, info.quantity, info.value)
	LootChanged()
end

local function CreditPickup(info)
	-- Shift, gathering and client-managed pickups need no filtering delay.
	-- Only the session valuation waits when the client cache is cold.
	if info.waitingFor and not info.priceError then
		S.AwaitPrice(info, StorePickup)
	else
		StorePickup(info)
	end
end

local function CountCleared(slot)
	local info = slotInfo[slot]
	-- A different addon may already have populated this index with another item.
	if info and slot <= GetNumLootItems() then
		local kind = GetLootSlotType(slot)
		if kind and kind ~= LOOT_NONE and not S.SameSlot(slot, info) then
			info.manual, held = true, true
		end
	end
	if not S.CanCredit(info, S.session) then return end
	info.counted = true
	if info.id then
		S.ConfirmPickup(info, CreditPickup)
	end
end

local function WaitForPrice(slot, item)
	local gen = windowGen
	waiting[slot] = item
	S.AwaitPrice(item, function()
		if gen ~= windowGen or waiting[slot] ~= item then return end
		waiting[slot] = nil
		if not lootOpen or not S.db.enabled or bypass or ManualWindow() then return end
		if not item.priced or item.priceError or not S.SameSlot(slot, item) then
			item.manual, held = true, true
			return
		end
		Scan("PRICE_READY")
	end)
end

local function DecideSlot(item)
	if item.priceError then error(item.priceError) end
	if not item.waitingFor then S.PriceItem(item) end
	return S.Decide(item)
end

Scan = function(event, autoLoot, fromItem)
	if S.db.debug then
		Debug(("%s autoLoot=%s fromItem=%s items=%d cvar=%s shift=%s enabled=%s finished=%s"):format(event,
			tostring(autoLoot), tostring(fromItem), GetNumLootItems(), tostring(GetCVar("autoLootDefault")),
			tostring(IsModifiedClick("AUTOLOOTTOGGLE")), tostring(S.db.enabled), tostring(finished)))
	end
	if not lootOpen then
		S.BeginLootCastWindow()
		if not S.db.enabled then BypassWindow() end
	end
	lootOpen = true
	-- Inspect client autoloot before capture so passive tracking has an owner.
	if fromItem == true or autoLoot or (event ~= "PRICE_READY" and IsModifiedClick("AUTOLOOTTOGGLE")) then BypassWindow() end
	if S.db.enabled and event == "LOOT_READY" and S.BlizzardAutoloot() then
		-- Client autoloot may already have started this window. Reclaim
		-- filtering for the next window without racing this one.
		BypassWindow()
		C_Timer.After(0, function()
			if S.db.enabled then S.TakeOverAutoloot() end
		end)
	end
	if ManualWindow() then
		Debug("  loot ownership uncertain - leaving window under manual control")
		return
	end
	if gathering == nil and GetNumLootItems() > 0 then
		local why
		local spell, pocket = S.TakeLootCast()
		if pocket then
			BypassWindow()
			gathering = false
		else
			gathering, why, nodeWindow = IsGatherWindow(spell)
		end
		if gathering then
			Debug("  gathering (" .. why .. ") - looting everything")
		end
	end
	Capture()
	if not S.db.enabled or finished or scanning then return end
	if S.BlizzardAutoloot() then S.TakeOverAutoloot() end
	local gen = windowGen
	local logged = false
	scanning = true
	for slot = GetNumLootItems(), 1, -1 do
		local item = slotInfo[slot]
		if item and not item.manual and not waiting[slot] and not seen[slot] then
			seen[slot] = true
			local take, reason, value = true, "money/currency"
			if item.kind == LOOT_ITEM then
				if gathering then
					reason = "gathering"
				else
					local ok
					ok, take, reason, value = pcall(DecideSlot, item)
					if not ok then
						if not S.warned then
							S.warned = true
							Print("|cffff4040error deciding a loot slot, leaving it open:|r " .. tostring(take))
						end
						item.manual, held, reason = true, true, "error"
					end
				end
			end
			if S.db.debug then
				Debug(("%d %s x%s vendor %s ah %s -> %s (%s)"):format(slot, item.link or tostring(item.name),
					tostring(item.quantity), tostring(item.vendor), tostring(item.ah), take == nil and "wait" or take and "loot" or "leave", reason))
			end
			if item.manual or not S.SameSlot(slot, item) then
				item.manual, held = true, true
			elseif take == nil then
				seen[slot] = nil
				WaitForPrice(slot, item)
			elseif not take then
				left = left + 1
				item.left = true
				local _, again = S.RecordOnce(item.key, item.id, item.link, item.quantity, value, time())
				if not again then
					if S.db.report then
						skipped[#skipped + 1] = (item.link or "?") .. (value and (" " .. S.FormatMoney(value)) or "")
					end
					logged = true
				end
			else
				pending[slot] = true
				item.requested = true
				LootSlot(slot)
				if gen ~= windowGen or manualLoot or bypass then scanning = false; return end
			end
		end
	end
	scanning = false
	if logged then LootChanged() end
	if GetNumLootItems() == 0 then
		-- An empty window (the client opens some for corpses with nothing left): close it.
		if event == "LOOT_OPENED" and S.LootMethod() ~= "master" then
			Debug("  empty - closing")
			C_Timer.After(0, function()
				if S.db.enabled and gen == windowGen and not held and not ManualWindow() and S.LootMethod() ~= "master" and GetNumLootItems() == 0 then
					CloseLoot()
				end
			end)
		end
		return
	end
	if not next(pending) then
		if next(seen) then Finish() end
	elseif not closeTimer then
		-- The server drops a loot request sent too soon after another: ask again for slots that haven't
		-- cleared. After a few tries (full bags, a failed loot) the window stays open for you.
		local tries = 0
		closeTimer = C_Timer.NewTicker(0.4, function(ticker)
			if gen ~= windowGen or not S.db.enabled or finished then ticker:Cancel(); return end
			if ManualWindow() then return end
			tries = tries + 1
			for slot in pairs(pending) do
				if not S.SameSlot(slot, slotInfo[slot]) then
					-- Disappearance alone does not prove the player received it.
					slotInfo[slot].manual, held = true, true
					pending[slot] = nil
				elseif tries <= 4 and not bagsFull then
					Debug("  retry slot " .. slot)
					LootSlot(slot)
					if gen ~= windowGen or manualLoot or bypass then return end
				end
			end
			if not next(pending) then
				ticker:Cancel(); closeTimer = nil
				Finish()
			elseif tries > 4 or bagsFull then
				ticker:Cancel(); closeTimer = nil
				Debug("  slots didn't clear - window stays open")
				if bagsFull then Print("bags full - loot window left open.") end
				held = true
				Finish()
			end
		end)
	end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("LOOT_READY")
f:RegisterEvent("LOOT_OPENED")
f:RegisterEvent("LOOT_SLOT_CLEARED")
f:RegisterEvent("LOOT_CLOSED")
f:RegisterEvent("UI_ERROR_MESSAGE")
f:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
f:RegisterEvent("CHAT_MSG_MONEY")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
f:RegisterEvent("ITEM_DATA_LOAD_RESULT")
f:RegisterEvent("LOOT_BIND_CONFIRM")
f:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
f:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
f:RegisterUnitEvent("UNIT_SPELLCAST_FAILED_QUIET", "player")
f:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
	if event == "ADDON_LOADED" and arg1 == addonName then
		S.LoadCharacter()
	elseif event == "UNIT_SPELLCAST_SENT" then
		S.StartLootCast(arg1, arg2, arg3, arg4)
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		S.EndLootCast(arg1, arg2, arg3, true)
	elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_FAILED_QUIET" then
		S.EndLootCast(arg1, arg2, arg3, false)
	elseif event == "LOOT_BIND_CONFIRM" and lootOpen then
		held = true
		if not IsSecret(arg1) and arg1 then pending[arg1] = nil else wipe(pending) end
	elseif event == "PLAYER_LOGIN" then
		S.BuildGatherSpells()
		S.session.last = time()
		C_Timer.NewTicker(1, function()
			if not S.Running(S.session) then return end
			S.Tick(S.session, time())
			if S.OnClockTick then S.OnClockTick() end
		end)
		S.SyncAutoloot()
		if S.OnReady then S.OnReady() end
		S.WarnLootConflicts()
	elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
		Scan(event, arg1, arg2)
	elseif event == "LOOT_SLOT_CLEARED" then
		if not lootOpen or IsSecret(arg1) or not arg1 or ManualWindow() then return end
		CountCleared(arg1)
		if waiting[arg1] then
			local item = waiting[arg1]
			S.CancelPrice(item)
			item.manual, item.missingLink, waiting[arg1], held = true, nil, nil, true
		end
		if S.db.debug then Debug("LOOT_SLOT_CLEARED " .. tostring(arg1) .. (pending[arg1] and " (ours)" or "")) end
		if pending[arg1] then
			pending[arg1] = nil
			if not next(pending) and not finished and not scanning and next(seen) then Finish() end
		end
	elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
		if not IsSecret(arg1) and arg1 then S.ItemDataReceived(arg1, arg2) end
	elseif event == "BAG_UPDATE_DELAYED" then
		S.InventoryUpdated(CreditPickup)
	elseif event == "CHAT_MSG_MONEY" then
		if not S.Running(S.session) then return end
		local copper = S.LootCopper(arg1)
		if copper then
			S.AddMoney(S.session, copper)
			LootChanged()
		end
	elseif event == "LOOT_CLOSED" then
		Debug("LOOT_CLOSED")
		S.CloseLootCastWindow()
		lootOpen = false
		Reset()
	elseif event == "UI_ERROR_MESSAGE" then
		if lootOpen and not IsSecret(arg2) and arg2 and (arg2 == ERR_INV_FULL or arg2 == ERR_ITEM_MAX_COUNT) then
			bagsFull = next(pending) ~= nil
		end
	end
end)
