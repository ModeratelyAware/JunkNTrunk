local _, S = ...
local Print = S.Print
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

-- Slash commands
local QUALITY = { [0] = "poor", "common", "uncommon", "rare", "epic", "legendary" }

local function State(on) return on and "on" or "off" end

local function Help()
	local d = S.SettingsSummary()
	local function line(command, description)
		DEFAULT_CHAT_FRAME:AddMessage("  |cffffd100/jnt " .. command .. "|r  " .. description)
	end
	Print("filtering " .. State(d.enabled) .. "  •  leave under " .. S.ThresholdText())
	line("show", "Toggle the window")
	line("minimap", "Toggle the minimap button")
	line("on", "Enable filtering")
	line("off", "Restore Blizzard Auto Loot")
	line("50s", "Set Leave Under for this character")
	line("rules", "Open Loot Rules")
	line("keep <item>", "Always Loot")
	line("skip <item>", "Never Loot")
	line("forget <item>", "Remove an item rule")
	line("source max/vendor/ah", "Filter prices (" .. d.source .. ")")
	line("quality 0-5/off", "Keep this quality and up (" .. (QUALITY[d.keepQuality] or "off") .. ")")
	line("unpriced", "Loot unpriced items (" .. State(d.keepUnpriced) .. ")")
	line("gathering", "Loot all gathering drops (" .. State(d.gatherAll) .. ")")
	line("report", "Report skipped items (" .. State(d.report) .. ")")
	line("compat", "Check for loot conflicts")
	line("debug", "Toggle diagnostics (" .. State(d.debug) .. ")")
end

SLASH_JUNKNTRUNK1 = "/jnt"
SlashCmdList.JUNKNTRUNK = function(msg)
	local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = cmd:lower()
	if cmd == "" then
		Help()
	elseif cmd == "compat" then
		S.CompatibilityReport()
	elseif cmd == "debug" then
		local on = S.ToggleOption("debug")
		Print("debug " .. (on and "on - each loot slot's price and decision is printed." or "off"))
	elseif cmd == "rules" then
		S.ToggleWindow(true); S.SetPane("rules")
	elseif cmd == "show" then
		S.ToggleWindow()
	elseif cmd == "minimap" then
		S.ToggleMinimap()
		Print(S.layout.minimap.hide and "minimap button hidden - /jnt minimap brings it back." or "minimap button shown.")
	elseif cmd == "on" then
		S.SetEnabled(true); Print("filtering on.")
	elseif cmd == "off" then
		S.SetEnabled(false)
		Print(S.FilterOffText())
	elseif cmd == "source" then
		local source = rest:lower()
		if not S.SetSource(source) then Print("/jnt source max/vendor/ah") return end
		local label = { max = "higher of vendor and auction", vendor = "vendor", ah = "auction" }
		Print("filter price: " .. label[source] .. ".")
	elseif cmd == "quality" then
		local q = tonumber(rest)
		if rest:lower() == "off" then q = false end
		if not S.SetQuality(q) then Print("/jnt quality 0-5 or off (3 = rare)") return end
		Print(q and ("keep " .. QUALITY[q] .. " and up.") or "quality rule off.")
	elseif cmd == "unpriced" then
		local on = S.ToggleOption("keepUnpriced")
		Print("unpriced items are " .. (on and "looted" or "left behind"))
	elseif cmd == "gathering" then
		local on = S.ToggleOption("gatherAll")
		Print(on and "gathering bypasses filters." or "gathering uses normal filters.")
	elseif cmd == "report" then
		local on = S.ToggleOption("report")
		Print("report " .. (on and "on" or "off"))
	elseif cmd == "keep" or cmd == "skip" or cmd == "forget" then
		local id = S.ItemID(rest) or tonumber(rest)
		if not S.SetList(id, cmd ~= "forget" and cmd or nil) then Print("shift-click an item into chat after /jnt " .. cmd) return end
		Print((select(2, GetItemInfo(id)) or ("item " .. id)) ..
			({ keep = " will always be looted", skip = " will never be looted", forget = " uses the price rule again" })[cmd])
	else
		local copper = S.ParseMoney(cmd .. rest)
		if S.SetThreshold(copper) then Print("leave under " .. S.ThresholdText() .. " per stack.")
		else Print("unknown command - type /jnt") end
	end
end
