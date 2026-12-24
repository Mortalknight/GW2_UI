---@class GW2
local GW = select(2, ...)

local function SaveMapPosition()
    local point, _, relativePoint, xOfs, yOfs = WorldMapFrame:GetPoint()
    GW.settings.skins.worldmap.pos = {point = point, relativePoint = relativePoint, xOfs = xOfs, yOfs = yOfs}
end

local function RestoreMapPosition()
    local pos = GW.settings.skins.worldmap.pos
    WorldMapFrame:ClearAllPoints()
    WorldMapFrame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.xOfs, pos.yOfs)
end

local function SetMapDragScripts()
    WorldMapFrame:SetScript("OnDragStart", function() WorldMapFrame:StartMoving() end)
    WorldMapFrame:SetScript("OnDragStop", function()
        WorldMapFrame:StopMovingOrSizing()
        WorldMapFrame:SetUserPlaced(false)
        SaveMapPosition()
    end)
end

local function CreateMapScaleHandle()
    local moveDistance, mapX, mapY, mapLeft, mapTop, mapNormalScale, mapEffectiveScale

    -- Replace function to account for frame scale
    WorldMapFrame.ScrollContainer.GetCursorPosition = function(f)
        local x, y = MapCanvasScrollControllerMixin.GetCursorPosition(f)
        local s = WorldMapFrame:GetScale() * UIParent:GetEffectiveScale()
        return x / s, y / s
    end

    local scaleHandle = CreateFrame("Frame", nil, WorldMapFrame)
    scaleHandle:SetWidth(50)
    scaleHandle:SetHeight(50)
    scaleHandle:SetFrameStrata(WorldMapFrame:GetFrameStrata())
    scaleHandle:SetFrameLevel(WorldMapFrame:GetFrameLevel() + 15)

    scaleHandle.t = scaleHandle:CreateTexture(nil, "OVERLAY")
    scaleHandle.t:SetAllPoints()
    scaleHandle.t:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/resize.png")
    scaleHandle.t:SetDesaturated(true)

    -- Create scale frame
    local scaleMouse = CreateFrame("Frame", nil, WorldMapFrame)
    scaleMouse:SetFrameStrata(WorldMapFrame:GetFrameStrata())
    scaleMouse:SetFrameLevel(WorldMapFrame:GetFrameLevel() + 20)
    scaleMouse:SetAllPoints(scaleHandle)
    scaleMouse:EnableMouse(true)
    scaleMouse:SetScript("OnEnter", function(self)
        scaleHandle.t:SetDesaturated(false)
        GW.ShowScaleHandleTooltip(self)
    end)
    scaleMouse:SetScript("OnLeave", function()
        scaleHandle.t:SetDesaturated(true)
        GameTooltip_Hide()
    end)

    -- Click handlers
    -- the right button like the other scale handles, the mouse up stores scale and position
    scaleMouse:SetScript("OnMouseDown",function(frame, button)
        if button ~= "RightButton" then return end
        if IsShiftKeyDown() then
            WorldMapFrame:SetScale(1)
            return
        end
        mapLeft, mapTop = WorldMapFrame:GetLeft(), WorldMapFrame:GetTop()
        mapNormalScale = WorldMapFrame:GetScale()
        mapX, mapY = mapLeft, mapTop - (UIParent:GetHeight() / mapNormalScale)
        mapEffectiveScale = WorldMapFrame:GetEffectiveScale()
        moveDistance = GW.GetScaledCursorDistance(mapLeft, mapTop, mapEffectiveScale)
        frame:SetScript("OnUpdate", function()
            local scale = GW.GetScaledCursorDistance(mapLeft, mapTop, mapEffectiveScale) / moveDistance * mapNormalScale
            if scale < 0.2 then	scale = 0.2	elseif scale > 3.0 then	scale = 3.0	end
            WorldMapFrame:SetScale(scale)
            local s = mapNormalScale / WorldMapFrame:GetScale()
            local x = mapX * s
            local y = mapY * s
            WorldMapFrame:ClearAllPoints()
            WorldMapFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
        end)
        frame:SetAllPoints(UIParent)
    end)

    scaleMouse:SetScript("OnMouseUp", function(frame)
        frame:SetScript("OnUpdate", nil)
        frame:SetAllPoints(scaleHandle)
        GW.settings.skins.worldmap.scale = WorldMapFrame:GetScale()
        WorldMapFrame:SetScale(WorldMapFrame:GetScale())
        SaveMapPosition()
    end)

    return scaleHandle
end

-- the movable and scalable window of all classic world maps, returns the scale handle for its anchor
function GW.SetupWorldMapWindow()
    WorldMapFrame.MaximizeMinimizeFrame:GwHandleMaxMinFrame()

    WorldMapFrame:SetAttribute("UIPanelLayout-area", "center")
    WorldMapFrame:SetAttribute("UIPanelLayout-enabled", false)
    WorldMapFrame:SetAttribute("UIPanelLayout-allowOtherPanels", true)
    WorldMapFrame:SetIgnoreParentScale(false)
    WorldMapFrame.ScrollContainer:SetIgnoreParentScale(false)
    WorldMapFrame.HandleUserActionToggleSelf = function()
        if WorldMapFrame:IsShown() then WorldMapFrame:Hide() else WorldMapFrame:Show() end
    end

    table.insert(UISpecialFrames, "WorldMapFrame")
    WorldMapFrame:SetScale(GW.settings.skins.worldmap.scale)
    WorldMapFrame:EnableKeyboard(false)
    WorldMapFrame:EnableMouse(true)
    WorldMapFrame:SetFrameStrata("HIGH")

    WorldMapTooltip:SetFrameLevel(WorldMapFrame.ScrollContainer:GetFrameLevel() + 110)

    -- Enable movement
    WorldMapFrame:SetMovable(true)
    WorldMapFrame:SetClampedToScreen(true)
    WorldMapFrame:SetClampRectInsets(0, 0, WorldMapFrameHeader:GetHeight() - 30, 0)
    WorldMapFrame:RegisterForDrag("LeftButton")

    local header = WorldMapFrame.gwHeader
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() WorldMapFrame:GetScript("OnDragStart")(WorldMapFrame) end)
    header:SetScript("OnDragStop", function() WorldMapFrame:GetScript("OnDragStop")(WorldMapFrame) end)
    WorldMapFrame.MaximizeMinimizeFrame:SetFrameLevel(header:GetFrameLevel() + 1)
    header:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and WorldMapTitleButton:IsShown() then
            WorldMapTitleButton:Click("RightButton")
        end
    end)

    SetMapDragScripts()
    WorldMapFrame:HookScript("OnShow", RestoreMapPosition)

    -- Leatrix_Maps sets its own position and drag scripts
    GW.RegisterLoadHook(function()
        hooksecurefunc(WorldMapFrame, "Show", function()
            RestoreMapPosition()
            SetMapDragScripts()
        end)
    end, "Leatrix_Maps", C_AddOns.IsAddOnLoaded("Leatrix_Maps"))

    if GW.Wrath or GW.Mists then
        for pin in WorldMapFrame:EnumeratePinsByTemplate("GroupMembersPinTemplate") do
            pin:SetPinTexture("player", "Interface/AddOns/GW2_UI/textures/icons/player_arrow.png")
            pin.dataProvider:GetUnitPinSizesTable().player = 34
            pin:SynchronizePinSizes()
            break
        end
    end

    if Questie_Toggle then Questie_Toggle:GwSkinButton(false, true) end

    return CreateMapScaleHandle()
end
