---@class GW2
local GW = select(2, ...)
if GW.Mists then return end

local function HandleDropdownHeaderText(dropdown)
    for idx, c in pairs({dropdown:GetRegions()}) do
        if idx > 3 and c:GetObjectType() == "FontString" then
            c:SetPoint("TOPLEFT", 5, 9)
            c:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
            break
        end
    end
end

local function LoadWorldMapSkin()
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

    GW.CreateFrameHeaderWithBody(WorldMapFrame, headerText, "Interface/AddOns/GW2_UI/textures/character/worldmap-window-icon.png", nil, 30, nil, true)
    WorldMapFrame.gwHeader.BGLEFT:SetWidth(100)
    WorldMapFrame.gwHeader.BGRIGHT:SetWidth(WorldMapFrame.BorderFrame:GetWidth())
    WorldMapFrame.BorderFrame:GwStripTextures()
    WorldMapFrame.MiniBorderFrame:GwStripTextures()

    -- for questie
    WorldMapFrame.BorderFrame.headerText = WorldMapFrame.BorderFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    WorldMapFrame.BorderFrame.headerText:SetAlpha(0)

    MiniWorldMapTitle:SetAlpha(0)

    WorldMapContinentDropdown:GwHandleDropDownBox()
    WorldMapZoneDropdown:GwHandleDropDownBox()
    WorldMapZoneMinimapDropdown:GwHandleDropDownBox()
    HandleDropdownHeaderText(WorldMapContinentDropdown)
    HandleDropdownHeaderText(WorldMapZoneDropdown)
    HandleDropdownHeaderText(WorldMapZoneMinimapDropdown)

    WorldMapZoneMinimapDropdown:ClearAllPoints()
    WorldMapZoneMinimapDropdown:SetPoint("TOPLEFT", WorldMapFrame, "TOPLEFT", 6, -45)
    WorldMapZoneMinimapDropdown:SetHeight(25)
    WorldMapContinentDropdown:ClearAllPoints()
    WorldMapContinentDropdown:SetPoint("LEFT", WorldMapZoneMinimapDropdown, "RIGHT", 0, 0)
    WorldMapContinentDropdown:SetWidth(205)
    WorldMapContinentDropdown:SetHeight(25)
    WorldMapZoneDropdown:SetPoint("LEFT", WorldMapContinentDropdown, "RIGHT", 0, 0)
    WorldMapZoneDropdown:SetWidth(205)
    WorldMapZoneDropdown:SetHeight(25)

    WorldMapZoomOutButton:SetPoint("LEFT", WorldMapZoneDropdown, "RIGHT", 3, 1)
    WorldMapZoomOutButton:SetHeight(21)
    WorldMapZoomOutButton:GwSkinButton(false, true)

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

    WorldMapFrame.gwHeader:SetFrameLevel(WorldMapTitleButton:GetFrameLevel() + 1)
    WorldMapFrameCloseButton:SetFrameLevel(WorldMapFrame.gwHeader:GetFrameLevel() + 1)

    GW.SetupWorldMapWindow():SetPoint("BOTTOMRIGHT", WorldMapFrame.ScrollContainer, "BOTTOMRIGHT", 0, 0)

    -- blizzards mini mode leaves room for its old border art, here the map sits right below the header
    local function UpdateMapLayout(frame)
        if frame:IsMaximized() then
            frame.ScrollContainer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -11, 30)
        else
            frame.ScrollContainer:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -32)
            frame.ScrollContainer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        end
    end
    hooksecurefunc(WorldMapFrame, "SynchronizeDisplayState", UpdateMapLayout)
    UpdateMapLayout(WorldMapFrame)

    -- at login blizzard sets the opacity of the mini map before the saved cvar is there
    WorldMapFrame:HookScript("OnShow", function(self)
        if not self:IsMaximized() then
            WorldMapFrame_SetOpacity(GetCVar("worldMapOpacity"))
        end
    end)
end
GW.LoadWorldMapSkin = LoadWorldMapSkin
