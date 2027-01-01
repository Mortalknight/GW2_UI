---@class GW2
local GW = select(2, ...)
local L = GW.L

local WAYPOINTS = "Interface/AddOns/GW2_UI/textures/icons/waypoint.png"
local ROUTE = "Interface/AddOns/GW2_UI/textures/icons/waypoint-route.png"
local CLOCK = "Interface/AddOns/GW2_UI/textures/icons/clock.png"
local REACHABLE = {sprite = 1, size = 20, color = GW.Colors.SkinColors.Waypoint}
local NODES = {
    CURRENT = {sprite = 0, size = 30, color = GW.Colors.SkinColors.QuestGold},
    REACHABLE = REACHABLE,
    DISTANT = {sprite = 1, size = 12, color = GW.Colors.SkinColors.Waypoint},
    UNREACHABLE = {sprite = 2, size = 20, color = GW.Colors.SkinColors.Disabled},
}

local bar, flightBar
local routes, flight = {}, {}

local function SetWaypoint(texture, node, isHovered)
    texture:SetTexture(WAYPOINTS)
    texture:SetTexCoord(node.sprite / 4, (node.sprite + 1) / 4, 0, 1)
    texture:SetVertexColor((isHovered and node == REACHABLE and GW.Colors.SkinColors.WaypointHover or node.color):GetRGB())
end

local function GetLegendEntry(node, text)
    local r, g, b = node.color:GetRGBAsBytes()
    return format("|T%s:16:16:0:0:256:64:%d:%d:0:64:%d:%d:%d|t %s", WAYPOINTS, node.sprite * 64, (node.sprite + 1) * 64, r, g, b, text)
end

local function ShowLegend()
    bar.name:SetText(GetLegendEntry(NODES.CURRENT, TAXINODEYOUAREHERE) .. "  " .. GetLegendEntry(REACHABLE, L["Reachable"]) .. "  " .. GetLegendEntry(NODES.UNREACHABLE, TAXI_PATH_UNREACHABLE))
    bar.cost:SetText("")
end

local function TintRoutes()
    for i = 1, NUM_TAXI_ROUTES do
        local line = _G["TaxiRoute" .. i]
        line:SetTexture(ROUTE)
        line:SetVertexColor(GW.Colors.SkinColors.WaypointHover:GetRGB())
    end
end

-- blizzard tells no flight times, so every flight is measured; the stopovers are part of the key
local function StoreRoute(index)
    local stops = ""
    for i = 1, GetNumRoutes(index) do
        stops = stops .. TaxiNodeName(TaxiGetNodeSlot(index, i, true)) .. ">"
    end
    routes[index] = stops .. TaxiNodeName(index)
end

local function GetFlightTime(index)
    local seconds = GW.global.flightTimes and GW.global.flightTimes[routes[index]]
    return seconds and format("|T%s:14:14|t %s", CLOCK, SecondsToClock(seconds))
end

-- nothing can be cast during a flight, so the time left takes the place of the cast bar
local function CreateFlightBar()
    flightBar = GW.CreateTimerBar(UIParent, GW.Colors.SkinColors.Waypoint)
    flightBar:Hide()
    flightBar:SetSize(240, 6)
    if GwCastingBarPlayer then
        flightBar:SetPoint("CENTER", GwCastingBarPlayer)
    else
        flightBar:SetPoint("BOTTOM", 0, 300)
    end

    flightBar.time = flightBar:CreateFontString(nil, "OVERLAY")
    flightBar.time:SetPoint("BOTTOMRIGHT", flightBar, "TOPRIGHT", 0, 4)
    flightBar.name = flightBar:CreateFontString(nil, "OVERLAY")
    flightBar.name:SetPoint("BOTTOMLEFT", flightBar, "TOPLEFT", 0, 4)
    flightBar.name:SetPoint("RIGHT", flightBar.time, "LEFT", -8, 0)
    flightBar.name:SetJustifyH("LEFT")
    flightBar.name:SetWordWrap(false)
    for _, text in ipairs({flightBar.name, flightBar.time}) do
        text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
        text:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    end

    flightBar:SetScript("OnUpdate", function(self)
        local left = max(0, self.endTime - GetTime())
        self:SetValue(self.seconds - left)
        self.time:SetText(SecondsToClock(left))
    end)
end

local function ShowFlightBar()
    local seconds = GW.global.flightTimes and GW.global.flightTimes[flight.route]
    if not seconds then return end
    flightBar.seconds = seconds
    flightBar.endTime = flight.start + seconds
    flightBar:SetMinMaxValues(0, seconds)
    flightBar.name:SetText(flight.route:match("[^>]+$"))
    flightBar:Show()
end

local function FlightTimer_OnEvent(_, event)
    if event == "PLAYER_CONTROL_LOST" then
        -- a stun on the way or long after a failed start is no take off
        if flight.route and GetTime() - flight.taken < 5 then
            flight.start = GetTime()
            ShowFlightBar()
        end
    elseif flight.start then
        GW.global.flightTimes = GW.global.flightTimes or {}
        GW.global.flightTimes[flight.route] = Round(GetTime() - flight.start)
        wipe(flight)
        flightBar:Hide()
    end
end

local function LoadFlightTimer()
    local timer = CreateFrame("Frame")
    timer:RegisterEvent("PLAYER_CONTROL_LOST")
    timer:RegisterEvent("PLAYER_CONTROL_GAINED")
    timer:SetScript("OnEvent", FlightTimer_OnEvent)
    hooksecurefunc("TakeTaxiNode", function(index)
        flight = {route = routes[index], taken = GetTime()}
    end)
    hooksecurefunc("TaxiRequestEarlyLanding", function()
        wipe(flight)
        flightBar:Hide()
    end)
end

local function Node_OnEnter(self)
    local index = self:GetID()
    local nodeType = TaxiNodeGetType(index)
    local details, cost = nodeType == "UNREACHABLE" and TAXI_PATH_UNREACHABLE or "", ""
    if nodeType == "CURRENT" then
        details = TAXINODEYOUAREHERE
    elseif nodeType == "REACHABLE" then
        local stopovers = GetNumRoutes(index) - 1
        details = stopovers > 0 and format(L["Stopovers: %d"], stopovers) or L["Direct flight"]
        cost = (GetFlightTime(index) or "") .. "   " .. GW.FormatMoneyForChat(TaxiNodeCost(index), true)
    end
    bar.name:SetText(TaxiNodeName(index) .. "  " .. GW.Colors.SkinColors.SubText:WrapTextInColorCode(details))
    bar.cost:SetText(cost)
    SetWaypoint(self.gwWaypoint, NODES[nodeType], true)
    TintRoutes()
    GameTooltip:Hide()
end

local function Node_OnLeave(self)
    if not self:IsVisible() then return end -- the map closes, its nodes are gone
    SetWaypoint(self.gwWaypoint, NODES[TaxiNodeGetType(self:GetID())])
    DrawOneHopLines()
    TintRoutes()
    ShowLegend()
end

local function UpdateNodes()
    for i = 1, NumTaxiNodes() do
        local button, node = _G["TaxiButton" .. i], NODES[TaxiNodeGetType(i)]
        if node then
            if not button.gwWaypoint then
                button.gwWaypoint = button:CreateTexture(nil, "ARTWORK")
                button.gwWaypoint:SetPoint("CENTER")
                button:GetNormalTexture():SetAlpha(0)
                button:GetHighlightTexture():SetTexture()
                button:HookScript("OnEnter", Node_OnEnter)
                button:HookScript("OnLeave", Node_OnLeave)
            end
            button.gwWaypoint:SetSize(node.size, node.size)
            SetWaypoint(button.gwWaypoint, node)
            if node == REACHABLE then
                StoreRoute(i)
            end
        end
    end
    TintRoutes()
    ShowLegend()
end

-- the painted map: way points instead of blizzards dots and a bar below the map
function GW.SkinFlightPoints(map)
    bar = CreateFrame("Frame", nil, TaxiFrame)
    bar:SetPoint("TOPLEFT", map, "BOTTOMLEFT")
    bar:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT")
    bar:SetHeight(28)

    bar.cost = bar:CreateFontString(nil, "OVERLAY")
    bar.cost:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    bar.cost:SetPoint("RIGHT", -4, 0)

    bar.name = bar:CreateFontString(nil, "OVERLAY")
    bar.name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, nil, -1)
    bar.name:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    bar.name:SetPoint("LEFT", 4, 0)
    bar.name:SetPoint("RIGHT", bar.cost, "LEFT")
    bar.name:SetJustifyH("LEFT")
    bar.name:SetWordWrap(false)

    TaxiFrame:HookScript("OnShow", UpdateNodes)
    CreateFlightBar()
    LoadFlightTimer()
end

-- the zoomable map of retail; special flight points like ferries keep their own icons
function GW.SkinFlightMapPins()
    local STATES = {
        [Enum.FlightPathState.Current] = NODES.CURRENT,
        [Enum.FlightPathState.Reachable] = REACHABLE,
        [Enum.FlightPathState.Unreachable] = NODES.UNREACHABLE,
    }
    local function UpdatePin(pin, isHovered)
        local isWaypoint = not pin.textureKit and not pin.isMapLayerTransition
        pin.IconHighlight:SetAlpha(isWaypoint and 0 or 0.25)
        if isWaypoint then
            SetWaypoint(pin.Icon, STATES[pin.taxiNodeData.state], isHovered)
        else
            pin.Icon:SetVertexColor(GW.Colors.FallbackWhite:GetRGB())
        end
    end
    hooksecurefunc(FlightMap_FlightPointPinMixin, "SetFlightPathStyle", function(pin)
        UpdatePin(pin)
        if pin.taxiNodeData.state == Enum.FlightPathState.Reachable then
            StoreRoute(pin.taxiNodeData.slotIndex)
        end
    end)
    hooksecurefunc(FlightMap_FlightPointPinMixin, "OnMouseEnter", function(pin)
        UpdatePin(pin, true)
        local flightTime = pin.taxiNodeData.state == Enum.FlightPathState.Reachable and GetFlightTime(pin.taxiNodeData.slotIndex)
        if flightTime then
            GameTooltip:AddLine(flightTime)
            GameTooltip:Show()
        end
    end)
    hooksecurefunc(FlightMap_FlightPointPinMixin, "OnMouseLeave", function(pin) UpdatePin(pin) end)
end
