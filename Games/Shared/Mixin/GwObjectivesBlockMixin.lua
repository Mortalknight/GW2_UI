---@class GW2
local GW = select(2, ...)

GwObjectivesBlockTemplateMixin = {}
local FALLBACK_WHITE = GW.Colors.FallbackWhite
local DIM_RED = DIM_RED_FONT_COLOR
local WHITE_R, WHITE_G, WHITE_B, WHITE_A = FALLBACK_WHITE:GetRGBA()
local DIM_RED_R, DIM_RED_G, DIM_RED_B, DIM_RED_A = DIM_RED:GetRGBA()

function GwObjectivesBlockTemplateMixin:UpdateBlockObjectives()
    -- override per module
end

function GwObjectivesBlockTemplateMixin:UpdateBlock()
    -- override per module
end

function GwObjectivesBlockTemplateMixin:UpdateFindGroupButton(id, isScenario)
    local hasButton
    if not isScenario then
        hasButton = QuestUtil.CanCreateQuestGroup(id)
    else
        hasButton = C_LFGList.CanCreateScenarioGroup(id)
    end
    -- the same key for apply AND hide: a pending show for a quest this block no longer
    -- carries is overwritten instead of firing later against the wrong content
    local queueKey = self.secureGroupButton and ("gw_secure_groupbutton_" .. (self.index or 0) .. "_" .. self:GetParent():GetName())

    if hasButton and not isScenario and self.secureGroupButton then
        self.groupButton:Hide()
        -- the attribute write runs through the restricted environment and only works out
        -- of combat, so it goes through the combat queue like the other tracker buttons
        GW.CombatQueue:Queue(queueKey, function(btn, questID)
            if GW.SetSecureAttribute(btn, "questID", questID) then
                btn:Show()
            end
        end, {self.secureGroupButton, id})
    elseif hasButton then
        if self.secureGroupButton then
            GW.CombatQueue:Queue(queueKey, self.secureGroupButton.Hide, {self.secureGroupButton})
        end
        self.groupButton:SetUp(id, isScenario)
        self.groupButton:Show()
    else
        self.groupButton:Hide()
        if self.secureGroupButton then
            GW.CombatQueue:Queue(queueKey, self.secureGroupButton.Hide, {self.secureGroupButton})
        end
    end
end

function GwObjectivesBlockTemplateMixin:OnEnter()
    if not self.hover then
        local parent = self:GetParent()
        local r, g, b = parent.Header:GetTextColor()
        parent._oldHeaderR, parent._oldHeaderG, parent._oldHeaderB = r, g, b
        parent.Header:SetTextColor(r * 2, g * 2, b * 2)
        self = parent
    end

    self.hover:Show()

    if self.objectiveBlocks then
        for _, v in ipairs(self.objectiveBlocks) do
            if not v.StatusBar.notHide and not v.StatusBar.progress:IsShown() then
                v.StatusBar.progress:Show()
            end
        end
    else
        -- here we have a frame pool
        for frame in self.objectivesPool:EnumerateActive() do
            if not frame.StatusBar.notHide and not frame.StatusBar.progress:IsShown() then
                frame.StatusBar.progress:Show()
            end
        end
    end

    if self.gwHasSuperTrackPin then
        self.superTrackButton:Show()
    end

    if self.isSuperTracked then
        self.hover:SetAlpha(0.7)
        self.hover:SetTexCoord(0, 1, 0, 1)
    else
        GW.AddToAnimation(
            (self.animationName or self:GetDebugName()) .. "hover",
            0,
            1,
            GetTime(),
            0.2,
            function(step)
                self.hover:SetAlpha(math.max((step - 0.3), 0))
                self.hover:SetTexCoord(0, step, 0, 1)
            end
        )
    end
    if self.event then
        self:TryShowRewardsTooltip()
    elseif GW.isModern and IsInGroup() and self.questID then
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", 0, 0)
        GameTooltip:SetOwner(self, "ANCHOR_PRESERVE")
        GameTooltip:SetQuestPartyProgress(self.questID)
        EventRegistry:TriggerEvent("OnQuestBlockHeader.OnEnter", self, self.questID, true)
    end
end

function GwObjectivesBlockTemplateMixin:OnLeave()
    if not self.hover then
        local parent = self:GetParent()
        if parent._oldHeaderR ~= nil then
            parent.Header:SetTextColor(parent._oldHeaderR, parent._oldHeaderG, parent._oldHeaderB)
        end
        self = parent
    end
    if not self.isSuperTracked then
        self.hover:Hide()
    end

    -- IsMouseOver, not focus: the pin sits inside the block rect, so moving onto it fires
    -- this handler and would hide the button under the cursor
    if self.gwHasSuperTrackPin and not self.isSuperTracked and not self:IsMouseOver() then
        self.superTrackButton:Hide()
    end

    if self.objectiveBlocks then
        for _, v in ipairs(self.objectiveBlocks) do
            if not v.StatusBar.notHide and v.StatusBar.progress:IsShown() then
                v.StatusBar.progress:Hide()
            end
        end
    else
        -- here we have a frame pool
        for frame in self.objectivesPool:EnumerateActive() do
            if not frame.StatusBar.notHide and frame.StatusBar.progress:IsShown() then
                frame.StatusBar.progress:Hide()
            end
        end
    end

    GW.StopAnimation((self.animationName or self:GetDebugName()) .. "hover")
    GameTooltip_Hide()
end

function GwObjectivesBlockTemplateMixin:OnLoad()
    self:ApplyLayoutStyle()
    self.superTrackButton:HookScript("OnShow", function() self.turnInIcon:Hide() end)
    self.superTrackButton:HookScript("OnHide", function() self.turnInIcon:SetShown(self.isTurnInReady == true) end)

    self.turnin:SetScript("OnShow", self.turnin.WiggleAnimation)
    self.turnin:SetScript("OnHide", function(btn) GW.StopAnimation(btn:GetDebugName()) end)
    self.turnin:SetScript("OnClick",function(btn)
        if GW.isModern then
            ShowQuestComplete(self.questID)
        else
            ShowQuestComplete(self.questLogIndex)
        end
        RemoveAutoQuestPopUp(self.questID)
        btn:Hide()
    end)
    self.popupQuestAccept:SetScript("OnShow", self.popupQuestAccept.WiggleAnimation)
    self.popupQuestAccept:SetScript("OnHide", function(btn) GW.StopAnimation(btn:GetDebugName()) end)
    self.popupQuestAccept:SetScript("OnClick", function(btn)
         if GW.isModern then
            ShowQuestOffer(self.questID)
        else
            ShowQuestOffer(self.questLogIndex)
        end
            RemoveAutoQuestPopUp(self.questID)
            btn:Hide()
        end)
    self.groupButton:SetScript("OnClick", self.groupButton.OnClick)
    self.groupButton:SetScript("OnEnter", self.groupButton.OnEnter)
    self.groupButton:SetScript("OnLeave", self.groupButton.OnLeave)

    if GW.isModern and QuestObjectiveFindGroupButtonMixin then
        local secureButton = CreateFrame("Button", nil, self, "QuestObjectiveFindGroupButtonTemplate")
        secureButton:SetSize(25, 25)
        secureButton:SetPoint("TOPRIGHT", self, "TOPLEFT", 0, -25)
        secureButton:Hide()
        -- restyle to the GW look of the old button (texture swaps do not taint)
        secureButton.Icon:Hide()
        local tex = "Interface/AddOns/GW2_UI/textures/icons/lfdmicrobutton-down.png"
        secureButton:SetNormalTexture(tex)
        secureButton:SetPushedTexture(tex)
        secureButton:SetDisabledTexture(tex)
        secureButton:SetHighlightTexture(tex, "ADD")
        self.secureGroupButton = secureButton
    end

    self.turnin:SetScale(GwQuestTracker:GetScale() * 0.9)
    self.popupQuestAccept:SetScale(GwQuestTracker:GetScale() * 0.9)
    self.groupButton:SetScale(GwQuestTracker:GetScale() * 0.9)
    if self.secureGroupButton then
        self.secureGroupButton:SetScale(GwQuestTracker:GetScale() * 0.9)
    end

    -- hooks for scaling
    hooksecurefunc(GwQuestTracker, "SetScale", function(_, scale)
        self.turnin:SetScale(scale * 0.9)
        self.popupQuestAccept:SetScale(scale * 0.9)
        self.groupButton:SetScale(scale * 0.9)
        if self.secureGroupButton then
            self.secureGroupButton:SetScale(scale * 0.9)
        end
    end)
end

function GwObjectivesBlockTemplateMixin:ApplyLayoutStyle()
    local compact = GW.IsObjectivesTrackerCompactMode()
    local headerHeight = compact and 20 or 30

    self.Header:GwSetFontTemplate(DAMAGE_TEXT_FONT, compact and GW.Enum.TextSizeType.Small or GW.Enum.TextSizeType.Normal)
    self.SubHeader:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    self.Header:SetHeight(headerHeight)
    self.SubHeader:SetHeight(headerHeight)
    self.Difficulty:SetHeight(headerHeight)
    self.SubHeader:ClearAllPoints()
    self.SubHeader:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, compact and -17 or -25)
end

local SUPER_TRACK_TITLE_INSET = 32

local function SetTitleRightInset(block, inset)
    block.Header:ClearAllPoints()
    block.Header:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
    block.Header:SetPoint("TOPRIGHT", block, "TOPRIGHT", -inset, 0)
end

GwObjectivesSuperTrackButtonMixin = {}

function GwObjectivesSuperTrackButtonMixin:OnClick()
    local questID = self:GetParent().questID
    if not questID then
        return
    end

    if C_SuperTrack.GetSuperTrackedQuestID() == questID then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        C_SuperTrack.ClearAllSuperTracked()
    else
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        C_SuperTrack.SetSuperTrackedQuestID(questID)
    end
end

function GwObjectivesSuperTrackButtonMixin:OnEnter()
    local questID = self:GetParent().questID
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(C_SuperTrack.GetSuperTrackedQuestID() == questID and STOP_SUPER_TRACK_QUEST or SUPER_TRACK_QUEST,
        GW.Colors.TextColors.LightHeader:GetRGB())
    GameTooltip:Show()
end

function GwObjectivesSuperTrackButtonMixin:OnLeave()
    GameTooltip_Hide()
end

function GwObjectivesBlockTemplateMixin:UpdateSuperTrackButton(isSuperTracked, iconType)
    local button = self.superTrackButton
    if not button then
        return
    end
    if not self.questID then
        self.gwHasSuperTrackPin = nil
        button:Hide()
        SetTitleRightInset(self, 0)
        return
    end

    local icon = GW.GetObjectivesTypeIcon(iconType) or GW.GetObjectivesTypeIcon(GW.Enum.ObjectivesNotificationType.Quest)
    if not icon then
        button:Hide()
        return
    end

    button.icon:SetTexture("Interface/AddOns/GW2_UI/textures/icons/" .. icon.tex .. ".png")
    button.icon:SetTexCoord(icon.l, icon.r, icon.t, icon.b)
    button.icon:SetDesaturated(true)
    button.icon:SetVertexColor(self.color.r, self.color.g, self.color.b, isSuperTracked and 1 or 0.7)

    -- only the tracked quest keeps its pin, the others appear on hover (OnEnter/OnLeave)
    self.gwHasSuperTrackPin = true
    button:SetShown(isSuperTracked)

    -- the inset stays regardless: reserved space keeps titles from reflowing on hover
    SetTitleRightInset(self, SUPER_TRACK_TITLE_INSET)
end

function GwObjectivesBlockTemplateMixin:UpdateTurnInIcon(isComplete)
    self.isTurnInReady = isComplete and GW.settings.objectives.turnInIcon
    self.turnInIcon:SetShown(self.isTurnInReady and not self.superTrackButton:IsShown())
    if not self.gwHasSuperTrackPin then
        SetTitleRightInset(self, self.isTurnInReady and SUPER_TRACK_TITLE_INSET or 0)
    end
end

function GwObjectivesBlockTemplateMixin:SetBlockColorByKey(type)
    self.color = GW.Colors.ObjectivesTypeColors[type]
end

function GwObjectivesBlockTemplateMixin:GetObjectiveBlock(index, firstObjectivesYValue, rowYOffset)
    local objective = self.objectiveBlocks and self.objectiveBlocks[index]
    if objective then
        objective:ClearAllPoints()
        if index == 1 then
            objective:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, (firstObjectivesYValue or GW.GetObjectivesFirstObjectiveOffset()))
        else
            objective:SetPoint("TOPRIGHT", self.objectiveBlocks[index - 1], "BOTTOMRIGHT", 0, rowYOffset or 0)
        end
        -- fonts and the row internal anchors only depend on the compact mode setting,
        -- re-applying them on every content update is the expensive part of row reuse
        if objective.gwLayoutGeneration ~= GW.ObjectivesTrackerState.layoutGeneration then
            objective.gwLayoutGeneration = GW.ObjectivesTrackerState.layoutGeneration
            objective:ApplyLayoutStyle()
        end
        objective:SetScript("OnUpdate", nil)
        objective:SetScript("OnEnter", nil)
        objective:SetScript("OnLeave", nil)
        objective.isMythicKeystone = false
        objective.ObjectiveText:SetText("")

        return objective
    end

    local newObjective = CreateFrame("Frame", nil, self, "GwQuesttrackerObjectiveTemplate")
    newObjective:SetParent(self)
    tinsert(self.objectiveBlocks, newObjective)

    if index == 1 then
        newObjective:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, (firstObjectivesYValue or GW.GetObjectivesFirstObjectiveOffset()))
    else
        newObjective:SetPoint("TOPRIGHT", self.objectiveBlocks[index - 1], "BOTTOMRIGHT", 0, 0)
    end

    newObjective.StatusBar:SetStatusBarColor(self.color.r, self.color.g, self.color.b)
    newObjective.ObjectiveText:SetText("")

    newObjective.notChangeSize = true
    newObjective.hasObjectToHide = false
    newObjective.objectToHide = nil
    newObjective.resetParent = false
    newObjective.isMythicKeystone = false

    newObjective:ApplyLayoutStyle()
    newObjective.gwLayoutGeneration = GW.ObjectivesTrackerState.layoutGeneration

    return newObjective
end

local function GetObjectiveTextHeight(objectiveText)
    local textHeight = objectiveText:GetStringHeight() or 0
    local lineHeight = objectiveText:GetLineHeight() or 0
    local lineCount = objectiveText:GetNumLines() or 1

    if lineHeight > 0 and lineCount > 0 then
        textHeight = math.max(textHeight, lineHeight * lineCount)
    end

    return textHeight
end

-- Books what a row contributes to the block height. A row offset is negative: it pushes
-- the row further down, so it enlarges the block by its own magnitude. Deriving that here
-- instead of hard coding the number at every caller keeps block.height and the real
-- geometry in sync - an unaccounted offset makes the block too short and its last row
-- bleeds into the tracker section below.
function GwObjectivesBlockTemplateMixin:AccountObjectiveRow(row, rowYOffset)
    self.height = self.height + row:GetHeight()
    if self.numObjectives > 1 and rowYOffset then
        self.height = self.height - rowYOffset
    end
end

function GwObjectivesBlockTemplateMixin:AddObjective(text, options)
    if not text then return end
    self.numObjectives = self.numObjectives + 1
    local objectiveBlock = self:GetObjectiveBlock(self.numObjectives, options.firstObjectivesYValue, options.rowYOffset)
    local precentageComplete = 0
    local objectiveText = objectiveBlock.ObjectiveText
    local statusBar = objectiveBlock.StatusBar

    -- widget partition ticks are re-applied by their caller (see the scenario
    -- status bar widgets) — clear stale ones from objective block reuse
    if statusBar.gwPartitions then
        for _, tick in ipairs(statusBar.gwPartitions) do
            tick:Hide()
        end
    end

    objectiveBlock:Show()
    local formattedText = text
    if options.isReceip then
        if options.qty and options.qty < options.totalqty then
            formattedText = GW.GetLocalizedNumber(options.qty) .. "/" .. GW.GetLocalizedNumber(options.totalqty) .. " " .. text
        end
    elseif options.isAchievement then
        formattedText = GW.FormatObjectiveNumbers(text)
    end
    objectiveText:SetText(formattedText)
    local textHeight = GetObjectiveTextHeight(objectiveText)
    objectiveText:SetHeight(textHeight + GW.GetObjectivesTextPadding())

    if objectiveBlock.hasObjectToHide then
        if objectiveBlock.resetParent then objectiveBlock.objectToHide.SetParent = nil end
        objectiveBlock.objectToHide:SetParent(GW.HiddenFrame)
        if objectiveBlock.resetParent then objectiveBlock.objectToHide.SetParent = GW.NoOp end
    end

    objectiveBlock.isMythicKeystone = options.isMythicKeystone

    if options.isAchievement then
        if options.eligible then
            if options.finished then
                if options.useCompletedLine then
                    objectiveText:SetTextColor(0.72, 0.72, 0.72, 0.7)
                else
                    objectiveText:SetTextColor(0.8, 0.8, 0.8, 0.7)
                end
            else
                objectiveText:SetTextColor(WHITE_R, WHITE_G, WHITE_B, WHITE_A)
            end
        else
            objectiveText:SetTextColor(DIM_RED_R, DIM_RED_G, DIM_RED_B, DIM_RED_A)
        end
    else
        if options.finished then
            if options.useCompletedLine then
                objectiveText:SetTextColor(0.72, 0.72, 0.72, 0.7)
            else
                objectiveText:SetTextColor(0.8, 0.8, 0.8, 0.7)
            end
        else
            objectiveText:SetTextColor(WHITE_R, WHITE_G, WHITE_B, WHITE_A)
        end
    end

    objectiveBlock:SetCompletedLineState(options.finished and options.useCompletedLine)

    if options.objectiveType == "progressbar" then
        local progressValue = options.qty or (self.questID and GetQuestProgressBarPercent(self.questID)) or 0
        statusBar:SetMinMaxValues(0, 100)
        statusBar:SetValue(progressValue)
        statusBar:SetShown(options.isMythicKeystone or options.overrideShowStatusbarSetting or GW.settings.objectives.statusBars)
        objectiveBlock.progress = progressValue / 100
        statusBar.precentage = true
        precentageComplete = objectiveBlock.progress
    elseif GW.ParseObjectiveString(objectiveBlock, text, options.qty, options.totalqty, (options.overrideShowStatusbarSetting or options.isMythicKeystone)) then
        precentageComplete = objectiveBlock.progress
    else
        statusBar:Hide()
    end

    -- The row holds what ApplyLayoutStyle anchors into it: the text offset, the text rect,
    -- an optional status bar stacked below it - plus exactly ONE spacing to the next row.
    -- Counting that spacing twice for bar rows was why rows without a bar ended up with no
    -- gap at all while bar rows had one.
    local h = GW.GetObjectivesRowTextOffset() + textHeight + GW.GetObjectivesTextPadding()
    local ownWhitespace = GW.GetObjectivesTextPadding()
    if statusBar:IsShown() then
        -- the bar sits inside the space the text padding would leave empty
        h = h + GW.GetObjectivesStatusBarGap() + statusBar:GetHeight()
        ownWhitespace = 0
    end
    -- The gap to the next row is what is left of the target once the whitespace this row
    -- already carries below its content and the next row's text offset are subtracted.
    -- Block separation is NOT part of it, that is added once per block in LayoutBlocks.
    h = h + math.max(GW.GetObjectivesRowGap() - ownWhitespace - GW.GetObjectivesRowTextOffset(), 0)
    objectiveBlock:SetHeight(h)

    -- a bar without a label sits centered in the row: the text rect it hangs under is
    -- sized so that the bar center lands on the row center
    if statusBar:IsShown() and strtrim(text) == "" then
        local textRect = (h - statusBar:GetHeight()) / 2 - GW.GetObjectivesStatusBarGap() - GW.GetObjectivesRowTextOffset()
        objectiveText:SetHeight(math.max(textRect, 1))
    end

    if options.timerShown then
        objectiveBlock:AddTimer(options.duration, options.startTime)
    else
        objectiveBlock.TimerBar:Hide()
        objectiveBlock.TimerBar:SetScript("OnUpdate", nil)
    end

    self:AccountObjectiveRow(objectiveBlock, options.rowYOffset)

    return precentageComplete
end

function GwObjectivesBlockTemplateMixin:IsQuestAutoTurnInOrAutoAccept(blockQuestID, checkType, isComplete, isAutoComplete)
    for i = 1, GetNumAutoQuestPopUps() do
        local questID, popUpType = GetAutoQuestPopUp(i)
        if blockQuestID and questID and popUpType and popUpType == checkType and blockQuestID == questID then
            return true
        end
    end

    --fallback for cata
    if GW.Mists and checkType == "COMPLETE" and isComplete and isAutoComplete then
        return true
    end

    return false
end

local function InitItemButton(button)
    button:Hide()
    button.NormalTexture:SetTexture(nil)
    button.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    button.Icon = button.icon
    GW.HandleItemButtonCrop(button)
    button.HotKey:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Small, "OUTLINE", 10)
    Mixin(button, GwObjectivesItemButtonMixin)
    button:SetAttribute("type1", "item")
    button:SetAttribute("type2", "stop")
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetScript("OnLeave", GameTooltip_Hide)
    button:SetScript("OnEnter", button.OnEnter)
    button:SetScript("OnShow", button.OnShow)
    button:SetScript("OnHide", button.OnHide)
    button:SetScript("OnEvent", button.OnEvent)
end

local function ResetItemButton(_, button)
    button:Hide()
    button:ClearAllPoints()
    button:SetScript("OnUpdate", nil)
    button.itemID, button.questID, button.itemName = nil, nil, nil
end

-- secure buttons, a block can appear in combat: only the functions below use the pool, they run through the combat queue
local itemButtonPool
function GwObjectivesBlockTemplateMixin:AcquireActionButton()
    itemButtonPool = itemButtonPool or CreateFramePool("Button", GwQuestTracker, "GwQuestItemTemplate", ResetItemButton, false, InitItemButton)
    self.actionButton = self.actionButton or itemButtonPool:Acquire()
    return self.actionButton
end

function GwObjectivesBlockTemplateMixin:ReleaseActionButton()
    if self.actionButton then
        itemButtonPool:Release(self.actionButton)
        self.actionButton = nil
    end
end

function GwObjectivesBlockTemplateMixin:UpdateObjectiveActionButton()
    self.hasItem = false

    -- the buttons hang on the static tracker, not on the blocks - a collapsed
    -- container or a hidden block has to hide them explicitly
    local container = self:GetParent()
    if (container and container.collapsed) or not self:IsShown() then
        self:ReleaseActionButton()
        return
    end

    if GW.isModern or GW.Mists or GW.TBC or GW.Wrath then
        if self.questLogIndex then
            local link, item, charges, showWhenComplete = GetQuestLogSpecialItemInfo(self.questLogIndex)
            local isComplete = GW.isModern and (self.questID and GW.QuestCache:Get(self.questID):IsComplete()) or self.isComplete
            if item and (not isComplete or showWhenComplete) then
                local btn = self:AcquireActionButton()
                self.hasItem = true
                btn.questLogIndex = self.questLogIndex
                btn.charges = charges
                btn.rangeTimer = -1
                SetItemButtonTexture(btn, item)
                SetItemButtonCount(btn, charges)
                btn:UpdateCooldown()
                btn:SetAttribute("type", "item")
                btn:SetAttribute("item", link)
                btn:SetScript("OnUpdate", btn.OnUpdate)
                btn:Show()
                self:UpdateObjectiveActionButtonPosition()
                return
            end
        end
        self:ReleaseActionButton()
    elseif GW.Classic then
        local btn = self.sourceItemId and not self.isComplete and self:AcquireActionButton()
        if btn and btn:SetItem(self) then
            btn:SetScript("OnUpdate", btn.OnUpdate)
            btn:Show()
            self.hasItem = true
            self:UpdateObjectiveActionButtonPosition()
        else
            self:ReleaseActionButton()
        end
    end
end

function GwObjectivesBlockTemplateMixin:UpdateScenarioSpell(spellInfo)
    spellInfo = spellInfo or {}
    self.hasItem = spellInfo[1] ~= nil
    self.spellButtons = self.spellButtons or {}

    for i, data in ipairs(spellInfo) do
        local btn = self.spellButtons[i]
        if not btn then
            -- the others are children of the first button: they move and hide with it
            btn = CreateFrame("Button", nil, self.actionButton or GwQuestTracker, "GwQuestItemTemplate")
            InitItemButton(btn)
            Mixin(btn, ScenarioSpellButtonMixin)
            btn:SetScript("OnEnter", btn.OnEnter)
            btn:SetScript("OnEvent", btn.UpdateCooldown)
            btn:RegisterEvent("SPELL_UPDATE_COOLDOWN")
            if i == 1 then
                self.actionButton = btn
            else
                btn:SetPoint("RIGHT", self.spellButtons[i - 1], "LEFT", -5, 0)
            end
            self.spellButtons[i] = btn
        end
        btn:SetSpell(data)
        btn:SetAttribute("type1", "spell")
        btn:SetAttribute("spell", data.spellID)
        btn:Show()
    end
    for i = #spellInfo + 1, #self.spellButtons do
        self.spellButtons[i]:Hide()
    end
end

function GwObjectivesBlockTemplateMixin:UpdateObjectiveActionButtonPosition()
    if not self.actionButton or not self.hasItem then
        return
    end

    -- The button is a SecureActionButton: it must not be moved in combat, and it must
    -- not be anchored to the scroll child either - scrolling moves that frame, and
    -- moving an anchor ancestor of a protected frame makes SetVerticalScroll itself a
    -- protected call (in-combat scrolling gets ADDON_ACTION_BLOCKED). So the anchor is
    -- the static tracker frame and the current scroll offset is added numerically;
    -- scroll changes re-run this through AdjustItemButtonPositions (out of combat)
    local container = self:GetParent()
    local scrollChild = GwQuestTracker.ScrollFrame.Child
    local isScrolled = container:GetParent() == scrollChild
    local column = isScrolled and GW.QuestTrackerScrollableContainer or GW.QuestTrackerFixedContainer
    local height = (self.fromContainerTopHeight or 0) - GW.GetObjectivesFirstObjectiveOffset()

    for _, other in ipairs(column) do
        if other == container then
            break
        end
        height = height + other:GetHeight()
    end

    if isScrolled then
        for _, other in ipairs(GW.QuestTrackerFixedContainer) do
            height = height + other:GetHeight()
        end
        height = height - GwQuestTracker.ScrollFrame.gwScroll
    end

    self.actionButton:SetPoint("TOPLEFT", GwQuestTracker, "TOPRIGHT", -330, -height)

    if not InCombatLockdown() then
        local viewportTop, viewportBottom = GW.GetObjectivesScrollViewport()
        local isInView = not isScrolled or (height >= viewportTop - 1 and height + self.actionButton:GetHeight() <= viewportBottom + 1)
        if isInView and self.gwItemButtonScrolledOut then
            self.gwItemButtonScrolledOut = nil
            self.actionButton:Show()
        elseif not isInView then
            self.gwItemButtonScrolledOut = true
            self.actionButton:Hide()
        end
    end
end
