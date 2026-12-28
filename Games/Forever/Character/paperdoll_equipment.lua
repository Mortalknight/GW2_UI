---@class GW2
local GW = select(2, ...)
local L = GW.L
local PDE = GW.PaperDollEquipment

local SLOT_BACKGROUND = "Interface/AddOns/GW2_UI/textures/character/slot-bg-classic.png"
local PlayerSlots = {
    CharacterHeadSlot = {0, 0.25, 0, 0.125},
    CharacterNeckSlot = {0.25, 0.5, 0, 0.125},
    CharacterShoulderSlot = {0.5, 0.75, 0.25, 0.375},
    CharacterBackSlot = {0.75, 1, 0, 0.125},
    CharacterChestSlot = {0.75, 1, 0.25, 0.375},
    CharacterShirtSlot = {0.75, 1, 0.25, 0.375},
    CharacterTabardSlot = {0.25, 0.5, 0.375, 0.5},
    CharacterWristSlot = {0.75, 1, 0.125, 0.25},
    CharacterHandsSlot = {0, 0.25, 0.375, 0.5},
    CharacterWaistSlot = {0.25, 0.5, 0.25, 0.375},
    CharacterLegsSlot = {0, 0.25, 0.25, 0.375},
    CharacterFeetSlot = {0.5, 0.75, 0.125, 0.25},
    CharacterFinger0Slot = {0.5, 0.75, 0, 0.125},
    CharacterFinger1Slot = {0.5, 0.75, 0, 0.125},
    CharacterTrinket0Slot = {0.5, 0.75, 0.375, 0.5},
    CharacterTrinket1Slot = {0.5, 0.75, 0.375, 0.5},
    CharacterMainHandSlot = {0.25, 0.5, 0.125, 0.25},
    CharacterSecondaryHandSlot = {0, 0.25, 0.125, 0.25},
    CharacterRangedSlot = {0, 0.25, 0.5, 0.625},
    CharacterAmmoSlot = {0.75, 1, 0.375, 0.5},
}
local RELIC_SLOT_COORDS = {0.25, 0.5, 0.5, 0.625}

local RESISTANCE_STATS = {"ARCANE_RESIST", "FIRE_RESIST", "FROST_RESIST", "NATURE_RESIST", "SHADOW_RESIST"}

-- the shared item button template still carries the azerite overlay, no such items exist here
local function HideAzeriteOverlay(button)
    if button.ResetAzeriteItem then
        button:ResetAzeriteItem()
    end
    if button.AzeriteTexture then
        button.AzeriteTexture:SetAlpha(0)
    end
    if button.AvailableTraitFrame then
        button.AvailableTraitFrame:Hide()
    end
    if button.IconOverlay then
        button.IconOverlay:Hide()
    end
    if not button.gwAzeriteHooked and button.DisplayAsAzeriteItem then
        hooksecurefunc(button, "DisplayAsAzeriteItem", HideAzeriteOverlay)
        hooksecurefunc(button, "DisplayAsAzeriteEmpoweredItem", HideAzeriteOverlay)
        button.gwAzeriteHooked = true
    end
end
---------- stats ----------

local function AddStatTile(self, entries, group, statKey, hideAt, editMode)
    if not PAPERDOLL_STATINFO[statKey] then return end
    local frame = PDE.GetStatListFrame(self)
    frame.unit = "player"
    frame.Value:SetText("")
    local ok = pcall(PAPERDOLL_STATINFO[statKey].updateFunc, frame, "player")

    local value = frame.Value:GetText()
    if not ok or not value or strtrim(value) == "" then
        self.statsFramePool:Release(frame)
        return
    end

    local visible = GW.StatsPicker.IsVisible(statKey, not hideAt or hideAt ~= frame.numericValue)
    if visible or editMode then
        frame.stat = statKey
        frame.group = group
        frame.gwStatVisible = visible
        tinsert(entries, frame)
    else
        self.statsFramePool:Release(frame)
    end
end

-- blizzard keeps the stats secret in combat and restricted content like battlegrounds, a box that was never
-- filled tells why it is empty
local function SetStatsHint(self, shown)
    if shown and not self.statsHint then
        self.statsHint = self.stats:CreateFontString(nil, "OVERLAY")
        self.statsHint:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        self.statsHint:SetTextColor(GW.Colors.SkinColors.Disabled:GetRGB())
        self.statsHint:SetPoint("TOPLEFT", self.stats, "TOPLEFT", 10, -50)
        self.statsHint:SetPoint("TOPRIGHT", self.stats, "TOPRIGHT", -10, -50)
        self.statsHint:SetText(L["Your stats can not be read here, they show again after the fight or the match."])
    end
    if self.statsHint then
        self.statsHint:SetShown(shown)
    end
end

local function updateStats(self)
    PDE.UpdateItemLevel(self)

    if InCombatLockdown() or GW.IsRestrictedAuras() then
        SetStatsHint(self, self.statsFramePool:GetNumActive() == 0)
        if InCombatLockdown() then
            GW.CombatQueue:Queue("update character stats", updateStats, {self})
        end
        return
    end
    SetStatsHint(self, false)
    self.statsFramePool:ReleaseAll()

    local editMode = GW.StatsPicker.IsEditMode(self.stats)
    local entries = {}

    PDE.AddSetBonusTile(self, entries, editMode)

    for _, category in ipairs(PAPERDOLL_STATCATEGORIES) do
        if category.unit ~= "pet" then
            for _, stat in ipairs(category.stats) do
                if not stat.showFunc or stat.showFunc() then
                    AddStatTile(self, entries, category.categoryName, stat.stat, stat.hideAt, editMode)
                end
            end
        end
    end
    for _, statKey in ipairs(RESISTANCE_STATS) do
        AddStatTile(self, entries, STAT_CATEGORY_RESISTANCE, statKey, 0, editMode)
    end

    PDE.AddDurabilityTile(self, entries)
    GW.StatsPicker.Layout(self.stats, entries)
end

local function stats_QueuedUpdate(self)
    self:SetScript("OnUpdate", nil)
    updateStats(self:GetParent())
end

local function updateUnitData(self)
    self.characterName:SetText(UnitPVPName("player"))
    self.characterData:SetText(LEVEL .. " " .. GW.mylevel .. " " .. GW.myLocalizedRace .. " " .. GW.myLocalizedClass)
end

local function stats_OnEvent(self, event, ...)
    local unit = ...
    local parent = self:GetParent()
    if event == "PLAYER_ENTERING_WORLD" or ((event == "UNIT_MODEL_CHANGED" or event == "UNIT_NAME_UPDATE") and unit == "player") then
        parent.model:SetUnit("player", false)
        updateUnitData(parent)
        return
    end
    if not GW.inWorld then
        return
    end
    if event == "UNIT_LEVEL" and unit == "player" then
        updateUnitData(parent)
    end
    if type(unit) ~= "string" or unit == "player" then
        self:SetScript("OnUpdate", stats_QueuedUpdate)
    end
end

local STATS_EVENTS = {
    "PLAYER_ENTERING_WORLD", "CHARACTER_POINTS_CHANGED", "SKILL_LINES_CHANGED", "COMBAT_RATING_UPDATE",
    "BAG_UPDATE", "PLAYER_EQUIPMENT_CHANGED", "PLAYERBANKSLOTS_CHANGED", "PLAYER_AVG_ITEM_LEVEL_UPDATE",
    "PLAYER_DAMAGE_DONE_MODS", "SPELL_POWER_CHANGED", "UPDATE_INVENTORY_ALERTS", "SPEED_UPDATE", "ADDON_RESTRICTION_STATE_CHANGED",
}
-- only for the player, they fire for every nameplate as well
local STATS_UNIT_EVENTS = {
    "UNIT_MODEL_CHANGED", "UNIT_LEVEL", "UNIT_STATS", "UNIT_RANGEDDAMAGE", "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER",
    "UNIT_ATTACK", "UNIT_SPELL_HASTE", "UNIT_RESISTANCES", "UNIT_DEFENSE", "UNIT_NAME_UPDATE", "UNIT_INVENTORY_CHANGED",
    "UNIT_DAMAGE", "UNIT_ATTACK_SPEED", "UNIT_MAXHEALTH", "UNIT_AURA",
}

local function RegisterStatsEvents(frame)
    for _, event in ipairs(STATS_EVENTS) do
        pcall(frame.RegisterEvent, frame, event)
    end
    for _, event in ipairs(STATS_UNIT_EVENTS) do
        pcall(frame.RegisterUnitEvent, frame, event, "player")
    end
end

local function CharacterSlots(dressingRoom)
    return {
        {CharacterHeadSlot, dressingRoom.gear, "TOPLEFT", "TOPLEFT", 0, 0, 50},
        {CharacterShoulderSlot, CharacterHeadSlot, "TOPLEFT", "BOTTOMLEFT", 0, -5, 50},
        {CharacterChestSlot, CharacterShoulderSlot, "TOPLEFT", "BOTTOMLEFT", 0, -5, 50},
        {CharacterWristSlot, CharacterChestSlot, "TOPLEFT", "BOTTOMLEFT", 0, -5, 50},
        {CharacterHandsSlot, CharacterWristSlot, "TOPLEFT", "BOTTOMLEFT", 0, -5, 50},
        {CharacterWaistSlot, CharacterHandsSlot, "TOPLEFT", "BOTTOMLEFT", 0, -5, 50},
        {CharacterLegsSlot, CharacterWaistSlot, "TOPLEFT", "BOTTOMLEFT", 0, -5, 50},
        {CharacterFeetSlot, CharacterLegsSlot, "TOPLEFT", "BOTTOMLEFT", 0, -5, 50},
        {CharacterMainHandSlot, CharacterFeetSlot, "TOPLEFT", "BOTTOMLEFT", 0, -34, 50},
        {CharacterSecondaryHandSlot, CharacterMainHandSlot, "TOPLEFT", "TOPRIGHT", 5, 0, 50},
        {CharacterRangedSlot, CharacterMainHandSlot, "TOPLEFT", "BOTTOMLEFT", 0, -5, 50},
        {CharacterAmmoSlot, CharacterRangedSlot, "TOPLEFT", "TOPRIGHT", 5, 0, 50},

        {CharacterTabardSlot, dressingRoom.stats, "TOPRIGHT", "BOTTOMRIGHT", -5, -20, 40},
        {CharacterShirtSlot, CharacterTabardSlot, "TOPRIGHT", "BOTTOMRIGHT", 0, -5, 40},
        {CharacterTrinket0Slot, CharacterTabardSlot, "TOPRIGHT", "TOPLEFT", -5, 0, 40},
        {CharacterTrinket1Slot, CharacterTrinket0Slot, "TOPRIGHT", "BOTTOMRIGHT", 0, -5, 40},
        {CharacterFinger0Slot, CharacterTrinket0Slot, "TOPRIGHT", "TOPLEFT", -5, 0, 40},
        {CharacterFinger1Slot, CharacterFinger0Slot, "TOPRIGHT", "BOTTOMRIGHT", 0, -5, 40},
        {CharacterNeckSlot, CharacterFinger0Slot, "TOPRIGHT", "TOPLEFT", -5, 0, 40},
        {CharacterBackSlot, CharacterNeckSlot, "TOPRIGHT", "BOTTOMRIGHT", 0, -5, 40},
    }
end

local function LoadPDBagList(fmMenu, parent)
    -- paladins, shamans and druids carry a relic instead of a ranged weapon and have no ammo
    local hasRelicSlot = UnitHasRelicSlot("player")
    if hasRelicSlot then
        PlayerSlots.CharacterRangedSlot = RELIC_SLOT_COORDS
    end

    local fmGDR, fmGPDBIL = PDE.CreateBagList(fmMenu, parent, {
        characterSlots = CharacterSlots,
        slotBackground = SLOT_BACKGROUND,
        playerSlots = PlayerSlots,
        updateStats = updateStats,
        updateUnitData = updateUnitData,
        onGrabSlot = HideAzeriteOverlay,
        styleBagItem = HideAzeriteOverlay,
    })

    fmGDR.stats:SetScript("OnEvent", stats_OnEvent)
    RegisterStatsEvents(fmGDR.stats)

    -- blizzards ammo OnShow hides the border again, only our part restores it: its slot update called from here taints the gamepad ui
    CharacterAmmoSlot:SetShown(UnitUsesAmmo("player"))
    CharacterAmmoSlot:HookScript("OnShow", PDE.UpdateItemSlot)

    return fmGDR, fmGPDBIL
end
GW.LoadPDBagList = LoadPDBagList
