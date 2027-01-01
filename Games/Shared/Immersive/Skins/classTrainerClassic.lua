---@class GW2
local GW = select(2, ...)

-- The trainer of the classic clients (Era, TBC, Wrath, Mists): blizzards list buttons as rows with icon and price,
-- leatrix plus keeps its own taller list with the detail pane; the modern clients keep classTrainer.lua
if GW.isModern then return end

local MENU_HOVER = "Interface/AddOns/GW2_UI/textures/character/menu-hover.png"
local ROWS, ROW_HEIGHT = 10, 36
local isList

local function SkinMoneyFrame(money)
    local name = money:GetName()
    for _, coin in ipairs({"Gold", "Silver", "Copper"}) do
        local text = _G[name .. coin .. "ButtonText"]
        if text then
            GW.StyleMoneyText(text, coin)
        end
    end
end

local headerFont = CreateFont("GwClassTrainerHeaderFont")
headerFont:CopyFontObject(GameFontNormal)
headerFont:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())

local function GetMissingRequirements(index)
    local missing = {}
    local level = GetTrainerServiceLevelReq(index)
    if level and level > UnitLevel("player") then
        tinsert(missing, format(UNIT_LEVEL_TEMPLATE, level))
    end
    local skill, rank, hasSkill = GetTrainerServiceSkillReq(index)
    if skill and not hasSkill then
        tinsert(missing, format("%s (%d)", skill, rank))
    end
    for i = 1, GetTrainerServiceNumAbilityReq(index) do
        local ability, hasAbility = GetTrainerServiceAbilityReq(index, i)
        if ability and not hasAbility then
            tinsert(missing, ability)
        end
    end
    return #missing > 0 and GW.Colors.SkinColors.Negative:WrapTextInColorCode(REQUIRES_LABEL .. " " .. table.concat(missing, ", ")) or nil
end

local function ShowRowTooltip(row)
    if row.gwButton:IsShown() then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetTrainerService(row:GetID())
        if row.gwDetails:IsTruncated() then
            local r, g, b = GW.Colors.SkinColors.SubText:GetRGB()
            GameTooltip:AddLine(row.gwDetails:GetText(), r, g, b, true)
        end
        GameTooltip:Show()
    else
        GameTooltip:Hide()
    end
end

local function SkinRow(row)
    row:SetHeight(ROW_HEIGHT)
    row.gwButton = CreateFrame("Frame", nil, row)
    row.gwIcon = row.gwButton:CreateTexture(nil, "ARTWORK")
    row.gwIcon:SetAllPoints()
    GW.HandleIcon(row.gwIcon, true, GW.BackdropTemplates.ColorableBorderOnly)
    row.gwIcon.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.IconBorder:GetRGBA())
    row.gwName = row:CreateFontString(nil, "ARTWORK")
    GW.SkinItemRow(row, row.gwButton, row.gwName)
    row.gwQuality:Hide()
    row.gwDetails:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())

    row.gwPrice = row:CreateFontString(nil, "ARTWORK")
    row.gwPrice:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    row.gwName:SetPoint("RIGHT", row.gwPrice, "LEFT", -6, 0)

    row:HookScript("OnEnter", ShowRowTooltip)
    row:HookScript("OnLeave", GameTooltip_Hide)
    row:HookScript("OnClick", function() HandleModifiedItemClick(GetTrainerServiceItemLink(row:GetID())) end)
end

local function UpdateRow(row)
    local index = row:GetID()
    local name, rank, serviceType = GetTrainerServiceInfo(index)
    local isHeader, isAvailable = serviceType == "header", serviceType == "available"
    _G[row:GetName() .. "Text"]:SetText("")
    _G[row:GetName() .. "SubText"]:Hide()

    row.gwStripe:SetShown(index % 2 == 1)
    row.gwButton:SetShown(not isHeader)
    row.gwName:SetText(name or UNKNOWN)
    row.gwName:SetTextColor((isHeader and GW.Colors.TextColors.LightHeader or isAvailable and GW.Colors.FallbackWhite or GW.Colors.SkinColors.Disabled):GetRGB())

    local details, price = {}, ""
    if not isHeader then
        row.gwIcon:SetTexture(GetTrainerServiceIcon(index))
        row.gwIcon:SetDesaturated(not isAvailable)
        row.gwIcon:SetVertexColor((isAvailable and GW.Colors.FallbackWhite or GW.Colors.SkinColors.Disabled):GetRGB())
        if rank and rank ~= "" then
            tinsert(details, rank)
        end
        if serviceType == "used" then
            tinsert(details, ITEM_SPELL_KNOWN)
        else
            tinsert(details, GetMissingRequirements(index))
            local cost = GetTrainerServiceCost(index)
            price = cost > 0 and GW.FormatPrice(cost) or ""
        end
    end
    row.gwDetails:SetText(table.concat(details, ", "))
    row.gwPrice:SetText(price)
    local y = #details > 0 and 7 or 0
    row.gwName:SetPoint("LEFT", row, "LEFT", isHeader and 24 or 44, y)
    row.gwPrice:SetPoint("RIGHT", -6, y)

    if GetTrainerSelectionIndex() == index then
        ClassTrainerSkillHighlightFrame:SetPoint("BOTTOMRIGHT", row)
    end
    if row.gwHover:IsShown() then
        ShowRowTooltip(row)
    end
end

-- leatrix plus adds rows for its taller trainer, every update looks for new ones
local skinnedRows = {}
local function SkinRows()
    local i = 1
    while _G["ClassTrainerSkill" .. i] do
        local row = _G["ClassTrainerSkill" .. i]
        if not skinnedRows[row] then
            skinnedRows[row] = true
            GW.HookClassicCollapseTexture(row)
            _G["ClassTrainerSkill" .. i .. "Highlight"]:SetAlpha(0)
            if isList then
                SkinRow(row)
            else
                GW.AddListItemChildHoverTexture(row)
            end
        end
        if row:IsShown() then
            if isList then
                UpdateRow(row)
            elseif select(3, GetTrainerServiceInfo(row:GetID())) == "header" then
                -- blizzard gives the headers its yellow font on every update
                row:SetNormalFontObject(headerFont)
            end
        end
        i = i + 1
    end
end

local function SkinTrainAllButton()
    local button = _G.LeaPlusGlobalTrainAllButton
    if button then
        button:GwSkinButton(false, true)
    end
end

local function UpdateSkillIcon()
    local texture = ClassTrainerSkillIcon:GetNormalTexture()
    if texture then
        texture:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    end
end

-- the rows tell what the detail pane did, the tooltip has the description
local function LayoutList(frame, listBg)
    _G.CLASS_TRAINER_SKILL_HEIGHT = ROW_HEIGHT
    hooksecurefunc("ClassTrainer_SetToClassTrainer", function() _G.CLASS_TRAINER_SKILLS_DISPLAYED = ROWS end)
    frame:SetHeight(555)
    ClassTrainerGreetingText:Hide()
    ClassTrainerDetailScrollFrame:Hide()
    ClassTrainerCancelButton:Hide()

    ClassTrainerExpandButtonFrame:SetPoint("TOPLEFT", 15, -49)
    frame.FilterDropdown:SetPoint("TOPRIGHT", -40, -50)
    ClassTrainerSkill1:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -82)
    ClassTrainerListScrollFrame:ClearAllPoints()
    ClassTrainerListScrollFrame:SetPoint("TOPLEFT", ClassTrainerSkill1)
    ClassTrainerListScrollFrame:SetPoint("BOTTOMRIGHT", ClassTrainerSkill1, "TOPLEFT", 299, -ROWS * ROW_HEIGHT)
    listBg:SetPoint("TOPLEFT", ClassTrainerSkill1, "TOPLEFT", -3, 3)
    listBg:SetPoint("BOTTOMRIGHT", ClassTrainerListScrollFrame, "BOTTOMRIGHT", 27, -3)
    ClassTrainerTrainButton:ClearAllPoints()
    ClassTrainerTrainButton:SetPoint("BOTTOMRIGHT", -42, 83)

    frame:RegisterEvent("PLAYER_MONEY")
    frame:HookScript("OnEvent", function(_, event)
        if event == "PLAYER_MONEY" and frame:IsVisible() then
            ClassTrainerFrame_Update()
        end
    end)
end

local function ApplyClassTrainerSkin()
    local frame = ClassTrainerFrame
    isList = not (_G.LeaPlusDB and _G.LeaPlusDB.EnhanceTrainers == "On")
    frame:GwStripTextures()
    ClassTrainerFramePortrait:Hide()
    ClassTrainerExpandButtonFrame:GwStripTextures()

    -- the old window draws a frame in its art, our window covers what lies inside it
    GW.CreateFrameHeaderWithBody(frame, ClassTrainerNameText, nil, nil, nil, nil, true)
    frame.gwHeader:ClearAllPoints()
    frame.gwHeader:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 10, -43)
    frame.gwHeader:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -34, -43)
    frame.tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -34, 75)
    ClassTrainerNameText:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader, nil, 2)
    ClassTrainerNameText:SetJustifyH("LEFT")
    frame.gwHeader.windowIcon:SetSize(48, 48)
    frame.gwHeader.windowIcon:ClearAllPoints()
    frame.gwHeader.windowIcon:SetPoint("CENTER", frame.gwHeader, "BOTTOMLEFT", 30, 19)
    frame:HookScript("OnShow", function(self)
        GW.SetHeaderPortrait(self.gwHeader, UnitExists("npc") and "npc" or "player")
        SkinTrainAllButton()
    end)

    ClassTrainerGreetingText:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    ClassTrainerGreetingText:ClearAllPoints()
    ClassTrainerGreetingText:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -52)
    ClassTrainerGreetingText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -40, -52)
    ClassTrainerGreetingText:SetHeight(26)
    ClassTrainerGreetingText:SetWordWrap(true)
    ClassTrainerGreetingText:SetMaxLines(2)

    ClassTrainerFrameCloseButton:GwSkinButton(true)
    ClassTrainerFrameCloseButton:SetSize(20, 20)
    ClassTrainerFrameCloseButton:ClearAllPoints()
    ClassTrainerFrameCloseButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -39, -16)
    ClassTrainerTrainButton:GwSkinButton(false, true)
    ClassTrainerCancelButton:GwSkinButton(false, true)
    if frame.FilterDropdown then
        frame.FilterDropdown:GwHandleDropDownBox(nil, true, nil, 100)
        frame.FilterDropdown:GwNudgePoint(0, -4)
    end

    -- list and details: our scroll bars, our arrows on the headers, our hover and selection
    for _, scrollFrame in ipairs({ClassTrainerListScrollFrame, ClassTrainerDetailScrollFrame}) do
        scrollFrame:GwStripTextures()
        _G[scrollFrame:GetName() .. "ScrollBar"]:GwSkinScrollBar()
        scrollFrame:GwSkinScrollFrame()
    end
    ScrollFrame_OnScrollRangeChanged(ClassTrainerDetailScrollFrame)
    -- the list bg also holds the collapse all row and the filter, the rows keep some space to its edge
    local listBg = GW.CreateDetailsBackgroundTexture(frame)
    listBg:SetPoint("TOPLEFT", ClassTrainerExpandButtonFrame, "TOPLEFT", 0, 0)
    listBg:SetPoint("BOTTOMRIGHT", ClassTrainerListScrollFrame, "BOTTOMRIGHT", 24, -4)
    if isList then
        LayoutList(frame, listBg)
    else
        local detailBg = GW.CreateDetailsBackgroundTexture(frame)
        detailBg:SetPoint("TOPLEFT", listBg, "BOTTOMLEFT", 0, -4)
        detailBg:SetPoint("BOTTOMRIGHT", ClassTrainerDetailScrollFrame, "BOTTOMRIGHT", 24, -4)
    end
    SkinRows()
    hooksecurefunc("ClassTrainerFrame_Update", SkinRows)
    ClassTrainerSkillHighlight:SetTexture(MENU_HOVER)

    GW.HookClassicCollapseTexture(ClassTrainerCollapseAllButton)
    -- blizzard disables it while the trainer has nothing to show
    ClassTrainerCollapseAllButton:SetDisabledTexture("Interface/AddOns/GW2_UI/Textures/uistuff/arrow_right.png")
    ClassTrainerCollapseAllButton:GetDisabledTexture():SetDesaturated(true)
    ClassTrainerCollapseAllButton:GetDisabledTexture():SetSize(16, 16)
    ClassTrainerCollapseAllButton:ClearHighlightTexture()
    ClassTrainerCollapseAllButton:GetFontString():GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    ClassTrainerCollapseAllButton:GetFontString():GwLockTextColor(GW.Colors.TextColors.LightHeader:GetRGB())

    ClassTrainerSkillIcon:GwStripTextures()
    ClassTrainerSkillIcon:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder, true)
    ClassTrainerSkillIcon.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.IconBorder:GetRGBA())
    hooksecurefunc("ClassTrainer_SetSelection", UpdateSkillIcon)
    ClassTrainerSkillName:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    ClassTrainerSkillName:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    ClassTrainerCostLabel:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    ClassTrainerSkillDescription:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    SkinMoneyFrame(ClassTrainerDetailMoneyFrame)
    SkinMoneyFrame(ClassTrainerMoneyFrame)
end

local function LoadClassTrainerSkin()
    if not GW.settings.skins.classTrainer.enabled then return end
    GW.RegisterLoadHook(ApplyClassTrainerSkin, "Blizzard_TrainerUI", ClassTrainerFrame)
end
GW.LoadClassTrainerSkin = LoadClassTrainerSkin
