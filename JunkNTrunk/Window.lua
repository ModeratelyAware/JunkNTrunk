-- JunkNTrunk window. Two panes: Looted (this session, with gold per hour in the header) and Junk (left behind).
-- One is the big list; the other folds into a strip along the bottom showing its total and top icons, and a
-- click on the strip swaps them. Collapsed, only the header (session time and gold per hour) is left.
local addonName, S = ...
-- This client dropped the old item globals: use C_Item, falling back for older clients.
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

local WIDTH, HEIGHT = 300, 320
-- Text size (accessibility): JunkNTrunk draws with its own copies of the game fonts, scaled, so other addons and
-- the game's UI are untouched; every height in the window follows the same scale (Z). A size change rebuilds
-- the window at the new measurements.
S.TEXT_SIZES = { small = 0.9, normal = 1, large = 1.2, larger = 1.4 }
local m = 1
local function Z(n) return math.floor(n * m + 0.5) end
local DIMENS = { actionGap = 4, buttonPadding = 4, iconLabelGap = 8, controlGap = 8, checkboxInset = 2 }
local rowH, stripH, headerH = 20, 20, 22
local FONT_BASES = { "GameFontNormal", "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall", "GameFontRed" }
local fonts = {} -- [base] = { obj, size }
local function F(base) return fonts[base] and fonts[base].name or base end

local function ApplyFonts()
	m = S.TEXT_SIZES[S.layout.window.textSize or "normal"] or 1
	rowH, stripH, headerH = Z(20), Z(20), Z(22)
	if not CreateFont then return end
	for _, base in ipairs(FONT_BASES) do
		local src = _G[base]
		if src and src.GetFont then
			local font = fonts[base]
			if not font then
				local name = addonName .. base
				local obj = CreateFont(name)
				obj:CopyFontObject(src)
				font = { obj = obj, name = name, size = select(2, src:GetFont()) or 12 }
				fonts[base] = font
			end
			local path, _, flags = src:GetFont()
			if path then font.obj:SetFont(path, font.size * m, flags or "") end
		end
	end
end
-- The big pane's name is the title.
local PANES = {
	looted = { label = "Trunk", other = "junk" },
	junk = { label = "Junk", other = "looted" },
	rules = { label = "Loot Rules" }, -- the keep and never lists; its strip goes back to the pane before
}

local function CurrentPane() return PANES[S.layout.window.pane] and S.layout.window.pane or "looted" end

local frame
local frames = {} -- reuse one layout per text size
local WindowMenu  -- defined below, used by the builders

local function Money(copper)
	copper = math.floor(copper or 0)
	if GetMoneyString then return GetMoneyString(copper, true) end
	return S.FormatMoney(copper)
end


local function SaveGeometry(f)
	local w = S.layout.window
	local point, _, relativePoint, x, y = f:GetPoint(1)
	w.point, w.relativePoint, w.x, w.y = point, relativePoint, x, y
	if not w.collapsed then w.width, w.height = f:GetSize() end
end

local function ItemName(link, id)
	local name, _, quality = GetItemInfo(link or id)
	name = name or (link and link:match("%[(.-)%]")) or ("item " .. id)
	local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	if color and color.hex then return color.hex .. name .. "|r" end
	return name
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

-- An item on the cursor dropped on the window goes on the always-loot list (in the Loot rules view).
local function DropCursorItem()
	if S.layout.window.pane ~= "rules" or not GetCursorInfo then return end
	local kind, id = GetCursorInfo()
	if kind ~= "item" or not id then return end
	ClearCursor()
	S.SetList(id, "keep")
	S.Print((select(2, GetItemInfo(id)) or ("item " .. id)) .. " will always be looted.")
end

local function LookupRuleItem(id)
	local name, link = GetItemInfo(id)
	if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
	return name, link
end

local function RowMenu(row)
	local data = row.data
	if not (MenuUtil and MenuUtil.CreateContextMenu) then
		S.SetList(data.id, S.RuleFor(data.id) ~= "keep" and "keep" or nil)
		return
	end
	MenuUtil.CreateContextMenu(row, function(_, root)
		root:CreateTitle(ItemName(data.link, data.id))
		local list = S.RuleFor(data.id)
		root:CreateRadio("Use the Price Rule", function() return list == nil end, function() S.SetList(data.id, nil) end)
		root:CreateRadio("Always Loot", function() return list == "keep" end, function() S.SetList(data.id, "keep") end)
		root:CreateRadio("Never Loot", function() return list == "skip" end, function() S.SetList(data.id, "skip") end)
		if data.kind == "junk" then
			root:CreateDivider()
			root:CreateButton("Remove from This List", function()
				S.RemoveJunk(data.id)
			end)
		end
	end)
end

local function InitRow(row, data)
	if not row.icon then
		row:SetHeight(rowH)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(Z(16), Z(16))
		row.icon:SetPoint("LEFT", 4, 0)
		row.value = row:CreateFontString(nil, "OVERLAY", F("GameFontHighlightSmall"))
		row.value:SetPoint("RIGHT", -4, 0)
		row.count = row:CreateFontString(nil, "OVERLAY", F("GameFontDisableSmall"))
		row.count:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
		row.name = row:CreateFontString(nil, "OVERLAY", F("GameFontNormalSmall"))
		row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
		row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		local hl = row:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.08)
		row:SetScript("OnEnter", function(self)
			local d = self.data
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if d.link then GameTooltip:SetHyperlink(d.link) else GameTooltip:SetItemByID(d.id) end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		row:SetScript("OnReceiveDrag", DropCursorItem)
		row:SetScript("OnClick", function(self, mouse)
			if mouse == "RightButton" then RowMenu(self)
			elseif self.data.link and HandleModifiedItemClick then HandleModifiedItemClick(self.data.link) end
		end)
	end
	row.data = data
	row.icon:SetTexture(GetItemIcon and GetItemIcon(data.id) or select(10, GetItemInfo(data.id)) or 134400)
	local name = ItemName(data.link, data.id)
	if data.kind == "rule" then
		row.name:SetText(name)
		row.count:SetText("")
		row.value:SetText(data.rule == "keep" and "|cff4cff4calways|r" or "|cffff4c4cnever|r")
		return
	end
	local rule = S.RuleFor(data.id)
	if rule == "keep" then name = name .. " |cff4cff4c(keep)|r" end
	if rule == "skip" then name = name .. " |cffff4c4c(never)|r" end
	row.name:SetText(name)
	row.count:SetText("x" .. data.count)
	row.value:SetText(data.value > 0 and Money(data.value) or "|cff808080-|r")
	-- Leave space for the icon, gaps and at least a short item name.
	local width = row:GetWidth()
	if width and width > 0 and data.value > 0 and
		(row.value:GetStringWidth() or 0) + (row.count:GetStringWidth() or 0) > width - Z(80) then
		row.value:SetText(S.CompactMoney(data.value))
	end
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function Tip(widget, title, text)
	widget:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(type(title) == "function" and title() or title)
		if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Round play/pause button, drawn flat: a gold ring, a dark disc, and a play triangle (a square with its
-- right corners pinched together) or two pause bars. SetState("running") shows pause, anything else play.
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local GOLD = { 1, 0.82, 0 }

local function Disc(b, layer, sub, inset, r, g, bl, a)
	local t = b:CreateTexture(nil, layer, nil, sub)
	t:SetPoint("TOPLEFT", inset, -inset)
	t:SetPoint("BOTTOMRIGHT", -inset, inset)
	t:SetColorTexture(r, g, bl, a)
	local mask = b:CreateMaskTexture()
	mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(t)
	t:AddMaskTexture(mask)
	return t
end

local SESSION_ACTION = {
	idle = "Start Tracking",
	running = "Pause Session",
	paused = "Resume Session",
}

local function SessionAction()
	return SESSION_ACTION[S.SessionState()]
end

local function PlayButton(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	local ringWidth = math.max(1, math.floor(size / 22 + 0.5))
	b.ring = Disc(b, "BACKGROUND", 1, 0, GOLD[1], GOLD[2], GOLD[3], 0.55)
	b.disc = Disc(b, "BACKGROUND", 2, ringWidth, 0.06, 0.05, 0.04, 0.95)
	local glyph = size * 0.38

	local play = b:CreateTexture(nil, "ARTWORK")
	play:SetSize(glyph * 0.9, glyph)
	play:SetPoint("CENTER", glyph * 0.08, 0)
	if play.SetVertexOffset then
		play:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
		play:SetVertexOffset(3, 0, -glyph / 2) -- upper right down to the middle
		play:SetVertexOffset(4, 0, glyph / 2)  -- lower right up to the middle
	else
		play:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
	end
	b.play = play

	b.pause = {}
	for i, x in ipairs({ -glyph * 0.22, glyph * 0.22 }) do
		local bar = b:CreateTexture(nil, "ARTWORK")
		bar:SetSize(math.max(2, glyph * 0.26), glyph)
		bar:SetPoint("CENTER", x, 0)
		bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
		b.pause[i] = bar
	end

	b:SetScript("OnEnter", function(self)
		self.ring:SetAlpha(1)
		self.disc:SetColorTexture(0.12, 0.1, 0.06, 0.95)
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(self.tip())
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(self)
		self.ring:SetAlpha(self.ringAlpha or 0.55)
		self.disc:SetColorTexture(0.06, 0.05, 0.04, 0.95)
		GameTooltip:Hide()
	end)
	b:SetScript("OnMouseDown", function(self) self.disc:SetColorTexture(0.03, 0.02, 0.02, 1) end)
	b:SetScript("OnMouseUp", function(self) self.disc:SetColorTexture(0.12, 0.1, 0.06, 0.95) end)
	b:SetScript("OnClick", function()
		if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
		S.TogglePause()
	end)
	b.tip = SessionAction

	function b:SetState(state)
		local running = state == "running"
		self.play:SetShown(not running)
		for _, bar in ipairs(self.pause) do bar:SetShown(running) end
		self.ringAlpha = running and 0.9 or 0.55
		self.ring:SetAlpha(self.ringAlpha)
	end
	b:SetState("idle")
	return b
end

-- Back arrow (Android's arrow_back, flat and gold): a left-pointing triangle head and a short bar.
local function BackButton(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size + 6, size + 6) -- a bigger hit area than the glyph
	local head = b:CreateTexture(nil, "ARTWORK")
	local h = size * 0.8
	head:SetSize(h * 0.55, h)
	head:SetPoint("LEFT", 3, 0)
	local bar = b:CreateTexture(nil, "ARTWORK")
	bar:SetSize(size * 0.55, math.max(2, math.floor(size / 6 + 0.5)))
	bar:SetPoint("LEFT", head, "RIGHT", -1, 0)
	if head.SetVertexOffset then
		head:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
		head:SetVertexOffset(1, 0, -h / 2) -- upper left down to the middle
		head:SetVertexOffset(2, 0, h / 2)  -- lower left up to the middle
	else
		head:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
		bar:Hide()
	end
	bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.82, 0, 0.12)
	local mask = b:CreateMaskTexture()
	mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(hl)
	hl:AddMaskTexture(mask)
	b:SetScript("OnClick", function()
		if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
		S.SetPane(S.layout.window.back or "looted")
	end)
	return b
end

-- Window parts: the list (in f.Inset), the footer controls (in f.foot) and the resize grip.
local function PaneButton(parent, label, tooltip, popup)
	local button = CreateFrame("Button", nil, parent)
	button:SetNormalFontObject(F("GameFontHighlightSmall"))
	button:SetHighlightFontObject(F("GameFontNormalSmall"))
	button:SetText(label)
	local text = button:GetFontString()
	button:SetSize((text and text:GetStringWidth() or Z(28)) + 2 * Z(DIMENS.buttonPadding), Z(13))
	local bg = button:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, 0.1)
	local highlight = button:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 0.82, 0, 0.15)
	button:SetScript("OnClick", function() StaticPopup_Show(popup) end)
	Tip(button, tooltip)
	button:Hide()
	return button
end

-- Child buttons handle their own clicks independently of the strip's swap action.
local function BuildPaneActions(host, title)
	host.sessionButton = PlayButton(host, Z(13))
	host.sessionButton:SetPoint("LEFT", title, "RIGHT", Z(DIMENS.actionGap), 0)
	host.resetButton = PaneButton(host, "Reset", "Reset Session", "JUNKNTRUNK_RESET")
	host.resetButton:SetPoint("LEFT", host.sessionButton, "RIGHT", Z(DIMENS.actionGap), 0)
	host.clear = PaneButton(host, "Clear", "Clear Junk List", "JUNKNTRUNK_CLEAR")
	host.clear:SetPoint("LEFT", title, "RIGHT", Z(DIMENS.actionGap), 0)
end

local function Chevron(parent, anchor, x, direction)
	local strokes = {}
	for side = -1, 1, 2 do
		local stroke = parent:CreateLine(nil, "OVERLAY")
		stroke:SetThickness(1.25 * m)
		stroke:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
		stroke:SetStartPoint(anchor, parent, x, direction * Z(2))
		stroke:SetEndPoint(anchor, parent, x + side * Z(4), -direction * Z(2))
		strokes[#strokes + 1] = stroke
	end
	return strokes
end

local function BuildList(f, pad)
	local bottom = pad + stripH
	if CreateScrollBoxListLinearView and ScrollUtil and CreateDataProvider then
		local box = CreateFrame("Frame", nil, f.Inset, "WowScrollBoxList")
		box:SetPoint("TOPLEFT", pad, -pad)
		box:SetPoint("BOTTOMRIGHT", -(pad + 13), bottom)
		local bar = CreateFrame("EventFrame", nil, f.Inset, "MinimalScrollBar")
		bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
		bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
		local view = CreateScrollBoxListLinearView()
		view:SetElementExtent(rowH)
		view:SetElementInitializer("Button", InitRow)
		ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
		f.scrollBox, f.scrollBar = box, bar
		-- Loot rules has no strip: the list takes its room
		f.SetStripShown = function(self, shown)
			self.strip:SetShown(shown)
			box:SetPoint("BOTTOMRIGHT", -(pad + 13), shown and bottom or pad)
		end
	else
		local missing = f.Inset:CreateFontString(nil, "OVERLAY", F("GameFontRed"))
		missing:SetPoint("CENTER")
		missing:SetText("This client has no ScrollBox.")
	end
	f.empty = f.Inset:CreateFontString(nil, "OVERLAY", F("GameFontDisableSmall"))
	f.empty:SetPoint("LEFT", 8, stripH / 2)
	f.empty:SetPoint("RIGHT", -8, stripH / 2)

	-- The other pane, folded: label, its total, its top item icons. Click to swap.
	local strip = CreateFrame("Button", nil, f.Inset)
	strip:SetPoint("BOTTOMLEFT", pad, pad)
	strip:SetPoint("BOTTOMRIGHT", -pad, pad)
	strip:SetHeight(stripH)
	local bg = strip:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, 0.04)
	local edge = strip:CreateTexture(nil, "ARTWORK")
	edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(1)
	edge:SetColorTexture(1, 0.82, 0, 0.22)
	local hl = strip:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.82, 0, 0.08)
	local center = 4 + Z(6)
	Chevron(strip, "LEFT", center, 1)
	strip.label = strip:CreateFontString(nil, "OVERLAY", F("GameFontNormalSmall"))
	strip.labelOffset = center + Z(4) + Z(DIMENS.iconLabelGap)
	strip.label:SetPoint("LEFT", strip.labelOffset, 0)
	strip.info = strip:CreateFontString(nil, "OVERLAY", F("GameFontDisableSmall"))
	BuildPaneActions(strip, strip.label)
	strip.rate = strip:CreateFontString(nil, "OVERLAY", F("GameFontHighlightSmall"))
	strip.rate:SetPoint("RIGHT", -4, 0)
	strip.icons = {}
	for i = 1, S.STRIP_LIMIT do
		local icon = strip:CreateTexture(nil, "OVERLAY")
		icon:SetSize(Z(14), Z(14))
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		-- Newest leftmost, right after the strip's text
		if i == 1 then icon:SetPoint("LEFT", strip.info, "RIGHT", 6, 0) else icon:SetPoint("LEFT", strip.icons[i - 1], "RIGHT", 2, 0) end
		strip.icons[i] = icon
	end
	strip:SetScript("OnClick", function()
		if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
		S.SetPane(PANES[CurrentPane()].other)
	end)
	Tip(strip, function() return "Show " .. PANES[PANES[CurrentPane()].other].label end)
	f.strip = strip

	f.Inset:EnableMouse(true)
	f.Inset:RegisterForDrag("LeftButton") -- the list area still moves the window
	f.Inset:SetScript("OnDragStart", function() f:StartMoving() end)
	f.Inset:SetScript("OnDragStop", function() f:StopMovingOrSizing(); SaveGeometry(f) end)
	f.Inset:SetScript("OnReceiveDrag", DropCursorItem)
	f.Inset:SetScript("OnMouseUp", function(_, mouse)
		if mouse == "LeftButton" then DropCursorItem() elseif mouse == "RightButton" then WindowMenu(f) end
	end)

	-- Idle Trunk: a big start button in the middle of the list area
	local start = CreateFrame("Frame", nil, f.Inset)
	start:SetPoint("TOPLEFT", 0, 0)
	start:SetPoint("BOTTOMRIGHT", 0, stripH + pad)
	start.button = PlayButton(start, Z(46))
	start.button:SetPoint("CENTER", 0, Z(18))
	start.label = start:CreateFontString(nil, "OVERLAY", F("GameFontNormal"))
	start.label:SetPoint("TOP", start.button, "BOTTOM", 0, -8)
	start.label:SetText(SESSION_ACTION.idle)
	start.sub = start:CreateFontString(nil, "OVERLAY", F("GameFontDisableSmall"))
	start.sub:SetPoint("TOP", start.label, "BOTTOM", 0, -3)
	start.sub:SetText("Your loot and gold per hour.")
	start:Hide()
	f.start = start
end


local function BuildFooter(f)
	local foot = f.foot
	local check = CreateFrame("CheckButton", nil, foot, "UICheckButtonTemplate")
	check:SetSize(Z(18), Z(18))
	check:SetPoint("LEFT", 0, 0)
	local checkText = check.Text or check.text or check:CreateFontString(nil, "OVERLAY")
	checkText:SetFontObject(F("GameFontNormalSmall"))
	checkText:SetText("on")
	checkText:ClearAllPoints()
	-- The checkbox texture already has a transparent margin inside its frame.
	checkText:SetPoint("LEFT", check, "RIGHT", Z(DIMENS.iconLabelGap - DIMENS.checkboxInset), 0)
	check:SetScript("OnClick", function(self) S.SetEnabled(self:GetChecked()) end)
	Tip(check, S.title .. " enabled", "Off gives Blizzard autoloot back. Hold Shift to loot everything once.")
	f.check = check

	local label = foot:CreateFontString(nil, "OVERLAY", F("GameFontDisableSmall"))
	label:SetPoint("LEFT", checkText, "RIGHT", Z(DIMENS.controlGap), 0)
	label:SetText("leave under")

	local box = CreateFrame("EditBox", nil, foot)
	box:SetSize(Z(54), Z(16))
	box:SetTextInsets(4, 4, 0, 0)
	local bg = box:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, 0.07)
	box:SetPoint("LEFT", label, "RIGHT", 6, 0)
	box:SetAutoFocus(false)
	box:SetFontObject(F("GameFontHighlightSmall"))
	local function reset(self) self:SetText(S.ThresholdText()) end
	box:SetScript("OnEnterPressed", function(self)
		local copper = S.ParseMoney(self:GetText())
		if not S.SetThreshold(copper) then S.Print("try 50s, 1g or 1g20s") end
		reset(self); self:ClearFocus()
	end)
	box:SetScript("OnEscapePressed", function(self) reset(self); self:ClearFocus() end)
	box:SetScript("OnEditFocusLost", reset)
	Tip(box, "Leave Under", "This character leaves behind stacks worth this amount or less. Type 50s, 1g or 1g20s and press Enter.")
	box.Reset = reset
	f.threshold = box
end

local function BuildGrip(f, inset)
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(14, 14)
	grip:SetPoint("BOTTOMRIGHT", -inset, inset)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
	grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing(); SaveGeometry(f); S.Changed() end)
	f.grip = grip
end

local function Movable(f)
	f:SetFrameStrata("MEDIUM")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:SetResizable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SaveGeometry(self) end)
	f:SetScript("OnMouseUp", function(self, mouse) if mouse == "RightButton" then WindowMenu(self) end end)
end

local function Place(f)
	local w = S.layout.window
	f:ClearAllPoints()
	if w.point then f:SetPoint(w.point, UIParent, w.relativePoint, w.x, w.y) else f:SetPoint("CENTER", 300, 0) end
	f:SetSize(math.max(w.width or WIDTH, f.minWidth), math.max(w.height or HEIGHT, f.minHeight))
end

---------------------------------------------------------------------------
-- The window: a see-through panel with the tooltip border. Controls and a darker
-- background fade in while the mouse is over it.
---------------------------------------------------------------------------

local IDLE, HOVER = { bg = 0.45, border = 0.35, controls = 0, start = 0.45 }, { bg = 0.85, border = 0.9, controls = 1, start = 1 }

local function SmallButton(f, texture, size)
	local b = CreateFrame("Button", nil, f)
	b:SetSize(size, size)
	b:SetNormalTexture(texture)
	b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	return b
end

local function Build()
	ApplyFonts()
	local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	f.minWidth, f.minHeight, f.collapsedHeight = Z(240), Z(170), headerH + 2
	f.short = true
	Movable(f)
	f:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})

	local title = f:CreateFontString(nil, "OVERLAY", F("GameFontNormalSmall"))
	title:SetPoint("TOPLEFT", 9, -Z(7))
	-- Sub-screens (Loot rules) get an app bar: back arrow, title, and nothing that belongs to the main screen.
	f.back = BackButton(f, Z(12))
	f.back:SetPoint("TOPLEFT", 4, -Z(3))
	f.back:Hide()
	f.SetSubScreen = function(self, on)
		self.back:SetShown(on)
		title:ClearAllPoints()
		if on then title:SetPoint("LEFT", self.back, "RIGHT", 2, 0) else title:SetPoint("TOPLEFT", 9, -Z(7)) end
	end
	title:SetText(S.title)
	f.SetHeading = function(_, text) title:SetText(text) end
	BuildPaneActions(f, title)
	f.summary = f:CreateFontString(nil, "OVERLAY", F("GameFontDisableSmall"))
	f.summary:SetPoint("LEFT", f.sessionButton, "RIGHT", 4, 0)

	local close = SmallButton(f, "Interface\\Buttons\\UI-StopButton", Z(12))
	close:SetPoint("TOPRIGHT", -6, -Z(5))
	close:SetScript("OnClick", function() S.ToggleWindow(false) end)
	Tip(close, "Close", "The minimap button or /jnt show opens it again.")

	local collapse = CreateFrame("Button", nil, f)
	collapse:SetSize(Z(12), Z(12))
	local up = Chevron(collapse, "CENTER", 0, 1)
	local down = Chevron(collapse, "CENTER", 0, -1)
	collapse:SetPoint("RIGHT", close, "LEFT", -3, 0)
	collapse.SetCollapsedLook = function(self, collapsed)
		for i = 1, 2 do
			up[i]:SetShown(not collapsed)
			down[i]:SetShown(collapsed)
		end
	end
	collapse:SetScript("OnClick", function() S.SetCollapsed(not S.layout.window.collapsed) end)
	Tip(collapse, function() return S.layout.window.collapsed and "Expand" or "Collapse" end)
	f.collapse = collapse

	f.total = f:CreateFontString(nil, "OVERLAY", F("GameFontHighlightSmall"))
	f.total:SetPoint("RIGHT", collapse, "LEFT", -6, 0)
	f.summary:SetWordWrap(false)
	f.summary:SetJustifyH("LEFT")

	f.Inset = CreateFrame("Frame", nil, f)
	f.Inset:SetPoint("TOPLEFT", 4, -headerH)
	f.Inset:SetPoint("BOTTOMRIGHT", -4, Z(18) + 4)
	local line = f.Inset:CreateTexture(nil, "ARTWORK")
	line:SetPoint("TOPLEFT", 4, 0)
	line:SetPoint("TOPRIGHT", -4, 0)
	line:SetHeight(1)
	line:SetColorTexture(1, 0.82, 0, 0.25)
	BuildList(f, 2)

	f.foot = CreateFrame("Frame", nil, f)
	f.foot:SetPoint("BOTTOMLEFT", 7, 4)
	f.foot:SetPoint("BOTTOMRIGHT", -20, 4)
	f.foot:SetHeight(Z(18))
	BuildFooter(f)
	BuildGrip(f, 3)

	-- Hover fade. Children take the mouse, so poll IsMouseOver rather than OnEnter/OnLeave.
	local faded = { close, collapse, f.foot, f.grip, f.scrollBar }
	local current
	local function apply(look)
		current = look
		f.start.button:SetAlpha(look.start)
		f:SetBackdropColor(0.02, 0.02, 0.02, look.bg)
		f:SetBackdropBorderColor(0.75, 0.62, 0.38, look.border)
		for _, w in ipairs(faded) do if w then w:SetAlpha(look.controls) end end
	end
	apply(IDLE)
	local elapsed = 0
	f:SetScript("OnUpdate", function(self, dt)
		elapsed = elapsed + dt
		if elapsed < 0.1 then return end
		elapsed = 0
		local over = self:IsMouseOver(4, -4, -4, 4) or (f.threshold and f.threshold:HasFocus())
		local want = over and HOVER or IDLE
		if want ~= current then apply(want) end
	end)
	Place(f)
	return f
end


StaticPopupDialogs.JUNKNTRUNK_CLEAR = {
	text = "Clear the Junk list?\nThis clears the history of items left behind.",
	button1 = YES,
	button2 = NO,
	OnAccept = S.ClearJunk,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

-- Gold per hour, or "- /h" for the first minute.
local function GphText(rate)
	return rate and (Money(rate) .. " |cffbbbbbb/h|r") or "|cff808080- /h|r"
end

local EMPTY_JUNK = "nothing yet"
local function Count(items) return items .. (items == 1 and " item" or " items") end

local function JunkInfo(model)
	local items, value = model.junkCount, model.junkValue
	return items > 0 and (Count(items) .. (value > 0 and ("  " .. Money(value)) or "")) or EMPTY_JUNK
end

local function ShowPaneActions(host, summary, model, pane)
	host.clear:SetShown(pane == "junk")
	local active = pane == "looted"
	local paused = active and model.state == "paused"
	host.sessionButton:SetShown(active)
	host.resetButton:SetShown(paused)
	if not active then return end
	host.sessionButton:SetState(model.state)
	summary:SetPoint("LEFT", paused and host.resetButton or host.sessionButton, "RIGHT", 4, 0)
	if model.state == "idle" then
		summary:SetText("|cff808080not tracking|r")
	elseif paused then
		summary:SetText("|cffff9933" .. model.elapsed .. "|r")
	else
		summary:SetText(model.elapsed)
	end
end

-- Measure the actual space between the final action and the collapse icon.
-- Keep the rate visible before sacrificing the clock in very tight layouts.
local function FitHeader(action, amount, suffix, clock)
	local right, left = frame.collapse:GetLeft(), action:GetRight()
	if not right or not left then return end
	local room = right - left - 12
	local summary = clock and (frame.summary:GetStringWidth() or 0) + 10 or 0
	if amount and amount > 0 and (frame.total:GetStringWidth() or 0) + summary > room then
		frame.total:SetText(S.CompactMoney(amount) .. suffix)
	end
	if clock then frame.summary:SetShown((frame.total:GetStringWidth() or 0) + summary <= room) end
end

local function FitTrunk(rate)
	frame.total:SetText(GphText(rate))
	FitHeader(frame.resetButton:IsShown() and frame.resetButton or frame.sessionButton, rate, "/h", true)
end

local function RefreshHeader(pane, model)
	frame.summary:SetShown(pane == "looted")
	ShowPaneActions(frame, frame.summary, model, pane)
	if pane == "rules" then
		frame.total:SetText(("|cff4cff4c%d|r always  |cffff4c4c%d|r never"):format(model.keep, model.skip))
	elseif pane == "junk" then
		local value = model.junkValue
		if value > 0 then
			frame.total:SetText(Money(value) .. " |cffbbbbbbleft|r")
			FitHeader(frame.clear, value, " left")
		elseif model.junkCount > 0 then
			frame.total:SetText(Count(model.junkCount))
		else
			frame.total:SetText("|cff808080" .. EMPTY_JUNK .. "|r")
		end
	else
		FitTrunk(model.rate)
	end
end

-- Reserve room for Trunk controls before fitting recent item icons.
local function LayoutStripIcons(strip, rate)
	local used = strip.labelOffset + 12 + (strip.label:GetStringWidth() or 0) + (strip.info:GetStringWidth() or 0)
	if strip.sessionButton:IsShown() then used = used + Z(DIMENS.actionGap) + Z(13) + 4 end
	if strip.resetButton:IsShown() then used = used + strip.resetButton:GetWidth() + Z(DIMENS.actionGap) end
	if strip.clear:IsShown() then used = used + Z(DIMENS.actionGap) + strip.clear:GetWidth() + 6 end
	local available = strip:GetWidth() - used
	local rateWidth = (strip.rate:GetStringWidth() or 0) + 4
	if strip.hasRate and rate and rateWidth > available then
		strip.rate:SetText(S.CompactMoney(rate) .. "/h")
		rateWidth = (strip.rate:GetStringWidth() or 0) + 4
	end
	local showRate = strip.hasRate and rateWidth <= available
	strip.rate:SetShown(showRate)
	if showRate then available = available - rateWidth end
	local room = math.floor(available / (Z(14) + 2))
	for i, icon in ipairs(strip.icons) do
		icon:SetShown(i <= room and i <= strip.iconCount)
	end
end

local function Refresh()
	if not (frame and frame:IsShown()) then return end
	local pane = CurrentPane()
	frame:SetHeading(PANES[pane].label)
	frame:SetSubScreen(pane == "rules")
	local model = S.PaneModel(pane, S.layout.window.collapsed, LookupRuleItem)
	RefreshHeader(pane, model)
	if S.layout.window.collapsed then return end
	local rows = model.rows
	if pane == "rules" then
		frame.empty:SetText("Drag an item here to always loot it.\nRight-click an item in Junk or Trunk for more options.")
	elseif pane == "looted" then
		frame.empty:SetText("Your loot will appear here.")
	else
		frame.empty:SetText("Items left behind appear here.")
	end
	if model.debug and S.Debug then S.Debug(("window refresh: %s, %d rows"):format(pane, #rows)) end
	frame.check:SetChecked(model.enabled)
	if not frame.threshold:HasFocus() then frame.threshold:Reset() end
	frame.start:SetShown(model.showStart == true)
	frame.empty:SetShown(#rows == 0 and not model.showStart)
	if frame.scrollBox then
		local retain = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition
		frame.scrollBox:SetDataProvider(CreateDataProvider(rows), retain)
	end
	if frame.SetStripShown then frame:SetStripShown(pane ~= "rules") end
	if pane == "rules" then return end
	-- The folded pane
	local strip = frame.strip
	local other = PANES[pane].other
	strip.label:SetText(PANES[other].label)
	local trunk = other == "looted"
	ShowPaneActions(strip, strip.info, model, other)
	strip.hasRate = trunk and model.state ~= "idle"
	if trunk then
		strip.rate:SetText(GphText(model.rate))
	else
		strip.info:SetPoint("LEFT", strip.clear, "RIGHT", 6, 0)
		strip.info:SetText(JunkInfo(model))
		local width = strip.labelOffset + (strip.label:GetStringWidth() or 0) + Z(DIMENS.actionGap) + strip.clear:GetWidth() + 12
		if model.junkCount > 0 and width + (strip.info:GetStringWidth() or 0) > strip:GetWidth() then
			strip.info:SetText(Count(model.junkCount))
		end
	end
	strip.iconCount = math.min(#strip.icons, #model.strip)
	for i = 1, strip.iconCount do
		strip.icons[i]:SetTexture(GetItemIcon and GetItemIcon(model.strip[i].id) or 134400)
	end
	LayoutStripIcons(strip, model.rate)
end

function S.SetPane(pane)
	if not PANES[pane] then return end
	if pane == "rules" and S.layout.window.collapsed then S.SetCollapsed(false, true) end
	if pane == "rules" and S.layout.window.pane ~= "rules" then S.layout.window.back = CurrentPane() end
	S.layout.window.pane = pane
	Refresh()
end

-- Only time and rate change between loot events. Leave the lists and layout alone.
function S.OnClockTick()
	if not (frame and frame:IsShown() and S.SessionState() == "running") then return end
	local pane = CurrentPane()
	if pane == "rules" or (pane == "junk" and S.layout.window.collapsed) then return end
	local elapsed, rate = S.ClockValues()
	if pane == "looted" then
		frame.summary:SetText(elapsed)
		FitTrunk(rate)
	else
		frame.strip.info:SetText(elapsed)
		frame.strip.rate:SetText(GphText(rate))
		LayoutStripIcons(frame.strip, rate)
	end
end

-- Item names the client hadn't loaded arrive later: re-sort the rules list once they have (batched).
local pendingNames = false
local names = CreateFrame("Frame")
names:RegisterEvent("GET_ITEM_INFO_RECEIVED")
names:SetScript("OnEvent", function(_, _, id, success)
	if pendingNames or not S.layout or CurrentPane() ~= "rules" or not (frame and frame:IsShown()) then return end
	if not success or not S.RuleFor(id) then return end
	pendingNames = true
	C_Timer.After(0.3, function() pendingNames = false; Refresh() end)
end)

-- Right-click the window (anywhere but a row): session and window options.
function WindowMenu(owner)
	if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle(S.title)
		root:CreateButton(SessionAction(), function() S.TogglePause() end)
		root:CreateButton("New Session", function() StaticPopup_Show("JUNKNTRUNK_RESET") end)
		root:CreateButton("Clear Junk List", function() StaticPopup_Show("JUNKNTRUNK_CLEAR") end)
		root:CreateButton("Loot Rules", function() S.ToggleWindow(true); S.SetPane("rules") end)
		root:CreateDivider()
		local text = root:CreateButton("Text Size")
		for _, size in ipairs({ "small", "normal", "large", "larger" }) do
			text:CreateRadio(size:sub(1, 1):upper() .. size:sub(2),
				function() return (S.layout.window.textSize or "normal") == size end,
				function() C_Timer.After(0, function() S.SetTextSize(size) end) end)
		end
	end)
end

StaticPopupDialogs.JUNKNTRUNK_RESET = {
	text = "Start a new session?\nThe Trunk, time and gold per hour start over.",
	button1 = YES,
	button2 = NO,
	OnAccept = function() S.ResetSession() end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

function S.SetCollapsed(collapsed, deferRefresh)
	local w = S.layout.window
	w.collapsed = collapsed and true or false
	if not frame then return end
	-- Keep the top edge where it is while the height changes
	local left, top = frame:GetLeft(), frame:GetTop()
	frame.Inset:SetShown(not collapsed)
	frame.foot:SetShown(not collapsed)
	frame.grip:SetShown(not collapsed)
	if frame.SetResizeBounds then
		frame:SetResizeBounds(frame.minWidth, collapsed and frame.collapsedHeight or frame.minHeight)
	end
	frame:SetHeight(collapsed and frame.collapsedHeight or math.max(w.height or HEIGHT, frame.minHeight))
	if left and top then
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		SaveGeometry(frame)
	end
	frame.collapse:SetCollapsedLook(collapsed)
	if not deferRefresh then Refresh() end
end

-- show: true, false, or nil to toggle
function S.ToggleWindow(show)
	if show == nil then show = not (frame and frame:IsShown()) end
	if show and not frame then
		local size = S.TEXT_SIZES[S.layout.window.textSize] and S.layout.window.textSize or "normal"
		frame = frames[size]
		if frame then
			Place(frame)
		else
			frame = Build()
			frames[size] = frame
		end
		_G.JunkNTrunkFrame = frame
		S.SetCollapsed(S.layout.window.collapsed, true)
	end
	if frame then frame:SetShown(show) end
	S.layout.window.shown = show
	Refresh()
end

-- "small", "normal", "large" or "larger": new fonts, and the window rebuilt at the new measurements.
function S.SetTextSize(size)
	if not S.TEXT_SIZES[size] then return false end
	if size == (S.layout.window.textSize or "normal") then return true end
	S.layout.window.textSize = size
	ApplyFonts()
	local shown = frame and frame:IsShown()
	if frame then
		frame:Hide()
		frame = nil
		_G.JunkNTrunkFrame = nil
	end
	if shown then S.ToggleWindow(true) end
	return true
end

function S.OnChanged()
	Refresh()
	if S.RefreshMinimap then S.RefreshMinimap() end
end

function S.OnReady()
	S.ApplyMinimap()
	if S.layout.window.shown then S.ToggleWindow(true) end
end
