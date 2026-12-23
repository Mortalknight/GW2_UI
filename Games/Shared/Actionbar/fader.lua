---@class GW2
local GW = select(2, ...)

-- fader logic
local fadeTime = 0.1

local function fadeIn_OnFinished(self)
    local bar = self:GetParent()
    for i = 1, 12 do
        bar.gw_Buttons[i].cooldown:SetDrawBling(true)
    end
    if bar.gw_StateTrigger then
        EventRegistry:TriggerEvent("GW2_UI.ActionBarStateChanged")
    end
    bar:SetAlpha(1.0)
end

local MULTIBAR_FADE_ORDER = {"MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7"}

local function actionBarFrameShow(f, instant)
    f.gw_FadeOut:Stop()
    f.gw_FadeIn:Stop()

    f.gw_FadeShowing = true
    if f.gw_StateTrigger then
        EventRegistry:TriggerEvent("GW2_UI.ActionBarStateChanged")
    end

    if instant then
        fadeIn_OnFinished(f.gw_FadeIn)
    else
        f.gw_FadeIn:Play()
    end
end

local function fadeOut_OnFinished(self)
    local bar = self:GetParent()
    if bar.gw_StateTrigger then
        EventRegistry:TriggerEvent("GW2_UI.ActionBarStateChanged")
    end
    bar:SetAlpha(0.0)
end

local function actionBarFrameHide(f, instant)
    f.gw_FadeOut:Stop()
    f.gw_FadeIn:Stop()

    f.gw_FadeShowing = false
    for i = 1, 12 do
        f.gw_Buttons[i].cooldown:SetDrawBling(false)
    end

    if instant then
        fadeOut_OnFinished(f.gw_FadeOut)
    else
        f.gw_FadeOut:Play()
    end
end

-- the main bar carries the skyriding, vehicle and possess abilities, it only hides on its normal page
local function IsMainBarHiddenWhileMounted()
    local settings = GW.settings.actionbars.mainBar
    if not settings.hideMounted or not (IsMounted() or UnitInVehicle("player")) then
        return false
    end
    if settings.hideSkyriding and C_PlayerInfo.GetGlidingInfo and select(2, C_PlayerInfo.GetGlidingInfo()) then
        return true
    end
    return not (C_ActionBar.HasBonusActionBar() or C_ActionBar.HasVehicleActionBar() or C_ActionBar.HasOverrideActionBar() or C_ActionBar.IsPossessBarVisible())
end

-- our multibars show and hide through a secure driver: blizzards override, vehicle and pet battle bars where the
-- client has them, per bar combat and mounts, and "hover" for the mouse over modes. A hidden bar takes no clicks,
-- so a hover bar is shown by a secure detector and hidden again by blizzards secure auto hide. The detector takes
-- no clicks and hides while the bar shows; for bar 2 it lies above the pet frame, which covers that bar while hidden.
-- "combathide" keeps the space of the bar in the bar layout
local VISIBILITY_SNIPPET = [=[
    local detector = self:GetFrameRef("gw_HoverDetector")
    if newstate == "show" then
        self:UnregisterAutoHide()
        self:SetAttribute("gw_KeepSpace", false)
        if self:GetAttribute("gw_WasShowing") then
            self:Show()
        end
    else
        if self:IsShown() then
            self:SetAttribute("gw_WasShowing", true)
        end
        -- before the hide, its relayout reads it
        self:SetAttribute("gw_KeepSpace", newstate == "combathide" and self:GetAttribute("gw_WasShowing") == true)
        self:Hide()
    end
    if newstate == "hover" and self:GetAttribute("gw_WasShowing") then
        detector:Show()
    else
        detector:Hide()
    end
]=]

local HOVER_SNIPPET = [=[
    local bar = self:GetFrameRef("gw_Bar")
    if bar:GetAttribute("state-gwvisibility") == "hover" and bar:GetAttribute("gw_WasShowing") then
        bar:Show()
        bar:RegisterAutoHide(0.5)
        -- the pet frame and the auras move up over bars 2 and 3 while those show, reaching them must not hide the bar
        for i = 1, 2 do
            local with = bar:GetFrameRef("gw_AutoHideWith" .. i)
            if with and with:IsVisible() and not with:GetAttribute("isMoved") then
                bar:AddToAutoHide(with)
            end
        end
        self:Hide()
    end
]=]

local BAR_HIDE_SNIPPET = [=[
    -- not when only a parent hides it (Alt+Z), the bar stays shown then
    if not self:IsShown() and self:GetAttribute("state-gwvisibility") == "hover" and self:GetAttribute("gw_WasShowing") then
        self:GetFrameRef("gw_HoverDetector"):Show()
    end
]=]

-- the flyout hangs on its button, outside the bar; blizzard lays it out before it shows, so a hover bar can take
-- its area into the auto hide right away. Leaving both hides the bar, and the flyout closes with it
local FLYOUT_SNIPPET = [=[
    local button = self:GetParent()
    local bar = button and button:GetParent()
    if bar and bar:GetAttribute("state-gwvisibility") == "hover" and bar:IsShown() then
        bar:RegisterAutoHide(0.5)
        for i = 1, 2 do
            local with = bar:GetFrameRef("gw_AutoHideWith" .. i)
            if with and with:IsVisible() and not with:GetAttribute("isMoved") then
                bar:AddToAutoHide(with)
            end
        end
        bar:AddToAutoHide(self)
    end
]=]

local flyoutWrapped = false
local function WrapSpellFlyout()
    if flyoutWrapped or not SpellFlyout then
        return
    end
    flyoutWrapped = true
    SecureHandlerWrapScript(SpellFlyout, "OnShow", CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate"), FLYOUT_SNIPPET)
end

local function RefreshMultibarVisibility(bar)
    -- a reload in combat leaves the bar without its driver until now
    if not bar.gw_HoverDetector then
        GW.UpdateMultibarVisibility(bar)
        return
    end
    bar:Execute(format("local newstate = %q\n", bar:GetAttribute("state-gwvisibility") or "show") .. VISIBILITY_SNIPPET)
end

function GW.UpdateMultibarVisibility(bar)
    if InCombatLockdown() or not bar.gw_IsGwFrame then
        return
    end
    local settings = GW.settings.actionbars.bars[bar.originalBarName]
    local conditions = bar.gw_HideForOverride and "[overridebar] hide; [vehicleui] hide; [petbattle] hide; [possessbar,@vehicle,exists] hide; " or ""
    if settings.fade == "HIDE_IN_COMBAT" then
        conditions = conditions .. "[combat] combathide; "
    end
    if settings.hideMounted then
        conditions = conditions .. "[mounted] hide; [@vehicle,exists] hide; "
    end
    if settings.fade == "INCOMBAT" then
        conditions = conditions .. "[combat] show; hover"
    elseif settings.fade == "MOUSE_OVER" then
        conditions = conditions .. "hover"
    else
        conditions = conditions .. "show"
    end

    if not bar.gw_HoverDetector then
        WrapSpellFlyout()
        local detector = CreateFrame("Frame", nil, UIParent, "SecureHandlerEnterLeaveTemplate")
        detector:SetAllPoints(bar)
        if bar.originalBarName == "MultiBarBottomLeft" then
            detector:SetFrameStrata("HIGH")
        else
            detector:SetFrameStrata(bar:GetFrameStrata())
            detector:SetFrameLevel(math.max(0, bar:GetFrameLevel() - 1))
        end
        detector:EnableMouse(true)
        detector:SetMouseClickEnabled(false)
        detector:Hide()
        detector:SetFrameRef("gw_Bar", bar)
        detector:SetAttribute("_onenter", HOVER_SNIPPET)
        bar:SetFrameRef("gw_HoverDetector", detector)
        bar.gw_HoverDetector = detector
        bar:SetAttribute("gw_WasShowing", bar:IsShown())
        bar:SetAttribute("_onstate-gwvisibility", VISIBILITY_SNIPPET)
        SecureHandlerWrapScript(bar, "OnHide", bar, BAR_HIDE_SNIPPET)
    end
    RegisterStateDriver(bar, "gwvisibility", conditions)
    RefreshMultibarVisibility(bar)
end

-- blizzard shows an empty button only with "always show buttons" or while something is dragged; our hiding took the
-- drag events from its bars, they get them back, and a stand-in on the bar keeps the empty slot look otherwise
local emptySlotButtons = {}

-- a button above the icon count of blizzards or our bar is hidden too, but is no empty slot
local function UpdateEmptySlot(btn)
    local bar = btn.bar
    local usable = not (bar and bar.numButtonsShowable and btn.index and btn.index > bar.numButtonsShowable)
    btn.gw_EmptySlot:SetShown(usable and not btn:GetAttribute("statehidden") and not GW.settings.actionbars.hideEmptySlots and not btn:IsShown())
end

-- columns and rows of an extra bar, the settings preview uses them too
function GW.GetMultibarSize(settings)
    local count = settings.numButtons
    local rows = math.ceil(count / settings.ButtonsPerRow)
    return settings.orientation == "VERTICAL" and math.ceil(count / rows) or math.min(count, settings.ButtonsPerRow), rows
end

function GW.GetMultibarCell(settings, i)
    local _, rows = GW.GetMultibarSize(settings)
    local column, row = (i - 1) % settings.ButtonsPerRow, math.floor((i - 1) / settings.ButtonsPerRow)
    if settings.orientation == "VERTICAL" then
        column, row = math.floor((i - 1) / rows), (i - 1) % rows
    end
    return column, settings.invert and rows - 1 - row or row
end

function GW.LayoutMultibar(bar)
    local settings = GW.settings.actionbars.bars[bar.originalBarName]
    local step = settings.size + GW.settings.actionbars.multibarMargin
    local columns, rows = GW.GetMultibarSize(settings)

    for i, btn in ipairs(bar.gw_Buttons) do
        local column, row = GW.GetMultibarCell(settings, i)
        btn.gwX = column * step
        btn.gwY = row * step
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", bar, "TOPLEFT", btn.gwX, -btn.gwY)

        -- blizzard keeps buttons with this attribute hidden, the secure show and hide set it
        local hidden = i > settings.numButtons
        if hidden ~= (btn:GetAttribute("statehidden") == true) then
            if hidden or i <= btn.bar.numButtonsShowable and (btn:HasAction() or btn:GetShowGrid()) then
                GW.SetSecureShown(btn, not hidden)
            else
                GW.SetSecureAttribute(btn, "statehidden", nil)
            end
            if btn.gw_EmptySlot then
                UpdateEmptySlot(btn)
            end
        end
    end

    -- the layout manager moves bars 2 and 3 outward by the columns that would reach over the health globe
    bar:SetAttribute("gw_ExtraWidth", math.max(0, columns - 6) * step)
    bar:SetSize(columns * step, rows * step)
    if bar.gwMover then
        bar.gwMover:SetSize(bar:GetSize())
    end
end

function GW.UpdateEmptySlots()
    local alpha = tonumber(GW.settings.actionbars.backgroundAlpha)
    for _, btn in ipairs(emptySlotButtons) do
        btn.gw_EmptySlot:SetAlpha(alpha)
        UpdateEmptySlot(btn)
    end
end

-- blizzard anchors its button dividers to the buttons, with a layout that keeps the bar art they would show on our bar
local function HideDividers(bar)
    if not bar.HorizontalDividersPool then return end
    for divider in bar.HorizontalDividersPool:EnumerateActive() do
        divider:Hide()
    end
    for divider in bar.VerticalDividersPool:EnumerateActive() do
        divider:Hide()
    end
end

function GW.SetupEmptySlots(mainBar)
    if MainActionBar.UpdateDividers then
        hooksecurefunc(MainActionBar, "UpdateDividers", HideDividers)
        HideDividers(MainActionBar)
    end

    for _, name in ipairs(GW.GridActionBars) do
        local bar = _G[name]
        if bar and bar.showGridEventName then
            bar:RegisterEvent(bar.showGridEventName)
            bar:RegisterEvent(bar.hideGridEventName)
        end
    end

    for i = 0, 7 do
        local bar = i == 0 and mainBar or mainBar["gw_Bar" .. i]
        for j = 1, 12 do
            local btn = bar and bar.gw_Buttons[j]
            if btn then
                local slot = CreateFrame("Frame", nil, bar, "GwActionButtonBackdropTmpl")
                slot:ClearAllPoints()
                slot:SetPoint("TOPLEFT", btn, "TOPLEFT", -1, 1)
                slot:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, -1)
                btn.gw_EmptySlot = slot
                btn:HookScript("OnShow", UpdateEmptySlot)
                btn:HookScript("OnHide", UpdateEmptySlot)
                UpdateEmptySlot(btn)
                emptySlotButtons[#emptySlotButtons + 1] = btn
            end
        end
    end
    GW.UpdateEmptySlots()
end

function GW.UpdateAllMultibarVisibility()
    local fmActionbar = GwMainActionBar or MainActionBar
    for i = 1, 7 do
        local bar = fmActionbar and fmActionbar["gw_Bar" .. i]
        if bar then
            GW.UpdateMultibarVisibility(bar)
        end
    end
end

-- gw_DirtySetting - set on load and by TrackActionBarChanges; indicates we are pending changes; handled out of combat and then reset
-- bar.gw_IsEnabled - set by TrackActionBarChanges; directly tracks if bars are enabled or not; disabled bars never show
function GW.ActionBarFadeCheck(self, forceCombat)
    local testFlyout
    if SpellFlyout and SpellFlyout:IsShown() and SpellFlyout:GetParent() then
        testFlyout = SpellFlyout:GetParent():GetParent()
    end

    local inCombat = UnitAffectingCombat("player")
    if forceCombat then
        inCombat = true
    end

    local inLockdown = InCombatLockdown()
    local isDirty = self.gw_DirtySetting

    for i = 1, 8 do
        local f = i == 8 and self or self["gw_Bar" .. i]
        local fadeOption = i == 8 and GW.settings.actionbars.mainBar.fade or GW.settings.actionbars.bars[MULTIBAR_FADE_ORDER[i]].fade
        if f then
            if isDirty and not inLockdown and f ~= self then
                -- this should only be set after a bar setting change (including initial load)
                if f.gw_IsGwFrame then
                    GW.LayoutMultibar(f)
                    -- the visibility driver decides when an enabled bar shows
                    f:SetAttribute("gw_WasShowing", f.gw_IsEnabled == true)
                    if not f.gw_IsEnabled then
                        GW.SetSecureShown(f, false)
                    end
                    RefreshMultibarVisibility(f)
                else
                    GW.SetSecureShown(f, f.gw_IsEnabled == true)
                end
                if f.gw_IsEnabled then
                    actionBarFrameShow(f, true)
                else
                    actionBarFrameHide(f, true)
                end

                self.gw_DirtySetting = false
            else
                local inFocus = true
                if fadeOption == "MOUSE_OVER" or fadeOption == "INCOMBAT" then
                    if f:IsMouseOver() then
                        inFocus = true
                    else
                        inFocus = false
                    end
                end
                local isFlyout = false
                if testFlyout and testFlyout == f then
                    isFlyout = true
                end
                local curAlpha = f:GetAlpha()
                local busy = (f.gw_FadeIn:IsPlaying() or f.gw_FadeOut:IsPlaying())
                local forceHide = false
                if not f.gw_IsEnabled or (fadeOption == "HIDE_IN_COMBAT" and inCombat) or (f == self and IsMainBarHiddenWhileMounted()) then
                    forceHide = true
                end
                if f:IsShown() and not forceHide and ((inFocus and (fadeOption == "MOUSE_OVER" or fadeOption == "INCOMBAT") and not inCombat) or (inFocus or (inCombat and fadeOption == "INCOMBAT")) or isFlyout or fadeOption == "ALWAYS" or fadeOption == "HIDE_IN_COMBAT") then
                    -- should be showing
                    if not busy and curAlpha < 1.0 then
                        actionBarFrameShow(f)
                    end
                else
                    -- should not be showing
                    if not busy and curAlpha > 0.0 then
                        actionBarFrameHide(f, not f:IsShown())
                    end
                end
            end
        end
    end
end

function GW.CreateActionBarFaderAnim(self, state)
    self.gw_FadeOut = self:CreateAnimationGroup("fadeOut")
    self.gw_FadeIn = self:CreateAnimationGroup("fadeIn")
    self.gw_FadeOut:SetLooping("NONE")
    self.gw_FadeIn:SetLooping("NONE")
    self.gw_FadeOut:SetScript("OnFinished", fadeOut_OnFinished)
    self.gw_FadeIn:SetScript("OnFinished", fadeIn_OnFinished)

    local fadeOut = self.gw_FadeOut:CreateAnimation("Alpha")
    local fadeIn = self.gw_FadeIn:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1.0)
    fadeOut:SetToAlpha(0.0)
    fadeOut:SetDuration(fadeTime)
    fadeIn:SetFromAlpha(0.0)
    fadeIn:SetToAlpha(1.0)
    fadeIn:SetDuration(fadeTime)

    if state then
        self.gw_StateTrigger = true
    end
    local bar = self:GetParent()
    bar.gw_ElapsedTimer = -1
    bar.gw_FadeTimer = -1
end

function GW.TrackActionBarChanges()
    local fmActionbar = GwMainActionBar or MainActionBar
    if not fmActionbar then
        return
    end

    local toggles = {GetActionBarToggles()}
    local show1, show2, show3, show4, show5, show6, show7
    -- need explicit bool's because we test for nil as a separate case
    show1 = toggles[1] -- Bar 2
    show2 = toggles[2] -- Bar 3
    show3 = toggles[3] -- Bar 4
    show4 = toggles[4] -- Bar 5
    show5 = toggles[5] -- Bar 6
    show6 = toggles[6] -- Bar 7
    show7 = toggles[7] -- Bar 8

    -- set that we'll need to immediately re-calc visible bars and mainbar offset (happens in ActionBarFadeCheck)
    fmActionbar.gw_DirtySetting = true
    fmActionbar.gw_FadeTimer = -1
    fmActionbar.gw_ElapsedTimer = -1

    -- store the new enabled state for each multibar
    fmActionbar.gw_Bar1.gw_IsEnabled = show1
    fmActionbar.gw_Bar2.gw_IsEnabled = show2
    fmActionbar.gw_Bar3.gw_IsEnabled = show3
    fmActionbar.gw_Bar4.gw_IsEnabled = show4
    fmActionbar.gw_Bar5.gw_IsEnabled = show5
    fmActionbar.gw_Bar6.gw_IsEnabled = show6
    fmActionbar.gw_Bar7.gw_IsEnabled = show7

    fmActionbar.gw_IsEnabled = true
end

-- after a reconnect blizzards bar toggles can arrive after our load, so login and reload read them again
local loginWatcher = CreateFrame("Frame")
loginWatcher:SetScript("OnEvent", function(self, _, isInitialLogin, isReloadingUi)
    if isInitialLogin or isReloadingUi then
        self:UnregisterAllEvents()
        GW.TrackActionBarChanges()
    end
end)

function GW.WatchActionBarChanges()
    hooksecurefunc("SetActionBarToggles", function() C_Timer.After(1, GW.TrackActionBarChanges) end)
    loginWatcher:RegisterEvent("PLAYER_ENTERING_WORLD")
    GW.TrackActionBarChanges()
end
