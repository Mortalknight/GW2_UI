---@class GW2
local GW = select(2, ...)
local L = GW.L

local WAYPOINTS = "Interface/AddOns/GW2_UI/textures/icons/waypoint.png"
local REACHABLE = {sprite = 1, size = 20, color = GW.Colors.SkinColors.Waypoint}
local NODES = {
    CURRENT = {sprite = 0, size = 30, color = GW.Colors.SkinColors.QuestGold},
    REACHABLE = REACHABLE,
    DISTANT = {sprite = 1, size = 12, color = GW.Colors.SkinColors.Waypoint},
    UNREACHABLE = {sprite = 2, size = 20, color = GW.Colors.SkinColors.Disabled},
}

local bar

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
        line:SetDesaturated(true)
        line:SetVertexColor(GW.Colors.SkinColors.WaypointHover:GetRGB())
    end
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
        cost = GW.FormatMoneyForChat(TaxiNodeCost(index), true)
    end
    bar.name:SetText(TaxiNodeName(index) .. "  " .. GW.Colors.SkinColors.SubText:WrapTextInColorCode(details))
    bar.cost:SetText(cost)
    SetWaypoint(self.gwWaypoint, NODES[nodeType], true)
    TintRoutes()
    GameTooltip:Hide()
end

local function Node_OnLeave(self)
    SetWaypoint(self.gwWaypoint, NODES[TaxiNodeGetType(self:GetID())])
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
    hooksecurefunc(FlightMap_FlightPointPinMixin, "SetFlightPathStyle", function(pin) UpdatePin(pin) end)
    hooksecurefunc(FlightMap_FlightPointPinMixin, "OnMouseEnter", function(pin) UpdatePin(pin, true) end)
    hooksecurefunc(FlightMap_FlightPointPinMixin, "OnMouseLeave", function(pin) UpdatePin(pin) end)
end
