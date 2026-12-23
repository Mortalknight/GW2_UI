---@class GW2
local GW = select(2, ...)

local WINDOW_ICON = "Interface/AddOns/GW2_UI/textures/character/addon-window-icon.png"
local DUPLICATE_ICON = "Interface/AddOns/GW2_UI/textures/uistuff/maximize_button.png"

local function StyleText(text, color, size)
    text:GwSetFontTemplate(UNIT_NAME_FONT, size or GW.Enum.TextSizeType.Small)
    text:SetTextColor(color:GetRGB())
end

local function ShowSecretTooltip(self)
    local secret = self:GetParent():GetAttributeData().gwSecret
    if secret then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(secret)
        GameTooltip:Show()
    end
end

local function SkinLine(line)
    local colors = GW.Colors.SkinColors
    line.gwShade = line:CreateTexture(nil, "BACKGROUND")
    line.gwShade:SetPoint("TOPLEFT")
    line.gwShade:SetPoint("BOTTOMLEFT")
    line.gwShade:SetWidth(456)
    line.gwShade:SetColorTexture((line.Text and colors.ListHeader or colors.ListStripe):GetRGBA())

    if line.Text then
        line:SetHeight(22)
        line.Text:ClearAllPoints()
        line.Text:SetPoint("LEFT", 8, 0)
        StyleText(line.Text, GW.Colors.TextColors.LightHeader, GW.Enum.TextSizeType.Normal)
    elseif line.Point then
        for _, key in ipairs({"Point", "RelativePoint", "XOffset", "YOffset"}) do
            StyleText(line[key], colors.SubText)
        end
        StyleText(line.RelativeTo, GW.Colors.FallbackWhite)
    else
        StyleText(line.Key.Text, colors.SubText)
        local link = line.ValueButton
        StyleText(link and link.Text or line.Value, link and GW.Colors.AccentLight or GW.Colors.FallbackWhite)
        local highlight = (link or line.Value).Highlight
        if highlight then
            highlight:SetColorTexture(colors.HighlightWhite:GetRGBA())
            highlight:GetParent():HookScript("OnEnter", ShowSecretTooltip)
            highlight:GetParent():HookScript("OnLeave", GameTooltip_Hide)
        end
    end
end

local function SkinLines(frame)
    for i, line in ipairs(frame.lines) do
        if not line.gwShade then
            SkinLine(line)
        end
        line.gwShade:SetShown(line.Text ~= nil or i % 2 == 0)
    end
end

local function SkinTableInspector(frame)
    if frame.gwSkinned then return end
    frame.gwSkinned = true

    local titleButton, scrollFrame = frame.TitleButton, frame.LinesScrollFrame
    frame:GwStripTextures()
    GW.SkinSmallWindow(frame, titleButton.Text, WINDOW_ICON, frame.CloseButton)
    titleButton.Text:SetSize(0, 0)
    titleButton:ClearAllPoints()
    titleButton:SetPoint("TOPLEFT", frame.gwHeader)
    titleButton:SetPoint("BOTTOMRIGHT", frame.gwHeader, -35, 0)

    GW.HandleNextPrevButton(frame.OpenParentButton, "up")
    GW.HandleNextPrevButton(frame.NavigateBackwardButton, "left")
    GW.HandleNextPrevButton(frame.NavigateForwardButton, "right")
    frame.DuplicateButton:SetSize(18, 18)
    frame.DuplicateButton:SetNormalTexture(DUPLICATE_ICON)
    frame.DuplicateButton:SetPushedTexture(DUPLICATE_ICON)
    frame.DuplicateButton:SetHighlightTexture(DUPLICATE_ICON)
    frame.OpenParentButton:ClearAllPoints()
    frame.OpenParentButton:SetPoint("LEFT", frame, "TOPLEFT", 12, -50)
    frame.NavigateBackwardButton:SetPoint("LEFT", frame.OpenParentButton, "RIGHT", 4, 0)
    frame.NavigateForwardButton:SetPoint("LEFT", frame.NavigateBackwardButton, "RIGHT", 4, 0)
    frame.DuplicateButton:SetPoint("LEFT", frame.NavigateForwardButton, "RIGHT", 6, 0)

    GW.SkinEditBox(frame.FilterBox, {search = true})
    frame.FilterBox:SetHeight(22)
    frame.FilterBox:ClearAllPoints()
    frame.FilterBox:SetPoint("LEFT", frame.DuplicateButton, "RIGHT", 12, 0)
    frame.FilterBox:SetPoint("RIGHT", frame, "TOPRIGHT", -12, -50)

    for _, button in ipairs({frame.VisibilityButton, frame.HighlightButton, frame.DynamicUpdateButton}) do
        button:GwSkinCheckButton(false, 16, true)
        StyleText(button.Label, GW.Colors.TextColors.LightHeader)
    end
    frame.VisibilityButton:SetPoint("LEFT", frame, "TOPLEFT", 4, -76)

    frame.ScrollFrameArt:Hide()
    scrollFrame:ClearAllPoints()
    scrollFrame:SetPoint("TOPLEFT", 12, -94)
    scrollFrame:SetPoint("BOTTOMRIGHT", -30, 12)
    GW.AddDetailsBackground(scrollFrame)
    GW.SkinSlimScrollBar(scrollFrame.ScrollBar)

    hooksecurefunc(frame, "UpdateLines", SkinLines)
    SkinLines(frame)
end

-- a secret text in the list makes the scroll range secret, blizzards scroll bar cannot handle that
local function HideSecret(value)
    return GW.IsSecretValue(value) and "<secret>" or value
end

local function HideSecretValues(provider)
    local SortAttributes = provider.SortAttributes
    function provider:SortAttributes()
        for _, attribute in ipairs(self.attributes) do
            if GW.IsSecretValue(attribute.displayValue) then
                attribute.gwSecret = attribute.displayValue
                attribute.displayValue = "<secret>"
            end
        end
        SortAttributes(self)
    end
end

local function SkipSecretAnchors(provider)
    local RefreshData = provider.RefreshData
    function provider:RefreshData(focusedTable)
        if focusedTable.GetNumPoints and GW.IsSecretValue(focusedTable:GetNumPoints()) then
            self:HideAllLines()
            self:Clear()
        else
            RefreshData(self, focusedTable)
        end
    end
end

local function InitializeAnchorLine(self, point, relativeTo, relativePoint, xOffset, yOffset)
    if not GW.IsSecretValue(relativeTo) then
        relativeTo = relativeTo and relativeTo:GetDebugName() or "nil"
    end
    self.Point:SetText(HideSecret(point))
    self.RelativeTo:SetText(HideSecret(relativeTo))
    self.RelativePoint:SetText(HideSecret(relativePoint))
    self.XOffset:SetText(HideSecret(xOffset))
    self.YOffset:SetText(HideSecret(yOffset))
end

local function ApplyTableInspectorSkin()
    SkinTableInspector(TableAttributeDisplay)
    tinsert(UISpecialFrames, "TableAttributeDisplay")

    TableInspectAnchorLineMixin.Initialize = InitializeAnchorLine
    SkipSecretAnchors(TableInspectorAnchorDataProviderMixin)
    HideSecretValues(TableInspectorAttributeDataProviderMixin)
    for _, provider in ipairs(TableAttributeDisplay.dataProviders) do
        (provider.SortAttributes and HideSecretValues or SkipSecretAnchors)(provider)
    end

    -- the duplicated windows come from a pool
    hooksecurefunc(TableInspectorMixin, "InspectTable", SkinTableInspector)
end

local function LoadTableInspectorSkin()
    if not GW.settings.skins.misc.enabled then return end
    GW.RegisterLoadHook(ApplyTableInspectorSkin, "Blizzard_DebugTools", TableAttributeDisplay)
end
GW.LoadTableInspectorSkin = LoadTableInspectorSkin
