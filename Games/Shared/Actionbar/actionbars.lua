---@class GW2
local GW = select(2, ...)
local RegisterMovableFrame = GW.RegisterMovableFrame

local MAIN_MENU_BAR_BUTTON_SIZE = 48
local BUTTON_BORDER = "Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png"
local BUTTON_PUSHED = "Interface/AddOns/GW2_UI/textures/uistuff/actionbutton-pressed.png"
local BUTTON_HIGHLIGHT = "Interface/AddOns/GW2_UI/textures/uistuff/ui-quickslot-depress.png"

local BLIZZARD_BAR_ART = {
    MainActionBar.EndCaps.LeftEndCap,
    MainActionBar.EndCaps.RightEndCap,
    MainActionBar.ActionBarPageNumber,
    MainActionBar.ActionBarPageNumber.UpButton,
    MainActionBar.ActionBarPageNumber.DownButton,
    MainActionBar.BorderArt,
    MainMenuBarTexture0,
    MainMenuBarTexture1,
    MainMenuBarTexture2,
    MainMenuBarTexture3,
    MainMenuBarLeftEndCap,
    MainMenuBarRightEndCap,
    MainMenuBarMaxLevelBar
}

-- bar 2 to 8 of the settings
local MULTIBARS = {
    {"MultiBarBottomLeft", BOTTOMLEFT_ACTIONBAR_PAGE},
    {"MultiBarBottomRight", BOTTOMRIGHT_ACTIONBAR_PAGE},
    {"MultiBarRight", RIGHT_ACTIONBAR_PAGE},
    {"MultiBarLeft", LEFT_ACTIONBAR_PAGE},
    {"MultiBar5", MULTIBAR_5_ACTIONBAR_PAGE},
    {"MultiBar6", MULTIBAR_6_ACTIONBAR_PAGE},
    {"MultiBar7", MULTIBAR_7_ACTIONBAR_PAGE}
}

local mainBar
local actionButtons = {}

GW.HookActionBarStateChanges()

local function hideBlizzardsActionbars()
    for _, art in pairs(BLIZZARD_BAR_ART) do
        art:SetAlpha(0)
        art:EnableMouse(false)
        art:GwKillEditMode()
        if art.UnregisterAllEvents then
            art:UnregisterAllEvents()
        end
    end
    MainActionBar:EnableMouse(false)
    MainActionBar:UnregisterAllEvents()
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

local function SetBackdropAlpha(btn, alpha)
    local backdrop = btn.gwBackdrop
    backdrop.bg:SetAlpha(alpha)
    backdrop.border1:SetAlpha(alpha)
    backdrop.border2:SetAlpha(alpha)
    backdrop.border3:SetAlpha(alpha)
    backdrop.border4:SetAlpha(alpha)
end

local function setButtonBackgroundAlpha(btn, alpha)
    SetBackdropAlpha(btn, alpha)
    btn.SlotBackground:SetAlpha(GW.isModern and alpha or 0)
    btn:SetHighlightTexture(BUTTON_HIGHLIGHT)
end

local function updateActionbarBorders(btn)
    if not btn.gwBackdrop or btn.gw_ShowGrid then return end
    local settings = GW.settings.actionbars

    if C_ActionBar.GetActionTexture(btn.action) then
        local text = btn.HotKey:GetText()
        setButtonBackgroundAlpha(btn, 1)
        if settings.buttonAssignments and (not settings.buttonAssignmentsUsedOnly or text and text ~= RANGE_INDICATOR) then
            btn.HotKey:Show()
            if btn.gw_HkBg then
                btn.gw_HkBg.texture:Show()
            end
        end
        btn:SetPushedTexture(BUTTON_PUSHED)
        btn.gw_HasAction = true
    else
        setButtonBackgroundAlpha(btn, tonumber(settings.backgroundAlpha))
        if settings.buttonAssignmentsUsedOnly or not settings.buttonAssignments then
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

local function ReplaceMask(frame, texture, blizzardMask, size)
    local mask = frame:CreateMaskTexture()
    mask:SetPoint("CENTER", frame, "CENTER", 0, 0)
    mask:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagbg.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetSize(size, size)
    texture:RemoveMaskTexture(blizzardMask)
    texture:AddMaskTexture(mask)
end

local function StyleButtonAnimations(btn, size)
    local cast, interrupt, reticle = btn.SpellCastAnimFrame, btn.InterruptDisplay, btn.TargetReticleAnimFrame
    if cast then
        cast.Fill.InnerGlowTexture:SetTexture(BUTTON_BORDER)
        cast.Fill.InnerGlowTexture:SetVertexColor(0, 0, 0, 0)
        ReplaceMask(cast.EndBurst, cast.EndBurst.GlowRing, cast.EndBurst.EndMask, size)
        ReplaceMask(cast.Fill, cast.Fill.CastFill, cast.Fill.FillMask, size)
        hooksecurefunc(cast.Fill.CastingAnim, "OnFinished", function() cast.Fill.CastFill:Hide() end)
        hooksecurefunc(cast, "Setup", function() cast.Fill.CastFill:Show() end)
    end
    if interrupt then
        ReplaceMask(interrupt.Highlight, interrupt.Highlight.HighlightTexture, interrupt.Highlight.Mask, size)
        interrupt.Base.Base:SetSize(size, size)
        interrupt.Base.Base:SetTexture(BUTTON_BORDER)
        interrupt.Base.Base:SetVertexColor(1, 0, 0)
    end
    if reticle then
        ReplaceMask(reticle, reticle.Highlight, reticle.Mask, size)
        reticle.Base:SetSize(size, size)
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
    if btn.Border then
        btn.Border:SetSize(btnWidth, btnWidth)
        btn.Border:SetBlendMode("BLEND")
        btn.Border:SetTexture(isStanceButton and "Interface/AddOns/GW2_UI/textures/bag/stancebar-border.png" or BUTTON_BORDER)
        if isStanceButton then
            btn.Border:Show()
        end
    end
    if btn.NormalTexture then
        btn:SetNormalTexture("Interface/AddOns/GW2_UI/textures/bag/bagnormal.png")
    end
    if _G[buttonName .. "NormalTexture"] then
        _G[buttonName .. "NormalTexture"]:SetTexture(nil)
        _G[buttonName .. "NormalTexture"]:SetAlpha(0)
    end
    if btn.Flash then
        btn.Flash:SetTexture(BUTTON_BORDER)
        btn.Flash:SetVertexColor(0.9, 0.2, 0.2, 1)
        btn.Flash:ClearAllPoints()
        btn.Flash:SetPoint("CENTER", btn, "CENTER", 0, 0)
        btn.Flash:SetSize(btnWidth, btnWidth)
    end
    if btn.AutoCastOverlay then
        btn.AutoCastOverlay:SetSize(btnWidth, btnWidth)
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
    if not btn.gw_AnimationsStyled then
        btn.gw_AnimationsStyled = true
        StyleButtonAnimations(btn, btnWidth)
    end
    if btn.IconMask then
        btn.icon:RemoveMaskTexture(btn.IconMask)
    end

    btn:SetPushedTexture(BUTTON_PUSHED)
    btn:GetPushedTexture():SetSize(btnWidth, btnWidth)
    btn:SetHighlightTexture(BUTTON_HIGHLIGHT)
    if btn.HighlightTexture then
        btn.HighlightTexture:SetSize(btnWidth, btnWidth)
    end
    btn:SetCheckedTexture(BUTTON_HIGHLIGHT)
    btn.CheckedTexture:SetSize(btnWidth, btnWidth)

    GW.UpdateMacroName(btn)
    GW.SkinFlyoutArrow(btn)

    if not btn.gwBackdrop and not noBackDrop then
        btn.gwBackdrop = CreateFrame("Frame", nil, btn, "GwActionButtonBackdropTmpl")
        if not GW.isModern then
            btn.gwBackdrop:SetFrameLevel(btn:GetFrameLevel() - 1)
        end
        if not isStanceButton and not isPet then
            SetBackdropAlpha(btn, tonumber(GW.settings.actionbars.backgroundAlpha))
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

-- pages, stances and override bars change the action of a button, so it is matched by its current one
local function UpdateRange(slot, inRange, checkRange)
    local outOfRange = checkRange and not inRange
    for _, btn in ipairs(actionButtons) do
        if tonumber(btn.action) == slot then
            local indicator = btn.gw_RangeIndicator and GW.settings.actionbars.rangeIndicator or "RED_OVERLAY"
            btn.gw_IsOutOfRange = outOfRange
            if outOfRange then
                if indicator == "RED_INDICATOR" or indicator == "BOTH" then
                    btn.gw_RangeIndicator:Show()
                end
                if indicator == "RED_OVERLAY" or indicator == "BOTH" then
                    local r, g, b = RED_FONT_COLOR:GetRGB()
                    btn.icon:SetVertexColor(r, g, b, 1, true)
                end
            else
                if btn.gw_RangeIndicator then
                    btn.gw_RangeIndicator:Hide()
                end
                local saved = btn.icon.gw_SavedVertexColor
                btn.icon:SetVertexColor(saved.r, saved.g, saved.b, saved.a, true)
            end
        end
    end
end

local function saveVertexColor(self, r, g, b, a, bypass)
    if bypass then return end
    -- reuse the same table to avoid allocating on every SetVertexColor call
    self.gw_SavedVertexColor = self.gw_SavedVertexColor or {}
    local saved = self.gw_SavedVertexColor
    saved.r, saved.g, saved.b, saved.a = r, g, b, a or 1

    -- keep out of range active
    if self:GetParent().gw_IsOutOfRange then
        r, g, b, a = RED_FONT_COLOR:GetRGBA()
        self:SetVertexColor(r, g, b, a, true)
    end
end

local function UpdateEquippedBorder(btn)
    if btn.Border and C_ActionBar.IsEquippedAction(btn.action) then
        btn.Border:SetVertexColor(0, 1, 0, 1)
    end
end

local equipUpdatePending
local function ColorEquippedBorders()
    equipUpdatePending = nil
    for _, btn in ipairs(actionButtons) do
        UpdateEquippedBorder(btn)
    end
end

local function SetupButton(bar, btn)
    bar.gw_Buttons[#bar.gw_Buttons + 1] = btn
    btn.gw_ShowMacroName = GW.settings.actionbars.showMacroNames
    setActionButtonStyle(btn:GetName())
    saveVertexColor(btn.icon, btn.icon:GetVertexColor())
    hooksecurefunc(btn.icon, "SetVertexColor", saveVertexColor)
    UpdateEquippedBorder(btn)
    actionButtons[#actionButtons + 1] = btn
end

local function SetupMainButton(bar, btn)
    local textFrame = btn.HotKey:GetParent()
    btn.gw_HkBg = CreateFrame("Frame", nil, textFrame, "GwActionHotkeyBackdropTmpl")
    btn.gw_HkBg:SetPoint("CENTER", btn.HotKey, "CENTER", 0, 0)
    btn.gw_HkBg.texture:SetParent(textFrame)

    SetupButton(bar, btn)
    hooksecurefunc(btn, "Update", updateActionbarBorders)
    updateActionbarBorders(btn)
    GW.UpdateHotkey(btn)
    GW.FixHotKeyPosition(btn, nil, nil, true)

    local rangeIndicator = CreateFrame("Frame", nil, textFrame, "GwActionRangeIndicatorTmpl")
    rangeIndicator:SetFrameStrata("BACKGROUND")
    rangeIndicator:SetFixedFrameStrata(true)
    rangeIndicator:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", -1, -2)
    rangeIndicator:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 1, -2)
    rangeIndicator.texture:SetVertexColor(147 / 255, 19 / 255, 2 / 255)
    rangeIndicator:Hide()
    btn.gw_RangeIndicator = rangeIndicator
end

local function skinMainBar()
    mainBar = MainActionBar
    mainBar.gw_IsSkinOnly = true
    mainBar.gw_Buttons = {}

    for i = 1, 12 do
        local btn = _G["ActionButton" .. i]
        hooksecurefunc(btn, "UpdateButtonArt", RestoreButtonArt)
        SetupMainButton(mainBar, btn)

        if GW.settings.actionbars.healthGlobeSpace and i > 6 then
            local point, relTo, relPoint, x, y = btn.container:GetPoint()
            btn.container:ClearAllPoints()
            btn.container:SetPoint(point, relTo, relPoint, x + 100, y)
        end
    end

    if GW.settings.actionbars.healthGlobeSpace then
        mainBar:SetWidth(mainBar:GetWidth() + 90)
    end
end

local function LayoutMainBar()
    local margin = GW.settings.actionbars.mainbarMargin
    local x = margin
    for i, btn in ipairs(mainBar.gw_Buttons) do
        btn:ClearAllPoints()
        btn:SetPoint("BOTTOMLEFT", mainBar, "BOTTOMLEFT", x, mainBar.gw_ButtonY)
        x = x + MAIN_MENU_BAR_BUTTON_SIZE + margin

        if i == 6 and GW.settings.unitframes.healthGlobe.enabled and not GW.settings.unitframes.player.enabled then
            x = x + 108
        end
    end
    mainBar:SetSize(x, mainBar.gw_Height)
end

-- NOTE: button flashing (auto-attack) is driven by Blizzard's secure
-- ActionBarButtonUpdateFrame; writing btn.flashtime from addon code taints
-- the action bar controller and breaks the override bar transition in combat

local updateCap = 1 / 60 -- cap updates to 60 FPS
local function actionBar_OnUpdate(self, elapsed)
    self.gw_ElapsedTimer = self.gw_ElapsedTimer + elapsed
    if self.gw_ElapsedTimer < updateCap then return end
    self.gw_FadeTimer = self.gw_FadeTimer - self.gw_ElapsedTimer
    self.gw_ElapsedTimer = 0

    -- fade bars in/out as required
    if self.gw_FadeTimer <= 0 then
        self.gw_FadeTimer = 0.1
        GW.ActionBarFadeCheck(self)
    end
end

local function updateMainBar()
    MainActionBar:GwKillEditMode()

    -- the buttons keep blizzards paging, they read the page from button.bar; as a child of MainActionBar
    -- the bar hides with it for the override bar, but must not count into its size
    mainBar = CreateFrame("Frame", "GwMainActionBar", MainActionBar, "GwActionbarTmpl")
    mainBar.ignoreInLayout = true
    mainBar:EnableMouse(false)
    mainBar.gw_Buttons = {}
    mainBar.gw_FadeTimer = -1
    mainBar.gw_ElapsedTimer = -1

    local hudHeight = GW.AttachMainHud(mainBar)
    mainBar.gw_Height = math.max(mainBar.gw_ButtonY + MAIN_MENU_BAR_BUTTON_SIZE, hudHeight or 0)

    for i = 1, 12 do
        local btn = _G["ActionButton" .. i]
        btn:SetParent(mainBar)
        btn:SetScript("OnUpdate", nil) -- disable the default button update handler
        btn:SetSize(MAIN_MENU_BAR_BUTTON_SIZE, MAIN_MENU_BAR_BUTTON_SIZE)
        if btn.SlotArt then
            btn.SlotArt:Hide()
            hooksecurefunc(btn, "UpdateButtonArt", RestyleMainBarButton)
        end
        SetupMainButton(mainBar, btn)
    end
    LayoutMainBar()

    RegisterMovableFrame(mainBar, hudHeight and GW.L["Main HUD"] or OPTION_SHOW_ACTION_BAR:format(1), "actionbars.mainBar", BINDING_HEADER_ACTIONBAR, nil, nil, nil, GW.UpdateMainHudFade)
    mainBar:ClearAllPoints()
    mainBar:SetPoint("TOPLEFT", mainBar.gwMover)
    mainBar.gwMover:SetClampRectInsets(0, 0, 0, -mainBar.gw_HudMinBottom)

    GW.AddUpdateCB(actionBar_OnUpdate, mainBar, 1 / 60)
    GW.MixinHideDuringPet(mainBar)

    -- disable default main action bar behaviors
    MainActionBar:SetMovable(1)
    MainActionBar:SetUserPlaced(true)
    MainActionBar:SetMovable(0)
    if not GW.isModern then
        MainActionBar:SetFrameLevel(1)
        MainActionBar.ignoreFramePositionManager = true
    end

    -- set fader logic
    GW.CreateActionBarFaderAnim(mainBar, true)
    mainBar.gw_FadeShowing = true
end

local function skinMultiBar(barName)
    local bar = _G[barName]
    bar.gw_Buttons = {}

    for i = 1, 12 do
        local btn = _G[barName .. "Button" .. i]
        hooksecurefunc(btn, "UpdateButtonArt", RestoreButtonArt)
        btn.SlotBackground:SetAlpha(0)
        GW.UpdateHotkey(btn)
        SetupButton(bar, btn)
    end

    return bar
end

local function updateMultiBar(lm, index, barName, actionPage)
    local multibar = _G[barName]
    local settings = GW.settings.actionbars.bars[barName]
    local isBottomBar = index <= 2 or nil

    multibar:GwKillEditMode()

    local fmMultibar = CreateFrame("Frame", "Gw" .. barName, UIParent, "GwMultibarTmpl")
    fmMultibar.gw_IsGwFrame = true -- our own frame, so it may carry the fade state and visibility driver attributes
    fmMultibar.gw_HideForOverride = GW.isModern or GW.Mists
    fmMultibar:SetAttribute("_onstate-actionpage", [[
        self:SetAttribute("actionpage", tonumber(newstate))
    ]])
    RegisterStateDriver(fmMultibar, "actionpage", tostring(actionPage))
    fmMultibar:SetFrameStrata("LOW")
    fmMultibar:SetFrameLevel(20)
    fmMultibar.gw_Buttons = {}
    fmMultibar.originalBarName = barName
    GW.UpdateMultibarVisibility(fmMultibar)

    for i = 1, 12 do
        local btn = _G[barName .. "Button" .. i]
        btn:SetParent(fmMultibar)
        btn:SetScript("OnUpdate", nil) -- disable the default button update handler
        btn.SlotBackground:SetAlpha(0)
        btn:SetSize(settings.size, settings.size)
        GW.UpdateHotkey(btn)
        SetupButton(fmMultibar, btn)
        hooksecurefunc(btn, "Update", updateActionbarBorders)
        hooksecurefunc(btn, "SetPoint", function(_, _, parent)
            if parent ~= fmMultibar then
                AnchorToBar(btn, fmMultibar, btn.gwX, -btn.gwY)
            end
        end)
    end
    GW.LayoutMultibar(fmMultibar)

    -- to keep actionbutton style after spec switch
    fmMultibar:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    fmMultibar:SetScript("OnEvent", function()
        for _, btn in ipairs(fmMultibar.gw_Buttons) do
            setActionButtonStyle(btn:GetName())
        end
    end)

    RegisterMovableFrame(fmMultibar, OPTION_SHOW_ACTION_BAR:format(index + 1), "actionbars.bars." .. barName, BINDING_HEADER_ACTIONBAR, nil, {GW.MoverOption.Scale}, isBottomBar, GW.FlyoutDirection)
    -- the main bar layout manager positions the movers of the bottom bars
    if index == 1 then
        lm:RegisterMultiBarLeft(fmMultibar)
    elseif index == 2 then
        lm:RegisterMultiBarRight(fmMultibar)
    end

    fmMultibar:ClearAllPoints()
    fmMultibar:SetPoint("TOPLEFT", fmMultibar.gwMover)
    hooksecurefunc(fmMultibar, "SetPoint", function(_, _, anchor)
        if anchor ~= fmMultibar.gwMover then
            AnchorToBar(fmMultibar, fmMultibar.gwMover, 0, 0)
        end
    end)

    -- set fader logic
    GW.CreateActionBarFaderAnim(fmMultibar, isBottomBar)

    -- disable default multibar behaviors
    multibar:UnregisterAllEvents()
    multibar:SetScript("OnUpdate", nil)
    multibar:SetScript("OnShow", nil)
    multibar:SetScript("OnHide", nil)
    multibar:EnableMouse(false)
    multibar:SetMovable(1)
    multibar:SetUserPlaced(true)
    multibar:SetMovable(0)
    if not GW.isModern then
        multibar.ignoreFramePositionManager = true
    end

    GW.FlyoutDirection(fmMultibar)
    GW.SetSecureShown(fmMultibar, true)

    return fmMultibar
end

local function RefreshButton(btn)
    btn.gw_ShowMacroName = GW.settings.actionbars.showMacroNames
    GW.UpdateMacroName(btn)
    updateActionbarBorders(btn)
    GW.UpdateHotkey(btn)
end

function GW.UpdateMultibarButtons()
    if not mainBar then return end
    for i = 1, 7 do
        local bar = mainBar["gw_Bar" .. i]
        if bar and bar.gw_IsEnabled then
            if not mainBar.gw_IsSkinOnly then
                GW.CombatQueue:RunOrQueue("LayoutMultibar" .. i, GW.LayoutMultibar, {bar})
            end
            for _, btn in ipairs(bar.gw_Buttons) do
                RefreshButton(btn)
            end
        end
    end
end

function GW.UpdateMainBarHot()
    if not mainBar then return end
    if not mainBar.gw_IsSkinOnly then
        LayoutMainBar()
    end
    for _, btn in ipairs(mainBar.gw_Buttons) do
        RefreshButton(btn)
    end
end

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

local function ForEachEnabledButton(handler)
    for i = 0, 7 do
        local bar = i == 0 and mainBar or mainBar["gw_Bar" .. i]
        if bar and bar.gw_IsEnabled then
            for _, btn in ipairs(bar.gw_Buttons) do
                handler(btn, i == 0)
            end
        end
    end
end

local function UpdateBinding(btn, isMain)
    updateActionbarBorders(btn)
    GW.UpdateHotkey(btn)
    GW.FixHotKeyPosition(btn, false, false, isMain)
end

local function OnEvent(_, event, ...)
    if event == "ACTION_RANGE_CHECK_UPDATE" then
        UpdateRange(...)
    elseif event == "UPDATE_BINDINGS" then
        ForEachEnabledButton(UpdateBinding)
    elseif event == "ACTIONBAR_SHOWGRID" or event == "ACTIONBAR_HIDEGRID" then
        local showGrid = event == "ACTIONBAR_SHOWGRID"
        ForEachEnabledButton(function(btn)
            btn.gw_ShowGrid = showGrid
            if showGrid then
                setButtonBackgroundAlpha(btn, 1)
                GW.UpdateHotkey(btn)
            else
                updateActionbarBorders(btn)
            end
        end)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        -- a set swap fires the event once per slot, the borders are colored once afterwards
        if not equipUpdatePending then
            equipUpdatePending = true
            C_Timer.After(0.05, ColorEquippedBorders)
        end
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        GW.ActionBarFadeCheck(mainBar, event == "PLAYER_REGEN_DISABLED")
    else
        -- keep actionbutton style
        for _, btn in ipairs(mainBar.gw_Buttons) do
            setActionButtonStyle(btn:GetName())
            GW.FixHotKeyPosition(btn, nil, nil, true)
        end
    end
end

function GW.LoadActionBars(lm, skinOnly)
    if skinOnly then
        skinMainBar()
    else
        updateMainBar()
    end
    for i, bar in ipairs(MULTIBARS) do
        mainBar["gw_Bar" .. i] = skinOnly and skinMultiBar(bar[1]) or updateMultiBar(lm, i, bar[1], bar[2])
    end
    GW.WatchActionBarChanges()

    local eventFrame = CreateFrame("Frame")
    eventFrame:SetScript("OnEvent", OnEvent)
    eventFrame:RegisterEvent("ACTION_RANGE_CHECK_UPDATE")
    eventFrame:RegisterEvent("UPDATE_BINDINGS")
    eventFrame:RegisterEvent("ACTIONBAR_SHOWGRID")
    eventFrame:RegisterEvent("ACTIONBAR_HIDEGRID")
    if skinOnly then return end

    eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
    eventFrame:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")

    GW.RegisterScaleFrame(mainBar)
    hooksecurefunc(SpellFlyout, "Toggle", GW.ChangeFlyoutStyle)

    -- do stuff to other pieces of the blizz UI
    hideBlizzardsActionbars()
    GW.SetupEmptySlots(mainBar)
    GW.CreateStanceBar()
    setLeaveVehicleButton()

    -- trigger the hotkeyfix after login for loading issues
    if not GW.isModern and not GW.Mists then
        C_Timer.After(7, function() ForEachEnabledButton(UpdateBinding) end)
    end
end
