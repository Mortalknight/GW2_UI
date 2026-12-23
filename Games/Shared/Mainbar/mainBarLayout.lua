---@class GW2
local GW = select(2, ...)

-- Layout manager for the mainbar cluster (pet bar, MultiBarBottomLeft/Right, buff and
-- debuff bars): a secure state driver repositions their MOVERS on combat/vehicle/
-- petbattle/override transitions. It has to be secure - protected frames hang on these
-- movers, and moving such an anchor mid combat is only allowed to secure execution.
--
-- This file is the SINGLE source of truth for the cluster positions. Every Register*
-- call kicks the secure handler once, so the frames land on their final position right
-- at login - there is no separate insecure login formula anymore (the old "position
-- mover" blocks in the per-flavor actionbars.lua were removed). The base coordinates
-- come from the mover defaults in defaults2.lua; only the deviations from those
-- defaults are the named constants below.

-- deviations from the defaults2.lua mover positions, applied while the frames sit at
-- their default position (isMoved unset):
local MULTIBAR_X_PLAYER_AS_TARGET = 316 -- bottom bars move inward when the player frame is centered as target frame
local MULTIBAR_Y_NO_XPBAR = 114         -- bottom bars move down when the XP bar module is disabled
local PET_X_PLAYER_AS_TARGET_SHIFT = 54 -- pet bar follows the left bottom bar inward
local PET_Y_ABOVE_BAR = 132             -- plus the bar height: pet bar sits above MultiBarBottomLeft while that bar is visible or keeps its space

-- same triggers, but for the insecure one-shot login positioning of the power bar and
-- the class power bar (they never move mid-session, so they stay outside the secure
-- snippet). The magnitudes deviate on purpose from the bar values above (52 vs 53/54) -
-- they are pixel-tuned per frame, do not "unify" them without checking in game.
local HUD_Y_NO_XPBAR_SHIFT = 14          -- power/class power move down when the XP bar module is disabled
local HUD_X_PLAYER_AS_TARGET_SHIFT = 52  -- power/class power shift sideways when the player frame is centered

-- returns the x/y login shift for the insecure HUD frames; direction is a
-- GW.Enum.HudShiftDirection value (Left = power bar, Right = class power)
local function GetHudClusterShift(direction)
    local xOff = GW.settings.unitframes.player.enabled and (HUD_X_PLAYER_AS_TARGET_SHIFT * direction) or 0
    local yOff = not GW.settings.hud.xpBar and HUD_Y_NO_XPBAR_SHIFT or 0
    return xOff, yOff
end
GW.GetHudClusterShift = GetHudClusterShift

local lm = {}

-- the pet frame over bar 2 and the auras over bar 3 keep the mouse over auto hide of their bar open
local function LinkAutoHide(bar, index, f)
    if bar and f then
        bar:SetFrameRef("gw_AutoHideWith" .. index, f)
    end
end

local function RelayoutOnScale(f)
    hooksecurefunc(f.gwMover, "SetScale", function() lm:onstate_None() end)
end

function lm:RegisterBuffFrame(f)
    local l = self.layoutFrame
    LinkAutoHide(self.mbrFrame, 1, f)
    l:SetFrameRef("buffs", f)
    l:SetFrameRef("buffs_mover", f.gwMover)
    self.buffFrame = f
    RelayoutOnScale(f)
    self:onstate_None()
end

function lm:RegisterDebuffFrame(f)
    local l = self.layoutFrame
    LinkAutoHide(self.mbrFrame, 2, f)
    l:SetFrameRef("debuffs", f)
    l:SetFrameRef("debuffs_mover", f.gwMover)
    self.debuffFrame = f
    RelayoutOnScale(f)
    -- same kick as buffs/pet: without it the debuff mover kept its default position
    -- until the first fade or combat, because the buff kick ran before this ref existed
    self:onstate_None()
end

-- a bar shown or hidden by its own driver or the mouse, also in combat, lays the pet and the buffs out again
local RELAYOUT_SNIPPET = [=[
    owner:RunAttribute("gw_Relayout")
]=]

local function WrapBarRelayout(l, f)
    SecureHandlerWrapScript(f, "OnShow", l, RELAYOUT_SNIPPET)
    SecureHandlerWrapScript(f, "OnHide", l, RELAYOUT_SNIPPET)
    f:HookScript("OnSizeChanged", function() lm:onstate_None() end)
end

function lm:RegisterMultiBarLeft(f)
    local l = self.layoutFrame
    WrapBarRelayout(l, f)
    LinkAutoHide(f, 1, self.petFrame)
    l:SetFrameRef("mbl", f)
    l:SetFrameRef("mbl_mover", f.gwMover)
    self.mblFrame = f
    RelayoutOnScale(f)
    -- kick the handler so the bar gets its login position from the secure formula -
    -- this replaces the old insecure "position mover" duplicate in actionbars.lua
    self:onstate_None()
end

function lm:RegisterMultiBarRight(f)
    local l = self.layoutFrame
    WrapBarRelayout(l, f)
    LinkAutoHide(f, 1, self.buffFrame)
    LinkAutoHide(f, 2, self.debuffFrame)
    l:SetFrameRef("mbr", f)
    l:SetFrameRef("mbr_mover", f.gwMover)
    self.mbrFrame = f
    RelayoutOnScale(f)
    self:onstate_None()
end

function lm:RegisterPetFrame(f)
    local l = self.layoutFrame
    LinkAutoHide(self.mblFrame, 1, f)
    l:SetFrameRef("pet", f)
    l:SetFrameRef("pet_mover", f.gwMover)
    self.petFrame = f
    RelayoutOnScale(f)
    self:onstate_None()
end

function lm:onstate_None()
    if InCombatLockdown() then
        return
    end
    -- if out of combat and not in the state driver, run the layout
    -- handler with "outcombat" state
    local l = self.layoutFrame
    if l:GetAttribute("currentHandlerState") == "none" then
        local c = "local newstate = 'outcombat'\n"
        c = c .. self.layoutFrame:GetAttribute("_onstate-barlayout")
        l:Execute(c)
    end
end

local onstate_Barlayout = [=[
    --print("layout manager new state", newstate)
    if newstate ~= "outcombat" then
        self:SetAttribute("currentHandlerState", newstate)
    end

    if self:GetAttribute("inMoveHudMode") then return end

    local uip = self:GetFrameRef("UIP")
    local mbr = self:GetFrameRef("mbr")
    local mbr_mover = self:GetFrameRef("mbr_mover")
    local mbl = self:GetFrameRef("mbl")
    local mbl_mover = self:GetFrameRef("mbl_mover")
    local bbar = self:GetFrameRef("buffs")
    local bbarmover = self:GetFrameRef("buffs_mover")
    local dbar = self:GetFrameRef("debuffs")
    local dbarmover = self:GetFrameRef("debuffs_mover")
    local pet = self:GetFrameRef("pet")
    local petmover = self:GetFrameRef("pet_mover")
    local mbX = self:GetAttribute("mbXOfs")
    local mbY = self:GetAttribute("mbYOfs")
    local petX = self:GetAttribute("petXOfs")
    local petY = self:GetAttribute("petYOfs")
    local petYAboveBar = self:GetAttribute("petYAboveBarOfs")
    -- a bar hidden only for the fight keeps its space
    local mblShown = mbl and (mbl:IsShown() or mbl:GetAttribute("gw_KeepSpace"))
    local mbrShown = mbr and (mbr:IsShown() or mbr:GetAttribute("gw_KeepSpace"))

    if mbl and not mbl:GetAttribute("isMoved") and pet and not pet:GetAttribute("isMoved") then
        -- offsets count in the scale of the moved frame, but the space is taken by the bar
        local ratio = mbl_mover:GetScale() / petmover:GetScale()
        petmover:ClearAllPoints()
        petmover:SetPoint("BOTTOMLEFT", uip, "BOTTOM", petX * ratio, (mblShown and petYAboveBar + mbl:GetHeight() or petY) * ratio)
    end

    -- only set the dbarmover frame to the correct position, based on scaling
    if (newstate == "outcombat" or newstate == "incombat") and dbarmover and bbar and not dbar:GetAttribute("isMoved") and not bbar:GetAttribute("isMoved") and mbr and not mbr:GetAttribute("isMoved") then
        local y_off = ((mbrShown and 20 + mbr:GetHeight() or 0) * mbr_mover:GetScale() + 100 * bbarmover:GetScale()) / dbarmover:GetScale()
        dbarmover:ClearAllPoints()
        dbarmover:SetPoint("BOTTOMRIGHT", mbr, "BOTTOMRIGHT", 0, y_off)
    end

    --mbrFrame
    if mbr and not mbr:GetAttribute("isMoved") and mbr_mover then
        mbr_mover:ClearAllPoints()
        mbr_mover:SetPoint("BOTTOMRIGHT", uip, "BOTTOM", mbX + (mbr:GetAttribute("gw_ExtraWidth") or 0), mbY)
    end

    --mblFrame
    if mbl and not mbl:GetAttribute("isMoved") and mbl_mover then
        mbl_mover:ClearAllPoints()
        mbl_mover:SetPoint("BOTTOMLEFT", uip, "BOTTOM", -mbX - (mbl:GetAttribute("gw_ExtraWidth") or 0), mbY)
    end

    if bbar and not bbar:GetAttribute("isMoved") and mbr and not mbr:GetAttribute("isMoved") then
        local buff_action = "none"
        if newstate == "incombat" or newstate == "outcombat" then
            -- set before the hover auto hide of bar 3 takes the aura rects
            buff_action = mbrShown and "high" or "low"
        elseif newstate == "petb" then
            buff_action = "hide"
        elseif newstate == "obar" then
            buff_action = "show"
        elseif newstate == "vbar" then
            buff_action = "high"
        end

        if buff_action == "high" or buff_action == "low" then
            local y_off = (buff_action == "high") and (20 + mbr:GetHeight()) * mbr_mover:GetScale() / bbarmover:GetScale() or 0
            bbarmover:ClearAllPoints()
            bbarmover:SetPoint("BOTTOMRIGHT", mbr, "BOTTOMRIGHT", 0, y_off)
            bbar:Show()
            if dbar then dbar:Show() end
        elseif buff_action == "hide" then
            bbar:Hide()
            if dbar then dbar:Hide() end
        elseif buff_action == "show" then
            bbar:Show()
            if dbar then dbar:Show() end
        end
    end
]=]

local function LoadMainbarLayout()
    local l = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    -- All cluster coordinates are computed ONCE here (mover defaults from defaults2.lua
    -- plus the deviation constants above) and handed to the secure snippet as attributes.
    -- Computing once is safe only because PLAYER_AS_TARGET_FRAME and XPBAR_ENABLED both
    -- force a reload popup - if that reload requirement is ever lifted, these attributes
    -- have to be recomputed from the setting callbacks.
    local defaults = GW.globalDefault.profile
    local pfat = GW.settings.unitframes.player.enabled
    l:SetAttribute("mbXOfs", pfat and MULTIBAR_X_PLAYER_AS_TARGET or defaults.actionbars.bars.MultiBarBottomRight.pos.xOfs)
    l:SetAttribute("mbYOfs", GW.settings.hud.xpBar and defaults.actionbars.bars.MultiBarBottomRight.pos.yOfs or MULTIBAR_Y_NO_XPBAR)
    l:SetAttribute("petXOfs", defaults.unitframes.pet.pos.xOfs + (pfat and PET_X_PLAYER_AS_TARGET_SHIFT or 0))
    l:SetAttribute("petYOfs", defaults.unitframes.pet.pos.yOfs)
    l:SetAttribute("petYAboveBarOfs", PET_Y_ABOVE_BAR)
    l:SetAttribute("_onstate-barlayout", onstate_Barlayout)
    l:SetAttribute("gw_Relayout", format([=[local newstate = self:GetAttribute('state-barlayout')
        if not newstate or newstate == 'none' then newstate = 'outcombat' end
        %s]=], onstate_Barlayout))
    l.oocHandler = function()
        lm:onstate_None()
    end
    l:SetFrameRef("UIP", UIParent)

    -- protected: the forever beta ships Blizzard_EnvironmentCleanup without the
    -- Blizzard_RestrictedAddOnEnvironment dependency for its game type (camelot), so the
    -- secure snippet compiler is gone before it is captured and every state driver
    -- registration errors inside blizzards code. The layout manager has to come up
    -- regardless - the out of combat handler and the bar callbacks still drive it
    xpcall(RegisterStateDriver, GW.ErrorHandler, l, "barlayout", "[overridebar] obar; [vehicleui] vbar; [petbattle] petb; [combat] incombat; none")

    l:RegisterEvent("PLAYER_REGEN_ENABLED")
    l:SetScript("OnEvent", function(self)
        self:SetAttribute("currentHandlerState", "none")
        self:oocHandler()
    end)

    -- ONE fade callback for the whole manager - buffs and pet each registered their own
    -- identical one before, so every bar fade executed the snippet twice
    EventRegistry:RegisterCallback("GW2_UI.ActionBarStateChanged", function()
        lm:onstate_None()
    end, lm)

    lm.layoutFrame = l
    return lm
end
GW.LoadMainbarLayout = LoadMainbarLayout

