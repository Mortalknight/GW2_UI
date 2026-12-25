---@class GW2
local GW = select(2, ...)

GwImmersiveQuestingDebugFrameMixin = {}

function GwImmersiveQuestingDebugFrameMixin:UiScaleChanged()
    local sf = GW.settings.immersiveQuesting.scale
    self:SetScale(UIParent:GetScale() * sf)
    self.defer_ui_change = false
end

function GwImmersiveQuestingDebugFrameMixin:OnEvent(event, ...)
    if event == "UI_SCALE_CHANGED" then
        if not self.defer_ui_change then
            -- pause one frame for cvars but don't queue multiple of these
            self.defer_ui_change = true
            C_Timer.After(0, function() self:UiScaleChanged() end)
        end
    end
end

local function grid_OnClick(self)
    local df = self:GetParent():GetParent()
    local bg = GwImmersiveQuestFrame.container.mapBG
    if df.bgTex ~= 0 then
        bg:SetTexture(df.bgTex)
        df.bgTex = 0
    else
        df.bgTex = bg:GetTexture()
        bg:SetTexture("Interface/AddOns/GW2_UI/textures/questview/backgrounds/Misc/grid.jpg")
    end
end

local function feet_OnClick(self)
    local b = GwImmersiveQuestFrame.container.dialog.blackout_feet
    local cb = GwImmersiveQuestFrame.container.blackout_head
    if b:IsShown() then
        b:Hide()
        cb:Hide()
    else
        b:Show()
        cb:Show()
    end
end

local function face_OnClick(self)
    local pm = GwImmersiveQuestFrame.container.playerModel
    local gm = GwImmersiveQuestFrame.container.giverModel
    if self.old_facing then
        pm:SetFacing(self.old_facing)
        self.old_facing = nil
        pm:SetAnimation(0)
        gm:SetAnimation(0)
    else
        self.old_facing = pm:GetFacing()
        pm:SetFacing(gm:GetFacing())
        pm:FreezeAnimation(0, 0, 0)
        gm:FreezeAnimation(0, 0, 0)
    end
end

local function kit_OnClick()
    local pm = GwImmersiveQuestFrame.container.playerModel

    pm:SetAction("read")
    --[[
    if pm.freeze_frame then
        -- 128
        pm:FreezeAnimation(89, 0, pm.freeze_frame)
        pm.freeze_frame = pm.freeze_frame + 20
    else
        --pm:SetAnimation(128)
        pm:ApplySpellVisualKit(230853, false)
        pm.freeze_frame = 20
        kit_OnClick()
    end
    --]]
end

local function set_unit(cid, did)
    local gm = GwImmersiveQuestFrame.container.giverModel
    gm:SetQuestUnit(cid, did)
    gm:Show()
end

local function reset_OnClick(self)
    local df = self:GetParent():GetParent()
    local bg = GwImmersiveQuestFrame.container.mapBG
    local b = GwImmersiveQuestFrame.container.dialog.blackout_feet
    local cb = GwImmersiveQuestFrame.container.blackout_head
    local pm = GwImmersiveQuestFrame.container.playerModel
    local gm = GwImmersiveQuestFrame.container.giverModel
    if df.bgTex ~= 0 then
        bg:SetTexture(df.bgTex)
        df.bgTex = 0
    end
    if not b:IsShown() then
        b:Show()
        cb:Show()
    end
    if self.old_facing then
        pm:SetFacing(self.old_facing)
        self.old_facing = nil
    else
        pm:SetFacing(0.5)
    end
    pm:SetAnimation(0)
    gm:Hide()
    C_Timer.After(0, set_unit)
end

local function show_creature(cid, did)
    local gm = GwImmersiveQuestFrame.container.giverModel
    gm:Hide()
    C_Timer.After(0, function () set_unit(cid, did) end)
end

local model_buttons = {
    -- core races
    {"gnm M", 5519}, {"gnm F", 6579}, {"dwf M", 5511}, {"dwf F", 5512},
    {"hmn M", 1432}, {"hmn F", 6740}, {"nelf M", 5500}, {"nelf F", 5566},
    {"tau M", 13417}, {"tau F", 3322}, {"und M", 1568}, {"und F", 1661},
    {"orc M", 3313}, {"orc F", 6929}, {"trol M", 3400}, {"trol F", 3399},
    -- bc races
    {"belf M", 23128}, {"belf F", 17098}, {"drae M", 19848}, {"drae F", 16514},
    -- cata races
    {"gob M", 45347}, {"gob F", 45563}, {"worg M", 63083}, {"worg F", 50252},
    -- mop races
    {"pand M", 69334}, {"pand F", 70296},
    -- legion races
    {"void M", 158123, 93417}, {"void F", 158123, 93415},
    {"lfrg M", 158125, 83229}, {"lfrg F", 158125, 83230},
    {"hmtn M", 133218, 82746}, {"hmtn F", 133218, 82748},
    {"nbrn M", 133185, 82765}, {"nbrn F", 133185, 82764},
    -- bfa races
    {"mech M", 159569}, {"mech F", 159568},
    {"kult M", 158119, 81532}, {"kult F", 158119, 93409},
    {"dirn M", 158120, 93412}, {"dirn F", 158120, 93410},
    {"zand M", 138126, 79861}, {"zand F", 138126, 79862},
    {"magh M", 158141, 93436}, {"magh F", 158141, 93434},
    {"vulp M", 226681, 79321}, {"vulp F", 226681, 79463},
    -- tww races
    {"erth M", 226676, 117358}, {"erth F", 226676, 118452},
    -- df races
    {"drac", 230743, 108879},
    -- midnight races
    {"hara M", 245102}, {"hara F", 245090},
    -- testing
    -- xal'atah: 230658, widow: 207471, dafeng: 55592
    {"NPC", 207471},
}
function GW.LoadImmersiveQuestionDebugFrame()
    local frame = CreateFrame("Frame", "GwImmersiveQuestDebugFrame", nil, "GwImmersiveQuestingDebugFrameTemplate")
    frame.bgTex = 0
    frame.border:SetTextureSliceMargins(32, 32, 32, 32)
    frame.border:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)

    frame.container.gridButton:SetScript("OnClick", grid_OnClick)
    frame.container.feetButton:SetScript("OnClick", feet_OnClick)
    frame.container.faceButton:SetScript("OnClick", face_OnClick)
    frame.container.resetButton:SetScript("OnClick", reset_OnClick)
    frame.container.kitButton:SetScript("OnClick", kit_OnClick)

    local y_off = -64
    for i = 1, #model_buttons do
        local btn_def = model_buttons[i]
        local mod_idx = (i - 1) % 4
        local btn = CreateFrame("Button", nil, frame.container, "GwImmersiveQuestingDebugButtonTemplate")
        btn:SetText(btn_def[1])
        btn:SetScript("OnClick", function () show_creature(btn_def[2], btn_def[3]) end)
        if mod_idx == 0 then
            btn:SetPoint("TOPLEFT", frame.container, "TOPLEFT", 0, y_off)
        elseif mod_idx == 1 then
            btn:SetPoint("TOP", frame.container, "TOP", -37, y_off)
        elseif mod_idx == 2 then
            btn:SetPoint("TOP", frame.container, "TOP", 37, y_off)
        else
            btn:SetPoint("TOPRIGHT", frame.container, "TOPRIGHT", 0, y_off)
            y_off = y_off - 32
        end
    end

    if not frame.defer_ui_change then
        -- pause one frame for cvars but don't queue multiple of these
        frame.defer_ui_change = true
        C_Timer.After(0, function() frame:UiScaleChanged() end)
    end

    frame:SetScript("OnEvent", frame.OnEvent)
    frame:RegisterEvent("UI_SCALE_CHANGED")
end
