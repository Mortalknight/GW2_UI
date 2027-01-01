---@class GW2
local GW = select(2, ...)

local RING_TEXTURE = "Interface/AddOns/GW2_UI/textures/uistuff/gcd-ring.png"
local EXPLORATION_CATEGORY = 97
local CRITERIA_TYPE_EXPLORE_AREA = 43
local MAX_TOOLTIP_AREAS = 12

-- era and tbc have no achievements, forever has none for some zones: there the uncovered map overlays
-- count, against the number each zone has (WorldMapOverlay per uiMap, tbc anniversary; era has two less in Dustwallow Marsh and Silithus)
local OVERLAY_COUNTS = (GW.Classic or GW.TBC or GW.Forever) and {
    [1411] = 11, [1412] = 14, [1413] = 25, [1416] = 15, [1417] = 16, [1418] = 14, [1419] = 9, [1420] = 16,
    [1421] = 15, [1422] = 13, [1423] = 22, [1424] = 12, [1425] = 14, [1426] = 18, [1427] = 7, [1428] = 10,
    [1429] = 12, [1430] = 3, [1431] = 13, [1432] = 11, [1433] = 11, [1434] = 27, [1435] = 11, [1436] = 14,
    [1437] = 15, [1438] = 11, [1439] = 9, [1440] = 18, [1441] = 9, [1442] = 11, [1443] = 15, [1444] = 16,
    [1445] = GW.Classic and 7 or 9, [1446] = 20, [1447] = 19, [1448] = 12, [1449] = 7, [1450] = 1,
    [1451] = GW.Classic and 7 or 9, [1452] = 13,
    [1941] = 28, [1942] = 18, [1943] = 22, [1944] = 25, [1946] = 25, [1948] = 24, [1949] = 30, [1950] = 28,
    [1951] = 20, [1952] = 37, [1953] = 24, [1957] = 7,
}

local PANEL_WIDTH = 230
local ROW_GAP = 8

local panel
local explorationAchievements
local zoneAchievement = {}

local function IsInCategory(categoryID, rootID)
    while categoryID and categoryID > 0 do
        if categoryID == rootID then
            return true
        end
        categoryID = select(2, GetCategoryInfo(categoryID))
    end
    return false
end

-- the "explore <zone>" achievements, the treasure and rare ones of the same category have other criteria;
-- forever files them outside of exploration, elsewhere only that category is scanned to keep it cheap
local function CollectExplorationAchievements()
    explorationAchievements = {}
    for _, categoryID in ipairs(GetCategoryList()) do
        if GW.Forever or IsInCategory(categoryID, EXPLORATION_CATEGORY) then
            local categoryName = GetCategoryInfo(categoryID)
            for i = 1, GetCategoryNumAchievements(categoryID, true) do
                local id, name = GetAchievementInfo(categoryID, i)
                if id and GetAchievementNumCriteria(id) > 0 and select(2, GetAchievementCriteriaInfo(id, 1)) == CRITERIA_TYPE_EXPLORE_AREA then
                    tinsert(explorationAchievements, {id = id, name = strlower(name), categoryName = categoryName})
                end
            end
        end
    end
end

-- the achievement carries the zone name; Nagrand and Shadowmoon Valley exist twice, there the
-- category named like the continent decides, otherwise the newest achievement
local function GetZoneAchievement(zoneID, continentName)
    if zoneAchievement[zoneID] == nil then
        if not explorationAchievements then
            CollectExplorationAchievements()
        end

        local zoneName = strlower(C_Map.GetMapInfo(zoneID).name)
        local best
        for _, achievement in ipairs(explorationAchievements) do
            if achievement.name:find(zoneName, 1, true) then
                if achievement.categoryName == continentName then
                    best = achievement
                    break
                elseif not best or achievement.id > best.id then
                    best = achievement
                end
            end
        end
        zoneAchievement[zoneID] = best and best.id or false
    end
    return zoneAchievement[zoneID]
end

local function GetExplored(achievementID)
    local numCriteria = GetAchievementNumCriteria(achievementID)
    local explored = 0
    for i = 1, numCriteria do
        if select(3, GetAchievementCriteriaInfo(achievementID, i)) then
            explored = explored + 1
        end
    end
    return explored, numCriteria
end

local PROGRESS_CACHE_SECONDS = 10
local HOVER_CHECK_INTERVAL = 0.05
local progressCache = {}

local function ComputeZoneProgress(zoneID, continentName)
    local achievementID = not (GW.Classic or GW.TBC) and GetZoneAchievement(zoneID, continentName)
    if achievementID then
        local explored, total = GetExplored(achievementID)
        return explored, total, achievementID
    end

    local total = OVERLAY_COUNTS and OVERLAY_COUNTS[zoneID]
    if total then
        local explored = C_MapExplorationInfo.GetExploredMapTextures(zoneID)
        return math.min(explored and #explored or 0, total), total
    end
end

local function GetZoneProgress(zoneID, continentName)
    local now = GetTime()
    local cached = progressCache[zoneID]
    if not cached or now - cached.time > PROGRESS_CACHE_SECONDS then
        cached = {time = now}
        cached.explored, cached.total, cached.achievementID = ComputeZoneProgress(zoneID, continentName)
        progressCache[zoneID] = cached
    end
    return cached.explored, cached.total, cached.achievementID
end

local function GetParentOfType(mapInfo, mapType)
    while mapInfo and mapInfo.mapType > mapType do
        mapInfo = C_Map.GetMapInfo(mapInfo.parentMapID)
    end
    return mapInfo and mapInfo.mapType == mapType and mapInfo or nil
end

-- the zone a map belongs to with its explored and all areas, counted new
function GW.GetMapExploration(mapID)
    local zone = mapID and GetParentOfType(C_Map.GetMapInfo(mapID), Enum.UIMapType.Zone)
    if not zone then return end
    local continent = GetParentOfType(zone, Enum.UIMapType.Continent)
    progressCache[zone.mapID] = nil
    return zone, GetZoneProgress(zone.mapID, continent and continent.name)
end

-- KAF's own world map button: it knows the achievement objects of the shown map and opens its category
local function GetKafMapButton()
    local buttons = LibStub and LibStub("Krowi_WorldMapButtons-1.4", true)
    for _, button in ipairs(buttons and buttons.Buttons or {}) do
        if KrowiAF_WorldMapButtonMixin and button.OnClick == KrowiAF_WorldMapButtonMixin.OnClick then
            return button
        end
    end
end

-- after a refresh the button holds KAF's achievements of the shown map, with faction, PvP and whether
-- they can still be earned; turned off in KAF it has none
local function GetKafAchievements()
    local button = GetKafMapButton()
    if not button then return end
    button:Refresh()
    return button:IsShown() and button.Achievements
end

-- earned and all achievements of a zone after KAF, the missing ones for the tooltip; achievements of the
-- other faction and those that can no longer or not yet be earned only count when they are earned
local function GetZoneAchievements()
    local list = GetKafAchievements()
    if not list then return end

    local includePvP = GW.settings.worldmap.explorationAchievementsPvP
    local playerFaction = KrowiAF.Enum and KrowiAF.Enum.Faction and KrowiAF.Enum.Faction[(UnitFactionGroup("player"))]
    local earned, total, missing = 0, 0, {}
    for _, achievement in ipairs(list) do
        local _, name, _, completed = GetAchievementInfo(achievement.Id)
        local counts = name ~= nil and (includePvP or not achievement.IsPvP)
        if counts and not completed then
            local state = achievement.GetObtainableState and achievement:GetObtainableState()
            counts = (not achievement.Faction or achievement.Faction == playerFaction) and state ~= "Past" and state ~= "Future"
        end
        if counts then
            total = total + 1
            if completed then
                earned = earned + 1
            else
                missing[#missing + 1] = name
            end
        end
    end
    if total > 0 then
        return earned, total, missing
    end
end

-- KAF's own world map button opens its "selected zone" category with its filters; ours just clicks it
local function OpenKafZoneCategory()
    local button = GetKafMapButton()
    if button then
        button:Refresh()
        button:Click()
    end
end

-- the rings are our own frames on the map canvas: blizzards pin system (AcquirePin) and SetMapID write the
-- canvas state, from our code every later map change runs as GW2_UI and the quest pins get blocked in combat.
-- They take no mouse at all, so the map keeps its clicks and the zone highlight; the watcher shows the tooltip
local overlay
local pins = {}

local function ShowPinTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(C_Map.GetMapInfo(self.zoneID).name, GW.Colors.SkinColors.QuestGold:GetRGB())
    if self.achievementID then
        GameTooltip:AddDoubleLine(select(2, GetAchievementInfo(self.achievementID)), self.explored .. "/" .. self.total, 1, 1, 1, 1, 1, 1)
        local shown = 0
        for i = 1, self.total do
            local name, _, completed = GetAchievementCriteriaInfo(self.achievementID, i)
            if not completed then
                shown = shown + 1
                if shown > MAX_TOOLTIP_AREAS then
                    GameTooltip:AddLine("...", GW.Colors.SkinColors.Disabled:GetRGB())
                    break
                end
                GameTooltip:AddLine(name, GW.Colors.SkinColors.Disabled:GetRGB())
            end
        end
    else
        GameTooltip:AddDoubleLine(GW.L["Explored Areas"], self.explored .. "/" .. self.total, 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function HidePinTooltip(self)
    if GameTooltip:IsOwned(self) then
        GameTooltip:Hide()
    end
end

local function CreateExplorationPin()
    local pin = CreateFrame("Frame", nil, overlay)
    pin:SetSize(40, 40)
    pin:SetScript("OnHide", HidePinTooltip)

    pin.bg = pin:CreateTexture(nil, "BACKGROUND")
    pin.bg:SetPoint("TOPLEFT", 3, -3)
    pin.bg:SetPoint("BOTTOMRIGHT", -3, 3)
    pin.bg:SetColorTexture(GW.Colors.SkinColors.MapBadge:GetRGBA())
    pin.mask = pin:CreateMaskTexture()
    pin.mask:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    pin.mask:SetAllPoints(pin.bg)
    pin.bg:AddMaskTexture(pin.mask)

    pin.track = pin:CreateTexture(nil, "BORDER")
    pin.track:SetAllPoints()
    pin.track:SetTexture(RING_TEXTURE)
    pin.track:SetVertexColor(GW.Colors.SkinColors.StatusBarTrack:GetRGBA())

    pin.ring = CreateFrame("Cooldown", nil, pin, "CooldownFrameTemplate")
    pin.ring:SetAllPoints()
    pin.ring:SetSwipeTexture(RING_TEXTURE, GW.Colors.Accent:GetRGBA())
    pin.ring:SetUseCircularEdge(true)
    pin.ring:SetDrawEdge(false)
    pin.ring:SetDrawBling(false)
    pin.ring:SetHideCountdownNumbers(true)

    pin.text = pin:CreateFontString(nil, "OVERLAY")
    pin.text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "OUTLINE")
    pin.text:SetPoint("CENTER", pin.ring)
    return pin
end

local function SetupExplorationPin(pin, zoneID, achievementID, explored, total, x, y)
    pin.zoneID = zoneID
    pin.achievementID = achievementID
    pin.explored, pin.total = explored, total
    pin.x, pin.y = x, y

    local progress = explored / total
    pin.text:SetText(math.floor(progress * 100) .. "%")
    -- the swipe draws what is left of a cooldown, so the remaining time is the explored part
    pin.ring:SetCooldown(GetTime() - (1 - progress) * 100, 100)
    pin.ring:Pause()
    -- hidden until the mouse is over its zone, so the icons under it stay usable
    pin:Hide()
end

-- the canvas scales with the zoom, the rings keep their size on screen
local function PlaceExplorationPins()
    local width, height = overlay:GetSize()
    local scale = WorldMapFrame.ScrollContainer:GetCanvasScale() or 1
    for _, pin in ipairs(pins) do
        if pin.zoneID then
            pin:SetScale(1 / scale)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", overlay, "TOPLEFT", pin.x * width * scale, -pin.y * height * scale)
        end
    end
end

---------- the completion panel on the world map ----------

local LINE_HEIGHT = 14
local ICON_EXPLORATION = "Interface/AddOns/GW2_UI/textures/icons/questlogmicrobutton-up.png"
local ICON_ACHIEVEMENTS = "Interface/AddOns/GW2_UI/textures/icons/achievementmicrobutton-up.png"

-- a small icon, the label and the value on the right
local function CreateLine(row, index)
    local line = CreateFrame("Frame", nil, row)
    line:SetHeight(LINE_HEIGHT)
    line:SetPoint("TOPLEFT", 32, -18 - (index - 1) * LINE_HEIGHT)
    line:SetPoint("TOPRIGHT", -4, -18 - (index - 1) * LINE_HEIGHT)

    line.icon = line:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(12, 12)
    line.icon:SetPoint("LEFT")

    line.value = line:CreateFontString(nil, "OVERLAY")
    line.value:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "OUTLINE")
    line.value:SetPoint("RIGHT")

    line.label = line:CreateFontString(nil, "OVERLAY")
    line.label:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "OUTLINE")
    line.label:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    line.label:SetPoint("LEFT", line.icon, "RIGHT", 4, 0)
    line.label:SetPoint("RIGHT", line.value, "LEFT", -4, 0)
    line.label:SetJustifyH("LEFT")
    line.label:SetWordWrap(false)

    return line
end

-- the zone and its continent, in the look of the event tracker rows and in the accent color of the client
local function CreateRow(parent, icon)
    local row = CreateFrame("Frame", nil, parent)
    row:SetWidth(PANEL_WIDTH)

    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetTexture("Interface/AddOns/GW2_UI/textures/party/manage-group-bg.png")
    row.background:SetAllPoints()

    row.shine = row:CreateTexture(nil, "BORDER")
    row.shine:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
    row.shine:SetAllPoints()
    row.shine:SetVertexColor(GW.Colors.Accent.r, GW.Colors.Accent.g, GW.Colors.Accent.b, 0.15)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetTexture(icon)
    row.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("TOPLEFT", 3, -6)
    row.iconBorder = row:CreateTexture(nil, "OVERLAY")
    row.iconBorder:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png")
    row.iconBorder:SetAllPoints(row.icon)

    row.percent = row:CreateFontString(nil, "OVERLAY")
    row.percent:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "OUTLINE")
    row.percent:SetTextColor(GW.Colors.FallbackWhite:GetRGB())

    row.name = row:CreateFontString(nil, "OVERLAY")
    row.name:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Small, "OUTLINE")
    row.name:SetPoint("TOPLEFT", 32, -4)
    row.name:SetPoint("TOPRIGHT", row.percent, "TOPLEFT", -4, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.lines = {CreateLine(row, 1), CreateLine(row, 2)}

    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
    row.bar:SetStatusBarColor(GW.Colors.Accent:GetRGB())
    row.bar:SetPoint("BOTTOMLEFT", 32, 4)
    row.bar:SetPoint("BOTTOMRIGHT", -4, 4)
    row.bar:SetHeight(2)
    row.bar.bg = row.bar:CreateTexture(nil, "BACKGROUND")
    row.bar.bg:SetAllPoints()
    row.bar.bg:SetColorTexture(GW.Colors.SkinColors.StatusBarTrack:GetRGBA())

    row.separator = parent:CreateTexture(nil, "ARTWORK")
    row.separator:SetHeight(1)
    row.separator:SetColorTexture(GW.Colors.SkinColors.HeaderBorder:GetRGBA())

    return row
end

-- lines: {icon, label, value} each, the row grows with them
local function SetRow(row, title, explored, total, lines)
    row.name:SetText(title)
    row.percent:SetText(math.floor(explored / total * 100) .. "%")
    row.bar:SetMinMaxValues(0, total)
    row.bar:SetValue(explored)
    for i, line in ipairs(row.lines) do
        local data = lines[i]
        line:SetShown(data ~= nil)
        if data then
            line.icon:SetTexture(data[1])
            line.label:SetText(data[2])
            line.value:SetText(data[3])
        end
    end
    row:SetHeight(28 + #lines * LINE_HEIGHT)
end

-- the rows with data from top to bottom; collapsed only the first one stays
local function LayoutPanel()
    local settings = GW.settings.worldmap
    local collapsed = settings.explorationPanelCollapsed
    local hasMore = panel.zone.hasData
    local shown = {}
    for _, row in ipairs({panel.zone, panel.continent}) do
        row:Hide()
        row.separator:Hide()
        if row.hasData and not (collapsed and #shown > 0) then
            shown[#shown + 1] = row
        end
    end

    local height, previous = 0, nil
    for _, row in ipairs(shown) do
        row:ClearAllPoints()
        if previous then
            row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -ROW_GAP)
            row.separator:SetPoint("LEFT", previous, "BOTTOMLEFT", 0, -ROW_GAP / 2)
            row.separator:SetPoint("RIGHT", previous, "BOTTOMRIGHT", 0, -ROW_GAP / 2)
            row.separator:Show()
            height = height + ROW_GAP
        else
            row:SetPoint("TOPLEFT")
        end
        -- with the arrow every percent makes room for it, so they stay in one column
        row.percent:ClearAllPoints()
        row.percent:SetPoint("TOPRIGHT", hasMore and -20 or -4, -4)
        row:Show()
        height = height + row:GetHeight()
        previous = row
    end
    panel:SetHeight(height)

    panel.toggle:SetShown(hasMore)
    panel.toggle:ClearAllPoints()
    panel.toggle:SetPoint("TOPRIGHT", shown[1], "TOPRIGHT", -4, -4)
    panel.toggle:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/" .. (collapsed and "arrowdown_up" or "arrowup_up") .. ".png")

    -- other addons use the corners of the map too, so the corner and the distance from it are settings;
    -- the distance counts into the map from any corner
    local corner = settings.explorationPanelPosition
    panel:ClearAllPoints()
    panel:SetPoint(corner, WorldMapFrame.ScrollContainer, corner, corner:find("LEFT") and settings.explorationPanelOffsetX or -settings.explorationPanelOffsetX, corner:find("TOP") and -settings.explorationPanelOffsetY or settings.explorationPanelOffsetY)
end

local function CreatePanel()
    panel = CreateFrame("Frame", nil, WorldMapFrame)
    panel:SetFrameStrata(WorldMapFrame.BorderFrame:GetFrameStrata())
    panel:SetFrameLevel(WorldMapFrame.BorderFrame:GetFrameLevel() + 2)
    panel:SetWidth(PANEL_WIDTH)
    -- the row art fades out to the right, the event tracker has its dark bar under it, we our backdrop
    panel:GwCreateBackdrop(GW.BackdropTemplates.Default, true, 4, 4)

    panel.zone = CreateRow(panel, "Interface/Icons/INV_Misc_Map_01")
    panel.continent = CreateRow(panel, "Interface/Icons/INV_Misc_Map02")
    panel.continent.hasData = true

    -- the achievements line of the zone after KAF: the missing ones as tooltip, a click opens them in KAF;
    -- it is the first line where there is nothing to explore, like in a city
    for _, achievements in ipairs(panel.zone.lines) do
        achievements:EnableMouse(true)
        achievements:SetScript("OnEnter", function(self)
            if not self.missing then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ACHIEVEMENTS, GW.Colors.SkinColors.QuestGold:GetRGB())
            for i, name in ipairs(self.missing) do
                if i > MAX_TOOLTIP_AREAS then
                    GameTooltip:AddLine("...", GW.Colors.SkinColors.Disabled:GetRGB())
                    break
                end
                GameTooltip:AddLine(name, GW.Colors.SkinColors.Disabled:GetRGB())
            end
            GameTooltip:Show()
        end)
        achievements:SetScript("OnLeave", GameTooltip_Hide)
        achievements:SetScript("OnMouseUp", function(self)
            if self.missing then
                OpenKafZoneCategory()
            end
        end)
    end

    panel.toggle = CreateFrame("Button", nil, panel)
    panel.toggle:SetSize(14, 14)
    panel.toggle:SetFrameLevel(panel:GetFrameLevel() + 5)
    panel.toggle:SetScript("OnClick", function()
        GW.settings.worldmap.explorationPanelCollapsed = not GW.settings.worldmap.explorationPanelCollapsed
        LayoutPanel()
    end)
end

-- the shown zone and its continent; the zone row only on a zone map
local function UpdatePanel(mapInfo)
    local continent = GetParentOfType(mapInfo, Enum.UIMapType.Continent)
    if not continent then
        if panel then panel:Hide() end
        return
    end

    local exploredSum, totalSum, zonesDone, zonesCount = 0, 0, 0, 0
    for _, zone in ipairs(C_Map.GetMapChildrenInfo(continent.mapID, Enum.UIMapType.Zone) or {}) do
        local explored, total = GetZoneProgress(zone.mapID, continent.name)
        if explored then
            exploredSum, totalSum, zonesCount = exploredSum + explored, totalSum + total, zonesCount + 1
            if explored >= total then
                zonesDone = zonesDone + 1
            end
        end
    end
    if totalSum == 0 then
        if panel then panel:Hide() end
        return
    end

    if not panel then
        CreatePanel()
    end

    local explored, total, earned, all, missing
    if mapInfo.mapType == Enum.UIMapType.Zone then
        explored, total = GetZoneProgress(mapInfo.mapID, continent.name)
    end
    if mapInfo.mapType > Enum.UIMapType.Continent and GetAchievementInfo then
        earned, all, missing = GetZoneAchievements()
    end
    panel.zone.hasData = explored ~= nil or earned ~= nil
    if panel.zone.hasData then
        local lines = {}
        if explored then
            lines[#lines + 1] = {ICON_EXPLORATION, GW.L["Explored Areas"], explored .. "/" .. total}
        end
        if earned then
            lines[#lines + 1] = {ICON_ACHIEVEMENTS, ACHIEVEMENTS, earned .. "/" .. all}
        end
        for i, line in ipairs(panel.zone.lines) do
            line.missing = (earned and i == #lines) and missing or nil
        end
        -- like the completion of guild wars 2, every area and achievement counts the same
        SetRow(panel.zone, mapInfo.name, (explored or 0) + (earned or 0), (total or 0) + (all or 0), lines)
    end
    SetRow(panel.continent, continent.name, exploredSum, totalSum, {{ICON_EXPLORATION, GW.L["Zones Completed"], zonesDone .. "/" .. zonesCount}})

    LayoutPanel()
    panel:Show()
end

-- the zone under the mouse shows its ring; while the mouse is on that ring it stays, even where
-- the middle of an odd shaped zone lies in another one
local function UpdateHoveredZone(watcher, elapsed)
    watcher.sinceCheck = (watcher.sinceCheck or 0) + elapsed
    if watcher.sinceCheck < HOVER_CHECK_INTERVAL then return end
    watcher.sinceCheck = 0

    local map, shownPin = WorldMapFrame, watcher.shownPin
    if shownPin then
        local isOver = shownPin:IsMouseOver()
        -- an icon on the ring takes the mouse from the map and shows its own tooltip
        if not isOver or not map.ScrollContainer:IsMouseMotionFocus() then
            HidePinTooltip(shownPin)
        elseif not GameTooltip:IsOwned(shownPin) then
            ShowPinTooltip(shownPin)
        end
        if isOver then return end
    end

    local zoneID
    if map.ScrollContainer:IsMouseOver() then
        local x, y = map:GetNormalizedCursorPosition()
        local info = x and C_Map.GetMapInfoAtPosition(map:GetMapID(), x, y)
        zoneID = info and info.mapID
    end
    if zoneID == watcher.zoneID then return end

    watcher.zoneID = zoneID
    watcher.shownPin = nil
    for _, pin in ipairs(pins) do
        local hovered = pin.zoneID ~= nil and pin.zoneID == zoneID
        pin:SetShown(hovered)
        if hovered then
            watcher.shownPin = pin
        end
    end
end

local function RefreshExplorationPins()
    for _, pin in ipairs(pins) do
        pin.zoneID = nil
        pin:Hide()
    end
    if not GW.settings.worldmap.explorationProgress or not WorldMapFrame:IsShown() then
        if panel then panel:Hide() end
        overlay.watcher:SetScript("OnUpdate", nil)
        return
    end

    local mapID = WorldMapFrame:GetMapID()
    local mapInfo = mapID and C_Map.GetMapInfo(mapID)
    UpdatePanel(mapInfo)
    overlay.watcher.zoneID, overlay.watcher.shownPin = nil, nil
    local isContinent = mapInfo and mapInfo.mapType == Enum.UIMapType.Continent
    overlay.watcher:SetScript("OnUpdate", isContinent and UpdateHoveredZone or nil)
    if not isContinent then return end

    local index = 0
    for _, zone in ipairs(C_Map.GetMapChildrenInfo(mapID, Enum.UIMapType.Zone) or {}) do
        local explored, total, achievementID = GetZoneProgress(zone.mapID, mapInfo.name)
        if explored and explored < total then
            local minX, maxX, minY, maxY = C_Map.GetMapRectOnMap(zone.mapID, mapID)
            if minX then
                index = index + 1
                pins[index] = pins[index] or CreateExplorationPin()
                SetupExplorationPin(pins[index], zone.mapID, achievementID, explored, total, (minX + maxX) / 2, (minY + maxY) / 2)
            end
        end
    end
    PlaceExplorationPins()
end

function GW.UpdateExplorationMapPins()
    if not overlay then
        if not GW.settings.worldmap.explorationProgress then return end
        -- the canvas exists once the world map is loaded, not yet when this file runs
        overlay = CreateFrame("Frame", nil, WorldMapFrame.ScrollContainer.Child)
        overlay:SetAllPoints()
        -- above the explored map art and the trail, below blizzards icons
        overlay:SetFrameLevel(WorldMapFrame:GetPinFrameLevelsManager():GetValidFrameLevel("PIN_FRAME_LEVEL_MAP_HIGHLIGHT") + 2)
        -- a child of the map, so it only runs while the map is open
        overlay.watcher = CreateFrame("Frame", nil, WorldMapFrame)
        hooksecurefunc(WorldMapFrame, "OnMapChanged", RefreshExplorationPins)
        hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", PlaceExplorationPins)
        WorldMapFrame:HookScript("OnShow", RefreshExplorationPins)
    end
    RefreshExplorationPins()
end
