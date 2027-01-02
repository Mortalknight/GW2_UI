---@class GW2
local GW = select(2, ...)

-- the two corner handles look alike: one scales the whole window with the right button, the other drags the size
function GW.ShowScaleHandleTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT", 10, 30)
    GameTooltip:ClearLines()
    GameTooltip_SetTitle(GameTooltip, GW.L["Scale with Right-Click"])
    GameTooltip:AddLine(GW.L["Shift + Right-click resets the scale."], 1, 1, 1)
    GameTooltip:Show()
end

-- right click on the corner scales a window, its top left corner stays in place; settings keeps scale and pos.
-- the position goes to the settings before SetPoint, movable helpers put the window back there on every SetPoint
function GW.AddScaleHandle(frame, settings)
    local function SetPosition(x, y)
        local pos = settings.pos
        pos.point, pos.relativePoint, pos.xOfs, pos.yOfs = "TOPLEFT", "TOPLEFT", x, y
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
    end

    local sizer = CreateFrame("Frame", nil, frame)
    sizer:EnableMouse(true)
    sizer:SetSize(32, 32)
    sizer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 2, -2)
    sizer:SetFrameStrata(frame:GetFrameStrata())
    sizer:SetFrameLevel(frame:GetFrameLevel() + 15)
    sizer.texture = sizer:CreateTexture(nil, "OVERLAY")
    sizer.texture:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/resize.png")
    sizer.texture:SetAllPoints()
    sizer.texture:SetDesaturated(true)
    sizer:SetScript("OnEnter", function(self)
        self.texture:SetDesaturated(false)
        GW.ShowScaleHandleTooltip(self)
    end)
    sizer:SetScript("OnLeave", function(self)
        self.texture:SetDesaturated(true)
        GameTooltip_Hide()
    end)
    sizer:SetScript("OnMouseDown", function(self, button)
        if button ~= "RightButton" then return end
        -- the mouse up stores scale and position
        if IsShiftKeyDown() then
            frame:SetScale(1)
            return
        end
        local left, top, normalScale = frame:GetLeft(), frame:GetTop(), frame:GetScale()
        local x, y = left, top - (UIParent:GetHeight() / normalScale)
        local effectiveScale = frame:GetEffectiveScale()
        local moveDistance = GW.GetScaledCursorDistance(left, top, effectiveScale)
        self:SetScript("OnUpdate", function()
            local scale = GW.GetScaledCursorDistance(left, top, effectiveScale) / moveDistance * normalScale
            frame:SetScale(math.min(3, math.max(0.2, scale)))
            local factor = normalScale / frame:GetScale()
            SetPosition(x * factor, y * factor)
        end)
    end)
    sizer:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        settings.scale = frame:GetScale()
        SetPosition(frame:GetLeft(), frame:GetTop() - UIParent:GetHeight() / frame:GetScale())
    end)
    frame.sizer = sizer
end

function GW.ShowResizeHandleTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT", 10, 30)
    GameTooltip:ClearLines()
    GameTooltip_SetTitle(GameTooltip, GW.L["Drag to Resize"])
    GameTooltip:Show()
end

-- a coin amount in the font and color of our bag money; coin is "Gold", "Silver" or "Copper"
function GW.StyleMoneyText(text, coin, sizeType)
    text:GwSetFontTemplate(UNIT_NAME_FONT, sizeType or GW.Enum.TextSizeType.Normal)
    text:SetTextColor(GW.Colors.MoneyColors[coin]:GetRGB())
end

local function MutateInaccessableObject(frame, objType, func)
    local r = {frame:GetRegions()}

    if frame == nil or objType == nil or func == nil then
        return
    end

    for _, c in pairs(r) do
        if c:GetObjectType() == objType then
            func(c)
        end
    end
end
GW.MutateInaccessableObject = MutateInaccessableObject

-- the breadcrumb bars of the encounter journal and the world map, where their skin is on
local NAV_BAR_SKINS = {EncounterJournal = "encounterJournal", WorldMapFrame = "worldmap"}

-- blizzard lets the crumbs overlap, ours sit a pixel apart; SetPoint is followed by a hook,
-- moving them in blizzards place would taint
local placing = false
local function PlaceCrumb(button, point, anchor, relativePoint, _, y)
    if placing then return end
    placing = true
    button:SetPoint(point, anchor, relativePoint, -1, y)
    placing = false
end

local function PlaceNavBar(bar, _, anchor)
    if placing then return end
    placing = true
    bar:SetPoint("TOPLEFT", anchor, "TOPLEFT", 1, -47)
    placing = false
end

local function SkinCrumb(button, index)
    if button.gwSkinned then return end
    button.gwSkinned = true

    button:GwStripTextures()
    local text = button:GetFontString()
    text:SetTextColor(GW.Colors.FallbackWhite:GetRGBA())
    text:SetShadowOffset(0, 0)

    button.tex = button:CreateTexture(nil, "BACKGROUND")
    button.tex:SetAllPoints(button)
    button.tex:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/buttonlightinner.png")
    button.borderFrame = CreateFrame("Frame", nil, button, "GwLightButtonBorder")

    local menuArrow = button.MenuArrowButton
    if menuArrow then
        menuArrow:GwStripTextures()
        if menuArrow.Art then
            menuArrow.Art:SetTexture("Interface/AddOns/GW2_UI/Textures/uistuff/arrowdown_down.png")
            menuArrow.Art:SetTexCoord(0, 1, 0, 1)
            menuArrow.Art:SetSize(16, 16)
        end
    end

    -- the first crumb is the home button, it keeps its place
    if index > 1 then
        PlaceCrumb(button, button:GetPoint())
        hooksecurefunc(button, "SetPoint", PlaceCrumb)
    end
end

-- also called by NavBar_AddButton; skins every crumb not done yet, keepPosition moves the bar itself
local function HandleNavBarButtons(bar, _, keepPosition)
    local setting = NAV_BAR_SKINS[bar:GetParent():GetName()]
    if setting and not GW.settings.skins[setting].enabled then return end

    for index, button in ipairs(bar.navList) do
        SkinCrumb(button, index)
    end
    if keepPosition then
        PlaceNavBar(bar, bar:GetPoint())
        hooksecurefunc(bar, "SetPoint", PlaceNavBar)
    end
end
GW.HandleNavBarButtons = HandleNavBarButtons
hooksecurefunc("NavBar_AddButton", HandleNavBarButtons)

-- the art of PortraitFrameTemplate frames and the border pieces of their inset
local PORTRAIT_ART = {"Portrait", "portrait", "PortraitOverlay", "ArtOverlayFrame"}
local INSET_ART = {
    "InsetBorderTop", "InsetBorderTopLeft", "InsetBorderTopRight", "InsetBorderBottom", "InsetBorderBottomLeft",
    "InsetBorderBottomRight", "InsetBorderLeft", "InsetBorderRight", "Bg",
}

local function HandlePortraitFrame(frame, createBackdrop)
    local name = frame:GetName()
    frame:GwStripTextures()

    for _, key in ipairs(PORTRAIT_ART) do
        local art = frame[key] or name and _G[name .. key]
        if art then
            art:SetAlpha(0)
        end
    end
    local inset = frame.Inset or name and _G[name .. "Inset"]
    if inset then
        for _, key in ipairs(INSET_ART) do
            if inset[key] then
                inset[key]:Hide()
            end
        end
    end

    if frame.CloseButton then
        frame.CloseButton:GwSkinButton(true)
        frame.CloseButton:SetSize(20, 20)
    end
    if createBackdrop and not frame.backdrop then
        frame:GwCreateBackdrop({
            edgeFile = "",
            bgFile = "Interface/AddOns/GW2_UI/textures/party/manage-group-bg.png",
            edgeSize = 1
        }, true, 50, 50, nil, 25)
    end
end
GW.HandlePortraitFrame = HandlePortraitFrame

-- PortraitFrameTemplate/ButtonFrameTemplate frames draw their border either as a NineSlice
-- child frame or as a set of named regions. GwStripTextures can not get rid of them reliably:
-- the NineSlice pieces are (re)created by NineSliceUtil.ApplyLayout after we skinned the frame
-- and atlas based art survives a SetTexture() call. Hide the art itself instead.
local portraitFrameArt = {
    "NineSlice",
    "Bg",
    "TitleBg",
    "TopTileStreaks",
    "PortraitContainer",
    "portrait",
    "PortraitFrame",
    "PortraitOverlay",
    "TopLeftCorner",
    "TopRightCorner",
    "TopBorder",
    "BotLeftCorner",
    "BotRightCorner",
    "BottomBorder",
    "LeftBorder",
    "RightBorder",
    "BtnCornerLeft",
    "BtnCornerRight",
    "ButtonBottomBorder",
}

local function HandlePortraitFrameArt(frame)
    if not frame then return end

    local name = frame.GetName and frame:GetName()
    for _, key in ipairs(portraitFrameArt) do
        local art = frame[key] or (name and _G[name .. key])
        if art and art.Hide then
            art:Hide()
        end
    end
end
GW.HandlePortraitFrameArt = HandlePortraitFrameArt

local function SkinArrowDropdown(dropdown)
    if not dropdown or dropdown.gwSkinned then return end
    dropdown:GwSkinButton(false, false, false, true, true, true)
    dropdown:SetSize(20, 20)
    if dropdown.Icon then dropdown.Icon:SetAlpha(0) end
    if dropdown.Arrow then dropdown.Arrow:SetAlpha(0) end
    if dropdown.GetHighlightTexture and dropdown:GetHighlightTexture() then
        dropdown:GetHighlightTexture():SetAlpha(0)
    end
    local arrow = dropdown:CreateTexture(nil, "OVERLAY")
    arrow:SetPoint("CENTER")
    arrow:SetSize(16, 16)
    arrow:SetTexture("Interface/AddOns/GW2_UI/Textures/uistuff/arrowdown_down.png")
    dropdown.gwArrow = arrow
end
GW.SkinArrowDropdown = SkinArrowDropdown

function GW.CreateTimerBar(parent, color)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
    bar:SetStatusBarColor(color:GetRGB())

    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(GW.Colors.SkinColors.TimerTrack:GetRGBA())
    return bar
end

local function HandleIcon(icon, backdrop, backdropTexture, isBorder)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local parent = icon:GetParent()
    if parent and parent.GetItemButtonIconTexture and parent:GetItemButtonIconTexture() == icon then
        GW.HandleItemButtonCrop(parent)
    end

    if backdrop and not icon.backdrop then
        icon:GwCreateBackdrop(backdropTexture, isBorder)
    end
end
GW.HandleIcon = HandleIcon

do
    -- atlas borders tell the quality by their name, the others by their vertex color
    local ATLAS_QUALITY = {
        ["auctionhouse-itemicon-border-gray"] = Enum.ItemQuality.Poor,
        ["auctionhouse-itemicon-border-white"] = Enum.ItemQuality.Common,
        ["auctionhouse-itemicon-border-green"] = Enum.ItemQuality.Uncommon,
        ["auctionhouse-itemicon-border-blue"] = Enum.ItemQuality.Rare,
        ["auctionhouse-itemicon-border-purple"] = Enum.ItemQuality.Epic,
        ["auctionhouse-itemicon-border-orange"] = Enum.ItemQuality.Legendary,
        ["auctionhouse-itemicon-border-artifact"] = Enum.ItemQuality.Artifact,
        ["auctionhouse-itemicon-border-account"] = Enum.ItemQuality.Heirloom,
        ["Professions-Slot-Frame"] = Enum.ItemQuality.Common,
        ["Professions-Slot-Frame-Green"] = Enum.ItemQuality.Uncommon,
        ["Professions-Slot-Frame-Blue"] = Enum.ItemQuality.Rare,
        ["Professions-Slot-Frame-Epic"] = Enum.ItemQuality.Epic,
        ["Professions-Slot-Frame-Legendary"] = Enum.ItemQuality.Legendary,
        ["loottab-set-itemborder-green"] = Enum.ItemQuality.Uncommon,
        ["loottab-set-itemborder-blue"] = Enum.ItemQuality.Rare,
        ["loottab-set-itemborder-purple"] = Enum.ItemQuality.Epic,
        ["loottab-set-itemborder-orange"] = Enum.ItemQuality.Legendary,
        ["loottab-set-itemborder-artifact"] = Enum.ItemQuality.Artifact,
    }

    -- the blizzard border stays hidden, our backdrop shows what it would; kept out of blizzards tables
    local backdrops = {}
    local emptyColors = {}
    local wantsShown = {}
    local hidingBorder -- our own Hide call, its hook must not count as blizzards

    local function UpdateBackdropColor(border)
        local backdrop = backdrops[border]
        local quality = ATLAS_QUALITY[border:GetAtlas()]
        if not wantsShown[border] then
            local color = emptyColors[border]
            backdrop:SetBackdropBorderColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
        elseif quality then
            local color = GW.GetBagItemQualityColor(quality)
            backdrop:SetBackdropBorderColor(color.r, color.g, color.b, 1)
        else
            backdrop:SetBackdropBorderColor(border:GetVertexColor())
        end
    end

    local function SetWantsShown(border, shown)
        wantsShown[border] = shown or nil
        if shown then
            hidingBorder = border
            border:Hide()
            hidingBorder = nil
        end
        UpdateBackdropColor(border)
    end

    local function OnShow(border)
        SetWantsShown(border, true)
    end

    local function OnHide(border)
        if hidingBorder ~= border then
            SetWantsShown(border, false)
        end
    end

    -- backdrop: the parents backdrop by default; emptyColor for a slot without quality, white by default
    local function HandleIconBorder(border, backdrop, emptyColor)
        if not backdrop then
            local parent = border:GetParent()
            backdrop = parent.backdrop or parent
        end
        local hooked = backdrops[border] ~= nil
        backdrops[border] = backdrop
        emptyColors[border] = emptyColor
        if not hooked then
            hooksecurefunc(border, "Show", OnShow)
            hooksecurefunc(border, "Hide", OnHide)
            hooksecurefunc(border, "SetShown", SetWantsShown)
            hooksecurefunc(border, "SetAtlas", UpdateBackdropColor)
            hooksecurefunc(border, "SetVertexColor", UpdateBackdropColor)
        end
        SetWantsShown(border, border:IsShown())
    end
    GW.HandleIconBorder = HandleIconBorder
end

-- offsets in whole screen pixels (GW.mult each): cut towards zero, but never below one pixel
local function Scale(x)
    local m = GW.mult
    if m == 1 or x == 0 then
        return x
    end
    local pixels = math.max(1, math.floor(math.abs(x) / m + 1e-6))
    return (x < 0 and -pixels or pixels) * m
end
GW.Scale = Scale

local function SkinScrollArrow(button, direction)
    GW.HandleNextPrevButton(button, direction)
    for _, key in ipairs({"Texture", "Overlay"}) do
        if button[key] then
            button[key]:SetAlpha(0)
        end
    end
end

local function HandleScrollControls(self, specifiedScrollBar)
    local scrollBar = specifiedScrollBar and self[specifiedScrollBar] or self.ScrollBar
    if not scrollBar then return end
    scrollBar:SetWidth(20)

    scrollBar.Track:ClearAllPoints()
    scrollBar.Track:SetPoint("TOP", scrollBar, "TOP", 0, -12)
    scrollBar.Track:SetPoint("BOTTOM", scrollBar, "BOTTOM", 0, 12)
    scrollBar.Track:SetWidth(12)

    local bg = scrollBar.Track:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:ClearAllPoints()
    bg:SetPoint("TOP", 0, 0)
    bg:SetPoint("BOTTOM", 0, 0)
    bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/scrollbg.png")

    scrollBar.Back:ClearAllPoints()
    scrollBar.Back:SetPoint("BOTTOM", scrollBar, "TOP", 0, -13)
    scrollBar.Back:SetSize(12,12)
    bg = scrollBar.Back:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:ClearAllPoints();
    bg:SetPoint("TOPLEFT",0,0)
    bg:SetPoint("BOTTOMRIGHT",0,0)
    bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/scrollbutton.png")

    scrollBar.Forward:ClearAllPoints()
    scrollBar.Forward:SetPoint("TOP", scrollBar, "BOTTOM", 0, 13)
    scrollBar.Forward:SetSize(12,12)
    bg = scrollBar.Forward:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:ClearAllPoints();
    bg:SetPoint("TOPLEFT",0,0)
    bg:SetPoint("BOTTOMRIGHT",0,0)
    bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/scrollbutton.png")
    bg:SetTexCoord(0,1,1,0)
end
GW.HandleScrollControls = HandleScrollControls

-- blizzards trim scroll bars: our arrows, no track art, one stretched thumb texture
local function HandleTrimScrollBar(bar)
    if bar.gwSkinned then return end
    bar.gwSkinned = true

    bar:GwStripTextures()
    SkinScrollArrow(bar.Back, "up")
    SkinScrollArrow(bar.Forward, "down")
    if bar.Background then
        bar.Background:Hide()
    end
    if bar.Track then
        bar.Track:DisableDrawLayer("ARTWORK")
    end

    local thumb = bar:GetThumb()
    if thumb then
        for _, piece in ipairs({"Begin", "Middle", "End"}) do
            thumb[piece]:Hide()
        end
        thumb:DisableDrawLayer("BACKGROUND")
        -- blizzards scroll code reads the thumb size, set by us it would taint it; only our texture gets the width
        thumb.gwTex = thumb:CreateTexture(nil, "ARTWORK")
        thumb.gwTex:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/scrollbarmiddle.png")
        local left = bar.thumbAnchor ~= "TOP"
        thumb.gwTex:SetPoint(left and "TOPLEFT" or "TOP")
        thumb.gwTex:SetPoint(left and "BOTTOMLEFT" or "BOTTOM")
        thumb.gwTex:SetWidth(12)
    end
end
GW.HandleTrimScrollBar = HandleTrimScrollBar

-- blizzards SetHideIfUnscrollable writes a field its scroll bar reads on every update; written by us it taints
-- each scroll, the scroll box builds its entries from there (guild roster: kick and promote get blocked)
local function HideScrollBarWhenUnscrollable(scrollBar)
    hooksecurefunc(scrollBar, "Update", function(self)
        self:SetShown(self:HasScrollableExtent())
    end)
    scrollBar:SetShown(scrollBar:HasScrollableExtent())
end
GW.HideScrollBarWhenUnscrollable = HideScrollBarWhenUnscrollable

function GW.SkinSlimScrollBar(scrollBar)
    HandleTrimScrollBar(scrollBar)
    HideScrollBarWhenUnscrollable(scrollBar)
    scrollBar:SetWidth(6)
    local thumb = scrollBar:GetThumb()
    thumb.gwTex:SetWidth(4)
    thumb.gwTex:SetVertexColor(1, 1, 1, 0.45)
end

-- the classic clients still give their text boxes the old panel slider, it makes way for mainlines minimal bar
-- the classic panel scroll frames only hide their bar when the scroll range changes; a short text right on the first
-- show changed nothing and kept the bar, so the range is checked again once the shown text is laid out
function GW.HideScrollBarWhenUnneeded(scrollFrame)
    scrollFrame.scrollBarHideable = 1
    scrollFrame:HookScript("OnShow", function(self)
        C_Timer.After(0, function()
            self:UpdateScrollChildRect()
            ScrollFrame_OnScrollRangeChanged(self)
        end)
    end)
end

function GW.SkinSlimScrollFrame(scrollFrame, parent)
    local scrollBar = scrollFrame.ScrollBar
    if scrollBar:IsObjectType("Slider") then
        scrollBar:Hide()
        scrollBar = CreateFrame("EventFrame", nil, parent or scrollFrame:GetParent(), "MinimalScrollBar")
        scrollBar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", 6, -4)
        scrollBar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", 6, 5)
        ScrollUtil.InitScrollFrameWithScrollBar(scrollFrame, scrollBar)
    end
    GW.SkinSlimScrollBar(scrollBar)
    return scrollBar
end

-- low text boxes have no room for the arrows, the thumb gets the whole height
function GW.HideScrollBarArrows(scrollBar)
    scrollBar.Back:Hide()
    scrollBar.Forward:Hide()
    scrollBar.Track:ClearAllPoints()
    scrollBar.Track:SetPoint("TOP")
    scrollBar.Track:SetPoint("BOTTOM")
end

local ITEM_ICON_KEYS = {"icon", "Icon", "IconTexture", "iconTexture"}

local function FindItemIcon(button)
    for _, key in ipairs(ITEM_ICON_KEYS) do
        if button[key] then
            return button[key]
        end
    end
    local name = button:GetName()
    return name and (_G[name .. "IconTexture"] or _G[name .. "Icon"])
end

-- our backdrop and hover; the icon cropped inside the button, or the backdrop laid around the icon
local function HandleItemButton(button, setInside)
    if button.gwSkinned then return end
    button.gwSkinned = true

    local icon = FindItemIcon(button)
    -- stripping empties the icon as well, its texture comes back afterwards
    local texture = icon and icon:GetTexture()
    button:GwStripTextures()
    button:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithSmallBorder, true)
    button:GwStyleButton()
    if not icon then return end

    icon:SetTexture(texture)
    icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    GW.HandleItemButtonCrop(button)
    if setInside then
        icon:GwSetInside(button)
    else
        button.backdrop:GwSetOutside(icon, 1, 1)
    end
end
GW.HandleItemButton = HandleItemButton

-- blizzard builds many windows from frame pools; func runs once for every frame a pool hands out
do
    local skinnedPoolFrames = {}
    function GW.SkinPoolFrames(pool, func)
        if not pool then return end
        for frame in pool:EnumerateActive() do
            if not skinnedPoolFrames[frame] then
                skinnedPoolFrames[frame] = true
                func(frame)
            end
        end
    end
end

-- the stepper arrows of AlphaHighlightButtonMixin buttons (barber, trading post); on press the mixin
-- sets a highlight atlas our arrow textures do not have, so the press scripts go
function GW.SkinStepperArrow(button, size)
    GW.HandleNextPrevButton(button)
    if size then
        button:SetSize(size, size)
    end
    for _, script in ipairs({"OnMouseDown", "OnMouseUp"}) do
        button:SetScript(script, nil)
    end
end

-- the rows of a scroll box, the ones there now and every one it creates later; func runs once per row
do
    local skinnedRows = {}
    function GW.SkinScrollBoxFrames(scrollBox, func)
        local function SkinRow(row)
            if not skinnedRows[row] then
                skinnedRows[row] = true
                func(row)
            end
        end
        scrollBox:ForEachFrame(SkinRow)
        -- an own owner per call, the callback registry keeps one callback per owner
        ScrollUtil.AddAcquiredFrameCallback(scrollBox, function(_, row) SkinRow(row) end, {})
    end
end

-- icons inside a text (currencies, costs) at blizzards size become small and cropped; the hook keeps
-- them small when the text changes
do
    local SMALL_ICON = "|T%1:14:14:0:0:64:64:5:59:5:59|t"
    local rewriting = false

    local function ShrinkTextIcons(fontString)
        local text = fontString:GetText()
        if rewriting or GW.IsSecretValue(text) or not text then return end
        local shrunk = gsub(text, "|T([^:|]+)[^|]*|t", SMALL_ICON)
        if shrunk ~= text then
            rewriting = true
            fontString:SetText(shrunk)
            rewriting = false
        end
    end

    function GW.KeepTextIconsSmall(fontString)
        ShrinkTextIcons(fontString)
        hooksecurefunc(fontString, "SetText", ShrinkTextIcons)
    end
end

do
    -- one icon of the selector grid
    local function SkinIconChoice(button)
        local icon = button.Icon
        local texture = icon and icon:GetTexture()
        button:GwStripTextures()
        button:GwStyleButton(nil, true)
        -- a light grey frame, the icon sits a pixel inside it
        button:GwCreateBackdrop(GW.BackdropTemplates.ColorableBorderOnly)
        button.backdrop:SetBackdropBorderColor(0.5, 0.5, 0.5, 0.6)
        if icon then
            icon:SetTexture(texture)
            icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
            icon:GwSetInside(button)
        end
    end
    GW.SkinIconChoice = SkinIconChoice

    -- the icon picker of macros, equipment sets, bank tabs and our profiles
    local function HandleIconSelectionFrame(frame)
        if frame.gwSkinned then return end
        frame.gwSkinned = true

        local borderBox = frame.BorderBox
        frame:GwStripTextures()
        frame:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithSmallBorder, true)
        frame:SetHeight(frame:GetHeight() + 10)
        frame:EnableMouse(true)
        borderBox:GwStripTextures()

        if borderBox.IconTypeDropdown then
            borderBox.IconTypeDropdown:GwHandleDropDownBox()
        end
        local selected = borderBox.SelectedIconArea and borderBox.SelectedIconArea.SelectedIconButton
        if selected then
            selected:DisableDrawLayer("BACKGROUND")
            HandleItemButton(selected, true)
        end
        local editBox = borderBox.IconSelectorEditBox
        if editBox then
            editBox:GwStripTextures()
            GW.SkinEditBox(editBox)
        end

        -- cancel in the corner, okay beside it
        local cancel = frame.CancelButton or borderBox.CancelButton
        local okay = frame.OkayButton or borderBox.OkayButton
        cancel:ClearAllPoints()
        cancel:SetPoint("BOTTOMRIGHT", frame, -4, 4)
        cancel:GwSkinButton(false, true)
        okay:ClearAllPoints()
        okay:SetPoint("RIGHT", cancel, "LEFT", -10, 0)
        okay:GwSkinButton(false, true)

        GW.HandleTrimScrollBar(frame.IconSelector.ScrollBar)
        GW.HandleScrollControls(frame.IconSelector)
        GW.SkinScrollBoxFrames(frame.IconSelector.ScrollBox, SkinIconChoice)
    end
    GW.HandleIconSelectionFrame = HandleIconSelectionFrame
end

-- old style tabs only learn their state through the global PanelTemplates functions; one hook each,
-- the skinned tabs register their handler instead of hooking again for every tab
local tabHandlers = {Select = {}, Deselect = {}, Resize = {}, Disable = {}}
local tabHooks = {
    Select = "PanelTemplates_SelectTab",
    Deselect = "PanelTemplates_DeselectTab",
    Resize = "PanelTemplates_TabResize",
    Disable = "PanelTemplates_SetDisabledTabState",
}
for state, hook in pairs(tabHooks) do
    hooksecurefunc(hook, function(tab)
        local handler = tabHandlers[state][tab]
        if handler then
            handler(tab)
        end
    end)
end

local function OnTabState(tab, onSelect, onDeselect, onResize, onDisable)
    tabHandlers.Select[tab] = onSelect
    tabHandlers.Deselect[tab] = onDeselect
    tabHandlers.Resize[tab] = onResize
    tabHandlers.Disable[tab] = onDisable
end

local function HandleTabs(self, direction, textures, setDesaturated)
    if self and not self.gwSkinned then
        local oldTexture = {}
        if textures then
            for _, texture in pairs(textures) do
                if texture:GetAtlas() then
                    tinsert(oldTexture, {isAtlas = true, texture = texture, textureFile = texture:GetAtlas()})
                else
                    tinsert(oldTexture, {isAtlas = false, texture = texture, textureFile = texture:GetTexture()})
                end
            end
        end

        self:GwStripTextures()

        if textures and oldTexture and #oldTexture > 0 then
            for _, textureData in pairs(oldTexture) do
                if textureData.isAtlas then
                    textureData.texture:SetAtlas(textureData.textureFile)
                else
                    textureData.texture:SetTexture(textureData.textureFile)
                end
                if setDesaturated ~= nil then
                    textureData.texture:SetDesaturated(setDesaturated)
                end
                -- the side tabs mask their icon since 12.1.7, a stripped mask hides it completely
                if self.Mask then
                    textureData.texture:RemoveMaskTexture(self.Mask)
                end
            end
        end

        if self.GetFontString and self:GetFontString() ~= nil then
            self:GetFontString():SetTextColor(GW.Colors.FallbackWhite:GetRGBA())
            self:GetFontString():SetShadowOffset(0, 0)
        end

        self.tex = self:CreateTexture(nil, "BACKGROUND")
        self.tex:SetPoint("LEFT", self, "LEFT")
        self.tex:SetPoint("TOP", self, "TOP")
        self.tex:SetPoint("BOTTOM", self, "BOTTOM")
        self.tex:SetPoint("RIGHT", self, "RIGHT")
        self.tex:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/buttonlightinner.png")
        self.tex:SetAlpha(1)

        self.borderFrame = CreateFrame("Frame", nil, self, "GwLightButtonBorder")

        self.background = self:CreateTexture(nil, "BACKGROUND", nil, -7)
        self.background:SetPoint("LEFT", self, "LEFT")
        self.background:SetPoint("TOP", self, "TOP")
        self.background:SetPoint("BOTTOM", self, "BOTTOM")
        self.background:SetPoint("RIGHT", self, "RIGHT")
        self.background:SetTexture("Interface/AddOns/GW2_UI/textures/character/worldmap-header.png")
        if direction == "top" then
            self.borderFrame.bottom:Hide()
        elseif direction == "left" then
            self.background:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/tab-tex-right-left.png")
            self.background:SetTexCoord(1, 0, 0, 1)
            self.borderFrame.right:Hide()
            self.borderFrame.bottom:Show()
        elseif direction == "right" then
            self.background:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/tab-tex-right-left.png")
            self.background:SetTexCoord(0, 1, 0, 1)
            self.borderFrame.left:Hide()
            self.borderFrame.bottom:Show()
        else
            self.background:SetTexCoord(0, 1, 1, 0)
            self.borderFrame.top:Hide()
            self.borderFrame.bottom:Show()
        end

        if self.Text then
            self.Text:SetPoint("CENTER", self, "CENTER", 0, 0)
        end
        if self.GetFontString and self:GetFontString() then
            self:GetFontString():ClearAllPoints()
            self:GetFontString():SetPoint("CENTER")
        end

        if self.SetTabSelected then
            hooksecurefunc(self, "SetTabSelected", function(tab)
                if tab.isSelected then
                    tab.background:SetBlendMode("MOD")
                else
                    tab.background:SetBlendMode("BLEND")
                end
                tab.Text:SetPoint("CENTER", self, "CENTER", 0, 0)
            end)
            if self.isSelected then
                self.background:SetBlendMode("MOD")
            else
                self.background:SetBlendMode("BLEND")
            end
        elseif self.SetChecked then
            hooksecurefunc(self, "SetChecked", function(tab, checked)
                if checked then
                    self.tex:SetAlpha(0)
                else
                    self.tex:SetAlpha(1)
                end
                if self.Text then
                    self.Text:SetPoint("CENTER", self, "CENTER", 0, 0)
                end
            end)
            if self.SelectedTexture:IsShown() then
                self.tex:SetAlpha(0)
            else
                self.tex:SetAlpha(1)
            end
        else
            local function SetTabBlend(tab, mode, alpha)
                tab.background:SetBlendMode(mode)
                tab:SetAlpha(alpha or 1)
                if tab.Text then
                    tab.Text:SetPoint("CENTER", tab, "CENTER", 0, 0)
                end
            end
            OnTabState(self, function(tab) SetTabBlend(tab, "MOD") end, function(tab) SetTabBlend(tab, "BLEND") end, nil,
                function(tab) SetTabBlend(tab, "BLEND", 0.5) end)
            if self.isDisabled then
                SetTabBlend(self, "BLEND", 0.5)
            elseif self.LeftActive and self.LeftActive:IsShown() then -- selected
                self.background:SetBlendMode("MOD")
            else
                self.background:SetBlendMode("BLEND")
            end
        end

        self.gwSkinned = true
    end
end
GW.HandleTabs = HandleTabs

-- the rotate buttons of the classic model frames: the arrow cut out of blizzards round button art
local ROTATE_ARROW_COORDS = {0.3, 0.69, 0.29, 0.65}

local function HandleRotateButton(button)
    if button.gwSkinned then return end
    button.gwSkinned = true

    button:GwSkinButton(false, true)
    button:SetSize(button:GetWidth() - 14, button:GetHeight() - 14)

    local normal = button:GetNormalTexture()
    normal:GwSetInside()
    normal:SetTexCoord(unpack(ROTATE_ARROW_COORDS))
    button:GetPushedTexture():SetAllPoints(normal)
    button:GetPushedTexture():SetTexCoord(unpack(ROTATE_ARROW_COORDS))
    button:GetHighlightTexture():SetAllPoints(normal)
    button:GetHighlightTexture():SetColorTexture(1, 1, 1, 0.3)
end
GW.HandleRotateButton = HandleRotateButton

-- the rotate buttons of the classic model frames: blizzards refresh arrow, turned for the
-- direction the button sits on, grey on a small GW box
local REFRESH_ARROW = [[Interface\Buttons\UI-RefreshButton]]
local REFRESH_ARROW_COORDS = {
    left = {normal = {0, 1, 1, 1, 0, 0, 1, 0}, pushed = {1, 1, 1, 0, 0, 1, 0, 0}},
    right = {normal = {0, 0, 1, 0, 0, 1, 1, 1}, pushed = {0, 1, 0, 0, 1, 1, 1, 0}},
}

function GW.HandleClassicRotateButton(button, side)
    HandleRotateButton(button)
    button:SetNormalTexture(REFRESH_ARROW)
    button:SetPushedTexture(REFRESH_ARROW)
    local coords = REFRESH_ARROW_COORDS[side]
    for key, texture in pairs({normal = button:GetNormalTexture(), pushed = button:GetPushedTexture()}) do
        texture:SetTexCoord(unpack(coords[key]))
        texture:SetDesaturated(true)
    end
    if not button.backdrop then
        button:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithSmallBorder, true)
    end
end

-- plain text tabs: the active one white and underlined, the others grey, lighter on hover
function GW.AddTextTabArt(tab)
    tab.gwLabel = tab:CreateFontString(nil, "OVERLAY")
    tab.gwLabel:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    tab.gwLabel:SetPoint("CENTER")

    tab.gwLine = tab:CreateTexture(nil, "ARTWORK")
    tab.gwLine:SetColorTexture(GW.Colors.TextColors.LightHeader:GetRGB())
    tab.gwLine:SetHeight(2)
    tab.gwLine:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 4, 0)
    tab.gwLine:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -4, 0)
end

-- the tab takes the width of its text
function GW.SetTextTab(tab, text, selected)
    tab.gwLabel:SetText(text)
    tab:SetWidth(tab.gwLabel:GetStringWidth() + 8)
    local shade = selected and 1 or (tab:IsMouseOver() and 0.8 or 0.6)
    tab.gwLabel:SetTextColor(shade, shade, shade)
    tab.gwLine:SetShown(selected)
end

function GW.CreateDetailsBackgroundTexture(parent, sublevel)
    local tex = parent:CreateTexture(nil, "BACKGROUND", nil, sublevel or 7)
    tex:SetTexture("Interface/AddOns/GW2_UI/textures/character/worldmap-questlog-background.png")
    tex:SetTexCoord(0, 0.70703125, 0, 0.580078125)
    return tex
end

function GW.AddDetailsBackground(frame, detailBackgroundsXOffset, detailBackgroundsYOffset)
    local detailBg = GW.CreateDetailsBackgroundTexture(frame)
    detailBg:SetPoint("TOPLEFT", frame, "TOPLEFT", detailBackgroundsXOffset or 0, detailBackgroundsYOffset or 0)
    detailBg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    frame.tex = detailBg
end

-- the cards of the credits and system info pages, the new settings menu gives its tile texture
function GW.AddSettingsCardBackground(card, texture)
    if not texture then
        GW.AddDetailsBackground(card)
        return
    end
    card.tex = card:CreateTexture(nil, "BACKGROUND")
    card.tex:SetAllPoints()
    card.tex:SetTexture(texture)
end

-- blizzards round help / info buttons become the help icon of our micro menu
function GW.SkinHelpIconButton(button, size)
    -- blanked, so blizzards ring pulse for new players stays invisible
    button:GwStripTextures()
    -- some templates inset their hit rect by 20 on every side, at our size nothing would be left
    button:SetHitRectInsets(0, 0, 0, 0)
    button:SetSize(size, size)
    local texture = "Interface/AddOns/GW2_UI/textures/icons/helpmicrobutton-up.png"
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(texture)
    icon:SetAllPoints(button)
    button.gwIcon = icon
    button:SetHighlightTexture(texture, "ADD")
    button:GetHighlightTexture():SetAllPoints(button)
end

-- the gold line of our popups on top, so a help box stands out from the window under it
local function AddHelpAccent(backdrop)
    local line = backdrop:CreateTexture(nil, "ARTWORK")
    line:SetTexture("Interface/AddOns/GW2_UI/textures/hud/levelreward-sep.png")
    line:SetHeight(2)
    line:SetPoint("TOPLEFT", 4, -4)
    line:SetPoint("TOPRIGHT", -4, -4)
end

-- the help tooltip is a glow box, blanked textures stay invisible when blizzard shows the arrows
local function SkinHelpPlateTooltip()
    local tooltip = HelpPlateTooltip
    if tooltip.gwSkinned then return end
    tooltip.gwSkinned = true
    tooltip:GwStripTextures()
    tooltip:GwCreateBackdrop(GW.BackdropTemplates.Default, true)
    AddHelpAccent(tooltip.backdrop)
    tooltip.Text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
    tooltip.Text:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
end

-- HelpTip frames are pooled and shared with the whole game: only tips on our buttons get our look,
-- and they get blizzards back when they hide
local skinnedHelpButtons = {}
local function StyleHelpTipFrame(frame)
    if not frame.gwHelpTipHooked then
        frame.gwHelpTipHooked = true
        frame:GwCreateBackdrop(GW.BackdropTemplates.Default, true)
        AddHelpAccent(frame.backdrop)
        frame.backdrop:Hide()
        if frame.OkayButton then
            frame.OkayButton:GwSkinButton(false, true)
        end
        frame:HookScript("OnHide", function(self)
            if not self.gwStyled then return end
            self.gwStyled = nil
            self.backdrop:Hide()
            for _, region in next, {self:GetRegions()} do
                if region:IsObjectType("Texture") then
                    region:SetShown(region.gwWasShown)
                    region:SetAlpha(1)
                end
            end
            self.Arrow:SetAlpha(1)
        end)
    end
    frame.gwStyled = true
    -- blizzard sets the level of the pooled frame on every show, the backdrop has to stay below its text
    frame.backdrop:SetFrameLevel(math.max(frame:GetFrameLevel() - 1, 0))
    frame.backdrop:Show()
    -- alpha alone left the gradient background visible, hiding the regions is reliable
    for _, region in next, {frame:GetRegions()} do
        if region:IsObjectType("Texture") then
            region.gwWasShown = region:IsShown()
            region:SetAlpha(0)
            region:Hide()
        end
    end
    frame.Arrow:SetAlpha(0)
end
GW.StyleHelpTipFrame = StyleHelpTipFrame

local function HookHelpTips()
    if HelpTip.gwHooked then return end
    HelpTip.gwHooked = true
    hooksecurefunc(HelpTip, "Show", function(self, parent)
        if not skinnedHelpButtons[parent] then return end
        for frame in self.framePool:EnumerateActive() do
            if frame:GetParent() == parent then
                StyleHelpTipFrame(frame)
            end
        end
    end)
end

-- a help button with our icon, its help plate and help tips in our look
function GW.SkinHelpButton(button, size)
    if button.gwSkinned then return end
    button.gwSkinned = true
    GW.SkinHelpIconButton(button, size)
    skinnedHelpButtons[button] = true
    SkinHelpPlateTooltip()
    HookHelpTips()
end

function GW.AddStatusBarFrame(bar)
    local background = bar:CreateTexture(nil, "BACKGROUND", nil, 0)
    background:SetAllPoints(bar)
    background:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbar.png")
    background:SetVertexColor(0, 0, 0, 0.6)
    local top = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    top:SetHeight(2)
    top:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 2)
    top:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 1, 2)
    top:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbarborderpixel.png")
    local bottom = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    bottom:SetHeight(2)
    bottom:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", -1, -2)
    bottom:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -2)
    bottom:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbarborderpixel.png")
    bottom:SetTexCoord(0, 1, 1, 0)
    local right = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    right:SetWidth(2)
    right:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 2, 0)
    right:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 2, 0)
    right:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbarborderpixelvertical.png")
    local left = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    left:SetWidth(2)
    left:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 0)
    left:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", -2, 0)
    left:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbarborderpixelvertical.png")
    left:SetTexCoord(1, 0, 0, 1)
end

function GW.WhitenFontStrings(frame)
    if not frame then return end
    for _, region in next, {frame:GetRegions()} do
        if region:IsObjectType("FontString") then
            region:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
        end
    end
end

local function CreateFrameHeaderWithBody(frame, titleText, icon, detailBackgrounds, detailBackgroundsXOffset, addLeftSidePanel, addFrameOpenAnimation)
    -- blizzard dialogs are often only a parentKey, those get unnamed header parts
    local frameName = frame:GetName()
    local header = CreateFrame("Frame", frameName and (frameName .. "Header"), frame, "GwFrameHeader")
    header.windowIcon:SetTexture(icon)
    header:SetClampedToScreen(true)
    header:SetMovable(true)
    frame.gwHeader = header

    local function UpdateFrameHeaderBodyLayout()
        header.BGLEFT:SetWidth(math.max(0, math.min(512, frame:GetWidth() - 20)))
    end

    frame:HookScript("OnSizeChanged", UpdateFrameHeaderBodyLayout)
    if frame.OnFrameSizeChanged then
        hooksecurefunc(frame, "OnFrameSizeChanged", UpdateFrameHeaderBodyLayout)
    end
    if titleText then
        if type(titleText) ~= "string" then
            titleText:ClearAllPoints()
            titleText:SetParent(header)
            titleText:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 64, 10)
            titleText:SetJustifyH("LEFT")
            titleText:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader, nil, 2)
            titleText:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
            header.headerText = titleText
        else
            header.headerText = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            header.headerText:ClearAllPoints()
            header.headerText:SetParent(header)
            header.headerText:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 64, 10)
            header.headerText:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader, nil, 2)
            header.headerText:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
            header.headerText:SetText(titleText)
        end
    end

    local tex = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    tex:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    tex:SetTexture("Interface/AddOns/GW2_UI/textures/character/worldmap-background.png")
    frame.tex = tex

    if detailBackgrounds then
        for _, v in pairs(detailBackgrounds) do
            GW.AddDetailsBackground(v, detailBackgroundsXOffset, 0)
        end
    end

    if addLeftSidePanel then
        frame.LeftSidePanel = CreateFrame("Frame", frameName and (frameName .. "LeftPanel"), frame, "GwWindowLeftPanel")
        local barWidth = frame.LeftSidePanel.background:GetWidth()
        frame.LeftSidePanel.background:SetPoint("TOPRIGHT", header, "BOTTOMLEFT")
        header.BGLEFT:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", -barWidth, 0)
        header.windowIcon:SetPoint("CENTER", header, "LEFT", 21, 0)
    end

    if addFrameOpenAnimation then
        local bgMask = UIParent:CreateMaskTexture()
        bgMask:SetPoint("TOPLEFT", frame, "TOPLEFT", -64, 64)
        bgMask:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", -64, 0)
        bgMask:SetTexture(
            "Interface/AddOns/GW2_UI/textures/masktest.png",
            "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE"
        )

        frame.tex:AddMaskTexture(bgMask)
        header.BGLEFT:AddMaskTexture(bgMask)
        header.BGRIGHT:AddMaskTexture(bgMask)
        if frame.LeftSidePanel then
            frame.LeftSidePanel.background:AddMaskTexture(bgMask)
        end
        frame.backgroundMask = bgMask

        -- anchored to the right edge the revealed mask follows size and scale changes of the frame
        local function RevealBackground()
            bgMask:SetPoint("BOTTOMRIGHT", frame.tex, "BOTTOMRIGHT", 200, 0)
        end
        RevealBackground()

        -- the alpha to fade to is read on the first step, after every OnShow script: some set their own (map opacity)
        local shownAlpha, fadingIn, readAlpha = 1, false, false
        frame:HookScript("OnShow",function()
        if not fadingIn then
            readAlpha = true
        end
        fadingIn = true
        GW.AddToAnimation((frame.GetDebugName and frame:GetDebugName() or tostring(frame)) .. "_PANEL_ONSHOW", 0, 1, GetTime(), GW.WINDOW_FADE_DURATION,
            function(p)
                if readAlpha then
                    readAlpha = false
                    if frame:GetAlpha() > 0 then
                        shownAlpha = frame:GetAlpha()
                    end
                end
                frame:SetAlpha(p * shownAlpha)
                -- the mask lives on UIParent, so its offset is in UIParent units; it ends where RevealBackground puts it,
                -- a skipped complete callback (an error in another animation) no longer leaves the right part cut off
                local width = frame.tex:GetWidth() * frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
                bgMask:SetPoint("BOTTOMRIGHT", frame.tex, "BOTTOMLEFT", GW.lerp(-64, width + 200, p), 0)
            end, 1, function()
                fadingIn = false
                RevealBackground()
            end)
        end)
    end

    UpdateFrameHeaderBodyLayout()
end
GW.CreateFrameHeaderWithBody = CreateFrameHeaderWithBody

-- blizzards art stays with the skins, every small window brings different art
local function SkinSmallWindow(frame, title, icon, closeButton)
    CreateFrameHeaderWithBody(frame, title, icon)
    frame.gwHeader.windowIcon:ClearAllPoints()
    frame.gwHeader.windowIcon:SetPoint("CENTER", frame.gwHeader, "BOTTOMLEFT", 24, 30)

    if closeButton then
        closeButton:GwSkinButton(true)
        closeButton:SetSize(25, 25)
        closeButton:ClearAllPoints()
        closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -2)

        local headerText = frame.gwHeader.headerText
        if headerText then
            headerText:SetPoint("BOTTOMRIGHT", frame.gwHeader, "BOTTOMRIGHT", -35, 10)
            headerText:SetWordWrap(false)
        end
    end
end
GW.SkinSmallWindow = SkinSmallWindow

function GW.SetItemRowClickArea(button, wholeRow)
    if wholeRow then
        button:SetHitRectInsets(-6, 36 - button:GetParent():GetWidth(), -3, -3)
    else
        button:SetHitRectInsets(0, 0, 0, 0)
    end
end

-- item rows of the merchant, the trade window and the trainer; blizzards button stays in charge, its click area covers
-- the whole row unless the row is the button itself
function GW.SkinItemRow(slot, button, name)
    button:SetSize(30, 30)
    button:ClearAllPoints()
    button:SetPoint("LEFT", 6, 0)
    GW.SetItemRowClickArea(button, true)
    button:SetFrameLevel(slot:GetFrameLevel() + 3)

    slot.gwStripe = slot:CreateTexture(nil, "BACKGROUND")
    slot.gwStripe:SetAllPoints()
    slot.gwStripe:SetColorTexture(GW.Colors.SkinColors.ListStripe:GetRGBA())

    slot.gwHover = slot:CreateTexture(nil, "BACKGROUND", nil, 1)
    slot.gwHover:SetAllPoints()
    slot.gwHover:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
    slot.gwHover:SetVertexColor(GW.Colors.SkinColors.ListHover:GetRGBA())
    slot.gwHover:Hide()

    slot.gwQuality = slot:CreateTexture(nil, "ARTWORK")
    slot.gwQuality:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/white.png")
    slot.gwQuality:SetPoint("LEFT")
    slot.gwQuality:SetSize(3, 30)

    name:SetDrawLayer("ARTWORK")
    name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    slot.gwDetails = slot:CreateFontString(nil, "ARTWORK")
    slot.gwDetails:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, nil, -1)
    for text, y in pairs({[name] = 7, [slot.gwDetails] = -7}) do
        text:ClearAllPoints()
        text:SetPoint("LEFT", button, "RIGHT", 8, y)
        text:SetPoint("RIGHT", slot, "RIGHT", -6, y)
        text:SetHeight(14)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
    end

    local hoverFrame = slot:IsObjectType("Button") and slot or button
    hoverFrame:HookScript("OnEnter", function() slot.gwHover:Show() end)
    hoverFrame:HookScript("OnLeave", function() slot.gwHover:Hide() end)
    hoverFrame:HookScript("OnHide", function() slot.gwHover:Hide() end)
end

-- blizzards buttons of the trainer and the professions as item rows with a value on the right;
-- tooltipMethod gets the id of the button
function GW.SkinButtonRow(row, tooltipMethod, icon, name, value)
    row.gwButton = CreateFrame("Frame", nil, row)
    row.gwIcon = icon or row.gwButton:CreateTexture()
    row.gwIcon:SetParent(row.gwButton)
    row.gwIcon:SetDrawLayer("ARTWORK")
    row.gwIcon:SetAllPoints(row.gwButton)
    HandleIcon(row.gwIcon, true, GW.BackdropTemplates.ColorableBorderOnly)
    row.gwIcon.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.IconBorder:GetRGBA())
    row.gwName = name or row:CreateFontString()
    GW.SkinItemRow(row, row.gwButton, row.gwName)
    row.gwDetails:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())

    row.gwValue = value or row:CreateFontString()
    row.gwValue:SetDrawLayer("ARTWORK")
    row.gwValue:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    row.gwValue:ClearAllPoints()
    row.gwName:SetPoint("RIGHT", row.gwValue, "LEFT", -6, 0)

    if tooltipMethod then
        row.gwTooltipMethod = tooltipMethod
        row:HookScript("OnEnter", GW.ShowButtonRowTooltip)
        row:HookScript("OnLeave", GameTooltip_Hide)
    end
end

function GW.ShowButtonRowTooltip(row)
    if not row.gwButton:IsShown() then
        GameTooltip:Hide()
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip[row.gwTooltipMethod](GameTooltip, row:GetID())
    if row.gwDetails:IsTruncated() then
        local r, g, b = GW.Colors.SkinColors.SubText:GetRGB()
        GameTooltip:AddLine(row.gwDetails:GetText(), r, g, b, true)
    end
    GameTooltip:Show()
end

function GW.SetButtonRowTexts(row, name, details, value, nameOffset)
    local y = details ~= "" and 7 or 0
    row.gwName:SetText(name)
    row.gwName:SetPoint("LEFT", row, "LEFT", nameOffset or 44, y)
    row.gwDetails:SetText(details)
    row.gwValue:SetText(value)
    row.gwValue:SetPoint("RIGHT", -6, y)
    if row.gwTooltipMethod and row.gwHover:IsShown() then
        GW.ShowButtonRowTooltip(row)
    end
end

-- the old list windows draw a frame in their art, our window covers what lies inside it
-- right: how far blizzards unused texture border reaches into the frame
function GW.SkinClassicListWindow(frame, title, icon, closeButton, right)
    right = right or 34
    frame:GwStripTextures()
    CreateFrameHeaderWithBody(frame, title, icon, nil, nil, nil, true)
    frame.gwHeader:ClearAllPoints()
    frame.gwHeader:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 10, -43)
    frame.gwHeader:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -right, -43)
    frame.tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -right, 75)

    closeButton:GwSkinButton(true)
    closeButton:SetSize(20, 20)
    closeButton:ClearAllPoints()
    closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -right - 5, -16)
end

-- a player in the pvp score lists, the team color at the left edge
function GW.UpdateScoreRow(row, isOwn, isEven, r, g, b)
    if not row.gwEdge then
        row.gwStripe = row:CreateTexture(nil, "BACKGROUND")
        row.gwStripe:SetAllPoints()
        row.gwEdge = row:CreateTexture(nil, "BORDER")
        row.gwEdge:SetPoint("TOPLEFT")
        row.gwEdge:SetPoint("BOTTOMLEFT")
        row.gwEdge:SetWidth(3)
    end
    local stripe = isOwn and GW.Colors.SkinColors.ListOwn or isEven and GW.Colors.SkinColors.ListStripe or GW.Colors.Transparent
    row.gwStripe:SetColorTexture(stripe:GetRGBA())
    row.gwEdge:SetColorTexture(r, g, b)
end

function GW.ColorScoreValue(text, value, bestValue)
    local color = GW.Colors.FallbackWhite
    if GW.NotSecretValue(value) then
        if value == 0 then
            color = GW.Colors.SkinColors.Disabled
        elseif value and value == bestValue then
            color = GW.Colors.SkinColors.QuestGold
        end
    end
    text:SetVertexColor(color:GetRGB())
end

function GW.SkinClassicCollapseAllButton(button)
    GW.HookClassicCollapseTexture(button)
    -- blizzard disables it while the list is empty
    button:SetDisabledTexture("Interface/AddOns/GW2_UI/Textures/uistuff/arrow_right.png")
    button:GetDisabledTexture():SetDesaturated(true)
    button:GetDisabledTexture():SetSize(16, 16)
    button:ClearHighlightTexture()
    button:GetFontString():GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    button:GetFontString():GwLockTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
end

-- item name and border in quality color, white without one
function GW.ColorByQuality(item, name, backdrop)
    local quality = item and C_Item.GetItemQualityByID(item)
    local r, g, b = GW.Colors.FallbackWhite:GetRGB()
    if quality then
        r, g, b = C_Item.GetItemQualityColor(quality)
    end
    backdrop:SetBackdropBorderColor(r, g, b)
    if name then
        name:SetTextColor(r, g, b)
    end
    return r, g, b
end

-- amount: optional text in front of the item level and the item type
function GW.GetItemRowDetails(link, amount)
    local details = {amount}
    local itemLevel = link and GW.IsItemEligibleForItemLevelDisplay(link) and C_Item.GetDetailedItemLevelInfo(link)
    if itemLevel then
        tinsert(details, format(ITEM_LEVEL, itemLevel))
    end
    local subType = link and select(3, C_Item.GetItemInfoInstant(link))
    if subType and subType ~= "" then
        tinsert(details, subType)
    end
    return table.concat(details, ", ")
end

local function HandleScrollFrameHeaderButton(button, isLastButton)
    if not button.gwSkinned then
        if button.DisableDrawLayer then
            button:DisableDrawLayer("BACKGROUND")
        end

        if not button.backdrop then
            button:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder, true)
            button.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.HeaderBorder:GetRGBA())
            button.backdrop:SetFrameLevel(button:GetFrameLevel())
        end

        local highlight = button:GetHighlightTexture()
        if highlight then
            highlight:SetColorTexture(1, 1, 1, 0.08)
            highlight:SetAllPoints(button.backdrop)
        end

        -- the button sets its own font again when its state changes
        local text = button:GetFontString()
        local fontObject = text and text:GetFontObject()
        if fontObject then
            button:SetNormalFontObject(fontObject)
            button:SetHighlightFontObject(fontObject)
        end

        button.gwSkinned = true
    end

    if button.backdrop then
        button.backdrop:SetPoint("BOTTOMRIGHT", isLastButton and 0 or -5, -2)
    end
end
GW.HandleScrollFrameHeaderButton = HandleScrollFrameHeaderButton

local skinnedCells = {}

-- icons in the rows of table lists (auction house), without Blizzard's quality ring
local function SkinTableIcons(list)
    local builder = list.tableBuilder
    if not builder then return end

    for _, row in ipairs(builder.rows) do
        for _, cell in ipairs(row.cells or {}) do
            if cell.Icon and not skinnedCells[cell] then
                skinnedCells[cell] = true
                GW.HandleIcon(cell.Icon)
                if cell.IconBorder then
                    cell.IconBorder:GwKill()
                end
            end
        end
    end
end

-- column headers of table lists get our header frame; lists refill them on every refresh
local function HandleListHeaders(list)
    local headers = { list.HeaderContainer:GetChildren() }
    for i, header in ipairs(headers) do
        HandleScrollFrameHeaderButton(header, i == #headers)
    end
    SkinTableIcons(list)
end
GW.HandleSrollBoxHeaders = HandleListHeaders

local function AddMouseMotionPropagationToChildFrames(self)
    for _, child in next, { self:GetChildren() } do
        if not InCombatLockdown() then
            child:SetPropagateMouseMotion(true)
        end
        AddMouseMotionPropagationToChildFrames(child)
    end
end
GW.AddMouseMotionPropagationToChildFrames = AddMouseMotionPropagationToChildFrames

-- keepBackground: blizzard reads the Background of the row on every init, a replaced one taints the whole list
local function AddListItemChildHoverTexture(child, keepBackground)
    if not (keepBackground and child.Background) then
        if child.Background then
            child.Background:GwStripTextures()
        end
        child.Background = child:CreateTexture(nil, "BACKGROUND", nil, 0)
    end
    child.Background:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-bg.png")
    child.Background:ClearAllPoints()
    child.Background:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
    child.Background:SetPoint("BOTTOMRIGHT", child, "BOTTOMRIGHT", 0, 0)
    child.limitHoverStripAmount = 1 --limit that value to 0.75 because we do not use the default hover texture
    if child.HighlightTexture then
        child.HighlightTexture:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
        child.HighlightTexture:SetVertexColor(GW.Colors.SkinColors.ListHover:GetRGBA())
        child.HighlightTexture:GwSetInside(child.Background)
        child:HookScript("OnEnter", function()
            GW.TriggerButtonHoverAnimation(child, child.HighlightTexture)
        end)
    elseif child.Highlight then
        child.Highlight:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
        child.Highlight:SetVertexColor(GW.Colors.SkinColors.ListHover:GetRGBA())
        child.Highlight:GwSetInside(child.Background)
        child:HookScript("OnEnter", function()
            GW.TriggerButtonHoverAnimation(child, child.Highlight)
        end)
    else -- create hover texture
        child.gwHoverTexture = child:CreateTexture(nil, "ARTWORK", nil, 0)
        child.gwHoverTexture:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
        child.gwHoverTexture:SetVertexColor(GW.Colors.SkinColors.ListHover:GetRGBA())
        child.gwHoverTexture:SetPoint("LEFT", child, "LEFT", 0, 0)
        child.gwHoverTexture:SetPoint("TOP", child, "TOP", 0, 0)
        child.gwHoverTexture:SetPoint("BOTTOM", child, "BOTTOM", 0, 0)
        child.gwHoverTexture:SetPoint("RIGHT", child, "LEFT", 0, 0)
        child.gwHoverTexture:Hide()
        child:HookScript("OnEnter", function()
            child.gwHoverTexture:Show()
            GW.TriggerButtonHoverAnimation(child, child.gwHoverTexture)
        end)
        child:HookScript("OnLeave", function()
            child.gwHoverTexture:Hide()
        end)

        child.gwSelected = child:CreateTexture(nil, "ARTWORK", nil, 0)
        child.gwSelected:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
        child.gwSelected:SetVertexColor(GW.Colors.SkinColors.ListSelected:GetRGBA())
        child.gwSelected:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
        child.gwSelected:SetPoint("BOTTOMRIGHT", child, "BOTTOMRIGHT", 0, 0)
        child.gwSelected:Hide()

        if child.GetHighlightTexture and child:GetHighlightTexture() then
            child:GetHighlightTexture():GwKill()
        end
    end

    AddMouseMotionPropagationToChildFrames(child)
end
GW.AddListItemChildHoverTexture = AddListItemChildHoverTexture

local function HandleItemListScrollBoxHover(self)
    for _, child in next, { self.ScrollTarget:GetChildren() } do
        if not child.gwSkinned then
            AddListItemChildHoverTexture(child)

            child.gwSkinned = true
        end
        if not InCombatLockdown() then
            child:SetPropagateMouseMotion(true)
        end

        --zebra
        if child.Background then
            local zebra = child.GetOrderIndex and (child:GetOrderIndex() % 2) == 1 or false
            if zebra then
                child.Background:SetVertexColor(GW.Colors.FallbackWhite:GetRGBA())
            else
                child.Background:SetVertexColor(GW.Colors.Transparent:GetRGBA())
            end
        end

        if child.NormalTexture then
            child.NormalTexture:SetAlpha(0)
        end
        if child.BackgroundHighlight then
            child.BackgroundHighlight:SetAlpha(0)
        end
        if child.SelectedHighlight then
            child.SelectedHighlight:SetColorTexture(0.5, 0.5, 0.5, .25)
        end
        if child.Selected then
            child.Selected:SetColorTexture(0.5, 0.5, 0.5, .25)
        end
    end
end
GW.HandleItemListScrollBoxHover = HandleItemListScrollBoxHover

-- blizzard sets the hover border atlas on every state change
local function SetTalentHoverTexture(texture)
    texture:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-quickslot-depress.png")
    texture:ClearAllPoints()
    texture:SetAllPoints(texture:GetParent().Icon.backdrop)
end

function GW.SkinTalentButton(button)
    if button.gwSkinned then return end
    button.gwSkinned = true

    if button.Shadow then button.Shadow:SetAlpha(0) end
    if button.StateBorder then button.StateBorder:SetAlpha(0) end
    if button.DisabledOverlay then button.DisabledOverlay:SetVertexColor(0, 0, 0, 0.6) end
    GW.HandleIcon(button.Icon, true, GW.BackdropTemplates.DefaultWithColorableBorder, true)
    button.Icon.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.IconBorder:GetRGBA())

    if button.StateBorderHover then
        SetTalentHoverTexture(button.StateBorderHover)
        hooksecurefunc(button.StateBorderHover, "SetAtlas", SetTalentHoverTexture)
    end
end

-- our animated hover over a list row; parts are the frames that get the mouse, by default the row itself
function GW.AddRowHover(row, texture, parts, drawLayer)
    local hover = row:CreateTexture(nil, drawLayer or "ARTWORK", nil, 1)
    hover:SetTexture(texture)
    hover:SetVertexColor(GW.Colors.SkinColors.ListHover:GetRGBA())
    hover:SetPoint("LEFT")
    hover:SetPoint("TOP")
    hover:SetPoint("BOTTOM")
    hover:SetPoint("RIGHT", row, "LEFT")
    hover:Hide()
    row.gwHover = hover
    row.limitHoverStripAmount = 1
    local function OnEnter()
        hover:Show()
        GW.TriggerButtonHoverAnimation(row, hover)
    end
    local function OnLeave()
        hover:Hide()
    end
    for _, part in ipairs(parts or {row}) do
        part:HookScript("OnEnter", OnEnter)
        part:HookScript("OnLeave", OnLeave)
    end
end

-- our arrow for collapsible entries, to the right while collapsed
function GW.SetCollapseArrow(texture, collapsed)
    texture:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowdown_down.png")
    texture:SetRotation(collapsed and math.pi / 2 or 0)
end

-- the left half of the tab icon is the selected look, the right half the normal one
local function SetTabIconSelected(tab, selected)
    if selected then
        tab.icon:SetTexCoord(0, 0.5, 0, 0.625)
    else
        tab.icon:SetTexCoord(0.51, 1, 0, 0.625)
    end
end

local function SkinSideTabButton(self, iconTexture, tooltipText)
    self.gwSkinned = true
    self:GwStripTextures()
    self:SetSize(64, 40)
    if self.Text then
        self.Text:Hide()
    elseif self.GetName and self:GetName() ~= nil then
        _G[self:GetName() .. "Text"]:Hide()
    end

    self.icon = self:CreateTexture(nil, "BACKGROUND", nil, 0)
    self.icon:SetAllPoints()

    self.icon:SetTexture(iconTexture)

    SetTabIconSelected(self, false)

    if tooltipText then
        self:HookScript("OnEnter", function()
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(tooltipText, 1, 1, 1)
            GameTooltip:Show()
        end)
        self:HookScript("OnLeave", GameTooltip_Hide)
    end

    if self.SetTabSelected then
        hooksecurefunc(self, "SetTabSelected", function(tab)
            SetTabIconSelected(tab, tab.isSelected)
        end)
        if self.isSelected then
            SetTabIconSelected(self, true)
        end
    else
        OnTabState(self,
            function(tab) SetTabIconSelected(tab, true) end,
            function(tab) SetTabIconSelected(tab, false) end,
            function(tab) tab:SetSize(64, 40) end)

        -- frame based side tabs (legacy system) have no enabled state
        if self.IsEnabled and not self:IsEnabled() then -- selected tab
            SetTabIconSelected(self, true)
        end
    end

    -- the tabs of the social window show their selection only through SetChecked
    if self.SetChecked then
        hooksecurefunc(self, "SetChecked", SetTabIconSelected)
        -- the side tabs of the group finder have a SetChecked from their mixin but no GetChecked
        if self.GetChecked and self:GetChecked() then
            SetTabIconSelected(self, true)
        end
    end
end
GW.SkinSideTabButton = SkinSideTabButton

-- blizzards large side tabs (LargeSideTabButtonTemplate) as our tabs on the left panel of the window
function GW.SkinLargeSideTabs(frame, tabs, icons)
    for index, tab in ipairs(tabs) do
        SkinSideTabButton(tab, icons[index], tab.tooltipText)
        tab.Icon:SetAlpha(0)
        tab:SetParent(frame.LeftSidePanel)
        tab:ClearAllPoints()
        tab:SetPoint("TOPRIGHT", frame.LeftSidePanel, "TOPLEFT", 1, -32 + (-40 * (index - 1)))
        tab:SetSize(64, 40)
        hooksecurefunc(tab, "SetChecked", function(self, checked)
            self.icon:SetTexCoord(checked and 0 or 0.51, checked and 0.5 or 1, 0, 0.625)
        end)
    end
end

local function LockWhiteButtonColor(button, r, g, b)
    if r ~= 1 or g ~= 1 or b ~= 1 then
        button:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
    end
end
GW.LockWhiteButtonColor = LockWhiteButtonColor

-- marks an appearance tile when an item with this look belongs to an item set
function GW.UpdateSetBadge(model, visualID)
    if not model.gwSetBadge then
        model.gwSetBadge = model:CreateTexture(nil, "OVERLAY", nil, 7)
        model.gwSetBadge:SetTexture("Interface/AddOns/GW2_UI/textures/character/character-window-icon.png")
        model.gwSetBadge:SetSize(24, 24)
        model.gwSetBadge:SetPoint("BOTTOMRIGHT", -2, 2)
        model.gwSetBadge:Hide()
    end
    if model.gwSetVisualID == visualID then return end
    model.gwSetVisualID = visualID
    model.gwSetBadge:Hide()

    for _, sourceID in ipairs(visualID and C_TransmogCollection.GetAllAppearanceSources(visualID) or {}) do
        local itemID = C_TransmogCollection.GetSourceItemID(sourceID)
        if itemID then
            GW.ContinueOnItemLoad(Item:CreateFromItemID(itemID), function()
                if model.gwSetVisualID == visualID and select(16, C_Item.GetItemInfo(itemID)) then
                    model.gwSetBadge:Show()
                end
            end)
        end
        if model.gwSetBadge:IsShown() then break end
    end
end

local function HandleItemReward(frame, isMap)
    if not frame then
        return
    end

    if frame.Icon then
        frame.Icon:SetDrawLayer("ARTWORK")
        frame.Icon:SetAlpha(0.9)
        if not frame.Icon.backdrop then
            GW.HandleIcon(frame.Icon, true, GW.BackdropTemplates.ColorableBorderOnly, true)
            frame.Icon.backdrop:SetFrameLevel(frame:GetFrameLevel() + 1)
            GW.HandleItemButtonCrop(frame)
            if frame.IconBorder then
                GW.HandleIconBorder(frame.IconBorder, frame.Icon.backdrop)
            end
        end
        if frame.IconOverlay then
            frame.IconOverlay:SetAlpha(0)
        end
        if frame.IconOverlay2 then
            frame.IconOverlay2:SetAlpha(0)
        end
        if frame.Overlay then
            frame.Overlay:SetAlpha(0)
        end
    end

    if frame.Count then
        frame.Count:SetDrawLayer("OVERLAY")
        frame.Count:ClearAllPoints()
        frame.Count:SetPoint("TOPRIGHT", frame.Icon, "TOPRIGHT", 0, -3)
        frame.Count:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "THINOUTLINE")
        frame.Count:SetJustifyH("RIGHT")
    end

    if frame.NameFrame then
        if isMap then
            frame.NameFrame:SetAlpha(0)
        else
            frame.NameFrame:SetAlpha(0.75)
            frame.NameFrame:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/nameframe.png")
        end
    end

    if frame.Name then
        frame.Name:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
    end

    if frame.CircleBackground then
        frame.CircleBackground:SetAlpha(0)
        frame.CircleBackgroundGlow:SetAlpha(0)
    end

    for i = 1, frame:GetNumRegions() do
        local Region = select(i, frame:GetRegions())
        if Region and Region:IsObjectType("Texture") and Region:GetTexture() == [[Interface\Spellbook\Spellbook-Parts]] then
            Region:SetTexture("")
        end
    end
end
GW.HandleItemReward = HandleItemReward

-- rewards sit in a grid; Blizzard's gaps are made for its wider buttons
local function TightenRewardSpacing(button, isFirst)
    local point, relativeTo, relativePoint, _, y = button:GetPoint()
    if not (point and relativeTo and relativePoint) then return end

    local x = 0
    if not isFirst then
        -- a new row starts below the first button, otherwise it follows on the right
        if relativePoint == "BOTTOMLEFT" then
            y = -4
        else
            x, y = 4, 0
        end
    end
    button:SetPoint(point, relativeTo, relativePoint, x, y)
end

-- follower rewards: a square portrait with a quality frame instead of the round ring
local followerFrames = {}
local function SkinFollowerReward(reward)
    local portrait = reward.PortraitFrame
    local qualityFrame = followerFrames[reward]
    if not qualityFrame then
        reward:GwCreateBackdrop()
        reward.backdrop:ClearAllPoints()
        reward.backdrop:SetPoint("TOPLEFT", 40, -5)
        reward.backdrop:SetPoint("BOTTOMRIGHT", 2, 5)
        reward.BG:Hide()

        portrait:ClearAllPoints()
        portrait:SetPoint("RIGHT", reward.backdrop, "LEFT", -2, 0)
        portrait.PortraitRing:Hide()
        portrait.PortraitRingQuality:SetTexture()
        portrait.LevelBorder:SetAlpha(0)
        portrait.Portrait:SetTexCoord(0.2, 0.85, 0.2, 0.85)
        portrait.Level:ClearAllPoints()
        portrait.Level:SetPoint("BOTTOM", portrait, 0, 3)

        qualityFrame = CreateFrame("Frame", nil, portrait, "BackdropTemplate")
        qualityFrame:SetFrameLevel(portrait:GetFrameLevel() - 1)
        qualityFrame:SetPoint("TOPLEFT", 2, -2)
        qualityFrame:SetPoint("BOTTOMRIGHT", -2, 2)
        followerFrames[reward] = qualityFrame
    end
    -- the hidden ring still carries the follower quality color
    qualityFrame:SetBackdropBorderColor(portrait.PortraitRingQuality:GetVertexColor())
end

-- objective lines: the waypoint hint comes first, then every counted objective, done ones in green
local function ColorObjectives()
    local lines = QuestInfoObjectivesFrame.Objectives
    local line = 0

    local questID = C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest() or GetQuestID()
    if C_QuestLog.GetNextWaypointText and C_QuestLog.GetNextWaypointText(questID) then
        line = line + 1
        lines[line]:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    end

    for i = 1, GetNumQuestLeaderBoards() do
        local _, objectiveType, isCompleted = GetQuestLogLeaderBoard(i)
        -- spell and log objectives have no line of their own
        if objectiveType ~= "spell" and objectiveType ~= "log" and line < MAX_OBJECTIVES then
            line = line + 1
            if lines[line] then
                local color = isCompleted and GW.Colors.SkinColors.Positive or GW.Colors.FallbackWhite
                lines[line]:SetTextColor(color:GetRGB())
            end
        end
    end
end

local questInfoTextsSkinned = false

local function QuestInfo_Display(template, parentFrame)
    if not GW.settings.skins.questLog.enabled and not GW.settings.immersiveQuesting.enabled and (template == QUEST_TEMPLATE_DETAIL or template == QUEST_TEMPLATE_REWARD or template == QUEST_TEMPLATE_LOG) then
        return
    end
    local isMapStyle = false
    if template == QUEST_TEMPLATE_MAP_DETAILS or template == QUEST_TEMPLATE_MAP_REWARDS then
        if not GW.settings.skins.worldmap.enabled then
            return
        end
        isMapStyle = true
    end

    local fInfo = _G.QuestInfoFrame
    local fRwd = fInfo.rewardsFrame
    local questID
    local questFrame = parentFrame:GetParent():GetParent()
    if template.questLog then
        questID = questFrame.questID
    else
        questID = GetQuestID();
    end

    for i, rewardButton in ipairs(fRwd.RewardButtons) do
        TightenRewardSpacing(rewardButton, i == 1)
        GW.HandleItemReward(rewardButton, isMapStyle)
    end
    for _, reward in ipairs({fRwd.HonorFrame, fRwd.SkillPointFrame, fRwd.ArtifactXPFrame, fRwd.WarModeBonusFrame, fRwd.TitleFrame}) do
        GW.HandleItemReward(reward, isMapStyle)
    end

    local spellRewards = C_QuestInfoSystem.GetQuestRewardSpells(questID) or {}
    if #spellRewards > 0 then
        for spellHeader in fRwd.spellHeaderPool:EnumerateActive() do
            spellHeader:SetVertexColor(GW.Colors.FallbackWhite:GetRGB())
        end
        for spellIcon in fRwd.spellRewardPool:EnumerateActive() do
            GW.HandleItemReward(spellIcon, isMapStyle)
        end

        for followerReward in fRwd.followerRewardPool:EnumerateActive() do
            SkinFollowerReward(followerReward)
        end
    end
    if fRwd.reputationRewardPool then
        for reputationReward in fRwd.reputationRewardPool:EnumerateActive() do
            GW.HandleItemReward(reputationReward, isMapStyle)
        end
    end

    if not questInfoTextsSkinned then
        questInfoTextsSkinned = true
        for _, header in pairs({_G.QuestInfoTitleHeader, _G.QuestInfoDescriptionHeader, _G.QuestInfoObjectivesHeader, fRwd.Header}) do
            if header.GwSetFontTemplate then
                header:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Header)
            end
        end
    end
    for _, header in pairs({_G.QuestInfoTitleHeader, _G.QuestInfoDescriptionHeader, _G.QuestInfoObjectivesHeader}) do
        header:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    end
    for _, text in pairs({_G.QuestInfoDescriptionText, _G.QuestInfoObjectivesText, _G.QuestInfoGroupSize, _G.QuestInfoRewardText,
            _G.QuestInfoQuestType, fRwd.ItemChooseText, fRwd.ItemReceiveText, fRwd.PlayerTitleText, fRwd.SpellLearnText, fRwd.XPFrame.ReceiveText}) do
        text:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
    end

    select(1, _G.QuestInfoItemHighlight:GetRegions()):SetTexture("Interface/AddOns/GW2_UI/Textures/uistuff/questitemhighlight.png")
    if GW.Retail then
        QuestMapFrame.DetailsFrame.BackFrame.AccountCompletedNotice.Text:SetTextColor(0, 0.9, 0.6)
    end

    if not isMapStyle and GW.settings.immersiveQuesting.enabled then
        fRwd.Header:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
        fRwd.Header:SetShadowColor(0, 0, 0, 1)
    elseif fRwd.Header.SetTextColor then
        fRwd.Header:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    end

    ColorObjectives()
end
GW.QuestInfo_Display = QuestInfo_Display

local function SetHeaderPortrait(header, unit, borderInset)
    local icon = header and header.windowIcon
    if not icon then return end

    if not icon.gwPortraitFramed then
        icon.gwPortraitFramed = true
        borderInset = borderInset or 3
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder, true, borderInset, borderInset)
        icon.backdrop:SetBackdropColor(0, 0, 0, 0.72)
        icon.backdrop:SetBackdropBorderColor(0, 0, 0, 0.9)

        icon.gwAccentLine = header:CreateTexture(nil, "OVERLAY", nil, 3)
        icon.gwAccentLine:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbarborderpixel.png")
        icon.gwAccentLine:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, -2)
        icon.gwAccentLine:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, -2)
        icon.gwAccentLine:SetHeight(2)
        icon.gwAccentLine:SetVertexColor(1, 0.86, 0.46, 0.85)
    end

    SetPortraitTexture(icon, unit)
end
GW.SetHeaderPortrait = SetHeaderPortrait

-- zoom / rotate / reset buttons of a ModelSceneControlFrameTemplate (dressing room, transmog,
-- mount journal, ...): blizzards grey square buttons become small gw2 backdrops with muted icons
local function HandleModelSceneControlFrame(controlFrame)
    if not controlFrame or controlFrame.gwSkinned then return end
    controlFrame.gwSkinned = true

    for _, key in pairs({ "zoomInButton", "zoomOutButton", "rotateLeftButton", "rotateRightButton", "resetButton" }) do
        local button = controlFrame[key]
        if button then
            if button.NormalTexture then
                button.NormalTexture:SetAlpha(0)
            end
            button:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithSmallBorder, true, -4, -4)
            if button.Icon then
                button.Icon:SetSize(14, 14)
                button.Icon:SetDesaturated(true)
            end
        end
    end
end
GW.HandleModelSceneControlFrame = HandleModelSceneControlFrame

-- the older ModelWithControlsTemplate (our character window models): a panel of six 18px buttons
-- with the UI-ModelControlPanel art; drop the panel art and give the buttons the same gw2 look as
-- HandleModelSceneControlFrame. Blizzards hover fade of the panel stays.
local function HandleModelControlFrame(controlFrame)
    if not controlFrame or controlFrame.gwSkinned then return end
    controlFrame.gwSkinned = true

    for _, region in pairs({ controlFrame:GetRegions() }) do
        if region:IsObjectType("Texture") then
            region:SetAlpha(0)
        end
    end

    for _, button in pairs({ controlFrame:GetChildren() }) do
        if button:IsObjectType("Button") then
            if button.bg then
                button.bg:SetAlpha(0)
            end
            button:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithSmallBorder)
            if button.icon then
                button.icon:SetSize(14, 14)
                button.icon:SetDesaturated(true)
            end
        end
    end
end
GW.HandleModelControlFrame = HandleModelControlFrame

local function SkinSearchResult(button)
    button:GetNormalTexture():SetAlpha(0)
    button:GetPushedTexture():SetAlpha(0)
    button.HighlightTexture:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
    button.HighlightTexture:SetVertexColor(GW.Colors.SkinColors.HighlightWhite:GetRGBA())
    button.HighlightTexture:SetBlendMode("BLEND")
    local text = button.Name or button.Text
    text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    if button.IconFrame then
        button.IconFrame:SetAlpha(0)
        GW.HandleIcon(button.Icon, true, GW.BackdropTemplates.DefaultWithColorableBorder, true)
        button.Icon.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.IconBorder:GetRGBA())
    end
end

-- the result list of blizzards spell search template (talents, legacy tree)
local function SkinSearchPreview(container, searchBox)
    container:GwStripTextures()
    container:GwCreateBackdrop(GW.BackdropTemplates.Default, true)
    container:ClearAllPoints()
    container:SetPoint("TOPLEFT", searchBox, "BOTTOMLEFT", 0, -2)
    container:SetPoint("TOPRIGHT", searchBox, "BOTTOMRIGHT", 0, -2)
    container.OverflowCount.Text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)

    ScrollUtil.AddAcquiredFrameCallback(container.ScrollBox, function(_, button)
        if not button.gwSkinned then
            SkinSearchResult(button)
            button.gwSkinned = true
        end
    end, container)
    hooksecurefunc(container, "UpdateResultsDisplay", function(self)
        for button in self.suggestedResultButtonsPool:EnumerateActive() do
            if not button.gwSkinned then
                SkinSearchResult(button)
                button.gwSkinned = true
            end
        end
    end)
end
GW.SkinSearchPreview = SkinSearchPreview
