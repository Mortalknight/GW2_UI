---@class GW2
local GW = select(2, ...)

local HOLD_TIME = 5
local MELEE_SPELL = 88163

local screen

local function GetCause()
    local hit = C_DeathRecap.HasRecapEvents() and C_DeathRecap.GetRecapEvents()[1]
    if not hit then return "" end
    for _, value in pairs(hit) do
        if GW.IsSecretValue(value) then return "" end
    end

    local name, spellID = hit.spellName, hit.spellId
    if hit.event == "SWING_DAMAGE" then
        name, spellID = ACTION_SWING, MELEE_SPELL
    elseif hit.event == "ENVIRONMENTAL_DAMAGE" then
        name = _G["ACTION_ENVIRONMENTAL_DAMAGE_" .. hit.environmentalType:upper()]
    end

    local cause = {}
    if hit.sourceName and not hit.hideCaster then
        tinsert(cause, hit.sourceName)
    end
    if name then
        tinsert(cause, name)
    end
    if hit.amount then
        tinsert(cause, GW.ShortValue(hit.amount) .. " " .. DAMAGE)
    end
    local texture = spellID and C_Spell.GetSpellTexture(spellID)
    return (texture and CreateTextureMarkup(texture, 64, 64, 20, 20, 0.08, 0.92, 0.08, 0.92) .. "  " or "") .. table.concat(cause, "  ·  ")
end

local function CreateScreen()
    screen = GW.CreateBanner("GwDeathScreen")
    screen:SetPoint("CENTER", 0, 80)
    screen.title:SetText(DUNGEON_ENCOUNTER_DEFEATED or BOSS_DEAD)
    screen.title:SetTextColor(GW.Colors.SkinColors.Negative:GetRGB())
    screen.fadeOut:SetStartDelay(HOLD_TIME)

    local shade = screen:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(UIParent)
    shade:SetColorTexture(GW.Colors.SkinColors.CinematicBlack:GetRGB())
    shade:SetAlpha(0.5)

    local edges = screen:CreateTexture(nil, "BORDER")
    edges:SetAllPoints(UIParent)
    edges:SetTexture("Interface/FullScreenTextures/LowHealth")
    edges:SetBlendMode("ADD")
end

function GW.ShowDeathScreen(isPreview)
    if not screen then
        CreateScreen()
    end
    screen.details:SetText(GetCause())
    -- above the settings window
    screen:SetFrameStrata(isPreview and "DIALOG" or "LOW")
    screen:Show()
    screen.animation:Stop()
    screen.animation:Play()
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_DEAD")
frame:RegisterEvent("PLAYER_ALIVE")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ALIVE" then
        if screen then
            screen:Hide()
        end
    elseif GW.settings.general.deathScreen then
        -- the recap follows shortly after the event
        C_Timer.After(0.5, function()
            if UnitIsDead("player") then
                GW.ShowDeathScreen()
            end
        end)
    end
end)
