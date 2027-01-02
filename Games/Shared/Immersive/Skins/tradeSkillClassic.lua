---@class GW2
local GW = select(2, ...)

-- The professions of the classic clients (Era, TBC, Wrath, Mists): blizzards list buttons as rows on the left,
-- its detail pane on the right
if GW.isModern then return end

local ROWS, ROW_HEIGHT = 12, 36
local EXTRA_WIDTH, EXTRA_HEIGHT = 333, 85

local function IsHeader(skillType)
    return skillType == "header" or skillType == "subheader"
end

-- enchantments have a spell link
local function GetItemLink(index)
    local link = GetTradeSkillItemLink(index)
    return link and strfind(link, "item:", 1, true) and link or nil
end

local function GetMissingReagents(index)
    local missing = {}
    for i = 1, GetTradeSkillNumReagents(index) do
        local name, _, needed, owned = GetTradeSkillReagentInfo(index, i)
        if name and owned < needed then
            tinsert(missing, name)
        end
    end
    return #missing > 0 and GW.Colors.SkinColors.Negative:WrapTextInColorCode(format(SPELL_FAILED_REAGENTS, table.concat(missing, ", "))) or nil
end

local function SkinRankBar(bar)
    bar:GwStripTextures()
    bar:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/uistuff/white.png")
    bar:SetStatusBarColor(GW.Colors.Accent:GetRGB())
    local track = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
    track:SetAllPoints()
    track:SetColorTexture(GW.Colors.SkinColors.StatusBarTrack:GetRGBA())
end

local function UpdateRow(row)
    local index = row:GetID()
    local name, skillType, numAvailable, _, _, _, indent = GetTradeSkillInfo(index)
    if not name then return end
    local isHeader = IsHeader(skillType)
    for _, suffix in ipairs({"Text", "Count"}) do
        local text = _G[row:GetName() .. suffix]
        if text then
            text:SetText("")
        end
    end

    row.gwStripe:SetShown(index % 2 == 1)
    row.gwButton:SetShown(not isHeader)
    row.gwQuality:SetShown(not isHeader)
    if isHeader then
        row.gwName:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
        GW.SetButtonRowTexts(row, name, "", "", (indent or 0) > 0 and 44 or 24)
        return
    end

    local missing = not IsTradeSkillLinked() and GetMissingReagents(index)
    local color = _G.TradeSkillTypeColor[skillType]
    if color then
        row.gwQuality:SetVertexColor(color.r, color.g, color.b)
    end
    if ENABLE_COLORBLIND_MODE == "1" and _G.TradeSkillTypePrefix then
        name = strtrim(_G.TradeSkillTypePrefix[skillType] .. name)
    end
    row.gwIcon:SetTexture(GetTradeSkillIcon(index))
    row.gwIcon:SetDesaturated(missing and true or false)
    row.gwName:SetTextColor((missing and GW.Colors.SkinColors.Disabled or GW.Colors.FallbackWhite):GetRGB())
    GW.SetButtonRowTexts(row, name, missing or GW.GetItemRowDetails(GetItemLink(index)), numAvailable > 0 and numAvailable or "")

    if GetTradeSkillSelectionIndex() == index then
        TradeSkillHighlightFrame:SetPoint("BOTTOMRIGHT", row)
    end
end

local function UpdateRows()
    for i = 1, ROWS do
        local row = _G["TradeSkillSkill" .. i]
        if row:IsShown() then
            UpdateRow(row)
        end
    end
end

local function UpdateDetails()
    local index = GetTradeSkillSelectionIndex()
    local _, skillType = GetTradeSkillInfo(index)
    if not skillType or IsHeader(skillType) then return end

    local _, rank, maxRank = GetTradeSkillLine()
    TradeSkillRankFrame:SetStatusBarColor((rank >= maxRank and GW.Colors.SkinColors.TalentGold or GW.Colors.Accent):GetRGB())
    TradeSkillHighlight:SetVertexColor(GW.Colors.FallbackWhite:GetRGB())

    local icon = TradeSkillSkillIcon:GetNormalTexture()
    if icon then
        icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    end
    GW.ColorByQuality(GetItemLink(index), TradeSkillSkillName, TradeSkillSkillIcon.backdrop)

    for i = 1, GetTradeSkillNumReagents(index) do
        local name, _, needed, owned = GetTradeSkillReagentInfo(index, i)
        if name then
            local count = _G["TradeSkillReagent" .. i].gwValue
            count:SetText(owned .. " / " .. needed)
            count:SetTextColor((owned >= needed and GW.Colors.SkinColors.Positive or GW.Colors.SkinColors.Negative):GetRGB())
        end
    end
end

local function SkinHeader(frame)
    local header = frame.gwHeader
    header.windowIcon:ClearAllPoints()
    header.windowIcon:SetPoint("CENTER", header, "BOTTOMLEFT", 24, 30)
    TradeSkillFrameTitleText:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 64, 18)
    if TradeSkillLinkButton then
        TradeSkillLinkButton:SetFrameLevel(header:GetFrameLevel() + 1)
    end

    SkinRankBar(TradeSkillRankFrame)
    _G.TradeSkillRankFrameBorder:Hide()
    TradeSkillRankFrame:SetFrameLevel(header:GetFrameLevel() + 1)
    TradeSkillRankFrame:ClearAllPoints()
    TradeSkillRankFrame:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 64, 8)
    TradeSkillRankFrame:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -40, 8)
    TradeSkillRankFrame:SetHeight(5)
    if _G.TradeSkillRankFrameSkillName then
        _G.TradeSkillRankFrameSkillName:Hide()
    end
    local rank = _G.TradeSkillRankFrameSkillRank
    rank:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
    rank:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    rank:SetJustifyH("RIGHT")
    rank:SetSize(128, 16)
    rank:ClearAllPoints()
    rank:SetPoint("BOTTOMRIGHT", TradeSkillRankFrame, "TOPRIGHT", 0, 4)
end

-- one line above both panes, every client has other filters
local function SkinFilters(frame)
    TradeSkillExpandButtonFrame:GwStripTextures()
    TradeSkillExpandButtonFrame:SetPoint("TOPLEFT", 15, -49)
    GW.SkinClassicCollapseAllButton(TradeSkillCollapseAllButton)

    local left = TradeSkillCollapseAllButton
    for _, key in ipairs({"SubClassDropdown", "InvSlotDropdown", "FilterDropdown"}) do
        local dropdown = frame[key]
        if dropdown then
            dropdown:GwHandleDropDownBox(nil, true, nil, 130)
            dropdown:ClearAllPoints()
            dropdown:SetPoint("LEFT", left, "RIGHT", 6, 0)
            left = dropdown
        end
    end

    local checkButton = TradeSkillFrameAvailableFilterCheckButton
    if checkButton then
        checkButton:GwSkinCheckButton(false, 15)
        checkButton:ClearAllPoints()
        checkButton:SetPoint("LEFT", left, "RIGHT", 8, 0)
        _G.TradeSkillFrameAvailableFilterCheckButtonText:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    end

    local search = TradeSearchInputBox or _G.TradeSkillFrameEditBox or _G.TradeSkillFrameSearchBox
    if search then
        -- blizzard writes its hint as text into the box, ours lies behind it
        search:SetScript("OnShow", function(self) self:SetText("") end)
        search:SetScript("OnEditFocusGained", nil)
        search:SetScript("OnEditFocusLost", nil)
        search.searchIcon = _G.TradeSkillFrameSearchBoxSearchIcon
        GW.SkinEditBox(search, {search = true})
        search:SetSize(150, 22)
        search:ClearAllPoints()
        search:SetPoint("RIGHT", frame, "TOPRIGHT", -40, -62)
    end
end

local function SkinList(frame)
    _G.TRADE_SKILLS_DISPLAYED = ROWS
    _G.TRADE_SKILL_HEIGHT = ROW_HEIGHT
    for i = 1, ROWS do
        local name = "TradeSkillSkill" .. i
        local row = _G[name]
        if not row then
            row = CreateFrame("Button", name, frame, "TradeSkillSkillButtonTemplate")
            row:SetPoint("TOPLEFT", _G["TradeSkillSkill" .. i - 1], "BOTTOMLEFT")
        end
        row:SetHeight(ROW_HEIGHT)
        GW.HookClassicCollapseTexture(row)
        _G[name .. "Highlight"]:SetAlpha(0)
        GW.SkinButtonRow(row, "SetTradeSkillItem")
        if row.skillup then
            row.skillup:SetPoint("RIGHT", -2, -7)
            row.gwDetails:SetPoint("RIGHT", row.skillup, "LEFT", -4, 0)
            SkinRankBar(row.SubSkillRankBar)
            row.SubSkillRankBar:SetPoint("RIGHT", -6, 0)
        end
    end
    TradeSkillSkill1:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -82)

    TradeSkillListScrollFrame:ClearAllPoints()
    TradeSkillListScrollFrame:SetPoint("TOPLEFT", TradeSkillSkill1)
    TradeSkillListScrollFrame:SetPoint("BOTTOMRIGHT", TradeSkillSkill1, "TOPLEFT", 299, -ROWS * ROW_HEIGHT)
    TradeSkillHighlight:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")

    local listBg = GW.CreateDetailsBackgroundTexture(frame)
    listBg:SetPoint("TOPLEFT", TradeSkillSkill1, "TOPLEFT", -3, 3)
    listBg:SetPoint("BOTTOMRIGHT", TradeSkillListScrollFrame, "BOTTOMRIGHT", 27, -3)
end

local function SkinDetails(frame)
    TradeSkillDetailScrollFrame:ClearAllPoints()
    TradeSkillDetailScrollFrame:SetPoint("TOPLEFT", 353, -84)
    TradeSkillDetailScrollFrame:SetSize(297, 394)
    TradeSkillDetailScrollChildFrame:GwStripTextures()
    local detailBg = GW.CreateDetailsBackgroundTexture(frame)
    detailBg:SetPoint("TOPLEFT", TradeSkillDetailScrollFrame, "TOPLEFT", -5, 5)
    detailBg:SetPoint("BOTTOMRIGHT", TradeSkillDetailScrollFrame, "BOTTOMRIGHT", 27, -5)

    TradeSkillSkillIcon:GwStripTextures()
    TradeSkillSkillIcon:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder, true)
    TradeSkillSkillName:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    TradeSkillReagentLabel:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    TradeSkillReagentLabel:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    for _, name in ipairs({"RequirementLabel", "RequirementText", "SkillCooldown", "Description"}) do
        local text = _G["TradeSkill" .. name]
        if text then
            text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        end
    end

    for i = 1, MAX_TRADE_SKILL_REAGENTS do
        local name = "TradeSkillReagent" .. i
        local reagent = _G[name]
        _G[name .. "NameFrame"]:Hide()
        reagent:SetSize(290, ROW_HEIGHT)
        if i > 1 then
            reagent:ClearAllPoints()
            reagent:SetPoint("TOPLEFT", _G["TradeSkillReagent" .. i - 1], "BOTTOMLEFT")
        end
        GW.SkinButtonRow(reagent, nil, _G[name .. "IconTexture"], _G[name .. "Name"], _G[name .. "Count"])
        reagent.gwQuality:Hide()
        reagent.gwStripe:SetShown(i % 2 == 1)
        GW.SetButtonRowTexts(reagent, "", "", "")
    end
end

local function SkinButtons()
    TradeSkillCancelButton:Hide()
    for _, button in ipairs({TradeSkillCreateButton, TradeSkillCancelButton}) do
        button:ClearAllPoints()
        button:SetPoint("BOTTOMRIGHT", -42, 83)
    end
    TradeSkillCreateButton:GwSkinButton(false, true)
    TradeSkillCreateAllButton:GwSkinButton(false, true)
    GW.HandleNextPrevButton(TradeSkillDecrementButton, "left")
    GW.HandleNextPrevButton(TradeSkillIncrementButton, "right")
    GW.SkinEditBox(TradeSkillInputBox, {compact = true})
end

local function ApplyTradeSkillSkin()
    local frame = TradeSkillFrame
    SetUIPanelAttribute(frame, "width", UIPanelWindows.TradeSkillFrame.width + EXTRA_WIDTH)
    SetUIPanelAttribute(frame, "height", UIPanelWindows.TradeSkillFrame.height + EXTRA_HEIGHT)
    frame:SetSize(384 + EXTRA_WIDTH, 512 + EXTRA_HEIGHT)
    GW.SkinClassicListWindow(frame, TradeSkillFrameTitleText, "Interface/AddOns/GW2_UI/textures/character/professions-window-icon.png", TradeSkillFrameCloseButton)
    TradeSkillFramePortrait:Hide()
    -- WhatsTraining hides every other child while its own tab is open
    frame.TitleContainer = frame.gwHeader
    if TradeSkillFrameBottomLeftTexture then
        -- wrath and mists set this art again with every recipe
        TradeSkillFrameBottomLeftTexture:Hide()
        TradeSkillFrameBottomRightTexture:Hide()
    end

    SkinHeader(frame)
    SkinFilters(frame)
    SkinList(frame)
    SkinDetails(frame)
    SkinButtons()
    for _, scrollFrame in ipairs({TradeSkillListScrollFrame, TradeSkillDetailScrollFrame}) do
        scrollFrame:GwStripTextures()
        _G[scrollFrame:GetName() .. "ScrollBar"]:GwSkinScrollBar()
        scrollFrame:GwSkinScrollFrame()
    end
    GW.HideScrollBarWhenUnneeded(TradeSkillDetailScrollFrame)

    hooksecurefunc("TradeSkillFrame_Update", UpdateRows)
    hooksecurefunc("TradeSkillFrame_SetSelection", UpdateDetails)
end

local function LoadTradeSkillSkin()
    if not GW.settings.skins.tradeSkill.enabled then return end
    GW.RegisterLoadHook(ApplyTradeSkillSkin, "Blizzard_TradeSkillUI", TradeSkillFrame)
end
GW.LoadTradeSkillSkin = LoadTradeSkillSkin
