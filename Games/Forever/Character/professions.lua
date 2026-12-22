---@class GW2
local GW = select(2, ...)
local CharacterMenuButton_OnLoad = GW.CharacterMenuButton_OnLoad

local PANEL_WIDTH = 608
local BLIZZARD_PAGE_WIDTH = 782
local PANEL_SCALE = PANEL_WIDTH / BLIZZARD_PAGE_WIDTH

local profs = {
    ["185"] = {icon = 133971, atlas = "gather", idx = 6},
    ["356"] = {icon = 136245, atlas = "gather", idx = 5},
    ["129"] = {icon = 135966},
    ["171"] = {atlas = "prod", idx = 4},
    ["164"] = {atlas = "prod", idx = 8},
    ["333"] = {atlas = "prod", idx = 6},
    ["202"] = {atlas = "prod", idx = 3},
    ["165"] = {atlas = "prod", idx = 2},
    ["197"] = {atlas = "prod", idx = 1},
    ["182"] = {atlas = "gather", idx = 2},
    ["186"] = {atlas = "gather", idx = 3},
    ["393"] = {atlas = "gather", idx = 1},
}

local PROFESSION_RANKS = {
    {75, APPRENTICE},
    {150, JOURNEYMAN},
    {225, EXPERT},
    {300, ARTISAN},
}

-- Camelot returns the secondaries as first aid, fishing, cooking
local ROW_PLACEHOLDERS = {
    {header = PROFESSIONS_FIRST_PROFESSION, text = PROFESSIONS_MISSING_PROFESSION},
    {header = PROFESSIONS_SECOND_PROFESSION, text = PROFESSIONS_MISSING_PROFESSION},
    {header = PROFESSIONS_COOKING, text = PROFESSIONS_COOKING_MISSING, icon = profs["185"].icon},
    {header = PROFESSIONS_FISHING, text = PROFESSIONS_FISHING_MISSING, icon = profs["356"].icon},
    {header = PROFESSIONS_FIRST_AID, text = PROFESSIONS_FIRST_AID_MISSING, icon = profs["129"].icon},
}

local function GetProfessionRows()
    local prof1, prof2, firstAid, fishing, cooking = GetProfessions()
    return {prof1, prof2, cooking, fishing, firstAid}
end

---------- overview ----------

local function profButton_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT", 0, 0)
    GameTooltip:ClearLines()
    GameTooltip:SetSpellBookItem(self.spellbookIndex, self.booktype)
    GameTooltip:Show()
end

-- the same spell the click casts; the spellbook item puts something on the bar that does not open the profession
local function profButton_OnDragStart(self)
    local spellID = self:GetAttribute("spell")
    if spellID then
        C_Spell.PickupSpell(spellID)
    end
end

local function updateButton(self, spellIdx)
    if spellIdx then
        local spellBookItemInfo = C_SpellBook.GetSpellBookItemInfo(spellIdx, Enum.SpellBookSpellBank.Player)
        self.spellbookIndex = spellIdx
        self.booktype = Enum.SpellBookSpellBank.Player
        self.skillName = C_SpellBook.GetSpellBookItemName(spellIdx, Enum.SpellBookSpellBank.Player)
        self.icon:SetTexture(C_SpellBook.GetSpellBookItemTexture(spellIdx, Enum.SpellBookSpellBank.Player))
        self.name:SetText(self.skillName)
        -- on release like blizzards book, a press would cast before a drag can start
        self:RegisterForClicks("AnyUp")
        self:SetAttribute("useOnKeyDown", false)
        self:SetAttribute("type1", "spell")
        self:SetAttribute("type2", "spell")
        self:SetAttribute("spell", spellBookItemInfo and spellBookItemInfo.spellID)
        self:SetAttribute("gwopens", spellBookItemInfo and C_TradeSkillUI.CanTradeSkillShowCraftingUI(spellBookItemInfo.spellID) or nil)
        self:Enable()
        self:SetAlpha(1)
    else
        self.spellbookIndex = nil
        self.booktype = nil
        self.skillName = nil
        self.icon:SetTexture(nil)
        self.name:SetText(nil)
        self:SetAttribute("type1", nil)
        self:SetAttribute("type2", nil)
        self:SetAttribute("spell", nil)
        self:SetAttribute("gwopens", nil)
        self:Disable()
        self:SetAlpha(0)
    end
    self.unlearn:Hide()
end

local function unlearn_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT", 0, 0)
    GameTooltip:ClearLines()
    GameTooltip:SetText(UNLEARN_SKILL_TOOLTIP)
    GameTooltip:Show()
end

local function unlearn_OnClick(self)
    if InCombatLockdown() then
        PlaySound(44310)
        UIErrorsFrame:AddMessage(SPELL_FAILED_AFFECTING_COMBAT, 1.0, 0.1, 0.1, 1.0)
        return
    end
    local skill = self:GetParent()
    StaticPopup_Show("UNLEARN_SKILL", skill.skillName, nil, skill.profId)
end

local function GetRankTitle(skillMax)
    local title
    for _, rank in ipairs(PROFESSION_RANKS) do
        if skillMax < rank[1] then
            break
        end
        title = rank[2]
    end
    return title
end

local function updateOverview(fmOverview)
    if InCombatLockdown() then
        return
    end

    local rows = GetProfessionRows()
    local txR = 588 / 1024
    local txH = 110

    for i = 1, 5 do
        local fm = fmOverview.profs[i]
        local idx = rows[i]
        if idx then
            local name, icon, skill, skillMax, num, offset, profId, skillMod, _, _, skillDesc = GetProfessionInfo(idx)
            fm.skillName = name
            fm.profId = profId
            fm.icon:SetTexture(icon)
            fm.icon:SetDesaturated(false)
            fm.title:SetText(name)
            fm.desc:SetText((skillDesc and skillDesc ~= "") and skillDesc or GetRankTitle(skillMax) or "")
            fm.desc:SetWidth(220)
            fm.StatusBar:SetValue(skillMax > 0 and skill / skillMax or 0)
            if skillMod and skillMod ~= 0 then
                fm.StatusBar.currentValue:SetText(skill .. " +" .. skillMod .. "/" .. skillMax)
            else
                fm.StatusBar.currentValue:SetText(skill .. "/" .. skillMax)
            end
            fm.StatusBar:Show()
            fm.btn1:Show()
            fm.btn2:Show()
            updateButton(fm.btn1, num and num >= 1 and offset + 1 or nil)
            updateButton(fm.btn2, num and num >= 2 and offset + 2 or nil)
            fm.btn1:SetAttribute("gwskill", profId)
            fm.btn2:SetAttribute("gwskill", profId)

            local p = profId and profs[profId .. ""]
            if p and p.atlas then
                local txT = (p.idx - 1) * txH
                fm.background:SetTexture("Interface/AddOns/GW2_UI/textures/character/professions_overview_" .. p.atlas)
                fm.background:SetTexCoord(0, txR, txT / 1024, (txT + txH) / 1024)
                fm.background:SetAlpha(0.5)
            else
                fm.background:SetTexture("Interface/AddOns/GW2_UI/textures/character/paperdollbg.png")
                fm.background:SetTexCoord(0, 1, 1, 0)
                fm.background:SetAlpha(1.0)
            end
            fm.background:SetDesaturated(false)
            fm.unlearn:SetShown(i <= 2)
        else
            local placeholder = ROW_PLACEHOLDERS[i]
            fm.icon:SetTexture(placeholder.icon or 134938)
            fm.title:SetText(placeholder.header)
            fm.desc:SetText(placeholder.text)
            fm.desc:SetWidth(450)
            fm.skillName = nil
            fm.profId = nil
            fm.icon:SetDesaturated(true)
            fm.StatusBar:Hide()
            fm.btn1:Hide()
            fm.btn2:Hide()
            fm.background:SetTexture("Interface/AddOns/GW2_UI/textures/character/paperdollbg.png")
            fm.background:SetTexCoord(0, 1, 1, 0)
            fm.background:SetAlpha(1.0)
            fm.background:SetDesaturated(true)
            fm.unlearn:Hide()
        end
    end
end

local function overview_OnUpdate(self, elapsed)
    if self.delay then
        self.delay = self.delay - elapsed
        if self.delay > 0 then
            return
        end
    end
    self:SetScript("OnUpdate", nil)
    updateOverview(self)
    self.queuedUpdate = false
end

local function queueUpdate(fm, delay)
    if fm.queuedUpdate then
        return
    end
    fm.queuedUpdate = true
    fm.delay = delay
    fm:SetScript("OnUpdate", overview_OnUpdate)
end

local function loadOverview(parent)
    local fmOverview = CreateFrame("Frame", "GwProfessionsOverview", parent, "GwProfessionsOverview")
    fmOverview.profs = {}

    for i = 1, 5 do
        local fm = CreateFrame("Frame", nil, fmOverview, "GwProfessionsOverFrame")
        if i > 1 then
            fm:ClearAllPoints()
            fm:SetPoint("TOPLEFT", fmOverview, "TOPLEFT", 10, -10 - ((i - 1) * 115))
        end

        local mask = UIParent:CreateMaskTexture()
        mask:SetPoint("CENTER", fm.icon, "CENTER", 0, 0)
        mask:SetTexture("Interface/AddOns/GW2_UI/textures/talents/passive_border.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetSize(60, 60)
        fm.icon:AddMaskTexture(mask)

        fm.title:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader, "SHADOW")
        fm.title:SetTextColor(1, 1, 1, 1)
        fm.desc:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal, "SHADOW")
        fm.desc:SetTextColor(0.8, 0.8, 0.8, 1)
        fm.StatusBar.currentValue:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
        fm.StatusBar:SetMinMaxValues(0, 1)
        fm.StatusBar:SetValue(0)
        fm.StatusBar:SetStatusBarColor(GW.Colors.FactionBarColors[5]:GetRGB())

        for _, btn in ipairs({fm.btn1, fm.btn2}) do
            btn.name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal, "SHADOW")
            btn.name:SetTextColor(1, 1, 1, 1)
            btn:SetScript("OnEnter", profButton_OnEnter)
            btn:SetScript("OnDragStart", profButton_OnDragStart)
            btn:SetScript("OnLeave", GameTooltip_Hide)
            btn:EnableMouse(true)
            btn:RegisterForDrag("LeftButton")
            btn.unlearn:Hide()
        end

        fm.unlearn:SetScript("OnClick", unlearn_OnClick)
        fm.unlearn:SetScript("OnEnter", unlearn_OnEnter)
        fm.unlearn:SetScript("OnLeave", GameTooltip_Hide)

        fmOverview.profs[i] = fm
    end

    fmOverview:SetScript("OnShow", updateOverview)
    fmOverview:SetScript("OnEvent", function(self)
        if GW.inWorld then
            queueUpdate(self)
        end
    end)
    fmOverview:RegisterEvent("SKILL_LINES_CHANGED")
    fmOverview:RegisterEvent("TRIAL_STATUS_UPDATE")
    fmOverview:RegisterEvent("SPELLS_CHANGED")

    updateOverview(fmOverview)
    return fmOverview
end

---------- embedded crafting frame ----------

local craftingContainer
local fmOverview
local fmMenu

-- in combat the views only switch through the secure snippets below,
-- a click on the open profession is dropped, its cast would close it again
local SHOW_CRAFTING = [=[
    if not self:GetAttribute("gwopens") then return end
    local skill = self:GetAttribute("gwskill")
    if owner:GetFrameRef("professions"):IsShown() and owner:GetAttribute("gwopenskill") == skill then
        return false
    end
    owner:GetFrameRef("overview"):Hide()
    owner:GetFrameRef("crafting"):Show()
    owner:SetAttribute("gwopenskill", skill)
]=]

local function MarkActiveTab(skillLine)
    fmMenu.overviewMenu.activeTexture:SetShown(not skillLine)
    for _, tab in ipairs(ProfessionsFrame.rightProfessionTabs) do
        tab.activeTexture:SetShown(skillLine ~= nil and tab.skillLine == skillLine)
    end
end

local function ShowOverviewView()
    if InCombatLockdown() then
        GW.CombatQueue:Queue("gw_professions_view", ShowOverviewView)
        return
    end
    craftingContainer:Hide()
    fmOverview:Show()
    MarkActiveTab()
end

local function ShowCraftingView()
    if InCombatLockdown() then
        GW.CombatQueue:Queue("gw_professions_view", ShowCraftingView)
        return
    end
    fmOverview:Hide()
    craftingContainer:Show()
    local info = Professions.GetProfessionInfo()
    MarkActiveTab(info.parentProfessionID or info.professionID)
end

local function SetContainerParent(frame, container)
    frame:SetParent(container)
end

local function SetContainerPoints(frame, container)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    frame:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
end

local function SetContainerScale(frame)
    frame:SetScale(PANEL_SCALE)
end

local function KeepInContainer(frame, container)
    local function Keep(self, func, key)
        if InCombatLockdown() and self:IsProtected() then
            GW.CombatQueue:Queue(key, func, {self, container})
        else
            func(self, container)
        end
    end
    hooksecurefunc(frame, "SetParent", function(self, parent)
        if parent ~= container then
            Keep(self, SetContainerParent, "gw_professions_parent")
        end
    end)
    hooksecurefunc(frame, "SetPoint", function(self, _, relativeTo)
        if relativeTo ~= container then
            Keep(self, SetContainerPoints, "gw_professions_points")
        end
    end)
    -- DeModal resets the scale to 1 after the login
    hooksecurefunc(frame, "SetScale", function(self, scale)
        if scale ~= PANEL_SCALE then
            Keep(self, SetContainerScale, "gw_professions_scale")
        end
    end)
end

local function KeepHidden(frame)
    frame:Hide()
    hooksecurefunc(frame, "Show", frame.Hide)
    hooksecurefunc(frame, "SetShown", function(self, shown)
        if shown then self:Hide() end
    end)
end

local ARROW = "Interface/AddOns/GW2_UI/Textures/uistuff/arrowdown_down.png"
local CONTROL_HEIGHT = 24
local FONT_SCALE = 1 / PANEL_SCALE

local function SetPanelFont(text, sizeType, style, frameScale)
    local r, g, b, a = text:GetTextColor()
    text.gwTextScale = FONT_SCALE / (frameScale or 1)
    text:GwSetFontTemplate(UNIT_NAME_FONT, sizeType, style)
    text:SetTextColor(r, g, b, a)
end

local function SkinRankBar(rankBar)
    rankBar.Background:Hide()
    rankBar.Border:Hide()
    rankBar.Flare:SetAlpha(0)
    -- the fill keeps blizzards width math (441 of 453), so the bar keeps its size and shrinks by scale
    rankBar.Fill:ClearAllPoints()
    rankBar.Fill:SetPoint("TOPLEFT", rankBar, "TOPLEFT", 6, 0)
    rankBar.Fill:SetHeight(18)
    rankBar:SetSize(453, 18)
    rankBar:SetScale(0.8)
    GW.AddStatusBarFrame(rankBar)
    SetPanelFont(rankBar.Rank.Text, GW.Enum.TextSizeType.Normal, "THINOUTLINE", rankBar:GetScale())
end

local function UpdateLinkButton(button)
    button.Background:SetAlpha(0)
    local enabled = button:IsEnabled()
    button.Icon:SetTexture(enabled and button:IsOver() and "Interface/AddOns/GW2_UI/textures/chat/bubble_down.png" or "Interface/AddOns/GW2_UI/textures/chat/bubble_up.png")
    button.Icon:SetDesaturated(not enabled)
    button.Icon:SetSize(button:GetSize())
end

local function SkinLinkButton(button)
    if not button then return end
    UpdateLinkButton(button)
    hooksecurefunc(button, "OnButtonStateChanged", UpdateLinkButton)
end

local function AnchorRankBar(page)
    page.RankBar:ClearAllPoints()
    page.RankBar:SetPoint("TOP", page, "TOP", 0, -14)
    page.LinkButton:ClearAllPoints()
    page.LinkButton:SetPoint("LEFT", page.RankBar, "RIGHT", 10, 0)
end

local craftButtonFont = CreateFont("GwProfessionsCraftButtonFont")
local craftButtonDisabledFont = CreateFont("GwProfessionsCraftButtonDisabledFont")

local recipeHeaderFont = CreateFont("GwProfessionsRecipeHeaderFont")
recipeHeaderFont:SetTextColor(1, 1, 1)
recipeHeaderFont:SetFont(DAMAGE_TEXT_FONT, 14 * FONT_SCALE, "")

local function SkinRecipeHeader(header)
    header:GwStripTextures()
    header.gwBackground = header:CreateTexture(nil, "BACKGROUND")
    header.gwBackground:SetTexture("Interface/AddOns/GW2_UI/textures/talents/spell-sep.png")
    header.gwBackground:SetAllPoints(header)
    header:SetNormalFontObject(recipeHeaderFont)
    header:SetHighlightFontObject(recipeHeaderFont)
    header:SetDisabledFontObject(recipeHeaderFont)
    header.ButtonText:SetJustifyH("LEFT")
    header.ButtonText:GwLockTextColor(1, 1, 1)
    header.CollapseButton:GwStripTextures()
    header.CollapseButton:SetAlpha(0)
    header.gwArrow = header:CreateTexture(nil, "OVERLAY")
    header.gwArrow:SetTexture(ARROW)
    header.gwArrow:SetSize(24, 24)
    header.gwArrow:SetPoint("RIGHT", header, "RIGHT", -6, 0)
    header.RankBar:SetAlpha(0)
end

local function UpdateRecipeHeaderArrow(header, node)
    header.gwArrow:SetRotation(node:IsCollapsed() and math.pi / 2 or 0)
end

-- own hover and selection textures: the list helper would latch onto blizzards HighlightTexture
-- key, which only blizzard shows
local function SkinRecipeRow(row)
    KeepHidden(row.SelectedOverlay)
    KeepHidden(row.HighlightOverlay)
    for text, sizeType in pairs({[row.Label] = GW.Enum.TextSizeType.Normal, [row.Count] = GW.Enum.TextSizeType.Small}) do
        SetPanelFont(text, sizeType)
        text:SetWordWrap(false)
        text:SetHeight(0)
    end

    row.gwHoverTexture = row:CreateTexture(nil, "ARTWORK", nil, 0)
    row.gwHoverTexture:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
    row.gwHoverTexture:SetVertexColor(0.8, 0.8, 0.8, 0.8)
    row.gwHoverTexture:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.gwHoverTexture:SetPoint("TOP", row, "TOP", 0, 0)
    row.gwHoverTexture:SetPoint("BOTTOM", row, "BOTTOM", 0, 0)
    row.gwHoverTexture:SetPoint("RIGHT", row, "LEFT", 0, 0)
    row.gwHoverTexture:Hide()
    row.limitHoverStripAmount = 1

    row.gwSelected = row:CreateTexture(nil, "ARTWORK", nil, 0)
    row.gwSelected:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
    row.gwSelected:SetVertexColor(0.8, 0.8, 0.8, 1)
    row.gwSelected:SetAllPoints(row)
    row.gwSelected:Hide()

    hooksecurefunc(row, "SetSelected", function(self, selected)
        self.gwSelected:SetShown(selected == true)
    end)
end

-- the rows hand their mouse motion up to the scroll box, so the hover is polled instead of
-- waiting for an OnEnter that never arrives
local function UpdateRecipeHover(scrollBox)
    local hovered
    if scrollBox:IsMouseOver() then
        for _, child in scrollBox:EnumerateFrames() do
            if child.gwHoverTexture and child:IsShown() and child:IsMouseOver() then
                hovered = child
                break
            end
        end
    end
    if hovered == scrollBox.gwHoveredRow then
        if hovered then hovered.gwHoverTexture:Show() end
        return
    end
    if scrollBox.gwHoveredRow then
        scrollBox.gwHoveredRow.gwHoverTexture:Hide()
    end
    scrollBox.gwHoveredRow = hovered
    if hovered then
        hovered.gwHoverTexture:Show()
        GW.TriggerButtonHoverAnimation(hovered, hovered.gwHoverTexture)
    end
end

local function UpdateRecipeListSkins(scrollBox)
    scrollBox:ForEachFrame(function(child, node)
        if not child.gwSkinned then
            if child.CollapseButton then
                SkinRecipeHeader(child)
            elseif child.HighlightOverlay then
                SkinRecipeRow(child)
            end
            child.gwSkinned = true
        end
        if child.gwArrow then
            UpdateRecipeHeaderArrow(child, node)
        end
    end)
end

local function RemoveReagentSlotFrame(button, isModifyingRequired)
    local alpha = isModifyingRequired and 1 or 0
    button:GetNormalTexture():SetAlpha(alpha)
    button:GetPushedTexture():SetAlpha(alpha)
end

local LIST_WIDTH = 340
local SCHEMATIC_WIDTH = 425
local REAGENT_SLOT_WIDTH = 190
local REAGENTS_PER_COLUMN = 4

local function SkinReagentSlot(slot, nameWidth)
    if not slot.gwSkinned then
        GW.HandleIcon(slot.Button.Icon, true, GW.BackdropTemplates.DefaultWithColorableBorder, true)
        GW.HandleIconBorder(slot.Button.IconBorder, slot.Button.Icon.backdrop)
        GW.HandleItemButtonCrop(slot.Button)
        slot.Button.SlotBackground:SetAlpha(0)
        RemoveReagentSlotFrame(slot.Button, slot.Button.showLargeAddIcon)
        hooksecurefunc(slot.Button, "SetModifyingRequired", RemoveReagentSlotFrame)
        SetPanelFont(slot.Name, GW.Enum.TextSizeType.Normal)
        slot.gwSkinned = true
    end
    slot.Name:SetSize(nameWidth, slot:GetHeight())
end

local function SkinReagentSlots(form)
    local fullWidth = SCHEMATIC_WIDTH - 90
    local reagents = form.reagentSlots and form.reagentSlots[Enum.CraftingReagentType.Basic] or {}
    local nameWidth = #reagents > REAGENTS_PER_COLUMN and REAGENT_SLOT_WIDTH - 46 or fullWidth
    for slot in form.reagentSlotPool:EnumerateActive() do
        SkinReagentSlot(slot, nameWidth)
    end
    for i = REAGENTS_PER_COLUMN + 1, #reagents do
        reagents[i]:ClearAllPoints()
        reagents[i]:SetPoint("TOPLEFT", reagents[i - REAGENTS_PER_COLUMN], "TOPLEFT", REAGENT_SLOT_WIDTH + 5, 0)
    end
    if form.enchantSlot then
        SkinReagentSlot(form.enchantSlot, fullWidth)
    end
end

local function SkinSchematicForm(form)
    form:GwStripTextures()
    KeepHidden(form.Background)
    -- the camelot xml adds a second NineSlice under the same key, the template one stays reachable only as child
    for _, child in ipairs({form:GetChildren()}) do
        if child.TopLeftCorner and child.Center then
            KeepHidden(child)
            child:SetAlpha(0)
        end
    end
    -- blizzard sets its own width on every refresh
    form:HookScript("OnSizeChanged", function(self, width)
        if width ~= SCHEMATIC_WIDTH then
            self:SetWidth(SCHEMATIC_WIDTH)
        end
    end)
    form:SetWidth(SCHEMATIC_WIDTH)
    GW.AddDetailsBackground(form)
    -- crafted item: square GW item button instead of the round blizzard medallion
    local output = form.OutputIcon
    output.Icon:RemoveMaskTexture(output.CircleMask)
    GW.HandleItemButton(output, true)
    output:SetSize(44, 44)
    -- blizzard sets a round quality ring on every refresh, it becomes our square border
    output.IconBorder:ClearAllPoints()
    output.IconBorder:SetAllPoints(output)
    hooksecurefunc(output.IconBorder, "SetAtlas", function(self)
        self:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png")
    end)
    SetPanelFont(output.Count, GW.Enum.TextSizeType.Normal, "THINOUTLINE")
    SetPanelFont(form.OutputText, GW.Enum.TextSizeType.Header)
    hooksecurefunc(form, "UpdateOutputItem", function(self)
        self.OutputText:SetSize(SCHEMATIC_WIDTH - 125, 200)
        self.OutputText:SetHeight(self.OutputText:GetStringHeight())
    end)
    SetPanelFont(form.OutputSubText, GW.Enum.TextSizeType.Normal)
    SetPanelFont(form.RequiredTools, GW.Enum.TextSizeType.Small)
    SetPanelFont(form.Description, GW.Enum.TextSizeType.Small)
    form.TrackRecipeCheckbox:GwSkinCheckButton(false, 15)
    SetPanelFont(form.TrackRecipeCheckbox.Text, GW.Enum.TextSizeType.Normal)
    -- blizzard places it from the right by its text width, measured before our font and form width
    form.TrackRecipeCheckbox:ClearAllPoints()
    form.TrackRecipeCheckbox:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", 17, 11)

    for _, container in ipairs({form.Reagents, form.OptionalReagents}) do
        SetPanelFont(container.Label, GW.Enum.TextSizeType.Normal)
        container.Label:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    end
    hooksecurefunc(form, "Init", SkinReagentSlots)
end

local function SkinCraftingPage(page)
    page:GwStripTextures()

    local list = page.RecipeList
    list.Background:Hide()
    list.BackgroundNineSlice:Hide()
    list.NoResultsText:SetTextColor(1, 1, 1)
    SetPanelFont(list.NoResultsText, GW.Enum.TextSizeType.Normal)
    list:SetWidth(LIST_WIDTH)
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", page, "TOPLEFT", 5, -40)
    list:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 5, 44)
    GW.HandleTrimScrollBar(list.ScrollBar)
    GW.HandleScrollControls(list)
    list.ScrollBar:SetWidth(4)
    list.ScrollBar:GetThumb().gwTex:SetWidth(4)
    hooksecurefunc(list.ScrollBox, "Update", UpdateRecipeListSkins)
    -- own updater frame, HookScript installs nothing on a frame without an OnUpdate handler
    local hoverUpdater = CreateFrame("Frame", nil, list.ScrollBox)
    hoverUpdater:SetScript("OnUpdate", function() UpdateRecipeHover(list.ScrollBox) end)

    -- search and filter share the top row with the details view, the recipes scroll below them
    list.ScrollBox:ClearAllPoints()
    list.ScrollBox:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(CONTROL_HEIGHT + 10))
    list.ScrollBox:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -8, 0)
    list.ScrollBar:ClearAllPoints()
    list.ScrollBar:SetPoint("TOPLEFT", list.ScrollBox, "TOPRIGHT", 2, 0)
    list.ScrollBar:SetPoint("BOTTOMLEFT", list.ScrollBox, "BOTTOMRIGHT", 2, 0)
    GW.AddDetailsBackground(list.ScrollBox)

    local search = list.SearchBox
    GW.SkinEditBox(search, {search = true})
    -- blizzard hangs the search box on the filter, the filter follows the search box here
    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", list, "TOPLEFT", 4, -2)
    search:SetSize(LIST_WIDTH - 100, CONTROL_HEIGHT)
    SetPanelFont(search, GW.Enum.TextSizeType.Normal)
    SetPanelFont(search.Instructions, GW.Enum.TextSizeType.Normal)

    local dropdown = list.FilterDropdown
    dropdown:GwHandleDropDownBox(nil, true, nil, 90)
    dropdown:SetSize(90, CONTROL_HEIGHT)
    SetPanelFont(dropdown.Text, GW.Enum.TextSizeType.Small)
    dropdown.backdrop:ClearAllPoints()
    dropdown.backdrop:SetPoint("TOPLEFT", dropdown, "TOPLEFT", 0, 0)
    dropdown.backdrop:SetPoint("BOTTOMRIGHT", dropdown, "BOTTOMRIGHT", 0, 0)
    dropdown.ResetButton:GwSkinButton(true)
    dropdown.ResetButton:SetSize(14, 14)
    dropdown.ResetButton:ClearAllPoints()
    dropdown.ResetButton:SetPoint("CENTER", dropdown, "TOPRIGHT", -2, -2)
    dropdown:ClearAllPoints()
    dropdown:SetPoint("TOPLEFT", search, "TOPRIGHT", 6, 1)
    dropdown:SetPoint("BOTTOMLEFT", search, "BOTTOMRIGHT", 6, 0)

    -- font objects are not in the font size refresh, so they follow the setting on every open
    local function UpdateCraftButtonFonts()
        local buttonFontSize = (GW.settings.fonts.size.normal or 12) * FONT_SCALE
        craftButtonFont:SetFont(UNIT_NAME_FONT, buttonFontSize, "")
        craftButtonDisabledFont:SetFont(UNIT_NAME_FONT, buttonFontSize, "")
    end
    UpdateCraftButtonFonts()
    page:HookScript("OnShow", UpdateCraftButtonFonts)
    craftButtonFont:SetTextColor(0, 0, 0)
    craftButtonDisabledFont:SetTextColor(0.35, 0.35, 0.35)

    for _, button in ipairs({page.CreateButton, page.CreateAllButton, page.ViewGuildCraftersButton}) do
        button:GwSkinButton(false, true)
        button:SetNormalFontObject(craftButtonFont)
        button:SetHighlightFontObject(craftButtonFont)
        button:SetDisabledFontObject(craftButtonDisabledFont)
    end
    local spinner = page.CreateMultipleInputBox
    spinner:GwStripTextures()
    GW.SkinEditBox(spinner, {compact = true})
    SetPanelFont(spinner, GW.Enum.TextSizeType.Small)
    GW.HandleNextPrevButton(spinner.DecrementButton, "left")
    GW.HandleNextPrevButton(spinner.IncrementButton, "right")

    SkinSchematicForm(page.SchematicForm)
    page.SchematicForm:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 2, 0)

    -- one baseline for the three controls: create button right, the counter and create all to its left
    local function AnchorControls()
        page.CreateButton:ClearAllPoints()
        page.CreateButton:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", InputUtil.IsMKBUIEnabled() and -48 or -96, 10)
        spinner:ClearAllPoints()
        spinner:SetPoint("RIGHT", page.CreateButton, "LEFT", -40, 0)
        page.CreateAllButton:ClearAllPoints()
        page.CreateAllButton:SetPoint("RIGHT", spinner, "LEFT", -60, 0)
    end
    AnchorControls()
    hooksecurefunc(page, "Refresh", AnchorControls)

    SkinRankBar(page.RankBar)
    SkinLinkButton(page.LinkButton)
    AnchorRankBar(page)
    hooksecurefunc(page, "SetRankBarAnchors", AnchorRankBar)
end

---------- menu ----------

local MENU_BG = "Interface/AddOns/GW2_UI/textures/character/menu-bg.png"
local MENU_HOVER = "Interface/AddOns/GW2_UI/textures/character/menu-hover.png"

local function IsOpenProfession(tab)
    local base = C_TradeSkillUI.GetBaseProfessionInfo()
    return ProfessionsFrame:IsShown() and base and base.professionID == tab.skillLine
end

local function UpdateCastOverlay(tab)
    if InCombatLockdown() then return end
    local info = tab.spellOffsetIndex and C_SpellBook.GetSpellBookItemInfo(tab.spellOffsetIndex + 1, Enum.SpellBookSpellBank.Player)
    tab.gwCast:SetAttribute("spell", info and info.spellID)
    tab.gwCast:SetAttribute("gwskill", tab.skillLine)
end

local function UpdateCastOverlays()
    if InCombatLockdown() then return end
    local base = ProfessionsFrame:IsShown() and C_TradeSkillUI.GetBaseProfessionInfo()
    fmMenu.overviewMenu:SetAttribute("gwopenskill", base and base.professionID)
    for _, tab in ipairs(ProfessionsFrame.rightProfessionTabs) do
        UpdateCastOverlay(tab)
    end
end

local function LayoutProfessionMenu()
    if InCombatLockdown() then
        GW.CombatQueue:Queue("LayoutProfessionMenu", LayoutProfessionMenu)
        return
    end

    local previous = fmMenu.overviewMenu
    local index = 0
    for _, tab in ipairs(ProfessionsFrame.rightProfessionTabs) do
        if tab:IsShown() then
            index = index + 1
            tab.gwText:SetText(tab.tooltipText)
            tab.gwBackground:SetShown(index % 2 == 0)
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", previous, "BOTTOMLEFT")
            UpdateCastOverlay(tab)
            previous = tab
        end
    end
end

-- AllTheThings moves the tabs into its own side bar next to the profession frame
local function KeepProfessionTabs()
    if InCombatLockdown() then
        GW.CombatQueue:Queue("gw_professions_tabs", KeepProfessionTabs)
        return
    end
    for _, tab in ipairs(ProfessionsFrame.rightProfessionTabs) do
        if tab:GetParent() ~= fmMenu then
            tab:SetParent(fmMenu)
            tab:SetFrameLevel(fmMenu:GetFrameLevel() + 1)
        end
    end
    LayoutProfessionMenu()
end

local function AdoptProfessionTab(tab)
    tab:SetParent(fmMenu)
    tab:SetFrameLevel(fmMenu:GetFrameLevel() + 1)
    hooksecurefunc(tab, "SetParent", function(_, parent)
        if parent ~= fmMenu then
            KeepProfessionTabs()
        end
    end)
    tab:SetSize(231, 36)
    tab:Hide()
    for _, key in ipairs({"Background", "SelectedTexture", "TabGlow", "HighlightTexture", "Mask", "Icon"}) do
        tab[key]:Hide()
    end

    tab.gwBackground = tab:CreateTexture(nil, "BACKGROUND")
    tab.gwBackground:SetAllPoints()
    tab.gwBackground:SetTexture(MENU_BG)

    tab.gwText = tab:CreateFontString(nil, "OVERLAY")
    tab.gwText:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Header)
    tab.gwText:SetJustifyH("LEFT")
    tab.gwText:SetPoint("LEFT", tab, "LEFT", 5, 0)

    tab.arrow = tab:CreateTexture(nil, "ARTWORK")
    tab.arrow:SetSize(10, 20)
    tab.arrow:SetPoint("RIGHT", tab, "RIGHT")
    tab.arrow:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-arrow.png")

    tab.activeTexture = tab:CreateTexture(nil, "OVERLAY")
    tab.activeTexture:SetAllPoints()
    tab.activeTexture:SetTexture(MENU_HOVER)
    tab.activeTexture:Hide()

    tab:GwAddHover()
    tab.hover:SetTexture(MENU_HOVER)
    tab.limitHoverStripAmount = 1

    hooksecurefunc(tab, "SetChecked", function(self, checked)
        self.SelectedTexture:Hide()
        self.activeTexture:SetShown(checked)
    end)

    -- Blizzard's own click skips the cast while the closed profession still counts as selected,
    -- so the overlay takes every click: OpenTradeSkill first, the profession spell as fallback
    tab.gwCast = CreateFrame("Button", nil, tab, "SecureActionButtonTemplate")
    tab.gwCast:SetAllPoints()
    tab.gwCast:RegisterForClicks("AnyUp", "AnyDown")
    tab.gwCast:SetAttribute("type", "spell")
    tab.gwCast:SetAttribute("gwopens", true)
    SecureHandlerWrapScript(tab.gwCast, "OnClick", fmMenu.overviewMenu, SHOW_CRAFTING)
    tab.gwCast:SetScript("PreClick", function(self, _, down)
        if InCombatLockdown() or down ~= GetCVarBool("ActionButtonUseKeyDown") or IsOpenProfession(tab) then return end
        self:SetAttribute("type", C_TradeSkillUI.OpenTradeSkill(tab.skillLine) and "gwnone" or "spell")
    end)
    tab.gwCast:SetScript("PostClick", function(self)
        if InCombatLockdown() then
            MarkActiveTab(tab.skillLine)
            return
        end
        self:SetAttribute("type", "spell")
        if ProfessionsFrame:IsShown() then
            ShowCraftingView()
        end
    end)
    tab.gwCast:SetScript("OnEnter", function() GwStandardButton_OnEnter(tab) end)
    tab.gwCast:SetScript("OnLeave", function() GwStandardButton_OnLeave(tab) end)
end

local function EmbedProfessionsFrame()
    ProfessionsFrame:SetAttribute("UIPanelLayout-defined", true)
    ProfessionsFrame:SetAttribute("UIPanelLayout-enabled", false)
    ProfessionsFrame:SetAttribute("UIPanelLayout-area", nil)

    -- both corners anchored: the frame follows the container whatever Blizzard sets as width
    ProfessionsFrame:SetParent(craftingContainer)
    ProfessionsFrame:SetScale(PANEL_SCALE)
    ProfessionsFrame:ClearAllPoints()
    ProfessionsFrame:SetPoint("TOPLEFT", craftingContainer, "TOPLEFT", 0, 0)
    ProfessionsFrame:SetPoint("BOTTOMRIGHT", craftingContainer, "BOTTOMRIGHT", 0, 0)
    KeepInContainer(ProfessionsFrame, craftingContainer)

    ProfessionsFrame:GwStripTextures()
    for _, key in ipairs({"NineSlice", "PortraitContainer", "TitleContainer", "CloseButton", "TabIndicators", "ProfessionsOverviewTab", "BookPage"}) do
        KeepHidden(ProfessionsFrame[key])
    end
    for _, tab in ipairs(ProfessionsFrame.rightProfessionTabs) do
        AdoptProfessionTab(tab)
    end
    hooksecurefunc(ProfessionsFrame, "RefreshRightTabs", LayoutProfessionMenu)
    -- fills the tabs before Blizzard's first secure refresh; the overlay takes the clicks anyway
    ProfessionsFrame:RefreshRightTabs()

    SkinCraftingPage(ProfessionsFrame.CraftingPage)

    -- the overview side tab and the book page are ours now
    hooksecurefunc(ProfessionsFrame, "SelectBookPage", function(self)
        self.CraftingPage:Show()
        if not InCombatLockdown() then
            GwCharacterWindow:SetAttribute("windowpanelopen", "professions")
        end
        ShowOverviewView()
    end)

    local function BringCraftingViewUp()
        if InCombatLockdown() then
            GW.CombatQueue:Queue("gw_professions_view", BringCraftingViewUp)
            return
        end
        if not craftingContainer:GetParent():IsVisible() then
            GwCharacterWindow:SetAttribute("windowpanelopen", "professions")
        end
        ShowCraftingView()
    end
    ProfessionsFrame:HookScript("OnShow", function()
        BringCraftingViewUp()
        UpdateCastOverlays()
    end)
    ProfessionsFrame:HookScript("OnHide", function()
        if craftingContainer:IsShown() then
            ShowOverviewView()
        end
        UpdateCastOverlays()
    end)

    local sync = CreateFrame("Frame")
    for _, event in ipairs({"SKILL_LINES_CHANGED", "PLAYER_ENTERING_WORLD", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE", "PLAYER_REGEN_ENABLED"}) do
        sync:RegisterEvent(event)
    end
    sync:SetScript("OnEvent", function(_, event)
        if event == "TRADE_SKILL_SHOW" and ProfessionsFrame:IsShown() then
            BringCraftingViewUp()
        -- blizzard only refreshes the tabs on open, an open trade skill can hide them all
        elseif event ~= "TRADE_SKILL_SHOW" and event ~= "TRADE_SKILL_LIST_UPDATE" and not ProfessionsFrame:IsShown() and not InCombatLockdown() then
            ProfessionsFrame:RefreshRightTabs()
        end
        UpdateCastOverlays()
    end)
end

local function LoadProfessions(tabContainer)
    fmMenu = CreateFrame("Frame", nil, tabContainer, "GwCharacterPanelMenuTemplate")
    fmOverview = loadOverview(tabContainer)
    craftingContainer = CreateFrame("Frame", "GwProfessionsCrafting", tabContainer, "GwProfessionsOverview")
    craftingContainer:Hide()
    craftingContainer:SetScript("OnHide", function()
        if not InCombatLockdown() then
            ProfessionsFrame:Hide()
        end
    end)
    tabContainer:HookScript("OnShow", function()
        if not ProfessionsFrame:IsShown() then
            ShowOverviewView()
        end
    end)

    fmMenu.overviewMenu = CreateFrame("Button", nil, fmMenu, "SecureHandlerClickTemplate,GwCharacterPanelMenuButtonTemplate")
    fmMenu.overviewMenu:SetText(OVERVIEW)
    fmMenu.overviewMenu:GetFontString():GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Header)
    fmMenu.overviewMenu:ClearAllPoints()
    fmMenu.overviewMenu:SetPoint("TOPLEFT", fmMenu, "TOPLEFT")
    fmMenu.overviewMenu:SetFrameRef("overview", fmOverview)
    fmMenu.overviewMenu:SetFrameRef("crafting", craftingContainer)
    fmMenu.overviewMenu:SetAttribute("_onclick", [=[
        self:GetFrameRef("professions"):Hide()
        self:GetFrameRef("crafting"):Hide()
        self:GetFrameRef("overview"):Show()
        self:SetAttribute("gwopenskill", nil)
    ]=])
    fmMenu.overviewMenu:SetScript("PostClick", function() MarkActiveTab() end)
    for _, fm in ipairs(fmOverview.profs) do
        for _, btn in ipairs({fm.btn1, fm.btn2}) do
            SecureHandlerWrapScript(btn, "OnClick", fmMenu.overviewMenu, SHOW_CRAFTING)
            btn:SetScript("PostClick", function(self)
                if InCombatLockdown() and self:GetAttribute("gwopens") then
                    MarkActiveTab(fm.profId)
                end
            end)
        end
    end
    CharacterMenuButton_OnLoad(fmMenu.overviewMenu, false)
    fmMenu.overviewMenu.activeTexture:Show()

    -- loaded at login so the tabs exist before the first open
    C_AddOns.LoadAddOn("Blizzard_Professions")
    fmMenu.overviewMenu:SetFrameRef("professions", ProfessionsFrame)
    EmbedProfessionsFrame()
end
GW.LoadProfessions = LoadProfessions
