---@class GW2
local GW = select(2, ...)

local MIN_ALPHA, MAX_ALPHA = 0.35, 1
local onRangeObjects, onRangeFrame = {}, nil
local pendingFrameHooks = {}
local createFrameHooked = false

local function GetMouseFocus(self, element)
    if GW.DoesAncestryIncludeAny(self, GetMouseFoci()) then
        return true
    end

    if element.correspondingFrames then
        for _, frameName in ipairs(element.correspondingFrames) do
            local frame = _G[frameName]
            if frame then
                if GW.DoesAncestryIncludeAny(frame, GetMouseFoci()) then
                    return true
                end
            end
        end
    end
    return false
end

local function ClearTimers(element)
    if element.configTimer then
        element.configTimer:Cancel()
        element.configTimer = nil
    end
end
local function UpdateRange(self, unit)
    local element = self.Fader
    local isEligible = UnitIsConnected(unit) and UnitInParty(unit)
    local inRange
    if GW.isModern then element.RangeAlpha = nil end
    if isEligible then
        inRange = UnitInRange(unit)
        if GW.isModern then
            self:SetAlphaFromBoolean(inRange, element.MaxAlpha, element.MinAlpha)
            if element.correspondingFrames then
                for _, frameName in ipairs(element.correspondingFrames) do
                    local frame = _G[frameName]
                    if frame and frame.shouldShow then
                        frame:SetAlphaFromBoolean(inRange, element.MaxAlpha, element.MinAlpha)
                    end
                end
            end
        else
            if not inRange then
                element.RangeAlpha = element.MinAlpha
            else
                element.RangeAlpha = element.MaxAlpha
            end
        end
    else
        if GW.isModern then
            self:SetAlphaFromBoolean(isEligible, element.MaxAlpha, element.MaxAlpha)
        else
            element.RangeAlpha = element.MaxAlpha
        end
    end
end

local function ToggleAlpha(self, element, endAlpha)
    local name = element.gwAnimationName
    if element.currentAlpha == endAlpha and (GW.IsAnimating(name, endAlpha)
        or (not GW.IsAnimating(name) and math.abs(self:GetAlpha() - endAlpha) < 0.01)) then
        return
    end

    element:ClearTimers()

    if element.Smooth then
        GW.AddToAnimation(element.gwAnimationName, self:GetAlpha(), endAlpha, GetTime(), element.Smooth, function(p) self:SetAlpha(p) end, 1)
        if element.correspondingFrames then
            for _, frameName in ipairs(element.correspondingFrames) do
                local frame = _G[frameName]
                if frame and frame.shouldShow then
                    GW.AddToAnimation(frame:GetDebugName(), frame:GetAlpha(), endAlpha, GetTime(), element.Smooth, function(p) frame:SetAlpha(p) end, 1)
                    if frame.UpdateAlphaFader then frame.UpdateAlphaFader(endAlpha) end
                end
            end
        end
    else
        self:SetAlpha(endAlpha)
        if element.correspondingFrames then
            for _, frameName in ipairs(element.correspondingFrames) do
                local frame = _G[frameName]
                if frame and frame.shouldShow then
                    frame:SetAlpha(endAlpha)
                    if frame.UpdateAlphaFader then frame.UpdateAlphaFader(endAlpha) end
                end
            end
        end
    end

    element.currentAlpha = endAlpha
end

local isGliding = false
local function Update(self, event, unit)
    if not self:IsVisible() then return end

    local element = self.Fader
    if self.isForced or (not element or not element.count or element.count <= 0) then
        self:SetAlpha(1)
        if element.correspondingFrames then
            for _, frameName in ipairs(element.correspondingFrames) do
                local frame = _G[frameName]
                if frame and frame.shouldShow then
                    frame:SetAlpha(1)
                    if frame.UpdateAlphaFader then frame.UpdateAlphaFader(1) end
                end
            end
        end
        return
    elseif element.Range and (event ~= "OnRangeUpdate" and event ~= "UNIT_IN_RANGE_UPDATE") then
        return
    end

    -- stuff for Skyriding
    if GW.Retail then
        if event == "ForceUpdate" then
            isGliding = C_PlayerInfo.GetGlidingInfo()
        elseif event == "PLAYER_IS_GLIDING_CHANGED" then
            isGliding = unit -- unit is true/false with the event being PLAYER_IS_GLIDING_CHANGED
        end
    end

    -- try to get the unit from the parent
    if not unit or type(unit) ~= "string" then
        unit = self.gwUnit
    end

    -- range fader
    if element.Range then
        UpdateRange(self, unit)
        if element.RangeAlpha then
            ToggleAlpha(self, element, element.RangeAlpha)
        end

        return
    end

    local currentHealth = UnitHealth(unit)
    local endAlpha
    -- normal fader
    if (element.Casting and (UnitCastingInfo(unit) or UnitChannelInfo(unit))) or
        (element.Combat and UnitAffectingCombat(unit)) or
        (element.PlayerTarget and GW.UnitExists("target")) or
        (element.UnitTarget and GW.UnitExists(unit .. "target")) or
        (element.DynamicFlight and GW.Retail and not isGliding) or
        (element.Health and GW.NotSecretValue(currentHealth) and (currentHealth < UnitHealthMax(unit))) or
        (element.Vehicle and (GW.Retail or GW.Mists) and UnitHasVehicleUI(unit)) or
        (element.Hover and GetMouseFocus(self, element))
    then
        endAlpha = element.MaxAlpha
    else
        endAlpha = element.MinAlpha
    end

    -- the polling of targettarget and focustarget only acts on a change
    if event == "OnUpdate" and endAlpha == element.currentAlpha then return end
    ToggleAlpha(self, element, endAlpha)
end

local function ForceUpdate(element, event)
    return Update(element.__owner, event or "ForceUpdate", element.__owner.gwUnit)
end

local function OnRangeUpdate(frame, elapsed)
    frame.timer = (frame.timer or 0) + elapsed

    if (frame.timer >= .20) then
        for _, object in next, onRangeObjects do
            if object:IsVisible() then
                object.Fader:ForceUpdate('OnRangeUpdate')
            end
        end

        frame.timer = 0
    end
end

local function HoverScript(self)
    local fader = self.Fader
    if fader and fader.HoverHooked == 1 then
        fader:ForceUpdate("HoverScript")
    end
end

local function TargetScript(self)
    local fader = self.Fader
    if fader and fader.TargetHooked == 1 then
        if self:IsShown() then
            fader:ForceUpdate("TargetScript")
        else
            self:SetAlpha(0)
            for _, frameName in ipairs(fader.correspondingFrames) do
                local frame = _G[frameName]
                if frame and frame.shouldShow then
                    frame:SetAlpha(0)
                    if frame.UpdateAlphaFader then frame.UpdateAlphaFader(0) end
                end
            end
        end
    end
end

local options = {
    Range = {
        enable = function(self)
            --if GW.Retail then
            --    self:RegisterEvent("UNIT_IN_RANGE_UPDATE", Update)
            --else
                if not onRangeFrame then
                    onRangeFrame = CreateFrame('Frame')
                    onRangeFrame:SetScript('OnUpdate', OnRangeUpdate)
                end

                onRangeFrame:Show()
                tinsert(onRangeObjects, self)
            --end
        end,
        disable = function(self)
            --if GW.Retail then
            --    self:UnregisterEvent('UNIT_IN_RANGE_UPDATE', Update)
            --else
                if onRangeFrame then
                    for idx, obj in next, onRangeObjects do
                        if obj == self then
                            self.Fader.RangeAlpha = nil
                            tremove(onRangeObjects, idx)
                            break
                        end
                    end

                    if #onRangeObjects == 0 then
                        onRangeFrame:Hide()
                    end
                end
            --end
        end,
    },
    Hover = {
        enable = function(self)
            if not self.HoverHooked then
                local Frame = self.__owner
                Frame:HookScript("OnEnter", HoverScript)
                Frame:HookScript("OnLeave", HoverScript)
            end

            self.HoverHooked = 1 -- on state
        end,
        disable = function(self)
            if self.HoverHooked == 1 then
                self.HoverHooked = 0 -- off state
            end
        end
    },
    Target = { --[[UnitTarget, PlayerTarget]]
        enable = function(self)
            if not self.TargetHooked then
                self:HookScript("OnShow", TargetScript)
                self:HookScript("OnHide", TargetScript)
            end

            self.TargetHooked = 1 -- on state

            if not self:IsShown() then
                self:SetAlpha(0)
            end

            self:RegisterUnitEvent("UNIT_TARGET", self.__owner.gwUnit)
            self:RegisterEvent("PLAYER_TARGET_CHANGED")
            self:RegisterEvent("PLAYER_FOCUS_CHANGED")
        end,
        events = {"UNIT_TARGET","PLAYER_TARGET_CHANGED","PLAYER_FOCUS_CHANGED"},
        disable = function(self)
            if self.TargetHooked == 1 and not self.UnitTarget and not self.PlayerTarget then
                self.TargetHooked = 0 -- off state
            end
        end
    },
    Combat = {
        enable = function(self)
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
            self:RegisterEvent("PLAYER_REGEN_DISABLED")
            self:RegisterEvent("PLAYER_TARGET_CHANGED")
            self:RegisterUnitEvent("UNIT_FLAGS", self.__owner.gwUnit)
        end,
        events = {"PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","UNIT_FLAGS","PLAYER_TARGET_CHANGED"}
    },
    Casting = {
        enable = function(self)
            self:RegisterUnitEvent("UNIT_SPELLCAST_START", self.__owner.gwUnit)
            self:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", self.__owner.gwUnit)
            self:RegisterUnitEvent("UNIT_SPELLCAST_STOP", self.__owner.gwUnit)
            self:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", self.__owner.gwUnit)
            self:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", self.__owner.gwUnit)
            self:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", self.__owner.gwUnit)

            if GW.Retail then
                self:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_START", self.__owner.gwUnit)
                self:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_STOP", self.__owner.gwUnit)
            end
        end,
        events = {"UNIT_SPELLCAST_START","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_STOP","UNIT_SPELLCAST_INTERRUPTED","UNIT_SPELLCAST_CHANNEL_START","UNIT_SPELLCAST_CHANNEL_STOP"}
    },
    Health = {
        enable = function(self)
            if GW.Classic or GW.TBC then
                self:RegisterUnitEvent("UNIT_HEALTH_FREQUENT", self.__owner.gwUnit)
            end

            self:RegisterUnitEvent("UNIT_HEALTH", self.__owner.gwUnit)
            self:RegisterUnitEvent("UNIT_MAXHEALTH", self.__owner.gwUnit)
        end,
        events = (GW.Classic or GW.TBC) and {'UNIT_HEALTH_FREQUENT','UNIT_HEALTH','UNIT_MAXHEALTH'} or {'UNIT_HEALTH','UNIT_MAXHEALTH'}
    },
    MinAlpha = {
        countIgnored = true,
        enable = function(self, state)
            self.MinAlpha = state or MIN_ALPHA
        end
    },
    MaxAlpha = {
        countIgnored = true,
        enable = function(self, state)
            self.MaxAlpha = state or MAX_ALPHA
        end
    },
    Smooth = {countIgnored = true},
}

if GW.Retail then
    tinsert(options.Casting.events, "UNIT_SPELLCAST_EMPOWER_START")
    tinsert(options.Casting.events, "UNIT_SPELLCAST_EMPOWER_STOP")
    options.DynamicFlight = {
        enable = function(self)
            self:RegisterEvent("PLAYER_IS_GLIDING_CHANGED")
        end,
        events = {"PLAYER_IS_GLIDING_CHANGED"}
    }
end

if GW.Retail or GW.Mists then
    options.Vehicle = {
        enable = function(self)
            self:RegisterUnitEvent("UNIT_ENTERED_VEHICLE", self.__owner.gwUnit)
            self:RegisterUnitEvent("UNIT_EXITED_VEHICLE", self.__owner.gwUnit)
        end,
        events = {"UNIT_ENTERED_VEHICLE","UNIT_EXITED_VEHICLE"}
    }
end

-- the settings only offer the options this client has
function GW.IsFrameFaderOptionAvailable(option)
    return options[option] ~= nil
end

local function CountOption(element, state, oldState)
    if state and not oldState then
        element.count = (element.count or 0) + 1
    elseif oldState and element.count and not state then
        element.count = element.count - 1
    end
end

local function IsEventInUse(element, event)
    for name, option in pairs(options) do
        local isActive = element[name] or name == "Target" and (element.UnitTarget or element.PlayerTarget)
        if isActive and option.events and tContains(option.events, event) then
            return true
        end
    end
    return false
end

local function SetOption(element, opt, state)
    local option = ((opt == "UnitTarget" or opt == "PlayerTarget") and "Target") or opt
    local oldState = element[opt]

    if option and options[option] and (oldState ~= state) then
        element[opt] = state

        if state then
            if options[option].enable then
                options[option].enable(element, state)
            end
        else
            if options[option].events and next(options[option].events) then
                for _, event in ipairs(options[option].events) do
                    if not IsEventInUse(element, event) then
                        element:UnregisterEvent(event)
                    end
                end
            end

            if options[option].disable then
                options[option].disable(element)
            end
        end

        if not options[option].countIgnored then
            CountOption(element, state, oldState)
        end
    end
end

local function AddCorrespondingFrames(element, frameName)
    if not tContains(element.correspondingFrames, frameName) then
        tinsert(element.correspondingFrames, frameName)
    end
    if element.Hover then
        if not element._faderHookedFrames[frameName] then
            local frame = _G[frameName]
            if frame then
                frame:HookScript("OnEnter", function() HoverScript(element.__owner) end)
                frame:HookScript("OnLeave", function() HoverScript(element.__owner) end)
                element._faderHookedFrames[frameName] = true
            else
                pendingFrameHooks[frameName] = pendingFrameHooks[frameName] or {}
                tinsert(pendingFrameHooks[frameName], element)

                if not createFrameHooked then
                    hooksecurefunc("CreateFrame", function(_, name)
                        if not name then return end
                        local list = pendingFrameHooks[name]
                        if not list then return end
                        local created = _G[name]
                        if not created then return end

                        for _, el in ipairs(list) do
                            if not el._faderHookedFrames[name] then
                                created:SetScript("OnEnter", function() HoverScript(el.__owner) end)
                                created:SetScript("OnLeave", function() HoverScript(el.__owner) end)
                                el._faderHookedFrames[name] = true
                            end
                        end
                        pendingFrameHooks[name] = nil
                    end)
                    createFrameHooked = true
                end
            end
        end
    end
end

local function IsEnabled(self)
    return self.enabled
end

local function Enable(self)
    if not self.Fader then
        self.Fader = CreateFrame("Frame")
    end
    self.Fader.__owner = self
    self.Fader.gwAnimationName = self:GetDebugName()
    self.Fader.ForceUpdate = ForceUpdate
    self.Fader.SetOption = SetOption
    self.Fader.AddCorrespondingFrames = AddCorrespondingFrames
    self.Fader.ClearTimers = ClearTimers
    self.Fader.IsEnabled = IsEnabled

    self.Fader.MinAlpha = MIN_ALPHA
    self.Fader.MaxAlpha = MAX_ALPHA
    self.Fader.currentAlpha = MIN_ALPHA

    self.Fader.correspondingFrames = self.Fader.correspondingFrames or {}
    self.Fader._faderHookedFrames = self.Fader._faderHookedFrames or {}

    self.Fader:SetScript("OnEvent", function(_, event, ...) Update(self, event, ...) end)
    self.Fader.enabled = true

    if not self.Fader.gwShowHooked then
        self:HookScript("OnShow", function(frame)
            if frame.Fader.enabled then
                frame.Fader:ForceUpdate("OnShow")
            end
        end)
        self.Fader.gwShowHooked = true
    end
end

local function Disable(self)
    if self.Fader then
        for opt in pairs(options) do
        if opt == "Target" then
                self.Fader:SetOption("UnitTarget")
                self.Fader:SetOption("PlayerTarget")
            else
                self.Fader:SetOption(opt)
            end
        end

        wipe(self.Fader._faderHookedFrames or {})
        wipe(self.Fader.correspondingFrames or {})
        self.Fader.count = nil
        self.Fader:ClearTimers()
        GW.AddToAnimation(self:GetDebugName(), self:GetAlpha(), 1, GetTime(), 0.33, function(p) self:SetAlpha(p) end, 1)

        self.Fader:SetScript("OnEvent", nil)
        self.Fader.enabled = false
    end
end

local FADER_CONDITIONS = {"Hover", "Combat", "Casting", "DynamicFlight", "Health", "Vehicle", "UnitTarget", "PlayerTarget"}

-- ...: names of frames that fade along with this one
function GW.ApplyFrameFader(frame, settings, ...)
    local isActive = false
    for _, condition in ipairs(FADER_CONDITIONS) do
        isActive = isActive or settings[condition:lower()]
    end

    if isActive then
        Enable(frame)
        for _, condition in ipairs(FADER_CONDITIONS) do
            frame.Fader:SetOption(condition, settings[condition:lower()])
        end
        frame.Fader:SetOption("Smooth", settings.smooth > 0 and settings.smooth or nil)
        frame.Fader:SetOption("MinAlpha", settings.minAlpha)
        frame.Fader:SetOption("MaxAlpha", settings.maxAlpha)
        for _, frameName in ipairs({...}) do
            frame.Fader:AddCorrespondingFrames(frameName)
        end

        frame.Fader:ClearTimers()
        frame.Fader.configTimer = C_Timer.NewTimer(0.25, function() frame.Fader:ForceUpdate() end)
    else
        Disable(frame)
    end
end
