---@class GW2
local GW = select(2, ...)
local L = GW.L
local RoundDec = GW.RoundDec
local RT = GW.REP_TEXTURES

local isSearchResult = nil
local firstReputationCat = 1
local lastReputationCat = 1
local DETAIL_H = 65
local DETAIL_LG_H = 140
local DETAIL_LG_NODESC_H = 95 -- expanded row without description block

local function HasDescription(data)
    return data ~= nil and data.description ~= nil and data.description ~= ""
end

local function GetExpandedHeight(data)
    return HasDescription(data) and DETAIL_LG_H or DETAIL_LG_NODESC_H
end

local g_selectionBehavior = nil
local updateQueued = false

local factionDataCache = {}

local ExpandAllFactionHeaders = C_Reputation and C_Reputation.ExpandAllFactionHeaders or ExpandAllFactionHeaders
local SetWatchedFactionByIndex = C_Reputation and C_Reputation.SetWatchedFactionByIndex or SetWatchedFactionIndex
local ToggleFactionAtWar = C_Reputation and C_Reputation.ToggleFactionAtWar or FactionToggleAtWar
local GetNumFactions = C_Reputation and C_Reputation.GetNumFactions or GetNumFactions
local IsMajorFaction = C_Reputation.IsMajorFaction

-- session reputation gain: a baseline per factionID is taken when entering the world and kept in
-- memory only, so it resets on login and reload like the money session data (or manually via
-- ctrl + right click); the gain is simply current total minus baseline
local function GetFactionTotalStanding(data)
    local total = data.currentStanding or 0
    if data.factionID and IsMajorFaction(data.factionID) and C_MajorFactions then
        local major = C_MajorFactions.GetMajorFactionData(data.factionID)
        if major then
            total = (major.renownLevel or 0) * (major.renownLevelThreshold or 0) + (major.renownReputationEarned or 0)
        end
    end
    if data.factionID and C_Reputation.IsFactionParagonForCurrentPlayer(data.factionID) then
        local currentValue = C_Reputation.GetFactionParagonInfo(data.factionID)
        total = total + (currentValue or 0)
    end
    return total
end
GW.GetFactionTotalStanding = GetFactionTotalStanding

local sessionBaseline = {}

local updatingSessionBaseline = false
local lastNumFactions
local function UpdateSessionBaseline(reset, expandHeaders)
    if updatingSessionBaseline then return end
    updatingSessionBaseline = true -- ExpandAllFactionHeaders fires UPDATE_FACTION synchronously
    local store = sessionBaseline
    if reset then
        wipe(store)
    end
    if expandHeaders then
        ExpandAllFactionHeaders() -- collapsed headers hide their factions from the index range
    end
    for factionIndex = 1, GetNumFactions() do
        local data = GW.GetFactionDataByIndex(factionIndex)
        if data and not data.isHeader and data.factionID and store[data.factionID] == nil then
            store[data.factionID] = GetFactionTotalStanding(data)
        end
    end
    lastNumFactions = GetNumFactions()
    updatingSessionBaseline = false
end

local function GetSessionGain(data)
    if not data.factionID then return 0 end
    local baseline = sessionBaseline[data.factionID]
    if baseline == nil then return 0 end
    return GetFactionTotalStanding(data) - baseline
end

local sessionTracker = CreateFrame("Frame")
sessionTracker:RegisterEvent("PLAYER_ENTERING_WORLD")
sessionTracker:RegisterEvent("UPDATE_FACTION")
sessionTracker:SetScript("OnEvent", function(_, event, isLogin, isReload)
    if event == "PLAYER_ENTERING_WORLD" then
        -- the baseline is the state at login, a loading screen later changes nothing
        if isLogin or isReload then
            UpdateSessionBaseline(false, true)
        end
    elseif GetNumFactions() ~= lastNumFactions then
        -- a rep gain changes no rows, only a new faction (or a header toggle) does; no header expanding here
        UpdateSessionBaseline()
    end
end)

local ReputationFrameEvents = {
	"QUEST_LOG_UPDATE",
	"UPDATE_FACTION",
}
if GW.isModern then
    tinsert(ReputationFrameEvents, "MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
    tinsert(ReputationFrameEvents, "MAJOR_FACTION_UNLOCKED")
end

local function SetFontWithShadow(element, font, size, sizeAddition)
    element:GwSetFontTemplate(font, size, "SHADOW", sizeAddition)
end

-- the reward icon of a faction with a pending paragon chest: a slowly turning flare behind it and a soft pulse
-- of the icon itself, both looping while the row is shown
local function AddParagonIndicatorAnimation(indicator)
    local flare = indicator:CreateTexture(nil, "BACKGROUND")
    flare:SetTexture("Interface/AddOns/GW2_UI/textures/hud/level-up-flare.png")
    flare:SetPoint("CENTER")
    flare:SetSize(32, 32)

    local group = indicator:CreateAnimationGroup()
    group:SetLooping("REPEAT")

    local rotation = group:CreateAnimation("Rotation")
    rotation:SetTarget(flare)
    rotation:SetDegrees(-360)
    rotation:SetDuration(12)
    rotation:SetOrder(1)

    local fadeOut = group:CreateAnimation("Alpha")
    fadeOut:SetTarget(indicator.Icon)
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0.6)
    fadeOut:SetDuration(1.5)
    fadeOut:SetSmoothing("IN_OUT")
    fadeOut:SetOrder(1)

    local fadeIn = group:CreateAnimation("Alpha")
    fadeIn:SetTarget(indicator.Icon)
    fadeIn:SetFromAlpha(0.6)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(1.5)
    fadeIn:SetSmoothing("IN_OUT")
    fadeIn:SetStartDelay(1.5)
    fadeIn:SetOrder(1)

    indicator.animationGroup = group
end

local GLOW_TEXTURE = "Interface/AddOns/GW2_UI/textures/uistuff/rowglow.png"
local GLOW_MIN, GLOW_MAX = 0.35, 0.62
local PULSE_PEAK = 0.28
local CYCLE = 4
local function AddParagonRowAnimation(button)
    local function Burst(sublevel, blend)
        local texture = button:CreateTexture(nil, "ARTWORK", nil, sublevel)
        texture:SetTexture(GLOW_TEXTURE)
        texture:SetBlendMode(blend)
        texture:SetVertexColor(GW.Colors.FactionBarColors[9]:GetRGB())
        texture:SetPoint("TOPLEFT")
        texture:SetPoint("BOTTOMLEFT")
        texture:SetPoint("RIGHT", button, "CENTER", 0, 0) -- runs out around the middle of the row
        texture:Hide()
        return texture
    end
    local glow = Burst(3, "BLEND")
    glow:SetAlpha(GLOW_MIN)
    local pulse = Burst(4, "ADD")
    pulse:SetAlpha(0)

    local group = button:CreateAnimationGroup()
    group:SetLooping("REPEAT")

    local function Alpha(target, from, to, duration, delay)
        local anim = group:CreateAnimation("Alpha")
        anim:SetTarget(target)
        anim:SetFromAlpha(from)
        anim:SetToAlpha(to)
        anim:SetDuration(duration)
        anim:SetStartDelay(delay or 0)
        anim:SetSmoothing("IN_OUT")
        anim:SetOrder(1)
    end

    Alpha(glow, GLOW_MIN, GLOW_MAX, CYCLE / 2)
    Alpha(glow, GLOW_MAX, GLOW_MIN, CYCLE / 2, CYCLE / 2)

    Alpha(pulse, 0, PULSE_PEAK, 0.5)
    Alpha(pulse, PULSE_PEAK, 0, 1.3, 0.5)
    Alpha(pulse, 0, 0, CYCLE - 1.8, 1.8)

    local grow = group:CreateAnimation("Scale")
    grow:SetTarget(pulse)
    grow:SetScaleFrom(0.9, 1)
    grow:SetScaleTo(1.15, 1)
    grow:SetOrigin("LEFT", 0, 0)
    grow:SetDuration(1.8)
    grow:SetSmoothing("OUT")
    grow:SetOrder(1)

    group:SetScript("OnPlay", function()
        glow:Show()
        pulse:Show()
    end)
    group:SetScript("OnStop", function()
        glow:Hide()
        pulse:Hide()
    end)
    button.paragonRowAnimation = group
end

local DETAIL_INDICATOR_SIZE = 24
local function SetDetailsParagon(frame, pending)
    if pending and not frame.paragonIndicator then
        local indicator = CreateFrame("Frame", nil, frame)
        indicator:SetSize(DETAIL_INDICATOR_SIZE, DETAIL_INDICATOR_SIZE)
        indicator.Icon = indicator:CreateTexture(nil, "ARTWORK")
        indicator.Icon:SetTexture("Interface/AddOns/GW2_UI/textures/icons/rewards-icon.png")
        indicator.Icon:SetAllPoints()
        indicator:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["Paragon"], 1, 1, 1)
            GameTooltip:Show()
        end)
        indicator:SetScript("OnLeave", GameTooltip_Hide)
        AddParagonIndicatorAnimation(indicator)
        AddParagonRowAnimation(frame)
        frame.paragonIndicator = indicator
    end
    if not frame.paragonIndicator then return end

    local indicator = frame.paragonIndicator
    if pending then
        indicator:ClearAllPoints()
        indicator:SetPoint("LEFT", frame.name, "LEFT", frame.name:GetStringWidth() + 6, 0)
        indicator:Show()
        indicator.animationGroup:Play()
        frame.paragonRowAnimation:Play()
    else
        indicator:Hide()
        indicator.animationGroup:Stop()
        frame.paragonRowAnimation:Stop()
    end
end

local function sortFactionsStatus(tbl)
    table.sort(tbl, function(a, b)
            if a.isFriend ~= b.isFriend then
                return b.isFriend
            elseif a.reaction ~= b.reaction then
                return a.reaction > b.reaction
            else
                return a.reaction < b.reaction
            end
        end)
    return tbl
end

local function addToFactionTable(factionTbl, reaction, standingText, isFriend, name, hasRewardPending, pendingParagonRewardFactions)
    for _, v in ipairs(factionTbl) do
        if v.isFriend == isFriend and v.standingText == standingText then
            v.counter = v.counter + 1
            if hasRewardPending then
                tinsert(pendingParagonRewardFactions, {name = name})
            end
            return true
        end
    end

    if hasRewardPending then
        tinsert(pendingParagonRewardFactions, {name = name})
    end

    tinsert(factionTbl, {reaction = reaction, standingText = standingText, isFriend = isFriend, counter = 1})
    return false
end

local function UpdateCategories(self, details)
    self:SetDataProvider(CreateDataProvider(details), ScrollBoxConstants.RetainScrollPosition)
end

local function UpdateDetailsData(self, details)
    local selectedFactionIndex
    if g_selectionBehavior then
        local selected = g_selectionBehavior:GetSelectedElementData()[1]
        selectedFactionIndex = selected and selected.factionIndex
    end

    self:SetDataProvider(CreateDataProvider(details), ScrollBoxConstants.RetainScrollPosition)

    if selectedFactionIndex then
        g_selectionBehavior:SelectElementDataByPredicate(function(elementData)
            return elementData.factionIndex == selectedFactionIndex
        end)
    end
end

local function CollectFactionData(fetchData)
    local categories = {}
    local details = {}
    local factionTbl = {}
    local pendingParagonRewardFactions = {}

    local cMax, cCur = 0, 0
    local idx, headerName = 0, ""
    local skipFirst = true
    local hasPendingParagonReward = false
    local savedHeaderName = ""

    local searchLower = isSearchResult and string.lower(isSearchResult) or nil

    if fetchData then
        ExpandAllFactionHeaders()
        wipe(factionDataCache)
        for factionIndex = 1, GetNumFactions() do
            local factionData = GW.GetFactionDataByIndex(factionIndex)
            if factionData then
                if factionData.name == GUILD then
                    factionData = C_Reputation.GetGuildFactionData()
                end
                if factionData then
                    factionData.factionIndex = factionIndex
                    tinsert(factionDataCache, factionData)
                end
            end
        end
    end

    for _, data in ipairs(factionDataCache) do
        if data then
            local includeInDetails = false
            if data.name then
                if isSearchResult then
                    if not (data.isHeader and not data.isChild) and string.find(string.lower(data.name), searchLower) then
                        includeInDetails = true
                    end
                else
                    if data.factionIndex >= firstReputationCat and data.factionIndex <= lastReputationCat and data.factionID and (not data.isHeader or data.isChild) then
                        includeInDetails = not data.isHeader or data.isHeaderWithRep
                    end
                end
            end

            if includeInDetails then
                if data.isHeader and data.isChild then
                    savedHeaderName = data.name
                elseif not data.isChild then
                    savedHeaderName = ""
                end
                data.savedHeaderName = savedHeaderName
                tinsert(details, data)
            end

            -- Category collection
            local friendInfo = C_GossipInfo.GetFriendshipReputation(data.factionID or 0)
            local _, _, _, hasRewardPending = C_Reputation.GetFactionParagonInfo(data.factionID or 0)

            if data.name then
                if data.isHeader and not data.isChild then
                    if not skipFirst then
                        tinsert(categories, {
                            idx = idx,
                            idxLast = data.factionIndex - 1,
                            name = headerName,
                            standingCur = cCur,
                            standingMax = cMax,
                            fctTbl = sortFactionsStatus(factionTbl),
                            hasPendingParagonReward = hasPendingParagonReward,
                            pendingParagonRewardFactions = pendingParagonRewardFactions
                        })
                    end
                    skipFirst = false
                    cMax, cCur = 0, 0
                    factionTbl = {}
                    pendingParagonRewardFactions = {}
                    hasPendingParagonReward = false
                    idx = data.factionIndex
                    headerName = data.name
                else
                    if friendInfo and friendInfo.friendshipFactionID and friendInfo.friendshipFactionID > 0 then
                        local ranks = C_GossipInfo.GetFriendshipReputationRanks(friendInfo.friendshipFactionID)
                        cMax = cMax + ranks.maxLevel
                        cCur = cCur + ranks.currentLevel
                        addToFactionTable(factionTbl, ranks.currentLevel, friendInfo.reaction, true, data.name, hasRewardPending, pendingParagonRewardFactions)
                        if hasRewardPending then hasPendingParagonReward = true end
                    elseif IsMajorFaction(data.factionID) then
                        local major = C_MajorFactions.GetMajorFactionData(data.factionID)
                        if major then
                            local standingText = RENOWN_LEVEL_LABEL:format(major.renownLevel)
                            cMax = cMax + #C_MajorFactions.GetRenownLevels(data.factionID)
                            cCur = cCur + major.renownLevel
                            addToFactionTable(factionTbl, major.renownLevel, standingText, false, data.name, hasRewardPending, pendingParagonRewardFactions)
                            if hasRewardPending then hasPendingParagonReward = true end
                        end
                    elseif not data.isHeader or data.isHeaderWithRep then
                        local standingText = _G["FACTION_STANDING_LABEL" .. data.reaction]
                        cMax = cMax + 8
                        cCur = cCur + data.reaction
                        addToFactionTable(factionTbl, data.reaction, standingText, false, data.name, hasRewardPending, pendingParagonRewardFactions)
                        if hasRewardPending then hasPendingParagonReward = true end
                    end
                end
            end
        end
    end

    -- Final category insert
    if #factionTbl > 0 then
        tinsert(categories, {
            idx = idx,
            idxLast = #factionDataCache,
            name = headerName,
            standingCur = cCur,
            standingMax = cMax,
            fctTbl = sortFactionsStatus(factionTbl),
            hasPendingParagonReward = hasPendingParagonReward,
            pendingParagonRewardFactions = pendingParagonRewardFactions
        })
    end

    return categories, details
end

local function SetSelectedHeaderIndexRange(firstIndex, lastIndex)
    firstReputationCat = firstIndex
    lastReputationCat = lastIndex
end

local function detailsAtwar_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:SetText(REPUTATION_AT_WAR_DESCRIPTION, nil, nil, nil, nil, true)
    GameTooltip:Show()
end

local function detailsInactive_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:SetText(REPUTATION_MOVE_TO_INACTIVE, nil, nil, nil, nil, true)
    GameTooltip:Show()
end

local function detailsShowAsBar_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:SetText(REPUTATION_SHOW_AS_XP, nil, nil, nil, nil, true)
    GameTooltip:AddLine(L["Right-click a faction to toggle this directly."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

local function LayoutDetailControls(self)
    local previous
    for _, row in ipairs({ self.atwar, self.showAsBar, self.inactive }) do
        if row:IsShown() then
            row:ClearAllPoints()
            if previous then
                row:SetPoint("LEFT", previous, "RIGHT", 20, 0)
            else
                row:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 10, 8)
            end
            previous = row
        end
    end
end

local function detailsControls_OnShow(self)
    -- no description: skip the empty dark block (the row is shorter then, see GetExpandedHeight)
    local showDescription = HasDescription(self:GetParent().data)
    self:GetParent().details:SetShown(showDescription)
    self:GetParent().detailsbg:SetShown(showDescription)

    self.atwar:SetShown(self.atwar.isShowAble)
    self.viewRenown:SetShown(self.viewRenown.isShowAble)
    self.inactive:SetShown(self.inactive.isShowAble)

    LayoutDetailControls(self)
end

local function detailsControls_OnHide(self)
    self:GetParent().details:Hide()
    self:GetParent().detailsbg:Hide()
end

local function ToggleDetailsButton(self, showDetails)
    local height = showDetails and GetExpandedHeight(self.data) or DETAIL_H
    local cut = (1 - height / DETAIL_LG_H) / 2 -- the art fits the expanded row
    self:SetHeight(height)
    self.repbg:SetTexCoord(0, 1, cut, 1 - cut)
    self.controles:SetShown(showDetails)
end

local function ToggleDetails(self)
    if not self then return end
    g_selectionBehavior:ToggleSelect(self)
    ToggleDetailsButton(self, g_selectionBehavior:IsSelected(self))
end

local function ToggleWatchedFaction(data)
    if data.isWatched then
        SetWatchedFactionByIndex(0)
    else
        SetWatchedFactionByIndex(data.factionIndex)
    end
    isSearchResult = nil
    local _, details = CollectFactionData(true)
    UpdateDetailsData(GwRepDetailFrame.Details, details)
end

local function details_OnClick(self, mouseButton)
    if mouseButton == "RightButton" then
        if IsControlKeyDown() then
            UpdateSessionBaseline(true, true)
            isSearchResult = nil
            local _, details = CollectFactionData(true)
            UpdateDetailsData(GwRepDetailFrame.Details, details)
            return
        end
        ToggleWatchedFaction(self.data)
    else
        ToggleDetails(self)
    end
end

-- returns whether a paragon reward waits
local function UpdateProgress(frame, data)
    local BarColors = GW.Colors.FactionBarColors
    local friendInfo = C_GossipInfo.GetFriendshipReputation(data.factionID or 0)
    local major = data.factionID and IsMajorFaction(data.factionID) and C_MajorFactions.GetMajorFactionData(data.factionID)
    local rank, color, value, maximum, nextRank, reaction, hasRewardPending

    if friendInfo.friendshipFactionID > 0 then
        rank, color = friendInfo.reaction, BarColors[5]
        if friendInfo.nextThreshold then
            value, maximum = friendInfo.standing - friendInfo.reactionThreshold, friendInfo.nextThreshold - friendInfo.reactionThreshold
        end
    elseif major then
        rank, color = RENOWN_LEVEL_LABEL:format(major.renownLevel), BarColors[11]
        if not C_MajorFactions.HasMaximumRenown(data.factionID) then
            value, maximum = major.renownReputationEarned or 0, major.renownLevelThreshold
            nextRank = RENOWN_LEVEL_LABEL:format(major.renownLevel + 1)
        end
    else
        reaction = Clamp(data.reaction, 1, 8)
        rank, color = GetText("FACTION_STANDING_LABEL" .. reaction, GW.mysex), BarColors[reaction]
        value = data.currentStanding - data.currentReactionThreshold
        if reaction < 8 then
            nextRank = GetText("FACTION_STANDING_LABEL" .. reaction + 1, GW.mysex)
        end
        if nextRank or value > 0 then
            maximum = math.max(1, data.nextReactionThreshold - data.currentReactionThreshold)
        end
    end

    if data.factionID and C_Reputation.IsFactionParagonForCurrentPlayer(data.factionID) then
        local current, threshold, _, isPending = C_Reputation.GetFactionParagonInfo(data.factionID)
        value, maximum, nextRank, color, hasRewardPending = current % threshold, threshold, L["Paragon"], BarColors[9], isPending
        rank = rank .. "  " .. L["Paragon"] .. (current > threshold and (" (" .. RoundDec(current / threshold, 0) .. "x)") or "")
    end

    frame.currentRank:SetText(rank)
    frame.StatusBar:SetStatusBarColor(color:GetRGB())
    frame.StatusBar:SetValue(maximum and value / maximum or 1)
    frame.currentValue:SetText(maximum and GW.GetLocalizedNumber(value) .. " / " .. GW.GetLocalizedNumber(maximum) or "")

    local remaining = maximum and (nextRank or not reaction) and GW.GetLocalizedNumber(maximum - value)
    frame.remaining:SetText(not remaining and "" or nextRank and L["%s until %s"]:format(remaining, nextRank) or L["%s until next rank"]:format(remaining))

    frame.background2:SetVertexColor((data.atWarWith and GW.Colors.SkinColors.Negative or color):GetRGB())
    frame.repbg:SetGradient("HORIZONTAL", GW.Colors.Transparent, data.atWarWith and GW.Colors.SkinColors.RowArtAtWar or GW.Colors.SkinColors.RowArt)

    return hasRewardPending
end

local function setReputationDetails(frame, data)
    frame.factionIndex = data.factionIndex
    frame.factionID = data.factionID

    ToggleDetailsButton(frame, g_selectionBehavior:IsSelected(frame))

    if data.isAccountWide then
        frame.accountWide:Show()
    else
        frame.accountWide:Hide()
    end

    if data.savedHeaderName ~= nil and data.savedHeaderName ~= "" and data.savedHeaderName ~= data.name then
        frame.name:SetText(data.name .. "  |cFFa0a0a0" .. data.savedHeaderName .. "|r")
    else
        frame.name:SetText(data.name)
    end
    frame.details:SetText(data.description)

    frame.controles.atwar.checkbutton:SetChecked(data.atWarWith)
    frame.atWarIndicator:ClearAllPoints()
    if data.isAccountWide then
        frame.atWarIndicator:SetPoint("RIGHT", frame.accountWide, "LEFT", -4, 0)
    else
        frame.atWarIndicator:SetPoint("RIGHT", frame.currentRank, "LEFT", -4, 0)
    end
    frame.atWarIndicator:SetShown(data.atWarWith)

    local sessionGain = GetSessionGain(data)
    if sessionGain ~= 0 then
        frame.sessionGain.text:SetText(L["%s this session"]:format((sessionGain > 0 and "+" or "-") .. GW.GetLocalizedNumber(math.abs(sessionGain))))
        if sessionGain > 0 then
            frame.sessionGain.text:SetTextColor(0.5, 1, 0.5)
        else
            frame.sessionGain.text:SetTextColor(1, 0.5, 0.5)
        end
        frame.sessionGain:SetWidth(math.max(10, frame.sessionGain.text:GetStringWidth()))
        frame.sessionGain:Show()
    else
        frame.sessionGain:Hide()
    end

    frame.controles.viewRenown.isShowAble = data.factionID and IsMajorFaction(data.factionID)
    frame.controles.atwar.isShowAble = data.canToggleAtWar
    frame.controles.showAsBar.checkbutton:SetChecked(data.isWatched)
    frame.controles.inactive.isShowAble = data.canSetInactive
    frame.controles.inactive.checkbutton:SetChecked(not GW.IsFactionActive(data.factionIndex))

    if frame.controles:IsShown() then
        detailsControls_OnShow(frame.controles)
    end

    local art = RT[data.factionID or 0]
    frame.repbg:SetShown(art ~= nil)
    if art then
        frame.repbg:SetTexture("Interface/AddOns/GW2_UI/textures/rep/" .. art)
    else
        GW.Debug("no faction", data.name, data.factionID)
    end

    SetDetailsParagon(frame, UpdateProgress(frame, data))
end

local function status_SetValue(self)
    local v = self:GetValue()
    local _, max = self:GetMinMaxValues()
    local width = math.max(1, math.min(10, 10 * ((v / max) / 0.1)))

    if v == max then
        self.spark:Hide()
    else
        self.spark:SetPoint("RIGHT", self, "LEFT", self:GetWidth() * (v / max), 0)
        self.spark:SetWidth(width)
        self.spark:Show()
    end
end

local function detailsInactive_OnClick(self)
    local parent = self:GetParent():GetParent()
    isSearchResult = nil
    local shouldBeActive = not GW.IsFactionActive(parent.data.factionIndex)
    GW.SetFactionActive(parent.data.factionIndex, shouldBeActive)
    local categories, details = CollectFactionData(true)
    UpdateCategories(GwPaperReputation.Categories, categories)
    local firstCategory = GwPaperReputation.Categories:FindElementData(1)
    if firstCategory then
        SetSelectedHeaderIndexRange(firstCategory.idx, firstCategory.idxLast)
        categories, details = CollectFactionData()
    end
    UpdateDetailsData(GwRepDetailFrame.Details, details)
end

local function detailsAtwar_OnClick(self)
    local parent = self:GetParent():GetParent()
    ToggleFactionAtWar(parent.data.factionIndex)
    if parent.data.canToggleAtWar then
        PlaySound(parent.data.atWarWith and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        isSearchResult = nil
        local _, details = CollectFactionData(true)
        UpdateDetailsData(GwRepDetailFrame.Details, details)
    end
end

local function detailsViewRenown_OnClick(self)
    if not EncounterJournal and EncounterJournal_LoadUI then
		EncounterJournal_LoadUI()
	end

	if EncounterJournal and not EncounterJournal:IsShown() then
		ShowUIPanel(EncounterJournal)
	end

    local parent = self:GetParent():GetParent()
	EJ_ContentTab_Select(EncounterJournal.JourneysTab:GetID())
	EncounterJournalJourneysFrame:ResetView(nil, parent.data.factionID)
end

local function detailsShowAsBar_OnClick(self)
    local parent = self:GetParent():GetParent()
    ToggleWatchedFaction(parent.data)
end

local function InitDetailsButton(button, elementData)
    if not button.gwSkinned then

        SetFontWithShadow(button.controles.atwar.string, UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        SetFontWithShadow(button.controles.inactive.string, UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        SetFontWithShadow(button.controles.showAsBar.string, UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        SetFontWithShadow(button.currentRank, UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
        SetFontWithShadow(button.currentValue, UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        SetFontWithShadow(button.remaining, UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        SetFontWithShadow(button.sessionGain.text, UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        button.sessionGain:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.text:GetText(), 1, 1, 1)
            GameTooltip:AddLine(L["Reset Session Data: Hold Ctrl + Right Click"], 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        button.sessionGain:SetScript("OnLeave", GameTooltip_Hide)
        button.sessionGain:SetScript("OnMouseUp", function(_, mouseButton) details_OnClick(button, mouseButton) end)
        SetFontWithShadow(button.name, DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
        SetFontWithShadow(button.details, UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)

        button.name:SetTextColor(1, 1, 1, 1)
        button.details:SetTextColor(0.8, 0.8, 0.8, 1)

        button.StatusBar:SetMinMaxValues(0, 1)
        hooksecurefunc(button.StatusBar, "SetValue", status_SetValue)

        button.controles:SetScript("OnShow", detailsControls_OnShow)
        button.controles:SetScript("OnHide", detailsControls_OnHide)
        button.controles.atwar:SetScript("OnEnter", detailsAtwar_OnEnter)
        button.controles.atwar:SetScript("OnLeave", GameTooltip_Hide)
        button.controles.atwar:SetScript("OnClick", detailsAtwar_OnClick)
        button.controles.atwar.checkbutton:SetScript("OnClick", function() detailsAtwar_OnClick(button.controles.atwar) end)
        button.controles.atwar.checkbutton:SetScript("OnEnter", function() detailsAtwar_OnEnter(button.controles.atwar) end)
        button.controles.atwar.checkbutton:SetScript("OnLeave", GameTooltip_Hide)
        button.controles.viewRenown:SetScript("OnClick", detailsViewRenown_OnClick)
        button.controles.inactive:SetScript("OnEnter", detailsInactive_OnEnter)
        button.controles.inactive:SetScript("OnLeave", GameTooltip_Hide)
        button.controles.inactive.checkbutton:SetScript("OnEnter", detailsInactive_OnEnter)
        button.controles.inactive.checkbutton:SetScript("OnLeave", GameTooltip_Hide)
        button.controles.inactive:SetScript("OnClick", detailsInactive_OnClick)
        button.controles.inactive.checkbutton:SetScript("OnClick", function() detailsInactive_OnClick(button.controles.inactive) end)
        button.controles.showAsBar:SetScript("OnEnter", detailsShowAsBar_OnEnter)
        button.controles.showAsBar:SetScript("OnLeave", GameTooltip_Hide)
        button.controles.showAsBar:SetScript("OnClick", detailsShowAsBar_OnClick)
        button.controles.showAsBar.checkbutton:SetScript("OnClick", function() detailsShowAsBar_OnClick(button.controles.showAsBar) end)
        button.controles.showAsBar.checkbutton:SetScript("OnEnter", detailsShowAsBar_OnEnter)
        button.controles.showAsBar.checkbutton:SetScript("OnLeave", GameTooltip_Hide)
        if GW.isModern then
            button.accountWide.Icon:SetAtlas("warbands-icon", true)
        end
        button.accountWide:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(REPUTATION_TOOLTIP_ACCOUNT_WIDE_LABEL, 1, 1, 1)
            GameTooltip:Show()
        end)
        button.accountWide:SetScript("OnLeave", GameTooltip_Hide)
        button.atWarIndicator:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(AT_WAR, 1, 1, 1)
            GameTooltip:AddLine(REPUTATION_AT_WAR_DESCRIPTION, 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        button.atWarIndicator:SetScript("OnLeave", GameTooltip_Hide)
        button.atWarIndicator:SetScript("OnMouseUp", function(_, mouseButton) details_OnClick(button, mouseButton) end)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnClick", details_OnClick)
        button:SetScript("OnEnter", function(self)
            self.repbg:SetBlendMode("ADD")
            self.background:SetBlendMode("ADD")
            self.background2:SetBlendMode("ADD")
        end)
        button:SetScript("OnLeave", function(self)
            self.repbg:SetBlendMode("BLEND")
            self.background:SetBlendMode("BLEND")
            self.background2:SetBlendMode("BLEND")
        end)

        button.controles.atwar.string:SetText(AT_WAR)
        button.controles.atwar:SetWidth(22 + button.controles.atwar.string:GetStringWidth())
        button.controles.inactive.string:SetText(FACTION_INACTIVE)
        button.controles.inactive:SetWidth(22 + button.controles.inactive.string:GetStringWidth())
        button.controles.showAsBar.string:SetText(SHOW_FACTION_ON_MAINSCREEN)
        button.controles.showAsBar:SetWidth(22 + button.controles.showAsBar.string:GetStringWidth())

        button.background:SetColorTexture(GW.Colors.SkinColors.Chip:GetRGBA())

        button.details:SetPoint("TOPLEFT", button.StatusBar, "BOTTOMLEFT", 0, -25)
        button.statusbarbg:SetPoint("TOPLEFT", button.StatusBar, "TOPLEFT", -2, 2)
        button.statusbarbg:SetPoint("BOTTOMRIGHT", button.StatusBar, "BOTTOMRIGHT", 2, -2)
        button.currentValue:SetPoint("TOPLEFT", button.StatusBar, "BOTTOMLEFT", 0, -5)
        button.remaining:SetPoint("TOPRIGHT", button.StatusBar, "BOTTOMRIGHT", 0, -5)
        button.sessionGain:SetPoint("TOP", button.StatusBar, "BOTTOM", 0, -5)

        button.details:Hide()
        button.detailsbg:Hide()

        button.gwSkinned = true
    end
    button.data = elementData
    setReputationDetails(button, elementData)
end

local function InitCategorieButton(button, elementData)
    if not button.gwSkinned then
        SetFontWithShadow(button.name, DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
        SetFontWithShadow(button.percentage, UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        button.name:SetTextColor(1, 1, 1, 1)
        button.percentage:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())

        button:SetScript("OnClick", function(self)
            isSearchResult = nil
            SetSelectedHeaderIndexRange(self.factionIndexFirst, self.factionIndexLast)
            local categories, details = CollectFactionData()
            UpdateCategories(GwPaperReputation.Categories, categories)
            UpdateDetailsData(GwRepDetailFrame.Details, details)
        end)
        button:SetScript("OnEnter", function(self)
            local addedFriendTitle = false
            self.backgroundHover:SetBlendMode("ADD")
            self.zebra:SetBlendMode("ADD")

            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(ACHIEVEMENT_SUMMARY_CATEGORY, 1, 1, 1)

            for _, v in pairs(self.standings) do
                if v.isFriend and not addedFriendTitle then
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(FRIENDS, 1, 1, 1)
                    addedFriendTitle = true
                end
                GameTooltip:AddDoubleLine(v.standingText, v.counter)
            end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function(self)
            self.backgroundHover:SetBlendMode("BLEND")
            self.zebra:SetBlendMode("BLEND")
            GameTooltip:Hide()
        end)
        button.paragonIndicator:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["Paragon"], 1, 1, 1)
            for _, v in pairs(button.pendingParagonRewardFactions) do
                GameTooltip:AddLine(v.name)
            end
            GameTooltip:Show()
        end)
        button.paragonIndicator:SetScript("OnLeave", GameTooltip_Hide)

        AddParagonIndicatorAnimation(button.paragonIndicator)

        function button:StopParagonIdicatorAnimation()
            self.paragonIndicator:Hide()
            self.paragonIndicator.animationGroup:Stop()
        end

        function button:StartParagonIdicatorAnimation()
            self.paragonIndicator:Show()
            self.paragonIndicator.animationGroup:Play()
        end

        GwPaperReputation:HookScript("OnHide", function()
           button:StopParagonIdicatorAnimation()
        end)

        button.gwSkinned = true
    end

    button.factionIndexFirst = elementData.idx
    button.factionIndexLast = elementData.idxLast
    button.standings = elementData.fctTbl
    button.pendingParagonRewardFactions = elementData.pendingParagonRewardFactions

    button.name:SetText(elementData.name)
    local hasProgress = elementData.name ~= COVENANT_SANCTUM_TIER_INACTIVE and elementData.standingMax > 0
    local progress = hasProgress and elementData.standingCur / elementData.standingMax or 0
    button.percentage:SetPoint("TOPRIGHT", elementData.hasPendingParagonReward and -40 or -15, -10)
    button.percentage:SetText(hasProgress and math.floor(progress * 100) .. "%" or "")
    button.StatusBar:SetValue(progress)
    button.StatusBar:SetStatusBarColor(GW.Colors.FactionBarColors[progress >= 1 and 12 or 5]:GetRGB())
    button.StatusBar:SetShown(hasProgress)
    button.statusbarbg:SetShown(hasProgress)
    -- paragonIndicator
    button:StopParagonIdicatorAnimation()
    if GwPaperReputation:IsShown() then
        if elementData.hasPendingParagonReward then
            button:StartParagonIdicatorAnimation()
        end
    end

    local zebra = button:GetElementDataIndex() % 2
    if button.factionIndexFirst == firstReputationCat then
        button.zebra:SetVertexColor(1, 1, 0.5, 0.15)
    else
        button.zebra:SetVertexColor(zebra, zebra, zebra, 0.05)
    end
end

-- opens the category of a faction, selects it with its details and scrolls it into view
local function ShowFaction(factionID)
    if not factionID or not g_selectionBehavior then return end
    if GwPaperReputation.input:GetText() ~= "" then
        GwPaperReputation.input:SetText("")
    end
    isSearchResult = nil

    local categories = CollectFactionData(true)
    local factionIndex
    for _, data in ipairs(factionDataCache) do
        if data.factionID == factionID then
            factionIndex = data.factionIndex
            break
        end
    end
    if not factionIndex then return end
    for _, category in ipairs(categories) do
        if factionIndex >= category.idx and factionIndex <= category.idxLast then
            SetSelectedHeaderIndexRange(category.idx, category.idxLast)
            break
        end
    end

    local _, details = CollectFactionData()
    UpdateCategories(GwPaperReputation.Categories, categories)
    UpdateDetailsData(GwRepDetailFrame.Details, details)

    local function IsFaction(elementData)
        return elementData.factionID == factionID
    end
    g_selectionBehavior:SelectElementDataByPredicate(IsFaction)
    GwRepDetailFrame.Details:ScrollToElementDataByPredicate(IsFaction, ScrollBoxConstants.AlignCenter)
end

-- the reputation tab with the given faction picked; without the gw2 character window blizzards frame opens
function GW.ShowReputationFaction(factionID)
    if InCombatLockdown() then return end
    if not GwPaperReputation then
        ToggleCharacter("ReputationFrame")
    elseif not GwPaperReputation:IsVisible() then
        GwCharacterWindow:SetAttribute("windowpanelopen", "reputation")
    end
    if GwPaperReputation then
        RunNextFrame(function()
            if GwPaperReputation:IsVisible() then
                ShowFaction(factionID)
            end
        end)
    end
end

function GW.LoadReputation(tabContainer)
    local fmGPR = CreateFrame("Frame", "GwPaperReputation", tabContainer, "GwPaperReputationTemplate")
    local fmDetail = CreateFrame("Frame", "GwRepDetailFrame", tabContainer, "GwRepDetailFrameTemplate")
    local view = CreateScrollBoxListLinearView()

    view:SetElementInitializer("GwPaperDollReputationCatTemplate", function(button, elementData)
        InitCategorieButton(button, elementData)
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(fmGPR.Categories, fmGPR.ScrollBar, view)
    GW.HandleTrimScrollBar(fmGPR.ScrollBar)
    GW.HandleScrollControls(fmGPR)
    fmGPR.ScrollBar:SetHideIfUnscrollable(true)

    local fnGPR_OnEvent = function(_, event)
        if not GW.inWorld or not fmGPR:IsShown() then
            return
        end
        if not updateQueued then
            updateQueued = true
            C_Timer.After(0.2, function()
                isSearchResult = nil
                local _, details = CollectFactionData(true)
                UpdateDetailsData(fmDetail.Details, details)
                GW.Debug("Reputation", event)
                updateQueued = false
            end)
        end
    end
    fmGPR.Categories:SetScript("OnEvent", fnGPR_OnEvent)
    GW.SkinEditBox(fmGPR.input, {search = true})
    fmGPR.input:SetScript("OnEnterPressed", fmGPR.input.ClearFocus)
    fmGPR.input:HookScript("OnTextChanged", function(self)
        local text = self:GetText()
        isSearchResult = text ~= "" and text or nil
        local _, details = CollectFactionData()
        UpdateDetailsData(fmDetail.Details, details)
    end)

    local detailsView = CreateScrollBoxListLinearView()
    detailsView:SetElementInitializer("GwReputationDetailsTemplate", function(button, elementData)
        InitDetailsButton(button, elementData)
    end)
    detailsView:SetElementResetter(function(button)
        SetDetailsParagon(button, false)
    end)
    detailsView:SetPadding(5, 5, 12, 12, 10)
    detailsView:SetElementExtentCalculator(function(dataIndex, elementData)
        if SelectionBehaviorMixin.IsElementDataIntrusiveSelected(elementData) then
            return GetExpandedHeight(elementData)
        else
            return DETAIL_H
        end
    end)

    ScrollUtil.InitScrollBoxListWithScrollBar(fmDetail.Details, fmDetail.ScrollBar, detailsView)

    g_selectionBehavior = ScrollUtil.AddSelectionBehavior(fmDetail.Details, SelectionBehaviorFlags.Deselectable, SelectionBehaviorFlags.Intrusive);
    g_selectionBehavior:RegisterCallback(SelectionBehaviorMixin.Event.OnSelectionChanged, function(o, elementData, selected)
        local button = fmDetail.Details:FindFrame(elementData)
        if not button then return end
        ToggleDetailsButton(button, selected)
    end, fmDetail)

    ScrollUtil.AddResizableChildrenBehavior(fmDetail.Details)

    GW.HandleTrimScrollBar(fmDetail.ScrollBar)
    GW.HandleScrollControls(fmDetail)
    fmDetail.ScrollBar:SetHideIfUnscrollable(true)

    ReputationFrame:UnregisterAllEvents()

    local firstShow = true
    fmGPR:HookScript("OnShow", function(self)
        FrameUtil.RegisterFrameForEvents(self.Categories, ReputationFrameEvents)
        isSearchResult = nil
        local cat, detailsOnShow = CollectFactionData(true)
        UpdateCategories(fmGPR.Categories, cat)
        if firstShow then
            firstShow = false
            local firstCategory = fmGPR.Categories:FindElementData(1)
            if firstCategory then
                SetSelectedHeaderIndexRange(firstCategory.idx, firstCategory.idxLast)
                _, detailsOnShow = CollectFactionData()
            end
        end
        UpdateDetailsData(fmDetail.Details, detailsOnShow)
    end)

    fmGPR:HookScript("OnHide", function(self)
        FrameUtil.UnregisterFrameForEvents(self.Categories, ReputationFrameEvents)
    end)
end
