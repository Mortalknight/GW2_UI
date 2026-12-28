---@class GW2
local GW = select(2, ...)

-- the parts of the hero panel the classic clients share; their character.lua keep what differs
local HeroPanel = {}
GW.HeroPanel = HeroPanel

HeroPanel.PlayerSlots = {
    ["CharacterHeadSlot"] = {0, 0.25, 0, 0.125},
    ["CharacterNeckSlot"] = {0.25, 0.5, 0, 0.125},
    ["CharacterShoulderSlot"] = {0.5, 0.75, 0.25, 0.375},
    ["CharacterBackSlot"] = {0.75, 1, 0, 0.125},
    ["CharacterChestSlot"] = {0.75, 1, 0.25, 0.375},
    ["CharacterShirtSlot"] = {0.75, 1, 0.25, 0.375},
    ["CharacterTabardSlot"] = {0.25, 0.5, 0.375, 0.5},
    ["CharacterWristSlot"] = {0.75, 1, 0.125, 0.25},
    ["CharacterHandsSlot"] = {0, 0.25, 0.375, 0.5},
    ["CharacterWaistSlot"] = {0.25, 0.5, 0.25, 0.375},
    ["CharacterLegsSlot"] = {0, 0.25, 0.25, 0.375},
    ["CharacterFeetSlot"] = {0.5, 0.75, 0.125, 0.25},
    ["CharacterFinger0Slot"] = {0.5, 0.75, 0, 0.125},
    ["CharacterFinger1Slot"] = {0.5, 0.75, 0, 0.125},
    ["CharacterTrinket0Slot"] = {0.5, 0.75, 0.375, 0.5},
    ["CharacterTrinket1Slot"] = {0.5, 0.75, 0.375, 0.5},
    ["CharacterMainHandSlot"] = {0.25, 0.5, 0.125, 0.25},
    ["CharacterSecondaryHandSlot"] = {0, 0.25, 0.125, 0.25},
    ["CharacterRangedSlot"] = {0.25, 0.5, 0.5, 0.625},
    ["CharacterAmmoSlot"] = {0.75, 1, 0.375, 0.5},
}

function HeroPanel.SetupBackButton(_, fmBtn, key)
    GW.CharacterMenuButtonBack_OnLoad(fmBtn, key, true)
    GW.SetCharacterWindowOpenAttribute(fmBtn, "paperdoll", false)
end

local function StatOnEnter(self)
    if self.stat == "DURABILITY" then
        GW.DurabilityTooltip(self)
        return
    elseif self.stat == "MASTERY" then
        Mastery_OnEnter(self)
        return
    elseif self.stat == "MOVESPEED" then
        MovementSpeed_OnEnter(self)
        return
    end
    if not self.tooltip then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.tooltip, 1, 1, 1)
    if self.tooltip2 then
        GameTooltip:AddLine(self.tooltip2, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
    end
    GameTooltip:Show()
end

local statRows, statTiles = {}, {}

local function AddStat(group, stat, name, text, tooltip, tooltip2)
    local stats = GwDressingRoom.stats
    local row = statRows[stat]
    if not row then
        row = CreateFrame("Frame", nil, stats, "GwPaperDollStat")
        row:SetScript("OnEnter", StatOnEnter)
        row:SetScript("OnLeave", GameTooltip_Hide)
        GW.StatsPicker.SetupRow(row)
        GW.StatsPicker.RegisterTile(stats, row)
        row.stat = stat
        row.group = group
        statRows[stat] = row
    end
    row.Label:SetText(name)
    row.Value:SetText(text)
    row.tooltip, row.tooltip2 = tooltip, tooltip2
    row.gwStatVisible = GW.StatsPicker.IsVisible(stat, true)
    tinsert(statTiles, row)
    return row
end

function HeroPanel.UpdateStats()
    wipe(statTiles)

    for i = 1, 5 do
        AddStat(PLAYERSTAT_BASE_STATS, GW.stats.PRIMARY_STATS[i], GW.stats.getPrimary(i))
    end
    if GW.Mists then
        AddStat(PLAYERSTAT_BASE_STATS, "MASTERY", STAT_MASTERY, GW.stats.getMastery())
    end

    if GW.Classic then
        AddStat(STAT_CATEGORY_MELEE, "ATTACKRATING", ATTACK_TOOLTIP, GW.stats.getAttackBothHands())
    end
    AddStat(STAT_CATEGORY_MELEE, "DAMAGE", DAMAGE, GW.stats.getDamage())
    AddStat(STAT_CATEGORY_MELEE, "ATTACKPOWER", ATTACK_POWER_TOOLTIP, GW.stats.getAttackPower())

    if GW.Classic and GW.stats.getRangedAttack() then
        AddStat(STAT_CATEGORY_RANGED, "RANGEDATTACK", RANGED_ATTACK_TOOLTIP, GW.stats.getRangedAttack())
    end
    if GW.stats.getRangedDamage() then
        AddStat(STAT_CATEGORY_RANGED, "RANGEDDAMAGE", RANGED_DAMAGE_TOOLTIP, GW.stats.getRangedDamage())
        AddStat(STAT_CATEGORY_RANGED, "RANGEDATTACKPOWER", RANGED_ATTACK_POWER, GW.stats.getRangedAttackPower())
    end

    AddStat(STAT_CATEGORY_DEFENSE, "ARMOR", ARMOR, GW.stats.getArmor())
    if GW.Mists then
        local speedRow = AddStat(STAT_CATEGORY_GENERAL, "MOVESPEED", STAT_MOVEMENT_SPEED)
        speedRow.wasSwimming = nil
        speedRow.unit = "player"
        speedRow:SetScript("OnUpdate", MovementSpeed_OnUpdate)
        MovementSpeed_OnUpdate(speedRow)
    else
        -- before wrath only for the tank classes
        if GW.Wrath or GW.myClassID == 1 or GW.myClassID == 2 or GW.myClassID == 11 then
            AddStat(STAT_CATEGORY_DEFENSE, "DEFENSE", DEFENSE, GW.stats.getDefense())
        end
        for i = 2, 6 do
            AddStat(STAT_CATEGORY_RESISTANCE, GW.stats.RESITANCE_STATS[i], GW.stats.getResitance(i))
        end
    end
    GW.WatchDurability(AddStat(STAT_CATEGORY_GENERAL, "DURABILITY", DURABILITY))

    GW.StatsPicker.Layout(GwDressingRoom.stats, statTiles)
end

function HeroPanel.UpdatePetStats(stats)
    local numRows = 0
    local function AddPetStat(name, text, tooltip, tooltip2)
        numRows = numRows + 1
        local row = GW.PetPage.GetStatRow(stats, numRows)
        row.Label:SetText(name)
        row.Value:SetText(text)
        row.tooltip, row.tooltip2 = tooltip, tooltip2
    end

    for i = 1, 5 do
        AddPetStat(GW.stats.getPrimary(i, "pet"))
    end
    AddPetStat(ATTACK_POWER_TOOLTIP, GW.stats.getAttackPower("pet"))
    AddPetStat(DAMAGE, GW.stats.getDamage("pet"))
    AddPetStat(ARMOR, GW.stats.getArmor("pet"))
    if not GW.Mists then
        for i = 2, 6 do
            AddPetStat(GW.stats.getResitance(i, "pet"))
        end
    end
    GW.PetPage.FinishStats(stats, numRows)
end

function GW.SetItemButtonBorderQuality(button, quality)
    -- grey items get a border too; blizzard's bag colors would make common items grey as well, ours are white
    local color = quality and GW.GetQualityColor(quality)
    if color then
        button.IconBorder:Show()
        button.IconBorder:SetVertexColor(color.r, color.g, color.b)
    else
        button.IconBorder:Hide()
    end
end

function HeroPanel.SlotButton_Update(self)
    local slot = self:GetID()
    local textureName = GetInventoryItemTexture("player", slot)
    local cooldown = _G[self:GetName() .. "Cooldown"]

    if textureName then
        if (GetInventoryItemBroken("player", slot) or GetInventoryItemEquippedUnusable("player", slot)) then
            SetItemButtonTextureVertexColor(self, 0.9, 0, 0)
        else
            SetItemButtonTextureVertexColor(self, 1.0, 1.0, 1.0)
        end

        if self.repairIcon then
            local current, maximum = GetInventoryItemDurability(slot)
            if current ~= nil and (current / maximum) < 0.5 then
                self.repairIcon:Show()
                if (current / maximum) == 0 then
                    self.repairIcon:SetTexCoord(0, 1, 0.5, 1)
                else
                    self.repairIcon:SetTexCoord(0, 1, 0, 0.5)
                end
            else
                self.repairIcon:Hide()
            end
        end

        if cooldown then
            local start, duration, enable = GetInventoryItemCooldown("player", slot)
            CooldownFrame_Set(cooldown, start, duration, enable)
        end
        self.hasItem = 1
    else
        if self.repairIcon then self.repairIcon:Hide() end
    end

    if GW.settings.windows.character.itemInfo and self.itemlevel then
        local itemLink = GetInventoryItemLink("player", slot)
        if itemLink then
            local iLvl = C_Item.GetDetailedItemLevelInfo(itemLink)
            if iLvl then
                local quality = GetInventoryItemQuality("player", slot)
                if quality then
                    local r, g, b = C_Item.GetItemQualityColor(quality)
                    self.itemlevel:SetTextColor(r or 1, g or 1, b or 1, 1)
                end
                self.itemlevel:SetText(iLvl)
            else
                self.itemlevel:SetText("")
            end
        else
            self.itemlevel:SetText("")
        end
    elseif self.itemlevel then
        self.itemlevel:SetText("")
    end

    if self.IconBorder then
        local quality = GetInventoryItemQuality("player", slot)
        GW.SetItemButtonBorderQuality(self, quality)
    end
end

function HeroPanel.GrabDefaultSlot(slot, anchor, parent, size)
    slot:ClearAllPoints()
    slot:SetPoint(unpack(anchor))
    slot:SetParent(parent)
    slot:SetSize(size, size)
    slot:GwStripTextures()
    slot:SetFrameLevel(parent:GetFrameLevel() + 15)

    if slot.icon then
        slot.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        slot.icon:SetAlpha(0.9)
        slot.icon:SetAllPoints(slot)
    else
        local icon = _G[slot:GetName() .. "IconTexture"]
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        icon:SetAlpha(0.9)
        icon:SetAllPoints(slot)
        slot.icon = icon
    end
    if slot.IconBorder then
        slot.IconBorder:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png")
        slot.IconBorder:SetAllPoints(slot)
        slot.IconBorder:SetParent(slot)
    end

    local cooldown = _G[slot:GetName() .. "Cooldown"]
    if cooldown then
        GW.RegisterCooldown(cooldown)
    end

    slot:GetNormalTexture():SetTexture(nil)

    local high = slot:GetHighlightTexture()
    high:SetAllPoints(slot)
    high:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png")
    high:SetBlendMode("ADD")
    high:SetAlpha(0.33)

    if slot ~= CharacterAmmoSlot then
        slot.repairIcon = slot:CreateTexture(nil, "OVERLAY")
        slot.repairIcon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 0, 0)
        slot.repairIcon:SetTexture("Interface/AddOns/GW2_UI/textures/globe/repair.png")
        slot.repairIcon:SetTexCoord(0, 1, 0.5, 1)
        slot.repairIcon:SetSize(20, 20)

        slot.itemlevel = slot:CreateFontString(nil, "OVERLAY")
        slot.itemlevel:SetSize(size, 10)
        slot.itemlevel:SetPoint("BOTTOMLEFT", 1, 2)
        slot.itemlevel:SetTextColor(1, 1, 1)
        slot.itemlevel:SetJustifyH("LEFT")
        slot.itemlevel:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "THINOUTLINE")
    end

    slot.IsGW2Hooked = true
end

-- panels: blizzard tab -> {our frame, its panel}; a tab without its frame closes the window like an unknown one
local characterPanelOpen
local function ToggleCharacter(panels, tab, onlyShow)
    if InCombatLockdown() then
        return
    end
    -- closed with escape or the close button, the next toggle of the same tab opens it again
    if not GwCharacterWindow:IsShown() then
        characterPanelOpen = nil
    end

    local panel = panels[tab]
    if panel and _G[panel[1]] and characterPanelOpen ~= tab then
        characterPanelOpen = tab
        if not onlyShow then
            GwCharacterWindow:SetAttribute("keytoggle", true)
        end
        GwCharacterWindow:SetAttribute("windowpanelopen", panel[2])
        return
    end

    if GwCharacterWindow:IsShown() then
        GwCharacterWindow:SetAttribute("windowPanelOpen", nil)
        characterPanelOpen = nil
    end
end

function HeroPanel.HookToggleCharacter(panels)
    hooksecurefunc("ToggleCharacter", function(tab, onlyShow)
        ToggleCharacter(panels, tab, onlyShow)
    end)
end

function HeroPanel.UpdateItemLevel()
    local avgItemLevel, avgItemLevelEquipped = GW.GetAverageItemLevel()
    local r, g, b = GW.GetItemLevelColor(avgItemLevel)

    avgItemLevelEquipped = avgItemLevelEquipped and avgItemLevelEquipped or 0
    avgItemLevel = avgItemLevel and avgItemLevel or 0
    avgItemLevelEquipped = math.floor(avgItemLevelEquipped)
    avgItemLevel = math.floor(avgItemLevel)
    if avgItemLevelEquipped < avgItemLevel then
        avgItemLevelEquipped = math.floor(avgItemLevel) .. " (" .. math.floor(avgItemLevelEquipped) .. ")"
    end
    avgItemLevelEquipped = avgItemLevelEquipped == 0 and "" or avgItemLevelEquipped
    GwDressingRoom.itemLevel:SetText(avgItemLevelEquipped)
    GwDressingRoom.itemLevel:SetTextColor(r, g,b)
end

function HeroPanel.SetupSlots(dressingRoom)
    local grabDefaultSlots = HeroPanel.GrabDefaultSlot
    grabDefaultSlots(CharacterHeadSlot, {"TOPLEFT", dressingRoom.gear, "TOPLEFT", 0, 0}, dressingRoom, 50)
    grabDefaultSlots(CharacterShoulderSlot, {"TOPLEFT", CharacterHeadSlot, "BOTTOMLEFT", 0, -5}, dressingRoom, 50)
    grabDefaultSlots(CharacterChestSlot, {"TOPLEFT", CharacterShoulderSlot, "BOTTOMLEFT", 0, -5}, dressingRoom, 50)
    grabDefaultSlots(CharacterWristSlot, {"TOPLEFT", CharacterChestSlot, "BOTTOMLEFT", 0, -5}, dressingRoom, 50)
    grabDefaultSlots(CharacterHandsSlot, {"TOPLEFT", CharacterWristSlot, "BOTTOMLEFT", 0, -5}, dressingRoom, 50)
    grabDefaultSlots(CharacterWaistSlot, {"TOPLEFT", CharacterHandsSlot, "BOTTOMLEFT", 0, -5}, dressingRoom, 50)
    grabDefaultSlots(CharacterLegsSlot, {"TOPLEFT", CharacterWaistSlot, "BOTTOMLEFT", 0, -5}, dressingRoom, 50)
    grabDefaultSlots(CharacterFeetSlot, {"TOPLEFT", CharacterLegsSlot, "BOTTOMLEFT", 0, -5}, dressingRoom, 50)
    grabDefaultSlots(CharacterMainHandSlot, {"TOPLEFT", CharacterFeetSlot, "BOTTOMLEFT", 0, -20}, dressingRoom, 50)
    grabDefaultSlots(CharacterSecondaryHandSlot, {"TOPLEFT", CharacterMainHandSlot, "TOPRIGHT", 5, 0}, dressingRoom, 50)
    grabDefaultSlots(CharacterRangedSlot, {"TOPLEFT", CharacterMainHandSlot, "BOTTOMLEFT", 0, -5}, dressingRoom, 50)
    grabDefaultSlots(CharacterAmmoSlot, {"TOPLEFT", CharacterRangedSlot, "TOPRIGHT", 5, 0}, dressingRoom, 50)

    grabDefaultSlots(CharacterTabardSlot, {"TOPRIGHT", dressingRoom.stats, "BOTTOMRIGHT", -5, -20}, dressingRoom, 40)
    grabDefaultSlots(CharacterShirtSlot, {"TOPRIGHT", CharacterTabardSlot, "BOTTOMRIGHT", 0, -5}, dressingRoom, 40)
    grabDefaultSlots(CharacterTrinket0Slot, {"TOPRIGHT", CharacterTabardSlot, "TOPLEFT", -5, 0}, dressingRoom, 40)
    grabDefaultSlots(CharacterTrinket1Slot, {"TOPRIGHT", CharacterTrinket0Slot, "BOTTOMRIGHT", 0, -5}, dressingRoom, 40)
    grabDefaultSlots(CharacterFinger0Slot, {"TOPRIGHT", CharacterTrinket0Slot, "TOPLEFT", -5, 0}, dressingRoom, 40)
    grabDefaultSlots(CharacterFinger1Slot, {"TOPRIGHT", CharacterFinger0Slot, "BOTTOMRIGHT", 0, -5}, dressingRoom, 40)
    grabDefaultSlots(CharacterNeckSlot, {"TOPRIGHT", CharacterFinger0Slot, "TOPLEFT", -5, 0}, dressingRoom, 40)
    grabDefaultSlots(CharacterBackSlot, {"TOPRIGHT", CharacterNeckSlot, "BOTTOMRIGHT", 0, -5}, dressingRoom, 40)

    if UnitHasRelicSlot("player") then
        CharacterRangedSlot.icon:SetTexCoord(0.25, 0.5, 0.5, 0.625)
        CharacterAmmoSlot:Hide()
    else
        CharacterRangedSlot.icon:SetTexCoord(0, 0.25, 0.5, 0.625)
        CharacterAmmoSlot:Show()
    end
end

-- an empty slot shows its outline from the slot art; checkRelic for the clients with a relic slot
function HeroPanel.HookSlotUpdate(slotArt, checkRelic, slotUpdate)
    hooksecurefunc("PaperDollItemSlotButton_Update", function(button)
        if not button.IsGW2Hooked then return end
        local textureName = GetInventoryItemTexture("player", button:GetID())
        if not textureName then
            button.icon:SetTexture(slotArt)
            button.icon:SetTexCoord(unpack(HeroPanel.PlayerSlots[button:GetName()]))
            if checkRelic and button == CharacterRangedSlot then
                if UnitHasRelicSlot("player") then
                    CharacterRangedSlot.icon:SetTexCoord(0.25, 0.5, 0.5, 0.625)
                else
                    CharacterRangedSlot.icon:SetTexCoord(0, 0.25, 0.5, 0.625)
                end
            end
            slotUpdate(button)
        else
            button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            slotUpdate(button)
        end
    end)
end

function HeroPanel.SetupFonts(dressingRoom)
    dressingRoom.characterName:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Header)
    dressingRoom.characterData:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
    dressingRoom.itemLevel:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.BigHeader, nil, 6)
end

function HeroPanel.SetupAdvancedStatsButton(dressingRoom)
    dressingRoom.stats.advancedCharStatsFrame = CreateFrame("Frame", nil, dressingRoom.stats)
    dressingRoom.stats.advancedCharStatsFrame:SetPoint("TOPLEFT", dressingRoom.stats, "TOPLEFT", 0, -1)
    dressingRoom.stats.advancedCharStatsFrame:SetSize(180, 40)
    dressingRoom.stats.advancedCharStatsFrame:SetScript("OnMouseUp", function(self)
        GW.ShowAdvancedCharStats(self:GetParent())
    end)
    dressingRoom.stats.advancedCharStatsFrame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        GameTooltip:SetText(ADVANCED_LABEL .. " " .. STAT_CATEGORY_ATTRIBUTES, nil, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    dressingRoom.stats.advancedCharStatsFrame:SetScript("OnLeave", GameTooltip_Hide)
    if GW.settings.windows.character.advancedStats then
        GW.ShowAdvancedCharStats(dressingRoom.stats, true)
    end
end

-- the pet entry only for hunters, warlocks and death knights, usable while a pet is out
function HeroPanel.SetupPetMenuDriver(heroPanelMenu)
    heroPanelMenu.petMenu:SetAttribute("_onstate-petstate", [=[
        local f = self:GetFrameRef("GwCharacterWindow")
        local myClassId = f:GetAttribute("myClassId")
        if myClassId == 3 or myClassId == 6 or myClassId == 9 then
            self:Show()
        else
            self:Hide()
        end
        if newstate == "nopet" then
            self:Disable()
            self:GetFrameRef("GwCharacterWindow"):SetAttribute("HasPetUI", false)
        elseif newstate == "hasPet" then
            self:Enable()
            self:GetFrameRef("GwCharacterWindow"):SetAttribute("HasPetUI", true)
        end
    ]=])
    RegisterAttributeDriver(heroPanelMenu.petMenu, "state-petstate", "[@pet,noexists] nopet; [@pet,help] hasPet; [@pet,harm] nopet")
end

-- blizzard's character frame stays hidden, Outfitter may open it once
local hideCharframe = true
function HeroPanel.KeepCharacterFrameHidden()
    CharacterFrame:SetScript("OnShow", function()
        if hideCharframe then
            if InCombatLockdown() then
                CharacterFrame:Hide()
                GW.CombatQueue:Queue("HideCharacterFrame", CharacterFrame.Show, {CharacterFrame})
            else
                HideUIPanel(CharacterFrame)
            end
        end
        hideCharframe = true
    end)
end

function HeroPanel.AddAddonButtons(heroPanelMenu)
    heroPanelMenu.Outfitter = GW.AddAddonMenuButtonToHeroPanelMenu({
        name = "Outfitter",
        setting = GW.settings.windows.character.enabled,
        showFunction = function() hideCharframe = false Outfitter:OpenUI() end,
        hideOurFrame = true,
    })

    heroPanelMenu["GearQuipper-TBC"] = GW.AddAddonMenuButtonToHeroPanelMenu({
        name = "GearQuipper-TBC",
        setting = GW.settings.windows.character.enabled,
        showFunction = function() gearquipper:ToggleUI() end,
        hideOurFrame = false,
        onCreated = function(createdButton)
            createdButton:SetText("GearQuipper")
            GqUiFrame:ClearAllPoints()
            GqUiFrame:SetParent(GwCharacterWindow)
            GqUiFrame:SetPoint("TOPRIGHT", GwCharacterWindow, "TOPRIGHT", 350, -12)
        end,
    })

    heroPanelMenu.Clique = GW.AddAddonMenuButtonToHeroPanelMenu({
        name = "Clique",
        setting = GW.settings.windows.spellbook.enabled,
        showFunction = function() ShowUIPanel(CliqueConfig) end,
        hideOurFrame = true,
    })

    heroPanelMenu.Pawn = GW.AddAddonMenuButtonToHeroPanelMenu({
        name = "Pawn",
        setting = GW.settings.windows.character.enabled,
        showFunction = function() if not (PawnUIFrame and PawnUIFrame:IsShown()) then PawnUIShow() end end,
        onEnter = function(self) PawnUI_InventoryPawnButton_OnEnter(self) end,
        hideOurFrame = true,
    })
end
