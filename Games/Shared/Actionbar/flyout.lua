---@class GW2
local GW = select(2, ...)

function GW.ChangeFlyoutStyle(self)
    self.Background.End:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-tooltip-background.png")
    self.Background.HorizontalMiddle:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-tooltip-background.png")
    self.Background.VerticalMiddle:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-tooltip-background.png")
    self.Background.Start:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-tooltip-background.png")

    -- retail 12.1.7 pools the buttons without names
    local buttons = self.buttons
    if not buttons then
        buttons = {}
        local i = 1
        while _G["SpellFlyoutPopupButton" .. i] do
            buttons[i] = _G["SpellFlyoutPopupButton" .. i]
            i = i + 1
        end
    end
    for _, btn in ipairs(buttons) do
        if btn.NormalTexture then
            btn:SetNormalTexture("Interface/AddOns/GW2_UI/textures/bag/bagnormal.png")
        end
        btn.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
        btn:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/actionbutton-pressed.png")
        btn:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-quickslot-depress.png")
    end
end

function GW.FlyoutDirection(actionbar)
    if InCombatLockdown() then return end

    for i = 1, 12 do
        local button = actionbar.gw_Buttons[i]
        if button.FlyoutArrowContainer then
            --Change arrow direction depending on what bar the button is on
            local point = GW.GetScreenQuadrant(actionbar)
            if point ~= "UNKNOWN" then
                local direction
                if strfind(point, "TOP") then
                    direction = "DOWN"
                elseif point == "RIGHT" then
                    direction = "LEFT"
                elseif point == "LEFT" then
                    direction = "RIGHT"
                elseif point == "CENTER" or strfind(point, "BOTTOM") then
                    direction = "UP"
                end
                if direction then
                    -- the attribute write runs OnAttributeChanged, blizzard updates the flyout arrow itself
                    GW.SetSecureAttribute(button, "flyoutDirection", direction)
                end
            end
        end
    end
end
