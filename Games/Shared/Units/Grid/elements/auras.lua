---@class GW2
local GW = select(2, ...)
local BadDispels = GW.Dispel.BadDispels
local INDICATORS = GW.INDICATORS
local INDICATOR_CONFIG = {
    TOPLEFT = { point = "TOPLEFT", x = 0.3, y = -0.3 },
    TOP = { point = "TOP", x = 0, y = -0.3 },
    LEFT = { point = "LEFT", x = 0.3, y = 0 },
    TOPRIGHT = { point = "TOPRIGHT", x = -0.3, y = -0.3 },
    CENTER = { point = "CENTER", x = 0, y = 0 },
    RIGHT = { point = "RIGHT", x = -0.3, y = 0 },
}

-- per class list: the spell of every sameSlot id, kept here instead of inside the shared list
local sameSlotIndexes = {}

local function GetSameSlotIndex(indicators)
    local index = sameSlotIndexes[indicators]
    if not index then
        index = {}
        for mainSpellId, entry in pairs(indicators) do
            for _, includedId in ipairs(entry.sameSlot or {}) do
                index[includedId] = mainSpellId
            end
        end
        sameSlotIndexes[indicators] = index
    end
    return index
end

local DEFAULT_INDICATOR = { color = GW.Colors.FallbackWhite }

-- SWIPE darkens the indicator, RING runs a white swipe behind the icon so only its 1px edge
-- shows, like on the auras; the icon sits on face, the cooldown goes above or below it
local function ApplyIndicatorTimerStyle(cooldown, face, anchor, style)
    local ring = style == "RING"
    local inset = ring and 0 or 1
    cooldown:ClearAllPoints()
    cooldown:SetPoint("TOPLEFT", anchor, "TOPLEFT", inset, -inset)
    cooldown:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -inset, inset)
    cooldown:SetSwipeTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
    cooldown:SetSwipeColor((ring and GW.Colors.FallbackWhite or GW.Colors.SkinColors.CooldownSwipe):GetRGBA())
    cooldown:SetReverse(not ring)
    cooldown:SetFrameLevel(face:GetFrameLevel() + (ring and -1 or 1))
    cooldown:SetDrawSwipe(style ~= "NONE")
end

local function GetIndicatorDataForSpellId(indicators, spellId)
    if indicators then
        local indicator = indicators[spellId]
        if indicator then
            return indicator, spellId
        end

        -- other ranks or variants shown by the same indicator
        local mainSpellId = GetSameSlotIndex(indicators)[spellId]
        if mainSpellId then
            return indicators[mainSpellId], mainSpellId
        end
    end

    -- custom spell ids (entered via the settings popup) have no predefined entry:
    -- the spell acts as its own indicator with a neutral color — it only takes
    -- effect when the id is actually assigned to a position
    return DEFAULT_INDICATOR, spellId
end

-- the dispel border inside the whole grid, drawn by the aura button itself: the aura containers only
-- color regions of their own buttons, and a debuff that goes takes its border along
local DISPEL_BORDER_EDGES = {{"TOPLEFT", "TOPRIGHT"}, {"BOTTOMLEFT", "BOTTOMRIGHT"}, {"TOPLEFT", "BOTTOMLEFT"}, {"TOPRIGHT", "BOTTOMRIGHT"}}
function GW.CreateDispelFrameBorder(parent, frame)
    local size = GW.Scale(2)
    local edges = {}
    for _, points in ipairs(DISPEL_BORDER_EDGES) do
        local edge = parent:CreateTexture(nil, "OVERLAY", nil, 3)
        edge:SetColorTexture(1, 1, 1)
        edge:SetPoint(points[1], frame)
        edge:SetPoint(points[2], frame)
        if points[1]:sub(1, 3) == points[2]:sub(1, 3) then
            edge:SetHeight(size)
        else
            edge:SetWidth(size)
        end
        edge:Hide()
        tinsert(edges, edge)
    end
    return edges
end

-- buffs and debuffs differ in size: each button advances by its own width, a row is as high as its
-- biggest button (oUF would step every button by the buff size, bigger debuffs would overlap)
local function SetAuraPosition(element, _, to)
    local spacingX, spacingY = element.spacingX or 0, element.spacingY or 0
    local maxWidth = element:GetWidth()
    local x, y, rowHeight = 0, 0, 0
    for i = 1, to do
        local button = element[i]
        if not button then break end
        local width, height = button:GetSize()
        if x > 0 and x + width > maxWidth then
            x, y, rowHeight = 0, y + rowHeight + spacingY, 0
        end
        button:ClearAllPoints()
        button:SetPoint("BOTTOMRIGHT", element, "BOTTOMRIGHT", -x, y)
        x = x + width + spacingX
        rowHeight = math.max(rowHeight, height)
    end
end

function GW.SetIconDurationFont(fontString, iconSize)
    fontString:SetFont(UNIT_NAME_FONT, GW.RoundInt(iconSize * 0.65), "OUTLINE")
end

local function Construct_AuraIcon(self, button)
    button.Count:ClearAllPoints()
    button.Count:SetPoint("TOPLEFT")
    button.Count:SetPoint("BOTTOMRIGHT")
    button.Count:SetFont(UNIT_NAME_FONT, 11, "OUTLINE")
    button.Count:SetTextColor(1, 1, 1)
    button.Count:SetJustifyH("CENTER")

    button.gwDuration = C_DurationUtil.CreateDuration()
    button.gwDurationText = button.Count:GetParent():CreateFontString(nil, "OVERLAY")
    button.gwDurationText:SetPoint("CENTER", 1, 0)
    GW.SetIconDurationFont(button.gwDurationText, 16)
    button.gwDurationBinding = C_DurationUtil.CreateDurationTextBinding()
    button.gwDurationBinding:SetFontString(button.gwDurationText)
    button.gwDurationBinding:SetFormatter(GW.CountdownFormatter)
    button.gwDurationBinding:SetExpiredText("")

    button.Stealable:SetTexture()
    button.Overlay:SetTexture()

    button.Icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    button.Icon:ClearAllPoints()
    button.Icon:SetPoint("TOPLEFT", 1, -1)
    button.Icon:SetPoint("BOTTOMRIGHT", -1, 1)

    button.backdrop = button:CreateTexture(nil, "BACKGROUND")
    button.backdrop:ClearAllPoints()
    button.backdrop:SetPoint("TOPLEFT")
    button.backdrop:SetPoint("BOTTOMRIGHT")
    button.backdrop:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/spelliconempty.png")
    button.backdrop:Hide()

    button.background = button:CreateTexture(nil, "BACKGROUND")
    button.background:ClearAllPoints()
    button.background:SetPoint("TOPLEFT")
    button.background:SetPoint("BOTTOMRIGHT")
    button.background:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
    button.background:Hide()

    button.gwDispelBorder = GW.CreateDispelFrameBorder(button, self:GetParent())
end
GW.Construct_AuraIcon = Construct_AuraIcon

local function UpdateDurationText(button, data, enabled)
    -- the time takes the middle of the icon
    button.Count:SetJustifyH(enabled and "RIGHT" or "CENTER")
    button.Count:SetJustifyV(enabled and "BOTTOM" or "MIDDLE")
    button.Count:SetPoint("BOTTOMRIGHT", enabled and 2 or 0, enabled and -2 or 0)

    if enabled and data.duration > 0 then
        GW.SetIconDurationFont(button.gwDurationText, button.gwAuraSize)
        button.gwDuration:SetTimeFromEnd(data.expirationTime, data.duration)
        button.gwDurationBinding:SetDuration(button.gwDuration)
        button.gwDurationBinding:Enable()
    else
        button.gwDurationBinding:Disable()
        button.gwDurationText:SetText("")
    end
end

-- a button that changes size needs the whole row laid out again
local function QueueReposition(self)
    if self.gwRepositionQueued then return end
    self.gwRepositionQueued = true
    C_Timer.After(0, function()
        self.gwRepositionQueued = nil
        self:ForceUpdate()
    end)
end

local function PostUpdateButton(self, button, unit, data, position)
    local parent = self:GetParent()

    if data.isHarmfulAura then
        local size = parent.debuffSize or 16
        local isDispellable = GW.Dispel.CanDispel(data.dispelName)
        local isImportant = (parent.raidShowImportantInstanceDebuffs and GW.ImportantRaidDebuff[data.spellId]) or false
        if isImportant and isDispellable then
            size = size * GW.GetDebuffScaleBasedOnPrio()
        elseif isImportant then
            size = size * tonumber(parent.raidDebuffScale)
        elseif isDispellable then
            size = size * tonumber(parent.raidDispelDebuffScale)
        end

        if data.dispelName and GW.Colors.DebuffColors[data.dispelName] then
            button.background:SetVertexColor(GW.Colors.DebuffColors[data.dispelName]:GetRGB())
        else
            button.background:SetVertexColor(GW.Colors.DebuffColors.None:GetRGB())
        end

        local borderMode = parent.showDispelBorder
        local showBorder = borderMode == "ALL" or (borderMode == "DISPELLABLE" and isDispellable)
        local dispelColor = showBorder and data.dispelName and GW.Colors.DebuffColors[data.dispelName] or nil
        for _, edge in ipairs(button.gwDispelBorder) do
            if dispelColor then
                edge:SetVertexColor(dispelColor:GetRGB())
            end
            edge:SetShown(dispelColor ~= nil)
        end

        local sizeChanged = button.gwAuraSize ~= size
        button.gwAuraSize = size
        button:SetSize(size, size)
        if sizeChanged then
            QueueReposition(self)
        end
        button.background:Show()
        button.backdrop:Hide()
    else
        if button.gwAuraSize then
            QueueReposition(self)
        end
        button.gwAuraSize = nil
        button.background:Hide()
        for _, edge in ipairs(button.gwDispelBorder) do
            edge:Hide()
        end
        button.backdrop:Show()
    end

    UpdateDurationText(button, data, data.isHarmfulAura and parent.showDebuffDuration)

    -- aura tooltips
    if parent.showAuraTooltipInCombat == "NEVER" then
        button:EnableMouse(false)
    elseif parent.showAuraTooltipInCombat == "ALWAYS" then
        button:EnableMouse(true)
    elseif parent.showAuraTooltipInCombat == "OUT_COMBAT" then
        button:EnableMouse(not InCombatLockdown()) -- this is trigger by an event
    elseif parent.showAuraTooltipInCombat == "IN_COMBAT" then
        button:EnableMouse(InCombatLockdown()) -- this is trigger by an event
    end
end

local function ClearIndicatorFrame(frame)
    frame:Hide()
    frame.auraInstanceId = nil
    frame.isBar = nil
    frame.expires = nil
    frame.duration = nil

    if frame.textFrame then
        frame.textFrame.text:Hide()
    end

    if frame.cooldown then
        frame.cooldown:Hide()
    end

    if frame.isIndicatorBar then
        frame:SetValue(0)
        frame:SetScript("OnUpdate", nil)
    end
end

local function UpdateIndicatorBarValue(self)
    if not self.auraInstanceId or not self.expires or not self.duration or self.duration <= 0 then
        return false
    end

    local value = (self.expires - GetTime()) / self.duration
    if value <= 0 then
        return false
    end

    self:SetValue(math.min(1, value))
    return true
end

local function IndicatorBar_OnUpdate(self)
    if not UpdateIndicatorBarValue(self) then
        ClearIndicatorFrame(self)
    end
end

local function UpdateIndicatorStack(frame, parent, applications)
    local text = frame.textFrame.text
    if not parent.showRaidIndicatorStacks then
        text:Hide()
        return
    end

    applications = applications or 0
    if applications > 1 then
        text:SetText(applications)
        text:SetFont(UNIT_NAME_FONT, applications > 9 and 8 or 10, "OUTLINE")
        text:Show()
    else
        text:Hide()
    end
end

local function UpdateIconIndicator(frame, parent, data)
    UpdateIndicatorStack(frame, parent, data.applications)

    if parent.showRaidIndicatorIcon then
        frame.icon:SetTexture(data.icon)
    else
        local color = frame.color
        frame.icon:SetColorTexture(color.r, color.g, color.b)
    end

    if data.expirationTime and data.duration and data.duration > 0 then
        frame.cooldown:SetCooldown(data.expirationTime - data.duration, data.duration)
    else
        frame.cooldown:SetCooldown(0, 0)
    end

    if parent.raidIndicatorTimerStyle ~= "NONE" then
        frame.cooldown:Show()
    else
        frame.cooldown:Hide()
    end

    frame:Show()
end

local function CheckForAuraIndicators(self, parent, isPlayerBuff, data, shouldDisplay)
    local raidIndicators = parent.raidIndicators
    if not isPlayerBuff or not raidIndicators then
        return shouldDisplay
    end

    local indicators = GW.AURAS_INDICATORS[GW.myclass]
    local indicator, indicatorSpellId = GetIndicatorDataForSpellId(indicators, data.spellId)
    if not indicator then
        return shouldDisplay
    end

    for _, pos in ipairs(INDICATORS) do
        if raidIndicators[pos] == indicatorSpellId then
            local frame = self["indicator" .. pos]
            local r, g, b = indicator.color:GetRGB()

            frame.isBar = pos == "BAR"
            frame.auraInstanceId = data.auraInstanceID

            if frame.isBar then
                frame.expires = data.expirationTime
                frame.duration = data.duration
                frame:SetScript("OnUpdate", IndicatorBar_OnUpdate)

                if UpdateIndicatorBarValue(frame) then
                    frame:Show()
                else
                    ClearIndicatorFrame(frame)
                end
            else
                frame.color.r = r
                frame.color.g = g
                frame.color.b = b
                UpdateIconIndicator(frame, parent, data)
                shouldDisplay = false
            end
        end
    end

    return shouldDisplay
end

local function FilterAura(self, unit, data)
    local parent = self:GetParent()
    local shouldDisplay = false
    local isImportant, isDispellable

    if data.isHelpfulAura then
        local isPlayerBuff = data.sourceUnit == "player" or data.sourceUnit == "pet" or data.sourceUnit == "vehicle"

        if parent.showBuffs then
            local hasCustom, alwaysShowMine, showForMySpec = C_Spell.GetVisibilityInfo(data.spellId, UnitAffectingCombat("player") and Enum.SpellAuraVisibilityType.RaidInCombat or Enum.SpellAuraVisibilityType.RaidOutOfCombat)
            if hasCustom then
                shouldDisplay = showForMySpec or (alwaysShowMine and (data.sourceUnit == "player" or data.sourceUnit == "pet" or data.sourceUnit == "vehicle"))
            else
                shouldDisplay = (data.sourceUnit == "player" or data.sourceUnit == "pet" or data.sourceUnit == "vehicle") and (data.canApplyAura or data.isAuraPlayer) and not C_Spell.IsSelfBuff(data.spellId)
            end

            if shouldDisplay and parent.ignoredAuraSpellIDs then
                shouldDisplay = not parent.ignoredAuraSpellIDs[data.spellId]
            end
        end

        return CheckForAuraIndicators(self, parent, isPlayerBuff, data, shouldDisplay)
    else
        isDispellable = GW.Dispel.CanDispel(data.dispelName)
        isImportant = (parent.raidShowImportantInstanceDebuffs and GW.ImportantRaidDebuff[data.spellId]) or false

        if GW.Dispel.CanDispel(data.dispelName) and BadDispels[data.spellId] then
            data.dispelName = "BadDispel"
        end

        if parent.showDebuffs then
            if parent.showOnlyDispelDebuffs then
                if isDispellable then
                    shouldDisplay = data.name and not (parent.ignoredAuraSpellIDs and parent.ignoredAuraSpellIDs[data.spellId] or data.spellId == 6788 and data.sourceUnit and GW.UnitNotUnit(data.sourceUnit, "player")) -- Don't show "Weakened Soul" from other players
                end
            else
                shouldDisplay = data.name and not (parent.ignoredAuraSpellIDs and parent.ignoredAuraSpellIDs[data.spellId] or data.spellId == 6788 and data.sourceUnit and GW.UnitNotUnit(data.sourceUnit, "player")) -- Don't show "Weakened Soul" from other players
            end
        end

        if parent.raidShowImportantInstanceDebuffs and not shouldDisplay then
            shouldDisplay = isImportant
        end

        return shouldDisplay
    end
end

-- Update indicator data
local function PostProcessAuraData(self, unit, data)
    for _, pos in ipairs(INDICATORS) do
        local frame = self["indicator" .. pos]
        if frame and frame.auraInstanceId and frame.auraInstanceId == data.auraInstanceID then
            if frame.isBar then
                frame.expires = data.expirationTime
                frame.duration = data.duration
                frame:SetScript("OnUpdate", IndicatorBar_OnUpdate)

                if not UpdateIndicatorBarValue(frame) then
                    ClearIndicatorFrame(frame)
                end
            else
                UpdateIconIndicator(frame, self:GetParent(), data)
            end
        end
    end

    return data
end

local function PostUpdateInfoRemovedAuraID(self, auraInstanceID)
    for _, pos in ipairs(INDICATORS) do
        local frame = self["indicator" .. pos]
        if frame and frame.auraInstanceId and frame.auraInstanceId == auraInstanceID then
            ClearIndicatorFrame(frame)
        end
    end
end

local function PreUpdateAuras(self, unit, isFullUpdate)
    if not isFullUpdate then return end
    for _, pos in ipairs(INDICATORS) do
        local frame = self["indicator" .. pos]
        if frame then
            ClearIndicatorFrame(frame)
        end
    end
end

local function HandleTooltip(self, event)
    local mode = self.showAuraTooltipInCombat
    if mode ~= "OUT_COMBAT" and mode ~= "IN_COMBAT" then return end

    local enable = (mode == "IN_COMBAT") == (event == "PLAYER_REGEN_DISABLED")
    local auras = self.Auras
    for i = 1, auras.createdButtons or 0 do
        auras[i]:EnableMouse(enable)
    end
end

-- ========================================================================
-- Retail (12.1): grid auras run on the AuraContainer system — the container
-- tracks and renders the auras inside blizzards secure environment, so the
-- display keeps working while aura values are secret in combat. The oUF Auras
-- element is not registered on retail (frame.Auras stays nil).
--
-- Group model (one container, everything flows together from the bottom right
-- like the old element):
--   * importantDispellable / importantOnly: blizzards boss aura flag (isBossAura),
--     sized by the important/dispel scale priority
--   * dispellableDebuffs: RAID_PLAYER_DISPELLABLE token, dispel scale
--   * debuffs: everything else (boss auras excluded, so nothing shows twice);
--     advanced filter branches replace this group when filters are selected
--   * buffs: base group, advanced filter branches replace it when selected
-- ========================================================================

local GRID_BUFF_SIZE = 14
local GRID_DEBUFF_SIZE = 16

-- ---- aura indicators (retail): one single-button tracker container per
-- configured position. The engine drives icon, stacks, cooldown swipe and the
-- BAR duration bar, so the indicators keep working while aura values are secret.
-- The visible widgets are children of the aura button (inbound API requirement)
-- but ANCHORED to the container: the button subtree becomes access restricted
-- after creation, the container stays ours and can be resized/re-anchored by the
-- settings at any time.

local function BuildIndicatorSpellList(spellId)
    local list = { [spellId] = true }
    local indicators = GW.AURAS_INDICATORS[GW.myclass]
    local predefined = indicators and indicators[spellId]
    for _, includedId in ipairs(predefined and predefined.sameSlot or {}) do
        list[includedId] = true
    end
    -- custom spell ids have no color of their own
    return list, predefined and predefined.color
end

local function CreateGridIndicatorTracker(frame, pos, spellList, indicatorColor)
    local isBar = pos == "BAR"
    local widgets = {}
    -- mutable: the reuse path swaps the color when the position gets a different
    -- spell assigned — a plain captured value would stay frozen at creation time
    local colorState = { color = indicatorColor }

    -- geometry carrier: the widgets are children of the aura button (inbound API
    -- requirement) but ANCHOR to this frame. The button subtree gets access
    -- restricted, and the AuraContainer re-applies its self-measured size after
    -- every engine layout — the sizer is the only rect that stays fully ours, so
    -- the settings can position/resize the indicator at any time
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetSize(13, 13)

    local container = GW.CreateAuraTrackerContainer({
        parent = frame,
        unit = frame.__unit,
        filter = "HELPFUL|PLAYER",
        spellIDs = spellList,
        width = 13,
        height = 13,
        createWidgets = function(button)
            if isBar then
                local bar = CreateFrame("StatusBar", nil, button)
                bar:SetPoint("TOPLEFT", holder, "TOPLEFT")
                bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT")
                bar:SetOrientation("VERTICAL")
                bar:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
                bar:SetStatusBarColor(1, 0.5, 0)

                bar.bg = bar:CreateTexture(nil, "BORDER")
                bar.bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
                bar.bg:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 1)
                bar.bg:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
                bar.bg:SetVertexColor(0, 0, 0, 1)

                widgets.bar = bar
                return { durationBar = bar }
            end

            GW.AddPandemicHighlight(button, holder, function() return frame.pandemicHighlight end, button)

            local backdrop = button:CreateTexture(nil, "BACKGROUND")
            backdrop:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
            backdrop:SetVertexColor(0, 0, 0)
            backdrop:SetPoint("TOPLEFT", holder, "TOPLEFT")
            backdrop:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT")

            -- monochrome square (indicator color) and spell icon share the slot,
            -- the settings toggle which of the two is visible
            local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
            cooldown:SetDrawBling(false)
            cooldown:SetDrawEdge(false)
            cooldown:SetHideCountdownNumbers(true)
            button:SetDurationCooldown(cooldown)

            local face = CreateFrame("Frame", nil, button)
            face:SetAllPoints(holder)
            face:SetFrameLevel(button:GetFrameLevel() + 2)

            local color = face:CreateTexture(nil, "ARTWORK")
            color:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
            color:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
            color:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)

            local icon = face:CreateTexture(nil, "ARTWORK", nil, 1)
            icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
            icon:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)
            button:SetIcon(icon)

            local stacks = face:CreateFontString(nil, "OVERLAY")
            stacks:SetFont(UNIT_NAME_FONT, 10, "OUTLINE")
            stacks:SetJustifyH("CENTER")
            stacks:SetPoint("CENTER", holder, "CENTER")
            button:SetApplicationCount(stacks)

            -- apply the current settings right away — the widgets only exist from the
            -- first button on, the settings updater can run before that
            local r, g, b = (colorState.color or GW.Colors.FallbackWhite):GetRGB()
            color:SetVertexColor(r, g, b)
            color:SetShown(not frame.showRaidIndicatorIcon)
            icon:SetShown(frame.showRaidIndicatorIcon and true or false)
            ApplyIndicatorTimerStyle(cooldown, face, holder, frame.raidIndicatorTimerStyle)
            stacks:SetShown(frame.showRaidIndicatorStacks and true or false)

            widgets.colorTexture, widgets.icon, widgets.cooldown, widgets.stacks, widgets.face = color, icon, cooldown, stacks, face
            return {}
        end,
    })

    -- above the frames health/power textures, like the old indicator template
    -- (frameLevel 20 in gridFrameAuraIndicator.xml)
    container:SetFrameLevel(20)
    -- park the container itself — it renders nothing (the widgets follow the sizer),
    -- but an unanchored ancestor would keep the widgets from rendering
    container:SetPoint("TOPRIGHT", frame, "TOPRIGHT")
    container.gwWidgets = widgets
    container.gwIsBar = isBar
    container.gwSizer = holder
    container.gwColorState = colorState
    return container
end

-- (re)applies position, size, spell list and display modes of all configured
-- indicators; returns the spell ids owned by ICON indicators so the regular buff
-- display can suppress them (the corner indicator replaces the buff icon, the BAR
-- keeps it — like the old shouldDisplay logic)
-- every tracker/engine call below is guarded by cached state: the settings pipeline
-- (UpdateGridSettings "ALL") runs this for EVERY grid frame — unguarded re-applies
-- trigger container re-evaluations and freeze the client on large raids
local function UpdateGridIndicators(frame)
    local trackers = frame.gwIndicatorTrackers
    if not trackers then return nil end

    local size = tonumber(frame.raidIndicatorSize) or 13
    local barWidth = tonumber(frame.raidIndicatorBarWidth) or 2
    local iconIndicatorSpells

    for _, pos in ipairs(INDICATORS) do
        local spellId = frame.raidIndicators and tonumber(frame.raidIndicators[pos]) or 0
        local tracker = trackers[pos]

        if spellId and spellId > 0 then
            if not tracker or tracker.gwAppliedSpellId ~= spellId then
                local spellList, predefined = BuildIndicatorSpellList(spellId)
                if not tracker then
                    tracker = CreateGridIndicatorTracker(frame, pos, spellList, predefined)
                    trackers[pos] = tracker
                else
                    tracker:SetAuraGroupCandidateFilters("tracker", { includeSpellIDs = spellList })
                end
                tracker.gwAppliedSpellId = spellId
                tracker.gwSpellList = spellList
                tracker.gwIndicatorColor = predefined
                -- keep the createWidgets closure in sync — buttons built AFTER a
                -- spell reassignment must use the new spells color
                tracker.gwColorState.color = predefined
            end

            if not tracker.gwAppliedActive then
                tracker.gwAppliedActive = true
                tracker:SetAuraGroupMaxFrameCount("tracker", 1)
            end
            if frame.__unit and tracker.gwAppliedUnit ~= frame.__unit then
                tracker.gwAppliedUnit = frame.__unit
                tracker:GwSetUnit(frame.__unit)
            end

            local geoSig = pos == "BAR" and ("BAR:" .. barWidth) or (pos .. ":" .. size)
            if tracker.gwAppliedGeoSig ~= geoSig then
                tracker.gwAppliedGeoSig = geoSig
                -- geometry lives on the sizer frame — the widgets anchor to it and
                -- the engine never touches it (unlike the container, which re-applies
                -- its self-measured size after every layout)
                local sizer = tracker.gwSizer
                sizer:ClearAllPoints()
                if pos == "BAR" then
                    -- left edge flush on the frame, growing right — a fixed right
                    -- side offset would leave a width dependent gap
                    sizer:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
                    sizer:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
                    sizer:SetWidth(barWidth)
                else
                    local config = INDICATOR_CONFIG[pos]
                    sizer:SetSize(size, size)
                    sizer:SetPoint(config.point, frame, config.point, config.x, config.y)
                end
            end

            if pos ~= "BAR" then
                -- display modes; best effort — the widgets are button children and the
                -- subtree can be access restricted while auras are secret. New buttons
                -- apply the current settings themselves in createWidgets.
                local r, g, b = (tracker.gwIndicatorColor or GW.Colors.FallbackWhite):GetRGB()
                local modeSig = strjoin(":", tostring(frame.showRaidIndicatorIcon), tostring(frame.raidIndicatorTimerStyle),
                    tostring(frame.showRaidIndicatorStacks), r, g, b)
                if tracker.gwAppliedModeSig ~= modeSig then
                    local w = tracker.gwWidgets
                    local ok = pcall(function()
                        w.icon:SetShown(frame.showRaidIndicatorIcon and true or false)
                        w.colorTexture:SetShown(not frame.showRaidIndicatorIcon)
                        w.colorTexture:SetVertexColor(r, g, b)
                        ApplyIndicatorTimerStyle(w.cooldown, w.face, tracker.gwSizer, frame.raidIndicatorTimerStyle)
                        w.stacks:SetShown(frame.showRaidIndicatorStacks and true or false)
                    end)
                    if ok then
                        tracker.gwAppliedModeSig = modeSig
                    end
                end

                iconIndicatorSpells = iconIndicatorSpells or {}
                for id in pairs(tracker.gwSpellList) do
                    iconIndicatorSpells[id] = true
                end
            end
        elseif tracker and tracker.gwAppliedActive then
            tracker.gwAppliedActive = false
            tracker:SetAuraGroupMaxFrameCount("tracker", 0)
        end
    end

    return iconIndicatorSpells
end

-- resource bar aware aura anchoring: with the "HEALER" mode only healer frames
-- carry the power bar, the others anchor lower
local function HasGridResourceBar(frame)
    if frame.showResscoureBar == "ALL" then
        return true
    end
    if frame.showResscoureBar ~= "HEALER" then
        return false
    end
    return UnitGroupRolesAssigned(frame.__unit or "player") == "HEALER"
end

local function AnchorGridAuraContainer(frame)
    local container = frame.gwAuraContainer
    if not container then return end

    local offsetY = HasGridResourceBar(frame) and 5 or 2
    if frame.gwAuraAnchorY ~= offsetY then
        frame.gwAuraAnchorY = offsetY
        container:ClearAllPoints()
        container:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, offsetY)
    end
end

-- Aura tooltip setting. "OUT_COMBAT" is suppressed by the engine via
-- SetHideTooltipInCombat, only the inverse "IN_COMBAT" mode has to toggle the mouse
-- on the regen events. The applied state is cached on full success only — buttons
-- can be access restricted in combat and are retried on the next regen event.
local function ApplyGridAuraMouseState(frame)
    local container = frame.gwAuraContainer
    if not container then return end

    local mode = frame.showAuraTooltipInCombat
    local hideInCombat = mode == "OUT_COMBAT"
    local enable = (not mode or mode == "ALWAYS" or hideInCombat
        or (mode == "IN_COMBAT" and InCombatLockdown())) and true or false

    container.gwConfig.enableMouse = enable
    container.gwConfig.hideTooltipInCombat = hideInCombat
    if frame.gwAuraMouseEnabled ~= enable or frame.gwAuraHideTooltip ~= hideInCombat then
        local allApplied = true
        GW.ForEachAuraContainerButton(container, function(button)
            if not pcall(button.EnableMouse, button, enable) then
                allApplied = false
            end
            if not pcall(button.SetHideTooltipInCombat, button, hideInCombat) then
                allApplied = false
            end
        end)
        if allApplied then
            frame.gwAuraMouseEnabled = enable
            frame.gwAuraHideTooltip = hideInCombat
        end
    end
end

local gridEventFrames
local function RegisterGridAuraEvents(frame)
    if not gridEventFrames then
        gridEventFrames = {}
        local watcher = CreateFrame("Frame")
        watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        watcher:RegisterEvent("PLAYER_ROLES_ASSIGNED")
        watcher:RegisterEvent("GROUP_ROSTER_UPDATE")
        watcher:SetScript("OnEvent", function(_, event)
            for f in pairs(gridEventFrames) do
                if event == "PLAYER_ROLES_ASSIGNED" or event == "GROUP_ROSTER_UPDATE" then
                    AnchorGridAuraContainer(f)
                else
                    ApplyGridAuraMouseState(f)
                    -- retries indicator display modes whose in-combat application
                    -- failed (everything unchanged is skipped by the caches)
                    UpdateGridIndicators(f)
                end
            end
        end)
    end
    gridEventFrames[frame] = true
end

-- shallow spell-set comparison, used to keep a STABLE exclude table reference —
-- a fresh table every pass would defeat the factory's change detection
local function SameSpellSet(a, b)
    if a == b then return true end
    if not a or not b then return false end
    for k in pairs(a) do
        if not b[k] then return false end
    end
    for k in pairs(b) do
        if not a[k] then return false end
    end
    return true
end

-- stable candidate filter table for "everything except boss auras". SpellID-based
-- include/exclude lists (GW.ImportantRaidDebuff) are IGNORED by the engine for
-- harmful auras on friendly units (AuraContainerUtil.CanApplyIdentityCandidateFilters,
-- anti-"Move now!" rule) — the flag-based isBossAura field is always applied
local importantExcludeFilters
local function GetImportantExcludeFilters()
    if not importantExcludeFilters then
        importantExcludeFilters = { isBossAura = false }
    end
    return importantExcludeFilters
end

local function UpdateGridAuraContainers(frame)
    local container = frame.gwAuraContainer
    if not container then return end
    local cfg = container.gwConfig

    cfg.maximumLineSize = (frame.unitWidth or frame:GetWidth() or 40) - 2

    -- indicators first: icon indicators own their spells exclusively, the regular
    -- buff display suppresses them (together with the per grid ignore list)
    local iconIndicatorSpells = UpdateGridIndicators(frame)
    local exclude = iconIndicatorSpells
    for spellId, enabled in pairs(frame.ignoredAuraSpellIDs or {}) do
        if enabled then
            exclude = exclude or {}
            exclude[spellId] = true
        end
    end
    -- keep the previous table reference when the content is unchanged, so the
    -- factory's candidate filter change detection can skip the re-apply
    if SameSpellSet(exclude, frame.gwAuraExcludeCache) then
        exclude = frame.gwAuraExcludeCache
    else
        frame.gwAuraExcludeCache = exclude
    end
    cfg.excludeSpellIDs = exclude

    local showImportant = frame.raidShowImportantInstanceDebuffs
    local debuffSize = frame.debuffSize or GRID_DEBUFF_SIZE
    local importantScale = tonumber(frame.raidDebuffScale) or 1
    local dispelScale = tonumber(frame.raidDispelDebuffScale) or 1
    local prioScale = GW.GetDebuffScaleBasedOnPrio and GW.GetDebuffScaleBasedOnPrio() or math.max(importantScale, dispelScale)

    -- advanced filters narrow the generic buffs/debuffs groups; the important
    -- and dispellable groups always show unfiltered
    local buffSuffix, buffSelection = GW.BuildAuraFilterSuffix(frame.buffFilters)
    local debuffSuffix, debuffSelection = GW.BuildAuraFilterSuffix(frame.debuffFilters)

    -- boss auras leave the generic groups (candidate based, see below)
    local importantExclude = showImportant and GetImportantExcludeFilters() or nil

    for _, group in next, cfg.groups do
        group.gwBaseFilter = group.gwBaseFilter or group.filter
        if group.key == "importantDispellable" then
            GW.ApplyStableCandidates(group, GW.ComposeAuraGroupCandidates(group, nil, nil))
            group.size = GW.RoundInt(debuffSize * prioScale)
            group.maxFrameCount = (frame.showDebuffs and showImportant) and 12 or 0
        elseif group.key == "importantOnly" then
            GW.ApplyStableCandidates(group, GW.ComposeAuraGroupCandidates(group, nil, nil))
            group.size = GW.RoundInt(debuffSize * importantScale)
            group.maxFrameCount = (frame.showDebuffs and showImportant) and 12 or 0
        elseif group.key == "dispellableDebuffs" then
            group.filter = group.gwBaseFilter
            GW.ApplyStableCandidates(group, GW.ComposeAuraGroupCandidates(group, nil, importantExclude))
            group.size = GW.RoundInt(debuffSize * dispelScale)
            group.maxFrameCount = frame.showDebuffs and 12 or 0
        elseif group.key == "debuffs" then
            group.filter = group.gwBaseFilter .. debuffSuffix
            GW.ApplyStableCandidates(group, GW.ComposeAuraGroupCandidates(group, debuffSelection, importantExclude))
            group.size = debuffSize
            group.maxFrameCount = (frame.showDebuffs and not frame.showOnlyDispelDebuffs) and 12 or 0
        elseif group.key == "buffs" then
            group.filter = group.gwBaseFilter .. buffSuffix
            GW.ApplyStableCandidates(group, GW.ComposeAuraGroupCandidates(group, buffSelection, nil))
            group.size = frame.buffSize or GRID_BUFF_SIZE
            group.maxFrameCount = frame.showBuffs and 12 or 0
        end
    end

    AnchorGridAuraContainer(frame)
    ApplyGridAuraMouseState(frame)
    container:GwUpdateLayout()

    if frame.__unit and container.gwAppliedUnit ~= frame.__unit then
        container.gwAppliedUnit = frame.__unit
        container:GwSetUnit(frame.__unit)
    end
end

local function Construct_GridAuraContainers(frame, unit)
    local container = GW.CreateUnitAuraContainer({
        parent = frame,
        unit = unit or frame.__unit,
        pandemicEnabled = function() return frame.pandemicHighlight end,
        dispelIconEnabled = function() return frame.showDispelIcon end,
        dispelBorderEnabled = function() return frame.showDispelBorder end,
        iconDurationEnabled = function() return frame.showDebuffDuration end,
        tooltipAnchor = { "ANCHOR_BOTTOMLEFT", -5, -5 },
        anchorPoint = "BOTTOMRIGHT",
        growLeft = true,
        growUp = true,
        elementSpacing = 1,
        lineSpacing = 1,
        onSettingsRefresh = function() UpdateGridAuraContainers(frame) end,
        groups = {
            -- isBossAura instead of spellID lists (those are ignored for debuffs on
            -- friendly units) and gwDispelRole candidates instead of token splits
            -- (those fail open for secret auras) — candidates stay exact
            { key = "importantDispellable", filter = "HARMFUL", candidateFilters = { isBossAura = true }, gwDispelRole = "include", size = GRID_DEBUFF_SIZE, maxFrameCount = 0, isDebuff = true, hideDuration = true, showDispelIcon = true, dispelIconSize = 10 },
            { key = "importantOnly", filter = "HARMFUL", candidateFilters = { isBossAura = true }, gwDispelRole = "exclude", size = GRID_DEBUFF_SIZE, maxFrameCount = 0, isDebuff = true, hideDuration = true },
            { key = "dispellableDebuffs", filter = "HARMFUL", gwDispelRole = "include", size = GRID_DEBUFF_SIZE, maxFrameCount = 12, isDebuff = true, hideDuration = true, showDispelIcon = true, dispelIconSize = 10 },
            { key = "debuffs", filter = "HARMFUL", gwDispelRole = "exclude", size = GRID_DEBUFF_SIZE, maxFrameCount = 12, isDebuff = true, hideDuration = true },
            { key = "buffs", filter = "HELPFUL", size = GRID_BUFF_SIZE, maxFrameCount = 12, hideDuration = true, showPandemic = true },
        },
    })
    container:SetFrameLevel(frame.RaisedElementParent and frame.RaisedElementParent.AuraLevel or (frame:GetFrameLevel() + 4))
    container:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    frame.gwAuraContainer = container
    RegisterGridAuraEvents(frame)
end

-- Deferred construction: an AuraContainer with its aura groups is an expensive engine
-- object, and the secure headers pre-create ~125 hidden grid frames at login BEFORE any
-- unit exists — building the containers eagerly cost tens of MB with zero benefit.
-- Built on the frames first real unit instead; every runtime entry point above already
-- no-ops while gwAuraContainer is nil, and the current settings are applied right after
local gridAuraContainerCount = 0
local function EnsureGridAuraContainers(frame, unit)
    if frame.gwAuraContainer then
        return
    end
    Construct_GridAuraContainers(frame, unit)
    UpdateGridAuraContainers(frame)

    gridAuraContainerCount = gridAuraContainerCount + 1
    GW.Debug("grid aura containers built:", gridAuraContainerCount, "->", frame:GetDebugName(), unit or frame.__unit)
end
-- /dump GW.GetGridAuraContainerCount() — how many grid frames actually built their containers
function GW.GetGridAuraContainerCount()
    return gridAuraContainerCount
end

local function CreateAuraIndicator(frame, pos)
    local config = INDICATOR_CONFIG[pos]
    if not config then return nil end

    local indicator = CreateFrame("Frame", nil, frame, "GwGridFrameAuraIndicator")

    indicator:SetPoint(config.point, frame, config.point, config.x, config.y)
    indicator.color = { r = 1, g = 1, b = 1 }
    indicator.face = CreateFrame("Frame", nil, indicator)
    indicator.face:SetAllPoints()
    indicator.face:SetFrameLevel(indicator:GetFrameLevel() + 2)
    indicator.icon:SetParent(indicator.face)
    -- a full pixel around the icon, the ring style shows in it
    indicator.icon:ClearAllPoints()
    indicator.icon:SetPoint("TOPLEFT", 1, -1)
    indicator.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    indicator.textFrame:SetFrameLevel(indicator:GetFrameLevel() + 4)
    indicator.cooldown:HookScript("OnCooldownDone", function()
        ClearIndicatorFrame(indicator)
    end)

    return indicator
end

local function Construct_Auras(frame)
    if GW.isModern then
        -- no oUF Auras element on retail (reading aura data from insecure code is
        -- blocked while values are secret) — frame.Auras stays nil, the display
        -- runs through the AuraContainer, which is built lazily on the first unit
        frame.gwIndicatorTrackers = {}

        -- the containers earn their cost only for REAL units: the secure header assigns
        -- unit tokens (raid1..raid40) to all pre-created frames at login, long before
        -- those units exist, so every build trigger runs through the UnitExists check
        -- below. Frames force-shown without an existing unit (the Move HUD preview)
        -- skip the build too, they have no auras to display anyway
        local function EnsureGridAurasIfReal(self)
            if self.gwAuraContainer or not self.__unit then
                return
            end
            -- UnitExists could hand back a secret one day — when in doubt build,
            -- a spare container is cheaper than a thrown truthiness test
            local exists = UnitExists(self.__unit)
            if GW.NotSecretValue(exists) and not exists then
                return
            end
            EnsureGridAuraContainers(self, self.__unit)
        end

        frame:HookScript("OnShow", EnsureGridAurasIfReal)

        frame:HookScript("OnAttributeChanged", function(self, name, value)
            if name ~= "unit" or not value then
                return
            end

            if not self.gwAuraContainer then
                if self:IsShown() then
                    EnsureGridAurasIfReal(self)
                end
                return
            end

            -- the secure header re-targets the frame (raid1 -> raid2, ...): keep the
            -- containers on the same unit as the frame
            if self.gwAuraContainer.gwAppliedUnit ~= value then
                self.gwAuraContainer.gwAppliedUnit = value
                self.gwAuraContainer:GwSetUnit(value)
            end
            for _, tracker in pairs(self.gwIndicatorTrackers) do
                if tracker.gwAppliedUnit ~= value then
                    tracker.gwAppliedUnit = value
                    tracker:GwSetUnit(value)
                end
            end
            -- the resource bar anchoring depends on the units role
            AnchorGridAuraContainer(self)
        end)

        -- frames that are already live when they get styled (profile switches)
        if frame:IsShown() and frame.__unit and UnitExists(frame.__unit) then
            EnsureGridAuraContainers(frame)
        end

        return nil
    end

    local auras = CreateFrame('Frame', '$parentAuras', frame)
    auras:SetSize(frame:GetSize())
    auras:SetFrameLevel(frame.RaisedElementParent.AuraLevel)

    -- init settings
    auras.initialAnchor = "BOTTOMRIGHT"
    auras.growthX = "LEFT"
    auras.spacingX = 1
    auras.spacingY = 1
    auras.disableCooldown = true
    auras.reanchorIfVisibleChanged = true

    auras.PostCreateButton = Construct_AuraIcon
    auras.PostUpdateButton = PostUpdateButton
    auras.FilterAura = FilterAura

    auras.PostUpdateInfoRemovedAuraID = PostUpdateInfoRemovedAuraID
    auras.PostProcessAuraData = PostProcessAuraData
    auras.PreUpdate = PreUpdateAuras

    auras.size = 14 -- dynamic
    auras.SetPosition = SetAuraPosition

    frame:RegisterEvent("PLAYER_REGEN_DISABLED", HandleTooltip, true)
    frame:RegisterEvent("PLAYER_REGEN_ENABLED", HandleTooltip, true)

    -- construct the aura indicators
    for _, pos in ipairs(INDICATORS) do
        if INDICATOR_CONFIG[pos] then
            auras["indicator" .. pos] = CreateAuraIndicator(frame, pos)
        end
    end

    local indicatorBar = CreateFrame("StatusBar", '$parentIndicatorBar', frame)
    indicatorBar:SetFrameLevel(20)
    indicatorBar:SetOrientation("VERTICAL")
    indicatorBar:SetMinMaxValues(0, 1)
    indicatorBar:SetSize(2, 2)
    indicatorBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 3, 0)
    indicatorBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 3, 0)
    indicatorBar:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
    indicatorBar:SetStatusBarColor(1, 0.5, 0)
    indicatorBar.isIndicatorBar = true
    indicatorBar:Hide()

    indicatorBar.bg = indicatorBar:CreateTexture(nil, "BORDER")
    indicatorBar.bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
    indicatorBar.bg:SetPoint("TOPLEFT", indicatorBar, "TOPLEFT", 0, 1)
    indicatorBar.bg:SetPoint("BOTTOMRIGHT", indicatorBar, "BOTTOMRIGHT", 1, -1)
    indicatorBar.bg:SetVertexColor(0, 0, 0, 1)
    auras.indicatorBAR = indicatorBar

    if C_CurveUtil then
        auras.dispelColorCurve = C_CurveUtil.CreateColorCurve()
        auras.dispelColorCurve:SetType(Enum.LuaCurveType.Step)
        for _, dispelIndex in next, GW.Enum.DispelType do
            if GW.Colors.DebuffColors[dispelIndex] then
                auras.dispelColorCurve:AddPoint(dispelIndex, GW.Colors.DebuffColors[dispelIndex])
            end
        end
    end

	return auras
end
GW.Construct_Auras = Construct_Auras

local function UpdateIndicatorSettings(frame)
    local indicatorSize = tonumber(frame.raidIndicatorSize) or 13
    local indicatorBarWidth = tonumber(frame.raidIndicatorBarWidth) or 2

    for _, pos in ipairs(INDICATORS) do
        if INDICATOR_CONFIG[pos] then
            local indicator = frame.Auras["indicator" .. pos]
            indicator:SetSize(indicatorSize, indicatorSize)
            ApplyIndicatorTimerStyle(indicator.cooldown, indicator.face, indicator, frame.raidIndicatorTimerStyle)
        end
    end

    frame.Auras.indicatorBAR:SetWidth(indicatorBarWidth)
end

local function UpdateAurasSettings(frame)
    if GW.isModern then
        UpdateGridAuraContainers(frame)
        return
    end

    frame.Auras:ClearAllPoints()
    frame.Auras:SetPoint('TOPLEFT', frame, 'TOPLEFT')
    if frame.showResscoureBar == "ALL" or frame.showResscoureBar == "HEALER" then
        frame.Auras:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', -2, 5)
    else
        frame.Auras:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', -2, 2)
    end

    frame.Auras:SetSize(frame.unitWidth - 2, frame.unitHeight - 2)
    frame.Auras.size = frame.buffSize or 14
    frame.Auras.forceShow = frame.forceShowAuras
    UpdateIndicatorSettings(frame)

    frame.Auras:ForceUpdate()
end
GW.UpdateAurasSettings = UpdateAurasSettings
