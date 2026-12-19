---@class GW2
local GW = select(2, ...)
local RegisterMovableFrame = GW.RegisterMovableFrame
local SetClassIcon = GW.SetClassIcon

local GW_PORTRAIT_BACKGROUND = {
    [1] = {l = 0, r = 0.828, t = 0, b = 0.166015625},
    [2] = {l = 0, r = 0.828, t = 0.166015625, b = 0.166015625 * 2},
    [3] = {l = 0, r = 0.828, t = 0.166015625 * 2, b = 0.166015625 * 3},
    [4] = {l = 0, r = 0.828, t = 0.166015625 * 3, b = 0.166015625 * 4},
    [5] = {l = 0, r = 0.828, t = 0.166015625 * 4, b = 0.166015625 * 5}
}

local partyHeader
local PARTY_FRAME_WIDTH, PARTY_FRAME_HEIGHT = 82, 80
local PARTY_VISIBILITY = "[@raid1,exists][@party1,noexists] hide;show"
local previewMode = false
local SUMMON_ICON_PREFIX = GW.isModern and "RaidFrame-Icon-" or "Raid-Icon-"
local PARTY_HORIZONTAL_AURA_SIZE = 16
local PARTY_HORIZONTAL_AURAS_PER_ROW = 4
local PARTY_HORIZONTAL_PET_AURA_SIZE = 12
local PARTY_HORIZONTAL_PET_AURAS_PER_ROW = 6
local PARTY_VERTICAL_AURA_SIZE = 20
local PARTY_VERTICAL_AURA_X_OFFSET = 5
local PARTY_VERTICAL_PET_AURA_X_OFFSET = 2
local PARTY_VERTICAL_PET_X_OFFSET = 15
local PARTY_VERTICAL_PET_Y_OFFSET = -17
local PARTY_HORIZONTAL_AURA_GAP = 4
local PARTY_HORIZONTAL_PET_GAP = 10
local PARTY_HORIZONTAL_PET_AURA_GAP = 6
local PARTY_PET_HEIGHT = 15

local function GetVisiblePartyFrameCount()
    return GW.settings.unitframes.party.showPlayer and 5 or 4
end

-- 12.1 Retail: syncs the AuraContainer with the current layout fields on frame.auras
-- (smallSize, gwButtonsPerRow, gwGrowUp, maxWidth are written by UpdateAuraDisplaySettings
-- before) and refreshes its data. On Classic the old engine's ForceUpdate runs instead.
local function UpdatePartyAuraContainer(frame)
    local container = frame.aurasContainer
    local element = frame.auras
    local cfg = container.gwConfig
    local orientation = GW.settings.unitframes.party.orientation or "VERTICAL"
    local size = element.smallSize or GW.settings.unitframes.party.auraIconSize or PARTY_VERTICAL_AURA_SIZE

    -- growth mirrors the old AuraSetPoint: buttons overlap by 1px (stride size-1),
    -- rows are 2px apart (stride size+2)
    cfg.elementSpacing = -1
    cfg.lineSpacing = 2
    cfg.growLeft = false
    cfg.excludeSpellIDs = GW.settings.unitframes.party.ignoredAuras
    if orientation == "HORIZONTAL" then
        cfg.growUp = element.gwGrowUp and true or false
        cfg.anchorPoint = cfg.growUp and "BOTTOMLEFT" or "TOPLEFT"
        cfg.maximumLineSize = element.maxWidth or element:GetWidth()
    else
        cfg.growUp = true
        cfg.anchorPoint = "BOTTOMLEFT"
        cfg.maximumLineSize = (element.gwButtonsPerRow or 11) * (size - 1) + 1
    end

    local showDebuffs = GW.settings.unitframes.party.showDebuffs
    local onlyDispellable = GW.settings.unitframes.party.onlyDispellableDebuffs
    local showImportant = GW.settings.unitframes.party.showRaidInstanceDebuffs

    -- The debuff display splits along the RAID_PLAYER_DISPELLABLE token into disjoint
    -- group pairs (filters are static, see the group configs): the corner dispel icon
    -- only lives on the dispellable groups, and "only dispellable" simply mutes the
    -- rest group. The important pair fills in what the regular groups do not show
    for _, group in next, cfg.groups do
        group.size = size
        if group.key == "buffs" then
            group.maxFrameCount = GW.settings.unitframes.party.showBuffs and 32 or 0
        elseif group.key == "debuffsDispellable" then
            group.maxFrameCount = showDebuffs and 40 or 0
        elseif group.key == "debuffs" then
            group.maxFrameCount = (showDebuffs and not onlyDispellable) and 40 or 0
        elseif group.key == "importantDebuffsDispellable" then
            -- with the regular debuffs visible their dispellable group already shows these
            group.maxFrameCount = (showImportant and not showDebuffs) and 40 or 0
            group.size = GW.RoundInt(size * (GW.settings.groupFrames.raidDebuffsScale or 1))
        elseif group.key == "importantDebuffs" then
            group.maxFrameCount = (showImportant and (not showDebuffs or onlyDispellable)) and 40 or 0
            group.size = GW.RoundInt(size * (GW.settings.groupFrames.raidDebuffsScale or 1))
        end
    end

    container:GwSetUnit(frame.gwUnit)
    container:ClearAllPoints()
    container:SetPoint(cfg.anchorPoint, element, cfg.anchorPoint)
    container:GwUpdateLayout()
    container:UpdateAllAuras()
end

local function ForceUpdateAuras(frame)
    if not frame or not UnitExists(frame.gwUnit) then return end
    if GW.isModern and frame.aurasContainer then
        UpdatePartyAuraContainer(frame)
    elseif frame.auras and frame.auras.ForceUpdate then
        frame.auras:ForceUpdate()
    end
end

local function ApplyAuraContainerLayout(frame, point, relativeTo, relativePoint, xOffset, yOffset, width, height)
    if not frame or not frame.auras then return end

    frame.auras:ClearAllPoints()
    frame.auras:SetPoint(point, relativeTo, relativePoint, xOffset or 0, yOffset or 0)

    if width and height then
        frame.auras:SetSize(width, height)
    elseif width then
        frame.auras:SetWidth(width)
    elseif height then
        frame.auras:SetHeight(height)
    end
    frame.auras.maxWidth = width
end

local function SyncAuraContainerHeight(frame)
    if not frame or not frame.auras then return 0 end

    local auraHeight
    if GW.isModern and frame.aurasContainer then
        -- the container sizes itself via its flow layout; the height can be a secret
        -- value in combat — fall back to a single row then
        local height = frame.aurasContainer:GetHeight()
        auraHeight = (not GW.IsSecretValue(height) and height) or 0
    else
        auraHeight = frame.auras.gwContentHeight or 0
    end
    frame.auras:SetHeight(math.max(auraHeight, frame.auras.smallSize or 1))

    return auraHeight
end

local function UpdateAuraDisplaySettings(frame)
    if not frame or not frame.auras then return end

    local orientation = GW.settings.unitframes.party.orientation or "VERTICAL"
    if orientation == "HORIZONTAL" then
        if frame.isPet then
            frame.auras.smallSize = PARTY_HORIZONTAL_PET_AURA_SIZE
            frame.auras.bigSize = PARTY_HORIZONTAL_PET_AURA_SIZE
            frame.auras.gwButtonsPerRow = PARTY_HORIZONTAL_PET_AURAS_PER_ROW
            frame.auras.gwGrowUp = true
        else
            frame.auras.smallSize = PARTY_HORIZONTAL_AURA_SIZE
            frame.auras.bigSize = PARTY_HORIZONTAL_AURA_SIZE
            frame.auras.gwButtonsPerRow = PARTY_HORIZONTAL_AURAS_PER_ROW
            frame.auras.gwGrowUp = false
        end
    else
        local auraSize = GW.settings.unitframes.party.auraIconSize or PARTY_VERTICAL_AURA_SIZE
        if frame.isPet then
            frame.auras.smallSize = auraSize - 6
            frame.auras.bigSize = auraSize - 6
        else
            frame.auras.smallSize = auraSize
            frame.auras.bigSize = auraSize
        end
        frame.auras.gwButtonsPerRow = nil
        frame.auras.gwGrowUp = nil
    end
end

local function UpdatePartyFrameSubLayout(frame)
    if not frame or not frame.healthContainer or not frame.auras or not frame.PetFrame then return 0 end

    local orientation = GW.settings.unitframes.party.orientation or "VERTICAL"
    local showPets = GW.settings.unitframes.party.showPets

    if orientation == "HORIZONTAL" then
        UpdateAuraDisplaySettings(frame.PetFrame)
        frame.PetFrame:ClearAllPoints()
        frame.PetFrame:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, PARTY_HORIZONTAL_PET_GAP)

        ApplyAuraContainerLayout(
            frame.PetFrame,
            "BOTTOMLEFT",
            frame.PetFrame.name,
            "TOPLEFT",
            0,
            PARTY_HORIZONTAL_PET_AURA_GAP,
            frame.PetFrame.powerbar:GetWidth(),
            frame.PetFrame.auras.smallSize or 1
        )
        ForceUpdateAuras(frame.PetFrame)
        local petAuraHeight = SyncAuraContainerHeight(frame.PetFrame)

        UpdateAuraDisplaySettings(frame)
        ApplyAuraContainerLayout(
            frame,
            "TOPLEFT",
            frame.powerbar,
            "BOTTOMLEFT",
            0,
            -PARTY_HORIZONTAL_AURA_GAP,
            frame.powerbar:GetWidth(),
            frame.auras.smallSize or GW.settings.unitframes.party.auraIconSize or PARTY_VERTICAL_AURA_SIZE
        )
        ForceUpdateAuras(frame)
        local auraHeight = SyncAuraContainerHeight(frame)

        local extraHeight = auraHeight > 0 and (auraHeight + PARTY_HORIZONTAL_AURA_GAP) or 0
        if showPets then
            extraHeight = extraHeight + PARTY_HORIZONTAL_PET_GAP + frame.PetFrame:GetHeight()
            if petAuraHeight > 0 then
                extraHeight = extraHeight + PARTY_HORIZONTAL_PET_AURA_GAP + petAuraHeight
            end
        end

        return extraHeight
    end

    UpdateAuraDisplaySettings(frame)
    ApplyAuraContainerLayout(frame, "BOTTOMLEFT", frame.powerbar, "BOTTOMRIGHT", PARTY_VERTICAL_AURA_X_OFFSET, 0, PARTY_VERTICAL_AURA_SIZE, PARTY_VERTICAL_AURA_SIZE)
    ForceUpdateAuras(frame)

    frame.PetFrame:ClearAllPoints()
    frame.PetFrame:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PARTY_VERTICAL_PET_X_OFFSET, PARTY_VERTICAL_PET_Y_OFFSET)
    UpdateAuraDisplaySettings(frame.PetFrame)

    ApplyAuraContainerLayout(frame.PetFrame, "BOTTOMLEFT", frame.PetFrame.powerbar, "BOTTOMRIGHT", PARTY_VERTICAL_PET_AURA_X_OFFSET, 0, PARTY_VERTICAL_AURA_SIZE, PARTY_VERTICAL_AURA_SIZE)
    ForceUpdateAuras(frame.PetFrame)

    return 0
end

-- the preview fills the slots with the player, the unit watch keeps them shown without a real unit
local function SetPartyFramePreview(frame, shown)
    UnregisterUnitWatch(frame)
    RegisterUnitWatch(frame, shown)
    frame.__unit = shown and "player" or nil
    if shown then
        frame:Show()
        frame:UpdateAllElements("RefreshUnit")
    end
end

-- every header update hands the slots their real units again, so this runs after each of them
local function ApplyPartyPreview()
    local count = previewMode and GetVisiblePartyFrameCount() or 0
    local units = IsInGroup() and GetNumSubgroupMembers() + (GW.settings.unitframes.party.showPlayer and 1 or 0) or 0

    partyHeader:SetAttribute("startingIndex", previewMode and math.min(1, units - count + 1) or 1)
    for i = 1, MAX_PARTY_MEMBERS + 1 do
        local frame = partyHeader:GetAttribute("child" .. i)
        SetPartyFramePreview(frame, i <= count)
        if GW.settings.unitframes.party.showPets then
            SetPartyFramePreview(frame.PetFrame, i <= count)
        end
        if i > count then
            -- hands the real unit back to oUF, also for a slot that had the same unit before
            frame:SetAttribute("unit", frame:GetAttribute("unit"))
        end
    end
end

local function UpdatePartyLayout()
    if not partyHeader then return end
    local horizontal = GW.settings.unitframes.party.orientation == "HORIZONTAL"
    local spacing = tonumber(GW.settings.unitframes.party.spacing) or 0
    local count = GetVisiblePartyFrameCount()
    local petHeight = GW.settings.unitframes.party.showPets and (PARTY_PET_HEIGHT - PARTY_VERTICAL_PET_Y_OFFSET) or 0
    local extraHeight = 0

    partyHeader:SetAttribute("point", horizontal and "LEFT" or "TOP")
    partyHeader:SetAttribute("xOffset", horizontal and spacing or 0)
    partyHeader:SetAttribute("yOffset", horizontal and 0 or -(spacing + petHeight))
    for _, frame in ipairs({partyHeader:GetChildren()}) do
        extraHeight = math.max(extraHeight, UpdatePartyFrameSubLayout(frame))
    end
    partyHeader.gwMover:SetSize(
        horizontal and (PARTY_FRAME_WIDTH * count + spacing * (count - 1)) or PARTY_FRAME_WIDTH,
        horizontal and (PARTY_FRAME_HEIGHT + extraHeight) or ((PARTY_FRAME_HEIGHT + petHeight) * count + spacing * (count - 1)))

    if previewMode then
        ApplyPartyPreview()
    end
end
GW.UpdatePartyLayout = UpdatePartyLayout

local function FilterAura(element, unit, data)
    if data.isHelpfulAura then
        return data and data.name
    else
        if GW.isModern then
            if not GW.settings.unitframes.party.showDebuffs then
                return false
            end
            if GW.settings.unitframes.party.onlyDispellableDebuffs then
                return data.isAuraRaidPlayerDispellable
            else
                return data and data.name
            end
        else
            if data and data.name then
                local shouldDisplay = false

                if GW.settings.unitframes.party.showDebuffs then
                    if GW.settings.unitframes.party.onlyDispellableDebuffs then
                        if GW.Dispel.CanDispel(data.dispelName) then
                            shouldDisplay = data.name and not (data.spellId == 6788 and data.sourceUnit and GW.UnitNotUnit(data.sourceUnit, "player")) -- Don't show "Weakened Soul" from other players
                        end
                    else
                        shouldDisplay = data.name and not (data.spellId == 6788 and data.sourceUnit and GW.UnitNotUnit(data.sourceUnit, "player")) -- Don't show "Weakened Soul" from other players
                    end
                end

                if GW.settings.unitframes.party.showRaidInstanceDebuffs and not shouldDisplay then
                    shouldDisplay = GW.ImportantRaidDebuff[data.spellId] or false
                end

                return shouldDisplay
            end
        end
    end
end

local function AuraSetPoint(element, from, to)
    local x, y = 0, 0
    local orientation = GW.settings.unitframes.party.orientation
    local rowWidth = element.maxWidth
    local growUp = element.gwGrowUp
    element.gwContentHeight = 0
    for i = from, to do
        local button = element[i]
        if not button then break end

        local buttonsPerRow = element.gwButtonsPerRow or 11
        if orientation == "HORIZONTAL" and rowWidth > 0 then
            buttonsPerRow = element.gwButtonsPerRow or math.max(1, math.floor(rowWidth / math.max(button.neededSize, 1)))
        end

        if x >= buttonsPerRow then
            y = y + 1
            x = 0
        end
        button:ClearAllPoints()
        if orientation == "HORIZONTAL" then
            if growUp then
                button:SetPoint("BOTTOMLEFT", ((button.neededSize - 1) * x), ((button.neededSize + 2) * y))
            else
                button:SetPoint("TOPLEFT", ((button.neededSize - 1) * x), -((button.neededSize + 2) * y))
            end
        else
            button:SetPoint("BOTTOMRIGHT", ((button.neededSize - 1) * x), (button.neededSize + 2) * y)
        end
        x = x + 1

        element.gwContentHeight = ((y + 1) * (button.neededSize + 2))
    end
end

GwPartyFrameMixin = {}
function GwPartyFrameMixin:SetPortraitBackground(idx)
    local bg = GW_PORTRAIT_BACKGROUND[idx]
    if bg then
        self.portraitBackground:SetTexCoord(bg.l, bg.r, bg.t, bg.b)
    end
end

function GwPartyFrameMixin:UpdateAwayData()
    if not self.classicon then return end

    local playerInstanceId = select(4, UnitPosition("player"))
    local instanceId = select(4, UnitPosition(self.gwUnit))
    local readyCheckStatus = GetReadyCheckStatus(self.gwUnit)
    local phaseReason
    local portraitIndex = 1

    if GW.isModern then
        phaseReason = UnitPhaseReason(self.gwUnit)
    else
        phaseReason = not UnitInPhase(self.gwUnit)
    end

    if not readyCheckStatus and not UnitHasIncomingResurrection(self.gwUnit) and not (GW.isModern and C_IncomingSummon.HasIncomingSummon(self.gwUnit)) then
        self.classicon:SetTexture("Interface/AddOns/GW2_UI/textures/party/classicons.png")
        SetClassIcon(self.classicon, select(3, UnitClass(self.gwUnit)))
    end

    if playerInstanceId ~= instanceId then
        portraitIndex = 2
    end

    if GW.NotSecretValue(phaseReason) and phaseReason then
        portraitIndex = 4
    end

    if UnitHasIncomingResurrection(self.gwUnit) then
        self.classicon:SetTexCoord(unpack(GW.TexCoords))
        if GW.isModern then
            self.classicon:SetAtlas("RaidFrame-Icon-Rez")
        else
            self.classicon:SetTexture("Interface/RaidFrame/Raid-Icon-Rez")
        end
    end

    local status = (GW.isModern or GW.TBC or GW.Wrath) and C_IncomingSummon.IncomingSummonStatus(self.gwUnit) or 0
    if status ~= 0 then --Enum.SummonStatus.None
        self.classicon:SetTexCoord(unpack(GW.TexCoords))
        if status == Enum.SummonStatus.Pending then
            self.classicon:SetAtlas(SUMMON_ICON_PREFIX .. "SummonPending")
        elseif status == Enum.SummonStatus.Accepted then
            self.classicon:SetAtlas(SUMMON_ICON_PREFIX .. "SummonAccepted")
        elseif status == Enum.SummonStatus.Declined then
            self.classicon:SetAtlas(SUMMON_ICON_PREFIX .. "SummonDeclined")
        end
    end

    if not UnitIsConnected(self.gwUnit) then
        portraitIndex = 3
    end

    if readyCheckStatus then
        self.classicon:SetTexture("Interface/AddOns/GW2_UI/textures/party/readycheck.png")
        if readyCheckStatus == "waiting" then
            self.classicon:SetTexCoord(0, 1, 0, 0.25)
        elseif readyCheckStatus == "notready" then
            self.classicon:SetTexCoord(0, 1, 0.25, 0.50)
        elseif readyCheckStatus == "ready" then
            self.classicon:SetTexCoord(0, 1, 0.50, 0.75)
        end
    end

    if UnitThreatSituation(self.gwUnit) and UnitThreatSituation(self.gwUnit) > 2 then
        portraitIndex = 5
    end

    self:SetPortraitBackground(portraitIndex)
end

function GwPartyFrameMixin:UpdatePortrait()
    if not self.portrait then return end

    local playerInstanceId = select(4, UnitPosition("player"))
    local instanceId = select(4, UnitPosition(self.gwUnit))

    if playerInstanceId ~= instanceId or not UnitIsConnected(self.gwUnit) or not UnitIsVisible(self.gwUnit) then
        self.portrait:SetTexture(nil)
        return
    end

    SetPortraitTexture(self.portrait, self.gwUnit)
    local phaseReason
    if GW.isModern then
        phaseReason = UnitPhaseReason(self.gwUnit)
    else
        phaseReason = not UnitInPhase(self.gwUnit)
    end

    self.portrait:SetDesaturated(GW.NotSecretValue(phaseReason) and phaseReason)
end

function GwPartyFrameMixin:UpdateTargetGlow()
    if not self.targetGlow then return end
    local isTarget = GW.UnitIsUnitSecret(self.gwUnit, "target")
    if GW.isModern then
        self.targetGlow:SetAlphaFromBoolean(isTarget, 1, 0)
    else
        self.targetGlow:SetAlpha(isTarget and 1 or 0)
    end
end

function GwPartyFrameMixin:OnReadyCheckFinished()
    C_Timer.After(1.5, function()
        if UnitInParty(self.gwUnit) then
            self.classicon:SetTexture("Interface/AddOns/GW2_UI/textures/party/classicons.png")
            SetClassIcon(self.classicon, select(3, UnitClass(self.gwUnit)))
        end
    end)
end

local function SetPartyBarTextures(frame)
    local textureKey = GW.settings.unitframes.party.healthBarTexture
    if textureKey == GW.DEFAULT_UNITFRAME_STATUSBAR_TEXTURE then
        frame.antiHeal:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/bartextures/antiheal.png")
        frame.health:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/bartextures/statusbar.png")
        frame.absorbbg:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/bartextures/absorb.png")
        frame.healPrediction:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")

        frame.absorbbg:SetStatusBarColor(1, 1, 1, 0.66)
    else
        local texture = GW.Libs.LSM:Fetch("statusbar", textureKey)
        frame.antiHeal:SetStatusBarTexture(texture)
        frame.health:SetStatusBarTexture(texture)
        frame.absorbbg:SetStatusBarTexture(texture)
        frame.healPrediction:SetStatusBarTexture(texture)

        frame.absorbbg:SetStatusBarColor(248/255, 232/255, 159/255, 0.66)
    end
    frame.healPrediction:SetStatusBarColor(0.58431, 0.9372, 0.2980, 0.60)
end

local function ApplyPartyFrameSettings(frame)
    frame.showAbsorbBar = GW.settings.unitframes.party.showAbsorbBar
    frame.displayBuffs = GW.settings.unitframes.party.showBuffs and 32 or 0
    frame.displayDebuffs = (GW.settings.unitframes.party.showDebuffs or GW.settings.unitframes.party.showRaidInstanceDebuffs) and 40 or 0
    frame.auras.ignoredAuraSpellIDs = GW.settings.unitframes.party.ignoredAuras -- Classic engine; Retail runs via container excludeSpellIDs
end

local function RefreshPartyFrame(frame)
    SetPartyBarTextures(frame)
    ApplyPartyFrameSettings(frame)
    frame:ApplyTextTags()
    frame:UpdateAllElements("RefreshUnit")
end

local function UpdatePartyFrames()
    if not partyHeader then return end
    for _, frame in ipairs({partyHeader:GetChildren()}) do
        RefreshPartyFrame(frame)
        RefreshPartyFrame(frame.PetFrame)
    end
    UpdatePartyLayout()
end
GW.UpdatePartyFrames = UpdatePartyFrames

local function UpdatePetVisibility()
    if not partyHeader then return end
    for _, frame in ipairs({partyHeader:GetChildren()}) do
        if GW.settings.unitframes.party.showPets then
            RegisterUnitWatch(frame.PetFrame)
        else
            UnregisterUnitWatch(frame.PetFrame)
            frame.PetFrame:Hide()
        end
    end

    UpdatePartyLayout()
end
GW.UpdatePartyPetVisibility = UpdatePetVisibility

local function UpdatePlayerInPartySetting(alwaysHide)
    if not partyHeader then return end
    partyHeader:SetAttribute("showPlayer", GW.settings.unitframes.party.showPlayer)
    partyHeader:SetVisibility("custom " .. ((previewMode and "show") or (alwaysHide and "hide") or PARTY_VISIBILITY))
    UpdatePartyLayout()
end
GW.UpdatePlayerInPartySetting = UpdatePlayerInPartySetting

-- the texts of party frames and their pets come from the lines of the party frames in the text designer
local function AddTextLines(frame)
    Mixin(frame, GW.UnitFrameTextMixin)
    frame.textSettingsKey = "party"
    frame.nameString = frame.name
    frame.levelString = frame.level
    frame.powerbar.label = frame.powerbar:CreateFontString(nil, "OVERLAY")
end

-- the look of a party frame, shared by the frames and their text preview
local function SetupPartyFrameLook(frame)
    AddTextLines(frame)

    local hg = frame.healthContainer
    if GW.isModern then
        frame.absorbOverlay = hg.health.overDamageAbsorbIndicator
        frame.antiHeal      = hg.healAbsorb
        frame.health        = hg.health
        frame.absorbbg      = hg.damageAbsorb
        frame.healPrediction= hg.healPrediction
        frame.healthString  = hg.health.healthString

        frame.hpValues = CreateUnitHealPredictionCalculator()
        frame.hpValues:SetDamageAbsorbClampMode(Enum.UnitDamageAbsorbClampMode.MissingHealth)
        frame.hpValues:SetHealAbsorbClampMode(Enum.UnitHealAbsorbClampMode.CurrentHealth)
        frame.hpValues:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MissingHealth)
        frame.hpValues:SetHealAbsorbMode(Enum.UnitHealAbsorbMode.ReducedByIncomingHeals)
        frame.hpValues:SetIncomingHealOverflowPercent(1)

        frame.healPrediction:ClearAllPoints()
        frame.healPrediction:SetPoint("TOP")
        frame.healPrediction:SetPoint("BOTTOM")
        frame.healPrediction:SetPoint("LEFT", frame.health:GetStatusBarTexture(), "RIGHT")

        frame.absorbbg:ClearAllPoints()
        frame.absorbbg:SetPoint("TOP")
        frame.absorbbg:SetPoint("BOTTOM")
        frame.absorbbg:SetPoint("LEFT", frame.healPrediction:GetStatusBarTexture(), "RIGHT")

        frame.antiHeal:ClearAllPoints()
        frame.antiHeal:SetPoint("TOP")
        frame.antiHeal:SetPoint("BOTTOM")
        frame.antiHeal:SetPoint("RIGHT", frame.health:GetStatusBarTexture())
        frame.antiHeal:SetReverseFill(true)

        frame.absorbOverlay:ClearAllPoints()
        frame.absorbOverlay:SetPoint("TOP")
        frame.absorbOverlay:SetPoint("BOTTOM")
        frame.absorbOverlay:SetPoint("LEFT", frame.health, "RIGHT", -8, 0)
        frame.absorbOverlay:SetWidth(16)
    else
        frame.absorbOverlay = hg.healPrediction.absorbbg.health.antiHeal.absorbOverlay
        frame.antiHeal = hg.healPrediction.absorbbg.health.antiHeal
        frame.health = hg.healPrediction.absorbbg.health
        frame.absorbbg = hg.healPrediction.absorbbg
        frame.healPrediction = hg.healPrediction
        frame.healthString = hg.healPrediction.absorbbg.health.antiHeal.absorbOverlay.healthString

        for _, bar in ipairs({ frame.absorbOverlay, frame.antiHeal, frame.health, frame.absorbbg, frame.healPrediction, frame.powerbar }) do
            GW.AddStatusbarAnimation(bar, true)
        end
        GW.AddStatusbarAnimation(frame.healPrediction, false)

        frame.absorbOverlay:SetStatusBarColor(1, 1, 1, 0.66)
    end

    SetPartyBarTextures(frame)

    if frame.level then
        frame.name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
        frame.level:SetFont(UNIT_NAME_FONT, 12, "OUTLINE")
    end
    frame.healthString:SetFontObject(GameFontNormalSmall)
    frame.healthString:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
end

-- the made up shaman of the preview, in reach like a member next to you
GW.SetUnitFrameTextPreviewBuilder("party", function()
    local frame = CreateFrame("Frame", "GwPartyFrameTextPreview", UIParent, GW.isModern and "GwPartyFrameLookModernTemplate" or "GwPartyFrameLookTemplate")
    Mixin(frame, GwPartyFrameMixin)
    GW.SetFrameRoleset(frame, "unitFrames")
    SetupPartyFrameLook(frame)
    frame.gwUnit = "party"
    frame.classicon:SetTexture("Interface/AddOns/GW2_UI/textures/party/classicons.png")
    SetClassIcon(frame.classicon, 7)
    frame:SetPortraitBackground(1)
    return frame
end)

local function TogglePartyPreview()
    if InCombatLockdown() or not partyHeader then return end
    previewMode = not previewMode
    if not previewMode then
        ApplyPartyPreview()
        UpdatePetVisibility()
    end
    UpdatePlayerInPartySetting(GW.settings.groupFrames.enabled and GW.settings.groupFrames.party.enabled)
end
GW.TogglePartyPreview = TogglePartyPreview
GW.IsPartyFramesPreviewActive = function() return previewMode end

local PARTY_FRAME_LOOK_KEYS = {"portraitBackground", "portrait", "iconbg", "classicon", "level", "name", "healthContainer", "powerbar", "auras"}

local function UpdatePartyHealth(self)
    self:UpdateHealthBar()
    self.health:SetStatusBarColor((UnitIsConnected(self.gwUnit) and GW.Colors.UnitFrameReactionColors.Friendly or GW.Colors.UnitFrameDisconnected):GetRGB())
end

local function UpdatePartyHealthPrediction(self, event)
    if event ~= "UNIT_HEALTH" and event ~= "UNIT_MAXHEALTH" and event ~= "UNIT_HEALTH_FREQUENT" then
        UpdatePartyHealth(self)
    end
end

local function UpdatePartyPower(self)
    self:UpdatePowerBar()
end

local function UpdatePartyFrame(self)
    self.gwUnit = self.__unit
    self:UpdateAwayData()
    self:UpdatePortrait()
    self:UpdateTargetGlow()
    ForceUpdateAuras(self)
end

local function SetupPartyAuras(frame, size)
    frame.auras.FilterAura = FilterAura
    frame.auras.SetPosition = AuraSetPoint
    frame.auras.smallSize = size
    frame.auras.bigSize = size
    frame.auras.hideDuration = true
    if not GW.isModern then
        GW.LoadAuras(frame)
        frame:RegisterEvent("UNIT_AURA", GW.UpdateBuffLayout)
        return
    end
    frame.aurasContainer = GW.CreateUnitAuraContainer({
        groupFrame = true,
        pandemicEnabled = function() return GW.settings.unitframes.party.pandemicHighlight end,
        dispelIconEnabled = function() return GW.settings.unitframes.party.dispelIcon end,
        newAuraAnimation = false,
        parent = frame,
        tooltipAnchor = { "ANCHOR_BOTTOMLEFT", -5, -5 },
        elementSpacing = -1,
        lineSpacing = 2,
        onSettingsRefresh = function() ForceUpdateAuras(frame) end,
        -- disjoint pairs along RAID_PLAYER_DISPELLABLE, UpdatePartyAuraContainer turns them on and off
        groups = {
            { key = "buffs", filter = "HELPFUL", size = size, maxFrameCount = 32, hideDuration = true, showPandemic = true },
            { key = "debuffsDispellable", filter = "HARMFUL|RAID_PLAYER_DISPELLABLE", size = size, maxFrameCount = 40, isDebuff = true, hideDuration = true, showDispelIcon = true, dispelIconSize = 10 },
            { key = "debuffs", filter = "HARMFUL|!RAID_PLAYER_DISPELLABLE", size = size, maxFrameCount = 40, isDebuff = true, hideDuration = true },
            { key = "importantDebuffsDispellable", filter = "HARMFUL|RAID_PLAYER_DISPELLABLE", candidateFilters = { isBossAura = true }, size = size, maxFrameCount = 0, isDebuff = true, hideDuration = true, showDispelIcon = true, dispelIconSize = 10 },
            { key = "importantDebuffs", filter = "HARMFUL|!RAID_PLAYER_DISPELLABLE", candidateFilters = { isBossAura = true }, size = size, maxFrameCount = 0, isDebuff = true, hideDuration = true },
        },
    })
end

local PARTY_STATUS_EVENTS = {"UNIT_PHASE", "UNIT_CONNECTION", "UNIT_THREAT_SITUATION_UPDATE", "INCOMING_RESURRECT_CHANGED", "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE", GW.isModern and "INCOMING_SUMMON_CHANGED" or nil}
local PARTY_PORTRAIT_EVENTS = {"UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED", "UNIT_PHASE", "UNIT_CONNECTION"}

local function PartyFrameOnEnter(self)
    GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
    GameTooltip:SetUnit(self.__unit)
    GameTooltip:Show()
end

-- oUF turns every child frame of a header button into an oUF object (the pet), so the look sits in a plain frame made here
local function StylePartyFrame(self, unit)
    self.isPet = self.isChild
    local look = CreateFrame("Frame", self:GetName() .. "Look", self, "GwParty" .. (self.isPet and "Pet" or "") .. "FrameLook" .. (GW.isModern and "Modern" or "") .. "Template")
    look:SetAllPoints()
    for _, key in ipairs(PARTY_FRAME_LOOK_KEYS) do
        self[key] = look[key]
    end
    Mixin(self, GwUnitHealthbarMixin, GwPartyFrameMixin, GwUnitPowerbarMixin)
    self.gwUnit = unit
    ApplyPartyFrameSettings(self)
    SetupPartyFrameLook(self)
    self:ApplyTextTags()
    SetupPartyAuras(self, GW.settings.unitframes.party.auraIconSize - (self.isPet and 6 or 0))

    self.Health = self.health
    self.Health.Override = UpdatePartyHealth
    self.HealthPrediction = {Override = UpdatePartyHealthPrediction, UpdateSize = GW.NoOp}
    self.Power = self.powerbar
    self.Power.frequentUpdates = true
    self.Power.Override = UpdatePartyPower
    self.PreUpdate = UpdatePartyFrame

    self:RegisterForClicks("AnyUp")
    self:SetScript("OnEnter", PartyFrameOnEnter)
    self:SetScript("OnLeave", GameTooltip_Hide)
    if self.isPet then return end

    self.targetGlow = look:CreateTexture(nil, "BACKGROUND", nil, 1)
    self.targetGlow:SetAllPoints(self.portraitBackground)
    self.targetGlow:SetTexture("Interface/AddOns/GW2_UI/textures/party/portrait-selected.png")
    self.targetGlow:SetTexCoord(0, 0.828, 0, 0.6640625)
    self.targetGlow:SetAlpha(0)

    for _, event in ipairs(PARTY_STATUS_EVENTS) do
        self:RegisterEvent(event, self.UpdateAwayData)
    end
    for _, event in ipairs(PARTY_PORTRAIT_EVENTS) do
        self:RegisterEvent(event, self.UpdatePortrait)
    end
    self:RegisterEvent("PORTRAITS_UPDATED", self.UpdatePortrait, true)
    self:RegisterEvent("READY_CHECK", self.UpdateAwayData, true)
    self:RegisterEvent("READY_CHECK_CONFIRM", self.UpdateAwayData, true)
    self:RegisterEvent("READY_CHECK_FINISHED", self.OnReadyCheckFinished, true)
    self:RegisterEvent("PLAYER_TARGET_CHANGED", self.UpdateTargetGlow, true)
end

local function LoadPartyFrames()
    GW.CreateRaidControlFrame()

    GW.oUF:RegisterStyle("GW2_Party", StylePartyFrame)
    GW.oUF:SetActiveStyle("GW2_Party")
    partyHeader = GW.oUF:SpawnHeader("GW2_PartyFrameHeader", nil, "showParty", true)
    partyHeader:SetAttribute("template", partyHeader:GetAttribute("template") .. ", GwPartyHeaderUnitTemplate")
    RegisterMovableFrame(partyHeader, PARTY, "unitframes.party", "Unitframe,Group", {PARTY_FRAME_WIDTH, PARTY_FRAME_HEIGHT})
    partyHeader:ClearAllPoints()
    partyHeader:SetPoint("TOPLEFT", partyHeader.gwMover)

    -- creates all five buttons now, the header cannot make new ones in combat
    partyHeader:Show()
    partyHeader:SetAttribute("startingIndex", -4)
    partyHeader:SetAttribute("startingIndex", 1)

    UpdatePlayerInPartySetting(GW.settings.groupFrames.enabled and GW.settings.groupFrames.party.enabled)
    UpdatePetVisibility()
end
GW.LoadPartyFrames = LoadPartyFrames
