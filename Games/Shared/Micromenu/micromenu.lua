---@class GW2
local GW = select(2, ...)
local L = GW.L
local updateIcon
local microMenuNotificationAnimatedIcons = {}

local PERFORMANCE_BAR_UPDATE_INTERVAL = 1
local MEMORY_UPDATE_INTERVAL = 10
local memoryUpdated = 0
local MAIL_ICON_ANIMATION_CONFIG = {
    texture = "Interface/AddOns/GW2_UI/textures/icons/microicons/MailMicroButton-up.png",
    size = 30,
    point = {"CENTER", "CENTER", 0, 0},
    blendMode = "ADD",
    vertexColor = {1, 0.84, 0.5, 1},
    fadeInDuration = 0.28,
    fadeOutDuration = 0.20,
    fromAlpha = 0,
    toAlpha = 0.62,
    scaleFrom = 0.94,
    scaleTo = 1.08,
}
local WORKORDER_ICON_ANIMATION_CONFIG = {
    size = 30,
    point = {"CENTER", "CENTER", 0, 0},
    blendMode = "ADD",
    vertexColor = {1, 0.84, 0.5, 1},
    fadeInDuration = 0.28,
    fadeOutDuration = 0.20,
    fromAlpha = 0,
    toAlpha = 0.55,
    scaleFrom = 0.94,
    scaleTo = 1.08,
}

local function IsMicroMenuNotificationAnimationEnabled()
    return GW.settings.micromenu.notificationIconAnimation
end

local function PlayMicroMenuNotificationFlash(frame)
    if not frame then
        return
    end

    if IsMicroMenuNotificationAnimationEnabled() then
        GW.FrameFlash(frame, 1, 0.3, 1, true)
    else
        GW.StopFlash(frame)
    end
end

local function RegisterMicroMenuNotificationIcon(frame, refreshFn)
    if not frame then
        return
    end

    for i = 1, #microMenuNotificationAnimatedIcons do
        if microMenuNotificationAnimatedIcons[i].frame == frame then
            if refreshFn then
                microMenuNotificationAnimatedIcons[i].refresh = refreshFn
            end
            return
        end
    end

    tinsert(microMenuNotificationAnimatedIcons, {frame = frame, refresh = refreshFn})
end

local function ForEachMicroMenuNotificationIcon(callback)
    for i = #microMenuNotificationAnimatedIcons, 1, -1 do
        local entry = microMenuNotificationAnimatedIcons[i]
        if not entry or not entry.frame then
            tremove(microMenuNotificationAnimatedIcons, i)
        else
            callback(entry.frame, entry.refresh)
        end
    end
end

local MICRO_BUTTONS_LOCAL = {
    "CharacterMicroButton",
    "PlayerSpellsMicroButton",
    "SpellbookMicroButton", -- none Retail
    "AchievementMicroButton",
    "TalentMicroButton",
    "QuestLogMicroButton",
    "LegacyMicroButton", -- forever
    "HousingMicroButton",
    "GuildMicroButton",
    "SocialsMicroButton", -- none Retail
    "LFDMicroButton",
    "EJMicroButton",
    "CollectionsMicroButton",
    "MainMenuMicroButton",
    "HelpMicroButton",
    "StoreMicroButton",
    "ProfessionMicroButton",
    "WorldMapMicroButton", --none Retail
    "PVPMicroButton", --none Retail
    "LFGMicroButton" --none Retail
    }

---------- addon version check ----------
local function ParseVersion(text)
    local major, minor, patch = string.match(text or "", "(%d+)%.(%d+)%.(%d+)")
    if not major then return nil end
    return tonumber(major), tonumber(minor), tonumber(patch)
end

local function CompareVersions(a, b)
    local a1, a2, a3 = ParseVersion(a)
    local b1, b2, b3 = ParseVersion(b)
    if not a1 or not b1 then return nil end
    if a1 ~= b1 then return a1 - b1, 1 end
    if a2 ~= b2 then return a2 - b2, 2 end
    if a3 ~= b3 then return a3 - b3, 3 end
    return 0, nil
end

local function GetUpdateText(part)
    if part == 1 then
        return L["New update available for download."]
    elseif part == 2 then
        return L["New update available containing new features."]
    end
    return L["A |cFFFF0000major|r update is available.\nIt's strongly recommended that you update."]
end

-- number of features, changes and fixes of the installed version, taken from the top changelog entry
local function GetInstalledChangelogCounts()
    local features, changes, bugs = 0, 0, 0
    local entry = GW.changelog and GW.changelog[1]
    for _, change in ipairs(entry and entry.changes or {}) do
        if change[1] == GW.Enum.ChangelogType.feature then
            features = features + 1
        elseif change[1] == GW.Enum.ChangelogType.change then
            changes = changes + 1
        else
            bugs = bugs + 1
        end
    end
    return features, changes, bugs
end

local function GetAddonUpdateSummary()
    local seen = GW.private and GW.private.NewestSeenAddonVersion
    if not seen or not seen.features then return nil end
    if (seen.features + seen.changes + seen.bugs) == 0 then return nil end
    return format("%d %s | %d %s | %d %s", seen.features, L["New Features"], seen.changes, L["Changes"], seen.bugs, L["Fixes"])
end
GW.GetAddonUpdateSummary = GetAddonUpdateSummary

local function GetAvailableAddonUpdate()
    local seen = GW.private.NewestSeenAddonVersion
    if not seen or not seen.version or seen.version == "" then return nil end

    local diff, part = CompareVersions(seen.version, GW.GetVersionString())
    if not diff or diff <= 0 then
        seen.version, seen.sender = "", ""
        return nil
    end
    return seen.version, seen.sender, part
end
GW.GetAvailableAddonUpdate = GetAvailableAddonUpdate

local function RefreshUpdateIcon(announce)
    local version, _, part = GetAvailableAddonUpdate()
    -- the icon itself always shows, only flash and chat notice can be switched off
    announce = announce and GW.settings.micromenu.updateNotification
    if updateIcon then
        if version then
            updateIcon.tooltipText = GetUpdateText(part)
            updateIcon:Show()
            if announce then
                PlayMicroMenuNotificationFlash(updateIcon)
            end
        else
            updateIcon:Hide()
        end
    end
    if announce and version then
        GW.Notice(GetUpdateText(part))
    end
    if GW.RefreshSettingsUpdateHint then
        GW.RefreshSettingsUpdateHint()
    end
end

do
    local SendMessageWaiting
    local function SendMessage()
        -- "version;features;changes;fixes", the counts describe the sender's changelog entry
        local payload = format("%s;%d;%d;%d", GW.GetVersionString(), GetInstalledChangelogCounts())
        if IsInRaid() then
            C_ChatInfo.SendAddonMessage("GW2UI_VERSIONCHK", payload, (not IsInRaid(LE_PARTY_CATEGORY_HOME) and IsInRaid(LE_PARTY_CATEGORY_INSTANCE)) and "INSTANCE_CHAT" or "RAID")
        elseif IsInGroup() then
            C_ChatInfo.SendAddonMessage("GW2UI_VERSIONCHK", payload, (not IsInGroup(LE_PARTY_CATEGORY_HOME) and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) and "INSTANCE_CHAT" or "PARTY")
        elseif IsInGuild() then
            C_ChatInfo.SendAddonMessage("GW2UI_VERSIONCHK", payload, "GUILD")
        end

        SendMessageWaiting = nil
    end

    local SendRecieveGroupSize = 0
    local myRealm = gsub(GW.myrealm, "[%s%-]", "")
    local myName = GW.myname .. "-" .. myRealm
    local announced = false
    local function SendRecieve(_, event, prefix, message, _, sender)
        if event == "CHAT_MSG_ADDON" then
            if sender == myName then return end
            if prefix == "GW2UI_VERSIONCHK" then
                local diff = CompareVersions(message, GW.GetVersionString())
                if not diff or diff <= 0 then return end

                -- remember the newest version anyone reported
                local seen = GW.private.NewestSeenAddonVersion
                local seenDiff = CompareVersions(message, seen.version)
                if seenDiff == nil or seenDiff > 0 then
                    seen.version = format("%d.%d.%d", ParseVersion(message))
                    seen.sender = sender
                    -- counts are optional, older senders only send the version
                    local features, changes, bugs = string.match(message, ";(%d+);(%d+);(%d+)")
                    seen.features = tonumber(features) or 0
                    seen.changes = tonumber(changes) or 0
                    seen.bugs = tonumber(bugs) or 0
                end

                -- chat notice and flash only once per session
                RefreshUpdateIcon(not announced)
                announced = true
            end
        elseif event == "GROUP_ROSTER_UPDATE" or event == "RAID_ROSTER_UPDATE" then
            local num = GetNumGroupMembers()
            if num ~= SendRecieveGroupSize then
                if num > 1 and num > SendRecieveGroupSize then
                    if not SendMessageWaiting then
                        SendMessageWaiting = true
                        C_Timer.After(10, SendMessage)
                    end
                end
                SendRecieveGroupSize = num
            end
        elseif event == "PLAYER_ENTERING_WORLD" then
            if not SendMessageWaiting then
                SendMessageWaiting = true
                C_Timer.After(10, SendMessage)
            end
            -- a version seen in an earlier session keeps the icon until the addon is updated
            RefreshUpdateIcon(false)
        end
    end


    C_ChatInfo.RegisterAddonMessagePrefix("GW2UI_VERSIONCHK")

    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:RegisterEvent("RAID_ROSTER_UPDATE")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:SetScript("OnEvent", SendRecieve)
end

local function updateGuildButton(self, event)
    if event == "GUILD_ROSTER_UPDATE" then
        local gmb = GW.Classic and SocialsMicroButton or GuildMicroButton
        if (GW.TBC or GW.Wrath or GW.Mists) and SocialsMicroButton:IsShown() then
            gmb = SocialsMicroButton
        end
        if gmb == nil then
            return
        end

        local _, numOnlineMembers = GetNumGuildMembers()
        if not GW.settings.micromenu.counters.guild then
            numOnlineMembers = 0
        end

        if numOnlineMembers ~= nil and numOnlineMembers > 0 then
            gmb.GwNotifyDark:Show()

            if numOnlineMembers > 9 then
                gmb.GwNotifyText:SetText(numOnlineMembers)
            else
                gmb.GwNotifyText:SetText(numOnlineMembers .. " ")
            end
            gmb.GwNotifyText:Show()
        else
            gmb.GwNotifyDark:Hide()
            gmb.GwNotifyText:Hide()
        end

        if (StoreFrame and not StoreFrame_IsShown()) and GW.DoesAncestryIncludeAny(self, GetMouseFoci()) then
            GW.Guild_OnEnter(self)
        end
    elseif event == "MODIFIER_STATE_CHANGED" then
        if not IsAltKeyDown() and (StoreFrame and not StoreFrame_IsShown()) and GW.DoesAncestryIncludeAny(self, GetMouseFoci())  then
            GW.Guild_OnEnter(self)
        end
    elseif event == "GUILD_MOTD" then
        if (StoreFrame and not StoreFrame_IsShown()) and GW.DoesAncestryIncludeAny(self, GetMouseFoci())  then
            GW.Guild_OnEnter(self)
        end
    end
end

local function requestGuildRosterUpdate(self, force)
    if not IsInGuild() then
        return
    end

    local now = GetTime()
    if not force and self.lastGuildRosterRequest and (now - self.lastGuildRosterRequest) < 30 then
        return
    end

    self.lastGuildRosterRequest = now
    C_GuildInfo.GuildRoster()
end


local function UpdateQuestCount()
    local qlmb = QuestLogMicroButton
    if qlmb == nil then
        return
    end

    local numQuests
    if GW.isModern then
        -- GetNumQuestLogEntries counts hidden quests (world quests, callings, ...) as well; count the
        -- way Blizzards quest log filters its entries so the badge matches the visible quest log
        local numEntries = C_QuestLog.GetNumQuestLogEntries()
        numQuests = 0
        for questLogIndex = 1, numEntries do
            local info = C_QuestLog.GetInfo(questLogIndex)
            if info and not info.isHeader and not info.isTask and not info.isHidden and (not info.isBounty or C_QuestLog.IsComplete(info.questID)) then
                numQuests = numQuests + 1
            end
        end
    else
        numQuests = select(2, GetNumQuestLogEntries())
    end

    if numQuests ~= nil and numQuests > 0 and GW.settings.micromenu.counters.questlog then
        qlmb.GwNotifyDark:Show()
        local color = numQuests >= C_QuestLog.GetMaxNumQuestsCanAccept() and GW.Colors.SkinColors.Negative or GW.Colors.FallbackWhite
        qlmb.GwNotifyText:SetTextColor(color:GetRGB())

        if numQuests > 9 then
            qlmb.GwNotifyText:SetText(numQuests)
        else
            qlmb.GwNotifyText:SetText(numQuests .. " ")
        end
        qlmb.GwNotifyText:Show()
    else
        qlmb.GwNotifyDark:Hide()
        qlmb.GwNotifyText:Hide()
    end
end

-- the event comes in bursts, the counter reads the whole quest log
local questCountPending
local function updateQuestLogButton(_, event)
    if event ~= "QUEST_LOG_UPDATE" or questCountPending then
        return
    end
    questCountPending = true
    C_Timer.After(0.5, function()
        questCountPending = nil
        UpdateQuestCount()
    end)
end


local function updateBagButton(self)
    if not GW.settings.micromenu.counters.bags then
        self.GwNotifyDark:Hide()
        self.GwNotifyText:Hide()
        return
    end
    local totalEmptySlots = 0
    for i = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
        local numberOfFreeSlots, bagFamily = C_Container.GetContainerNumFreeSlots(i)
        if bagFamily == 0 and numberOfFreeSlots ~= nil then
            totalEmptySlots = totalEmptySlots + numberOfFreeSlots
        end
    end

    self.GwNotifyDark:Show()
    if totalEmptySlots > 9 then
        self.GwNotifyText:SetText(totalEmptySlots)
    else
        self.GwNotifyText:SetText(totalEmptySlots .. " ")
    end
    self.GwNotifyText:Show()
end


local function reskinMicroButton(btn, name, mbf, hook)
    if InCombatLockdown() and btn:IsProtected() then
        GW.CombatQueue:Queue("Update Micromenu: " .. name, reskinMicroButton, {btn, name, mbf, hook})
        return
    end

    if not btn.gwSetParentHooked then
        if btn:GetParent() ~= mbf then
            btn:SetParent(mbf)
        end

        hooksecurefunc(btn, "SetParent", function(self, parent)
            if parent ~= mbf then
                self:SetParent(mbf)
            end
        end)
        btn.gwSetParentHooked = true
    end
    if name == "SpellbookMicroButton" then name = "PlayerSpellsMicroButton" end
    if name == "SocialsMicroButton" then name = "GuildMicroButton" end
    if name == "LegacyMicroButton" then name = "AchievementMicroButton" end
    local tex = "Interface/AddOns/GW2_UI/textures/icons/microicons/" .. name .. "-up.png"

    btn:SetSize(24, 24)
    btn:SetHitRectInsets(0, 0, 0, 0)
    btn:SetDisabledTexture(tex)
    btn:SetNormalTexture(tex)
    btn:SetPushedTexture(tex)
    btn:SetHighlightTexture(tex)

    if name == "HousingMicroButton" then
        btn:GetNormalTexture():SetDesaturated(true)
        btn:GetDisabledTexture():SetDesaturated(true)
        btn:GetPushedTexture():SetDesaturated(true)
        btn:GetHighlightTexture():SetDesaturated(true)
    end

    if hook and not btn.gwButtonTextureHooked then
        btn:HookScript("OnEnter", function()
            btn:SetDisabledTexture(tex)
            btn:SetNormalTexture(tex)
            btn:SetPushedTexture(tex)
            btn:SetHighlightTexture(tex)
        end)
        btn:HookScript("OnMouseDown", function()
            btn:SetDisabledTexture(tex)
            btn:SetNormalTexture(tex)
            btn:SetPushedTexture(tex)
            btn:SetHighlightTexture(tex)
        end)
        btn:HookScript("OnMouseUp", function()
            btn:SetDisabledTexture(tex)
            btn:SetNormalTexture(tex)
            btn:SetPushedTexture(tex)
            btn:SetHighlightTexture(tex)
        end)

        btn.gwButtonTextureHooked = true
    end

    --hackfix for texture size
    local t = btn:GetDisabledTexture()
    if t then
        t:ClearAllPoints()
        t:SetPoint("CENTER",btn,"CENTER", 0, 0)
        t:SetSize(32, 32)
        t:SetTexCoord(0, 1, 0, 1)
    end

    t = btn:GetNormalTexture()
    if t then
        t:ClearAllPoints()
        t:SetPoint("CENTER",btn,"CENTER", 0, 0)
        t:SetSize(32, 32)
        t:SetTexCoord(0, 1, 0, 1)
    end

    t = btn:GetPushedTexture()
    if t then
        t:ClearAllPoints()
        t:SetPoint("CENTER",btn,"CENTER", 0, 0)
        t:SetSize(32, 32)
        t:SetTexCoord(0, 1, 0, 1)
    end

    t = btn:GetHighlightTexture()
    if t then
        t:ClearAllPoints()
        t:SetPoint("CENTER",btn,"CENTER", 0, 0)
        t:SetSize(32, 32)
        t:SetTexCoord(0, 1, 0, 1)
    end

    if btn.PushedBackground then btn.PushedBackground:SetTexture() end
    if btn.PushedShadow then btn.PushedShadow:SetTexture() end
    if btn.FlashContent then btn.FlashContent:SetTexture() end
    if btn.Background then btn.Background:SetTexture() end
    if btn.Flash then btn.Flash:SetTexture() end
    if btn.Shadow then btn.Shadow:SetTexture() end

    if btn.PortraitMask then
        btn.PortraitMask:Hide()
    end

    if btn.Portrait then
        btn.Portrait:GwSetInside()
        btn.Portrait:SetAlpha(0)
        btn.Portrait:SetScale(0.00001)
    end

    if btn.FlashBorder then
        btn.FlashBorder:GwSetInside()
        btn.FlashBorder:SetAlpha(0)
        btn.FlashBorder:SetScale(0.00001)
    end

    if not btn.GwNotify then
        btn.GwNotify = btn:CreateTexture(nil, "OVERLAY")
        btn.GwNotifyDark = btn:CreateTexture(nil, "OVERLAY")
        btn.GwNotifyText = btn:CreateFontString(nil, "OVERLAY")

        btn.GwNotify:SetSize(18, 18)
        btn.GwNotify:SetPoint("CENTER", btn, "BOTTOM", 6, 3)
        btn.GwNotify:SetTexture("Interface/AddOns/GW2_UI/textures/hud/notification-backdrop.png")
        btn.GwNotify:SetVertexColor(GW.Colors.SkinColors.NotificationBadge:GetRGBA())
        btn.GwNotify:Hide()

        btn.GwNotifyDark:SetSize(18, 18)
        btn.GwNotifyDark:SetPoint("CENTER", btn, "BOTTOM", 6, 3)
        btn.GwNotifyDark:SetTexture("Interface/AddOns/GW2_UI/textures/hud/notification-backdrop.png")
        btn.GwNotifyDark:SetVertexColor(0, 0, 0, 0.7)
        btn.GwNotifyDark:Hide()

        btn.GwNotifyText:SetSize(24, 24)
        btn.GwNotifyText:SetPoint("CENTER", btn, "BOTTOM", 7, 2)
        btn.GwNotifyText:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
        btn.GwNotifyText:SetTextColor(1, 1, 1, 1)
        btn.GwNotifyText:SetShadowColor(0, 0, 0, 0)
        btn.GwNotifyText:Hide()
    end
end


local function reskinMicroButtons(mbf, hook)
    for i = 1, #MICRO_BUTTONS_LOCAL do
        local name = MICRO_BUTTONS_LOCAL[i]
        local btn = _G[name]
        if btn then
            reskinMicroButton(btn, name, mbf, hook)
        end
    end
end


local function SetNotifyCount(btn, count)
    btn.GwNotify:SetShown(count > 0)
    btn.GwNotifyText:SetText(count > 9 and count or count .. " ")
    btn.GwNotifyText:SetShown(count > 0)
end

local function disableMicroButton(btn, hideOnly)
    if hideOnly then
        -- hide it off-screen but still want events to run for alerts/notifications
        if GW.Mists then
            btn:SetParent(GW.HiddenFrame)
        else
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -40, 40)
        end
    else
        btn:Disable()
        btn:UnregisterAllEvents()
        btn:SetScript("OnUpdate", nil)
        btn:Hide()
    end
end


local function errorIcon_OnEnter(self)
    GameTooltip:ClearLines()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip, L["GW2 UI Errors"])
    GameTooltip:AddLine(format(L["%d errors this session"], self.errorCount or 0), 1, 1, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Click to open the error log"], 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function update_OnEnter(self)
    GameTooltip:ClearLines()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip, L["GW2 UI Update"])
    GameTooltip:AddLine(self.tooltipText)

    local version, sender = GetAvailableAddonUpdate()
    if version then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine(L["Installed version"], GW.GetVersionString(), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine(L["Available version"], version, 0.8, 0.8, 0.8, GREEN_FONT_COLOR:GetRGB())
        local summary = GetAddonUpdateSummary()
        if summary then
            GameTooltip:AddLine(summary, 1, 0.82, 0)
        end
        if sender and sender ~= "" then
            GameTooltip:AddDoubleLine(L["Reported by"], sender, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Click to open the changelog"], 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end


local IP_TYPES = {"IPv4", "IPv6"}
local PROTOCOL_TYPES = {"TCP", "UDP"}
local topAddons = {{}, {}, {}}

local function AddBlock(text)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(text, 1, 1, 1)
end

local function MemoryText(memory, mbFormat, kbFormat, name)
    if memory > 1024 then
        return format(mbFormat, memory / 1024, name)
    end
    return format(kbFormat, memory, name)
end

-- blizzards performance tooltip, but the memory scan only runs every few seconds
local function LatencyInfoToolTip()
    local _, _, latencyHome, latencyWorld = GetNetStats()
    local protocolHome, protocolWorld = GetProtocolTypes()
    GameTooltip:SetOwner(MainMenuMicroButton, "ANCHOR_NONE")
    GameTooltip:SetPoint("TOP", MainMenuMicroButton, "BOTTOM", 0, -10)
    GameTooltip:SetText(MicroButtonTooltipText(MAINMENU_BUTTON, "TOGGLEGAMEMENU"), 1, 1, 1)
    AddBlock(format(MAINMENUBAR_LATENCY_LABEL, latencyHome, latencyWorld))
    if GetCVarBool("useIPv6") then
        local ipHome, ipWorld = GetNetIpTypes()
        AddBlock(format(MAINMENUBAR_PROTOCOLS_LABEL, IP_TYPES[ipHome] or UNKNOWN, IP_TYPES[ipWorld] or UNKNOWN))
    end
    AddBlock(format(MAINMENUBAR_COMMUNICATION_PROTOCOL_LABEL, PROTOCOL_TYPES[protocolHome] or UNKNOWN, PROTOCOL_TYPES[protocolWorld] or UNKNOWN))
    AddBlock(format(MAINMENUBAR_FPS_LABEL, GetFramerate()))
    AddBlock(format(MAINMENUBAR_BANDWIDTH_LABEL, GetAvailableBandwidth()))
    local downloaded = floor(GetDownloadedPercentage() * 100 + 0.5)
    if downloaded < 100 then
        AddBlock(format(MAINMENUBAR_DOWNLOAD_PERCENT_LABEL, downloaded))
    end

    if C_AddOnProfiler.IsEnabled() then
        AddBlock(AddonList:GetOverallMetric(ADDON_LIST_PERFORMANCE_AVERAGE_CPU, Enum.AddOnProfilerMetric.SessionAverageTime))
        GameTooltip:AddLine(AddonList:GetOverallMetric(ADDON_LIST_PERFORMANCE_PEAK_CPU, Enum.AddOnProfilerMetric.PeakTime), 1, 1, 1)
        for _, result in ipairs(C_AddOnProfiler.GetTopKAddOnsForMetric(Enum.AddOnProfilerMetric.RecentAverageTime, #topAddons)) do
            GameTooltip:AddLine(AddonList:GetAddonMetricPercent(result.addOnName, ADDON_PERFORMANCE_MENU_TOOLTIP, Enum.AddOnProfilerMetric.RecentAverageTime), 1, 1, 1)
        end
    end

    -- walks the whole Lua memory, once a second it makes the game stutter
    if GetTime() - memoryUpdated > MEMORY_UPDATE_INTERVAL then
        UpdateAddOnMemoryUsage()
        memoryUpdated = GetTime()
    end
    local total = 0
    for _, entry in ipairs(topAddons) do
        entry.memory = 0
    end
    for i = 1, C_AddOns.GetNumAddOns() do
        local memory = GetAddOnMemoryUsage(i)
        total = total + memory
        for slot, entry in ipairs(topAddons) do
            if memory > entry.memory then
                tinsert(topAddons, slot, tremove(topAddons))
                topAddons[slot].memory, topAddons[slot].index = memory, i
                break
            end
        end
    end
    AddBlock(MemoryText(total, TOTAL_MEM_MB_ABBR, TOTAL_MEM_KB_ABBR))
    for _, entry in ipairs(topAddons) do
        if entry.memory > 0 then
            GameTooltip:AddLine(MemoryText(entry.memory, ADDON_MEM_MB_ABBR, ADDON_MEM_KB_ABBR, (C_AddOns.GetAddOnInfo(entry.index))), 1, 1, 1)
        end
    end
    GameTooltip:Show()
end

-- replaces blizzards OnUpdate, its tooltip also scans the addon memory every second
local function refreshMainMenuMicroButton(self, elapsed)
    self.gwUpdateInterval = (self.gwUpdateInterval or 0) - elapsed
    if self.gwUpdateInterval > 0 then return end
    self.gwUpdateInterval = PERFORMANCE_BAR_UPDATE_INTERVAL
    if self.hover and not KeybindFrames_InQuickKeybindMode() then
        LatencyInfoToolTip()
    end
end


-- mail icon
local function mailIconTooltip()
    local senders = { GetLatestThreeSenders() }
	local headerText = #senders >= 1 and HAVE_MAIL_FROM or HAVE_MAIL
    GameTooltip:AddLine(headerText, 1, 1, 1)
    for _, sender in ipairs(senders) do
        GameTooltip:AddLine(sender, 1, 1, 1)
	end

	GameTooltip:Show()
end

local function stopMailIconNotificationAnimation(self)
    GW.StopIconNotificationAnimation(self)
    if self.GwNotify then
        self.GwNotify:Hide()
    end

    GW.StopFlash(self)
end

local function updateMailIconNotificationAnimation(self, playEntrancePop)
    if not self or not self.GwNotify then
        return
    end

    if not IsMicroMenuNotificationAnimationEnabled() then
        stopMailIconNotificationAnimation(self)
        self.GwNotify:Show()
        return
    end

    if playEntrancePop then
        self.GwNotify:Hide()
        GW.PlayIconNotificationAnimation(self, MAIL_ICON_ANIMATION_CONFIG)
        PlayMicroMenuNotificationFlash(self)
    else
        GW.StopIconNotificationAnimation(self)
    end
end

local function mailIconOnEvent(self)
    if InCombatLockdown() then
        GW.CombatQueue:Queue("Micromenu Update Mail Icon", mailIconOnEvent, {self})
        return
    end
    if HasNewMail() then
        self:Show()
        updateMailIconNotificationAnimation(self, true)
        self.gwHasNewMail = true
        if GameTooltip:IsOwned(self) then
            mailIconTooltip()
        end
    else
        self.gwHasNewMail = false
        stopMailIconNotificationAnimation(self)
        self:Hide()
        self.GwNotify:Hide()
    end
end

local function mailIconOnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip:IsOwned(self) then
        mailIconTooltip()
    end
end

function GW.ToggleMicroMenuNotificationIconAnimation()
    local animationsEnabled = IsMicroMenuNotificationAnimationEnabled()

    ForEachMicroMenuNotificationIcon(function(frame, refreshFn)
        if refreshFn then
            refreshFn(frame)
        end

        if not animationsEnabled then
            GW.StopFlash(frame)
            GW.StopIconNotificationAnimation(frame)
        end
    end)
end

--workoOrderIcon
local function workOrderIconOnEvent(self, event)
    if event == "CRAFTINGORDERS_UPDATE_PERSONAL_ORDER_COUNTS" or event == "PLAYER_ENTERING_WORLD" then
        self.countInfos = C_CraftingOrders.GetPersonalOrdersInfo()
        if #self.countInfos > 0 then
            local shouldPlayEntrance = not self:IsShown()
            self:Show()
            if IsMicroMenuNotificationAnimationEnabled() then
                self.GwNotify:Hide()
                if shouldPlayEntrance then
                    GW.PlayIconNotificationAnimation(self, WORKORDER_ICON_ANIMATION_CONFIG)
                    PlayMicroMenuNotificationFlash(self)
                end
            else
                GW.StopIconNotificationAnimation(self)
                self.GwNotify:Show()
            end
        else
            GW.StopIconNotificationAnimation(self)
            self:Hide()
            self.GwNotify:Hide()
        end
    end
end

local function workOrderIconOnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(MAILFRAME_CRAFTING_ORDERS_TOOLTIP_TITLE, 1, 1, 1)
    for _, countInfo in ipairs(self.countInfos) do
        GameTooltip:AddLine(PERSONAL_CRAFTING_ORDERS_AVAIL_FMT:format(countInfo.numPersonalOrders, countInfo.professionName), 1, 1, 1)
    end
    GameTooltip:Show()
end

---------- micro bar layout ----------
local function IsShownRule(frame)
    return frame:IsShown()
end

local function TalentsRule(frame)
    -- our own talent button is always shown, blizzards only while it is unlocked
    return frame ~= TalentMicroButton or frame:IsShown()
end

-- blizzards micro menu only adds the buttons its game rules allow (forever: no encounter
-- journal, no housing dashboard, ...) and marks every added one with a layout index. A
-- blizzard button outside that selection has no anchor and would stay invisible anyway, so
-- it takes no slot. Our own buttons (the unnamed bag button, the Gw* replacements) always count
local function BlizzardMenuRule(frame)
    if frame.layoutIndex ~= nil then
        return true
    end
    local name = frame:GetName()
    return not name or name:find("^Gw") ~= nil
end

-- display names, resolved late because the global strings differ between the clients
local SLOT_NAMES = {
    character = function() return CHARACTER_BUTTON end,
    bags = function() return INVENTORY_TOOLTIP end,
    spellbook = function() return GW.Retail and PLAYERSPELLS_BUTTON or GW.isModern and SPELLBOOK or SPELLBOOK_ABILITIES_BUTTON end,
    talents = function() return TALENTS end,
    achievements = function() return ACHIEVEMENT_BUTTON end,
    questlog = function() return QUESTLOG_BUTTON end,
    housing = function() return HOUSING_MICRO_BUTTON or HOUSING or HousingMicroButton and HousingMicroButton.tooltipText end,
    legacy = function() return LEGACY_BUTTON end,
    guild = function() return GW.isModern and GUILD_AND_COMMUNITIES or GUILD end,
    lfd = function() return DUNGEONS_BUTTON end,
    encounterjournal = function() return ADVENTURE_JOURNAL end,
    collections = function() return COLLECTIONS end,
    professions = function() return PROFESSIONS_BUTTON end,
    mainmenu = function() return MAINMENU_BUTTON end,
    help = function() return HELP_BUTTON end,
    store = function() return BLIZZARD_STORE end,
    greatvault = function() return RATED_PVP_WEEKLY_VAULT end,
    eventtimer = function() return L["Event timer"] end,
    update = function() return L["GW2 UI Update"] end,
    errors = function() return L["GW2 UI Errors"] end,
    mail = function() return MAIL_LABEL end,
    workorders = function() return MAILFRAME_CRAFTING_ORDERS_TOOLTIP_TITLE end,
    pvp = function() return PLAYER_V_PLAYER end,
    lfg = function() return LFG_TITLE end,
    worldmap = function() return WORLDMAP_BUTTON end,
}

local MICRO_BAR_LAYOUTS = {
    Retail = {
        {key = "character"},
        {key = "bags"},
        {key = "spellbook"},
        {key = "achievements"},
        {key = "questlog"},
        {key = "housing", available = IsShownRule},
        {key = "guild"},
        {key = "lfd"},
        {key = "encounterjournal"},
        {key = "collections"},
        {key = "professions"},
        {key = "mainmenu"},
        {key = "help"},
        {key = "store", available = function() return not C_AddOns.IsAddOnLoaded("Dominos") end}, -- Dominos removes the store button
        {key = "greatvault"},
        {key = "eventtimer", available = function() return GW.settings.micromenu.eventTimerIcon end},
        {key = "update", notification = true},
        {key = "mail", notification = true},
        {key = "workorders", notification = true},
        {key = "errors", notification = true},
    },
    Forever = { -- blizzards camelot menu: the buttons behind game rules only while blizzard shows them
        {key = "character", available = BlizzardMenuRule},
        {key = "bags"},
        {key = "spellbook", available = BlizzardMenuRule},
        {key = "talents", available = TalentsRule},
        {key = "legacy", available = BlizzardMenuRule},
        {key = "questlog", available = BlizzardMenuRule},
        {key = "housing", available = BlizzardMenuRule},
        {key = "guild", available = BlizzardMenuRule},
        {key = "lfd", available = BlizzardMenuRule},
        {key = "encounterjournal", available = BlizzardMenuRule},
        {key = "collections", available = BlizzardMenuRule},
        {key = "professions", available = BlizzardMenuRule},
        {key = "mainmenu"},
        {key = "help", available = function() return BlizzardMenuRule(HelpMicroButton) end},
        {key = "store", available = function(frame) return BlizzardMenuRule(frame) and not C_AddOns.IsAddOnLoaded("Dominos") end},
        {key = "update", notification = true},
        {key = "mail", notification = true},
        {key = "errors", notification = true},
    },
    Mists = {
        {key = "character"},
        {key = "bags"},
        {key = "spellbook"},
        {key = "talents", available = TalentsRule},
        {key = "achievements"},
        {key = "questlog"},
        {key = "guild"},
        {key = "collections"},
        {key = "pvp"},
        {key = "lfg"},
        {key = "encounterjournal"},
        {key = "store"},
        {key = "mainmenu"},
        {key = "help"},
        {key = "update", notification = true},
        {key = "mail", notification = true},
        {key = "errors", notification = true},
    },
    Wrath = {
        {key = "character"},
        {key = "bags"},
        {key = "spellbook"},
        {key = "talents", available = TalentsRule},
        {key = "achievements"},
        {key = "questlog"},
        {key = "guild"},
        {key = "collections"},
        {key = "pvp"},
        {key = "lfg"},
        {key = "mainmenu"},
        {key = "help"},
        {key = "update", notification = true},
        {key = "mail", notification = true},
        {key = "errors", notification = true},
    },
    Classic = { -- era and tbc
        {key = "character"},
        {key = "bags"},
        {key = "spellbook"},
        {key = "talents", available = TalentsRule},
        {key = "questlog"},
        {key = "guild"},
        {key = "worldmap"},
        {key = "mainmenu"},
        {key = "help"},
        {key = "update", notification = true},
        {key = "mail", notification = true},
        {key = "errors", notification = true},
    },
}
local MICRO_BAR_LAYOUT = GW.Retail and MICRO_BAR_LAYOUTS.Retail or GW.Mists and MICRO_BAR_LAYOUTS.Mists or GW.Wrath and MICRO_BAR_LAYOUTS.Wrath or GW.Forever and MICRO_BAR_LAYOUTS.Forever or MICRO_BAR_LAYOUTS.Classic
GW.MicroBarLayout = MICRO_BAR_LAYOUT

local function GetMicroBarSlotName(key)
    local name = SLOT_NAMES[key] and SLOT_NAMES[key]()
    if type(name) ~= "string" or name == "" then
        return key
    end
    -- blizzard tooltip texts carry the keybind, keep the plain label
    name = name:gsub("%s*|c.*$", ""):gsub("%s*%b()%s*$", "")
    return name
end
GW.GetMicroBarSlotName = GetMicroBarSlotName

-- slots in the user's order: stored keys first, everything the stored order does not know in default order
local function GetMicroBarSlotSequence()
    local byKey, used, sequence = {}, {}, {}
    for _, slot in ipairs(MICRO_BAR_LAYOUT) do
        byKey[slot.key] = slot
    end
    for _, key in ipairs(GW.settings.micromenu.buttonOrder or {}) do
        if byKey[key] and not used[key] then
            tinsert(sequence, byKey[key])
            used[key] = true
        end
    end
    for _, slot in ipairs(MICRO_BAR_LAYOUT) do
        if not used[slot.key] then
            tinsert(sequence, slot)
        end
    end
    return sequence
end

local function IsMicroBarSlotHidden(key)
    local visibility = GW.settings.micromenu.buttonVisibility
    return visibility and visibility[key] == false
end

local layoutContainer
local slotButtons = {}
local slotCompanions = {}

-- the settings offer a slot by the same rule as the bar
function GW.IsMicroBarSlotOffered(slot)
    local frame = slotButtons[slot.key]
    return not (frame and slot.available) or slot.available(frame)
end

local function UpdateSpellbookBadge()
    local btn = slotButtons.spellbook
    if btn and btn.GwNotify and GwSpellbookRewards then
        local trainable, _, petTrainable = GW.GetUpcomingSpellCounts()
        SetNotifyCount(btn, GW.settings.micromenu.counters.spellbook and trainable + petTrainable or 0)
    end
end
GW.UpdateSpellbookMicroBadge = UpdateSpellbookBadge

-- buttons with a counter carry GwUpdateCounter, the settings refresh them all
function GW.UpdateMicroBarCounters()
    for _, frame in pairs(slotButtons) do
        if frame.GwUpdateCounter then
            frame:GwUpdateCounter()
        end
    end
end

local MICRO_BAR_LENGTH = GW.isModern and 500 or (GW.Mists or GW.Wrath) and 370 or 280
local MICRO_BAR_THICKNESS = 41
local MICRO_BAR_BUTTON_INSET_ALONG = 5
local MICRO_BAR_BUTTON_INSET_ACROSS = 3
local barLayout = {vertical = false, mirrorAlong = false, mirrorAcross = false}

local function GetBarArtTexCoords(vertical, mirrorAlong, mirrorAcross)
    local ul, ll, ur, lr
    local mirrorX, mirrorY
    if vertical then
        ul, ll, ur, lr = {0, 0}, {1, 0}, {0, 1}, {1, 1}
        mirrorX, mirrorY = mirrorAcross, mirrorAlong
    else
        ul, ll, ur, lr = {0, 0}, {0, 1}, {1, 0}, {1, 1}
        mirrorX, mirrorY = mirrorAlong, mirrorAcross
    end
    if mirrorX then
        ul, ur = ur, ul
        ll, lr = lr, ll
    end
    if mirrorY then
        ul, ll = ll, ul
        ur, lr = lr, ur
    end
    return ul[1], ul[2], ll[1], ll[2], ur[1], ur[2], lr[1], lr[2]
end

local function GetBarScreenHalf(mbf)
    local mover = mbf.gwMover
    if not mover then return false, false end
    local x, y = mover:GetCenter()
    if not x or not y then return false, false end
    local scale = mover:GetScale()
    return x * scale > UIParent:GetWidth() / 2, y * scale < UIParent:GetHeight() / 2
end

local function GetBarCornerPoint(vertical, mirrorAlong, mirrorAcross)
    if vertical then
        return (mirrorAlong and "BOTTOM" or "TOP") .. (mirrorAcross and "RIGHT" or "LEFT")
    end
    return (mirrorAcross and "BOTTOM" or "TOP") .. (mirrorAlong and "RIGHT" or "LEFT")
end

local function UpdateMicroBarOrientation()
    local mbf = Gw2MicroBarFrame
    if not mbf then return end
    if InCombatLockdown() then
        GW.CombatQueue:Queue("Micromenu Orientation", UpdateMicroBarOrientation)
        return
    end

    local vertical = GW.settings.micromenu.orientation == "VERTICAL"
    barLayout.vertical = vertical
    if vertical then
        mbf:SetSize(MICRO_BAR_THICKNESS, MICRO_BAR_LENGTH)
    else
        mbf:SetSize(MICRO_BAR_LENGTH, MICRO_BAR_THICKNESS)
    end

    local rightHalf, lowerHalf = GetBarScreenHalf(mbf)
    local mirrorAlong = vertical and lowerHalf or (not vertical and rightHalf)
    local mirrorAcross = vertical and rightHalf or (not vertical and lowerHalf)
    barLayout.mirrorAlong, barLayout.mirrorAcross = mirrorAlong, mirrorAcross

    local bg = mbf.cf.bg
    local corner = GetBarCornerPoint(vertical, mirrorAlong, mirrorAcross)
    if vertical then
        bg:SetSize(128, 512)
    else
        bg:SetSize(512, 128)
    end
    bg:ClearAllPoints()
    bg:SetPoint(corner, mbf.cf, corner)
    bg:SetTexCoord(GetBarArtTexCoords(vertical, mirrorAlong, mirrorAcross))
    bg:SetShown(GW.settings.micromenu.showBackground and GW.settings.hud.screenBorder)
end
GW.UpdateMicroBarOrientation = UpdateMicroBarOrientation

-- frame fills the slot, every further argument is a companion anchored on the same spot
local function SetSlotButton(key, frame, ...)
    slotButtons[key] = frame
    slotCompanions[key] = select("#", ...) > 0 and {...} or nil
end

local function LayoutMicroButtons()
    if not layoutContainer then return end
    if InCombatLockdown() then
        GW.CombatQueue:Queue("Layout Micromenu", LayoutMicroButtons)
        return
    end

    local vertical, mirrorAcross = barLayout.vertical, barLayout.mirrorAcross
    local firstPoint = GetBarCornerPoint(vertical, false, mirrorAcross)
    local firstX = vertical and MICRO_BAR_BUTTON_INSET_ACROSS or MICRO_BAR_BUTTON_INSET_ALONG
    local firstY = vertical and MICRO_BAR_BUTTON_INSET_ALONG or MICRO_BAR_BUTTON_INSET_ACROSS
    if vertical and mirrorAcross then
        firstX = -firstX
    end
    if not vertical and mirrorAcross then
        firstY = -firstY
    end
    firstY = -firstY
    -- every button sits on the container: chained, the blizzard buttons before our secure ones would turn protected
    -- and blizzards EnableMicroButtons gets blocked in combat
    local offset = 0
    for _, slot in ipairs(GetMicroBarSlotSequence()) do
        local frame = slotButtons[slot.key]
        if frame and IsMicroBarSlotHidden(slot.key) then
            -- parked off screen, not hidden: blizzard toggles and alerts on the button must keep working
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -40, 40)
            if slotCompanions[slot.key] then
                for _, companion in ipairs(slotCompanions[slot.key]) do
                    companion:ClearAllPoints()
                    companion:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
                end
            end
        elseif frame and (not slot.available or slot.available(frame)) then
            frame:ClearAllPoints()
            if vertical then
                frame:SetPoint(firstPoint, layoutContainer, firstPoint, firstX, firstY - offset)
                offset = offset + frame:GetHeight() + 4
            else
                frame:SetPoint(firstPoint, layoutContainer, firstPoint, firstX + offset, firstY)
                offset = offset + frame:GetWidth() + 4
            end
            if slotCompanions[slot.key] then
                for _, companion in ipairs(slotCompanions[slot.key]) do
                    companion:ClearAllPoints()
                    companion:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
                end
            end
        end
    end

    -- blizzard buttons we took over (reparented by the reskin) but gave no slot on this client
    -- keep their old anchors and would sit somewhere on the screen alone - park them off screen
    -- like hidden slots, their events and alerts keep working there
    local placed = {}
    for _, frame in pairs(slotButtons) do
        placed[frame] = true
    end
    for _, companions in pairs(slotCompanions) do
        for _, companion in ipairs(companions) do
            placed[companion] = true
        end
    end
    for _, name in ipairs(MICRO_BUTTONS_LOCAL) do
        local btn = _G[name]
        if btn and not placed[btn] and btn:GetParent() == layoutContainer then
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -40, 40)
        end
    end
end
GW.LayoutMicroButtons = LayoutMicroButtons

local function ToggleEventTimerIcon(mbf)
    if GW.settings.micromenu.eventTimerIcon and not Gw2EventTimerMicroMenuButton then
        local eventTimerIcon = CreateFrame("Button", "Gw2EventTimerMicroMenuButton", mbf, "MainMenuBarMicroButton")
        eventTimerIcon.newbieText = nil
        eventTimerIcon.tooltipText = L["Event timer"]
        eventTimerIcon.textureName = "EventMicroButton"
        reskinMicroButton(eventTimerIcon, "EventMicroButton", mbf)
        eventTimerIcon:SetScript("OnEnter", GW.EventTracker.OnEnterAll)
        SetSlotButton("eventtimer", eventTimerIcon)
    end

    if Gw2EventTimerMicroMenuButton then
        Gw2EventTimerMicroMenuButton:SetShown(GW.settings.micromenu.eventTimerIcon)
    end

    LayoutMicroButtons()
end
GW.ToggleEventTimerMicroMenuIcon = ToggleEventTimerIcon

local function setupMicroButtons(mbf)
    layoutContainer = mbf

    -- CharacterMicroButton
    -- determine if we are using the default char button (for default charwin)
    -- or if we need to create our own char button for the custom hero panel.
    -- The own buttons open panels of our character window; without that window (module
    -- off or not loaded on this client) blizzards buttons stay in charge
    local hasCharacterWindow = GwCharacterWindow ~= nil
    local cref
    if GW.settings.windows.character.enabled and hasCharacterWindow then
        --IsProtected()
        cref = CreateFrame("Button", "GwCharacterMicroButton", mbf,  "SecureHandlerClickTemplate")
        if GW.isModern then
            Mixin(cref, MainMenuBarMicroButtonMixin)
        end
        cref.tooltipText = MicroButtonTooltipText(CHARACTER_BUTTON, "TOGGLECHARACTER0")
        cref.newbieText = NEWBIE_TOOLTIP_CHARACTER
        cref.textureName = "CharacterMicroButton"
        reskinMicroButton(cref, "CharacterMicroButton", mbf, true)
        cref:SetFrameRef("GwCharacterWindow", GwCharacterWindow)
        cref:SetAttribute(
            "_onclick",
            [=[
                if button ~= "LeftButton" then return end
                local f = self:GetFrameRef("GwCharacterWindow")
                f:SetAttribute("keytoggle", "1")
                f:SetAttribute("windowpanelopen", "paperdoll")
            ]=]
        )
        disableMicroButton(CharacterMicroButton, GW.isModern)
        if GW.isModern then
            cref:SetScript("OnEnter", MainMenuBarMicroButtonMixin.OnEnter)
            cref:SetScript("OnLeave", function() MainMenuBarMicroButtonMixin.OnLeave(cref); GameTooltip:Hide() end)
        else
            cref:HookScript("OnEnter", function(self)
                if GW.EnsureMicroMenuTooltip(self) then
                    GameTooltip:Show()
                end
            end)
            cref:HookScript("OnLeave", GameTooltip_Hide)
        end
    else
        cref = CharacterMicroButton
        if MicroButtonPortrait then
            MicroButtonPortrait:Hide()
        end
    end
    SetSlotButton("character", cref)

    -- custom bag microbutton
    local bref = CreateFrame("Button", nil, mbf, "")
    bref.tooltipText = MicroButtonTooltipText(INVENTORY_TOOLTIP, "OPENALLBAGS")
    bref.newbieText = nil
    bref.textureName = "BagMicroButton"
    reskinMicroButton(bref, "BagMicroButton", mbf)
    bref:HookScript("OnClick", function()
        if GwBagFrame then
            GwBagFrame:SetShown(not GwBagFrame:IsShown())
        else
            ToggleAllBags()
        end
    end)
    bref:HookScript("OnEvent", updateBagButton)
    bref:RegisterEvent("PLAYER_ENTERING_WORLD")
    bref:RegisterEvent("BAG_UPDATE_DELAYED")
    bref:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
    updateBagButton(bref)
    bref:HookScript("OnEnter", GW.Bags_OnEnter)
    bref:HookScript("OnLeave", GameTooltip_Hide)
    bref.GwUpdateCounter = updateBagButton
    SetSlotButton("bags", bref)

    -- SpellbookMicroButton (retail keeps blizzards spell book, the others can use ours)
    if not GW.Retail and GW.settings.windows.spellbook.enabled and hasCharacterWindow then
        local sref = CreateFrame("Button", "GwPlayerSpellsMicroButton", mbf, "SecureHandlerClickTemplate")
        sref.tooltipText = MicroButtonTooltipText(GW.isModern and SPELLBOOK or SPELLBOOK_ABILITIES_BUTTON, "TOGGLESPELLBOOK")
        sref.newbieText = NEWBIE_TOOLTIP_SPELLBOOK
        reskinMicroButton(sref, "SpellbookMicroButton", mbf)
        sref:SetFrameRef("GwCharacterWindow", GwCharacterWindow)
        sref:SetAttribute(
            "_onclick",
            [=[
            local f = self:GetFrameRef("GwCharacterWindow")
            f:SetAttribute("keytoggle", "1")
            f:SetAttribute("windowpanelopen", "spellbook")
            ]=]
        )

        if SpellbookMicroButton then
            disableMicroButton(SpellbookMicroButton)
        end
        sref.GwUpdateCounter = UpdateSpellbookBadge
        SetSlotButton("spellbook", sref)
        sref:HookScript("OnEnter", GW.Professions_OnEnter)
        sref:HookScript("OnEnter", function(self)
            if not GwSpellbookRewards then return end
            local trainable, _, petTrainable = GW.GetUpcomingSpellCounts()
            if trainable + petTrainable == 0 or not GW.EnsureMicroMenuTooltip(self) then return end
            local label = GW.Colors.TextColors.LightHeader
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L["Trainable Now:"], label.r, label.g, label.b)
            GameTooltip:AddDoubleLine(CHARACTER, trainable, 1, 1, 1, 1, 1, 1)
            if petTrainable > 0 then
                GameTooltip:AddDoubleLine(PET, petTrainable, 1, 1, 1, 1, 1, 1)
            end
            GameTooltip:Show()
        end)
        sref:HookScript("OnLeave", GameTooltip_Hide)
    elseif GW.isModern then
        local spellButton = (PlayerSpellsMicroButton and PlayerSpellsMicroButton.layoutIndex) and PlayerSpellsMicroButton or SpellbookMicroButton or PlayerSpellsMicroButton
        SetSlotButton("spellbook", spellButton)
    else
        SetSlotButton("spellbook", SpellbookMicroButton)
        SpellbookMicroButton:HookScript("OnEnter", GW.Professions_OnEnter)
    end

    -- TalentMicroButton (none retail)
    if not GW.isModern or (GW.Forever and TalentMicroButton) then
        if GW.settings.windows.talent.enabled and hasCharacterWindow then
            local tref = CreateFrame("Button", "GwTalentMicroButton", mbf, "SecureHandlerClickTemplate")
            tref.tooltipText = MicroButtonTooltipText(TALENTS, "TOGGLETALENTS")
            tref.newbieText = NEWBIE_TOOLTIP_TALENTS
            reskinMicroButton(tref, "TalentMicroButton", mbf)
            local data = GW.TalentData
            tref:HookScript("OnEnter", function(self)
                if not GW.EnsureMicroMenuTooltip(self) then return end
                if data then
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(format(UNSPENT_TALENT_POINTS, data.GetUnspentPoints(false)), 1, 1, 1)
                    for tree = 1, data.GetNumTrees(false) do
                        local name, icon, spent = data.GetTreeInfo(tree, false)
                        GameTooltip:AddDoubleLine((icon and format("|T%s:16:16:0:0:64:64:5:59:5:59|t ", icon) or "") .. name, spent, 0.8, 0.8, 0.8, 1, 1, 1)
                    end
                end
                GameTooltip:Show()
            end)
            tref:HookScript("OnLeave", GameTooltip_Hide)
            if data then
                for _, event in ipairs(data.Events) do
                    tref:RegisterEvent(event)
                end
                tref:RegisterEvent("PLAYER_ENTERING_WORLD")
                tref.GwUpdateCounter = function(self)
                    SetNotifyCount(self, GW.settings.micromenu.counters.talents and data.GetUnspentPoints(false) or 0)
                end
                tref:HookScript("OnEvent", tref.GwUpdateCounter)
            end

            tref:SetFrameRef("GwCharacterWindow", GwCharacterWindow)
            tref:SetAttribute(
                "_onclick",
                [=[
                local f = self:GetFrameRef("GwCharacterWindow")
                f:SetAttribute("keytoggle", "1")
                f:SetAttribute("windowpanelopen", "talents")
                ]=]
            )

            if GW.Classic or GW.TBC then
                disableMicroButton(TalentMicroButton, true)
                SetSlotButton("talents", tref)
            else
                -- blizzard anchors its achievement button to the talent button, keep it invisible on our slot
                TalentMicroButton:SetAlpha(0)
                TalentMicroButton:EnableMouse(false)
                SetSlotButton("talents", tref, TalentMicroButton)
            end
        else
            SetSlotButton("talents", TalentMicroButton)
        end
    end

    -- AchievementMicroButton
    if GW.Retail or GW.Mists or GW.Wrath then
        SetSlotButton("achievements", AchievementMicroButton)
        AchievementMicroButton:HookScript("OnEnter", GW.Achievements_OnEnter)
    end

    -- QuestLogMicroButton
    QuestLogMicroButton:RegisterEvent("QUEST_LOG_UPDATE")
    QuestLogMicroButton:HookScript("OnEvent", updateQuestLogButton)
    QuestLogMicroButton.GwUpdateCounter = UpdateQuestCount
    updateQuestLogButton()
    SetSlotButton("questlog", QuestLogMicroButton)

    -- Retail HousingMicroButton
    if HousingMicroButton then
        SetSlotButton("housing", HousingMicroButton)
    end

    -- GuildMicroButton (and the SocialsMicroButton blizzard toggles with it on the classics)
    for i = 1, (GW.Classic or GW.TBC or GW.Wrath or GW.Mists) and 2 or 1 do
        local gref
        if i == 1 then
            gref = GuildMicroButton
        else
            gref = SocialsMicroButton
        end
        gref:RegisterEvent("GUILD_ROSTER_UPDATE")
        gref:RegisterEvent("MODIFIER_STATE_CHANGED")
        gref:RegisterEvent("GUILD_MOTD")
        gref:HookScript("OnEvent", updateGuildButton)
        gref.GwUpdateCounter = function(self) updateGuildButton(self, "GUILD_ROSTER_UPDATE") end
        gref:HookScript("OnEnter", function(self)
            requestGuildRosterUpdate(self, true)
            GW.Guild_OnEnter(self)
        end)
        gref:RegisterForClicks("LeftButtonUp")
        gref:HookScript("OnMouseUp", GW.Guild_OnMouseUp)
        if not (GW.Classic or GW.TBC or GW.Wrath or GW.Mists) then
            hooksecurefunc(gref, "UpdateTabard", function()
                gref:GetDisabledTexture():SetAlpha(1)
                gref:GetNormalTexture():SetAlpha(1)
                gref:GetPushedTexture():SetAlpha(1)
                gref:GetHighlightTexture():SetAlpha(1)

                gref:SetDisabledTexture("Interface/AddOns/GW2_UI/textures/icons/microicons/guildmicrobutton-up.png")
                gref:SetNormalTexture("Interface/AddOns/GW2_UI/textures/icons/microicons/guildmicrobutton-up.png")
                gref:SetPushedTexture("Interface/AddOns/GW2_UI/textures/icons/microicons/guildmicrobutton-up.png")
                gref:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/icons/microicons/guildmicrobutton-up.png")
            end)
        end
        requestGuildRosterUpdate(gref, true)
        updateGuildButton(gref, "GUILD_ROSTER_UPDATE")
    end
    if GW.isModern then
        SetSlotButton("guild", GuildMicroButton)
    else
        SetSlotButton("guild", GuildMicroButton, SocialsMicroButton)
    end

    if GW.isModern then
        SetSlotButton("lfd", LFDMicroButton)
        SetSlotButton("encounterjournal", EJMicroButton)
        SetSlotButton("collections", CollectionsMicroButton)
        LFDMicroButton:HookScript("OnEnter", GW.GroupFinder_OnEnter)
        LFDMicroButton.UpdateTooltip = GW.RefreshMicroMenuTooltip -- queue times
        CollectionsMicroButton:HookScript("OnEnter", GW.Collections_OnEnter)
        RegisterMicroMenuNotificationIcon(EJMicroButton)
        RegisterMicroMenuNotificationIcon(CollectionsMicroButton)
        hooksecurefunc("MicroButtonPulse", function(self)
            if self == CollectionsMicroButton or self == EJMicroButton then
                PlayMicroMenuNotificationFlash(self)
            end
        end)

        hooksecurefunc("MicroButtonPulseStop", function(self)
            if self == CollectionsMicroButton or self == EJMicroButton then
                GW.StopFlash(self)
            end
        end)

        --ProfessionMicroButton (our profession panel is a retail window)
        if GW.isModern and GW.settings.windows.profession.enabled and hasCharacterWindow then
            local pref = CreateFrame("Button", "GwProfessionMicroButton", mbf, "SecureHandlerClickTemplate")
            Mixin(pref, MainMenuBarMicroButtonMixin)
            pref.tooltipText = MicroButtonTooltipText(PROFESSIONS_BUTTON, "TOGGLEPROFESSIONBOOK")
            pref.newbieText = nil
            pref.textureName = "Professions"
            reskinMicroButton(pref, "ProfessionMicroButton", mbf, true)
            pref:RegisterForClicks("AnyUp")
            pref:SetFrameRef("GwCharacterWindow", GwCharacterWindow)
            pref:SetAttribute(
                "_onclick",
                [=[
                    if button ~= "LeftButton" then return end
                    local f = self:GetFrameRef("GwCharacterWindow")
                    f:SetAttribute("keytoggle", "1")
                    f:SetAttribute("windowpanelopen", "professions")
                ]=]
            )
            pref:SetScript("OnEnter", MainMenuBarMicroButtonMixin.OnEnter)
            pref:SetScript("OnLeave", function() MainMenuBarMicroButtonMixin.OnLeave(pref); GameTooltip:Hide() end)
            disableMicroButton(ProfessionMicroButton, true)
            SetSlotButton("professions", pref)
            pref:HookScript("OnEnter", GW.Professions_OnEnter)
        else
            SetSlotButton("professions", ProfessionMicroButton)
            ProfessionMicroButton:HookScript("OnEnter", GW.Professions_OnEnter)
        end
    elseif GW.Mists or GW.Wrath then
        SetSlotButton("collections", CollectionsMicroButton)
        CollectionsMicroButton:HookScript("OnEnter", GW.Collections_OnEnter)

        -- PVPMicroButton
        if GW.Wrath and GW.settings.windows.character.enabled and hasCharacterWindow then
            local pvpref = CreateFrame("Button", "GwPvpMicroButton", mbf, "SecureHandlerClickTemplate")
            pvpref.tooltipText = MicroButtonTooltipText(PLAYER_V_PLAYER, "TOGGLECHARACTER4")
            pvpref.newbieText = NEWBIE_TOOLTIP_PVP
            reskinMicroButton(pvpref, "PvpMicroButton", mbf)

            pvpref:SetFrameRef("GwCharacterWindow", GwCharacterWindow)
            pvpref:SetAttribute(
                "_onclick",
                [=[
                local f = self:GetFrameRef("GwCharacterWindow")
                f:SetAttribute("keytoggle", "1")
                f:SetAttribute("windowpanelopen", "pvp")
                ]=]
            )

            -- blizzards button stays invisible on our slot so its events and alerts keep working
            PVPMicroButton:SetAlpha(0)
            PVPMicroButton:EnableMouse(false)
            SetSlotButton("pvp", pvpref, PVPMicroButton)
            pvpref:HookScript("OnEnter", GW.Pvp_OnEnter)
            pvpref:HookScript("OnLeave", GameTooltip_Hide)
        else
            if GW.Mists then
                PVPMicroButtonTexture:SetAlpha(0)
            end
            SetSlotButton("pvp", PVPMicroButton)
            PVPMicroButton:HookScript("OnEnter", GW.Pvp_OnEnter)
        end

        SetSlotButton("lfg", LFGMicroButton)
        LFGMicroButton:HookScript("OnEnter", GW.GroupFinder_OnEnter)
        LFGMicroButton.UpdateTooltip = GW.RefreshMicroMenuTooltip -- queue times

        if GW.Mists then
            SetSlotButton("encounterjournal", EJMicroButton)
            SetSlotButton("store", StoreMicroButton)
        end
    else
        SetSlotButton("worldmap", WorldMapMicroButton)
    end

    -- MainMenuMicroButton
    if MainMenuMicroButton.MainMenuBarPerformanceBar then
        MainMenuMicroButton.MainMenuBarPerformanceBar:SetAlpha(0)
        MainMenuMicroButton.MainMenuBarPerformanceBar:SetScale(0.00001)
    elseif MainMenuMicroButton.PerformanceIndicator then
        MainMenuMicroButton.PerformanceIndicator:SetAlpha(0)
        MainMenuMicroButton.PerformanceIndicator:SetScale(0.00001)
    else
        MainMenuBarPerformanceBar:SetAlpha(0)
        MainMenuBarPerformanceBar:SetScale(0.00001)
        if MainMenuBarDownload then MainMenuBarDownload:Hide() end
        if MainMenuBarPerformanceBarFrame then MainMenuBarPerformanceBarFrame:Hide() end
    end
    MainMenuMicroButton:SetScript("OnUpdate", refreshMainMenuMicroButton)
    MainMenuMicroButton:HookScript("OnEnter", function(self) self.gwUpdateInterval = 0 end)
    SetSlotButton("mainmenu", MainMenuMicroButton)

    -- HelpMicroButton: blizzards store update hides it on every micro button update and in combat it can not
    -- be shown again, so an own button clicks blizzards one securely
    local href = CreateFrame("Button", "GwHelpMicroButton", mbf, "SecureActionButtonTemplate")
    reskinMicroButton(href, "HelpMicroButton", mbf)
    href:RegisterForClicks("AnyUp")
    href:SetAttribute("useOnKeyDown", false)
    href:SetAttribute("type", "click")
    href:SetAttribute("clickbutton", HelpMicroButton)
    href:HookScript("OnEnter", function(self)
        self.tooltipText = HelpMicroButton.tooltipText
        if GW.EnsureMicroMenuTooltip(self) then
            GameTooltip:Show()
        end
    end)
    href:HookScript("OnLeave", GameTooltip_Hide)
    HelpMicroButton:ClearAllPoints()
    HelpMicroButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -40, 40)
    SetSlotButton("help", href)

    if GW.isModern then
        SetSlotButton("store", StoreMicroButton)
    end
    -- forever: the legacy system button
    if LegacyMicroButton then
        SetSlotButton("legacy", LegacyMicroButton)
        LegacyMicroButton:HookScript("OnEnter", GW.Legacy_OnEnter)
        LegacyMicroButton:RegisterEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED")
        LegacyMicroButton:RegisterEvent("PLAYER_ENTERING_WORLD")
        LegacyMicroButton.GwUpdateCounter = function(self)
            SetNotifyCount(self, GW.settings.micromenu.counters.legacy and self:IsEnabled() and GW.GetLegacyPoints() or 0)
        end
        LegacyMicroButton:HookScript("OnEvent", LegacyMicroButton.GwUpdateCounter)
    end
    UpdateSpellbookBadge()

    if GW.Retail then
        -- great vault icon
        local greatVaultIcon = CreateFrame("Button", "Gw2GreateVaultMicroMenuButton", mbf, "MainMenuBarMicroButton")
        greatVaultIcon.newbieText = nil
        greatVaultIcon.tooltipText = RATED_PVP_WEEKLY_VAULT
        greatVaultIcon.textureName = "GreatVaultMicroButton"
        reskinMicroButton(greatVaultIcon, "GreatVaultMicroButton", mbf)
        RegisterMicroMenuNotificationIcon(greatVaultIcon)
        greatVaultIcon:SetScript("OnEnter", GW.GreatVault_OnEnter)
        greatVaultIcon:SetScript("OnMouseUp", function(self, button, upInside)
            if button == "LeftButton" and upInside and self:IsEnabled() then
                GW.StopFlash(self) -- Hide flasher if playing
                if WeeklyRewardsFrame and WeeklyRewardsFrame:IsShown() then
                    HideUIPanel(WeeklyRewardsFrame)
                else
                    WeeklyRewards_ShowUI()
                end
            end
        end)
        -- Disable icon till level 70 then lets flash it one time
        greatVaultIcon:SetEnabled(GameRulesUtil.IsPlayerAtEffectiveMaxLevel())
        greatVaultIcon:RegisterEvent("PLAYER_LEVEL_UP")
        greatVaultIcon:RegisterEvent("WEEKLY_REWARDS_UPDATE")
        greatVaultIcon:RegisterEvent("PLAYER_ENTERING_WORLD")
        greatVaultIcon:SetScript("OnEvent", function(self, event, ...)
            if event == "PLAYER_LEVEL_UP" then
                local level = ...
                if level >= GetMaxLevelForPlayerExpansion() then
                    self:SetEnabled(true)
                    PlayMicroMenuNotificationFlash(self)
                end
            elseif event == "WEEKLY_REWARDS_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
                C_Timer.After(0.5, function()
                    if C_WeeklyRewards.HasAvailableRewards() then
                        greatVaultIcon.tooltipText = RATED_PVP_WEEKLY_VAULT .. "\n" .. GW.RGBToHex(GREEN_FONT_COLOR:GetRGB()) .. MYTHIC_PLUS_COLLECT_GREAT_VAULT .. "|r"
                        PlayMicroMenuNotificationFlash(greatVaultIcon)
                    else
                        greatVaultIcon.tooltipText = RATED_PVP_WEEKLY_VAULT
                        GW.StopFlash(greatVaultIcon)
                    end
                end)
            end
        end)
        SetSlotButton("greatvault", greatVaultIcon)
    end

    LayoutMicroButtons()
end

local function UpdateHelpTicketButtonAnchor()
    local ticket = HelpOpenWebTicketButton
	if not ticket then return end
    local btn = GwCharacterMicroButton or CharacterMicroButton
    local _, y = btn:GetCenter()
    local height, middle = 17, GW.screenHeight

    ticket:ClearAllPoints()
    ticket:SetPoint("CENTER", btn, 0, (y and y >= middle) and height or -height)
end

local function SetupNotificationArea(mbf)
    -- Update icon
    updateIcon = CreateFrame("Button", "Gw2UpdateMicroMenuButton", mbf, "MainMenuBarMicroButton")
    updateIcon.newbieText = nil
    updateIcon.tooltipText = ""
    updateIcon.textureName = "UpdateMicroButton"
    reskinMicroButton(updateIcon, "UpdateMicroButton", mbf)
    updateIcon:Hide()
    updateIcon:HookScript("OnEnter", update_OnEnter)
    updateIcon:HookScript("OnLeave", GameTooltip_Hide)
    updateIcon:SetScript("OnClick", function() GW.ShowSettingsHub("changelog") end)
    updateIcon:SetFrameLevel(mbf.cf:GetFrameLevel() + 10)
    RegisterMicroMenuNotificationIcon(updateIcon)
    SetSlotButton("update", updateIcon)
    RefreshUpdateIcon(false)
    -- parented to the bar frame, not the fading container: always visible, but the fade must not treat
    -- the mouse over them as leaving the bar (see the auto hide set in LoadMicroMenu)
    mbf.notificationIcons = {updateIcon}

    -- Mail icon
    local mailIcon = CreateFrame("Button", nil, mbf, "MainMenuBarMicroButton")
    mailIcon:RegisterEvent("UPDATE_PENDING_MAIL")
    mailIcon.newbieText = nil
    mailIcon.tooltipText = ""
    mailIcon.textureName = "MailMicroButton"
    reskinMicroButton(mailIcon, "MailMicroButton", mbf)
    mailIcon:Hide()
    mailIcon:HookScript("OnEnter", mailIconOnEnter)
    mailIcon:HookScript("OnLeave", GameTooltip_Hide)
    mailIcon:SetScript("OnEvent", mailIconOnEvent)
    mailIcon:SetFrameLevel(mbf.cf:GetFrameLevel() + 10)
    RegisterMicroMenuNotificationIcon(mailIcon, function(frame)
        mailIconOnEvent(frame)
    end)
    SetSlotButton("mail", mailIcon)
    tinsert(mbf.notificationIcons, mailIcon)

    -- error icon: shows once GW2 caught an error, with the count, and opens the error log
    local errorIcon = CreateFrame("Button", "Gw2ErrorMicroMenuButton", mbf, "MainMenuBarMicroButton")
    errorIcon.newbieText = nil
    errorIcon.tooltipText = ""
    errorIcon.textureName = "ErrorMicroButton"
    reskinMicroButton(errorIcon, "ErrorMicroButton", mbf)
    errorIcon:Hide()
    errorIcon:HookScript("OnEnter", errorIcon_OnEnter)
    errorIcon:HookScript("OnLeave", GameTooltip_Hide)
    errorIcon:SetScript("OnClick", function() Gw2ErrorLog:Toggle() end)
    errorIcon:SetFrameLevel(mbf.cf:GetFrameLevel() + 10)
    RegisterMicroMenuNotificationIcon(errorIcon)
    SetSlotButton("errors", errorIcon)
    tinsert(mbf.notificationIcons, errorIcon)
    local function RefreshErrorIcon(flash)
        local count = Gw2ErrorLog and #Gw2ErrorLog.log or 0
        local shouldShow = count > 0 and C_CVar.GetCVarBool("scriptErrors")
        if InCombatLockdown() and errorIcon:IsProtected() and shouldShow ~= errorIcon:IsShown() then
            GW.CombatQueue:Queue("GwErrorMicroMenuButton", RefreshErrorIcon, {flash})
            return
        end
        if not shouldShow then
            if errorIcon:IsShown() then
                errorIcon:Hide()
            end
            return
        end
        errorIcon.errorCount = count
        errorIcon.GwNotify:Show()
        errorIcon.GwNotifyText:SetText(count > 9 and count or count .. " ")
        errorIcon.GwNotifyText:Show()
        if not errorIcon:IsShown() then
            errorIcon:Show()
        end
        if flash then
            PlayMicroMenuNotificationFlash(errorIcon)
        end
    end
    EventRegistry:RegisterCallback("GW2_UI.ErrorLogged", function(_, _, isFirst) RefreshErrorIcon(isFirst) end, errorIcon)
    -- the toggle in the settings and /console both change the cvar
    errorIcon:RegisterEvent("CVAR_UPDATE")
    errorIcon:SetScript("OnEvent", function() RefreshErrorIcon(false) end)
    -- errors from before the micro menu existed (the handler starts with the addon)
    RefreshErrorIcon(true)

    if GW.Retail then
        -- workorder icon
        local workOrderIcon = CreateFrame("Button", "Gw2NotificationIconWorkorder", mbf, "MainMenuBarMicroButton")
        workOrderIcon:RegisterEvent("CRAFTINGORDERS_UPDATE_PERSONAL_ORDER_COUNTS")
        workOrderIcon:RegisterEvent("PLAYER_ENTERING_WORLD")
        workOrderIcon.newbieText = nil
        workOrderIcon.tooltipText = ""
        workOrderIcon.textureName = "ProfessionMicroButton"
        reskinMicroButton(workOrderIcon, "ProfessionMicroButton", mbf)
        workOrderIcon:Hide()
        workOrderIcon:HookScript("OnEnter", workOrderIconOnEnter)
        workOrderIcon:HookScript("OnLeave", GameTooltip_Hide)
        workOrderIcon:SetScript("OnEvent", workOrderIconOnEvent)
        workOrderIcon:SetFrameLevel(mbf.cf:GetFrameLevel() + 10)
        RegisterMicroMenuNotificationIcon(workOrderIcon, function(frame)
            workOrderIconOnEvent(frame, "PLAYER_ENTERING_WORLD")
        end)
        SetSlotButton("workorders", workOrderIcon)
        tinsert(mbf.notificationIcons, workOrderIcon)
    end

    LayoutMicroButtons()

    -- blizzard ticket icon
	if MicroMenu and MicroMenu.UpdateHelpTicketButtonAnchor then
        hooksecurefunc(MicroMenu, 'UpdateHelpTicketButtonAnchor', UpdateHelpTicketButtonAnchor)
        UpdateHelpTicketButtonAnchor()
    end
end

local function checkElvUI()
    -- ElvUI re-styles the MicroButton bar even if it is disabled in their options.
    -- We check for that condition here, and force styling fixes if necessary. Or
    -- skip touching it entirely if their MicroButton bar is enabled.
    --
    -- This works as-is because we know ElvUI will load before us. Otherwise we'll
    -- have to get more in-depth with the ACE loading logic.

    -- get the ElvUI addon/ActionBars module from ACE
    if not LibStub then
        return false
    end
    local ace = LibStub("AceAddon-3.0", true)
    if not ace then
        return false
    end
    local elv = ace:GetAddon("ElvUI", true)
    if not elv then
        return false
    end
    local ab = elv:GetModule("ActionBars")
    if not ab then
        return false
    end

    -- check if the ElvUI microbar setting is enabled
    if ab.db.microbar.enabled then
        return true
    end

    -- at this point we know we should own the microbar; fix what ElvUI did to it
    if ElvUI_MicroBar.backdrop then
        ElvUI_MicroBar.backdrop:GwKill()
    end
    ElvUI_MicroBar:GwKill()

    ab.UpdateMicroButtonsParent = GW.NoOp
    ab.UpdateMicroButtons = GW.NoOp
    ab.UpdateMicroButtonTexture = GW.NoOp
    for i = 1, #MICRO_BUTTONS_LOCAL do
        local name = MICRO_BUTTONS_LOCAL[i]
        local btn = _G[name]
        if btn then
            -- remove the backdrop ElvUI adds
            if btn.ClearBackdrop then
                btn:ClearBackdrop()
            end

            -- undo the texture coords ElvUI applies
            local pushed = btn:GetPushedTexture()
            local normal = btn:GetNormalTexture()
            local disabled = btn:GetDisabledTexture()

            if pushed then
                pushed:SetTexCoord(unpack(GW.TexCoords))
            end
            if normal then
                normal:SetTexCoord(unpack(GW.TexCoords))
            end
            if disabled then
                disabled:SetTexCoord(unpack(GW.TexCoords))
            end

            local high = btn:GetHighlightTexture()
            if high then
                high.Show = normal.Show
                high:Show()
            end
        end
    end

    return false
end


local hook_UpdateMicroButtons
local microUpdatePending

local function queueMicroMenuUpdate()
    if InCombatLockdown() then
        GW.CombatQueue:Queue("Update Micromenu", hook_UpdateMicroButtons)
        return
    end
    if microUpdatePending then return end
    microUpdatePending = true

    C_Timer.After(0, function()
        microUpdatePending = nil
        if InCombatLockdown() then
            GW.CombatQueue:Queue("Update Micromenu", hook_UpdateMicroButtons)
            return
        end

        hook_UpdateMicroButtons(true)
    end)
end

hook_UpdateMicroButtons = function(fromDeferredUpdate)
    if GW.isModern and not fromDeferredUpdate then
        queueMicroMenuUpdate()
        return
    end

    if InCombatLockdown() then
        GW.CombatQueue:Queue("Update Micromenu", hook_UpdateMicroButtons)
        return
    end

    local m = GW.Classic and SocialsMicroButton or GuildMicroButton
    if (GW.TBC or GW.Wrath or GW.Mists) and SocialsMicroButton:IsShown() then
        m = SocialsMicroButton
    end
    m:SetDisabledTexture("Interface/AddOns/GW2_UI/textures/icons/microicons/guildmicrobutton-up.png")
    m:SetNormalTexture("Interface/AddOns/GW2_UI/textures/icons/microicons/guildmicrobutton-up.png")
    m:SetPushedTexture("Interface/AddOns/GW2_UI/textures/icons/microicons/guildmicrobutton-up.png")
    m:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/icons/microicons/guildmicrobutton-up.png")

    if MicroButtonPortrait then MicroButtonPortrait:Hide() end

    reskinMicroButtons(Gw2MicroBarFrame.cf)

    -- blizzard re-anchors some of its buttons on every update, put the row back into our order
    LayoutMicroButtons()
end


local function mbf_OnLeave(self)
    if not self:IsMouseOver() and GW.settings.micromenu.fade then
        self:fadeOut()
    end
end


local function LoadMicroMenu()
    if checkElvUI() or not GW.settings.micromenu.enabled or GW.Gamepad.IsInterface() then
        return
    end

    MicroMenuContainer:GwKillEditMode()
    if MicroMenu.BackgroundArt then
        MicroMenu.BackgroundArt:Hide()
    end
    if MicroMenu.BorderArt then
        MicroMenu.BorderArt:Hide()
    end

    -- create our micro button container frame
    local mbf = CreateFrame("Frame", "Gw2MicroBarFrame", UIParent, "GwMicroButtonFrameTmpl")
    UpdateMicroBarOrientation() -- size only, the mover does not exist yet
    local postDragFunction = function()
        -- art and button offset follow the screen position
        UpdateMicroBarOrientation()
        LayoutMicroButtons()
    end
    GW.RegisterMovableFrame(mbf, GW.L["Micro Bar"], "micromenu", "Blizzard,Widgets", nil, {GW.MoverOption.Scale}, nil, postDragFunction)
    mbf:SetPoint("TOPLEFT", mbf.gwMover)
    UpdateMicroBarOrientation() -- now with the position: the art corner follows the screen half

    -- reskin all default (and custom) micro buttons to our styling
    reskinMicroButtons(mbf.cf, true)

    -- re-do anchoring of the micro buttons to our preferred ordering and setup
    -- custom button overrides & behaviors for each button where necessary
    setupMicroButtons(mbf.cf)

    -- setup our notification area
    SetupNotificationArea(mbf)

    if GW.Retail then
        -- event timer icon
        ToggleEventTimerIcon(mbf.cf)
    end

    hooksecurefunc("UpdateMicroButtons", hook_UpdateMicroButtons)

    -- if set to fade micro menu, add fader
    mbf.cf:SetAttribute("shouldFade", GW.settings.micromenu.fade)
    mbf.cf:SetAttribute("fadeTime", 0.15)

    local fo = mbf.cf:CreateAnimationGroup("fadeOut")
    local fi = mbf.cf:CreateAnimationGroup("fadeIn")
    local fadeOut = fo:CreateAnimation("Alpha")
    local fadeIn = fi:CreateAnimation("Alpha")
    fo:SetScript("OnFinished", function(self)
        self:GetParent():SetAlpha(0)
    end)
    fo:SetScript("OnUpdate", function(self)
        if mbf:IsMouseOver() then
            self:Stop()
        end
    end)
    fadeOut:SetStartDelay(0.25)
    fadeOut:SetFromAlpha(1.0)
    fadeOut:SetToAlpha(0.0)
    fadeOut:SetDuration(mbf.cf:GetAttribute("fadeTime"))
    fadeIn:SetFromAlpha(0.0)
    fadeIn:SetToAlpha(1.0)
    fadeIn:SetDuration(mbf.cf:GetAttribute("fadeTime"))
    mbf.cf.fadeOut = function()
        fi:Stop()
        fo:Stop()
        fo:Play()
    end
    mbf.cf.fadeIn = function(self)
        local wasFadingOut = fo:IsPlaying()
        fo:Stop()
        if wasFadingOut or (self:GetAlpha() >= 1 and not fi:IsPlaying()) then
            self:SetAlpha(1)
            return
        end
        self:SetAlpha(1)
        fi:Stop()
        fi:Play()
    end

    mbf:SetFrameRef("cf", mbf.cf)
    for i, icon in ipairs(mbf.notificationIcons or {}) do
        -- AddToAutoHide takes protected frames only; a protected child stands in for the icon and follows its visibility
        local proxy = CreateFrame("Frame", nil, icon, "SecureFrameTemplate")
        proxy:SetAllPoints()
        mbf:SetFrameRef("notificationIcon" .. i, proxy)
    end
    mbf:SetAttribute("numNotificationIcons", #(mbf.notificationIcons or {}))

    mbf:SetAttribute("_onenter", [=[
        local cf = self:GetFrameRef("cf")
        local shouldFade = cf:GetAttribute("shouldFade")
        if not shouldFade then
            return
        end
        cf:UnregisterAutoHide()
        cf:Show()
        cf:CallMethod("fadeIn", cf)
        cf:RegisterAutoHide(cf:GetAttribute("fadeTime") + 0.25)
        -- the notification icons hang next to the container, hovering them keeps the bar shown
        for i = 1, self:GetAttribute("numNotificationIcons") or 0 do
            local icon = self:GetFrameRef("notificationIcon" .. i)
            if icon then
                cf:AddToAutoHide(icon)
            end
        end
    ]=])
    mbf.cf:HookScript("OnLeave", mbf_OnLeave)
    mbf.cf:SetShown(not GW.settings.micromenu.fade)

    if GW.isModern then
        -- fix alert positions and hide the micromenu bar
        MicroButtonAndBagsBar:SetAlpha(0)
        MicroButtonAndBagsBar:EnableMouse(false)
    end
end
GW.LoadMicroMenu = LoadMicroMenu
