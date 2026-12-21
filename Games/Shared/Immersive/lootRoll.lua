---@class GW2
local GW = select(2, ...)

-- own group loot roll bars instead of blizzards roll frames
local BAR_TEXTURE = "Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png"
local BAR_WIDTH, BAR_HEIGHT, BUTTON_SIZE = 300, 28, 22
local ROLLS = {
    {key = "need", type = 1, texture = "Interface/Buttons/UI-GroupLoot-Dice-Up", text = NEED},
    {key = "transmog", type = 4, texture = "Interface/Minimap/Tracking/Transmogrifier", text = TRANSMOGRIFY},
    {key = "greed", type = 2, texture = "Interface/Buttons/UI-GroupLoot-Coin-Up", text = GREED},
    {key = "disenchant", type = 3, texture = "Interface/Buttons/UI-GroupLoot-DE-Up", text = ROLL_DISENCHANT},
    {key = "pass", type = 0, texture = "Interface/Buttons/UI-GroupLoot-Pass-Up", text = PASS},
}
local bars = {}
local testRolls = {}

local function GetRollItemInfo(rollID)
    local test = testRolls[rollID]
    if test then
        return test.texture, test.name, 1, test.quality, false, true, true, test.canDisenchant, nil, nil, nil, nil, test.canTransmog
    end
    return GetLootRollItemInfo(rollID)
end

local function GetRollTimeLeft(rollID)
    local test = testRolls[rollID]
    if test then
        return (test.expires - GetTime()) * 1000
    end
    return GetLootRollTimeLeft(rollID)
end

local choices, historyEvents

local function LayoutBars()
    local previous
    for _, bar in ipairs(bars) do
        if bar.rollID then
            bar:ClearAllPoints()
            if previous then
                bar:SetPoint("TOP", previous, "BOTTOM", 0, -5)
            else
                bar:SetPoint("TOP", GwAlertFrameOffsetter, "TOP", BAR_HEIGHT / 2, -5)
            end
            previous = choices and bar.summary and bar.summary:IsShown() and bar.summary or bar
        end
    end
end

-- Forever reports choices through loot history, independently of the roll buttons.
local SUMMARY_HEIGHT = 18
local MAX_VISIBLE_PLAYERS = 8
local choiceIcons, choiceLabels

local function SetupChoices()
    local icons = {}
    for _, roll in ipairs(ROLLS) do
        icons[roll.key] = GW.GetIconString(roll.texture)
    end
    choiceIcons = {
        [choices.NeedMainSpec] = icons.need,
        [choices.NeedOffSpec] = icons.need,
        [choices.Transmog] = icons.transmog,
        [choices.Greed] = icons.greed,
        [choices.Pass] = icons.pass,
    }
    choiceLabels = {
        [choices.NeedMainSpec] = GW.L["Need (Main)"],
        [choices.NeedOffSpec] = GW.L["Need (Off)"],
        [choices.Transmog] = TRANSMOGRIFY,
        [choices.Greed] = GREED,
        [choices.Pass] = PASS,
        [choices.NoRoll] = GW.L["Choosing"],
    }
end

local function Readable(value)
    if GW.NotSecretValue(value) then return value end
end

local function ReadableTable(value)
    if GW.NotSecretValue(value) and type(value) == "table" and GW.NotSecretTable(value) then return value end
end

local function PlayerText(player)
    local class = Readable(player.playerClass)
    local color = RAID_CLASS_COLORS[class]
    local name = Readable(player.isSelf) and YOU or Readable(player.playerName) or UNKNOWN
    if color then
        name = GW.GetClassIconStringWithStyle(strlower(class), 14) .. " " .. color:WrapTextInColorCode(name)
    end
    local roll = Readable(player.roll)
    local state = Readable(player.state)
    if not choiceLabels[state] then return name, "" end
    local icon = choiceIcons[state]
    return name, (icon and icon .. " " or "") .. choiceLabels[state] .. (roll and "  " .. roll or "")
end

local function UpdateDetails(summary)
    local count = summary.expanded and #summary.players or 0
    local visible = math.min(count, MAX_VISIBLE_PLAYERS)
    summary.offset = math.max(0, math.min(summary.offset, count - visible))
    summary:EnableMouseWheel(count > visible)
    local panel = summary.details
    panel:EnableMouseWheel(count > visible)
    if visible > 0 then panel:SetHeight(visible * SUMMARY_HEIGHT + 8) end
    panel:SetShown(visible > 0)

    for i = 1, math.max(visible, #summary.rows) do
        local row = summary.rows[i]
        if not row then
            row = CreateFrame("Frame", nil, panel)
            summary.rows[i] = row
            row:SetSize(BAR_WIDTH - 16, SUMMARY_HEIGHT)
            row:SetPoint("TOP", panel, "TOP", 2 * GW.mult, -4 - (i - 1) * SUMMARY_HEIGHT)
            row.choice = row:CreateFontString(nil, "OVERLAY")
            row.choice:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
            row.choice:SetPoint("RIGHT")
            row.name = row:CreateFontString(nil, "OVERLAY")
            row.name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
            row.name:SetPoint("LEFT")
            row.name:SetPoint("RIGHT", row.choice, "LEFT", -6, 0)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
        end
        if i <= visible then
            local name, choice = PlayerText(summary.players[summary.offset + i])
            row.name:SetText(name)
            row.choice:SetText(choice)
        end
        row:SetShown(i <= visible)
    end
end

local function ShowChoices(summary)
    if not summary.players or summary.expanded then return end
    summary.expanded = true
    UpdateDetails(summary)
end

local function HideChoices(summary)
    if not summary.expanded then return end
    summary.expanded = false
    UpdateDetails(summary)
end

local function AddHistoryButton(summary)
    if not ToggleLootHistoryFrame then return end
    local book = CreateFrame("Button", nil, summary)
    book:SetSize(BAR_HEIGHT, SUMMARY_HEIGHT)
    book:SetPoint("RIGHT", summary, "LEFT", -2, 0)
    local icon = book:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface/AddOns/GW2_UI/Textures/icons/questlogmicrobutton-up.png")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    book:SetHighlightTexture("Interface/Buttons/UI-Common-MouseHilight", "ADD")
    book:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(LOOT_ROLLS)
        GameTooltip:Show()
    end)
    book:SetScript("OnLeave", GameTooltip_Hide)
    book:SetScript("OnClick", function() ToggleLootHistoryFrame() end)
end

local function CreateSummary(bar)
    local summary = CreateFrame("Frame", nil, bar)
    -- Keep the summary outside the roll bar's quality border at every scale.
    summary:SetHeight(SUMMARY_HEIGHT)
    summary:SetPoint("TOPLEFT", bar.status.backdrop, "BOTTOMLEFT")
    summary:SetPoint("TOPRIGHT", bar.status.backdrop, "BOTTOMRIGHT")
    local background = summary:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.8)
    summary.text = summary:CreateFontString(nil, "OVERLAY")
    summary.text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
    summary.text:SetPoint("TOP", summary, "TOP", -8, 0)
    summary.text:SetHeight(SUMMARY_HEIGHT)
    summary.text:SetJustifyV("MIDDLE")
    summary.rows = {}
    summary.offset = 0
    summary.arrow = summary:CreateTexture(nil, "ARTWORK")
    summary.arrow:SetTexture("Interface/AddOns/GW2_UI/Textures/uistuff/arrow_right.png")
    summary.arrow:SetSize(14, 14)
    summary.arrow:SetPoint("TOPRIGHT", -4, -2)
    AddHistoryButton(summary)

    local panel = CreateFrame("Frame", nil, summary)
    summary.details = panel
    panel:SetSize(BAR_WIDTH, SUMMARY_HEIGHT)
    panel:SetPoint("TOPLEFT", bar.status.backdrop, "TOPRIGHT", 0, 0)
    panel:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithSmallBorder)
    -- The painted border starts two pixels inside the texture. Keep the hover area flush.
    local inset = 2 * GW.mult
    panel.backdrop:ClearAllPoints()
    panel.backdrop:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, inset)
    panel.backdrop:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", inset, 0)
    panel:EnableMouse(true)
    panel:Hide()

    local function ScrollChoices(_, delta)
        if not summary.expanded then return end
        summary.offset = summary.offset - delta
        UpdateDetails(summary)
    end
    panel:SetScript("OnMouseWheel", ScrollChoices)
    panel:EnableMouseWheel(false)
    summary:SetScript("OnMouseWheel", ScrollChoices)
    summary:EnableMouseWheel(false)
    summary:EnableMouse(true)
    summary:SetScript("OnEnter", ShowChoices)
    summary:SetScript("OnLeave", function()
        if not panel:IsMouseOver() then HideChoices(summary) end
    end)
    panel:SetScript("OnLeave", function()
        if not summary:IsMouseOver() then HideChoices(summary) end
    end)
    summary:SetScript("OnHide", HideChoices)
    summary:Hide()
    return summary
end

local function CountText(counts, state)
    return choiceIcons[state] .. " " .. (counts[state] or 0)
end

local function SetChoices(bar, rolls)
    local summary = bar.summary
    if not rolls and not summary then return end
    local players, counts = {}, {}
    if ReadableTable(rolls) then
        for _, info in ipairs(rolls) do
            local state = ReadableTable(info) and Readable(info.state)
            if choiceLabels[state] then
                local bucket = state == choices.NeedOffSpec and choices.NeedMainSpec or state
                counts[bucket] = (counts[bucket] or 0) + 1
                players[#players + 1] = info
            end
        end
    end
    if #players == 0 then
        if summary then
            HideChoices(summary)
            summary.players = nil
            summary:Hide()
        end
        return
    end
    if not summary then
        summary = CreateSummary(bar)
        bar.summary = summary
    end
    summary.players = players
    local transmog = counts[choices.Transmog] and CountText(counts, choices.Transmog) .. "    " or ""
    local text = CountText(counts, choices.NeedMainSpec) .. "    " .. CountText(counts, choices.Greed) .. "    " .. transmog
        .. CountText(counts, choices.Pass) .. "    " .. format(GW.L["%d choosing"], counts[choices.NoRoll] or 0)
    if summary.text:GetText() ~= text then summary.text:SetText(text) end
    if summary.expanded then UpdateDetails(summary) end
    if not summary:IsShown() then summary:Show() end
end

local function ItemID(link)
    if Readable(link) then return link:match("item:(%d+)") end
    return nil
end

local function IsPending(drop)
    return ReadableTable(drop) and GW.NotSecretValue(drop.winner) and not drop.winner
        and GW.NotSecretValue(drop.allPassed) and not drop.allPassed
end

local function ClearChoices(bar)
    bar.encounterID, bar.lootListKey = nil, nil
    if bar.summary then
        HideChoices(bar.summary)
        bar.summary:Hide()
        bar.summary.players = nil
    end
end

-- Roll IDs and loot list keys are different. Skip ambiguous matches on either side.
local function RefreshChoices()
    local active, matches = {}, {}
    local duplicate = {}
    for _, bar in ipairs(bars) do
        if bar.rollID and not testRolls[bar.rollID] then
            if not Readable(bar.link) then bar.link = GetLootRollItemLink(bar.rollID) end
            local item = ItemID(bar.link)
            if item then active[item] = active[item] and duplicate or bar end
        end
    end

    local now = Readable(C_LootHistory.GetLootHistoryTime())
    for _, encounter in ipairs(ReadableTable(C_LootHistory.GetAllEncounterInfos()) or {}) do
        local id = ReadableTable(encounter) and Readable(encounter.encounterID)
        local start = id and Readable(encounter.startTime)
        local duration = id and Readable(encounter.duration)
        if id and now and start and duration and (duration == 0 or now < start + duration) then
            local drops = ReadableTable(C_LootHistory.GetSortedDropsForEncounter(id))
            for _, drop in ipairs(drops or {}) do
                local bar = IsPending(drop) and active[ItemID(drop.itemHyperlink)]
                if bar and bar ~= duplicate then
                    matches[bar] = matches[bar] and duplicate or {encounter = id, data = drop}
                end
            end
        end
    end

    for _, bar in ipairs(bars) do
        if bar.rollID and not testRolls[bar.rollID] then
            local match = matches[bar]
            if match and match ~= duplicate then
                bar.encounterID = match.encounter
                bar.lootListKey = Readable(match.data.lootListKey)
                SetChoices(bar, ReadableTable(match.data.rollInfos))
            else
                ClearChoices(bar)
            end
        end
    end
    LayoutBars()
end

local function OnHistoryEvent(event, encounterID, key)
    -- Once matched, update only the affected bar for each player's choice.
    if event == "LOOT_HISTORY_UPDATE_DROP" and Readable(encounterID) and Readable(key) then
        for _, bar in ipairs(bars) do
            if bar.encounterID == encounterID and bar.lootListKey == key then
                local drop = C_LootHistory.GetSortedInfoForDrop(encounterID, key)
                if IsPending(drop) and ItemID(drop.itemHyperlink) == ItemID(bar.link) then
                    local shown = bar.summary and bar.summary:IsShown()
                    SetChoices(bar, ReadableTable(drop.rollInfos))
                    if shown ~= (bar.summary and bar.summary:IsShown()) then LayoutBars() end
                    return
                end
            end
        end
    end
    RefreshChoices()
end

local watching = false
local function WatchChoices(enabled)
    if watching == enabled then return end
    watching = enabled
    local listen = enabled and historyEvents.RegisterEvent or historyEvents.UnregisterEvent
    listen(historyEvents, "LOOT_HISTORY_UPDATE_DROP")
    listen(historyEvents, "LOOT_HISTORY_UPDATE_ENCOUNTER")
    listen(historyEvents, "LOOT_HISTORY_CLEAR_HISTORY")
end

-- Sample choices for the existing /gw2 test lootroll command only.
local function TestChoices(rollID)
    return {
        {state = choices.NeedMainSpec, playerName = "Mira", playerClass = "MAGE"},
        {state = rollID % 2 == 0 and choices.NeedOffSpec or choices.NoRoll, playerName = "Vale", playerClass = "PRIEST"},
        {state = choices.Greed, playerName = "Thorn", playerClass = "HUNTER"},
        {state = choices.Pass, playerName = "Flint", playerClass = "WARRIOR"},
        {state = choices.NoRoll, isSelf = true},
    }
end

function GW.UpdateLootRollDetails()
    if not historyEvents then return end
    local enabled = GW.settings.general.lootRollDetails and GW.settings.skins.lootRoll.enabled
    if not enabled and not choices then return end
    if enabled then
        if choices then return end
        choices = Enum.EncounterLootDropRollState
        SetupChoices()
    else
        WatchChoices(false)
        choices, choiceIcons, choiceLabels = nil, nil, nil
    end

    local hasLiveRoll
    for _, bar in ipairs(bars) do
        if bar.rollID then
            if not enabled then
                ClearChoices(bar)
            elseif testRolls[bar.rollID] then
                SetChoices(bar, TestChoices(bar.rollID))
            else
                hasLiveRoll = true
            end
        end
    end
    if hasLiveRoll then
        WatchChoices(true)
        RefreshChoices()
    else
        LayoutBars()
    end
end

local function CancelRoll(rollID)
    local hasLiveRoll
    for _, bar in ipairs(bars) do
        if bar.rollID and (not rollID or bar.rollID == rollID) then
            testRolls[bar.rollID] = nil
            bar.rollID = nil
            if choices then ClearChoices(bar) end
            bar:Hide()
        elseif choices and bar.rollID and not testRolls[bar.rollID] then
            hasLiveRoll = true
        end
    end
    if hasLiveRoll and rollID and rollID > 0 then
        -- A duplicate item may now have a unique match.
        RefreshChoices()
        return
    end
    if choices and not hasLiveRoll then WatchChoices(false) end
    LayoutBars()
end

local function Status_OnUpdate(self, elapsed)
    self.elapsed = (self.elapsed or 0) - elapsed
    if self.elapsed > 0 then return end
    self.elapsed = 0.1

    local rollID = self:GetParent().rollID
    if not rollID then return end
    local timeLeft = GetRollTimeLeft(rollID)
    if timeLeft <= 0 then
        CancelRoll(rollID)
    else
        self:SetValue(timeLeft)
    end
end

local function RollButton_OnClick(self)
    local rollID = self:GetParent().rollID
    if testRolls[rollID] then
        CancelRoll(rollID)
    else
        RollOnLoot(rollID, self.rollType)
    end
end

local function RollButton_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.tooltipText, 1, 1, 1)
    GameTooltip:Show()
end

local function Icon_OnEnter(self)
    local rollID = self:GetParent().rollID
    if not rollID then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    if testRolls[rollID] then
        GameTooltip:SetHyperlink(testRolls[rollID].link)
    else
        GameTooltip:SetLootRollItem(rollID)
    end
    if IsShiftKeyDown() then
        GameTooltip_ShowCompareItem()
    end
end

local function Icon_OnClick(self)
    if IsModifiedClick() then
        HandleModifiedItemClick(self:GetParent().link)
    end
end

local function CreateRollButton(bar, roll)
    local button = CreateFrame("Button", nil, bar)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetFrameLevel(bar.status:GetFrameLevel() + 2)
    button:SetNormalTexture(roll.texture)
    button:SetHighlightTexture(roll.texture, "ADD")
    button:SetDisabledTexture(roll.texture)
    button:GetDisabledTexture():SetDesaturated(true)
    button:GetDisabledTexture():SetAlpha(0.3)
    button:SetMotionScriptsWhileDisabled(true)
    button:SetScript("OnClick", RollButton_OnClick)
    button:SetScript("OnEnter", RollButton_OnEnter)
    button:SetScript("OnLeave", GameTooltip_Hide)
    button.rollType = roll.type
    button.tooltipText = roll.text
    return button
end

local function CreateBar()
    local bar = CreateFrame("Frame", nil, UIParent)
    bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
    bar:SetScale(GW.settings.skins.lootRoll.scale)
    bar:SetFrameStrata("DIALOG")
    bar:Hide()

    bar.status = CreateFrame("StatusBar", nil, bar)
    bar.status:SetAllPoints()
    bar.status:SetStatusBarTexture(BAR_TEXTURE)
    bar.status:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder, true)
    bar.status:SetScript("OnUpdate", Status_OnUpdate)

    bar.icon = CreateFrame("Button", nil, bar)
    bar.icon:SetSize(BAR_HEIGHT, BAR_HEIGHT)
    bar.icon:SetPoint("RIGHT", bar, "LEFT", -4, 0)
    bar.icon:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder, true)
    bar.icon.texture = bar.icon:CreateTexture(nil, "ARTWORK")
    bar.icon.texture:SetAllPoints()
    bar.icon.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    bar.icon.itemLevel = bar.icon:CreateFontString(nil, "OVERLAY")
    bar.icon.itemLevel:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "THINOUTLINE")
    bar.icon.itemLevel:SetPoint("BOTTOMRIGHT", 0, 1)
    bar.icon.count = bar.icon:CreateFontString(nil, "OVERLAY")
    bar.icon.count:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "THINOUTLINE")
    bar.icon.count:SetPoint("TOPRIGHT", 0, -1)
    bar.icon:SetScript("OnEnter", Icon_OnEnter)
    bar.icon:SetScript("OnLeave", GameTooltip_Hide)
    bar.icon:SetScript("OnClick", Icon_OnClick)

    for _, roll in ipairs(ROLLS) do
        bar[roll.key] = CreateRollButton(bar, roll)
    end

    bar.name = bar.status:CreateFontString(nil, "OVERLAY")
    bar.name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
    bar.name:SetJustifyH("LEFT")
    bar.name:SetWordWrap(false)
    bar.name:SetPoint("LEFT", 6, 0)

    tinsert(bars, bar)
    return bar
end

-- the roll buttons sit right to left, the hidden ones leave no gap
local function LayoutButtons(bar)
    local previous
    for i = #ROLLS, 1, -1 do
        local button = bar[ROLLS[i].key]
        if button:IsShown() then
            button:ClearAllPoints()
            button:SetPoint("RIGHT", previous or bar, previous and "LEFT" or "RIGHT", -4, 0)
            previous = button
        end
    end
    bar.name:SetPoint("RIGHT", previous, "LEFT", -4, 0)
end

local function StartRoll(rollID, rollTime)
    local texture, name, count, quality, _, canNeed, canGreed, canDisenchant, _, _, _, _, canTransmog = GetRollItemInfo(rollID)
    if not name then
        CancelRoll(rollID)
        return
    end

    local bar
    for _, candidate in ipairs(bars) do
        if not candidate.rollID then
            bar = candidate
            break
        end
    end
    bar = bar or CreateBar()

    local link = testRolls[rollID] and testRolls[rollID].link or GetLootRollItemLink(rollID)
    local color = GW.GetQualityColor(quality)
    bar.rollID, bar.link = rollID, link

    bar.icon.texture:SetTexture(texture)
    bar.icon.backdrop:SetBackdropBorderColor(color.r, color.g, color.b)
    bar.icon.count:SetText(count > 1 and count or "")
    bar.icon.itemLevel:SetText(link and GW.IsItemEligibleForItemLevelDisplay(link) and C_Item.GetDetailedItemLevelInfo(link) or "")

    bar.name:SetText(name)
    bar.name:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
    bar.status:SetStatusBarColor(color.r, color.g, color.b, 0.5)
    bar.status.backdrop:SetBackdropBorderColor(color.r, color.g, color.b)
    bar.status:SetMinMaxValues(0, rollTime)
    bar.status:SetValue(rollTime)
    bar.status.elapsed = 0

    bar.need:SetEnabled(canNeed)
    bar.greed:SetEnabled(canGreed and not canTransmog)
    bar.disenchant:SetShown(canDisenchant)
    bar.transmog:SetShown(canTransmog == true)
    LayoutButtons(bar)

    bar:Show()
    if choices then
        if not testRolls[rollID] then
            WatchChoices(true)
            RefreshChoices()
            return
        end
        SetChoices(bar, TestChoices(rollID))
    end
    LayoutBars()
end

function GW.UpdateLootRollBarsScale()
    for _, bar in ipairs(bars) do
        bar:SetScale(GW.settings.skins.lootRoll.scale)
    end
    LayoutBars()
end

local function SkinLootHistoryRow(row)
    -- The same scroll box also acquires headers and spacers.
    local art = row.BackgroundArtFrame
    if not art then return end

    if not art.gwLootStripe then
        art.NameFrame:Hide()
        art.BorderFrame:Hide()
        GW.AddDetailsBackground(art)
        row.ItemName:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")

        local item = row.Item
        GW.HandleIcon(item.icon, true, GW.BackdropTemplates.DefaultWithColorableBorder, true)
        GW.HandleIconBorder(item.IconBorder, item.icon.backdrop)
        GW.HandleItemButtonCrop(item)

        art.gwLootStripe = art:CreateTexture(nil, "BORDER")
        art.gwLootStripe:SetAllPoints()
        art.gwLootStripe:SetColorTexture(0, 0, 0, 0.22)
    end

    -- A pooled row can change position when the list scrolls.
    local index = row:GetElementDataIndex()
    if GW.NotSecretValue(index) and index then
        art.gwLootStripe:SetShown(index % 2 == 0)
    end
end

local function SkinLootHistory(frame)
    GW.HandlePortraitFrameArt(frame)
    frame:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithSmallBorder, true)
    frame.ClosePanelButton:GwSkinButton(true)

    local header = frame:CreateTexture(nil, "BACKGROUND")
    header:SetPoint("TOPLEFT", 2, -2)
    header:SetPoint("TOPRIGHT", -2, -2)
    header:SetHeight(23)
    header:SetColorTexture(0, 0, 0, 0.45)

    local title = frame.TitleContainer.TitleText
    title:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal, "SHADOW")
    title:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    frame.NoInfoString:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    frame.NoInfoString:SetTextColor(GW.Colors.FallbackWhite:GetRGB())

    local dropdown = frame.EncounterDropdown
    local width = dropdown:GetWidth()
    if GW.NotSecretValue(width) then
        dropdown:GwHandleDropDownBox(nil, nil, nil, width)
    end
    GW.HandleTrimScrollBar(frame.ScrollBar)
    frame.ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, row)
        SkinLootHistoryRow(row)
    end, frame)
    frame.ScrollBox:ForEachFrame(SkinLootHistoryRow)

    -- Blizzard controls the fill width and visibility as the roll counts down.
    local timer = frame.Timer
    timer.Border:Hide()
    timer.Background:ClearAllPoints()
    timer.Background:SetPoint("TOPLEFT", timer, "TOPLEFT", 0, -4)
    timer.Background:SetPoint("BOTTOMRIGHT", timer, "BOTTOMRIGHT")
    timer.Background:SetColorTexture(0, 0, 0, 0.6)
    timer.Fill:SetPoint("LEFT", timer.Background, "LEFT", 2, 0)
    timer.Fill:SetHeight(7)
    timer.Fill:SetTexture(BAR_TEXTURE)
    timer.Fill:SetVertexColor(GW.Colors.TextColors.LightHeader:GetRGB())
end

function GW.LoadLootRollBars()
    if not GW.settings.skins.lootRoll.enabled then return end

    if GameEvent and GameEvent.UnregisterInternalEvent then
        GameEvent.UnregisterInternalEvent("START_LOOT_ROLL")
    else
        UIParent:UnregisterEvent("START_LOOT_ROLL")
    end

    local frame = CreateFrame("Frame")
    if GW.Forever and C_LootHistory and Enum.EncounterLootDropRollState then
        historyEvents = frame
        GW.UpdateLootRollDetails()
    end
    frame:SetScript("OnEvent", function(_, event, rollID, rollTime)
        if event == "START_LOOT_ROLL" then
            StartRoll(rollID, rollTime)
        elseif event == "CANCEL_LOOT_ROLL" then
            CancelRoll(rollID)
        elseif event == "CANCEL_ALL_LOOT_ROLLS" then
            CancelRoll()
        elseif choices then
            OnHistoryEvent(event, rollID, rollTime)
        end
    end)
    frame:RegisterEvent("START_LOOT_ROLL")
    frame:RegisterEvent("CANCEL_LOOT_ROLL")
    if C_EventUtils.IsEventValid("CANCEL_ALL_LOOT_ROLLS") then
        frame:RegisterEvent("CANCEL_ALL_LOOT_ROLLS")
    end

    if GroupLootHistoryFrame and GroupLootHistoryFrame.EncounterDropdown then
        SkinLootHistory(GroupLootHistoryFrame)
    end
end

-- /gw2 test lootroll
-- one bar per quality from poor to legendary; the quality is set here, items that exist on every client
local TEST_ITEMS = {
    {itemID = 7073, quality = 0},
    {itemID = 2589, quality = 1},
    {itemID = 4500, quality = 2},
    {itemID = 2164, quality = 3},
    {itemID = 18832, quality = 4},
    {itemID = 19019, quality = 5},
}
function GW.TestLootRolls()
    if not GW.settings.skins.lootRoll.enabled then
        GW.Notice(GW.L["Loot roll bars"] .. ": " .. ADDON_DISABLED)
        return
    end
    for index, test in ipairs(TEST_ITEMS) do
        CancelRoll(-index)
        local item = Item:CreateFromItemID(test.itemID)
        GW.ContinueOnItemLoad(item, function()
            local rollID = -index
            testRolls[rollID] = {
                texture = item:GetItemIcon(),
                name = item:GetItemName(),
                quality = test.quality,
                link = item:GetItemLink(),
                expires = GetTime() + 60,
                canDisenchant = test.quality >= 2,
                canTransmog = test.quality == 4,
            }
            StartRoll(rollID, 60000)
        end)
    end
end
