---@class GW2
local GW = select(2, ...)
local openSpec = 1 -- Can be 1 or 2
local isPetTalents = false

local maxTalentRows = 6
local talentsPerRow = 3

local TAXIROUTE_LINEFACTOR = 32 / 30 -- Multiplying factor for texture coordinates
local TAXIROUTE_LINEFACTOR_2 = TAXIROUTE_LINEFACTOR / 2 -- Half o that

local passiveHighlight = "Interface/AddOns/GW2_UI/textures/talents/passive_highlight.png"
local activeHighlight = "Interface/AddOns/GW2_UI/textures/talents/active_highlight.png"
local passiveOutline = "Interface/AddOns/GW2_UI/textures/talents/passive_outline.png"
local activeOutline = "Interface/AddOns/GW2_UI/textures/talents/background_border.png"


local function IsActiveSpecSelected()
    return openSpec == C_SpecializationInfo.GetActiveSpecGroup(false, isPetTalents)
end

local function drawRouteLine(T, C, sx, sy, ex, ey, w, relPoint)
    if (not relPoint) then
        relPoint = "BOTTOMLEFT"
    end

    -- Determine dimensions and center point of line
    local dx, dy = ex - sx, ey - sy
    local cx, cy = (sx + ex) / 2, (sy + ey) / 2

    -- Normalize direction if necessary
    if (dx < 0) then
        dx, dy = -dx, -dy
    end

    -- Calculate actual length of line
    local l = sqrt((dx * dx) + (dy * dy))

    -- Quick escape if it's zero length
    if (l == 0) then
        T:SetTexCoord(0, 0, 0, 0, 0, 0, 0, 0)
        T:SetPoint("BOTTOMLEFT", C, relPoint, cx, cy)
        T:SetPoint("TOPRIGHT", C, relPoint, cx, cy)
        return
    end

    -- Sin and Cosine of rotation, and combination (for later)
    local s, c = -dy / l, dx / l
    local sc = s * c

    -- Calculate bounding box size and texture coordinates
    local Bwid, Bhgt, BLx, BLy, TLx, TLy, TRx, TRy, BRx, BRy
    if (dy >= 0) then
        Bwid = ((l * c) - (w * s)) * TAXIROUTE_LINEFACTOR_2
        Bhgt = ((w * c) - (l * s)) * TAXIROUTE_LINEFACTOR_2
        BLx, BLy, BRy = (w / l) * sc, s * s, (l / w) * sc
        BRx, TLx, TLy, TRx = 1 - BLy, BLy, 1 - BRy, 1 - BLx
        TRy = BRx
    else
        Bwid = ((l * c) + (w * s)) * TAXIROUTE_LINEFACTOR_2
        Bhgt = ((w * c) + (l * s)) * TAXIROUTE_LINEFACTOR_2
        BLx, BLy, BRx = s * s, -(l / w) * sc, 1 + (w / l) * sc
        BRy, TLx, TLy, TRy = BLx, 1 - BRx, 1 - BLx, 1 - BLy
        TRx = TLy
    end

    -- Set texture coordinates and anchors
    T:ClearAllPoints()
    T:SetTexCoord(TLx, TLy, BLx, BLy, TRx, TRy, BRx, BRy)
    T:SetPoint("BOTTOMLEFT", C, relPoint, cx - Bwid, cy - Bhgt)
    T:SetPoint("TOPRIGHT", C, relPoint, cx + Bwid, cy + Bhgt)
end

local function setLineRotation(self, from, to)
    local y1 = 0
    local y2 = 0

    if from == 1 then
        y1 = -18
    elseif from == 2 then
        y1 = -60
    elseif from == 3 then
        y1 = -103
    end
    if to == 1 then
        y2 = -18
    elseif to == 2 then
        y2 = -60
    elseif to == 3 then
        y2 = -103
    end

    drawRouteLine(self.line, self, 10, y1, 56, y2, 4, "TOPLEFT")
end

local function GetSpellPreviewButton(self, index)
    local spellButton = self.spellPreviewButton[index]

    if spellButton then
        return spellButton
    end

    spellButton = CreateFrame("Button", nil, self, "SecureActionButtonTemplate")
    spellButton:SetSize(30, 30)
    spellButton.icon = spellButton:CreateTexture(nil, "ARTWORK")
    spellButton.icon:SetAllPoints()
    spellButton.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    spellButton.border = spellButton:CreateTexture(nil, "BACKGROUND")
    spellButton.border:SetSize(32, 32)
    spellButton.border:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/spelliconempty.png")
    spellButton.border:SetPoint("CENTER", spellButton, "CENTER", 0, 0)
    spellButton.mask = spellButton:CreateMaskTexture()
    spellButton.mask:SetPoint("CENTER", spellButton, "CENTER", 0, 0)
    spellButton.mask:SetTexture("Interface/AddOns/GW2_UI/textures/talents/passive_border.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    spellButton.mask:SetSize(34, 34)

    spellButton:EnableMouse(true)
    spellButton:RegisterForClicks("AnyUp")
    spellButton:RegisterForDrag("LeftButton")
    spellButton:SetScript("OnDragStart", function(btn)
        if InCombatLockdown() or btn.isPassive then
            return
        end
        if btn.isPetSpell then
            PickupPetSpell(btn.spellID)
        else
            PickupSpell(btn.spellID)
        end
    end)
    spellButton:SetScript("OnEnter", function(btn)
        if not btn.spellID or not GetSpellInfo(btn.spellID) then
            return
        end

        GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(btn.spellID, false, false, true)
        if btn.extraTooltip then
            GameTooltip:AddLine(btn.extraTooltip)
        end
        btn.UpdateTooltip = btn.OnEnter
        GameTooltip:Show()
    end)

    spellButton:SetScript("OnLeave", function(btn)
        btn.UpdateTooltip = nil
        GameTooltip:Hide()
    end)

    tinsert(self.spellPreviewButton, spellButton)

    return spellButton
end

local function UpdateClearInfo(self)
    local name, count, texture = GetTalentClearInfo()
    if name then
        self.topBar.clearInfo:SetText(format("|T%s:12:12|t%s %s", texture, count, name))
    end
end

local function UpdateTrees(self, currentSpec)
    for i = 1, GetNumSpecializations(false, isPetTalents) do
        local container = self.specs[i]
        local isActiveSpec = (i == currentSpec)

        local id, name, description, icon, role = C_SpecializationInfo.GetSpecializationInfo(i, false, isPetTalents, nil, GW.mysex)

        container.icon.roleIcon:ClearAllPoints()
        if role == "TANK" then
            container.icon.roleIcon:SetTexture("Interface/AddOns/GW2_UI/textures/party/roleicon-tank.png")
            container.icon.roleIcon:SetPoint("BOTTOMRIGHT", container.icon, "BOTTOMRIGHT", 14, -6)
        elseif role == "HEALER" then
            container.icon.roleIcon:SetTexture("Interface/AddOns/GW2_UI/textures/party/roleicon-healer.png")
            container.icon.roleIcon:SetPoint("BOTTOMRIGHT", container.icon, "BOTTOMRIGHT", 12, -5)
        elseif role == "DAMAGER" then
            container.icon.roleIcon:SetTexture("Interface/AddOns/GW2_UI/textures/party/roleicon-dps.png")
            container.icon.roleIcon:SetSize(30, 30)
            container.icon.roleIcon:SetPoint("BOTTOMRIGHT", container.icon, "BOTTOMRIGHT", 17, -10)
        end

        container.icon.texture:SetTexture(icon)
        container.info.specTitle:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Header, "SHADOW")
        container.info.specTitle:SetTextColor(1, 1, 1, 1)
        container.info.specDesc:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal, "SHADOW")
        container.info.specDesc:SetTextColor(0.8, 0.8, 0.8, 1)
        container.info.specTitle:SetText(name)
        container.info.specDesc:SetText(description)
        container.tooltip = description

        -- spell icons
        for idx = 1, #container.spellPreviewButton do
            container.spellPreviewButton[idx]:Hide()
        end
        local bonuses
        if isPetTalents then
            bonuses = {GetSpecializationSpells(i, nil, isPetTalents)}
        else
            bonuses = SPEC_SPELLS_DISPLAY[id]
        end

        if bonuses then
            local buttonsPerColumn = 4
            local buttonSpacing = 33
            local columnSpacing = 33
            local spellInColumn = 0
            local columnIndex = 0
            local yStartOffset = -5

            for idx = 1, #bonuses, 2 do
                local bonus = bonuses[idx]
                local spellButton = GetSpellPreviewButton(container, idx)
                local _, icon2 = GetSpellTexture(bonus)
                local isPassive = IsPassiveSpell(bonus)
                spellButton.icon:SetTexture(icon2)
                spellButton.spellID = bonus
                spellButton.isPetSpell = isPetTalents
                spellButton.isPassive = isPassive
                spellButton:ClearAllPoints()

                GW.SetSpellHover(spellButton, isPassive)
                if isPassive then
                    spellButton.icon:AddMaskTexture(spellButton.mask)
                    spellButton.border:SetTexture(passiveOutline)
                else
                    spellButton.icon:RemoveMaskTexture(spellButton.mask)
                    spellButton.border:SetTexture(activeOutline)
                end

                spellButton.icon:SetDesaturated(not isActiveSpec)
                spellButton:EnableMouse(isActiveSpec)
                spellButton.icon:SetAlpha(isActiveSpec and 1 or 0.5)

                local xOffset = -10 - (columnIndex * columnSpacing)
                local yOffset = yStartOffset - (spellInColumn * buttonSpacing)

                spellButton:SetPoint("TOPRIGHT", container, "TOPRIGHT", xOffset, yOffset)
                spellButton:Show()

                spellInColumn = spellInColumn + 1

                if spellInColumn >= buttonsPerColumn then
                    spellInColumn = 0
                    columnIndex = columnIndex + 1
                end
            end
        end
    end
end

local function RefreshBadges(self)
    for _, container in ipairs(self.specs) do
        for _, row in ipairs(container.talentButtons) do
            for _, button in ipairs(row.buttons) do
                GW.UpdateTalentBadges(button)
            end
        end
    end
end

local function updateActiveSpec(self)
    if InCombatLockdown() then
        return
    end
    local spec = C_SpecializationInfo.GetSpecialization(false, isPetTalents, openSpec)
    local isCurrentSpec = IsActiveSpecSelected()
    local talentInfoQuery = {
        groupIndex = openSpec,
        isInspect = false,
        target = isPetTalents and "pet" or "player"
    }

    self.topBar.activateSpecGroup:SetShown(not isCurrentSpec and not isPetTalents)
    self.topBar.activeSpecIndicator:SetShown(isCurrentSpec and not isPetTalents)

    UpdateTrees(self, spec)
    UpdateClearInfo(self)

    for i = 1, GetNumSpecializations(false, isPetTalents) do
        local container = self.specs[i]
        local isActiveSpec = (i == spec)

        container.specIndex = i
        if i == spec then
            container.active = true
            container.info:Hide()
            container.background:SetDesaturated(false)
            container.icon.texture:SetDesaturated(false)
        else
            container.active = false
            container.info:Show()
            container.icon.texture:SetDesaturated(true)
            container.background:SetDesaturated(true)
        end
        if isPetTalents then
            container.active = false
            container.info:Show()
        end

        local lastIndex = -1
        local lastRowHadSelection = false

        for row = 1, maxTalentRows do
            local line = container.lines[row]
            line:Hide()

            if row == 1 then
                lastIndex = 2
                lastRowHadSelection = true
            end

            local sel = false
            local selectedIndex = -1

            for index = 1, talentsPerRow do
                local button = container.talentButtons[row].buttons[index]

                -- Query
                talentInfoQuery.tier = row
                talentInfoQuery.column = index
                local talentInfo = C_SpecializationInfo.GetTalentInfo(talentInfoQuery)

                if talentInfo then
                    button.spellId = talentInfo.spellID
                    button.icon:SetTexture(talentInfo.icon)
                    button.talentID = talentInfo.talentID
                    button.available = talentInfo.available
                    button.hasGoldBorder = talentInfo.hasGoldBorder
                    button.tier = row
                    button.selected = talentInfo.selected
                    button:SetID(talentInfo.talentID)
                    -- cache blizzards talent button, we need it for the secure /click routing
                    if not button.blizzardTalentButton then
                        button.blizzardTalentButton = _G["PlayerTalentFrameTalentsTalentRow" .. row .. "Talent" .. index]
                    end
                    button.blizzardTalentButton:SetID(talentInfo.talentID)

                    button:EnableMouse(isActiveSpec and isCurrentSpec)

                    local isPassive = IsPassiveSpell(talentInfo.spellID)
                    button.isOffGcd = GW.IsOffGcdSpell(talentInfo.spellID, isPassive)
                    button.gwBarSpellID = not isPassive and not isPetTalents and isActiveSpec and isCurrentSpec and talentInfo.selected and talentInfo.spellID or nil
                    GW.UpdateTalentBadges(button)
                    GW.SetSpellHover(button, isPassive)
                    if isPassive then
                        button.legendaryHighlight:SetTexture(passiveHighlight)
                        button.highlight:SetTexture(passiveHighlight)
                        button.icon:AddMaskTexture(button.mask)
                        button.outline:SetTexture(passiveOutline)
                    else
                        button.legendaryHighlight:SetTexture(activeHighlight)
                        button.highlight:SetTexture(activeHighlight)
                        button.icon:RemoveMaskTexture(button.mask)
                        button.outline:SetTexture(activeOutline)
                    end

                    -- Vorab merken, ob selektiert
                    if talentInfo.selected then
                        sel = true
                        selectedIndex = index
                    end
                end
            end

            for index = 1, talentsPerRow do
                local button = container.talentButtons[row].buttons[index]
                talentInfoQuery.tier = row
                talentInfoQuery.column = index
                local talentInfo = C_SpecializationInfo.GetTalentInfo(talentInfoQuery)

                if talentInfo then
                    if isActiveSpec and not isPetTalents then
                        -- Aktiver Spec
                        if sel then
                            -- Es wurde ein Talent ausgewählt
                            if talentInfo.selected then
                                button.highlight:Show()
                                button.legendaryHighlight:Hide()
                                button.icon:SetDesaturated(false)
                                button.icon:SetVertexColor(1, 1, 1, 1)
                                button:SetAlpha(1)
                            else
                                button.highlight:Hide()
                                button.legendaryHighlight:SetShown(talentInfo.hasGoldBorder)
                                button.icon:SetDesaturated(true)
                                button.icon:SetVertexColor(1, 1, 1, 0.4)
                                button:SetAlpha(0.5)
                            end
                        elseif button.available then
                            -- Kein Talent ausgewählt aber verfügbar
                            button.highlight:Show()
                            button.legendaryHighlight:Hide()
                            button.icon:SetDesaturated(false)
                            button.icon:SetVertexColor(1, 1, 1, 1)
                            button:SetAlpha(1)
                        else
                            -- Kein Talent ausgewählt aber verfügbar
                            button.highlight:Hide()
                            button.legendaryHighlight:Hide()
                            button.icon:SetDesaturated(true)
                            button.icon:SetVertexColor(1, 1, 1, 1)
                            button:SetAlpha(1)
                        end
                    else
                        -- Nicht aktiver Spec oder PetTalents
                        button.highlight:Hide()
                        button.legendaryHighlight:SetShown(talentInfo.hasGoldBorder)
                        button.icon:SetDesaturated(true)
                        button.icon:SetVertexColor(1, 1, 1, 0.1)
                        button:SetAlpha(0.5)
                    end
                end
            end

            -- Linien zeichnen, wenn aktiv und ausgewählt
            if isActiveSpec and sel and lastIndex ~= -1 and lastRowHadSelection then
                line:Show()
                setLineRotation(line, lastIndex, selectedIndex)
            end

            -- Zustand für nächste Reihe merken
            if sel then
                lastIndex = selectedIndex
                lastRowHadSelection = true
            else
                lastIndex = -1
                lastRowHadSelection = false
            end
        end
    end
end

local function SpecIconOnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(self:GetParent().tooltip, 1, 1, 1)
    if not self:GetParent().active and not isPetTalents  then
        GameTooltip:AddLine(TALENT_SPEC_CHANGE_AT_CLASS_TRAINER, RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b)
    end
    GameTooltip:SetMinimumWidth(300)
    GameTooltip:Show()
end

local function TalentButtonOnClick(self)
    if IsModifiedClick("CHATLINK") then
        if MacroFrameText and MacroFrameText:HasFocus() then
            local _, talentName = GetTalentInfoByID(self.talentID, openSpec)
            local spellName, subSpellName = GetSpellInfo(talentName)
            if spellName and not IsPassiveSpell(spellName) then
                if subSpellName and (strlen(subSpellName) > 0) then
                    ChatFrameUtil.InsertLink(spellName .. "(" .. subSpellName .. ")")
                else
                    ChatFrameUtil.InsertLink(spellName)
                end
            end
        else
            local link = GetTalentLink(self.talentID, false, openSpec)
            if link then
                ChatFrameUtil.InsertLink(link);
            end
        end
    end
    -- learning and unlearning run entirely through the secure "type1"/"type2" macro /clicks on
    -- Blizzards talent buttons, the actual learn is committed by the PlayerTalentFrame_SelectTalent hook
end

-- Blizzards left-click flow only stores the clicked talent as the rows selection and waits for the
-- Learn button, which GW2 UI does not have: commit the selection ourselves as soon as the talent is
-- learnable. Only RemoveTalent is protected, LearnTalents is callable from addon code.
local pendingLearnTalentID, pendingLearnTimeout

local function TryLearnPendingTalent()
    if not pendingLearnTalentID then
        return
    end
    if GetTime() > pendingLearnTimeout then
        pendingLearnTalentID = nil
        return
    end
    local _, _, _, selected, available = GetTalentInfoByID(pendingLearnTalentID, C_SpecializationInfo.GetActiveSpecGroup(false, isPetTalents))
    if selected then
        pendingLearnTalentID = nil
    elseif available then
        LearnTalents(pendingLearnTalentID)
        pendingLearnTalentID = nil
    end
    -- not yet available: the RemoveTalent from CONFIRM_UNLEARN_AND_SWITCH_TALENT is still in flight,
    -- wait for the next PLAYER_TALENT_UPDATE
end

local function TalentButtonOnEnter(self)
    if self:GetParent().active ~= true then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT", 0, 0)
    GameTooltip:ClearLines()
    GameTooltip:SetTalent(self.talentID)
    GW.AddSpellBadgeTooltipLines(self)
    GameTooltip:Show()
end

local function TalentButtonOnDragStart(self)
    if InCombatLockdown() or self.isPassive then
        return
    end
    PickupSpell(self.spellId)
end

local function ContainerOnUpdate(self, elapsed)
    if MouseIsOver(self) then
        local r = self.background:GetVertexColor()
        r = math.min(1, math.max(0, r + (1 * elapsed)))

        if not self.active then
            self.background:SetVertexColor(r, r, r, r)
        end
        return
    end
    if not self.active then
        self.background:SetVertexColor(0.7, 0.7, 0.7, 0.7)
    end
end
local function ContainerOnShow(self)
    self:SetScript("OnUpdate", ContainerOnUpdate)
end
local function ContainerOnHide(self)
    self:SetScript("OnUpdate", nil)
end
local function ContainerOnClick(self)
    local currentSpec = C_SpecializationInfo.GetSpecialization(nil, isPetTalents, openSpec)
    if (isPetTalents and self.specIndex ~= currentSpec and IsPetActive()) or ((not currentSpec or currentSpec > GetNumSpecializations(false, isPetTalents)) and C_SpecializationInfo.CanPlayerUseTalentSpecUI()) then
        GW.ShowPopup({text = CONFIRM_LEARN_SPEC, OnAccept = function() SetSpecialization(self.specIndex, isPetTalents) end, button1 = YES, button2 = NO})
    end
end

local function LoadTalents(tabContainer)
    TalentFrame_LoadUI()

    hooksecurefunc("PlayerTalentFrame_SelectTalent", function(tier, id)
        local talentRow = PlayerTalentFrameTalents["tier" .. tier]
        if not talentRow or talentRow.selectionId ~= id then
            return -- SelectTalent is a toggle: this call deselected, nothing to learn
        end
        talentRow.selectionId = nil -- consume the selection, otherwise the next click on this talent only toggles it off
        pendingLearnTalentID = id
        pendingLearnTimeout = GetTime() + 5
        TryLearnPendingTalent()
    end)
    local talentWindow = CreateFrame("Frame", "GwTalentFrame", tabContainer, "GwCharacterTabContainerTemplate")
    local talentContainer = CreateFrame('Frame', 'GwTalentSpecFrame', talentWindow, 'SecureHandlerStateTemplate,GwTalentFrame')

    talentContainer.title:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Header, "SHADOW")
    talentContainer.title:SetTextColor(1, 1, 1, 1)
    talentContainer.title:SetText(SPECIALIZATION)
    talentContainer.topBar.activeSpecIndicator:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Header, "OUTLINE")
    talentContainer.topBar.activeSpecIndicator:SetTextColor(63 / 255, 205 / 255, 75 / 255)
    talentContainer.topBar.unspentPoints:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal, "OUTLINE")
    talentContainer.topBar.unspentPoints:SetTextColor(0.87, 0.74, 0.29, 1)
    talentContainer.topBar.clearInfo:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Small, "OUTLINE")
    talentContainer.topBar.clearInfo:SetTextColor(1, 1, 1)
    talentContainer.specs = {}
    talentContainer:Show()

    -- setup specs
    local txR, txT, txH, txMH
    txR = 588 / 1024
    txH = 140
    txMH = 512
    local specs = GetNumSpecializations()
    if specs > 3 then
        txMH = 1024
    end

    for i = 1, specs do
        local container = CreateFrame("Button", nil, talentContainer, "GwSpecFrame")

        container:RegisterForClicks("AnyUp")
        local mask = UIParent:CreateMaskTexture()
        mask:SetPoint("CENTER", container.icon, "CENTER", 0, 0)
        mask:SetTexture("Interface/AddOns/GW2_UI/textures/talents/passive_border.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetSize(80, 80)
        container.icon.texture:AddMaskTexture(mask)
        container:SetScript("OnEnter", nil)
        container:SetScript("OnLeave", nil)
        container:SetScript("OnUpdate", nil)
        container:SetScript("OnShow", ContainerOnShow)
        container:SetScript("OnHide", ContainerOnHide)
        container:SetScript("OnClick", ContainerOnClick)
        container.icon:SetScript("OnMouseDown", function() ContainerOnClick(container) end)
        container.icon:SetScript("OnEnter", SpecIconOnEnter)
        container.icon:SetScript("OnLeave", GameTooltip_Hide)
        container:SetPoint("TOPLEFT", talentContainer, "TOPLEFT", 10, (-140 * i) + 60)

        container.spec = i
        container.spellPreviewButton = {}
        container.talentButtons = {}
        container.lines = {}

        txT = (i - 1) * txH
        container.background:SetTexture("Interface/AddOns/GW2_UI/textures/talents/art/" .. GW.myClassID)
        container.background:SetTexCoord(0, txR, txT / txMH, (txT + txH) / txMH)

        for row = 1, maxTalentRows do
            local fistOnRow
            local line = CreateFrame("Frame", nil, container, "GwTalentLine")
            line:SetPoint("TOPLEFT", container, "TOPLEFT", 110 + ((65 * row) - (88)), -10)
            tinsert(container.lines, line)
            container.talentButtons[row] = {}
            container.talentButtons[row].buttons = {}

            for index = 1, talentsPerRow do
                local talentButton = CreateFrame("Button", nil, container, "GwTalentButton")
                talentButton:SetScript("OnEnter", TalentButtonOnEnter)
                talentButton:SetScript("OnLeave", GameTooltip_Hide)
                talentButton:SetScript("OnDragStart", TalentButtonOnDragStart)
                talentButton:HookScript("OnClick", TalentButtonOnClick)

                talentButton:RegisterForClicks("AnyDown")
                talentButton:RegisterForDrag("LeftButton")
                talentButton:SetAttribute("type1", "macro")
                talentButton:SetAttribute("type2", "macro")
                talentButton:SetAttribute('macrotext1', '/click PlayerTalentFrameTalentsTalentRow'..row..'Talent'..index .. " LeftButton")
                talentButton:SetAttribute('macrotext2', '/click PlayerTalentFrameTalentsTalentRow'..row..'Talent'..index .. " RightButton")
                talentButton:SetPoint("TOPLEFT", container, "TOPLEFT", 110 + ((65 * row) - (38)), -10 + ((-42 * index) + 40))
                talentButton.mask = talentButton:CreateMaskTexture()
                talentButton.mask:SetPoint("CENTER", talentButton, "CENTER", 0, 0)
                talentButton.mask:SetTexture("Interface/AddOns/GW2_UI/textures/talents/passive_border.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                talentButton.mask:SetSize(34, 34)
                GW.CreateSpellBadges(talentButton)

                talentButton.row = row
                talentButton.column = index

                if fistOnRow == nil then
                    fistOnRow = talentButton
                end

                tinsert(container.talentButtons[row].buttons, talentButton)
            end
            if i == 1 then
                local numberDisplay = CreateFrame("Frame", "GwTalentsLevelLabel" .. row, talentContainer, "GwTalentsLevelLabel")
                numberDisplay.title:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
                numberDisplay.title:SetTextColor(0.7, 0.7, 0.7, 1)
                numberDisplay.title:SetShadowColor(0, 0, 0, 0)
                numberDisplay.title:SetShadowOffset(1, -1)
                numberDisplay:SetPoint("BOTTOM", fistOnRow, "TOP", 0, 10)
                numberDisplay.title:SetText(select(3, GetTalentTierInfo(row, C_SpecializationInfo.GetActiveSpecGroup(false, isPetTalents))))
            end
        end

        tinsert(talentContainer.specs, container)
    end

    updateActiveSpec(talentContainer)

    talentContainer.topBar.activateSpecGroup:SetScript("OnClick", function()
        if openSpec then
            C_SpecializationInfo.SetActiveSpecGroup(openSpec)
        end
    end)

    talentContainer:RegisterEvent("PLAYER_TALENT_UPDATE")
    talentContainer:RegisterEvent("PET_TALENT_UPDATE")
    talentContainer:RegisterEvent("PET_SPECIALIZATION_CHANGED")
    talentContainer:RegisterUnitEvent("UNIT_LEVEL", "player")
    talentContainer:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    talentContainer:RegisterEvent("TALENT_GROUP_ROLE_CHANGED")
    talentContainer:RegisterEvent("PREVIEW_TALENT_POINTS_CHANGED")
    talentContainer:RegisterEvent("PREVIEW_PET_TALENT_POINTS_CHANGED")
    talentContainer:RegisterEvent("PREVIEW_TALENT_PRIMARY_TREE_CHANGED")
    talentContainer:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE")
    talentContainer:RegisterEvent("PLAYER_ENTERING_WORLD")
    talentContainer:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    talentContainer:RegisterEvent("BAG_UPDATE_DELAYED")
    talentContainer:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    talentContainer:SetScript('OnEvent', function(_, event)
        if event == "ACTIONBAR_SLOT_CHANGED" then
            if talentContainer:IsVisible() then RefreshBadges(talentContainer) end
            return
        end
        C_Timer.After(0.1, function() talentContainer.topBar.unspentPoints:SetFormattedText(UNSPENT_TALENT_POINTS, UnitCharacterPoints("player") .. " |TInterface/AddOns/GW2_UI/textures/icons/talent-icon.png:24:24:0:0:0.1875:0.828125:0.1875:0.828125|t") end)

        if event == "PLAYER_SPECIALIZATION_CHANGED" then
            local activeTalentGroup = C_SpecializationInfo.GetActiveSpecGroup(false, isPetTalents)
            talentContainer.fmMenu.items.spec1:SetText(activeTalentGroup == 1 and SPECIALIZATION_PRIMARY_ACTIVE or SPECIALIZATION_PRIMARY)
            talentContainer.fmMenu.items.spec2:SetText(activeTalentGroup == 2 and SPECIALIZATION_SECONDARY_ACTIVE or SPECIALIZATION_SECONDARY)
            updateActiveSpec(talentContainer)
        elseif event == "BAG_UPDATE_DELAYED" then
            UpdateClearInfo(talentContainer)
        elseif event == "PLAYER_TALENT_UPDATE" then
            TryLearnPendingTalent()
            updateActiveSpec(talentContainer)
        else
            updateActiveSpec(talentContainer)
        end
    end)
    talentContainer:SetScript('OnShow', function()
        if InCombatLockdown() then return end
        updateActiveSpec(talentContainer)
    end)
    hooksecurefunc('ToggleTalentFrame', function()
        if InCombatLockdown() then return end
        GwCharacterWindow:SetAttribute("keytoggle", true)
        GwCharacterWindow:SetAttribute("windowpanelopen", "talents")
    end)

    -- setup a menu frame
    local activeTalentGroup = C_SpecializationInfo.GetActiveSpecGroup(false, isPetTalents)
    local fmMenu = CreateFrame("Frame", "GWTalemtsMenu", talentWindow, "GwCharacterPanelMenuTemplate")
    fmMenu.items = {}
    talentContainer.fmMenu = fmMenu

    local item = CreateFrame("Button", nil, fmMenu, "GwCharacterPanelMenuButtonTemplate,SecureActionButtonTemplate")
    item:SetAttribute("macrotext", "/click PlayerSpecTab1")
    item:SetAttribute("type", "macro")
    item:RegisterForClicks("AnyDown")
    PlayerSpecTab1:HookScript("OnClick", function()
        openSpec                      = 1
        isPetTalents                  = false
        updateActiveSpec(talentContainer)
        GlyphFrame:Show()
    end)
    item:SetText(activeTalentGroup == 1 and SPECIALIZATION_PRIMARY_ACTIVE or SPECIALIZATION_PRIMARY)
    item:ClearAllPoints()
    item:SetPoint("TOPLEFT", fmMenu, "TOPLEFT")
    fmMenu.items.spec1 = item

    item = CreateFrame("Button", nil, fmMenu, "GwCharacterPanelMenuButtonTemplate,SecureActionButtonTemplate")
    item:SetAttribute("macrotext", "/click PlayerSpecTab2")
    item:SetAttribute("type", "macro")
    item:RegisterForClicks("AnyDown")
    PlayerSpecTab2:HookScript("OnClick", function()
        openSpec                      = 2
        isPetTalents                  = false
        updateActiveSpec(talentContainer)
        GlyphFrame:Show()
    end)
    item:SetText(activeTalentGroup == 2 and SPECIALIZATION_SECONDARY_ACTIVE or SPECIALIZATION_SECONDARY)
    item:ClearAllPoints()
    item:SetPoint("TOPLEFT", fmMenu.items.spec1, "BOTTOMLEFT")
    fmMenu.items.spec2 = item

    item = CreateFrame("Button", nil, fmMenu, "GwCharacterPanelMenuButtonTemplate,SecureActionButtonTemplate")
    item:SetAttribute("macrotext", "/click PlayerTalentFrameTab1\n/click PlayerTalentFrameTab4")
    item:SetAttribute("type", "macro")
    item:RegisterForClicks("AnyDown")
    PlayerTalentFrameTab4:HookScript("OnClick", function()
        openSpec                      = C_SpecializationInfo.GetActiveSpecGroup(false, true)
        isPetTalents                  = true
        updateActiveSpec(talentContainer)
        GlyphFrame:Show()
    end)
    item:SetText(PET)
    item:ClearAllPoints()
    item:SetPoint("TOPLEFT", fmMenu.items.spec2, "BOTTOMLEFT")
    fmMenu.items.specPet = item
    fmMenu.items.specPet:SetShown(GW.myclass == "HUNTER")

    GW.CharacterMenuButton_OnLoad(fmMenu.items.spec1, false)
    GW.CharacterMenuButton_OnLoad(fmMenu.items.spec2, true)
    GW.CharacterMenuButton_OnLoad(fmMenu.items.specPet, false)
end
GW.LoadTalents = LoadTalents
