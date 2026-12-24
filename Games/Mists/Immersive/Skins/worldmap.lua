---@class GW2
local GW = select(2, ...)

local function worldMapSkin()
    if not GW.settings.skins.worldmap.enabled then return end
    WorldMapFrame:GwStripTextures()
    WorldMapFrame.BlackoutFrame:GwKill()

    local headerText
    local r = {WorldMapFrame.BorderFrame:GetRegions()}
    for _,c in pairs(r) do
        if c:GetObjectType() == "Texture" then
            c:Hide()
        elseif c:GetObjectType() == "FontString" then
            headerText = c
        end
    end

    GW.CreateFrameHeaderWithBody(WorldMapFrame, headerText, "Interface/AddOns/GW2_UI/textures/character/worldmap-window-icon.png", {QuestScrollFrame}, 0, nil, true)
    WorldMapFrame.BorderFrame:GwStripTextures()
    WorldMapFrame.BorderFrame:SetFrameStrata(WorldMapFrame:GetFrameStrata())
    WorldMapFrame.MiniBorderFrame:GwKill()

    WorldMapFrame:GwCreateBackdrop(GW.BackdropTemplates.Default)
    WorldMapFrame.backdrop:SetPoint("TOPLEFT", WorldMapFrame, "TOPLEFT", 0, -30)
    WorldMapFrame.backdrop:SetPoint("BOTTOMRIGHT", WorldMapFrame, "BOTTOMRIGHT", 0, 0)

    -- for questie
    WorldMapFrame.BorderFrame.headerText = WorldMapFrame.BorderFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    WorldMapFrame.BorderFrame.headerText:SetAlpha(0)

    MiniWorldMapTitle:Hide()
    WorldMapTitleButton:GwKill()

    WorldMapContinentDropdown:GwHandleDropDownBox()
    WorldMapZoneDropdown:GwHandleDropDownBox()
    WorldMapZoneMinimapDropdown:GwHandleDropDownBox()
    WorldMapFrame.WorldMapOptionsDropDown:GwHandleDropDownBox()
    WorldMapTrackQuest:GwSkinCheckButton(false, 15)
    WorldMapTrackQuestText:SetTextColor(GW.Colors.FallbackWhite:GetRGB())

    -- quest text and rewards below the map, each on our details background
    local details = QuestMapFrame.DetailsFrame
    QuestMapDetailsScrollFrameTrack:Hide()
    GW.SkinSlimScrollFrame(details.ScrollFrame, details)
    local textBg = GW.CreateDetailsBackgroundTexture(details)
    textBg:SetPoint("TOPLEFT", details, "TOPLEFT", -4, 4)
    textBg:SetPoint("BOTTOMRIGHT", details, "BOTTOMRIGHT", 0, -4)
    local rewardsBg = GW.CreateDetailsBackgroundTexture(details)
    rewardsBg:SetPoint("TOPLEFT", details, "TOPRIGHT", 8, 4)
    rewardsBg:SetPoint("BOTTOMLEFT", details, "BOTTOMRIGHT", 8, -4)
    rewardsBg:SetPoint("RIGHT", WorldMapFrame.ScrollContainer, "RIGHT")

    GW.HandleTrimScrollBar(QuestScrollFrame.ScrollBar)
    GW.HandleScrollControls(QuestScrollFrame)

    WorldMapFrame.WorldMapLevelDropDown:GwHandleDropDownBox()

    WorldMapZoneMinimapDropdown:ClearAllPoints()
    WorldMapContinentDropdown:ClearAllPoints()
    WorldMapZoneDropdown:ClearAllPoints()
    WorldMapZoneMinimapDropdown:SetPoint("TOPLEFT", WorldMapFrame, "TOPLEFT", 6, -45)
    WorldMapContinentDropdown:SetPoint("LEFT", WorldMapZoneMinimapDropdown, "RIGHT", -5, 0)
    WorldMapZoneDropdown:SetPoint("LEFT", WorldMapContinentDropdown, "RIGHT", -5, 0)
    WorldMapZoomOutButton:SetPoint("LEFT", WorldMapZoneDropdown, "RIGHT", 3, 2)
    WorldMapZoomOutButton:GwSkinButton(false, true)

    for _, v in pairs({WorldMapZoneMinimapDropdown, WorldMapContinentDropdown, WorldMapZoneDropdown}) do
        local regions = {v:GetRegions()}
        for regionKey, c in pairs(regions) do
            if c:GetObjectType() == "FontString" and regionKey == 4 then
                c:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", v, "TOPLEFT", 5, 10)

            end
        end
    end

    WorldMapFrameCloseButton:GwSkinButton(true)
    WorldMapFrameCloseButton:SetSize(20, 20)
    WorldMapFrameCloseButton:ClearAllPoints()
    WorldMapFrameCloseButton:SetPoint("TOPRIGHT", WorldMapFrame, "TOPRIGHT", 0, 0)
    hooksecurefunc(WorldMapFrameCloseButton, "SetPoint", function(self)
        if not WorldMapFrameCloseButton.gwSkipSetPoint then
            WorldMapFrameCloseButton.gwSkipSetPoint = true
            WorldMapFrameCloseButton:ClearAllPoints()
            WorldMapFrameCloseButton:SetPoint("TOPRIGHT", WorldMapFrame, "TOPRIGHT", 0, 0)
            WorldMapFrameCloseButton.gwSkipSetPoint = false
        end
    end)

    WorldMapFrameCloseButton:SetFrameLevel(WorldMapFrameCloseButton:GetFrameLevel() + 2)

    GW.SetupWorldMapWindow():SetPoint("BOTTOMRIGHT", WorldMapFrame, "BOTTOMRIGHT", -10, 30)
end

local function LoadWorldMapSkin()
    if not GW.settings.skins.worldmap.enabled then return end

    GW.RegisterLoadHook(worldMapSkin, "Blizzard_WorldMap", WorldMapFrame)
end
GW.LoadWorldMapSkin = LoadWorldMapSkin
