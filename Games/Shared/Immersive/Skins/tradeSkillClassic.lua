---@class GW2
local GW = select(2, ...)

-- The professions of the classic clients (Era, TBC, Wrath, Mists): blizzards list buttons as rows on the left,
-- its detail pane on the right. Era and TBC have a twin of the window for enchanting and the pet training,
-- its names and functions start with Craft instead of TradeSkill
if GW.isModern then return end

local ROWS, ROW_HEIGHT, MAX_REAGENTS = 12, 36, 8
local EXTRA_WIDTH, EXTRA_HEIGHT = 333, 85

local function Get(prefix, what, ...)
    return _G["Get" .. prefix .. what](...)
end

local function IsHeader(skillType)
    return skillType == "header" or skillType == "subheader"
end

local function GetInfo(prefix, index)
    if prefix == "Craft" then
        local name, rank, skillType, numAvailable, _, cost, level = GetCraftInfo(index)
        return name, skillType, numAvailable, 0, rank or "", cost or 0, level or 0
    end
    local name, skillType, numAvailable, _, _, _, indent = GetTradeSkillInfo(index)
    return name, skillType, numAvailable, indent or 0
end

-- enchantments have a spell link
local function GetItemLink(prefix, index)
    local link = Get(prefix, "ItemLink", index)
    return link and strfind(link, "item:", 1, true) and link or nil
end

local function GetMissingReagents(prefix, index)
    local missing = {}
    for i = 1, Get(prefix, "NumReagents", index) do
        local name, _, needed, owned = Get(prefix, "ReagentInfo", index, i)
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

local function GetPetAbilityTexts(rank, cost, level, isKnown)
    local details = {}
    if rank ~= "" then
        tinsert(details, rank)
    end
    local isLevelTooLow = level > UnitLevel("pet")
    if level > 0 then
        local text = format(UNIT_LEVEL_TEMPLATE, level)
        tinsert(details, isLevelTooLow and GW.Colors.SkinColors.Negative:WrapTextInColorCode(text) or text)
    end
    local total, spent = GetPetTrainingPoints()
    local isTooExpensive = not isKnown and cost > total - spent
    local value = cost > 0 and format(_G.TRAINER_LIST_TP, cost) or ""
    return table.concat(details, ", "), isTooExpensive and GW.Colors.SkinColors.Negative:WrapTextInColorCode(value) or value, isKnown or isLevelTooLow or isTooExpensive
end

local function UpdateRow(row, prefix)
    local index = row:GetID()
    local name, skillType, numAvailable, indent, rank, cost, level = GetInfo(prefix, index)
    if not name then return end
    local isHeader = IsHeader(skillType)
    for _, suffix in ipairs({"Text", "Count", "SubText", "Cost"}) do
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
        GW.SetButtonRowTexts(row, name, "", "", indent > 0 and 44 or 24)
        return
    end

    local color = _G[prefix .. "TypeColor"][skillType]
    if color then
        row.gwQuality:SetVertexColor(color.r, color.g, color.b)
    end
    if ENABLE_COLORBLIND_MODE == "1" and _G.TradeSkillTypePrefix then
        name = strtrim(_G.TradeSkillTypePrefix[skillType] .. name)
    end

    local details, value, isDisabled
    if prefix == "Craft" and not GetCraftDisplaySkillLine() then
        details, value, isDisabled = GetPetAbilityTexts(rank, cost, level, skillType == "used")
    else
        local missing = not (prefix == "TradeSkill" and IsTradeSkillLinked()) and GetMissingReagents(prefix, index)
        details = missing or GW.GetItemRowDetails(GetItemLink(prefix, index))
        value = numAvailable > 0 and numAvailable or ""
        isDisabled = missing
    end
    row.gwIcon:SetTexture(Get(prefix, "Icon", index))
    row.gwIcon:SetDesaturated(isDisabled and true or false)
    row.gwName:SetTextColor((isDisabled and GW.Colors.SkinColors.Disabled or GW.Colors.FallbackWhite):GetRGB())
    GW.SetButtonRowTexts(row, name, details, value)

    if Get(prefix, "SelectionIndex") == index then
        _G[prefix .. "HighlightFrame"]:SetPoint("BOTTOMRIGHT", row)
    end
end

local function UpdateRankBar(prefix)
    local _, rank, maxRank = Get(prefix, prefix == "Craft" and "DisplaySkillLine" or "Line")
    if maxRank then
        _G[prefix .. "RankFrame"]:SetStatusBarColor((rank >= maxRank and GW.Colors.SkinColors.TalentGold or GW.Colors.Accent):GetRGB())
    end
end

local function UpdateRows(prefix, rowName)
    for i = 1, ROWS do
        local row = _G[rowName .. i]
        if row:IsShown() then
            UpdateRow(row, prefix)
        end
    end
    UpdateRankBar(prefix)
end

local function UpdateDetails(prefix, rowName)
    local index = Get(prefix, "SelectionIndex")
    local _, skillType = GetInfo(prefix, index)
    if not skillType or IsHeader(skillType) then return end

    UpdateRankBar(prefix)
    _G[prefix .. "Highlight"]:SetVertexColor(GW.Colors.FallbackWhite:GetRGB())

    local button = _G[rowName .. "Icon"]
    local icon = button:GetNormalTexture()
    if icon then
        icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    end
    GW.ColorByQuality(GetItemLink(prefix, index), _G[rowName .. "Name"], button.backdrop)

    for i = 1, Get(prefix, "NumReagents", index) do
        local name, _, needed, owned = Get(prefix, "ReagentInfo", index, i)
        if name then
            local count = _G[prefix .. "Reagent" .. i].gwValue
            count:SetText(owned .. " / " .. needed)
            count:SetTextColor((owned >= needed and GW.Colors.SkinColors.Positive or GW.Colors.SkinColors.Negative):GetRGB())
        end
    end
    -- the craft window shows the scroll bar with every selection
    ScrollFrame_OnScrollRangeChanged(_G[prefix .. "DetailScrollFrame"])
end

local function SkinHeader(frame, prefix)
    local header = frame.gwHeader
    header.windowIcon:ClearAllPoints()
    header.windowIcon:SetPoint("CENTER", header, "BOTTOMLEFT", 24, 30)
    _G[prefix .. "FrameTitleText"]:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 64, 18)
    if prefix == "TradeSkill" and TradeSkillLinkButton then
        TradeSkillLinkButton:SetFrameLevel(header:GetFrameLevel() + 1)
    end

    local bar = _G[prefix .. "RankFrame"]
    SkinRankBar(bar)
    _G[prefix .. "RankFrameBorder"]:Hide()
    bar:SetFrameLevel(header:GetFrameLevel() + 1)
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 64, 8)
    bar:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -40, 8)
    bar:SetHeight(5)
    local name = _G[prefix .. "RankFrameSkillName"]
    if name then
        name:Hide()
    end
    local rank = _G[prefix .. "RankFrameSkillRank"]
    rank:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
    rank:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    rank:SetJustifyH("RIGHT")
    rank:SetSize(128, 16)
    rank:ClearAllPoints()
    rank:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 4)
end

-- one line above both panes, every client has other filters
local function SkinFilters(frame, prefix)
    local expandFrame = _G[prefix .. "ExpandButtonFrame"]
    expandFrame:GwStripTextures()
    expandFrame:SetPoint("TOPLEFT", 15, -49)
    local left = _G[prefix .. "CollapseAllButton"]
    GW.SkinClassicCollapseAllButton(left)

    for _, key in ipairs({"SubClassDropdown", "InvSlotDropdown", "FilterDropdown", "Dropdown"}) do
        local dropdown = frame[key]
        if dropdown then
            dropdown:GwHandleDropDownBox(nil, true, nil, 130)
            dropdown:ClearAllPoints()
            dropdown:SetPoint("LEFT", left, "RIGHT", 6, 0)
            left = dropdown
        end
    end

    local checkButton = _G[prefix .. "FrameAvailableFilterCheckButton"]
    if checkButton then
        checkButton:GwSkinCheckButton(false, 15)
        checkButton:ClearAllPoints()
        checkButton:SetPoint("LEFT", left, "RIGHT", 8, 0)
        _G[prefix .. "FrameAvailableFilterCheckButtonText"]:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    end

    if prefix == "Craft" then
        local label, points = _G.CraftFramePointsLabel, _G.CraftFramePointsText
        for _, text in ipairs({label, points}) do
            text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
            text:ClearAllPoints()
        end
        label:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
        points:SetPoint("RIGHT", frame, "TOPRIGHT", -42, -62)
        label:SetPoint("RIGHT", points, "LEFT", -5, 0)
        if frame.Dropdown then
            -- these lists have no headers, so the collapse button never shows
            frame.Dropdown:SetPoint("LEFT", expandFrame, "LEFT", 3, 0)
        end
        return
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

local function SkinList(frame, prefix, rowName)
    for i = 1, ROWS do
        local name = rowName .. i
        local row = _G[name]
        if not row then
            row = CreateFrame("Button", name, frame, rowName .. "ButtonTemplate")
            row:SetPoint("TOPLEFT", _G[rowName .. i - 1], "BOTTOMLEFT")
        end
        row:SetHeight(ROW_HEIGHT)
        GW.HookClassicCollapseTexture(row)
        _G[name .. "Highlight"]:SetAlpha(0)
        GW.SkinButtonRow(row, prefix == "Craft" and "SetCraftSpell" or "SetTradeSkillItem")
        if row.skillup then
            row.skillup:SetPoint("RIGHT", -2, -7)
            row.gwDetails:SetPoint("RIGHT", row.skillup, "LEFT", -4, 0)
            SkinRankBar(row.SubSkillRankBar)
            row.SubSkillRankBar:SetPoint("RIGHT", -6, 0)
        end
    end
    local firstRow = _G[rowName .. 1]
    firstRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -82)

    local scrollFrame = _G[prefix .. "ListScrollFrame"]
    scrollFrame:ClearAllPoints()
    scrollFrame:SetPoint("TOPLEFT", firstRow)
    scrollFrame:SetPoint("BOTTOMRIGHT", firstRow, "TOPLEFT", 299, -ROWS * ROW_HEIGHT)
    _G[prefix .. "Highlight"]:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")

    local listBg = GW.CreateDetailsBackgroundTexture(frame)
    listBg:SetPoint("TOPLEFT", firstRow, "TOPLEFT", -3, 3)
    listBg:SetPoint("BOTTOMRIGHT", scrollFrame, "BOTTOMRIGHT", 27, -3)
end

local function SkinDetails(frame, prefix, rowName)
    local scrollFrame = _G[prefix .. "DetailScrollFrame"]
    scrollFrame:ClearAllPoints()
    scrollFrame:SetPoint("TOPLEFT", 353, -84)
    scrollFrame:SetSize(297, 394)
    _G[prefix .. "DetailScrollChildFrame"]:GwStripTextures()
    local detailBg = GW.CreateDetailsBackgroundTexture(frame)
    detailBg:SetPoint("TOPLEFT", scrollFrame, "TOPLEFT", -5, 5)
    detailBg:SetPoint("BOTTOMRIGHT", scrollFrame, "BOTTOMRIGHT", 27, -5)

    local icon = _G[rowName .. "Icon"]
    icon:GwStripTextures()
    icon:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder, true)
    _G[rowName .. "Name"]:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    local reagentLabel = _G[prefix .. "ReagentLabel"]
    reagentLabel:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    reagentLabel:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    for _, name in ipairs({"RequirementLabel", "RequirementText", "SkillCooldown", "Requirements", "Cooldown", "Cost", "Description"}) do
        local text = _G[prefix .. name]
        if text then
            text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        end
    end

    for i = 1, MAX_REAGENTS do
        local name = prefix .. "Reagent" .. i
        local reagent = _G[name]
        _G[name .. "NameFrame"]:Hide()
        reagent:SetSize(290, ROW_HEIGHT)
        if i > 1 then
            reagent:ClearAllPoints()
            reagent:SetPoint("TOPLEFT", _G[prefix .. "Reagent" .. i - 1], "BOTTOMLEFT")
        end
        GW.SkinButtonRow(reagent, nil, _G[name .. "IconTexture"], _G[name .. "Name"], _G[name .. "Count"])
        reagent.gwQuality:Hide()
        reagent.gwStripe:SetShown(i % 2 == 1)
        GW.SetButtonRowTexts(reagent, "", "", "")
    end
end

local function SkinButtons(prefix)
    local createButton, cancelButton = _G[prefix .. "CreateButton"], _G[prefix .. "CancelButton"]
    cancelButton:Hide()
    for _, button in ipairs({createButton, cancelButton}) do
        button:ClearAllPoints()
        button:SetPoint("BOTTOMRIGHT", -42, 83)
    end
    createButton:GwSkinButton(false, true)
    if prefix == "TradeSkill" then
        TradeSkillCreateAllButton:GwSkinButton(false, true)
        GW.HandleNextPrevButton(TradeSkillDecrementButton, "left")
        GW.HandleNextPrevButton(TradeSkillIncrementButton, "right")
        GW.SkinEditBox(TradeSkillInputBox, {compact = true})
    end
end

local function ApplySkin(prefix, rowName)
    local frame = _G[prefix .. "Frame"]
    local panel = UIPanelWindows[prefix .. "Frame"]
    SetUIPanelAttribute(frame, "width", panel.width + EXTRA_WIDTH)
    SetUIPanelAttribute(frame, "height", panel.height + EXTRA_HEIGHT)
    frame:SetSize(384 + EXTRA_WIDTH, 512 + EXTRA_HEIGHT)
    GW.SkinClassicListWindow(frame, _G[prefix .. "FrameTitleText"], "Interface/AddOns/GW2_UI/textures/character/professions-window-icon.png", _G[prefix .. "FrameCloseButton"])
    _G[prefix .. "FramePortrait"]:Hide()
    -- WhatsTraining hides every other child while its own tab is open
    frame.TitleContainer = frame.gwHeader

    SkinHeader(frame, prefix)
    SkinFilters(frame, prefix)
    SkinList(frame, prefix, rowName)
    SkinDetails(frame, prefix, rowName)
    SkinButtons(prefix)
    for _, name in ipairs({"ListScrollFrame", "DetailScrollFrame"}) do
        local scrollFrame = _G[prefix .. name]
        scrollFrame:GwStripTextures()
        _G[prefix .. name .. "ScrollBar"]:GwSkinScrollBar()
        scrollFrame:GwSkinScrollFrame()
    end
    GW.HideScrollBarWhenUnneeded(_G[prefix .. "DetailScrollFrame"])

    hooksecurefunc(prefix .. "Frame_Update", function() UpdateRows(prefix, rowName) end)
    hooksecurefunc(prefix .. "Frame_SetSelection", function() UpdateDetails(prefix, rowName) end)
end

local function ApplyTradeSkillSkin()
    _G.TRADE_SKILLS_DISPLAYED = ROWS
    _G.TRADE_SKILL_HEIGHT = ROW_HEIGHT
    ApplySkin("TradeSkill", "TradeSkillSkill")
    if TradeSkillFrameBottomLeftTexture then
        -- wrath and mists set this art again with every recipe
        TradeSkillFrameBottomLeftTexture:Hide()
        TradeSkillFrameBottomRightTexture:Hide()
    end
end

local function ApplyCraftSkin()
    _G.CRAFTS_DISPLAYED = ROWS
    _G.CRAFT_SKILL_HEIGHT = ROW_HEIGHT
    ApplySkin("Craft", "Craft")
    hooksecurefunc("Craft_UpdateTrainingPoints", function() UpdateRows("Craft", "Craft") end)
end

local function LoadTradeSkillSkin()
    if not GW.settings.skins.tradeSkill.enabled then return end
    GW.RegisterLoadHook(ApplyTradeSkillSkin, "Blizzard_TradeSkillUI", TradeSkillFrame)
    GW.RegisterLoadHook(ApplyCraftSkin, "Blizzard_CraftUI", CraftFrame)
end
GW.LoadTradeSkillSkin = LoadTradeSkillSkin
