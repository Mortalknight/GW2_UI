---@class GW2
local GW = select(2, ...)
local L = GW.L

local HOLD_TIME = 6

local banner

local function IsEnabled()
    return GW.settings.notifications.enabled and GW.settings.notifications.levelUp.enabled
end

local function GetGains(health, mana, talents, pvpTalents, ...)
    local gains = {}
    local function Add(name, value)
        if value and value > 0 then
            tinsert(gains, name .. " +" .. GW.ShortValue(value))
        end
    end
    Add(BONUS_TALENTS, talents)
    Add(HEALTH, health)
    Add(MANA, mana)
    for stat = 1, select("#", ...) do
        Add(_G["SPELL_STAT" .. stat .. "_NAME"], (select(stat, ...)))
    end
    if GW.Retail and pvpTalents and pvpTalents > 0 and C_SpecializationInfo.CanPlayerUsePVPTalentUI() then
        tinsert(gains, LEVEL_UP_PVP_TALENT_MAIN)
    end
    return table.concat(gains, "  ·  ")
end

local function GetNewSpells(level)
    local icons = GW.GetTrainableSpellIcons(level)
    if #icons == 0 then return "" end
    for i, icon in ipairs(icons) do
        icons[i] = CreateTextureMarkup(icon, 64, 64, 24, 24, 0.08, 0.92, 0.08, 0.92)
    end
    return L["Trainable Now:"] .. "  " .. table.concat(icons, " ")
end

local function CreateLevelUpBanner()
    banner = GW.CreateBanner("GwLevelUpBanner")
    banner:SetPoint("CENTER", 0, -40)
    banner.title:SetText(L["Level reached"])
    banner.title:SetTextColor(GW.Colors.SkinColors.QuestGold:GetRGB())
    banner.details:SetWidth(600)
    banner.fadeOut:SetStartDelay(HOLD_TIME)

    banner.level = banner:CreateFontString(nil, "OVERLAY")
    banner.level:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader, "SHADOW", 18)
    banner.level:SetTextScale(2)
    banner.level:SetTextColor(GW.Colors.SkinColors.QuestGold:GetRGB())
    banner.level:SetPoint("BOTTOM", banner.title, "TOP", 0, 10)
    GW.AddBannerFlare(banner, banner.level)

    banner.spells = banner:CreateFontString(nil, "OVERLAY")
    banner.spells:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Header, "SHADOW")
    banner.spells:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    banner.spells:SetPoint("TOP", banner.details, "BOTTOM", 0, -12)
end

-- takes the values of PLAYER_LEVEL_UP
function GW.ShowLevelUp(isPreview, level, ...)
    local gains = GetGains(...)
    -- the trainable spells follow the new level shortly after the event
    C_Timer.After(0.2, function()
        if not banner then
            CreateLevelUpBanner()
        end
        banner.level:SetText(level)
        banner.details:SetText(gains)
        banner.spells:SetText(GetNewSpells(level))
        -- above the settings window
        banner:SetFrameStrata(isPreview and "DIALOG" or "LOW")
        if GwZoneBanner then
            GwZoneBanner:Hide()
        end
        if GwQuestCompleteBanner then
            GwQuestCompleteBanner:Hide()
        end
        banner:Show()
        banner.flare.animationGroup:Play()
        banner.animation:Stop()
        banner.animation:Play()
    end)
end

-- mists
function GW.ToggleBlizzardLevelUp()
    if not LevelUpDisplay then return end
    if IsEnabled() then
        LevelUpDisplay:UnregisterEvent("PLAYER_LEVEL_UP")
    else
        LevelUpDisplay:RegisterEvent("PLAYER_LEVEL_UP")
    end
end

-- only out of the screen, skipping the toast would taint the ones after it; blizzard anchors the next one again
if EventToastManagerFrame then
    hooksecurefunc(EventToastManagerFrame, "DisplayToast", function(self)
        local toast = self.currentDisplayingToast
        if toast and toast.toastInfo.eventType == Enum.EventToastEventType.LevelUp and IsEnabled() then
            self:ClearAllPoints()
            self:SetPoint("BOTTOM", self.gwMover or UIParent, "TOP", 0, 5000)
        end
    end)
end
