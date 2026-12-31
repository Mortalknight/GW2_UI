---@class GW2
local GW = select(2, ...)

local function Construct_MiddleIcon(frame)
    local middleIcon = frame.RaisedElementParent.TextureParent:CreateTexture(nil, "ARTWORK")
	middleIcon:SetSize(25, 25)
	middleIcon:SetPoint('CENTER', frame, 'CENTER')

	return middleIcon
end
GW.Construct_MiddleIcon = Construct_MiddleIcon

-- the other icons in the middle call this after their update, the middle icon steps aside while one of them shows
function GW.RefreshMiddleIcon(element)
    local frame = element.__owner
    if frame:IsElementEnabled("MiddleIcon") then
        frame.MiddleIcon:ForceUpdate()
    end
end
