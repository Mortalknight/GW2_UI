---@class GW2
local GW = select(2, ...)
local L = GW.L

local EVENTS = {"PLAYER_SOFT_INTERACT_CHANGED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "UPDATE_BINDINGS"}

local hint, previewTimer, openWindow

local function ShowHint(key, name)
    hint.key.text:SetText(key)
    hint.key:SetWidth(max(26, hint.key.text:GetStringWidth() + 12))
    hint.name:SetText(name)
    hint:Show()
end

local function UpdateHint(_, event, window)
    if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        openWindow = window
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and window == openWindow then
        openWindow = nil
    end

    local key = GetBindingText((GetBindingKey("INTERACTTARGET")))
    local name = not openWindow and key ~= "" and UnitName("softinteract")
    if GW.IsSecretValue(name) or name then
        local hasIcon = SetUnitCursorTexture(hint.icon, "softinteract")
        hint.icon:SetShown(hasIcon)
        hint.icon:SetWidth(hasIcon and 22 or 1)
        ShowHint(key, name)
    else
        hint:Hide()
    end
end

local function CreateHint()
    hint = CreateFrame("Frame", "GwInteractHint", UIParent)
    hint:SetSize(240, 32)
    hint:SetFrameStrata("LOW")
    hint:Hide()
    hint:SetScript("OnEvent", UpdateHint)

    hint.bg = hint:CreateTexture(nil, "BACKGROUND")
    hint.bg:SetAllPoints()
    hint.bg:SetColorTexture(GW.Colors.FallbackWhite:GetRGB())
    hint.bg:SetGradient("HORIZONTAL", GW.Colors.SkinColors.RowShade, GW.Colors.Transparent)

    hint.key = CreateFrame("Frame", nil, hint)
    hint.key:SetPoint("LEFT", 3, 0)
    hint.key:SetHeight(26)
    hint.key:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder, true)
    hint.key.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.TalentGold:GetRGB())
    hint.key.text = hint.key:CreateFontString(nil, "OVERLAY")
    hint.key.text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal, "SHADOW")
    hint.key.text:SetTextColor(GW.Colors.SkinColors.QuestGold:GetRGB())
    hint.key.text:SetPoint("CENTER")

    hint.icon = hint:CreateTexture(nil, "ARTWORK")
    hint.icon:SetSize(22, 22)
    hint.icon:SetPoint("LEFT", hint.key, "RIGHT", 8, 0)

    hint.name = hint:CreateFontString(nil, "OVERLAY")
    hint.name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal, "SHADOW")
    hint.name:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    hint.name:SetPoint("LEFT", hint.icon, "RIGHT", 6, 0)
    hint.name:SetPoint("RIGHT")
    hint.name:SetJustifyH("LEFT")
    hint.name:SetWordWrap(false)

    GW.RegisterMovableFrame(hint, L["Interaction Hint"], "interactHint", nil, nil, {GW.MoverOption.Scale})
    hint:ClearAllPoints()
    hint:SetPoint("CENTER", hint.gwMover)
end

function GW.UpdateInteractHint()
    local enabled = GW.settings.interactHint.enabled
    if not hint then
        if not enabled then return end
        CreateHint()
    end

    GW.ToggleMover(hint.gwMover, enabled)
    if enabled then
        FrameUtil.RegisterFrameForEvents(hint, EVENTS)
        UpdateHint()
    else
        hint:UnregisterAllEvents()
        openWindow = nil
        hint:Hide()
    end
end

function GW.PreviewInteractHint()
    if not hint then
        CreateHint()
        GW.ToggleMover(hint.gwMover, false)
    end
    local key = GetBindingText((GetBindingKey("INTERACTTARGET")))
    hint.icon:SetTexture("Interface/Cursor/Speak")
    hint.icon:SetTexCoord(0, 1, 0, 1)
    hint.icon:SetWidth(22)
    hint.icon:Show()
    hint:SetFrameStrata("DIALOG") -- above the settings window
    ShowHint(key ~= "" and key or "F", UnitName("player"))
    if previewTimer then
        previewTimer:Cancel()
    end
    previewTimer = C_Timer.NewTimer(4, function()
        hint:SetFrameStrata("LOW")
        GW.UpdateInteractHint()
    end)
end
