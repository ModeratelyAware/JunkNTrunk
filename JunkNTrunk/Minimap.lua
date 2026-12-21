-- Minimap button: left-click shows or hides the window, right-click turns JunkNTrunk on or off, drag moves it
-- around the minimap edge. Hand-rolled, laid out like LibDBIcon's buttons.
local addonName, S = ...

local ICON = "Interface\\Icons\\INV_Misc_Bag_08"
local DEFAULT_ANGLE = 200
local button

local function Place()
	local angle = math.rad(S.layout.minimap.angle or DEFAULT_ANGLE)
	local x, y = math.cos(angle), math.sin(angle)
	local radius = Minimap:GetWidth() / 2 + 5
	if GetMinimapShape and GetMinimapShape() == "SQUARE" then
		local diagonal = math.sqrt(2 * radius ^ 2) - 10
		x = math.max(-radius, math.min(x * diagonal, radius))
		y = math.max(-radius, math.min(y * diagonal, radius))
	else
		x, y = x * radius, y * radius
	end
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function FollowCursor()
	local mx, my = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	S.layout.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx)) % 360
	Place()
end

local function Tooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:AddDoubleLine(S.title, S.IsEnabled() and "|cff00ff00on|r" or "|cffff4040off|r")
	GameTooltip:AddLine("Left-click to toggle the window. Right-click to toggle autoloot filtering.", 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

local function Build()
	local b = CreateFrame("Button", "JunkNTrunkMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetSize(20, 20)
	icon:SetTexture(ICON)
	icon:SetPoint("TOPLEFT", 7, -6)
	local mask = b:CreateMaskTexture()
	mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(icon)
	icon:AddMaskTexture(mask)
	b.icon = icon
	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetSize(53, 53)
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetPoint("TOPLEFT")

	b:SetScript("OnClick", function(self, mouse)
		if mouse == "RightButton" then
			S.SetEnabled(not S.IsEnabled())
			S.Print(S.IsEnabled() and "on." or S.FilterOffText())
		else
			S.ToggleWindow()
		end
		if GameTooltip:GetOwner() == self then Tooltip(self) end
	end)
	b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", FollowCursor); GameTooltip:Hide() end)
	b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	b:SetScript("OnEnter", Tooltip)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

function S.RefreshMinimap()
	if button then button.icon:SetDesaturated(not S.IsEnabled()) end
end

function S.ApplyMinimap()
	if not Minimap then return end
	local show = not S.layout.minimap.hide
	if show and not button then button = Build() end
	if not button then return end
	button:SetShown(show)
	if show then Place() end
	S.RefreshMinimap()
end

function S.ToggleMinimap()
	S.layout.minimap.hide = not S.layout.minimap.hide
	S.ApplyMinimap()
end
