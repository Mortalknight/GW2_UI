---@class GW2
local GW = select(2, ...)
local L = GW.L

local TILE_SIZE = 36
local TILE_WIDTH = 62
local TILE_HEIGHT = 58
local MIN_SECONDS = 300
local MIN_GROUP_BUFF_SECONDS = 60
local MIN_DURABILITY = 40
local MIN_AMMO = 200
-- food buffs have a spell per food but share their names
local FOOD_BUFFS = {19705, 462187, 18125, 18191, 18192, 18193, 18194, 18222, 22730, 43722}
local STATE_COLORS = {ok = GW.Colors.IndicatorColors.Green, missing = GW.Colors.IndicatorColors.Red, unknown = GW.Colors.IndicatorColors.Grey}
local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS

-- one tile per entry: the level a class learns it at and the buffs that count, ranks share their name
local GROUP_BUFFS = GW.Retail and {
    {classes = {PRIEST = 6}, spells = {21562}},
    {classes = {MAGE = 8}, spells = {1459}},
    {classes = {DRUID = 9}, spells = {1126}},
    {classes = {WARRIOR = 10}, spells = {6673}},
    {classes = {SHAMAN = 16}, spells = {462854}},
    {classes = {EVOKER = 30}, spells = {364342}},
} or GW.Mists and {
    {classes = {PRIEST = 22}, spells = {21562, 469, 109773}},
    {classes = {MAGE = 58}, spells = {1459, 61316}},
    {classes = {DRUID = 62, MONK = 22}, spells = {1126, 115921, 20217}},
    {classes = {PALADIN = 30}, spells = {20217, 19740}},
} or {
    {classes = {PRIEST = 1}, spells = {1243, 21562}, maxRank = GW.Wrath and 48161 or GW.TBC and 25389 or 10938},
    {classes = {MAGE = 1}, spells = {1459, 23028, 61024, 61316}, maxRank = GW.Wrath and 42995 or GW.TBC and 27126 or 10157, notFor = {WARRIOR = true, ROGUE = true, DEATHKNIGHT = true}},
    {classes = {DRUID = 1}, spells = {1126, 21849}, maxRank = GW.Wrath and 48469 or GW.TBC and 26990 or 9885},
    {classes = {PALADIN = 4}, spells = {19740, 19742, 20217, 1038, 19977, 20911, 25782, 25894, 25898, 25895, 25890, 25899}, maxRank = GW.Wrath and 48932 or GW.TBC and 27140 or 25291},
}

local kindOfSpell = {}
for kind, spellIDs in pairs(GW.ReadyCheckConsumables) do
    for _, spellID in ipairs(spellIDs) do
        kindOfSpell[spellID] = kind
    end
end

local panel

-- the best usable item of each kind
local function ScanBags()
    local items, levels = {}, {}
    for bagID = BACKPACK_CONTAINER, LAST_BAG do
        for slotID = 1, C_Container.GetContainerNumSlots(bagID) do
            local itemID = C_Container.GetContainerItemID(bagID, slotID)
            local spellID = itemID and select(2, C_Item.GetItemSpell(itemID))
            local kind = spellID and kindOfSpell[spellID]
            if kind then
                local _, _, _, level, minLevel = C_Item.GetItemInfo(itemID)
                if level and minLevel <= UnitLevel("player") and level > (levels[kind] or -1) then
                    items[kind], levels[kind] = itemID, level
                end
            end
        end
    end
    return items
end

local function GetBuff(spellIDs, byName)
    for _, spellID in ipairs(spellIDs) do
        local name = byName and C_Spell.GetSpellName(spellID)
        local aura = name and C_UnitAuras.GetAuraDataBySpellName("player", name, "HELPFUL") or C_UnitAuras.GetPlayerAuraBySpellID(spellID)
        if aura then
            return aura.expirationTime == 0 and math.huge or aura.expirationTime - GetTime(), aura.icon, aura.spellId
        end
    end
end

local function GetGroupLevels()
    local levels = {[GW.myclass] = UnitLevel("player")}
    for i = 1, GetNumGroupMembers() do
        local unit = (IsInRaid() and "raid" or "party") .. i
        local class = UnitClassBase(unit)
        if GW.NotSecretValue(class) and class and UnitIsConnected(unit) then
            levels[class] = math.max(levels[class] or 0, UnitLevel(unit))
        end
    end
    return levels
end

local function GetWeaponSeconds(slot)
    if C_PaperDollInfo.GetTemporaryEnchantmentInfo then
        local info = C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot)
        return info and (info.hasExpirationTime and info.remainingTimeMs / 1000 or math.huge)
    end
    local hasMain, mainRemaining, _, _, hasOff, offRemaining = GetWeaponEnchantInfo()
    if slot == INVSLOT_OFFHAND then
        return hasOff and offRemaining / 1000
    end
    return hasMain and mainRemaining / 1000
end

local function GetLowestDurability()
    local lowest = 100
    for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
        local current, maximum = GetInventoryItemDurability(slot)
        if current and maximum > 0 then
            lowest = math.min(lowest, current / maximum * 100)
        end
    end
    return lowest
end

local function UsesAmmo()
    if UnitUsesAmmo then return UnitUsesAmmo("player") end
    return not GW.Mists and GW.myclass == "HUNTER"
end

local function SetTile(tile, state, value, icon, itemID)
    tile.state = state
    tile.itemID = itemID
    tile:SetAttribute("item", itemID and "item:" .. itemID)
    tile.icon:SetTexture(icon)
    tile.icon:SetDesaturated(state == "unknown" or value == 0)
    tile.value:SetText(value or "")
    tile.backdrop:SetBackdropBorderColor(STATE_COLORS[state]:GetRGB())
    tile:Show()
end

-- tiles with a default icon always count, a weapon enchant only with an item for it in the bags
local function SetTimedTile(tile, seconds, icon, itemID, isSecret)
    local itemIcon = itemID and C_Item.GetItemIconByID(itemID) or icon or tile.defaultIcon
    if isSecret then
        SetTile(tile, "unknown", "?", itemIcon, itemID)
    elseif seconds and seconds >= (tile.buff and MIN_GROUP_BUFF_SECONDS or MIN_SECONDS) then
        SetTile(tile, "ok", seconds < math.huge and GW.TimeCount(seconds), icon)
    elseif seconds or itemID or tile.defaultIcon then
        SetTile(tile, "missing", not tile.buff and (itemID and C_Item.GetItemCount(itemID) or 0), itemIcon, itemID)
    else
        tile:Hide()
    end
end

local function UpdateGroupBuffs(isSecret)
    local levels = GetGroupLevels()
    for _, tile in ipairs(panel.buffTiles) do
        local provider
        for class, level in pairs(tile.buff.classes) do
            if levels[class] and levels[class] >= level then
                provider = class
            end
        end
        if provider then
            tile.label:SetText(LOCALIZED_CLASS_NAMES_MALE[provider])
            tile.label:SetTextColor(GW.GWGetClassColor(provider, true):GetRGB())
            local seconds, icon, spellID
            if not isSecret then
                seconds, icon, spellID = GetBuff(tile.buff.spells, true)
            end
            tile.spellID = spellID or tile.buff.maxRank or tile.buff.spells[1]
            SetTimedTile(tile, seconds, icon, nil, isSecret)
        else
            tile:Hide()
        end
    end
end

local function GetShownTiles(row)
    local shown, isPrepared = {}, true
    for _, tile in ipairs(row) do
        if tile:IsShown() then
            shown[#shown + 1] = tile
            isPrepared = isPrepared and tile.state == "ok"
        end
    end
    return shown, isPrepared
end

local function LayoutTiles(shown, y, isShown)
    for i, tile in ipairs(shown) do
        tile:SetPoint("TOP", (i - (#shown + 1) / 2) * TILE_WIDTH, y)
        tile:SetShown(isShown)
    end
end

local function UpdatePanel()
    if InCombatLockdown() then return end

    local tiles, items, isSecret = panel.tiles, ScanBags(), GW.AreAurasSecret()
    local foodSeconds, foodIcon, flaskSeconds, flaskIcon
    if not isSecret then
        foodSeconds, foodIcon = GetBuff(FOOD_BUFFS, true)
        flaskSeconds, flaskIcon = GetBuff(GW.ReadyCheckConsumables.flask)
    end
    SetTimedTile(tiles.food, foodSeconds, foodIcon, items.food, isSecret)
    SetTimedTile(tiles.flask, flaskSeconds, flaskIcon, items.flask, isSecret)
    SetTimedTile(tiles.weapon, GetWeaponSeconds(INVSLOT_MAINHAND), GetInventoryItemTexture("player", INVSLOT_MAINHAND), items.weapon)
    if C_PaperDollInfo.OffhandHasWeapon() then
        SetTimedTile(tiles.offhand, GetWeaponSeconds(INVSLOT_OFFHAND), GetInventoryItemTexture("player", INVSLOT_OFFHAND), items.weapon)
    else
        tiles.offhand:Hide()
    end
    UpdateGroupBuffs(isSecret)

    local durability = GetLowestDurability()
    SetTile(tiles.durability, durability < MIN_DURABILITY and "missing" or "ok", format("%d%%", durability), "Interface/AddOns/GW2_UI/textures/icons/repair.png")

    if UsesAmmo() then
        local ammo = GetInventoryItemID("player", INVSLOT_AMMO) and GetInventoryItemCount("player", INVSLOT_AMMO) or 0
        SetTile(tiles.ammo, ammo < MIN_AMMO and "missing" or "ok", ammo, GetInventoryItemTexture("player", INVSLOT_AMMO) or "Interface/Icons/INV_Ammo_Arrow_02")
    end

    local shown, isSelfPrepared = GetShownTiles(tiles)
    local shownBuffs, isBuffed = GetShownTiles(panel.buffTiles)
    local isPrepared = isSelfPrepared and isBuffed
    LayoutTiles(shown, -10, not isPrepared)
    LayoutTiles(shownBuffs, -10 - TILE_HEIGHT, not isPrepared)
    panel.prepared:SetShown(isPrepared)
    panel:SetSize(math.max(ReadyCheckFrame:GetWidth(), #shown * TILE_WIDTH + 10, #shownBuffs * TILE_WIDTH + 10), isPrepared and 30 or 10 + TILE_HEIGHT * (#shownBuffs > 0 and 2 or 1))
end

local function Tile_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if self.itemID then
        GameTooltip:SetItemByID(self.itemID)
    elseif self.spellID then
        GameTooltip:SetSpellByID(self.spellID)
    else
        GameTooltip:SetText(self.label:GetText())
    end
    GameTooltip:Show()
end

local function CreateTile(row, name, defaultIcon)
    local tile = CreateFrame("Button", nil, panel, "SecureActionButtonTemplate")
    tile.defaultIcon = defaultIcon
    tile:SetSize(TILE_SIZE, TILE_SIZE)
    tile:RegisterForClicks("AnyUp", "AnyDown")
    tile:SetAttribute("type", "item")
    tile:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder, true)
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon:SetAllPoints()
    tile.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tile.value = tile:CreateFontString(nil, "OVERLAY")
    tile.value:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "OUTLINE")
    tile.value:SetPoint("BOTTOMRIGHT", -1, 1)
    tile.label = tile:CreateFontString(nil, "OVERLAY")
    tile.label:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
    tile.label:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    tile.label:SetPoint("TOP", tile, "BOTTOM", 0, -4)
    tile.label:SetWidth(TILE_WIDTH)
    tile.label:SetWordWrap(false)
    tile.label:SetText(name)
    tile:SetScript("OnEnter", Tile_OnEnter)
    tile:SetScript("OnLeave", GameTooltip_Hide)
    tile:Hide()

    row[#row + 1] = tile
    return tile
end

local function CreatePanel()
    panel = CreateFrame("Frame", "GwReadyCheckPreparation", UIParent)
    panel:Hide()
    panel:SetFrameStrata("DIALOG")
    panel:GwCreateBackdrop(GW.BackdropTemplates.Default)
    panel.prepared = panel:CreateFontString(nil, "OVERLAY")
    panel.prepared:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal, "SHADOW")
    panel.prepared:SetTextColor(GW.Colors.IndicatorColors.Green:GetRGB())
    panel.prepared:SetPoint("CENTER")
    panel.prepared:SetText(L["Well prepared"])

    local tiles = {}
    panel.tiles = tiles
    tiles.food = CreateTile(tiles, POWER_TYPE_FOOD, "Interface/Icons/INV_Misc_Food_15")
    tiles.flask = CreateTile(tiles, L["Flask"], "Interface/Icons/INV_Potion_62")
    tiles.weapon = CreateTile(tiles, MAINHANDSLOT)
    tiles.weapon:SetAttribute("target-slot", INVSLOT_MAINHAND)
    tiles.offhand = CreateTile(tiles, SECONDARYHANDSLOT)
    tiles.offhand:SetAttribute("target-slot", INVSLOT_OFFHAND)
    tiles.durability = CreateTile(tiles, DURABILITY)
    tiles.ammo = CreateTile(tiles, AMMOSLOT)

    panel.buffTiles = {}
    for _, buff in ipairs(GROUP_BUFFS) do
        if not (buff.notFor and buff.notFor[GW.myclass]) then
            CreateTile(panel.buffTiles, nil, C_Spell.GetSpellTexture(buff.spells[1])).buff = buff
        end
    end

    panel:SetScript("OnHide", panel.UnregisterAllEvents)
    panel:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            self:Hide()
        else
            UpdatePanel()
        end
    end)
end

local function ShowPanel()
    if not GW.settings.general.readyCheckPreparation or InCombatLockdown() then return end
    if not panel then
        CreatePanel()
    end

    -- anchored to the window or a child of it, our secure buttons would lock it in combat
    panel:ClearAllPoints()
    panel:SetPoint("TOP", UIParent, "BOTTOMLEFT", ReadyCheckFrame:GetCenter(), ReadyCheckFrame:GetBottom() - 4)
    panel:RegisterUnitEvent("UNIT_AURA", "player")
    for _, event in ipairs({"PLAYER_REGEN_DISABLED", "BAG_UPDATE_DELAYED", "UNIT_INVENTORY_CHANGED", "UPDATE_INVENTORY_DURABILITY"}) do
        panel:RegisterEvent(event)
    end
    UpdatePanel()
    panel:Show()
end

function GW.LoadReadyCheckPreparation()
    ReadyCheckFrame:HookScript("OnShow", ShowPanel)
    ReadyCheckFrame:HookScript("OnHide", function()
        if panel and not InCombatLockdown() then
            panel:Hide()
        end
    end)
end
