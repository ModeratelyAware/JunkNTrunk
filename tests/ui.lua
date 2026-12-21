-- Run from the project root: lua5.1 tests/ui.lua. Builds the window against fake frames and drives
-- refresh, panes, collapse and the session controls, to catch nil calls. It can't check the look.
local n = 0
local function check(v, msg) n = n + 1; if not v then error("FAILED: " .. msg, 2) end end
local RETURNS = {
	CreateLine = function() return Fake() end,
	GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end,
	GetSize = function() return 300, 300 end, GetLeft = function() return 100 end, GetTop = function() return 500 end,
	GetWidth = function() return 140 end, GetCenter = function() return 0, 0 end, GetEffectiveScale = function() return 1 end,
	IsShown = function(self) return self._shown ~= false end, HasFocus = function() return false end,
	GetChecked = function() return true end, IsMouseOver = function() return false end, GetText = function() return "" end,
	CreateTexture = function() return Fake() end, CreateFontString = function() return Fake() end, CreateMaskTexture = function() return Fake() end,
	Show = function(self) self._shown = true end, Hide = function(self) self._shown = false end,
	SetShown = function(self, v) self._shown = v and true or false end,
	SetScript = function(self, k, fn) self._scripts[k] = fn end,
	SetText = function(self, t) self._text = t end,
	SetAlpha = function(self, alpha) self._alpha = alpha end,
}
FIELDS = { icon = 1, Text = 1, text = 1, CloseButton = 1, Inset = 1, TitleText = 1, Bg = 1, NineSlice = 1, SetTitle = 1 }
function Fake()
	local o = { _scripts = {} }
	return setmetatable(o, { __index = function(_, k)
		if FIELDS[k] then return nil end
		return RETURNS[k] or function() end
	end })
end
function CreateFrame() return Fake() end
UIParent, Minimap, GameTooltip = Fake(), Fake(), Fake()
StaticPopupDialogs = {}
function StaticPopup_Show() end
local initRow
function CreateScrollBoxListLinearView()
	local view = Fake()
	view.SetElementInitializer = function(_, _, fn) initRow = fn end
	return view
end
function CreateDataProvider(rows) return rows end
ScrollUtil = { InitScrollBoxListWithScrollBar = function() end }
local itemName = "Thing"
C_Item = { GetItemInfo = function() return itemName, nil, 1 end, GetItemIconByID = function() return 1 end }
C_Timer = { After = function() end, NewTimer = function() return Fake() end, NewTicker = function() return Fake() end }
function GetMoneyString(c) return tostring(c) end
function time() return 1000 end
function GetTime() return 1 end
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
function GetCVar() return "0" end
function SetCVar() end
function GetMoney() return 0 end
SlashCmdList = {}
local handler
CreateFrame = function() local f = Fake(); f.SetScript = function(self, k, fn) if k == "OnEvent" and not handler then handler = fn end; self._scripts[k] = fn end; return f end

local made = {}
function CreateFont(name) local f = Fake(); f.GetFont = function() return "Fonts\\F.ttf", f._size or 10, "" end
	f.SetFont = function(self, _, size) self._size = size end; made[name] = f; _G[name] = f; return f end
for _, base in ipairs({ "GameFontNormal", "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall", "GameFontRed" }) do
	local f = Fake(); f.GetFont = function() return "Fonts\\F.ttf", 10, "" end; _G[base] = f
end
local S = {}
-- Exercise the actual manifest order, including new modules.
for file in io.lines("JunkNTrunk/JunkNTrunk.toc") do
	if file:match("%.lua$") then assert(loadfile("JunkNTrunk/" .. file))("JunkNTrunk", S) end
end
handler(nil, "ADDON_LOADED", "JunkNTrunk")
handler(nil, "PLAYER_LOGIN")
S.Record(5, "|Hitem:5:|h[A]|h", 2, 30, 1)
S.AddLoot(S.session, 6, "|Hitem:6:|h[B]|h", 1, 500)
S.AddMoney(S.session, 99)
S.session.elapsed = 600
for _ = 1, 2 do
	S.ToggleWindow(true)
	S.SetPane("junk"); S.SetPane("looted")
	S.SetCollapsed(true); S.SetCollapsed(false)
	S.OnClockTick()
	S.TogglePause(); S.TogglePause()
	S.Changed()
end
-- Text sizes: fonts scale, the window rebuilds, a bad size is refused
S.ToggleWindow(true)
for _, size in ipairs({ "larger", "small", "large", "normal" }) do check(S.SetTextSize(size), "text " .. size) end
S.SetTextSize("larger")
check(made.JunkNTrunkGameFontNormalSmall and made.JunkNTrunkGameFontNormalSmall._size == 14, "fonts scaled to 140%")
check(not S.SetTextSize("huge"), "unknown size refused")
S.SetTextSize("normal")
check(made.JunkNTrunkGameFontNormalSmall._size == 10 and S.db.window.textSize == "normal", "back to normal")

-- Loot rules view and dropping an item from the bags
S.db.keep[7] = true; S.db.skip[8] = true
SlashCmdList.JUNKNTRUNK("rules")
check(S.db.window.pane == "rules" and S.db.window.back == "looted", "rules view remembers the way back")
function GetCursorInfo() return "item", 9 end
function ClearCursor() end
S.SetPane("rules")
check(S.db.window.back == "looted", "back kept")
S.SetPane(S.db.window.back)
check(S.db.window.pane == "looted", "back to Trunk")
SlashCmdList.JUNKNTRUNK("show"); SlashCmdList.JUNKNTRUNK("show"); SlashCmdList.JUNKNTRUNK("")
S.TogglePause(); StaticPopupDialogs.JUNKNTRUNK_RESET.OnAccept()
check(S.session.elapsed == 0 and S.session.money == 0, "reset")
check(S.db.window.pane == "looted", "state kept")

S.ToggleWindow(true)
S.TogglePause()
local normal = JunkNTrunkFrame
local heading
local setHeading = normal.SetHeading
normal.SetHeading = function(self, label) heading = label; setHeading(self, label) end
S.SetPane("junk")
check(heading == "Junk" and normal.strip.label._text == "Trunk", "Junk header and Trunk strip")
local sort, sorts = table.sort, 0
table.sort = function(...) sorts = sorts + 1; return sort(...) end
S.OnClockTick()
check(sorts == 0, "Junk tick skips sorting")
S.SetPane("looted")
check(heading == "Trunk" and normal.strip.label._text == "Junk", "Trunk header and Junk strip")
sorts = 0
S.OnClockTick()
check(sorts == 0, "Trunk tick skips sorting")
S.SetCollapsed(true)
check(sorts == 0, "collapsed refresh skips sorting")
table.sort = sort
SlashCmdList.JUNKNTRUNK("rules")
check(not S.db.window.collapsed, "rules open expanded")
S.SetTextSize("small")
S.SetTextSize("normal")
check(normal == JunkNTrunkFrame, "reuse normal layout")

S.SetPane("looted")
S.ResetSession()
local button = JunkNTrunkFrame.start.button
check(JunkNTrunkFrame.start.label._text == "Start Tracking" and button.tip() == "Start Tracking", "action label and tooltip agree")
check(JunkNTrunkFrame.start.sub._text == "Your loot and gold per hour.", "supporting sentence")
check(JunkNTrunkFrame.summary._text:find("not tracking", 1, true), "lowercase status")
S.TogglePause()
check(button.tip() == "Pause Session", "running action")
S.TogglePause()
check(button.tip() == "Resume Session", "paused action")
S.ResetSession()
JunkNTrunkFrame.IsMouseOver = function() return true end
JunkNTrunkFrame._scripts.OnUpdate(JunkNTrunkFrame, 0.11)
check(button._alpha == 1, "start button fully visible on hover")
JunkNTrunkFrame.IsMouseOver = function() return false end
JunkNTrunkFrame._scripts.OnUpdate(JunkNTrunkFrame, 0.11)
check(button._alpha == 0.45, "start button dims with idle window")
check(S.title == "Junk 'n' Trunk" and SLASH_JUNKNTRUNK1 == "/jnt" and SLASH_JUNKNTRUNK2 == nil, "name and single command")
-- Commands and frame callbacks share the same action and presentation paths.
local command = SlashCmdList.JUNKNTRUNK
local chat = {}
DEFAULT_CHAT_FRAME.AddMessage = function(_, text) chat[#chat + 1] = text end
command("")
check(#chat == 17, "one status and sixteen command lines")
for i = 2, #chat do
	local _, count = chat[i]:gsub("/jnt ", "")
	check(count == 1 and not chat[i]:find("\n"), "single command on line " .. i)
end
local state, amount = S.SessionState(), S.SessionTotal(S.session)
for _, removed in ipairs({"list", "reset", "clear", "pause", "text small"}) do
	command(removed)
	check(chat[#chat]:find("unknown command", 1, true), "removed " .. removed)
end
check(S.SessionState() == state and S.SessionTotal(S.session) == amount, "removed shortcuts preserve data")
command("quality off")
command("source vendor")
command("1g50s")
local settings = S.SettingsSummary()
check(settings.keepQuality == false and settings.source == "vendor" and S.ThresholdText() == "1g50s", "command settings")
command("keep 42")
command("skip 42")
check(S.RuleFor(42) == "skip", "command rule replacement")
command("forget 42")
check(not S.RuleFor(42), "command rule removal")
command("minimap")
check(S.layout.minimap.hide, "command minimap visibility")
StaticPopupDialogs.JUNKNTRUNK_CLEAR.OnAccept()
check(S.PaneModel("junk", true).junkValue == 0, "clear confirmation action")
check(normal.strip.info._text == "nothing yet", "empty Junk strip")
S.SetPane("junk")
check(normal.total._text:find("nothing yet", 1, true), "empty Junk header")
check(normal.empty._text == "Items left behind appear here.", "Junk explanation")
S.Record(42, nil, 2, nil)
S.Changed()
check(normal.total._text == "2 items", "unpriced Junk has a count")
S.SetCollapsed(true)
check(normal.total._text == "2 items", "collapsed Junk keeps the count")
check(normal.clear:IsShown() and not normal.sessionButton:IsShown() and not normal.summary:IsShown(), "collapsed Junk only has Junk actions")
S.SetCollapsed(false)
local strip = normal.strip
check(normal.clear._text == "Clear" and strip.clear._text == "Clear", "Clear button in both positions")
check(strip.sessionButton:IsShown() and strip.info._text:find("not tracking", 1, true), "idle tracker follows Trunk")
strip.sessionButton._scripts.OnClick()
check(S.SessionState() == "running" and S.db.window.pane == "junk", "start without swapping")
S.session.elapsed = 75
S.OnClockTick()
check(strip.info._text == "1m 15s" and normal.total._text == "2 items", "timer stays with Trunk")
strip.sessionButton._scripts.OnClick()
check(strip.resetButton:IsShown() and not normal.resetButton:IsShown(), "paused reset stays with Trunk")
strip._scripts.OnClick()
check(normal.sessionButton:IsShown() and normal.resetButton:IsShown() and not normal.clear:IsShown(), "Trunk controls return to header")
check(strip.clear:IsShown() and not strip.sessionButton:IsShown(), "Clear follows Junk")
local popup
StaticPopup_Show = function(id) popup = id end
check(normal.resetButton._text == "Reset" and strip.resetButton._text == "Reset", "Reset button in both positions")
normal.resetButton._scripts.OnClick()
check(popup == "JUNKNTRUNK_RESET" and S.SessionState() == "paused", "reset waits for confirmation")
strip.clear._scripts.OnClick()
check(popup == "JUNKNTRUNK_CLEAR" and S.db.window.pane == "looted" and S.history.junk[42], "strip Clear only asks for confirmation")
S.SetPane("rules")
check(not normal.clear:IsShown() and not normal.resetButton:IsShown() and not normal.sessionButton:IsShown(), "rules have no pane actions")
-- Simulate measured text widths at each minimum size. The client still
-- determines real glyph widths, coin textures and final anchor positions.
local scale = 1
RETURNS.GetStringWidth = function(self)
	local text = (rawget(self, "_text") or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	return #text * 6 * scale
end
RETURNS.SetWordWrap = function(self, wrap) self._wrap = wrap end
function GetMoneyString(c) return tostring(c) .. " gold 99 silver 99 copper" end
local long = string.rep("Long Name ", 10)
itemName = long
S.Record(55, nil, 999999, 12345678999)
S.AddMoney(S.session, 12345678999)
S.session.elapsed = 3600
for _, size in ipairs({"small", "normal", "large", "larger"}) do
	scale = S.TEXT_SIZES[size]
	S.SetTextSize(size)
	local f = JunkNTrunkFrame
	f.collapse.GetLeft = function() return f.minWidth - 33 * scale end
	f.resetButton.GetRight = function() return 105 * scale end
	f.clear.GetRight = function() return 80 * scale end
	f.strip.GetWidth = function() return f.minWidth - 18 end
	f.strip.clear.GetWidth = function() return 36 * scale end
	f.strip.resetButton.GetWidth = f.strip.clear.GetWidth
	S.SetPane("looted")
	check(f.total._text:find("/h", 1, true) and not f.total._text:find("copper"), "compact GPH " .. size)
	check(f.resetButton:IsShown() and f.strip.info._text:find("items") and not f.strip.info._text:find("copper"), "narrow Junk strip " .. size)
	S.SetCollapsed(true)
	check(f.resetButton:IsShown() and f.total._text:find("/h", 1, true), "collapsed paused controls " .. size)
	S.SetCollapsed(false)
	S.SetPane("junk")
	check(f.total._text:find("left") and not f.total._text:find("copper"), "compact Junk total " .. size)
	check(f.strip.resetButton:IsShown() and not f.strip.icons[6]:IsShown(), "strip actions before icons " .. size)
	local row = Fake()
	row.GetWidth = function() return f.minWidth - 30 end
	initRow(row, {id = 55, kind = "junk", count = 999999, value = 12345678999})
	check(row.name._text == long and row.name._wrap == false and row.count._text == "x999999" and not row.value._text:find("copper"), "narrow item row " .. size)
end
print("ok, " .. n .. " checks")
