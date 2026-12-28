---@class GW2
local GW = select(2, ...)
local L = GW.L

-- the pet page of the hero panel; the clients differ in their stats and events only
local PetPage = {}
GW.PetPage = PetPage

local ROW_HEIGHT, TOP_OFFSET = 18, 38
local ICON_SIZE, ICON_STEP, ICON_COLUMNS = 32, 34, 5
local MAX_FOOD = 10
local FEED_PET_SPELL_ID = 6991
local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS
local GetPetHappiness = C_PetInfo.GetPetHappiness or GetPetHappiness
local GetPetLoyalty = C_PetInfo.GetPetLoyalty or GetPetLoyalty
local GetPetTrainingPoints = C_PetInfo.GetPetTrainingPoints or GetPetTrainingPoints
local GetPetFoodTypes = C_PetInfo.GetPetFoodTypes or GW.GetPetFoodTypes
local CanPetEatItem = C_PetInfo.CanPetEatItem or GW.CanPetEatItem
local HasPetSpells = C_SpellBook and C_SpellBook.HasPetSpells or HasPetSpells
local IsLowRank = C_SpellBook and C_SpellBook.IsSpellBookItemLowRank

local petStateSprite = {width = 512, height = 128, colums = 4, rows = 1}

local function stat_OnEnter(self)
    if not self.tooltip then
        if self.onEnterFunc then
            pcall(self.onEnterFunc, self)
        end
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.tooltip, 1, 1, 1, 1, true)
    if self.tooltip2 then
        GameTooltip:AddLine(self.tooltip2, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
    end
    GameTooltip:Show()
end

local function icon_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.itemID then
        GameTooltip:SetItemByID(self.itemID)
    else
        GameTooltip:SetSpellByID(self.spellID)
    end
    GameTooltip:Show()
end

local function SetBoxHeight(box, height)
    box:SetHeight(height)
    box.art:SetTexCoord(0, 184 / 256, 0, height / 512)
end

local function SkinBox(box, art)
    box.art = art
    art:ClearAllPoints()
    art:SetAllPoints()
    local background = box:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(GW.Colors.SkinColors.ListHeader:GetRGBA())
end

local function CreateBox(dressingRoom, title, width, textOffset)
    local box = CreateFrame("Frame", nil, dressingRoom)
    box:SetWidth(width)
    box:SetFrameLevel(dressingRoom.model:GetFrameLevel() + 2)
    local art = box:CreateTexture(nil, "ARTWORK")
    art:SetTexture("Interface/AddOns/GW2_UI/textures/character/statsbg.png")
    SkinBox(box, art)

    box.header = box:CreateFontString(nil, "OVERLAY")
    box.header:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Normal)
    box.header:SetPoint("LEFT", box, "TOPLEFT", 8, -18)
    box.header:SetText(title)

    box.text = box:CreateFontString(nil, "OVERLAY")
    box.text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    box.text:SetJustifyH("LEFT")
    box.text:SetWidth(width - textOffset - 8)
    box.text:SetPoint("TOPLEFT", textOffset, -TOP_OFFSET)
    box.icons = {}
    SetBoxHeight(box, TOP_OFFSET)
    return box
end

local function CreateHexagonMask(button, texture)
    local mask = button:CreateMaskTexture()
    mask:SetTexture("Interface/AddOns/GW2_UI/textures/talents/passive_border.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(texture)
    return mask
end

local function GetBoxIcon(box, index, texture, template, isPassive)
    local button = box.icons[index]
    if not button then
        button = CreateFrame("Button", nil, box, template)
        button:SetSize(ICON_SIZE, ICON_SIZE)
        button.border = button:CreateTexture(nil, "BORDER")
        button.border:SetAllPoints()
        button.border:SetColorTexture(GW.Colors.SkinColors.IconBorder:GetRGB())
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        button.borderMask = CreateHexagonMask(button, button.border)
        button.iconMask = CreateHexagonMask(button, button.icon)
        button:SetScript("OnEnter", icon_OnEnter)
        button:SetScript("OnLeave", GameTooltip_Hide)
        box.icons[index] = button
    end
    -- a protected button can not be anchored to the text
    local row = math.floor((index - 1) / ICON_COLUMNS)
    button:SetPoint("TOPLEFT", 8 + (index - 1) % ICON_COLUMNS * ICON_STEP, -TOP_OFFSET - box.text:GetStringHeight() - 8 - row * ICON_STEP)
    -- whole pixels, so the border has the same width on every side
    PixelUtil.SetPoint(button.icon, "TOPLEFT", button, "TOPLEFT", 1, -1, 1, 1)
    PixelUtil.SetPoint(button.icon, "BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1, 1, 1)
    button.icon:SetTexture(texture)
    local setMask = isPassive and "AddMaskTexture" or "RemoveMaskTexture"
    button.border[setMask](button.border, button.borderMask)
    button.icon[setMask](button.icon, button.iconMask)
    GW.SetSpellHover(button, isPassive)
    button:Show()
    return button
end

local function FinishBox(box, numIcons)
    for i = numIcons + 1, #box.icons do
        box.icons[i]:Hide()
    end
    SetBoxHeight(box, TOP_OFFSET + box.text:GetStringHeight() + math.ceil(numIcons / ICON_COLUMNS) * ICON_STEP + 14)
end

local function UpdateHappiness(box)
    local happiness, damagePercentage, loyaltyRate = GetPetHappiness()
    box:SetShown(happiness ~= nil)
    if not happiness then return end

    local lines = {_G["PET_HAPPINESS" .. happiness], PET_DAMAGE_PERCENTAGE:format(damagePercentage)}
    local loyalty = GetPetLoyalty()
    if loyalty and loyalty ~= "" then
        tinsert(lines, loyalty)
    end
    if loyaltyRate and loyaltyRate ~= 0 then
        local isGaining = loyaltyRate > 0
        tinsert(lines, GW.Colors.SkinColors[isGaining and "Positive" or "Negative"]:WrapTextInColorCode(isGaining and GAINING_LOYALTY or LOSING_LOYALTY))
    end
    box.icon:SetTexCoord(GW.getSprite(petStateSprite, happiness, 1))
    box.text:SetText(table.concat(lines, "\n"))
    FinishBox(box, 0)
end

-- the best food first, a click feeds it
local function UpdateFood(box)
    if InCombatLockdown() or not box:IsShown() then return end

    local foods, known = {}, {}
    for bagID = BACKPACK_CONTAINER, LAST_BAG do
        for slotID = 1, C_Container.GetContainerNumSlots(bagID) do
            local itemID = C_Container.GetContainerItemID(bagID, slotID)
            if itemID and not known[itemID] and CanPetEatItem(itemID) then
                known[itemID] = true
                tinsert(foods, {itemID = itemID, bagID = bagID, slotID = slotID, level = select(4, C_Item.GetItemInfo(itemID)) or 0})
            end
        end
    end
    sort(foods, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.itemID < b.itemID
    end)

    local diet = GetPetFoodTypes()
    local text = PET_DIET_TEMPLATE:format(#diet > 0 and table.concat(diet, ", ") or NONE)
    box.text:SetText(#foods > 0 and text or text .. "\n" .. L["No suitable food in your bags"])

    local numFoods = math.min(#foods, MAX_FOOD)
    for i = 1, numFoods do
        local food = foods[i]
        local button = GetBoxIcon(box, i, C_Item.GetItemIconByID(food.itemID), "SecureActionButtonTemplate")
        if not button.count then
            button:RegisterForClicks("AnyUp", "AnyDown")
            button:SetAttribute("type", "spell")
            button:SetAttribute("spell", FEED_PET_SPELL_ID)
            -- above the hover, which covers everything on the button itself
            local counter = CreateFrame("Frame", nil, button)
            counter:SetAllPoints()
            button.count = counter:CreateFontString(nil, "OVERLAY")
            button.count:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "OUTLINE")
            button.count:SetPoint("BOTTOMRIGHT", -1, 1)
        end
        button.itemID = food.itemID
        button:SetAttribute("target-bag", food.bagID)
        button:SetAttribute("target-slot", food.slotID)
        button.count:SetText(C_Item.GetItemCount(food.itemID))
    end
    FinishBox(box, numFoods)
end

local function UpdateAbilities(box, isHunterPet)
    local totalPoints, spentPoints = GetPetTrainingPoints()
    local hasPoints = isHunterPet and totalPoints and totalPoints > 0
    box.text:SetText(hasPoints and TRAINING_POINTS_LABEL .. ": " .. totalPoints - spentPoints or "")

    local abilities, passives = {}, {}
    for index = 1, HasPetSpells() or 0 do
        local slotType, _, spellID, _, icon, isPassive = GW.SpellBookData.GetItem(index, true)
        if spellID and slotType ~= "FUTURESPELL" and not (IsLowRank and IsLowRank(index, Enum.SpellBookSpellBank.Pet)) then
            tinsert(isPassive and passives or abilities, {spellID = spellID, icon = icon, isPassive = isPassive})
        end
    end
    tAppendAll(abilities, passives)
    for i, ability in ipairs(abilities) do
        GetBoxIcon(box, i, ability.icon, nil, ability.isPassive).spellID = ability.spellID
    end
    FinishBox(box, #abilities)
end

function PetPage.GetStatRow(stats, index)
    stats.rows = stats.rows or {}
    local row = stats.rows[index]
    if not row then
        row = CreateFrame("Frame", nil, stats, "GwPaperDollStat")
        row:SetScript("OnEnter", stat_OnEnter)
        row:SetScript("OnLeave", GameTooltip_Hide)
        GW.StatsPicker.SetupRow(row)
        row:SetPoint("TOPLEFT", stats, "TOPLEFT", 8, -TOP_OFFSET - (index - 1) * ROW_HEIGHT)
        stats.rows[index] = row
    end
    row:Show()
    return row
end

function PetPage.FinishStats(stats, numRows)
    for i, row in ipairs(stats.rows or {}) do
        row:SetShown(i <= numRows)
        GW.StatsPicker.StripColon(row)
    end
    SetBoxHeight(stats, TOP_OFFSET + numRows * ROW_HEIGHT + 8)
end

function PetPage.Update(dressingRoom)
    if InCombatLockdown() then return end

    local _, isHunterPet = HasPetUI()
    local name, level, family = UnitName("pet"), UnitLevel("pet"), UnitCreatureFamily("pet")
    dressingRoom.model:SetUnit("pet")
    dressingRoom.characterName:SetText(name)
    dressingRoom.characterData:SetText(family and family ~= name and UNIT_TYPE_LEVEL_TEMPLATE:format(level, family) or UNIT_LEVEL_TEMPLATE:format(level))

    local expBar = dressingRoom.model.expBar
    if isHunterPet then
        local currXP, nextXP = GetPetExperience()
        expBar:SetShown(nextXP ~= nil and nextXP > 0)
        if expBar:IsShown() then
            expBar:SetMinMaxValues(0, nextXP)
            expBar:SetValue(currXP)
            expBar.value:SetText(GW.CommaValue(currXP) .. " / " .. GW.CommaValue(nextXP) .. " - " .. math.floor(currXP / nextXP * 100) .. "%")
        end
        UpdateHappiness(dressingRoom.happiness)
        dressingRoom.model:SetPosition(-2, 0, -0.5)
        dressingRoom.model:SetRotation(-0.15)
    else
        expBar:Hide()
        dressingRoom.happiness:Hide()
        dressingRoom.model:SetPortraitZoom(-0.8)
        dressingRoom.model.zoomLevel = -0.8
        dressingRoom.model:SetRotation(0.5)
    end

    -- without happiness (Mists) the food takes its place
    dressingRoom.food:SetPoint("TOPLEFT", dressingRoom.happiness, dressingRoom.happiness:IsShown() and "BOTTOMLEFT" or "TOPLEFT", 0, dressingRoom.happiness:IsShown() and -10 or 0)
    dressingRoom.food:SetShown(isHunterPet)
    UpdateFood(dressingRoom.food)
    UpdateAbilities(dressingRoom.abilities, isHunterPet)
end

function PetPage.Setup(dressingRoom)
    dressingRoom.characterName:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Header)
    dressingRoom.characterData:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)

    dressingRoom.happiness = CreateBox(dressingRoom, HAPPINESS, 210, 64)
    dressingRoom.happiness:SetPoint("TOPLEFT", 15, -80)
    dressingRoom.happiness.icon = dressingRoom.happiness:CreateTexture(nil, "OVERLAY")
    dressingRoom.happiness.icon:SetTexture("Interface/AddOns/GW2_UI/textures/character/pet-happiness.png")
    dressingRoom.happiness.icon:SetSize(56, 56)
    dressingRoom.happiness.icon:SetPoint("TOPLEFT", 4, -34)

    dressingRoom.food = CreateBox(dressingRoom, C_Spell.GetSpellName(FEED_PET_SPELL_ID), 210, 8)
    dressingRoom.food:Hide()
    dressingRoom.food:SetScript("OnShow", UpdateFood)
    dressingRoom.food:SetScript("OnEvent", UpdateFood)
    dressingRoom.food:RegisterEvent("BAG_UPDATE_DELAYED")
    dressingRoom.food:RegisterEvent("PLAYER_REGEN_ENABLED")

    SkinBox(dressingRoom.stats, (dressingRoom.stats:GetRegions()))
    dressingRoom.stats:SetPoint("TOPRIGHT", -10, -60)

    dressingRoom.abilities = CreateBox(dressingRoom, ABILITIES, 184, 8)
    dressingRoom.abilities:SetPoint("TOPRIGHT", dressingRoom.stats, "BOTTOMRIGHT", 0, -10)
end
