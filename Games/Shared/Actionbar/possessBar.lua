---@class GW2
local GW = select(2, ...)

-- with our bars the two possess buttons move into an own bar with a mover, blizzards bar stays with the edit mode
function GW.SkinPossessBar(ownBar)
    local bar = ownBar and PossessButton1 and CreateFrame("Frame", "GwPossessBar", UIParent, "SecureHandlerStateTemplate")
    local size = PossessButton1 and PossessButton1:GetWidth()
    for i = 1, NUM_POSSESS_SLOTS or 0 do
        local button = _G["PossessButton" .. i]
        if button then
            if button.SlotBackground then
                button.SlotBackground:SetAlpha(0)
            end
            GW.setActionButtonStyle(button:GetName(), nil, nil, true)
            if bar then
                button:SetParent(bar)
                button:ClearAllPoints()
                button:SetPoint("LEFT", bar, "LEFT", (i - 1) * (size + 2), 0)
            end
        end
    end
    if not bar then return end

    bar:SetSize(NUM_POSSESS_SLOTS * (size + 2) - 2, size)
    if PossessActionBar then
        PossessActionBar:EnableMouse(false)
    end
    RegisterStateDriver(bar, "visibility", "[vehicleui] hide; [possessbar] show; hide")
    GW.RegisterMovableFrame(bar, HUD_EDIT_MODE_POSSESS_ACTION_BAR_LABEL, "actionbars.possessBar", BINDING_HEADER_ACTIONBAR)
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", bar.gwMover)
    GW.RegisterScaleFrame(bar)
end
