-- Run from the project root: lua5.1 tests/run.lua
local n = 0
local function check(v, msg) n = n + 1; if not v then error("FAILED: " .. msg, 2) end end
local S = {}
assert(loadfile("JunkNTrunk/Core.lua"))("JunkNTrunk", S)
local db = S.Init(nil)

check(S.ParseMoney("1g50s") == 15000 and S.ParseMoney("75s") == 7500 and S.ParseMoney("300") == 300, "parse")
check(S.ParseMoney("1.5g") == 15000 and S.ParseMoney("2g 3s 4c") == 20304 and S.ParseMoney("abc") == nil, "parse 2")
check(S.FormatMoney(15000) == "1g 50s" and S.FormatMoney(0) == "0c" and S.FormatMoney(305) == "3s 5c", "format")

check(S.UnitValue(100, 500, "max") == 500 and S.UnitValue(100, nil, "max") == 100, "max")
check(S.UnitValue(100, 500, "vendor") == 100 and S.UnitValue(100, nil, "ah") == nil, "source")
check(S.UnitValue(0, 0, "max") == nil, "zero is no price")

S.character.threshold = 10000 -- 1g
check(not S.Decide({ id = 1, quantity = 1, quality = 1, vendor = 50, ah = 900 }), "cheap left")
check(S.Decide({ id = 1, quantity = 20, quality = 1, vendor = 50, ah = 900 }), "stack counts")
check(not S.Decide({ id = 1, quantity = 1, quality = 1, vendor = 10000 }), "exactly threshold left")
check(S.Decide({ id = 1, quantity = 1, quality = 1, vendor = 10001 }), "over threshold looted")
check(S.Decide({ id = 2, quantity = 1, quality = 0, quest = true }), "quest item")
check(S.Decide({ id = 3, quantity = 1, quality = 3, vendor = 1 }), "rare kept")
check(S.Decide({ id = 4, quantity = 1, quality = 1 }), "unpriced kept")
db.keepUnpriced = false
check(not S.Decide({ id = 4, quantity = 1, quality = 1 }), "unpriced left")
db.keep[5] = true; db.skip[6] = true
check(S.Decide({ id = 5, quantity = 1, quality = 0, vendor = 1 }), "keep list")
check(not S.Decide({ id = 6, quantity = 1, quality = 4, vendor = 99999 }), "skip list beats all")
db.source = "ah"
check(not S.Decide({ id = 7, quantity = 1, quality = 1, vendor = 50000 }), "ah only ignores vendor")

-- Log
local settings = S.Init({})
local L = S.history
S.Record(10, "link10", 3, 300, 5, L); S.Record(11, "link11", 1, nil, 9, L); S.Record(10, nil, 2, 200, 9, L)
S.Record(nil, "x", 1, 1, 1, L)
local rows, items, value = S.Rows(L)
check(#rows == 2 and rows[1].id == 10 and rows[2].id == 11, "newest first, even in the same second")
check(rows[1].count == 5 and rows[1].times == 2 and rows[1].value == 500 and rows[1].link == "link10", "summed")
check(items == 6 and value == 500, "totals")
S.ClearLog(L)
check(#S.Rows(L) == 0, "cleared")
check(type(settings.minimap) == "table" and type(settings.window) == "table", "ui tables")

-- Greys use the vendor price only, whatever the source setting.
local G = S.Init({}, nil, { threshold = 100 })
check(not S.Decide({ id = 20, quantity = 1, quality = 0, vendor = 5, ah = 5000 }, G), "grey ignores AH")
check(S.Decide({ id = 20, quantity = 1, quality = 0, vendor = 500, ah = 1 }, G), "grey uses vendor")
G.source = "ah"
check(not S.Decide({ id = 20, quantity = 1, quality = 0, vendor = 50 }, G), "grey on ah source still vendor")
check(S.Decide({ id = 21, quantity = 1, quality = 1, vendor = 5, ah = 5000 }, G), "white still uses AH")

-- Session
local sess = S.NewSession(1000)
check(sess.state == "idle" and not S.Running(sess), "starts idle")
S.Tick(sess, 1020); check(sess.elapsed == 0, "idle doesn't tick")
S.ToggleSession(sess, 1000); check(S.Running(sess), "started")
S.Tick(sess, 1030); check(sess.elapsed == 30, "ticks")
S.Tick(sess, 5000); check(sess.elapsed == 30, "a long gap isn't counted")
S.ToggleSession(sess, 5000); check(sess.state == "paused", "paused")
S.Tick(sess, 5010); check(sess.elapsed == 30, "paused doesn't tick")
S.ToggleSession(sess, 5010); S.Tick(sess, 5040); check(sess.elapsed == 60, "resumed")
check(S.UpgradeSession({ paused = true }).state == "paused" and S.UpgradeSession({}).state == "running", "old sessions")
S.AddMoney(sess, 150); S.AddMoney(sess, -5)
S.AddLoot(sess, 1, "l1", 2, 40); S.AddLoot(sess, 2, "l2", 1, 500); S.AddLoot(sess, 1, nil, 3, 60); S.AddLoot(sess, nil, "x", 1, 9)
local lr, li, lv = S.LootRows(sess)
check(#lr == 2 and lr[1].id == 2 and lr[2].count == 5 and lr[2].value == 100, "loot rows by value")
check(sess.items[1].order > sess.items[2].order, "repeated pickup updates recency")
check(li == 6 and lv == 600 and S.SessionTotal(sess) == 750, "loot totals")
check(S.CountSource(sess, "Creature-0-1-2-3-4-5-6") and not S.CountSource(sess, "Creature-0-1-2-3-4-5-6"), "source once")
S.CountSource(sess, "GameObject-0-1-2-3-4-5-7")
check(not sess.sources["GameObject-0-1-2-3-4-5-7"], "gathering nodes never grow the mob index")
check(sess.mobs == 1, "only creatures are mobs")
check(S.PerHour(750, 30) == nil and S.PerHour(750, 1800) == 1500, "per hour")
check(S.FormatTime(75) == "1m 15s" and S.FormatTime(3725) == "1h 02m", "time format")
check(S.ItemValue({ quality = 0, vendor = 5, ah = 900, quantity = 2 }, S.Init({})) == 10, "item value grey")

check(S.LootValue({ quality = 1, vendor = 50, ah = 900, quantity = 2 }) == 1800, "loot value takes the higher")
check(S.LootValue({ quality = 1, vendor = 50, quantity = 1 }) == 50, "loot value vendor when no AH")
check(S.LootValue({ quality = 0, vendor = 5, ah = 900 }) == 5, "loot value grey vendor only")

-- Worthless items last, A to Z.
local q = S.NewSession(0)
S.AddLoot(q, 31, "|h[Zeppelin Note]|h", 1, 0); S.AddLoot(q, 32, "|h[apple core]|h", 1, 0); S.AddLoot(q, 33, "|h[Silk]|h", 1, 5)
local qr = S.LootRows(q)
check(qr[1].id == 33 and qr[2].id == 32 and qr[3].id == 31, "no-value items last, alphabetical")

local first, second = S.Init({}), S.Init({})
check(first.keep ~= second.keep and first.skip ~= second.skip and first.junk == nil and second.junk == nil, "independent list defaults")

local old = S.UpgradeSession({ items = { [1] = { value = 42, count = 1 } }, money = 8 })
check(S.SessionTotal(old) == 50, "restore total from old session")
S.AddLoot(old, 1, nil, 1, 13)
check(S.SessionTotal(old) == 63, "increment restored total")
S.RecordOnce("corpse:1", 1, nil, 1, 10)
S.ClearLog()
local record = S.RecordOnce("corpse:1", 1, nil, 1, 10)
check(record and record.count == 1, "clear forgets counted corpses")

local history = {}
S.Init({}, history)
local function skip(key, stamp)
	local _, duplicate = S.RecordOnce(key, 1, nil, 1, 10, stamp)
	return duplicate
end
check(not skip("A", 100), "first skip")
S.Init({}, history)
check(skip("A", 999) and history.junk[1].count == 1, "reload preserves first skip")
check(not skip("A", 1000) and history.junk[1].count == 2, "first-seen expiry preserves totals")
check(not skip(nil, 1000) and not skip(nil, 1000), "unknown sources never merged")
S.ClearLog()
for i = 1, 1000 do skip("source"..i, 2000) end
check(skip("source1", 2001), "duplicate at capacity does not evict")
skip("source1001", 2001)
S.Init({}, history)
check(skip("source2", 2002) and not skip("source1", 2002), "oldest evicted first across reload")
check(history.recent.size == 1000 and history.junk[1].count == 1002, "bounded cache preserves totals")
check(skip("source1001", 2900) and history.recent.size == 2, "expired entries pruned across wrap")
S.ClearLog()
check(not history.recent and not skip("source1001", 2901), "clear forgets persisted keys")
-- Synthetic localized formats with positional placeholders and literal punctuation.
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%1$d Or", "%d Argent", "%d Cuivre"
YOU_LOOT_MONEY = "Butin [%1$s]."
YOU_LOOT_MONEY_GUILD = "Guilde (%2$s), butin [%1$s]."
LOOT_MONEY_SPLIT = "Part + %s."
assert(loadfile("JunkNTrunk/Money.lua"))("JunkNTrunk", S)
check(S.LootCopper("Butin [2 Or, 3 Argent, 4 Cuivre].") == 20304, "localized coin units")
check(S.LootCopper("Guilde (5 Or), butin [9 Argent].") == 900, "reordered guild arguments")
check(S.LootCopper("Part + 1 Cuivre.") == 1, "localized party split")
check(not S.LootCopper("Part + 1 Cuivre!"), "receipt punctuation is literal")
check(not S.LootCopper("Autre: Butin [9 Or]."), "receipt must match whole line")
function issecretvalue(value) return value == "Butin [2 Or]." end
check(not S.LootCopper("Butin [2 Or]."), "secret messages ignored")
print("ok, " .. n .. " checks")
