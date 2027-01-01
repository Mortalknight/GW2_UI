---@class GW2
local GW = select(2, ...)
local RegisterMovableFrame = GW.RegisterMovableFrame

local WHITE = "Interface/AddOns/GW2_UI/textures/uistuff/white.png"

local function UpdateLootRow(row)
    row.IconQuestTexture:SetTexture("Interface/AddOns/GW2_UI/textures/icons/icon-quest.png")
    -- only coins, they have no quality
    if row.ignoreColorOverrides then
        row.NameFrame:SetVertexColor(GW.Colors.SkinColors.QuestGold:GetRGB())
        row.Text:SetVertexColor(GW.Colors.SkinColors.QuestGold:GetRGB())
    end
end

local function SkinLootRow(row)
    local item = row.Item
    local texture = item.icon:GetTexture()
    item:GwStripTextures()
    item.icon:SetTexture(texture)
    GW.HandleIcon(item.icon, true, GW.BackdropTemplates.DefaultWithColorableBorder)
    GW.HandleIconBorder(item.IconBorder, item.icon.backdrop)
    item.Count:ClearAllPoints()
    item.Count:SetPoint("RIGHT", row, "RIGHT", -6, 0)

    for _, key in ipairs({"BorderFrame", "PushedNameFrame", "QualityStripe", "QualityText"}) do
        if row[key] then
            row[key]:SetAlpha(0)
        end
    end

    -- blizzard colors it by quality
    row.NameFrame:SetTexture(WHITE)
    row.NameFrame:ClearAllPoints()
    row.NameFrame:SetPoint("TOPLEFT", 0, -3)
    row.NameFrame:SetPoint("BOTTOMLEFT", 0, 4)
    row.NameFrame:SetWidth(3)

    row.HighlightNameFrame:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
    row.HighlightNameFrame:SetTexCoord(0, 1, 0, 1)
    row.HighlightNameFrame:SetVertexColor(GW.Colors.SkinColors.ListHover:GetRGBA())
    row.HighlightNameFrame:SetBlendMode("BLEND")
    row.HighlightNameFrame:SetDrawLayer("BACKGROUND", -1)

    row.Text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    row.Text:ClearAllPoints()
    row.Text:SetPoint("LEFT", item, "RIGHT", 8, 0)
    row.Text:SetSize(125, 38)
    row.Text:SetJustifyV("MIDDLE")

    GW.StyleLootQuestIcon(row.IconQuestTexture, item)
    hooksecurefunc(row, "Init", UpdateLootRow)
    UpdateLootRow(row)
end

local function UpdateLootRows(self)
    for _, row in next, { self.ScrollTarget:GetChildren() } do
        if row.Item and not row.Item.icon.backdrop then
            SkinLootRow(row)
        end
    end
end

local function LoadLootFrameSkin()
    if not GW.settings.skins.lootFrame.enabled then return end

    LootFrame:GwStripTextures()
    if LootFrame.NineSlice then
        LootFrame.NineSlice:SetAlpha(0)
    end
    LootFrameBg:Hide()
    LootFrameTitleText:Hide()

    local GwLootFrameTitle = CreateFrame("Frame", nil, LootFrame, "GwLootFrameTitleTemp")
    GwLootFrameTitle:SetPoint("BOTTOMLEFT", LootFrame, "TOPLEFT", 0, -25)
    GwLootFrameTitle.headerString:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    GwLootFrameTitle.headerString:SetText(LOOT_NOUN)
    GwLootFrameTitle.headerString:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())

    local w = LootFrame:GetWidth()
    GwLootFrameTitle:SetWidth(w)
    GwLootFrameTitle.BGLEFT:SetWidth(w)
    GwLootFrameTitle.BGRIGHT:SetWidth(w)
    GwLootFrameTitle.headerString:SetWidth(w)

    if not LootFrame.SetBackdrop then
        Mixin(LootFrame, BackdropTemplateMixin)
        LootFrame:HookScript("OnSizeChanged", LootFrame.OnBackdropSizeChanged)
    end

    LootFrame:SetBackdrop({
        edgeFile = "",
        bgFile = "Interface/AddOns/GW2_UI/textures/bag/lootframebg.png",
        edgeSize = 1
    })

    -- the frame grows and shrinks with the loot, the mover keeps its full size like blizzards edit mode
    local maxHeight = LootFrame.GetPanelMaxHeight and LootFrame:GetPanelMaxHeight() or LootFrame:GetHeight()
    RegisterMovableFrame(LootFrame, BUTTON_LAG_LOOT, "skins.lootFrame", "Blizzard", {LootFrame:GetWidth(), maxHeight}, {GW.MoverOption.Scale})
    if not GetCVarBool("lootUnderMouse") then
        local pos = GW.settings.skins.lootFrame.pos
        LootFrame:ClearAllPoints()
        LootFrame:SetPoint(pos.point, nil, pos.relativePoint, pos.xOfs, pos.yOfs)
        hooksecurefunc(LootFrame, "SetPoint", function(_, _, holder)
            if holder ~= LootFrame.gwMover then
                LootFrame:ClearAllPoints()
                LootFrame:SetPoint("TOPLEFT", LootFrame.gwMover)
            end
        end)
    end

    LootFrame:GwKillEditMode()

    GW.HandleTrimScrollBar(LootFrame.ScrollBar)
    GW.HandleScrollControls(LootFrame)

    LootFrame.ClosePanelButton:ClearAllPoints()
    LootFrame.ClosePanelButton:SetPoint("RIGHT", GwLootFrameTitle.BGRIGHT, "RIGHT", -5, -2)
    LootFrame.ClosePanelButton:SetSize(20,20)
    LootFrame.ClosePanelButton:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/window-close-button-normal.png")
    LootFrame.ClosePanelButton:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/window-close-button-hover.png")
    LootFrame.ClosePanelButton:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/window-close-button-hover.png")

    hooksecurefunc(LootFrame.ScrollBox, "Update", UpdateLootRows)
    GW.CreateLootAllButton()
end
GW.LoadLootFrameSkin = LoadLootFrameSkin
