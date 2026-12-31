---@class GW2
local GW = select(2, ...)

local function Construct_PhaseIcon(frame)
    local phaseIcon = frame.RaisedElementParent.TextureParent:CreateTexture(nil, "ARTWORK")
    phaseIcon:SetSize(25, 25)
    phaseIcon:SetPoint("CENTER", frame, "CENTER")
    phaseIcon.PostUpdate = GW.RefreshMiddleIcon

    return phaseIcon
end
GW.Construct_PhaseIcon = Construct_PhaseIcon
