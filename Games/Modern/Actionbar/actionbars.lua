---@class GW2
local GW = select(2, ...)
local RegisterMovableFrame = GW.RegisterMovableFrame
local Wait = GW.Wait
local Self_Hide = GW.Self_Hide
local AddUpdateCB = GW.AddUpdateCB

local MAIN_MENU_BAR_BUTTON_SIZE = 48

local GW_BLIZZARD_HIDE_FRAMES = {
    MainActionBar.Background,
    MainMenuBarOverlayFrame,
    MainMenuBarTexture0,
    MainMenuBarTexture1,
    MainMenuBarTexture2,
    MainMenuBarTexture3,
    MainActionBar.EndCaps.LeftEndCap,
    MainActionBar.EndCaps.RightEndCap,
    MainActionBar.ActionBarPageNumber,
    MainActionBar.ActionBarPageNumber.UpButton,
    MainActionBar.ActionBarPageNumber.DownButton,
    MainActionBar.BorderArt,
    ReputationWatchBar,
    HonorWatchBar,
    ArtifactWatchBar,
    MainMenuExpBar,
    ActionBarUpButton,
    ActionBarDownButton,
    MainMenuBarPageNumber,
    MainMenuMaxLevelBar0,
    MainMenuMaxLevelBar1,
    MainMenuMaxLevelBar2,
    MainMenuMaxLevelBar3,
    VerticalMultiBarsContainer
}

local GW_BLIZZARD_FORCE_HIDE = {
    ReputationWatchBar,
    HonorWatchBar,
    MainMenuExpBar,
    ArtifactWatchBar,
    MainMenuBarTexture,
    MainMenuMaxLevelBar,
    MainMenuXPBarTexture,
    ReputationWatchBarTexture,
    ReputationXPBarTexture,
    MainMenuBarPageNumber,
    SlidingActionBarTexture0,
    SlidingActionBarTexture1,
    StanceBarLeft,
    StanceBarMiddle,
    StanceBarRight,
    PossessBackground1,
    PossessBackground2
}

-- forward function defs
local mainBar
local actionBarEquipUpdate
local actionBar_OnUpdate

local function hideBlizzardsActionbars()
    for _, v in pairs(GW_BLIZZARD_HIDE_FRAMES) do
        if v then
            v:SetAlpha(0)
            v:EnableMouse(false)
            if v.UnregisterAllEvents then
                v:UnregisterAllEvents()
            end
        else
            print("missing blizzard frame to hide: " .. tostring(v))
        end
    end
    for _, object in pairs(GW_BLIZZARD_FORCE_HIDE) do
        if object:IsObjectType("Frame") then
            object:UnregisterAllEvents()
            object:SetScript("OnEnter", nil)
            object:SetScript("OnLeave", nil)
        end

        if object:IsObjectType("Button") then
            object:SetScript("OnClick", nil)
        end
        hooksecurefunc(object, "Show", Self_Hide)

        object:Hide()
    end

    MainActionBar:EnableMouse(false)
    MainActionBar:UnregisterAllEvents()
    MainActionBar.EndCaps.LeftEndCap:GwKillEditMode()
    MainActionBar.EndCaps.RightEndCap:GwKillEditMode()
end

GW.HookActionBarStateChanges()

local red_R, red_G, red_B, red_A = RED_FONT_COLOR:GetRGBA()
local function changeVertexColorActionbars(btn)
    if btn and btn.gw_ChangedColor then
        local valid = C_ActionBar.IsActionInRange(btn.action)
        local checksRange = (valid ~= nil)
        local inRange = checksRange and valid
        if checksRange and not inRange then
            btn.icon:SetVertexColor(red_R, red_G, red_B)
        end
    end
end

local function RestoreButtonArt(btn)
    if btn.NormalTexture then
        btn:SetNormalTexture("Interface/AddOns/GW2_UI/textures/bag/bagnormal.png")
    end
    local width = btn:GetWidth()
    btn:GetPushedTexture():SetSize(width, width)
end

local function AnchorToBar(frame, target, x, y)
    if InCombatLockdown() then
        GW.CombatQueue:Queue(frame:GetName() .. "GwAnchor", AnchorToBar, {frame, target, x, y})
        return
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", target, "TOPLEFT", x, y)
end

local function setButtonBackgroundAlpha(btn, alpha)
    btn.gwBackdrop.bg:SetAlpha(alpha)
    btn.gwBackdrop.border1:SetAlpha(alpha)
    btn.gwBackdrop.border2:SetAlpha(alpha)
    btn.gwBackdrop.border3:SetAlpha(alpha)
    btn.gwBackdrop.border4:SetAlpha(alpha)

    if btn.SlotBackground then
        btn.SlotBackground:SetAlpha(alpha)
    end
    btn:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-quickslot-depress.png")
end

local function updateActionbarBorders(btn)
    if not btn.gwBackdrop or btn.gw_ShowGrid then return end
    local texture = C_ActionBar.GetActionTexture(btn.action)

    if texture then
        local shouldShowHotKey = GW.settings.actionbars.buttonAssignments
        if shouldShowHotKey then
            if GW.settings.actionbars.buttonAssignmentsUsedOnly then
                local text = btn.HotKey:GetText()
                shouldShowHotKey =  text and text ~= RANGE_INDICATOR
            end
        end
        setButtonBackgroundAlpha(btn, 1)
        if shouldShowHotKey then
            btn.HotKey:Show()
            if btn.gw_HkBg then
                btn.gw_HkBg.texture:Show()
            end
        end
        btn:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/actionbutton-pressed.png")
        btn:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-quickslot-depress.png")
        btn.gw_HasAction = true
    else
        setButtonBackgroundAlpha(btn, tonumber(GW.settings.actionbars.backgroundAlpha))
        if GW.settings.actionbars.buttonAssignmentsUsedOnly or not GW.settings.actionbars.buttonAssignments then
            btn.HotKey:Hide()
            if btn.gw_HkBg then
                btn.gw_HkBg.texture:Hide()
            end
            btn:ClearPushedTexture()
            btn:ClearHighlightTexture()
        end
        btn.gw_HasAction = false
    end
end


local function setActionButtonStyle(buttonName, noBackDrop, isStanceButton, isPet)
    local btn = _G[buttonName]
    local btnWidth = btn:GetWidth()

    if btn.icon then
        btn.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    end
    if btn.HotKey then
        GW.FixHotKeyPosition(btn, isStanceButton, isPet)
    end
    if btn.Count then
        btn.Count:ClearAllPoints()
        btn.Count:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -3, -3)
        btn.Count:SetJustifyH("RIGHT")
        btn.Count:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Header, "OUTLINE")
        btn.Count:SetTextColor(1, 1, 0.6)
    end

    if btn.cooldown then
        btn.cooldown:ClearAllPoints()
        btn.cooldown:SetAllPoints(btn)
    end

    btn:GetPushedTexture():SetSize(btnWidth, btnWidth)

    if btn.Border then
        btn.Border:SetSize(btnWidth, btnWidth)
        btn.Border:SetBlendMode("BLEND")
        if isStanceButton then
            btn.Border:Show()
            btn.Border:SetTexture("Interface/AddOns/GW2_UI/textures/bag/stancebar-border.png")
        else
            btn.Border:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png")
        end
    end
    if btn.NormalTexture then
        btn:SetNormalTexture("Interface/AddOns/GW2_UI/textures/bag/bagnormal.png")
    end

    if btn.Flash then
        btn.Flash:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png")
        btn.Flash:SetVertexColor(0.9, 0.2, 0.2, 1)
        btn.Flash:ClearAllPoints()
        btn.Flash:SetPoint("CENTER", btn, "CENTER", 0, 0)
        btn.Flash:SetSize(btnWidth, btnWidth)
    end

    if _G[buttonName .. "FloatingBG"] then
        _G[buttonName .. "FloatingBG"]:SetTexture(nil)
    end
    if _G[buttonName .. "NormalTexture"] then
        _G[buttonName .. "NormalTexture"]:SetTexture(nil)
        _G[buttonName .. "NormalTexture"]:SetAlpha(0)
    end
    if _G[buttonName .. "NormalTexture2"] then
        _G[buttonName .. "NormalTexture2"]:SetTexture(nil)
        _G[buttonName .. "NormalTexture2"]:SetAlpha(0)
    end
    if btn.AutoCastable then
        btn.AutoCastable:SetSize(btnWidth * 2, btnWidth * 2)
    end
    if btn.AutoCastShine then
        btn.AutoCastShine:SetSize(btnWidth, btnWidth)
    end
    if btn.AutoCastOverlay then
        btn.AutoCastOverlay:SetSize(btnWidth, btnWidth)
        --btn.AutoCastOverlay.Mask:ClearAllPoints()
        --btn.AutoCastOverlay.Mask:SetPoint("TOPLEFT", 1, -1)
        --btn.AutoCastOverlay.Mask:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    if btn.NewActionTexture then
        btn.NewActionTexture:SetSize(btnWidth, btnWidth)
    end
    if btn.SpellHighlightTexture then
        btn.SpellHighlightTexture:SetSize(btnWidth, btnWidth)
    end
    if btn.CooldownFlash then
        btn.CooldownFlash:GwSetOutside(btn, 4, 4)
    end

    if btn.SpellCastAnimFrame and not btn.gwSpellCastAnimFrameFillMask then
        btn.SpellCastAnimFrame.Fill.InnerGlowTexture:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png")
        btn.SpellCastAnimFrame.Fill.InnerGlowTexture:SetVertexColor(0, 0, 0, 0)

        -- create our own mask
        btn.SpellCastAnimFrame.EndBurst.GlowRing:RemoveMaskTexture(btn.SpellCastAnimFrame.EndBurst.EndMask)
        btn.gwSpellCastAnimFrameMask = btn.SpellCastAnimFrame.EndBurst:CreateMaskTexture()
        btn.gwSpellCastAnimFrameMask:SetPoint("CENTER", btn.SpellCastAnimFrame.EndBurst, "CENTER", 0, 0)
        btn.gwSpellCastAnimFrameMask:SetTexture(
            "Interface/AddOns/GW2_UI/textures/bag/bagbg.png",
            "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE"
        )
        btn.gwSpellCastAnimFrameMask:SetSize(btnWidth, btnWidth)
        btn.SpellCastAnimFrame.EndBurst.GlowRing:AddMaskTexture(btn.gwSpellCastAnimFrameMask)

        btn.SpellCastAnimFrame.Fill.CastFill:RemoveMaskTexture(btn.SpellCastAnimFrame.Fill.FillMask)
        btn.gwSpellCastAnimFrameFillMask = btn.SpellCastAnimFrame.Fill:CreateMaskTexture()
        btn.gwSpellCastAnimFrameFillMask:SetPoint("CENTER", btn.SpellCastAnimFrame.Fill, "CENTER", 0, 0)
        btn.gwSpellCastAnimFrameFillMask:SetTexture(
            "Interface/AddOns/GW2_UI/textures/bag/bagbg.png",
            "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE"
        )
        btn.gwSpellCastAnimFrameFillMask:SetSize(btnWidth, btnWidth)
        btn.SpellCastAnimFrame.Fill.CastFill:AddMaskTexture(btn.gwSpellCastAnimFrameFillMask)

        hooksecurefunc(btn.SpellCastAnimFrame.Fill.CastingAnim, "OnFinished", function()
            btn.SpellCastAnimFrame.Fill.CastFill:Hide()
        end)

        hooksecurefunc(btn.SpellCastAnimFrame, "Setup", function()
            btn.SpellCastAnimFrame.Fill.CastFill:Show()
        end)
    end

    if btn.InterruptDisplay and not btn.gwInterruptDisplayMask then
        -- create our own mask
        btn.InterruptDisplay.Highlight.HighlightTexture:RemoveMaskTexture(btn.InterruptDisplay.Highlight.Mask)
        btn.gwInterruptDisplayMask = btn.InterruptDisplay.Highlight:CreateMaskTexture()
        btn.gwInterruptDisplayMask:SetPoint("CENTER", btn.InterruptDisplay.Highlight, "CENTER", 0, 0)
        btn.gwInterruptDisplayMask:SetTexture(
            "Interface/AddOns/GW2_UI/textures/bag/bagbg.png",
            "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE"
        )
        btn.gwInterruptDisplayMask:SetSize(btnWidth, btnWidth)
        btn.InterruptDisplay.Highlight.HighlightTexture:AddMaskTexture(btn.gwInterruptDisplayMask)

        btn.InterruptDisplay.Base.Base:SetSize(btnWidth, btnWidth)
        btn.InterruptDisplay.Base.Base:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png")
        btn.InterruptDisplay.Base.Base:SetVertexColor(1, 0, 0)
    end

    if btn.TargetReticleAnimFrame and not btn.gwTargetReticleAnimFrameMask then
        -- create our own mask
        btn.TargetReticleAnimFrame.Highlight:RemoveMaskTexture(btn.TargetReticleAnimFrame.Mask)
        btn.gwTargetReticleAnimFrameMask = btn.TargetReticleAnimFrame:CreateMaskTexture()
        btn.gwTargetReticleAnimFrameMask:SetPoint("CENTER", btn.TargetReticleAnimFrame.Highlight, "CENTER", 0, 0)
        btn.gwTargetReticleAnimFrameMask:SetTexture(
            "Interface/AddOns/GW2_UI/textures/bag/bagbg.png",
            "CLAMPTOBLACKADDITIVE",
            "CLAMPTOBLACKADDITIVE"
        )
        btn.gwTargetReticleAnimFrameMask:SetSize(btnWidth, btnWidth)
        btn.TargetReticleAnimFrame.Highlight:AddMaskTexture(btn.gwTargetReticleAnimFrameMask)

        btn.TargetReticleAnimFrame.Base:SetSize(btnWidth, btnWidth)
    end

    if btn.BottomDivider then
        btn.BottomDivider:SetAlpha(0)
    end

    if btn.IconMask then
        btn.icon:RemoveMaskTexture(btn.IconMask)
    end

    btn:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/actionbutton-pressed.png")
    btn:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-quickslot-depress.png")

    if btn.HighlightTexture then
        btn.HighlightTexture:SetSize(btnWidth, btnWidth)
    end
    if btn.SetCheckedTexture then
        btn:SetCheckedTexture("Interface/AddOns/GW2_UI/textures/uistuff/ui-quickslot-depress.png")
    end
    btn.CheckedTexture:SetSize(btnWidth, btnWidth)

    GW.UpdateMacroName(btn)

    if btn.gwBackdrop == nil and (noBackDrop == nil or noBackDrop == false) then
        local backDrop = CreateFrame("Frame", nil, btn, "GwActionButtonBackdropTmpl")
        local backDropSize = 1

        backDrop:SetPoint("TOPLEFT", btn, "TOPLEFT", -backDropSize, backDropSize)
        backDrop:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", backDropSize, -backDropSize)

        btn.gwBackdrop = backDrop

        if not isStanceButton and not isPet then
            local alpha = tonumber(GW.settings.actionbars.backgroundAlpha)
            btn.gwBackdrop.bg:SetAlpha(alpha)
            btn.gwBackdrop.border1:SetAlpha(alpha)
            btn.gwBackdrop.border2:SetAlpha(alpha)
            btn.gwBackdrop.border3:SetAlpha(alpha)
            btn.gwBackdrop.border4:SetAlpha(alpha)
        end

    end
end
GW.setActionButtonStyle = setActionButtonStyle

-- the players own edit mode layout may keep blizzards bar art, which brings back its own button textures
local function RestyleMainBarButton(btn)
    btn.SlotArt:Hide()
    setActionButtonStyle(btn:GetName())
    updateActionbarBorders(btn)
    GW.FixHotKeyPosition(btn, nil, nil, true)
end

local RANGE_MULTIBARS = {"MultiBarRight", "MultiBarLeft", "MultiBarBottomRight", "MultiBarBottomLeft", "MultiBar5", "MultiBar6", "MultiBar7"}

local function SetOutOfRange(btn, indicator, outOfRange)
    btn.gw_IsOutOfRange = outOfRange
    if outOfRange then
        if indicator == "RED_INDICATOR" or indicator == "BOTH" then
            btn.gw_RangeIndicator:Show()
        end
        if indicator == "RED_OVERLAY" or indicator == "BOTH" then
            btn.icon:SetVertexColor(red_R, red_G, red_B, 1, true)
        end
    else
        if btn.gw_RangeIndicator then
            btn.gw_RangeIndicator:Hide()
        end
        local vc = btn.icon.gw_SavedVertexColor
        btn.icon:SetVertexColor(vc.r, vc.g, vc.b, vc.a, true)
    end
end

-- pages, stances and override bars change the action of a button, so it is matched by its current one
local function helper_RangeUpdate(slot, inRange, checkRange)
    local outOfRange = checkRange and not inRange
    for _, btn in pairs(mainBar.gw_Buttons) do
        if tonumber(btn.action) == slot then
            SetOutOfRange(btn, GW.settings.actionbars.rangeIndicator, outOfRange)
        end
    end

    local barPrefix = GW.settings.actionbars.barLayout and "Gw" or ""
    for _, barName in ipairs(RANGE_MULTIBARS) do
        local bar = _G[barPrefix .. barName]
        if bar and bar.gw_Buttons then
            for _, btn in pairs(bar.gw_Buttons) do
                if tonumber(btn.action) == slot then
                    SetOutOfRange(btn, "RED_OVERLAY", outOfRange)
                end
            end
        end
    end
end

local function saveVertexColor(self, r, g, b, a, bypass)
    if bypass then
        return
    end
    if a == nil then
        a = 1
    end
    -- reuse the same table to avoid allocating on every SetVertexColor call
    self.gw_SavedVertexColor = self.gw_SavedVertexColor or {}
    local saved = self.gw_SavedVertexColor
    saved.r, saved.g, saved.b, saved.a = r, g, b, a

    -- keep out of range active
    if self:GetParent().gw_IsOutOfRange then
        r, g, b, a = red_R, red_G, red_B, red_A
        self:SetVertexColor(r, g, b, a, true)
    end
end

local function main_OnEvent(_, event, ...)
    if event == "ACTION_RANGE_CHECK_UPDATE" then
        helper_RangeUpdate(...)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        actionBarEquipUpdate()
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        local forceCombat = event == "PLAYER_REGEN_DISABLED"
        GW.ActionBarFadeCheck(mainBar, forceCombat)
    end

    -- keep actionbutton style
    if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "PLAYER_LEVEL_UP" then
        for i = 1, 12 do
            setActionButtonStyle("ActionButton" .. i)
            GW.FixHotKeyPosition(_G["ActionButton" .. i], nil, nil, true)
        end
    end
end


local function skinMainBar()
    local bar = MainActionBar
    bar.gw_IsSkinOnly = true
    mainBar = bar

    bar.gw_Buttons = {}
    for i = 1, 12 do
        local btn = _G["ActionButton" .. i]
        bar.gw_Buttons[i] = btn

        if btn then
            hooksecurefunc(btn, "UpdateButtonArt", RestoreButtonArt)

            local hotkey = _G["ActionButton" .. i .. "HotKey"]
            btn.gw_ShowMacroName = GW.settings.actionbars.showMacroNames

            btn.gw_HkBg = CreateFrame("Frame", "GwHotKeyBackDropActionButton" .. i, hotkey:GetParent(), "GwActionHotkeyBackdropTmpl")
            btn.gw_HkBg:SetPoint("CENTER", hotkey, "CENTER", 0, 0)
            btn.gw_HkBg.texture:SetParent(hotkey:GetParent())
            setActionButtonStyle("ActionButton" .. i)
            saveVertexColor(btn.icon, btn.icon:GetVertexColor())
            hooksecurefunc(btn.icon, "SetVertexColor", saveVertexColor)
            hooksecurefunc(btn, "Update", updateActionbarBorders)
            updateActionbarBorders(btn)
            GW.UpdateHotkey(btn)

            GW.FixHotKeyPosition(btn, nil, nil, true)

            if C_ActionBar.IsEquippedAction(btn.action) then
                local borname = "ActionButton" .. i .. "Border"
                if _G[borname] then
                    _G[borname]:SetVertexColor(0, 1, 0, 1)
                end
            end

            local rangeIndicator = CreateFrame("FRAME", nil, hotkey:GetParent(), "GwActionRangeIndicatorTmpl")
            rangeIndicator:SetFrameStrata("BACKGROUND")
            rangeIndicator:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", -1, -2)
            rangeIndicator:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 1, -2)
            rangeIndicator.texture:SetVertexColor(147 / 255, 19 / 255, 2 / 255)
            rangeIndicator:Hide()

            btn.gw_RangeIndicator = rangeIndicator

            if GW.settings.actionbars.healthGlobeSpace then
                local container = btn.container
                local point, relTo, relPoint, x, y = container:GetPoint()
                if i > 6  then
                    x = x + 100
                end
                container:ClearAllPoints()
                container:SetPoint(point, relTo, relPoint, x, y)
            end
        end
    end

    if GW.settings.actionbars.healthGlobeSpace then
        bar:SetWidth(bar:GetWidth() + 90)
    end

    -- helper frame placeholder (events are wired in updateMainBar)
    local eventFrame = CreateFrame("Frame")
    eventFrame:SetScript("OnEvent", main_OnEvent)
    eventFrame:RegisterEvent("ACTION_RANGE_CHECK_UPDATE")

    return bar
end


local function updateMainBar()
    MainActionBar:GwKillEditMode()

    -- the buttons keep blizzards paging, they read the page from button.bar; as a child of MainActionBar
    -- the bar hides with it for the override bar, but must not count into its size
    local fmActionbar = CreateFrame("Frame", "GwMainActionBar", MainActionBar, "GwActionbarTmpl")
    fmActionbar.ignoreInLayout = true
    fmActionbar:EnableMouse(false)
    mainBar = fmActionbar

    local hudHeight = GW.AttachMainHud(fmActionbar)
    local btn_padding = GW.settings.actionbars.mainbarMargin

    fmActionbar.gw_Buttons = {}
    fmActionbar.gw_RangeTimer = -1
    fmActionbar.gw_FadeTimer = -1
    fmActionbar.gw_ElapsedTimer = -1

    for i = 1, 12 do
        local btn = _G["ActionButton" .. i]
        fmActionbar.gw_Buttons[i] = btn

        if btn then
            btn:SetParent(fmActionbar)
            btn:SetScript("OnUpdate", nil) -- disable the default button update handler
            btn.SlotArt:Hide()
            hooksecurefunc(btn, "UpdateButtonArt", RestyleMainBarButton)

            local hotkey = _G["ActionButton" .. i .. "HotKey"]
            btn_padding = btn_padding + MAIN_MENU_BAR_BUTTON_SIZE + GW.settings.actionbars.mainbarMargin
            btn:SetSize(MAIN_MENU_BAR_BUTTON_SIZE, MAIN_MENU_BAR_BUTTON_SIZE)
            btn.gw_ShowMacroName = GW.settings.actionbars.showMacroNames

            btn.gw_HkBg = CreateFrame("Frame", "GwHotKeyBackDropActionButton" .. i, hotkey:GetParent(), "GwActionHotkeyBackdropTmpl")
            btn.gw_HkBg:SetPoint("CENTER", hotkey, "CENTER", 0, 0)
            btn.gw_HkBg.texture:SetParent(hotkey:GetParent())
            setActionButtonStyle("ActionButton" .. i)
            saveVertexColor(btn.icon, btn.icon:GetVertexColor())
            hooksecurefunc(btn.icon, "SetVertexColor", saveVertexColor)
            hooksecurefunc(btn, "UpdateUsable", changeVertexColorActionbars)
            hooksecurefunc(btn, "Update", updateActionbarBorders)
            updateActionbarBorders(btn)
            GW.UpdateHotkey(btn)

            GW.FixHotKeyPosition(btn, nil, nil, true)
            btn.gw_ChangedColor = false
            btn.gw_RangeIndicatorSetting = GW.settings.actionbars.rangeIndicator

            if C_ActionBar.IsEquippedAction(btn.action) then
                local borname = "ActionButton" .. i .. "Border"
                if _G[borname] then
                    _G[borname]:SetVertexColor(0, 1, 0, 1)
                end
            end
            local rangeIndicator = CreateFrame("FRAME", nil, hotkey:GetParent(), "GwActionRangeIndicatorTmpl")
            rangeIndicator:SetFrameStrata("BACKGROUND")
            rangeIndicator:SetFixedFrameStrata(true)
            rangeIndicator:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", -1, -2)
            rangeIndicator:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 1, -2)
            rangeIndicator.texture:SetVertexColor(147 / 255, 19 / 255, 2 / 255)
            rangeIndicator:Hide()
            btn.gw_RangeIndicator = rangeIndicator

            btn:ClearAllPoints()
            btn:SetPoint("BOTTOMLEFT", fmActionbar, "BOTTOMLEFT", btn_padding - GW.settings.actionbars.mainbarMargin - MAIN_MENU_BAR_BUTTON_SIZE, fmActionbar.gw_ButtonY)

            if i == 6 and GW.settings.unitframes.healthGlobe.enabled and not GW.settings.unitframes.player.enabled then
                btn_padding = btn_padding + 108
            end
        end
    end

    fmActionbar.gw_Height = math.max(fmActionbar.gw_ButtonY + MAIN_MENU_BAR_BUTTON_SIZE, hudHeight or 0)
    fmActionbar:SetSize(btn_padding, fmActionbar.gw_Height)
    RegisterMovableFrame(fmActionbar, hudHeight and GW.L["Main HUD"] or OPTION_SHOW_ACTION_BAR:format(1), "actionbars.mainBar", BINDING_HEADER_ACTIONBAR, nil, nil, nil, GW.UpdateMainHudFade)
    fmActionbar:ClearAllPoints()
    fmActionbar:SetPoint("TOPLEFT", fmActionbar.gwMover)
    fmActionbar.gwMover:SetClampRectInsets(0, 0, 0, -fmActionbar.gw_HudMinBottom)

    -- event/update handlers
    AddUpdateCB(actionBar_OnUpdate, fmActionbar, 1 / 60)
    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
    eventFrame:RegisterEvent("ACTION_RANGE_CHECK_UPDATE")
    -- add a reposition hook to spec switches
    eventFrame:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    eventFrame:HookScript("OnEvent", main_OnEvent)

    -- disable default main action bar behaviors
    MainActionBar:SetMovable(1)
    MainActionBar:SetUserPlaced(true)
    MainActionBar:SetMovable(0)

    -- set fader logic
    GW.CreateActionBarFaderAnim(fmActionbar, true)
    fmActionbar.gw_FadeShowing = true

    return fmActionbar
end


local function skinMultiBar(barName, buttonName)
    local bar = _G[barName]
    bar.gw_Buttons = {}

    for i = 1, 12 do
        local btn = _G[buttonName .. i]
        bar.gw_Buttons[i] = btn

        if btn then
            hooksecurefunc(btn, "UpdateButtonArt", RestoreButtonArt)
            btn.SlotBackground:SetAlpha(0)

            GW.UpdateHotkey(btn)

            btn.gw_ShowMacroName = GW.settings.actionbars.showMacroNames

            setActionButtonStyle(buttonName .. i)

            saveVertexColor(btn.icon, btn.icon:GetVertexColor())
            hooksecurefunc(btn.icon, "SetVertexColor", saveVertexColor)

            if C_ActionBar.IsEquippedAction(btn.action) then
                local borname = buttonName .. i .. "Border"
                if _G[borname] then
                    _G[borname]:SetVertexColor(0, 1, 0, 1)
                end
            end
        end
    end

    return bar
end


local function updateMultiBar(lm, barName, buttonName, actionPage, state)
    local multibar = _G[barName]
    local settings = GW.settings.actionbars.bars[barName]
    local used_width = 0
    local used_height = settings.size
    local btn_padding = 0
    local btn_padding_y = 0
    local btn_this_row = 0
    local first = 1
    local last = 12
    local buttonOrder = {}
    local buttonsPerRow = settings.ButtonsPerRow or (last - first + 1)
    local totalRows = math.ceil((last - first + 1) / buttonsPerRow)

    multibar:GwKillEditMode()

    local fmMultibar = CreateFrame("FRAME", "Gw" .. barName, UIParent, "GwMultibarTmpl")
    fmMultibar.gw_IsGwFrame = true -- our own frame, so it may carry the fade state and visibility driver attributes
    fmMultibar.gw_HideForOverride = true
    if actionPage ~= nil then
        fmMultibar:SetAttribute("_onstate-actionpage", [[
            self:SetAttribute("actionpage", tonumber(newstate))
        ]])
        RegisterStateDriver(fmMultibar, "actionpage", tostring(actionPage))
        fmMultibar:SetFrameStrata("LOW")
    end

    fmMultibar:SetFrameLevel(20)
    fmMultibar.gw_Buttons = {}
    fmMultibar.originalBarName = barName
    GW.UpdateMultibarVisibility(fmMultibar)

    if settings.invert then
        for row = totalRows - 1, 0, -1 do
            for col = 0, buttonsPerRow - 1 do
                local idx = first + row * buttonsPerRow + col
                if idx <= last then
                    buttonOrder[#buttonOrder + 1] = idx
                end
            end
        end
    else
        for i = first, last do
            buttonOrder[#buttonOrder + 1] = i
        end
    end

    for _, i in ipairs(buttonOrder) do
        local btn = _G[buttonName .. i]
        fmMultibar.gw_Buttons[i] = btn

        if btn then
            if actionPage then
                -- reparent button to our action bar
                btn:SetParent(fmMultibar)
            end
            btn:SetScript("OnUpdate", nil) -- disable the default button update handler
            btn.SlotBackground:SetAlpha(0)

            btn:SetSize(settings.size, settings.size)
            GW.UpdateHotkey(btn)

            btn.gw_ShowMacroName = GW.settings.actionbars.showMacroNames

            setActionButtonStyle(buttonName .. i)

            saveVertexColor(btn.icon, btn.icon:GetVertexColor())
            hooksecurefunc(btn.icon, "SetVertexColor", saveVertexColor)
            hooksecurefunc(btn, "UpdateUsable", changeVertexColorActionbars)
            hooksecurefunc(btn, "Update", updateActionbarBorders)

            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", fmMultibar, "TOPLEFT", btn_padding, -btn_padding_y)
            btn.gwX = btn_padding
            btn.gwY = btn_padding_y
            btn.gw_ChangedColor = false
            hooksecurefunc(btn, "SetPoint", function(_, _, parent)
                if parent ~= fmMultibar then
                    AnchorToBar(btn, fmMultibar, btn.gwX, -btn.gwY)
                end
            end)

            btn_padding = btn_padding + settings.size + GW.settings.actionbars.multibarMargin
            btn_this_row = btn_this_row + 1
            used_width = btn_padding

            if btn_this_row == settings.ButtonsPerRow then
                btn_padding_y = btn_padding_y + settings.size + GW.settings.actionbars.multibarMargin
                btn_this_row = 0
                btn_padding = 0
                used_height = btn_padding_y
            end

            if C_ActionBar.IsEquippedAction(btn.action) then
                local borname = buttonName .. i .. "Border"
                if _G[borname] then
                    _G[borname]:SetVertexColor(0, 1, 0, 1)
                end
            end
        end
    end

    fmMultibar:SetScript("OnUpdate", nil)
    fmMultibar:SetSize(used_width, used_height)

    -- to keep actionbutton style after spec switch
    fmMultibar:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    fmMultibar:SetScript("OnEvent", function()
        for i = 1, 12 do
            setActionButtonStyle(buttonName .. i)
        end
    end)

    if barName == "MultiBarLeft" then
        RegisterMovableFrame(fmMultibar, OPTION_SHOW_ACTION_BAR:format(5), "actionbars.bars." .. barName, BINDING_HEADER_ACTIONBAR, nil, {GW.MoverOption.Scale}, nil, GW.FlyoutDirection)
    elseif barName == "MultiBarRight" then
        RegisterMovableFrame(fmMultibar, OPTION_SHOW_ACTION_BAR:format(4), "actionbars.bars." .. barName, BINDING_HEADER_ACTIONBAR, nil, {GW.MoverOption.Scale}, nil, GW.FlyoutDirection)
    elseif barName == "MultiBarBottomLeft" then
        RegisterMovableFrame(fmMultibar, OPTION_SHOW_ACTION_BAR:format(2), "actionbars.bars." .. barName, BINDING_HEADER_ACTIONBAR, nil, {GW.MoverOption.Scale}, true, GW.FlyoutDirection)
        lm:RegisterMultiBarLeft(fmMultibar)
    elseif barName == "MultiBarBottomRight" then
        RegisterMovableFrame(fmMultibar, OPTION_SHOW_ACTION_BAR:format(3), "actionbars.bars." .. barName, BINDING_HEADER_ACTIONBAR, nil, {GW.MoverOption.Scale}, true, GW.FlyoutDirection)
        lm:RegisterMultiBarRight(fmMultibar)
    elseif barName == "MultiBar5" then
        RegisterMovableFrame(fmMultibar, OPTION_SHOW_ACTION_BAR:format(6), "actionbars.bars." .. barName, BINDING_HEADER_ACTIONBAR, nil, {GW.MoverOption.Scale}, nil, GW.FlyoutDirection)
    elseif barName == "MultiBar6" then
        RegisterMovableFrame(fmMultibar, OPTION_SHOW_ACTION_BAR:format(7), "actionbars.bars." .. barName, BINDING_HEADER_ACTIONBAR, nil, {GW.MoverOption.Scale}, nil, GW.FlyoutDirection)
    elseif barName == "MultiBar7" then
        RegisterMovableFrame(fmMultibar, OPTION_SHOW_ACTION_BAR:format(8), "actionbars.bars." .. barName, BINDING_HEADER_ACTIONBAR, nil, {GW.MoverOption.Scale}, nil, GW.FlyoutDirection)
    end

    fmMultibar:ClearAllPoints()
    fmMultibar:SetPoint("TOPLEFT", fmMultibar.gwMover)
    hooksecurefunc(fmMultibar, "SetPoint", function(_, _, anchor)
        if anchor ~= fmMultibar.gwMover then
            AnchorToBar(fmMultibar, fmMultibar.gwMover, 0, 0)
        end
    end)

    -- bottom bar movers are positioned by the mainbar layout manager (mainBarLayout.lua),
    -- kicked once via lm:RegisterMultiBarLeft/Right above

    -- set fader logic
    GW.CreateActionBarFaderAnim(fmMultibar, state)

    -- disable default multibar behaviors
    multibar:UnregisterAllEvents()
    multibar:SetScript("OnUpdate", nil)
    multibar:SetScript("OnShow", nil)
    multibar:SetScript("OnHide", nil)
    multibar:EnableMouse(false)
    multibar:SetMovable(1)
    multibar:SetUserPlaced(true)
    multibar:SetMovable(0)

    -- flyout direction
    GW.FlyoutDirection(fmMultibar)

    GW.SetSecureShown(fmMultibar, true)

    return fmMultibar
end


local function UpdateMultibarButtons()
    local fmActionbar = mainBar
    if not fmActionbar then return end
    local fmMultiBar

    for y = 1, 7 do
        fmMultiBar = fmActionbar["gw_Bar" .. y]
        if fmMultiBar and fmMultiBar.gw_IsEnabled then

            if fmActionbar.gw_IsSkinOnly then
                for i = 1, 12 do
                    local btn = fmMultiBar.gw_Buttons[i]
                    btn.gw_ShowMacroName = GW.settings.actionbars.showMacroNames
                    GW.UpdateMacroName(btn)
                    updateActionbarBorders(btn)
                    GW.UpdateHotkey(btn)
                end
            else
                local settings = GW.settings.actionbars.bars[fmMultiBar.originalBarName]
                local used_height = 0
                local btn_padding = 0
                local btn_padding_y = 0
                local btn_this_row = 0
                local used_width = 0

                local buttonOrder = {}
                local buttonsPerRow = settings.ButtonsPerRow or 12
                local totalRows = math.ceil(12 / buttonsPerRow)

                if settings.invert then
                    for row = totalRows - 1, 0, -1 do
                        for col = 0, buttonsPerRow - 1 do
                            local idx = row * buttonsPerRow + col + 1
                            if idx <= 12 then
                                buttonOrder[#buttonOrder + 1] = idx
                            end
                        end
                    end
                else
                    for i = 1, 12 do
                        buttonOrder[#buttonOrder + 1] = i
                    end
                end

                for _, i in ipairs(buttonOrder) do
                    local btn = fmMultiBar.gw_Buttons[i]

                    btn.gwX = btn_padding
                    btn.gwY = btn_padding_y
                    btn:ClearAllPoints()
                    btn:SetPoint("TOPLEFT", fmMultiBar, "TOPLEFT", btn_padding, -btn_padding_y)

                    btn_padding = btn_padding + settings.size + GW.settings.actionbars.multibarMargin
                    btn_this_row = btn_this_row + 1
                    used_width = btn_padding

                    if btn_this_row == settings.ButtonsPerRow then
                        btn_padding_y = btn_padding_y + settings.size + GW.settings.actionbars.multibarMargin
                        btn_this_row = 0
                        btn_padding = 0
                        used_height = used_height + settings.size + GW.settings.actionbars.multibarMargin
                    end

                    btn.gw_ShowMacroName = GW.settings.actionbars.showMacroNames
                    GW.UpdateMacroName(btn)
                    updateActionbarBorders(btn)
                    GW.UpdateHotkey(btn)
                end

                fmMultiBar.gwMover:SetSize(used_width, used_height)
                fmMultiBar:SetSize(used_width, used_height)
            end
        end
    end
end
GW.UpdateMultibarButtons = UpdateMultibarButtons

local function setLeaveVehicleButton()
    MainMenuBarVehicleLeaveButton:SetParent(mainBar)
    MainMenuBarVehicleLeaveButton:ClearAllPoints()
    MainMenuBarVehicleLeaveButton:SetPoint("LEFT", ActionButton12, "RIGHT", 0, 0)

    MainMenuBarVehicleLeaveButton:GwKillEditMode()

    hooksecurefunc(MainMenuBarVehicleLeaveButton, "SetPoint", function(_, _, parent)
        if parent ~= ActionButton12 then
            MainMenuBarVehicleLeaveButton:ClearAllPoints()
            MainMenuBarVehicleLeaveButton:SetParent(UIParent)
            MainMenuBarVehicleLeaveButton:SetPoint("LEFT", ActionButton12, "RIGHT", 0, 0)
        end
    end)
end


actionBarEquipUpdate = function()
    local bars = {
        "MultiBarBottomRightButton",
        "MultiBarBottomLeftButton",
        "MultiBarRightButton",
        "MultiBarLeftButton",
        "ActionButton",
        "MultiBar5Button",
        "MultiBar6Button",
        "MultiBar7Button"
    }
    for b = 1, #bars do
        local barname = bars[b]
        for i = 1, 12 do
            local button = _G[barname .. i]
            if button then
                if C_ActionBar.IsEquippedAction(button.action) then
                    local borname = barname .. i .. "Border"
                    if _G[borname] then
                        Wait(
                            0.05,
                            function()
                                _G[borname]:SetVertexColor(0, 1.0, 0, 1)
                            end
                        )
                    end
                end
            end
        end
    end
end


-- NOTE: button flashing (auto-attack) is driven by Blizzard's secure
-- ActionBarButtonUpdateFrame; writing btn.flashtime from addon code taints
-- the action bar controller and breaks the override bar transition in combat

local updateCap = 1 / 60 -- cap updates to 60 FPS
actionBar_OnUpdate = function(self, elapsed)
    local testFade = false
    self.gw_ElapsedTimer = (self.gw_ElapsedTimer or 0) + elapsed
    if self.gw_ElapsedTimer < updateCap then
        return
    end
    local elapsedToProcess = self.gw_ElapsedTimer
    self.gw_ElapsedTimer = 0
    self.gw_RangeTimer = self.gw_RangeTimer - elapsedToProcess
    self.gw_FadeTimer = self.gw_FadeTimer - elapsedToProcess

    if self.gw_RangeTimer <= 0 then
        self.gw_RangeTimer = TOOLTIP_UPDATE_TIME
    end

    if self.gw_FadeTimer <= 0 then
        testFade = true
        self.gw_FadeTimer = 0.1
    end

    -- fade bars in/out as required
    if testFade then
        GW.ActionBarFadeCheck(self)
    end
end


local function UpdateMainBarHot()
    local fmActionbar = mainBar
    if not fmActionbar then return end
    local btn_padding = GW.settings.actionbars.mainbarMargin

    for i = 1, 12 do
        local btn = fmActionbar.gw_Buttons[i]
        if not fmActionbar.gw_IsSkinOnly then
            btn_padding = btn_padding + MAIN_MENU_BAR_BUTTON_SIZE + GW.settings.actionbars.mainbarMargin

            btn:ClearAllPoints()
            btn:SetPoint("BOTTOMLEFT", fmActionbar, "BOTTOMLEFT", btn_padding - GW.settings.actionbars.mainbarMargin - MAIN_MENU_BAR_BUTTON_SIZE, fmActionbar.gw_ButtonY)

            if i == 6 and GW.settings.unitframes.healthGlobe.enabled and not GW.settings.unitframes.player.enabled then
                btn_padding = btn_padding + 108
            end
        end

        btn.gw_ShowMacroName = GW.settings.actionbars.showMacroNames
        btn.gw_RangeIndicatorSetting = GW.settings.actionbars.rangeIndicator
        GW.UpdateMacroName(btn)
        updateActionbarBorders(btn)
        GW.UpdateHotkey(btn)
    end
    if not fmActionbar.gw_IsSkinOnly then
        fmActionbar:SetSize(btn_padding, fmActionbar.gw_Height)
    end
end
GW.UpdateMainBarHot = UpdateMainBarHot

local function LoadActionBars(lm, skinOnly)
    -- hook hotkey update calls so we can override styling changes
    local fmActionbar
    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("UPDATE_BINDINGS")
    eventFrame:RegisterEvent("ACTIONBAR_SHOWGRID")
    eventFrame:RegisterEvent("ACTIONBAR_HIDEGRID")

    local function ForEachActionbarButton(handler)
        local bars = { fmActionbar }
        for y = 1, 7 do
            bars[#bars + 1] = fmActionbar["gw_Bar" .. y]
        end

        for y = 1, #bars do
            local fmMultiBar = bars[y]
            if fmMultiBar and fmMultiBar.gw_IsEnabled then
                for i = 1, 12 do
                    handler(fmMultiBar.gw_Buttons[i], y == 1)
                end
            end
        end
    end

    eventFrame:SetScript("OnEvent", function(_, event)
        if not fmActionbar then return end
        if event == "UPDATE_BINDINGS" then
            ForEachActionbarButton(function(btn, isMain)
                updateActionbarBorders(btn)
                GW.UpdateHotkey(btn)
                GW.FixHotKeyPosition(btn, false, false, isMain)
            end)
        elseif event == "ACTIONBAR_SHOWGRID" or event == "ACTIONBAR_HIDEGRID" then
            local needShow = event == "ACTIONBAR_SHOWGRID"
            ForEachActionbarButton(function(btn)
                btn.gw_ShowGrid = needShow
                if needShow then
                    setButtonBackgroundAlpha(btn, 1)
                    GW.UpdateHotkey(btn)
                else
                    updateActionbarBorders(btn)
                end
            end)
        end
    end)

    if skinOnly then
        -- skin the buttons
        fmActionbar = skinMainBar()
        fmActionbar.gw_Bar1 = skinMultiBar("MultiBarBottomLeft", "MultiBarBottomLeftButton")
        fmActionbar.gw_Bar2 = skinMultiBar("MultiBarBottomRight", "MultiBarBottomRightButton")
        fmActionbar.gw_Bar3 = skinMultiBar("MultiBarRight", "MultiBarRightButton")
        fmActionbar.gw_Bar4 = skinMultiBar("MultiBarLeft", "MultiBarLeftButton")
        fmActionbar.gw_Bar5 = skinMultiBar("MultiBar5", "MultiBar5Button")
        fmActionbar.gw_Bar6 = skinMultiBar("MultiBar6", "MultiBar6Button")
        fmActionbar.gw_Bar7 = skinMultiBar("MultiBar7", "MultiBar7Button")

        GW.WatchActionBarChanges()

        return nil
    end

    -- init our bars
    fmActionbar = updateMainBar()
    fmActionbar.gw_Bar1 = updateMultiBar(lm, "MultiBarBottomLeft", "MultiBarBottomLeftButton", BOTTOMLEFT_ACTIONBAR_PAGE, true)
    fmActionbar.gw_Bar2 = updateMultiBar(lm, "MultiBarBottomRight", "MultiBarBottomRightButton", BOTTOMRIGHT_ACTIONBAR_PAGE, true)
    fmActionbar.gw_Bar3 = updateMultiBar(lm, "MultiBarRight", "MultiBarRightButton", RIGHT_ACTIONBAR_PAGE, nil)
    fmActionbar.gw_Bar4 = updateMultiBar(lm, "MultiBarLeft", "MultiBarLeftButton", LEFT_ACTIONBAR_PAGE, nil)

    fmActionbar.gw_Bar5 = updateMultiBar(lm, "MultiBar5", "MultiBar5Button", MULTIBAR_5_ACTIONBAR_PAGE, nil)
    fmActionbar.gw_Bar6 = updateMultiBar(lm, "MultiBar6", "MultiBar6Button", MULTIBAR_6_ACTIONBAR_PAGE, nil)
    fmActionbar.gw_Bar7 = updateMultiBar(lm, "MultiBar7", "MultiBar7Button", MULTIBAR_7_ACTIONBAR_PAGE, nil)

    GW.RegisterScaleFrame(fmActionbar)

    -- hook existing multibars to track settings changes
    hooksecurefunc(SpellFlyout, "Toggle", GW.ChangeFlyoutStyle)
    GW.WatchActionBarChanges()

    -- do stuff to other pieces of the blizz UI
    hideBlizzardsActionbars()
    GW.SetupEmptySlots(fmActionbar)
    GW.CreateStanceBar()
    setLeaveVehicleButton()
end
GW.LoadActionBars = LoadActionBars
