---@class GW2
local GW = select(2, ...)
local RegisterMovableFrame = GW.RegisterMovableFrame

local LOOT_BUTTON_SHIFT = 20
local FRAME_WIDTH, ROW_WIDTH = 200, 148

local function UpdateLootRow(index)
    local button = _G["LootButton" .. index]
    if not button:IsShown() or not button.quality then return end

    local color = ITEM_QUALITY_COLORS[button.quality]
    if GetLootSlotType(button.slot) == LOOT_SLOT_MONEY then
        color = GW.Colors.SkinColors.QuestGold
        _G["LootButton" .. index .. "Text"]:SetVertexColor(color.r, color.g, color.b)
    end
    button.gwQuality:SetVertexColor(color.r, color.g, color.b)
    button.icon.backdrop:SetBackdropBorderColor(color.r, color.g, color.b)

    local isQuestItem, questID = select(7, GetLootSlotInfo(button.slot))
    button.gwQuestIcon:SetShown(isQuestItem or questID ~= nil)
end

local function SkinLootRow(index)
    local button, text = _G["LootButton" .. index], _G["LootButton" .. index .. "Text"]
    button:ClearNormalTexture()
    button:SetHitRectInsets(0, -ROW_WIDTH, 0, 0)
    _G["LootButton" .. index .. "NameFrame"]:SetTexture()
    GW.HandleIcon(button.icon, true, GW.BackdropTemplates.DefaultWithColorableBorder)

    button.gwQuality = button:CreateTexture(nil, "ARTWORK")
    button.gwQuality:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/white.png")
    button.gwQuality:SetPoint("RIGHT", button, "LEFT", -3, 0)
    button.gwQuality:SetSize(3, button:GetHeight())

    button.gwQuestIcon = button:CreateTexture(nil, "OVERLAY")
    GW.StyleLootQuestIcon(button.gwQuestIcon, button)

    button:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png", "BLEND")
    local highlight = button:GetHighlightTexture()
    highlight:SetVertexColor(GW.Colors.SkinColors.ListHover:GetRGBA())
    highlight:ClearAllPoints()
    highlight:SetPoint("TOPLEFT", button, "TOPRIGHT")
    highlight:SetPoint("BOTTOMRIGHT", ROW_WIDTH, 0)

    text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    text:SetWidth(ROW_WIDTH - 35)
    button.Count:ClearAllPoints()
    button.Count:SetPoint("RIGHT", ROW_WIDTH - 6, 0)
end

local function LoadLootFrameSkin()
    if not GW.settings.skins.lootFrame.enabled then return end

    LootFrameBg:Hide()
    LootFrameBg:SetPoint("TOPLEFT", 0, -64)
    LootFrameBg:SetWidth(170)
    LootFrame.TitleBg:Hide()
    LootFrame.TopTileStreaks:Hide()
    LootFramePortraitFrame:Hide()
    LootFramePortraitOverlay:Hide()
    LootFrameInset:Hide()
    LootFrameTopBorder:Hide()
    LootFrameTopRightCorner:Hide()
    LootFrameRightBorder:Hide()
    LootFrameLeftBorder:Hide()
    LootFrameBottomBorder:Hide()
    LootFrameBotRightCorner:Hide()
    LootFrameBotLeftCorner:Hide()

    local r = {LootFrame:GetRegions()}
    for _,c in pairs(r) do
        if c:GetObjectType() == "FontString" then
            c:Hide()
        end
    end

    local GwLootFrameTitle = CreateFrame("Frame", nil, LootFrame, "GwLootFrameTitleTemp")
    GwLootFrameTitle:SetPoint("BOTTOMLEFT", LootFrameBg, "TOPLEFT")
    GwLootFrameTitle.headerString:SetFont(DAMAGE_TEXT_FONT, 14)
    GwLootFrameTitle.headerString:SetTextColor(255 / 255, 241 / 255, 209 / 255)

    LootFrame:SetWidth(FRAME_WIDTH)
    local w = FRAME_WIDTH
    GwLootFrameTitle.BG:SetWidth(w)
    GwLootFrameTitle.headerString:SetText(LOOT_NOUN)
    GwLootFrameTitle:SetWidth(w)
    GwLootFrameTitle.BGLEFT:SetWidth(w)
    GwLootFrameTitle.BGRIGHT:SetWidth(w)
    GwLootFrameTitle.headerString:SetWidth(w)

    local fullHeight = LootFrame:GetHeight() + LOOT_BUTTON_SHIFT
    LootFrame:SetHeight(fullHeight)
    for i = 1, 4 do
        local button = _G["LootButton" .. i]
        local point, relativeTo, relativePoint, x, y = button:GetPoint(1)
        button:ClearAllPoints()
        button:SetPoint(point, relativeTo, relativePoint, x, y - LOOT_BUTTON_SHIFT)
    end

    -- the mover also carries the scale, it is there with loot under the mouse too; its position is unused then.
    -- it keeps the size of the frame with all buttons, whatever the frame does later
    RegisterMovableFrame(LootFrame, BUTTON_LAG_LOOT, "skins.lootFrame", "Blizzard", {LootFrame:GetSize()}, {GW.MoverOption.Scale})
    if GetCVar("lootUnderMouse") == "0" then
        local pos = GW.settings.skins.lootFrame.pos
        LootFrame:ClearAllPoints()
        LootFrame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.xOfs, pos.yOfs)
        hooksecurefunc("LootFrame_Show", function(self)
            LootFrame:ClearAllPoints()
            LootFrame:SetPoint("TOPLEFT", self.gwMover)
        end)
    end

    LootFrameCloseButton:ClearAllPoints()
    LootFrameCloseButton:SetPoint("RIGHT", GwLootFrameTitle.BGRIGHT, "RIGHT", -5, -2)
    LootFrameCloseButton:SetSize(20, 20)
    LootFrameCloseButton:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/window-close-button-normal.png")
    LootFrameCloseButton:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/window-close-button-hover.png")
    LootFrameCloseButton:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/window-close-button-hover.png")

    LootFrameNext:SetFont(UNIT_NAME_FONT, 12)
    LootFramePrev:SetFont(UNIT_NAME_FONT, 12)
    LootFrameNext:SetTextColor(255 / 255, 241 / 255, 209 / 255)
    LootFramePrev:SetTextColor(255 / 255, 241 / 255, 209 / 255)

    LootFrameDownButton:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowdown_up.png")
    LootFrameDownButton:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowdown_up.png")
    LootFrameDownButton:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowdown_up.png")

    LootFrameUpButton:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowup_down.png")
    LootFrameUpButton:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowup_down.png")
    LootFrameUpButton:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowup_down.png")

    for i = 1, LOOTFRAME_NUMBUTTONS do
        SkinLootRow(i)
    end
    GW.CreateLootAllButton()

    hooksecurefunc("LootFrame_UpdateButton", UpdateLootRow)
    hooksecurefunc("LootFrame_Update", function()
        local missingRows = LOOTFRAME_NUMBUTTONS - Clamp(LootFrame.numLootItems, 1, LOOTFRAME_NUMBUTTONS)
        LootFrame:SetHeight(fullHeight - missingRows * 41)
        GwLootFrameTitle.BG:SetHeight(fullHeight - missingRows * 41)
    end)
end
GW.LoadLootFrameSkin = LoadLootFrameSkin