-- No game frames, item cache, timers, or auction addon required.
local S, checks = {}, 0
local function check(value, message)
	checks = checks + 1
	assert(value, message)
end
function time() return 500 end
for _, module in ipairs({ "Core", "Actions", "Presentation" }) do
	assert(loadfile("JunkNTrunk/" .. module .. ".lua"))("JunkNTrunk", S)
end

JunkNTrunkCharDB = { settings = { threshold = -5, keepQuality = false, source = "unknown" } }
S.LoadCharacter()
local summary = S.SettingsSummary()
check(summary.threshold == S.defaultThreshold and summary.source == "max", "repair invalid settings")
check(summary.keepQuality == false, "quality disabled survives load")
summary.threshold = 10
check(S.SettingsSummary().threshold ~= 10, "summary is detached")
check(S.PaneModel("looted", false).showStart, "idle start control")

local updates = 0
S.OnChanged = function() updates = updates + 1 end
check(not S.SetQuality(1.5) and not S.SetThreshold(-1) and not S.SetSource("bad"), "reject invalid settings")
check(not S.SetList(1, "junk") and not S.SetList(0, "skip"), "invalid rules rejected")
check(updates == 0, "rejected actions do not notify")
S.SetThreshold(15000)
check(updates == 1 and S.ThresholdText() == "1g50s", "one notification per action")
S.SetList(10, "skip")
S.SetList(10, "keep")
S.SetList(11, "skip")
check(S.RuleFor(10) == "keep" and S.RuleFor(11) == "skip", "rule replacement")
local rules = S.PaneModel("rules", false, function(id) return "Item " .. id end)
check(rules.keep == 1 and rules.skip == 1 and rules.rows[1].id == 10, "rules grouped by action")
check(not S.PaneModel("rules", true).rows, "collapsed rules skip lookup")
S.TogglePause()
S.Tick(S.session, 560)
S.AddMoney(S.session, 100)
S.AddLoot(S.session, 3, nil, 1, 200)
S.Record(7, nil, 2, 50)
local trunk = S.PaneModel("looted", false)
check(trunk.rows[1].id == 3 and trunk.strip[1].id == 7, "trunk and strip")
check(trunk.elapsed == "1m 00s" and trunk.rate == 18000, "time and rate")
local junk = S.PaneModel("junk", false)
check(junk.rows[1].kind == "junk" and junk.strip[1].id == 3, "junk and strip")
junk.rows[1].value = 0
local compact = S.PaneModel("junk", true)
check(compact.junkValue == 50 and not compact.rows and not compact.strip, "isolated rows and compact total")
S.RemoveJunk(7)
check(S.PaneModel("junk", true).junkValue == 0, "remove updates total")
S.ResetSession()
check(S.PaneModel("looted", false).showStart and S.session == JunkNTrunkCharDB.session, "reset keeps saved session aligned")

-- Settings follow the account. Threshold, history and session follow the character.
local first = JunkNTrunkCharDB
S.layout.window.textSize = "large"
S.layout.minimap.hide = true
S.RecordOnce("corpse:9", 9, nil, 2, 50)
S.AddMoney(S.session, 75)
JunkNTrunkCharDB = nil
S.LoadCharacter()
check(S.character.threshold == 10000 and S.RuleFor(10) == "keep" and S.RuleFor(11) == "skip", "new character uses shared rules")
check(not next(S.history.junk) and S.session.money == 0, "new character starts with empty history")
check(S.layout.window.textSize == "large" and S.layout.minimap.hide, "shared layout")
check(S.RecordOnce("corpse:9", 9, nil, 1, 25) ~= nil, "independent corpse history")
S.ClearJunk()
S.SetList(10, "skip")
S.SetThreshold(55)
JunkNTrunkCharDB = first
S.LoadCharacter()
check(S.character.threshold == 15000 and S.RuleFor(10) == "skip" and S.RuleFor(11) == "skip", "shared edits survive character switch")
check(S.history.junk[9].count == 2 and S.session.money == 75, "original history preserved")
S.AddLoot(S.session, 10, nil, 1, 125)
S.session.elapsed = 120
S.LoadCharacter()
local _, duplicate = S.RecordOnce("corpse:9", 9, nil, 2, 50, 501)
local _, rate = S.ClockValues()
check(duplicate and S.history.junk[9].count == 2 and rate == 6000, "reload keeps skipped value out of GPH")
S.RecordOnce("corpse:9", 9, nil, 2, 50, 1400)
S.ClearJunk()
_, rate = S.ClockValues()
check(rate == 6000 and S.session.elapsed == 120, "expiry and clear preserve Trunk earnings and time")
S.AddLoot(S.session, 9, nil, 2, 50)
_, rate = S.ClockValues()
check(rate == 7500, "later pickup contributes to GPH")
-- Simulate upgrade from two independent character profiles and an older flat account file.
JunkNTrunkDB = { threshold = 999, junk = { [66] = {} } }
JunkNTrunkCharDB = { settings = { threshold = 40, junk = { [5] = { count = 2, value = 10 } }, seq = 8 } }
S.LoadCharacter()
check(S.character.threshold == 40 and S.db.junk == nil and S.db.seq == nil, "promote only preferences")
check(S.history.junk[5].count == 2 and S.history.seq == 8 and not S.history.junk[66], "migrate first history")
JunkNTrunkCharDB = { settings = { threshold = 60, junk = { [6] = { count = 1, value = 1 } } } }
S.LoadCharacter()
check(S.character.threshold == 60 and S.history.junk[6] and not S.history.junk[5], "second migration keeps settings and own history")
S.LoadCharacter()
check(S.history.junk[6] and not JunkNTrunkCharDB.settings and S.db == JunkNTrunkDB.settings, "migration is repeatable")
-- Upgrade the shared threshold without letting the first edit change later migrations.
JunkNTrunkDB = { settings = { threshold = 25000 } }
JunkNTrunkCharDB = {}
S.LoadCharacter()
local main = JunkNTrunkCharDB
local stack = { id = 123, vendor = 15000, quality = 1 }
check(main.threshold == 25000 and not S.db.threshold and not S.Decide(stack), "inherit previous shared amount")
S.SetThreshold(0)
check(S.Decide(stack) and S.SettingsSummary().threshold == 0, "zero threshold applies to main")
JunkNTrunkCharDB = {}
S.LoadCharacter()
local alt = JunkNTrunkCharDB
check(alt.threshold == 25000 and not S.Decide(stack), "alt inherits original amount despite main edit")
S.SetThreshold(20000)
JunkNTrunkCharDB = main
S.LoadCharacter()
check(S.ThresholdText() == "0c" and S.Decide(stack), "main keeps zero after switch")
JunkNTrunkCharDB = alt
S.LoadCharacter()
check(S.ThresholdText() == "2g" and not S.Decide(stack), "alt keeps edited threshold")
S.ClearJunk()
S.ResetSession()
for i = 1, 100 do
	S.Record(i, nil, 2, 10)
	S.AddLoot(S.session, i, nil, 1, i)
end
S.Record(7, nil, 1, 5)
S.AddLoot(S.session, 3, nil, 1, 1)
local foldedJunk = S.PaneModel("looted", false)
local foldedTrunk = S.PaneModel("junk", false)
check(foldedJunk.junkCount == 201 and foldedJunk.junkValue == 1005, "strip totals include hidden entries")
check(#foldedJunk.strip == 6 and #foldedTrunk.strip == 6, "bounded recent icons")
local byTime = {3, 100, 99, 98, 97, 96}
for i = 1, 6 do
	check(foldedJunk.strip[i].id == foldedTrunk.rows[i].id and foldedTrunk.strip[i].id == byTime[i], "recent order " .. i)
end
print("ok, " .. checks .. " checks")
