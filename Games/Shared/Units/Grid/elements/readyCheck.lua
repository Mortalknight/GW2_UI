---@class GW2
local GW = select(2, ...)

local function Construct_ReadyCheck(frame)
    local readyCheckTexture = frame.RaisedElementParent.TextureParent:CreateTexture(nil, "ARTWORK")
	readyCheckTexture:SetTexture("Interface/AddOns/GW2_UI/textures/party/readycheck.png")
	readyCheckTexture:SetSize(25, 25)
	readyCheckTexture:SetPoint('CENTER', frame, 'CENTER')
	readyCheckTexture:Hide() -- tank and pet frames never turn the element on
	readyCheckTexture.finishedTime = 1.5
	readyCheckTexture.PostUpdate = GW.RefreshMiddleIcon
	readyCheckTexture.PostUpdateFadeOut = GW.RefreshMiddleIcon

	return readyCheckTexture
end
GW.Construct_ReadyCheck = Construct_ReadyCheck
