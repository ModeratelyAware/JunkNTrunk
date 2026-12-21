-- Run from the project root: lua5.1 tests/loot.lua. Drives JunkNTrunk.lua's loot events against a fake client.
local n = 0
local function check(v, msg) n = n + 1; if not v then error("FAILED: " .. msg, 2) end end
local handler, timers, cvar, closed, looted, printed = nil, {}, "1", 0, {}, {}
local slots
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
local money = 0
function GetMoney() return money end
function time() return 100 end
local clock = 0
function GetTime() return clock end
date = os.date
Enum = { LootSlotType = { None = 0, Item = 1, Money = 2 } }
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) printed[#printed + 1] = m end }
local registered = {}
function CreateFrame() return { RegisterEvent = function(_, event) registered[event] = true end,
	RegisterUnitEvent = function(_, event, unit) registered[event] = unit end, SetScript = function(_, _, fn) handler = fn end } end
C_Timer = {
	After = function(_, fn) timers[#timers + 1] = fn end,
	NewTimer = function(_, fn) local t = { fn = fn, Cancel = function(self) self.fn = nil end }; timers[#timers + 1] = t; return t end,
	NewTicker = function(_, fn)
		local t = { Cancel = function(self) self.dead = true end }
		t.fn = function() if not t.dead then fn(t); if not t.dead then timers[#timers + 1] = t end end end
		timers[#timers + 1] = t; return t
	end,
}
local function runTimers() local t = timers; timers = {}; for _, x in ipairs(t) do if type(x) == "function" then x() elseif x.fn then x.fn() end end end
function GetCVar() return cvar end
function SetCVar(_, v) cvar = v end
function IsModifiedClick() return false end
function GetNumLootItems() return #slots end
function GetLootSlotType(i) return slots[i].gone and 0 or slots[i].type end
function GetLootSlotInfo(i) local s = slots[i]; return nil, s.name, s.qty, nil, s.quality, s.locked, s.quest end
function GetLootSlotLink(i) local s = slots[i]; return s.id and ("|Hitem:" .. s.id .. ":|h[" .. s.name .. "]|h") end
C_Item = {}
local cold, vendor, requested = {}, {}, {}
function C_Item.GetItemInfo(link)
	local id = type(link) == "number" and link or tonumber(link:match("item:(%d+)"))
	if cold[id] then return nil end
	return "Item" .. id, nil, nil, nil, nil, nil, nil, nil, nil, nil, vendor[id] or (id == 1 and 5 or 50000)
end
function C_Item.RequestLoadItemDataByID(id)
	requested[id] = (requested[id] or 0) + 1
end
function LootSlot(i)
	looted[#looted + 1] = i; slots[i].gone = true; handler(nil, "LOOT_SLOT_CLEARED", i)
	for _, x in ipairs(slots) do if not x.gone then return end end
	slots = {}; handler(nil, "LOOT_CLOSED") -- the client closes an emptied window itself
end
function CloseLoot() closed = closed + 1; handler(nil, "LOOT_CLOSED") end
SlashCmdList = {}

GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
YOU_LOOT_MONEY = "You loot %s"
YOU_LOOT_MONEY_GUILD = "You loot %s (%s deposited to guild bank)"
LOOT_MONEY_SPLIT = "Your share of the loot is %s."
LOOT_MONEY_SPLIT_GUILD = "Your share of the loot is %s. (%s deposited to guild bank)"
local S = {}
for _, file in ipairs({ "Core", "Actions", "Prices", "LootSafety", "LootCasts", "Ownership", "Money", "Compatibility", "JunkNTrunk", "Presentation", "Commands" }) do
	assert(loadfile("JunkNTrunk/" .. file .. ".lua"))("JunkNTrunk", S)
end
for _, suffix in ipairs({ "SENT", "SUCCEEDED", "INTERRUPTED", "FAILED", "FAILED_QUIET" }) do
	check(registered["UNIT_SPELLCAST_" .. suffix] == "player", "only player casts registered for " .. suffix)
end
JunkNTrunkDB = { threshold = 5, keep = { [1] = true }, autoLootWas = "1" }
handler(nil, "ADDON_LOADED", "JunkNTrunk")
check(S.db == JunkNTrunkDB.settings and S.character.threshold == 10000 and not S.db.keep[1] and not S.db.autoLootWas, "ignore old account settings")
handler(nil, "PLAYER_LOGIN")
check(cvar == "0", "autoloot taken over")

-- A cheap item (id 1, 5c), a dear one (id 2, 5g) and money; events fire 3 times.
slots = { { type = 1, id = 1, name = "Junk", qty = 1, quality = 0 }, { type = 1, id = 2, name = "Silk", qty = 1, quality = 1 }, { type = 2, name = "5 Copper", qty = 0 } }
handler(nil, "LOOT_READY", false); handler(nil, "LOOT_READY", false); handler(nil, "LOOT_OPENED", false)
table.sort(looted)
check(#looted == 2 and looted[1] == 2 and looted[2] == 3, "looted silk and money once each")
check(S.history.junk[1] and S.history.junk[1].count == 1 and S.history.junk[1].times == 1, "junk logged once")
check(not S.history.junk[2], "silk not logged")
runTimers()
check(closed == 1, "window closed after looting")

-- Everything worth looting: no close call needed but no errors either.
looted, closed = {}, 0
slots = { { type = 1, id = 2, name = "Silk", qty = 1, quality = 1 } }
handler(nil, "LOOT_READY", false); handler(nil, "LOOT_OPENED", false)
runTimers()
check(#looted == 1, "all looted, the client closes it")
handler(nil, "LOOT_CLOSED")

-- A slot that never clears (bags full): stays open; otherwise closes after the timer.
looted, closed = {}, 0
LootSlot = function(i) looted[#looted + 1] = i; handler(nil, "UI_ERROR_MESSAGE", 1, "Inventory is full.") end
ERR_INV_FULL = "Inventory is full."
slots = { { type = 1, id = 2, name = "Silk", qty = 1, quality = 1 }, { type = 1, id = 1, name = "Junk", qty = 1, quality = 0 } }
handler(nil, "LOOT_READY", false)
runTimers(); runTimers()
check(closed == 0, "bags full: left open")
-- An unexpected policy failure should leave the item available for manual pickup.
looted = {}
LootSlot = function(i) looted[#looted + 1] = i end
local decide = S.Decide; S.Decide = function() error("boom") end
handler(nil, "LOOT_CLOSED")
slots = { { type = 1, id = 1, name = "Junk", qty = 1, quality = 0 } }
handler(nil, "LOOT_READY", false)
runTimers()
check(#looted == 0 and closed == 0, "decision errors leave the window open")
S.Decide = decide
handler(nil, "LOOT_CLOSED")

-- A locked slot next to a skipped one: the window is not closed.
looted, closed = {}, 0
LootSlot = function(i) looted[#looted + 1] = i end
local info = GetLootSlotInfo
GetLootSlotInfo = function(i) local s = slots[i]; return nil, s.name, s.qty, nil, s.quality, s.locked, false end
slots = { { type = 1, id = 2, name = "Silk", qty = 1, quality = 1, locked = true }, { type = 1, id = 1, name = "Junk", qty = 1, quality = 0 } }
handler(nil, "LOOT_READY", false); runTimers(); runTimers()
check(#looted == 0 and closed == 0, "locked: left open")
handler(nil, "LOOT_CLOSED")
GetLootSlotInfo = info

-- An empty window is closed.
closed = 0
slots = {}
handler(nil, "LOOT_READY", false); handler(nil, "LOOT_OPENED", false); runTimers()
check(closed == 1, "empty window closed")

-- A dropped loot request is retried, then the skipped-only window closes.
looted, closed = {}, 0
local drops = 1
LootSlot = function(i)
	looted[#looted + 1] = i
	if i == 2 and drops > 0 then drops = drops - 1; return end -- the server ignores the first ask
	slots[i].gone = true; handler(nil, "LOOT_SLOT_CLEARED", i)
end
slots = { { type = 1, id = 1, name = "Junk", qty = 1, quality = 0 }, { type = 1, id = 2, name = "Silk", qty = 1, quality = 1 } }
handler(nil, "LOOT_READY", false)
for _ = 1, 4 do runTimers() end
check(slots[2].gone and closed == 1, "retried and closed")
handler(nil, "LOOT_CLOSED")

-- Reopening the same corpse: the junk is counted once, and the window still closes.
function GetLootSourceInfo(i) return "Creature-0-1-2-3-4-CORPSE" end
LootSlot = function(i) slots[i].gone = true; handler(nil, "LOOT_SLOT_CLEARED", i) end
S.ClearLog()
for _ = 1, 2 do
	closed = 0
	slots = { { type = 1, id = 1, name = "Junk", qty = 3, quality = 0 } }
	handler(nil, "LOOT_READY", false); handler(nil, "LOOT_OPENED", false); runTimers()
	check(closed == 1, "skipped-only window closes, open " .. _)
end
check(S.history.junk[1].count == 3 and S.history.junk[1].times == 1, "counted once per corpse")
function GetLootSourceInfo(i) return "Creature-0-1-2-3-4-OTHER" end
closed = 0
slots = { { type = 1, id = 1, name = "Junk", qty = 3, quality = 0 } }
handler(nil, "LOOT_READY", false); runTimers()
check(S.history.junk[1].count == 6, "another corpse counts")
handler(nil, "LOOT_CLOSED")

-- Gathering loots everything and logs nothing.
S.ClearLog()
local function lootJunk(source)
	function GetLootSourceInfo() return source end
	looted, closed = {}, 0
	LootSlot = function(i) looted[#looted + 1] = i; slots[i].gone = true; handler(nil, "LOOT_SLOT_CLEARED", i) end
	slots = { { type = 1, id = 1, name = "Junk", qty = 1, quality = 0 } }
	handler(nil, "LOOT_READY", false); runTimers()
	handler(nil, "LOOT_CLOSED")
end
C_Spell = { GetSpellName = function(id) return ({ [2575] = "Mining", [8617] = "Skinning" })[id] end }
handler(nil, "PLAYER_LOGIN")
clock = 100; handler(nil, "UNIT_SPELLCAST_SENT", "player", "Copper Vein", "cast-1", 2575)
clock = 103; lootJunk("GameObject-0-1-2-3-4-1731-5")
check(#looted == 1 and not next(S.history.junk), "mining cast: looted, not logged")
lootJunk("GameObject-0-1-2-3-4-2843-6") -- a chest right after: the cast was used up
check(#looted == 0 and S.history.junk[1], "chest after a gather is junk")
S.ClearLog()
clock = 200; handler(nil, "UNIT_SPELLCAST_SENT", "player", "Boar", "cast-2", 8617)
clock = 215; lootJunk("Creature-0-1-2-3-4-99-7")
check(#looted == 0, "a cast too long ago doesn't count")
S.ClearLog()
function IsFishingLoot() return true end
lootJunk("GameObject-0-1-2-3-4-35591-8")
check(#looted == 1 and not next(S.history.junk), "fishing loots everything")
IsFishingLoot = nil
C_Item.GetItemInfoInstant = function() return 2770, nil, nil, nil, nil, 7, 7 end -- copper ore
lootJunk("GameObject-0-1-2-3-4-1731-9")
check(#looted == 1, "a node told by its ore")
lootJunk(nil) -- a herb window with no source (Cultivation's extra herb)
check(#looted == 1, "sourceless herb window is a gather")
lootJunk("Creature-0-1-2-3-4-99-11") -- a mob dropping ore is still junk
check(#looted == 0, "mob ore is junk")
S.db.gatherAll = false
function IsFishingLoot() return true end
lootJunk("GameObject-0-1-2-3-4-35591-10")
check(#looted == 0, "gathering setting off: junk")
-- Session: looted items are counted when their slot clears, skipped ones aren't; coin while looting counts.
S.db.gatherAll = true; IsFishingLoot = nil
S.ResetSession()
check(S.session.state == "idle", "reset is idle")
function GetLootSourceInfo() return "Creature-0-1-2-3-4-50-70" end
slots = { { type = 1, id = 2, name = "Silk", qty = 2, quality = 1 } }
handler(nil, "LOOT_READY", false); runTimers(); handler(nil, "LOOT_CLOSED")
check(not next(S.session.items) and S.session.mobs == 0, "idle: nothing tracked")
S.TogglePause()
function GetLootSourceInfo() return "Creature-0-1-2-3-4-50-77" end
LootSlot = function(i) slots[i].gone = true; handler(nil, "LOOT_SLOT_CLEARED", i); handler(nil, "LOOT_SLOT_CLEARED", i) end
C_Item.GetItemInfoInstant = function() return 1, nil, nil, nil, nil, 15, 0 end
slots = { { type = 1, id = 1, name = "Junk", qty = 1, quality = 0 }, { type = 1, id = 2, name = "Silk", qty = 2, quality = 1 }, { type = 2, name = "Coin", qty = 0 } }
handler(nil, "LOOT_READY", false)
money = 37; handler(nil, "PLAYER_MONEY")
handler(nil, "CHAT_MSG_MONEY", "You loot 37 Copper")
handler(nil, "LOOT_OPENED", false); runTimers(); handler(nil, "LOOT_CLOSED")
check(S.session.items[2] and S.session.items[2].count == 2 and S.session.items[2].value == 100000, "silk in session once")
check(not S.session.items[1], "skipped junk not in session")
check(S.session.money == 37 and S.session.mobs == 1, "coin and mob counted")
clock = 500; money = 1037; handler(nil, "PLAYER_MONEY")
check(S.session.money == 37, "coin away from loot doesn't count")

local prices, refreshes = 0, 0
Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function()
	prices = prices + 1
	return 70000
end } } }
S.OnChanged = function() refreshes = refreshes + 1 end
S.db.source = "vendor"
slots = { { type = 1, id = 3, name = "Ore", qty = 2, quality = 1 },
	{ type = 1, id = 4, name = "Cloth", qty = 1, quality = 1 } }
handler(nil, "LOOT_READY", false)
handler(nil, "LOOT_OPENED", false)
runTimers()
check(prices == 2, "one auction lookup per slot across repeated events")
check(refreshes == 1, "one UI update per frame")
check(S.session.items[3].value == 140000, "session uses best price with vendor filtering")
handler(nil, "LOOT_CLOSED")
closed = 0
slots = {}
handler(nil, "LOOT_OPENED", false)
slots[1] = { type = 1, id = 2, name = "Late", qty = 1, quality = 1 }
runTimers()
check(closed == 0, "empty close does not hide late loot")
handler(nil, "LOOT_CLOSED")
slots = { { type = 1, id = 1, name = "Trash", qty = 1, quality = 0 } }
handler(nil, "LOOT_READY", false)
slots[2] = { type = 1, id = 2, name = "Late", qty = 1, quality = 1 }
runTimers()
check(closed == 0, "skipped close does not hide late loot")
handler(nil, "LOOT_CLOSED")
local quality = S.db.keepQuality
SlashCmdList.JUNKNTRUNK("quality 2.5")
check(S.db.keepQuality == quality, "reject fractional quality")
SlashCmdList.JUNKNTRUNK("skip -1")
check(not S.db.skip[-1], "reject negative item ID")

-- The master looter decides who receives each slot. A clear proves no ownership.
local method = "master"
function GetLootMethod() return method end
S.ClearLog()
looted, closed = {}, 0
LootSlot = function(i) looted[#looted + 1] = i end
slots = { { type = 1, id = 1, name = "Trash", qty = 1, quality = 0 },
	{ type = 1, id = 99, name = "Award", qty = 1, quality = 4 } }
handler(nil, "LOOT_READY", false)
handler(nil, "LOOT_OPENED", false)
handler(nil, "LOOT_SLOT_CLEARED", 2)
runTimers()
check(#looted == 0 and closed == 0, "unknown master threshold leaves items manual")
check(not S.session.items[99] and not next(S.history.junk), "other players' awards never enter Trunk or Junk")
handler(nil, "LOOT_CLOSED")
GetLootMethod = nil
C_PartyInfo = { GetLootMethod = function() return method end }
function GetLootThreshold() return 2 end
method = 2
slots = {}
handler(nil, "LOOT_OPENED", false)
runTimers()
check(closed == 0, "numeric master method protects empty window")
handler(nil, "LOOT_CLOSED")
method = 3
slots = { { type = 1, id = 1, name = "Trash", qty = 1, quality = 0 } }
handler(nil, "LOOT_READY", false)
method = 2
runTimers()
check(closed == 1, "below-threshold junk can still close after master loot begins")
handler(nil, "LOOT_CLOSED")
method = 1 -- direct loot, no group roll
slots = { { type = 1, id = 99, name = "Award", qty = 1, quality = 4 } }
handler(nil, "LOOT_READY", false)
check(#looted == 1, "normal looting resumes after master window")
method = 2
runTimers()
handler(nil, "LOOT_SLOT_CLEARED", 1)
check(#looted == 1 and not S.session.items[99], "master loot cancels retries and attribution")
handler(nil, "LOOT_CLOSED")
method = nil
closed = 0
function IsMasterLooter() return true end
handler(nil, "LOOT_OPENED", false)
runTimers()
check(#looted == 1 and closed == 0, "role alone protects master looter")
handler(nil, "LOOT_CLOSED")

IsMasterLooter = nil
method = 1
S.ResetSession()
S.TogglePause()
local function item(id, quality, quantity)
	return { type = 1, id = id, name = "Item" .. id, qty = quantity or 1, quality = quality or 0 }
end
local function open(t)
	handler(nil, "LOOT_CLOSED")
	runTimers()
	closed, looted, slots = 0, {}, t
	handler(nil, "LOOT_READY", false)
end
local function clear(i)
	slots[i].gone = true
	handler(nil, "LOOT_SLOT_CLEARED", i)
end
S.ClearLog()
local locked = item(1)
locked.locked = true
open({ locked })
runTimers()
check(closed == 0 and not next(S.history.junk), "locked cheap item cannot close or log")
local award = item(90, 4)
award.locked = true
open({ award })
clear(1)
check(not S.session.items[90], "locked item clearing is not ownership")
for _, mode in ipairs({ 3, 4, "group", "needbeforegreed" }) do
	method = mode
	open({ item(91, 2), item(2, 1) })
	check(#looted == 1 and looted[1] == 2, "only below-threshold direct slot requested in " .. mode)
	clear(2)
	clear(1)
	check(not S.session.items[91], "no credit for another player's roll in " .. mode)
end
method = 1
open({ item(1) })
slots[1] = item(92, 4)
runTimers()
check(closed == 0, "replacement prevents close")
open({ item(92, 4) })
slots[1] = item(1)
runTimers()
clear(1)
check(#looted == 1 and not S.session.items[92], "no retry or credit for replacement")
open({ item(93, 4) })
slots[1].locked = true
runTimers()
check(#looted == 1 and closed == 0, "new lock prevents retry")
open({ item(94, 4) })
slots[1].gone = true
runTimers()
check(not S.session.items[94], "missing slot alone is not ownership")
open({ item(1) })
slots[2] = item(95, 4)
handler(nil, "LOOT_OPENED", false)
runTimers()
check(#looted == 2 and looted[1] == 2 and closed == 0, "late slot processed and old close cancelled")
clear(2)
runTimers()
check(closed == 1 and S.session.items[95].count == 1, "new close after late slot clears")
open({ item(1), item(96, 4) })
handler(nil, "LOOT_BIND_CONFIRM", 2)
runTimers()
check(#looted == 1 and closed == 0, "no retries or close during bind confirmation")
ERR_ITEM_MAX_COUNT = "Unique"
open({ item(97, 4) })
handler(nil, "UI_ERROR_MESSAGE", 1, ERR_ITEM_MAX_COUNT)
runTimers()
check(#looted == 1 and closed == 0, "unique cap stops retries")
S.ClearLog()
for pass = 1, 2 do
	if pass == 2 then
		handler(nil, "LOOT_CLOSED")
		S.LoadCharacter()
	end
	open({ item(1, 0, 3), item(1, 0, 3) })
	runTimers()
	check(S.history.junk[1].count == 6 and S.history.junk[1].times == 2, "count identical stacks once each across reopen")
end
open({ item(98, 4) })
S.ResetSession()
S.TogglePause()
clear(1)
check(not S.session.items[98], "old session cannot credit new session")
handler(nil, "LOOT_CLOSED")
money = money + 100
handler(nil, "PLAYER_MONEY")
check(S.session.money == 0, "ignore unrelated income after item-only loot")
local function coins() return { type = 2, name = "Coin", qty = 0 } end
open({ coins() })
money = money + 105000
handler(nil, "PLAYER_MONEY")
clear(1)
check(S.session.money == 0, "combined wallet change is not evidence of loot")
handler(nil, "CHAT_MSG_MONEY", "You loot 50 Silver")
check(S.session.money == 5000, "only the 50 silver loot contributes")
open({ coins() })
money = money + 100000
handler(nil, "PLAYER_MONEY")
handler(nil, "CHAT_MSG_MONEY", "You loot 50 Silver")
clear(1)
handler(nil, "LOOT_CLOSED")
money = money + 5000
handler(nil, "PLAYER_MONEY")
check(S.session.money == 10000, "unrelated income before clear and delayed balance ignored")
handler(nil, "CHAT_MSG_MONEY", "Your share of the loot is 50 Silver.")
check(S.session.money == 15000, "party split without an open window")
check(S.PerHour(S.SessionTotal(S.session), 1800) == 30000, "three half-gold receipts in half an hour give 3 GPH")
handler(nil, "CHAT_MSG_MONEY", "You loot 1 Gold, 2 Silver, 3 Copper (4 Silver deposited to guild bank)")
check(S.session.money == 25203, "guild contribution excluded")
handler(nil, "CHAT_MSG_MONEY", "Your share of the loot is 12 Copper. (2 Copper deposited to guild bank)")
check(S.session.money == 25215, "guild party split")
handler(nil, "CHAT_MSG_MONEY", "You receive 8 Gold")
handler(nil, "CHAT_MSG_MONEY", "You loot 1 Gold, 9 Unknown")
handler(nil, "CHAT_MSG_MONEY", nil)
check(S.session.money == 25215, "ignore unrelated or unreadable messages")
S.TogglePause()
handler(nil, "CHAT_MSG_MONEY", "You loot 1 Gold")
check(S.session.money == 25215, "paused receipts ignored")
S.ResetSession()
handler(nil, "CHAT_MSG_MONEY", "You loot 1 Gold")
check(S.session.money == 0, "idle receipts ignored")
S.TogglePause()
handler(nil, "PLAYER_MONEY")
check(S.session.money == 0, "no delayed balance credit after reset")
for _, event in ipairs({ "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET" }) do
	handler(nil, "UNIT_SPELLCAST_SENT", "player", "node", "cast", 2575)
	handler(nil, event, "player", "cast", 2575)
	open({ item(1) })
	check(#looted == 0, event .. " clears gather bypass")
end
local source = GetLootSourceInfo
GetLootSourceInfo = function() return "Creature-A", 1, "Creature-B", 1 end
open({ item(99, 4) })
runTimers()
check(#looted == 0 and closed == 0, "ambiguous multi-source item left for player")
-- An ambiguous stack should not disable ordinary slots or inflate earnings.
GetLootSourceInfo = function(i)
	if i == 1 then return "Creature-A", 1, "Creature-B", 1 end
	return "Creature-C", 1
end
open({ item(601, 1, 2), item(602, 1) })
check(#looted == 1 and looted[1] == 2, "only the single-source slot is requested")
clear(2)
runTimers()
check(closed == 0 and S.session.items[602].count == 1, "direct pickup credited with ambiguous slot still open")
local earned = S.SessionTotal(S.session)
clear(1)
check(not S.history.junk[601] and not S.session.items[601] and S.SessionTotal(S.session) == earned, "ambiguous clear cannot inflate Junk or GPH")
GetLootSourceInfo = source
open({ { type = 1, name = "Unresolved", qty = 1, quality = 1 } })
runTimers()
check(closed == 0 and #looted == 0, "unresolved item identity held")
open({ item(100, 1) })
clear(1)
check(#looted == 1 and S.session.items[100].count == 1, "normal direct loot still works")
S.ClearLog()
S.SetList(1, "skip")
local quest = item(1)
quest.quest = true
open({ quest })
runTimers()
check(closed == 0 and #looted == 0 and not S.history.junk[1], "conflicting quest rule left for player")
S.SetList(1, nil)
open({ quest })
check(#looted == 1, "ordinary quest still looted")
handler(nil, "UNIT_SPELLCAST_SENT", "player", "mob", "pocket", 921)
open({ item(1) })
runTimers()
check(#looted == 0 and closed == 0 and not S.history.junk[1], "pickpocket window stays open")
open({ item(1) })
runTimers()
check(closed == 1, "pickpocket does not bypass next corpse")
handler(nil, "UNIT_SPELLCAST_SENT", "player", "mob", "failed", 921)
handler(nil, "UNIT_SPELLCAST_FAILED", "player", "failed", 921)
open({ item(1) })
runTimers()
check(closed == 1, "failed pickpocket clears bypass")
do
	local savedClock, savedSource = clock, GetLootSourceInfo
	local guid = "Creature-one"
	GetLootSourceInfo = function() return guid, 1 end
	UnitName = function(unit) if unit == "target" then return "Boar" end end
	UnitGUID = function() return "Creature-one" end
	local function sent(cast, spell)
		handler(nil, "UNIT_SPELLCAST_SENT", "player", "Boar", cast, spell)
	end
	local function normal(label)
		open({ item(1) })
		runTimers()
		check(#looted == 0 and closed == 1, label)
	end
	sent("delay", 921)
	clock = clock + 3
	handler(nil, "UNIT_SPELLCAST_SUCCEEDED", "player", "delay", 921)
	open({ item(1) })
	runTimers()
	check(closed == 0 and #looted == 0, "late matching success identifies pocket loot")
	handler(nil, "UNIT_SPELLCAST_SUCCEEDED", "player", "delay", 921)
	normal("late duplicate success cannot revive a consumed cast")
	sent("expired", 921)
	clock = clock + 3
	normal("expired pocket hint ignored")
	sent("pocket", 921)
	guid = "Creature-two"
	normal("different corpse cannot consume pocket bypass")
	sent("skin", 8617)
	normal("different corpse cannot inherit skinning")
	sent("pocket", 921)
	guid = "GameObject-chest"
	normal("pocket hint ignores world objects")
	sent("pocket", 921)
	sent("node", 2575)
	guid = "GameObject-delay"
	clock = clock + 12
	handler(nil, "UNIT_SPELLCAST_SUCCEEDED", "player", "node", 2575)
	open({ item(1) })
	check(#looted == 1, "late successful gather applies to its window")
	sent("old", 921)
	sent("new", 2575)
	guid = "GameObject-new"
	handler(nil, "UNIT_SPELLCAST_INTERRUPTED", "player", "old", 921)
	handler(nil, "UNIT_SPELLCAST_FAILED", "party1", "new", 2575)
	open({ item(1) })
	check(#looted == 1, "old cancellation and other players cannot erase new gathering cast")
	guid = "GameObject-failed"
	sent("attempt", 2575)
	open({})
	handler(nil, "UNIT_SPELLCAST_FAILED_QUIET", "player", "attempt", 2575)
	slots = { item(1) }
	handler(nil, "LOOT_OPENED", false)
	runTimers()
	check(#looted == 0 and closed == 1, "failure after empty ready cancels node hint")
	guid = "Creature-one"
	sent("skin", 8617)
	sent("pocket", 921)
	handler(nil, "UNIT_SPELLCAST_FAILED", "player", "pocket", 921)
	normal("failed pocket does not restore prior skinning")
	sent("skin-match", 8617)
	open({ item(1) })
	check(#looted == 1, "matching skinning target bypasses price filter")
	sent("skin-expired", 8617)
	handler(nil, "UNIT_SPELLCAST_SUCCEEDED", "player", "skin-expired", 8617)
	clock = clock + 3
	normal("successful skinning hint expires after the short loot delay")
	sent("empty", 921)
	open({})
	normal("empty closed window consumes cast")
	sent("chest", 921)
	sent("open", 3365)
	normal("opening interaction replaces pending pocket")
	UnitName, UnitGUID = nil, nil
	clock, GetLootSourceInfo = savedClock, savedSource
end
handler(nil, "LOOT_CLOSED")
slots, closed, looted = { item(103, 1) }, 0, {}
handler(nil, "LOOT_READY", false, true)
handler(nil, "LOOT_OPENED", false, true)
runTimers()
check(closed == 0 and #looted == 0, "inventory container bypass")
clear(1)
check(S.session.items[103].count == 1, "manual direct pickup tracked")
GetLootSourceInfo = function() return "Item-1234", 1 end
open({ item(1) })
runTimers()
check(closed == 0, "item GUID protects lockbox without explicit flag")
GetLootSourceInfo = function() return "GameObject-1234", 1 end
open({ item(1) })
runTimers()
check(closed == 1, "ordinary world chest still filtered")
GetLootSourceInfo = source
local bags = {}
function C_Item.GetItemCount(id) return bags[id] or 0 end
local function receive(i)
	local slot = slots[i]
	bags[slot.id] = (bags[slot.id] or 0) + slot.qty
	clear(i)
end
function IsInGroup() return true end
method = "freeforall"
open({ item(105, 1) })
receive(1)
check(#looted == 1 and S.session.items[105].count == 1, "free-for-all tracks ordinary direct loot")
open({ item(201, 1) })
clear(1)
runTimers()
check(not S.session.items[201], "other player took the requested item")
open({ item(202, 1, 3) })
clear(1)
handler(nil, "LOOT_CLOSED")
bags[202] = 2
handler(nil, "BAG_UPDATE_DELAYED")
check(not S.session.items[202], "partial bag increase cannot prove a full stack")
bags[202] = 3
handler(nil, "BAG_UPDATE_DELAYED")
handler(nil, "BAG_UPDATE_DELAYED")
check(S.session.items[202].count == 3, "delayed bag update after close credited exactly once")
open({ item(203, 1), item(203, 1) })
bags[203] = 1
clear(1)
clear(2)
runTimers()
check(S.session.items[203].count == 1, "single increase cannot credit two slots")
open({ item(204, 1) })
clear(1)
S.ResetSession()
S.TogglePause()
bags[204] = 1
handler(nil, "BAG_UPDATE_DELAYED")
check(not S.session.items[204], "stale inventory evidence cannot cross sessions")
open({ item(205, 1) })
clear(1)
clock = clock + 3
bags[205] = 1
handler(nil, "BAG_UPDATE_DELAYED")
check(not S.session.items[205], "unrelated later pickup ignored")
-- Use identical corpses for every mode. The filtering cutoff is independent
-- of the group distribution cutoff, including items at exactly that cutoff.
for _, mode in ipairs({ "freeforall", 0, "group", 3, "needbeforegreed", 4, "master", 2 }) do
	method = mode
	local ffa = mode == "freeforall" or mode == 0
	S.ClearLog()
	S.ResetSession()
	S.TogglePause()
	local distribution = item(120, 2)
	open({ item(1), item(119, 1), distribution, coins() })
	check(S.history.junk[1] and S.history.junk[1].count == 1, "cheap stack filtered in " .. mode)
	check(#looted == (ffa and 3 or 2) and looted[1] == 4 and looted[#looted] == 2, "eligible items and coin requested in " .. mode)
	clear(4)
	money = money + 15
	handler(nil, "PLAYER_MONEY")
	handler(nil, "CHAT_MSG_MONEY", "Your share of the loot is 15 Copper.")
	receive(2)
	if ffa then receive(3) end
	runTimers()
	check(S.session.money == 15 and S.session.items[119].count == 1, "ordinary items and coin tracked in " .. mode)
	if ffa then
		check(closed == 1 and S.session.items[120].count == 1, "free-for-all takes high quality and closes in " .. mode)
	else
		check(closed == 0 and not slots[3].gone, "pending assignment or roll keeps window open in " .. mode)
		clear(3)
		check(not S.session.items[120] and not S.history.junk[120], "distributed item excluded from both panes in " .. mode)
	end
	open({ item(1), item(119, 1) })
	clear(2)
	runTimers()
	check(closed == 1, "no distribution required, normal close in " .. mode)
end
method = "master"
function IsMasterLooter() return true end
S.SetList(121, "keep")
S.SetList(122, "skip")
open({ item(121, 4), item(122, 2), item(119, 1) })
check(#looted == 1 and looted[1] == 3, "master looter still takes ordinary loot, keep cannot bypass assignment")
clear(3)
runTimers()
check(closed == 0 and not S.history.junk[122], "skip cannot hide assigned loot")
IsMasterLooter = nil
method = "freeforall"
S.SetList(120, "skip")
open({ item(120, 4) })
method = "master"
runTimers()
check(closed == 0, "newly reserved slot prevents delayed close")
S.SetList(120, nil)
method = "master"
open({ item(1) })
slots[2] = item(123, 3)
handler(nil, "LOOT_OPENED", false)
runTimers()
check(closed == 0 and #looted == 0, "late master assignment cancels queued close")
method = "unknown"
open({ item(1) })
runTimers()
check(closed == 0 and #looted == 0, "unknown group rules stay manual")
IsInGroup = nil
method = 1
open({ item(1) })
handler(nil, "LOOT_OPENED", false, true)
runTimers()
check(closed == 0, "late container flag cancels queued close")
open({ item(110, 1) })
slots[1] = item(111, 1)
handler(nil, "LOOT_SLOT_CLEARED", 1)
check(not S.session.items[110] and not S.session.items[111], "external slot replacement cannot credit either item")
handler(nil, "LOOT_CLOSED")
looted, slots = {}, { item(112, 1) }
handler(nil, "LOOT_READY", true)
handler(nil, "LOOT_OPENED", false)
clear(1)
check(#looted == 0 and S.session.items[112].count == 1, "client autoloot observed without duplicate request")
S.SetEnabled(false)
open({ item(113, 1) })
clear(1)
check(#looted == 0 and S.session.items[113].count == 1, "filter off still tracks pickup")
S.SetEnabled(true)
open({ item(880, 1) })
S.SetEnabled(false)
S.SetEnabled(true)
runTimers()
check(#looted == 1 and closed == 0, "off/on cannot restart a pending retry")
clear(1)
check(S.session.items[880].count == 1, "in-flight confirmed pickup still credited")
open({ item(881, 1) })
S.SetList(881, "skip")
runTimers()
check(#looted == 1 and closed == 0, "new Never Loot rule cancels retry")
open({ item(1) })
S.SetList(1, "keep")
runTimers()
check(closed == 0, "new Always Loot rule cancels queued close")
S.SetList(1, nil)
S.SetEnabled(false)
open({ item(882, 1) })
S.SetEnabled(true)
handler(nil, "LOOT_OPENED", false)
check(#looted == 0 and closed == 0, "passive window remains passive after enabling")
open({ item(883, 1) })
S.SetThreshold(S.character.threshold)
S.ToggleOption("report")
runTimers()
check(#looted == 2, "unchanged policy and report toggles preserve retries")
S.ToggleOption("report")
open({ item(114, 1) })
local original = LootSlot
LootSlot = function(i) clear(i); handler(nil, "LOOT_CLOSED") end
runTimers()
check(S.session.items[114].count == 1, "synchronous retry close credits once")
LootSlot = original
open({ item(115, 1) })
handler(nil, "LOOT_CLOSED")
slots = { item(116, 1) }
handler(nil, "LOOT_READY", false)
runTimers()
check(#looted == 3, "old retry cannot act on new window")
handler(nil, "LOOT_CLOSED")
-- Advance next-frame notifications separately from cache deadlines.
local after, deadlines = C_Timer.After, {}
C_Timer.After = function(delay, callback)
	if delay == 0 then after(delay, callback) else deadlines[#deadlines + 1] = callback end
end
local function expire()
	local batch = deadlines
	deadlines = {}
	for _, fn in ipairs(batch) do fn() end
end
local function loaded(id, price)
	cold[id], vendor[id] = nil, price
	handler(nil, "GET_ITEM_INFO_RECEIVED", id, true)
	handler(nil, "ITEM_DATA_LOAD_RESULT", id, true)
	runTimers()
end
Auctionator = nil
S.ResetSession()
S.TogglePause()
S.ClearLog()
S.db.source = "max"
S.db.keepUnpriced = true
cold[300] = true
open({ item(300, 1, 3), item(1), item(301, 1) })
handler(nil, "LOOT_OPENED", false)
check(requested[300] == 1 and #looted == 1 and looted[1] == 3, "only the cold slot waits")
clear(3)
runTimers()
check(closed == 0 and not S.history.junk[300], "cold price blocks early close and Junk record")
loaded(300, 7)
runTimers()
check(S.history.junk[300].value == 21 and closed == 1, "late vendor price applied to entire cheap stack")
expire()
check(S.history.junk[300].count == 3 and #looted == 1, "duplicate notifications and deadline are harmless")

cold[302] = true
open({ item(302, 1, 2) })
loaded(302, 6000)
check(#looted == 1, "late stack above threshold requested")
clear(1)
handler(nil, "LOOT_SLOT_CLEARED", 1)
expire()
check(S.session.items[302].value == 12000 and S.session.items[302].count == 2, "one valuation for late expensive stack")

cold[303] = true
open({ item(303, 1), item(303, 1) })
check(requested[303] == 1, "coalesce equal item requests")
loaded(303, 8)
check(S.history.junk[303].count == 2 and S.history.junk[303].value == 16, "equal stacks resolved independently")
expire()

cold[304] = true
open({ item(304, 1) })
slots[1] = item(305, 1)
loaded(304, 90000)
expire()
check(#looted == 0 and closed == 0, "late price cannot take replacement slot")
cold[306] = true
open({ item(306, 1) })
open({ item(1) })
loaded(306, 90000)
expire()
check(#looted == 0 and not S.history.junk[306], "stale cache event cannot act on next window")
cold[307] = true
open({ item(307, 1) })
expire()
loaded(307, 90000)
check(#looted == 0 and closed == 0, "cache timeout leaves item manual")
cold[308] = true
open({ item(308, 1) })
handler(nil, "ITEM_DATA_LOAD_RESULT", 308, false)
runTimers()
expire()
check(#looted == 0 and closed == 0, "failed cache request stays manual")

vendor[309] = 0
open({ item(309, 1) })
check(#looted == 1 and not requested[309], "loaded unpriced item uses configured rule immediately")
S.db.keepUnpriced = false
open({ item(309, 1) })
check(#looted == 0 and S.history.junk[309], "unpriced skip setting respected")
S.db.keepUnpriced = true

local ah
Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return ah end } } }
S.SetSource("vendor")
vendor[920], vendor[921] = 15000, 1
open({ item(920, 1), item(921, 1) })
check(#looted == 1 and looted[1] == 1 and S.history.junk[921].value == 1, "vendor decisions independent of Trunk auction wait")
clear(1)
handler(nil, "LOOT_CLOSED")
ah = 78000
expire()
check(S.session.items[920].value == 78000, "Trunk still uses late higher valuation")
S.SetSource("ah")
cold[922] = true
open({ item(922, 1) })
check(#looted == 1, "known auction price does not wait for vendor in AH mode")
clear(1)
loaded(922, 90000)
expire()
check(S.session.items[922].value == 90000, "late higher vendor price retained for GPH")
ah = nil
S.SetSource("max")
vendor[310] = 10
open({ item(310, 1, 3) })
check(#looted == 0 and not S.history.junk[310], "loading auction database defers cheap vendor decision")
Auctionator.Database, ah = {}, 8000
expire()
check(#looted == 1, "late auction price used before loot")
clear(1)
check(S.session.items[310].value == 24000, "late auction stack valuation")
ah = nil
vendor[311] = 5
open({ item(311, 1) })
check(S.history.junk[311] and not requested[311], "loaded auction database with no listing uses vendor")
Auctionator = nil

cold[312] = true
open({ item(312, 4, 2) })
check(#looted == 1, "quality override does not wait for price")
clear(1)
handler(nil, "LOOT_CLOSED")
loaded(312, 5500)
expire()
check(S.session.items[312].value == 11000, "confirmed rare valued after window closes")
cold[313] = true
open({ item(313, 4) })
clear(1)
S.ResetSession()
S.TogglePause()
loaded(313, 5000)
check(not S.session.items[313], "late valuation cannot leak across sessions")
expire()

local missing = item(314, 1)
missing.id = nil
open({ missing })
check(#looted == 0, "missing link waits")
missing.id = 314
handler(nil, "LOOT_OPENED", false)
expire()
check(#looted == 1 and looted[1] == 1, "stable link resolved on second event")
missing = item(315, 1)
missing.id = nil
open({ missing })
slots[1] = item(316, 1)
expire()
check(#looted == 0 and closed == 0, "unresolved link cannot authorize changed item")
cold[317] = true
open({ item(317, 1) })
local stale = table.remove(deadlines)
open({ item(317, 1) })
stale()
check(#looted == 0 and requested[317] == 2, "same ID on next corpse gets a fresh deadline")
loaded(317, 50000)
check(#looted == 1, "old deadline cannot suppress new decision")
expire()
cold[318] = true
open({ item(318, 1) })
slots[1].locked = true
loaded(318, 50000)
check(#looted == 0 and closed == 0, "lock appearing while data loads prevents pickup")
expire()
cold[884] = true
open({ item(884, 1) })
S.SetThreshold(9999)
loaded(884, 90000)
expire()
check(#looted == 0 and closed == 0, "threshold edit cancels outstanding price decision")
S.SetThreshold(10000)
cold[319] = true
open({ item(319, 1) })
S.SetEnabled(false)
loaded(319, 50000)
check(#looted == 0 and closed == 0, "disabling filter cancels delayed action")
S.SetEnabled(true)
expire()
-- Both protections apply to the same pickup.
function IsInGroup() return true end
method = "freeforall"
cold[320] = true
open({ item(320, 1, 2) })
loaded(320, 8000)
check(#looted == 1, "resolved free-for-all slot requested normally")
clear(1)
check(not S.session.items[320], "price resolution alone never proves ownership")
bags[320] = 2
handler(nil, "BAG_UPDATE_DELAYED")
expire()
check(S.session.items[320].value == 16000 and S.session.items[320].count == 2, "confirmed delayed free-for-all stack valued once")

-- Node pickups bypass item rules and the party cutoff, including later taps.
do
	local originalSource, originalGroup = GetLootSourceInfo, IsInGroup
	local guid = "GameObject-ore"
	GetLootSourceInfo = function() return guid, 1 end
	IsInGroup = function() return true end
	S.ResetSession()
	S.TogglePause()
	S.ClearLog()
	method = "group"
	S.SetList(501, "skip")
	handler(nil, "UNIT_SPELLCAST_SENT", "player", "Vein", "mine", 2575)
	open({ item(501, 2, 2), item(502, 3), item(1, 0) })
	check(#looted == 3 and not next(S.history.junk), "node bypasses quality, Never Loot and price")
	handler(nil, "LOOT_OPENED", false)
	receive(1)
	clear(1)
	receive(2)
	receive(3)
	check(S.session.items[501] and S.session.items[501].count == 2 and S.session.items[502].count == 1, "green and rare pickups credited once")
	check(S.SessionTotal(S.session) == 150005, "node pickups contribute to GPH")
	S.SetList(501, nil)
	method = "master"
	open({ item(503, 4) })
	check(#looted == 1, "next tap on same vein bypasses master cutoff")
	receive(1)
	check(S.session.items[503].count == 1, "second tap credited")
	guid = "GameObject-chest"
	open({ item(504, 2) })
	check(#looted == 0, "unrelated chest still respects master cutoff")
	guid = "GameObject-herb"
	handler(nil, "UNIT_SPELLCAST_SENT", "player", "Herb", "herb", 2366)
	local blocked = item(506, 3)
	blocked.locked = true
	open({ item(505, 2), blocked })
	check(#looted == 1 and looted[1] == 1, "herbalism bypass preserves locked slots")
	clear(1)
	check(not S.session.items[505], "unconfirmed group pickup excluded")
	guid = "GameObject-other"
	handler(nil, "UNIT_SPELLCAST_SENT", "player", "Vein", "unfinished", 2575)
	handler(nil, "UNIT_SPELLCAST_SENT", "player", "Chest", "opening", 3365)
	open({ item(509, 2) })
	check(#looted == 0, "opening a chest replaces the mining hint")
	guid = "Creature-corpse"
	handler(nil, "UNIT_SPELLCAST_SENT", "player", "Vein", "stale", 2575)
	open({ item(507, 2) })
	check(#looted == 0, "stale mining hint cannot take a master assignment")
	IsInGroup = function() return false end
	method = "group"
	guid = "GameObject-solo"
	handler(nil, "UNIT_SPELLCAST_SENT", "player", "Vein", "solo", 1245608)
	open({ item(508, 2) })
	clear(1)
	check(#looted == 1 and S.session.items[508].count == 1, "solo node ignores configured group threshold")
	GetLootSourceInfo, IsInGroup = originalSource, originalGroup
end

-- Optional addons. Settings can prompt advice but cannot change loot policy.
C_Timer.After = after
IsInGroup = nil
method = 1
S.ClearLog()
S.ResetSession()
S.TogglePause()
local options = {
	["PackMule.lootGold"] = true,
	["PackMule.autoConfirmSolo"] = false,
	["PackMule.autoConfirmGroup"] = false,
}
Gargul = { PackMule = { _initialized = true }, Settings = { get = function(_, key) return options[key] end } }
local function messagesSince(index, text)
	local count = 0
	for i = index + 1, #printed do
		if printed[i]:find(text, 1, true) then count = count + 1 end
	end
	return count
end

local before = #printed
handler(nil, "PLAYER_LOGIN")
check(messagesSince(before, "Auto loot gold") == 1, "gold warning at login")
check(messagesSince(before, "Auto confirm") == 0, "disabled options stay quiet")
S.SetEnabled(false)
options["PackMule.autoConfirmSolo"] = true
options["PackMule.autoConfirmGroup"] = true
LeaPlusDB = { FasterLooting = "On", NoConfirmLoot = "On" }
S.WarnLootConflicts()
check(messagesSince(before, "Auto confirm") == 0, "no warnings while disabled")
S.SetEnabled(true)
check(messagesSince(before, "Auto confirm") == 2, "solo and group warnings on enable")
check(messagesSince(before, "Leatrix Plus") == 2, "both saved Leatrix options explained")
S.SetEnabled(true)
check(messagesSince(before, "Auto loot gold") == 1 and messagesSince(before, "Auto confirm") == 2, "no repeated warnings")
local reads = 0
Gargul.Settings.get = function(_, key) reads = reads + 1; return options[key] end
open({ coins(), item(1), item(401, 1) })
handler(nil, "LOOT_OPENED", false)
check(#looted == 2 and looted[1] == 3 and looted[2] == 1, "ordinary items and gold requested immediately")
check(S.history.junk[1], "normal filtering with overlapping settings")
check(reads == 0, "no addon queries during loot")
before = #printed
SlashCmdList.JUNKNTRUNK("compat")
check(messagesSince(before, "Gargul PackMule") == 3 and messagesSince(before, "Leatrix Plus") == 2, "report repeats guidance on demand")
check(LeaPlusDB.NoConfirmLoot == "On" and options["PackMule.autoConfirmSolo"], "external settings unchanged")
Gargul.Settings.get = function() error("API changed") end
before = #printed
S.CompatibilityReport()
check(messagesSince(before, "unknown") == 3, "unreadable settings reported as unknown")
function IsModifiedClick() return true end
open({ item(412, 1) })
runTimers()
check(#looted == 0 and closed == 0, "modified click leaves faster autoloot alone")
function IsModifiedClick() return false end
cvar = "1"
open({ item(413, 1) })
check(#looted == 0 and cvar == "1", "re-enabled client autoloot runs without racing Leatrix")
runTimers()
check(cvar == "0", "filter resumes after client autoloot")
S.SetEnabled(false)
open({ item(414, 1), coins() })
runTimers()
check(#looted == 0 and closed == 0 and cvar == "1", "off remains a passive fallback with both addons")
-- Each character gets its own Blizzard preference even though the switch is shared.
do
	Gargul, LeaPlusDB = nil, nil
	JunkNTrunkDB = { settings = { enabled = true, autoLootWas = "1" } }
	local main, alt = {}, {}
	local function login(char, setting)
		JunkNTrunkCharDB, cvar = char, setting
		handler(nil, "ADDON_LOADED", "JunkNTrunk")
		handler(nil, "PLAYER_LOGIN")
	end
	local start = #printed
	login(alt, "0")
	check(alt.autoLootWas == "0" and not S.db.autoLootWas, "unknown backup never enables alt autoloot")
	check(messagesSince(start, "backup was shared") == 1, "legacy backup explained")
	login(main, "1")
	check(main.autoLootWas == "1" and cvar == "0", "capture original on")
	login(main, "0")
	S.SetEnabled(true)
	check(main.autoLootWas == "1" and cvar == "0", "reload and repeated enable preserve original on")
	login(alt, "0")
	cvar = "1"
	S.TakeOverAutoloot()
	SlashCmdList.JUNKNTRUNK("off")
	check(cvar == "0" and not alt.autoLootWas and main.autoLootWas == "1", "alt restores original off independently")
	login(main, "0")
	check(cvar == "1" and not main.autoLootWas and not S.db.enabled, "disable elsewhere restores main on login")
	check(messagesSince(start, "backup was shared") == 1, "migration warning shown once")
	cvar = "0"
	S.SetEnabled(false)
	check(cvar == "0", "disabled addon leaves subsequent player changes alone")
	login({ settings = { autoLootWas = "1" } }, "0")
	check(cvar == "1" and not S.db.autoLootWas, "known character backup survives profile migration")
	S.SetEnabled(true)
	local write = SetCVar
	SetCVar = function() end
	S.SetEnabled(false)
	check(S.character.autoLootWas == "1", "unsuccessful restore retains backup")
	check(S.FilterOffText():find("check Blizzard", 1, true), "failed restore never reported as successful")
	SetCVar = write
	login(JunkNTrunkCharDB, "0")
	check(cvar == "1" and not S.character.autoLootWas, "next login retries failed restore")
end
print("ok, " .. n .. " checks")
