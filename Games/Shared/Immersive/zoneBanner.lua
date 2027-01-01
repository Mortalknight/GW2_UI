---@class GW2
local GW = select(2, ...)
local L = GW.L

local HOLD_TIME, COMPLETE_HOLD_TIME = 3.5, 6
local FADE_TIME = 0.6
local SEPARATOR = "  ·  "
local ZONE_EVENTS = {"ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA"}
local PVP_TEXTS = {
    sanctuary = SANCTUARY_TERRITORY,
    contested = CONTESTED_TERRITORY,
    arena = FREE_FOR_ALL_TERRITORY,
    combat = COMBAT_ZONE,
}
-- only retail and mists know the levels of their zones
local ZONE_LEVELS = {
    [1411] = "1-10", [1412] = "1-10", [1413] = "10-25", [1416] = "30-40", [1417] = "30-40", [1418] = "35-45", [1419] = "45-55",
    [1420] = "1-10", [1421] = "10-20", [1422] = "50-58", [1423] = "53-60", [1424] = "20-30", [1425] = "40-50", [1426] = "1-10",
    [1427] = "43-50", [1428] = "50-58", [1429] = "1-10", [1430] = "55-60", [1431] = "18-30", [1432] = "10-20", [1433] = "15-25",
    [1434] = "30-45", [1435] = "35-45", [1436] = "10-20", [1437] = "20-30", [1438] = "1-10", [1439] = "10-20", [1440] = "18-30",
    [1441] = "25-35", [1442] = "15-27", [1443] = "30-40", [1444] = "40-50", [1445] = "35-45", [1446] = "40-50", [1447] = "45-55",
    [1448] = "48-55", [1449] = "48-55", [1451] = "55-60", [1452] = "55-60",
    [2521] = "1-12", [2548] = "35-45",
    [1941] = "1-10", [1942] = "10-20", [1943] = "1-10", [1944] = "58-63", [1946] = "60-64", [1948] = "67-70", [1949] = "65-68",
    [1950] = "10-20", [1951] = "64-67", [1952] = "62-65", [1953] = "67-70", [1957] = "70",
    [114] = "68-72", [115] = "71-74", [116] = "73-75", [117] = "68-72", [118] = "77-80", [119] = "76-78", [120] = "77-80",
    [121] = "74-77", [123] = "77-80", [127] = "77-80", [170] = "80",
}

local banner
local lastZone, lastSubZone
local knownAreas = {}

-- blizzards level up and event toasts use the same place
local function IsToasting()
    return EventToastManagerFrame and EventToastManagerFrame:IsCurrentlyToasting() or LevelUpDisplay and LevelUpDisplay:IsShown()
end

local function ShowBanner(title, details, color, isSubZone, isComplete)
    local holdTime = isComplete and COMPLETE_HOLD_TIME or HOLD_TIME
    banner.title:SetText(title)
    banner.title:SetTextColor(color:GetRGB())
    banner.title:SetTextScale(isSubZone and 0.7 or 1)
    banner.details:SetText(details)
    banner.isSubZone = isSubZone
    banner.holdEnd = GetTime() + holdTime
    banner.fadeOut:SetStartDelay(holdTime)
    banner.flare:SetShown(isComplete == true)
    banner:Show()
    if isComplete then
        banner.flare.animationGroup:Play()
    end
    banner.animation:Stop()
    banner.animation:Play()
end

local function ShowZoneComplete(name)
    ShowBanner(name, L["Zone fully explored"], GW.Colors.SkinColors.QuestGold, false, true)
end

-- the zone map the player is on with its explored and all areas, a dungeon would count the zone around it
local function GetExploration()
    if not IsInInstance() then
        return GW.GetMapExploration(C_Map.GetBestMapForUnit("player"))
    end
end

local function GetZoneLevels(mapID)
    local minLevel, maxLevel = C_Map.GetMapLevels(mapID)
    if maxLevel and maxLevel > 0 then
        return minLevel == maxLevel and maxLevel or minLevel .. "-" .. maxLevel
    end
    return ZONE_LEVELS[mapID]
end

local function GetZoneDetails(subZone, pvpType, faction, map, explored, total)
    local details = {}
    if subZone ~= "" then
        tinsert(details, subZone)
    end
    local levels = map and GetZoneLevels(map.mapID)
    if levels then
        tinsert(details, LEVEL .. " " .. levels)
    end
    local pvpText = PVP_TEXTS[pvpType] or (faction and faction ~= "" and FACTION_CONTROLLED_TERRITORY:format(faction))
    if pvpText then
        tinsert(details, (pvpText:gsub("[()]", "")))
    end
    if explored and explored < total then
        tinsert(details, L["Explored Areas"] .. " " .. explored .. "/" .. total)
    end
    return table.concat(details, SEPARATOR)
end

local function UpdateZone()
    local zone, subZone = GetZoneText(), GetSubZoneText()
    local isNewZone = zone ~= lastZone
    if not isNewZone and subZone == lastSubZone then return end
    lastZone, lastSubZone = zone, subZone

    local map, explored, total = GetExploration()
    if explored then
        knownAreas[map.mapID] = knownAreas[map.mapID] or explored
    end

    if IsToasting() then return end

    local pvpType, _, faction = C_PvP.GetZonePVPInfo()
    local color = GW.ZoneColors[pvpType] or GW.Colors.TextColors.LightHeader
    local details = GetZoneDetails(subZone, pvpType, faction, map, explored, total)
    if isNewZone then
        ShowBanner(zone, details, color)
    elseif banner.isSubZone or not banner:IsShown() or GetTime() > banner.holdEnd then
        if subZone ~= "" then
            ShowBanner(subZone, "", color, true)
        end
    elseif not banner.flare:IsShown() then
        banner.details:SetText(details)
    end
end

-- without it the first sub zone after a login or reload would count as a new zone
local function RememberZone()
    lastZone, lastSubZone = GetZoneText(), GetSubZoneText()
end

local function UpdateExploredAreas()
    if IsToasting() then
        C_Timer.After(1, UpdateExploredAreas)
        return
    end
    local map, explored, total = GetExploration()
    if not explored then return end
    local known = knownAreas[map.mapID]
    knownAreas[map.mapID] = explored
    if known and known < total and explored >= total then
        ShowZoneComplete(map.name)
    end
end

-- the map and the achievements follow shortly after the events
local function OnEvent(_, event)
    if event == "MAP_EXPLORATION_UPDATED" or event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(1, UpdateExploredAreas)
    else
        C_Timer.After(0.2, UpdateZone)
    end
end

local function CreateAlpha(group, order, from, to)
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetFromAlpha(from)
    alpha:SetToAlpha(to)
    alpha:SetDuration(FADE_TIME)
    alpha:SetOrder(order)
    return alpha
end

local function CreateBanner()
    banner = CreateFrame("Frame", "GwZoneBanner", UIParent)
    banner:SetSize(600, 80)
    banner:SetFrameStrata("LOW")
    banner:SetFrameLevel(5)
    banner:Hide()
    banner:SetScript("OnEvent", OnEvent)

    banner.title = banner:CreateFontString(nil, "OVERLAY")
    banner.title:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader, "SHADOW", 18)
    banner.title:SetPoint("BOTTOM", banner, "CENTER", 0, 2)

    banner.line = banner:CreateTexture(nil, "ARTWORK")
    banner.line:SetTexture("Interface/AddOns/GW2_UI/textures/hud/levelreward-sep.png")
    banner.line:SetSize(450, 2)
    banner.line:SetPoint("CENTER")

    banner.details = banner:CreateFontString(nil, "OVERLAY")
    banner.details:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Header, "SHADOW")
    banner.details:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    banner.details:SetPoint("TOP", banner, "CENTER", 0, -8)

    banner.flare = CreateFrame("Frame", nil, banner)
    banner.flare:SetSize(1, 1)
    banner.flare:SetPoint("CENTER", banner.title)
    banner.flare:SetScale(2)
    banner.flare:SetAlpha(0.4)
    banner.flare:SetFrameLevel(4)
    GW.AddFlareAnimationToObject(banner, banner.flare)

    banner.animation = banner:CreateAnimationGroup()
    CreateAlpha(banner.animation, 1, 0, 1)
    local grow = banner.animation:CreateAnimation("Scale")
    grow:SetTarget(banner.line)
    grow:SetScaleFrom(0.01, 1)
    grow:SetScaleTo(1, 1)
    grow:SetDuration(FADE_TIME)
    grow:SetSmoothing("OUT")
    grow:SetOrder(1)
    banner.fadeOut = CreateAlpha(banner.animation, 2, 1, 0)
    banner.animation:SetScript("OnFinished", function() banner:Hide() end)

    GW.RegisterMovableFrame(banner, L["Zone Name"], "zoneBanner", nil, nil, {GW.MoverOption.Scale})
    banner:ClearAllPoints()
    banner:SetPoint("CENTER", banner.gwMover)

    -- blizzard hides its zone text when something more important takes the place
    hooksecurefunc(ZoneTextFrame, "Hide", function() banner:Hide() end)
end

function GW.UpdateZoneBanner()
    local enabled = GW.settings.zoneBanner.enabled
    if not banner then
        if not enabled then return end
        CreateBanner()
    end

    GW.ToggleMover(banner.gwMover, enabled)
    for _, event in ipairs(ZONE_EVENTS) do
        if enabled then
            banner:RegisterEvent(event)
            ZoneTextFrame:UnregisterEvent(event)
        else
            banner:UnregisterEvent(event)
            ZoneTextFrame:RegisterEvent(event)
        end
    end
    if enabled then
        banner:RegisterEvent("MAP_EXPLORATION_UPDATED")
        banner:RegisterEvent("PLAYER_ENTERING_WORLD")
        ZoneTextFrame:Hide()
        SubZoneTextFrame:Hide()
        C_Timer.After(1, RememberZone)
    else
        banner:UnregisterEvent("MAP_EXPLORATION_UPDATED")
        banner:UnregisterEvent("PLAYER_ENTERING_WORLD")
        banner:Hide()
    end
end

function GW.PreviewZoneBanner()
    if not banner then
        CreateBanner()
        GW.ToggleMover(banner.gwMover, false)
    end
    ShowZoneComplete(GetZoneText())
end
