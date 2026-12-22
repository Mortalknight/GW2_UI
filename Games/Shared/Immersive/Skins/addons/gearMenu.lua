---@class GW2
local GW = select(2, ...)

local HIGHLIGHT = "Interface/AddOns/GW2_UI/textures/uistuff/ui-quickslot-depress.png"
local ICON_INSET = 3 -- the slots of GearMenu touch each other

local function SkinSlotOnce(slot)
    slot.gwSkinned = true
    local icon = slot.itemTexture

    local backdrop = CreateFrame("Frame", nil, slot, "GwActionButtonBackdropTmpl")
    backdrop:GwSetOutside(icon, 1, 1)
    backdrop:GwOffsetFrameLevel(-1, slot)

    slot:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/actionbutton-pressed.png")
    slot:SetHighlightTexture(HIGHLIGHT)
    if slot:GetNormalTexture() then
        slot:GetNormalTexture():SetAlpha(0)
    end

    -- GearMenu on Forever
    if slot.itemTextureMask then
        icon:RemoveMaskTexture(slot.itemTextureMask)
        slot.slotBackground:Hide()
        slot.flashTexture:SetTexture(HIGHLIGHT)
    end
    local queueSlot = slot.combatQueueSlot
    if queueSlot and queueSlot.iconMask then
        queueSlot.icon:RemoveMaskTexture(queueSlot.iconMask)
        queueSlot.frameTexture:Hide()
        queueSlot:GwCreateBackdrop(GW.BackdropTemplates.ColorableBorderOnly, true, 1, 1)
        queueSlot.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.IconBorder:GetRGBA())
        queueSlot.backdrop:GwOffsetFrameLevel(0, queueSlot)
    end

    -- the custom theme of GearMenu on the classic clients
    if slot.highlightFrame then
        slot:SetBackdrop(nil)
        slot.highlightFrame:SetBackdrop(GW.BackdropTemplates.ColorableBorderOnly)
        slot.highlightFrame:GwSetOutside(icon, 1, 1)
    end
end

-- GearMenu lays its slots out again on every update
local function SkinSlot(slot)
    if not slot.gwSkinned then
        SkinSlotOnce(slot)
    end

    local icon = slot.itemTexture
    icon:GwSetInside(slot, ICON_INSET, ICON_INSET)
    icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    for _, texture in pairs({slot:GetPushedTexture(), slot:GetHighlightTexture(), slot.flashTexture}) do
        texture:SetTexCoord(0, 1, 0, 1)
        texture:SetAllPoints(icon)
    end
    if slot.keyBindingText then
        local _, size = slot.keyBindingText:GetFont()
        slot.keyBindingText:SetFont(UNIT_NAME_FONT, size, "OUTLINE")
    end
    if slot.cooldownOverlay then
        slot.cooldownOverlay:SetAllPoints(icon)
        GW.RegisterCooldown(slot.cooldownOverlay)
    end
end

-- has to run before PLAYER_ENTERING_WORLD, GearMenu creates its slots there
local function LoadGearMenuAddonSkin()
    if not (GW.settings.skins.gearMenu.enabled and C_AddOns.IsAddOnLoaded("GearMenu")) then return end
    local style = rggm.slotStyle or rggm.themeCoordinator
    if style and style.UpdateSlotTextureAttributes then
        hooksecurefunc(style, "UpdateSlotTextureAttributes", SkinSlot)
    end
end
GW.LoadGearMenuAddonSkin = LoadGearMenuAddonSkin
