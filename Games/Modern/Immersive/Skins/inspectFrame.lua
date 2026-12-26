---@class GW2
local GW = select(2, ...)

--[[
    Inspect window of the modern clients. Both build it with three tabs (character, pvp, guild);
    forever (camelot) has its own pvp panel (rank ring instead of ratings), talents and view button
    on the paperdoll frame itself, slots with a border art frame, and the tab switching done by side
    "mode tabs" while the bottom tabs ship hidden. Everything one client may lack is checked before
    it is touched; on camelot the side tabs are hidden and the bottom tabs brought back, blizzards
    tab code (InspectFrameTab_OnClick, PanelTemplates_*) drives them on both.
]]

local function SkinPvpTalents(slot)
    local icon = slot.Texture
    slot:GwStripTextures()
    slot.Border:Hide()

    GW.HandleIcon(icon, true)
    icon.backdrop:SetFrameLevel(2)
end

-- gw2 paperdoll background behind the model instead of blizzards class artwork corners and borders
local function SkinModel()
    for _, corner in pairs({"TopLeft", "TopRight", "BotLeft", "BotRight"}) do
        local bg = _G["InspectModelFrameBackground" .. corner]
        if bg then
            bg:SetAlpha(0)
        end
    end
    if InspectModelFrame.BackgroundOverlay then
        InspectModelFrame.BackgroundOverlay:SetAlpha(0)
    end
    for _, border in pairs({"TopLeft", "TopRight", "Top", "Left", "Right", "BottomLeft", "BottomRight", "Bottom", "Bottom2"}) do
        local texture = _G["InspectModelFrameBorder" .. border]
        if texture then
            texture:GwKill()
        end
    end

    InspectModelFrame.gwBackground = InspectModelFrame:CreateTexture(nil, "BACKGROUND", nil, -8)
    InspectModelFrame.gwBackground:SetTexture("Interface/AddOns/GW2_UI/textures/character/paperdollbg.png")
    InspectModelFrame.gwBackground:SetAllPoints()
    InspectModelFrame:GwCreateBackdrop("Transparent")
    if InspectModelFrame.controlFrame then
        GW.HandleModelControlFrame(InspectModelFrame.controlFrame)
    end

    InspectLevelText:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    InspectTitleText:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    InspectGuildText:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
end

local function SkinSlots()
    for _, slot in pairs({InspectPaperDollItemsFrame:GetChildren()}) do
        -- the talents button is a child as well on retail; a plain return here used to abort the whole skin
        if (slot:IsObjectType("Button") or slot:IsObjectType("ItemButton")) and slot.icon then
            GW.HandleIcon(slot.icon, true, GW.BackdropTemplates.DefaultWithColorableBorder)
            slot.icon.backdrop:SetFrameLevel(slot:GetFrameLevel())
            slot.icon:GwSetInside()
            slot:GwStripTextures()
            -- the camelot slot art sits on a child frame of its own
            if slot.BorderFrame then
                slot.BorderFrame:GwStripTextures()
            end
            if GW.HandleIconBorder then
                GW.HandleIconBorder(slot.IconBorder, slot.icon.backdrop, GW.Colors.SkinColors.IconBorder)
            end

            -- item level like on our own character window slots; the icon backdrop is a child frame of
            -- the slot and would draw over a font string on the slot itself, so the text gets its own
            -- frame above it
            slot.gwTextOverlay = CreateFrame("Frame", nil, slot)
            slot.gwTextOverlay:SetAllPoints()
            slot.gwTextOverlay:SetFrameLevel(slot:GetFrameLevel() + 3)
            slot.itemlevel = slot.gwTextOverlay:CreateFontString(nil, "OVERLAY")
            slot.itemlevel:SetSize(100, 10)
            slot.itemlevel:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", 1, 2)
            slot.itemlevel:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
            slot.itemlevel:SetJustifyH("LEFT")
            slot.itemlevel:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "THINOUTLINE")

            GW.PaperDollEquipment.CreateItemSetGlow(slot, slot:GetWidth(), InspectPaperDollFrame)
            slot:StopSetIndicatorAnimation()
        end
    end

    -- blizzard refreshes each slot here once the inspect data arrived
    hooksecurefunc("InspectPaperDollItemSlotButton_Update", function(button)
        if not button.itemlevel then return end
        local unit = InspectFrame.unit
        local itemLink = unit and GetInventoryItemLink(unit, button:GetID())
        button.gwSetLink = itemLink
        if itemLink then
            local quality = GetInventoryItemQuality(unit, button:GetID())
            GW.SetItemLevel(button, quality, itemLink)
            GW.PaperDollEquipment.SetItemButtonQuality(button, quality)
            GW.ContinueOnItemLoad(Item:CreateFromItemLink(itemLink), function()
                if button.gwSetLink ~= itemLink then return end
                if button:IsVisible() and GW.settings.windows.character.itemInfo and GW.PaperDollEquipment.IsSetItem(itemLink) then
                    button:StartSetIndicatorAnimation()
                else
                    button:StopSetIndicatorAnimation()
                end
            end)
        else
            button.itemlevel:SetText("")
            button.__gwLastItemLink = nil
            button:StopSetIndicatorAnimation()
        end
    end)
end

-- one rating row: bracket name as header, rating and record in one line below
local function SkinPvpStatRow(row, previous, width, index)
    row:SetSize(width, 44)
    row:ClearAllPoints()
    if previous then
        row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -4)
    else
        row:SetPoint("TOPLEFT", InspectPVPFrame, "TOPLEFT", 20, -150)
    end
    row:GwCreateBackdrop("Transparent")
    -- zebra like the other gw2 lists
    row.gwZebra = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.gwZebra:SetAllPoints()
    row.gwZebra:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.03 or 0.07)

    row.BGType:ClearAllPoints()
    row.BGType:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -6)
    row.BGType:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Small)
    row.BGType:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())

    row.RatingLabel:ClearAllPoints()
    row.RatingLabel:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 10, 7)
    row.Rating:ClearAllPoints()
    row.Rating:SetPoint("LEFT", row.RatingLabel, "RIGHT", 4, 0)
    row.RecordLabel:ClearAllPoints()
    row.RecordLabel:SetPoint("LEFT", row.Rating, "RIGHT", 18, 0)
    row.Record:ClearAllPoints()
    row.Record:SetPoint("LEFT", row.RecordLabel, "RIGHT", 4, 0)
    for _, text in pairs({row.RatingLabel, row.Rating, row.RecordLabel, row.Record}) do
        text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    end
    row.RatingLabel:SetTextColor(0.7, 0.7, 0.7)
    row.RecordLabel:SetTextColor(0.7, 0.7, 0.7)
end

-- camelot: rank ring with season, rank and kills as text, blizzards ring art stays
local function SkinCamelotPvpFrame()
    local info = InspectPVPFrame.MainInfoFrame
    info.CurrentSeasonField:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    info.CurrentSeasonField:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    info.CurrentRankField:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Header)
    info.CurrentRankField:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    info.CurrentRankField:ClearAllPoints()
    info.CurrentRankField:SetPoint("TOP", info.CurrentSeasonField, "BOTTOM", 0, -4)
    info.HonorableKillsField:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    info.HonorableKillsField:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    for _, text in pairs({info.CurrentRankProgressField, info.LifetimeHKsField, info.TodayHKsField}) do
        text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        text:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
    end
end

local function SkinPvpFrame(frameWidth)
    local pvp = InspectPVPFrame
    pvp.BG:GwKill()
    pvp.SmallWreath:SetAlpha(0) -- would sit under the gw2 header portrait

    pvp.HKs:ClearAllPoints()
    pvp.HKs:SetPoint("TOP", pvp, "TOP", 0, -34)
    pvp.HKs:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    pvp.HKs:SetTextColor(0.8, 0.8, 0.8)

    pvp.HonorLevel:ClearAllPoints()
    pvp.HonorLevel:SetPoint("TOP", pvp, "TOP", 0, -56)
    pvp.HonorLevel:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Header)
    pvp.HonorLevel:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())

    -- pvp talents as a centered row below the honor level
    for i = 1, 3 do
        local slot = pvp["TalentSlot" .. i]
        SkinPvpTalents(slot)
        slot:ClearAllPoints()
        slot:SetPoint("TOP", pvp, "TOP", (i - 2) * 48, -90)
    end

    local previous
    local index = 0
    for _, row in ipairs({ pvp.RatedBG, pvp.Arena2v2, pvp.Arena3v3, pvp.RatedSoloShuffle, pvp.RatedBGBlitz }) do
        if row then
            index = index + 1
            SkinPvpStatRow(row, previous, frameWidth - 40, index)
            previous = row
        end
    end

    -- blizzard never hides the talent slots, only the talent texture inside; without any talent the
    -- row would stay as an empty gap, so fade empty slots and pull the rating rows up
    hooksecurefunc("InspectPVPFrame_Update", function()
        local hasTalent = false
        for _, slot in ipairs(pvp.Slots) do
            local shown = slot.Texture and slot.Texture:IsShown()
            slot:SetAlpha(shown and 1 or 0)
            hasTalent = hasTalent or shown
        end
        pvp.RatedBG:SetPoint("TOPLEFT", pvp, "TOPLEFT", 20, hasTalent and -150 or -100)
    end)
end

local function SkinGuildFrame()
    if InspectGuildFrameBG then
        InspectGuildFrameBG:GwKill()
    end
    local guild = InspectGuildFrame
    if guild.guildName then
        guild.guildName:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader)
        guild.guildName:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    end
    for _, key in pairs({"guildRealmName", "guildLevel", "guildNumMembers"}) do
        if guild[key] then
            guild[key]:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
            guild[key]:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
        end
    end
    hooksecurefunc("InspectGuildFrame_Update", function()
        local faction = InspectFrame.unit and UnitFactionGroup(InspectFrame.unit)
        guild.guildLevel:SetTextColor((GW.NotSecretValue(faction) and GW.Colors.FactionColors[faction] or GW.Colors.FallbackWhite):GetRGB())
    end)
end

-- camelot additionally ships side mode tabs which go in favor of the bottom row
local function SkinTabs()
    if InspectFrame.ModeTabs then
        InspectFrame.ModeTabs:Hide()
        InspectFrame.ModeTabs.Show = GW.NoOp
    end
    if InspectFrame.TabIndicators then
        InspectFrame.TabIndicators:Hide()
    end

    local index, previous = 1, nil
    while _G["InspectFrameTab" .. index] do
        local tab = _G["InspectFrameTab" .. index]
        GW.HandleTabs(tab)
        tab:SetSize(80, 24)
        tab:ClearAllPoints()
        if previous then
            tab:SetPoint("LEFT", previous, "RIGHT", 0, 0)
        else
            tab:SetPoint("TOPLEFT", InspectFrame, "BOTTOMLEFT", 0, 2)
        end
        tab:Show()
        previous = tab
        index = index + 1
    end

    hooksecurefunc("PanelTemplates_SelectTab", function(tab)
        if tab:GetParent() ~= InspectFrame then return end
        local name = tab:GetName()
        local text = tab.Text or (name and _G[name .. "Text"])
        if text then
            text:SetPoint("CENTER", tab, "CENTER", (tab.deselectedTextX or 0), (tab.deselectedTextY or 2))
        end
    end)
end

-- the window has no mover of its own, dragging works on a strip above the header
local function MakeMovable()
    local mover = CreateFrame("Frame", nil, InspectFrame)
    mover:EnableMouse(true)
    mover:SetSize(InspectFrame:GetWidth(), 30)
    mover:SetPoint("BOTTOMLEFT", InspectFrame, "TOPLEFT", 0, -20)
    mover:SetPoint("BOTTOMRIGHT", InspectFrame, "TOPRIGHT", 0, 20)
    mover:RegisterForDrag("LeftButton")
    mover:SetScript("OnDragStart", function(self) self:GetParent():StartMoving() end)
    mover:SetScript("OnDragStop", function(self) self:GetParent():StopMovingOrSizing() end)

    InspectFrame:SetMovable(true)
    InspectFrame:SetClampedToScreen(true)
    InspectFrame.mover = mover
end

local function SkinInspectFrameOnLoad()
    if not GW.settings.skins.inspection.enabled then return end

    local w = InspectFrame:GetWidth()
    InspectFrame:GwStripTextures()
    InspectFrameCloseButton:GwSkinButton(true)
    InspectFrameCloseButton:SetSize(20, 20)
    InspectPaperDollFrame.ViewButton:GwSkinButton(false, true)
    -- the talents button hangs off the items frame on retail, off the paperdoll frame on camelot
    local talents = InspectPaperDollFrame.InspectTalents or InspectPaperDollItemsFrame.InspectTalents
    if talents then
        talents:GwSkinButton(false, true)
    end

    GW.CreateFrameHeaderWithBody(InspectFrame, InspectFrameTitleText, "Interface/AddOns/GW2_UI/textures/character/macro-window-icon.png", {InspectPaperDollItemsFrame}, nil, false, true)
    InspectFrame.gwHeader.windowIcon:SetSize(48, 48)
    InspectFrame.gwHeader.windowIcon:ClearAllPoints()
    InspectFrame.gwHeader.windowIcon:SetPoint("CENTER", InspectFrame.gwHeader, "BOTTOMLEFT", 6 + 24, 19)
    -- two line header next to the portrait: name on top, level and class below (blizzards level
    -- text wrapper moves up from the body, its tooltip comes along)
    InspectFrameTitleText:ClearAllPoints()
    InspectFrameTitleText:SetPoint("BOTTOMLEFT", InspectFrame.gwHeader, "BOTTOMLEFT", 64, 20)
    -- anchored at its top: the wrapper is a resize layout frame whose height is only known after the
    -- first text update, and the text hangs from its top edge
    InspectPaperDollFrame.LevelTextWrapper:ClearAllPoints()
    InspectPaperDollFrame.LevelTextWrapper:SetPoint("TOPLEFT", InspectFrame.gwHeader, "BOTTOMLEFT", 64, 17)
    InspectLevelText:SetJustifyH("LEFT")
    InspectFrame.gwHeader.BGLEFT:ClearAllPoints()
    InspectFrame.gwHeader.BGLEFT:SetPoint("BOTTOMLEFT", InspectFrame.gwHeader, "BOTTOMLEFT", 0, 0)
    InspectFrame.gwHeader.BGLEFT:SetPoint("TOPRIGHT", InspectFrame.gwHeader, "TOPRIGHT", 0, 0)
    InspectFrame.gwHeader.BGRIGHT:ClearAllPoints()
    InspectFrame.gwHeader.BGRIGHT:SetPoint("BOTTOMRIGHT", InspectFrame.gwHeader, "BOTTOMRIGHT", 0, 0)
    InspectFrame.gwHeader.BGRIGHT:SetPoint("TOPLEFT", InspectFrame.gwHeader, "TOPLEFT", 0, 0)
    InspectFrameTitleText:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Header)

    hooksecurefunc(InspectFrame, "SetPortraitToUnit", function(_, unit)
        GW.SetHeaderPortrait(InspectFrame.gwHeader, unit)
    end)
    InspectFramePortrait:Hide()

    MakeMovable()
    SkinTabs()
    SkinModel()
    SkinSlots()
    if InspectPVPFrame and InspectPVPFrame.MainInfoFrame then
        SkinCamelotPvpFrame()
    elseif InspectPVPFrame then
        SkinPvpFrame(w)
    end
    SkinGuildFrame()
end

local function LoadInspectFrameSkin()
    GW.RegisterLoadHook(SkinInspectFrameOnLoad, "Blizzard_InspectUI", InspectFrame)
end
GW.LoadInspectFrameSkin = LoadInspectFrameSkin
