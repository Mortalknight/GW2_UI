---@class GW2
local GW = select(2, ...)
local L = GW.L
local UpdateMoney = GW.UpdateMoney
local EnableTooltip = GW.EnableTooltip
local inv

local GetInventorySlotInfo = C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo or GetInventorySlotInfo

-- the keyring exists on the classic flavors and on forever, the reagent bag on retail and
-- forever - forever is the one flavor that has both. The reagent bag is a real container
-- right behind the bags, the keyring has its own (negative) container id
local HAS_KEYRING = (C_ActionBar and C_ActionBar.ShouldShowKeyring and C_ActionBar.ShouldShowKeyring()) or (IsKeyRingEnabled and IsKeyRingEnabled()) or false
local HAS_REAGENT_BAG = (Constants.InventoryConstants and Constants.InventoryConstants.NumReagentBagSlots or 0) > 0
local KEYRING_CONTAINER = (Enum.BagIndex and Enum.BagIndex.Keyring) or KEYRING_CONTAINER or -2
-- quivers, ammo pouches and soul bags sit in the normal bag slots, only the flavors with ammo have them
local HAS_CLASS_BAGS = (GW.Classic or GW.TBC or GW.Wrath or GW.Forever) and (GW.myclass == "HUNTER" or GW.myclass == "WARLOCK")
local CLASS_BAG_FAMILIES = 7 -- quiver 1, ammo pouch 2, soul bag 4
local REAGENT_CONTAINER = (Enum.BagIndex and Enum.BagIndex.ReagentBag) or (NUM_BAG_SLOTS + 1)
-- the last container id of the contiguous held bag range (backpack, bags, reagent bag)
local LAST_HELD_BAG = HAS_REAGENT_BAG and REAGENT_CONTAINER or NUM_BAG_SLOTS
-- the section headers of the separate view: the held bags use their container id as
-- header index, the extras follow behind them
local REAGENT_HEADER = NUM_BAG_SLOTS + 1
local KEYRING_HEADER = HAS_REAGENT_BAG and (NUM_BAG_SLOTS + 2) or (NUM_BAG_SLOTS + 1)

-- the sections of the bag frame in display order, one per container
local BAG_SECTIONS = {}
for bag_id = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
    BAG_SECTIONS[#BAG_SECTIONS + 1] = {id = bag_id, header = bag_id}
end
if HAS_REAGENT_BAG then
    BAG_SECTIONS[#BAG_SECTIONS + 1] = {id = REAGENT_CONTAINER, header = REAGENT_HEADER, isReagentBag = true}
end
if HAS_KEYRING then
    BAG_SECTIONS[#BAG_SECTIONS + 1] = {id = KEYRING_CONTAINER, header = KEYRING_HEADER, isKeyring = true}
end

-- the grouped view: fixed groups in display order, the free slots are the last one
local GROUP = {SETS = 1, GEAR = 2, UNBOUND = 3, AMMO = 4, SOUL_SHARDS = 5, CONSUMABLES = 6, MATERIALS = 7, RECIPES = 8, QUEST = 9, DECOR = 10, OTHER = 11, JUNK = 12, FREE = 13}
local GROUP_NAMES = {
    [GROUP.SETS] = L["Equipment Sets"],
    [GROUP.GEAR] = BAG_FILTER_EQUIPMENT,
    [GROUP.UNBOUND] = L["Not Bound"],
    [GROUP.AMMO] = AMMOSLOT,
    [GROUP.SOUL_SHARDS] = SOUL_SHARDS_POWER,
    [GROUP.CONSUMABLES] = BAG_FILTER_CONSUMABLES,
    [GROUP.MATERIALS] = BAG_FILTER_PROFESSION_GOODS or _G.BAG_FILTER_TRADE_GOODS,
    [GROUP.RECIPES] = TRADESKILL_SERVICE_LEARN,
    [GROUP.QUEST] = QUESTS_LABEL,
    [GROUP.DECOR] = CATALOG_SHOP_TYPE_DECOR,
    [GROUP.OTHER] = OTHER,
    [GROUP.JUNK] = BAG_FILTER_JUNK,
    [GROUP.FREE] = L["Free Slots"],
}
local CLASS_GROUPS = {
    [Enum.ItemClass.Weapon] = GROUP.GEAR,
    [Enum.ItemClass.Armor] = GROUP.GEAR,
    [Enum.ItemClass.Quiver] = GROUP.GEAR,
    [Enum.ItemClass.Profession] = GROUP.GEAR,
    [Enum.ItemClass.Projectile] = GROUP.AMMO,
    [Enum.ItemClass.Consumable] = GROUP.CONSUMABLES,
    [Enum.ItemClass.ItemEnhancement] = GROUP.CONSUMABLES,
    [Enum.ItemClass.Glyph] = GROUP.CONSUMABLES,
    [Enum.ItemClass.Tradegoods] = GROUP.MATERIALS,
    [Enum.ItemClass.Reagent] = GROUP.MATERIALS,
    [Enum.ItemClass.Gem] = GROUP.MATERIALS,
    [Enum.ItemClass.Recipe] = GROUP.RECIPES,
    [Enum.ItemClass.Questitem] = GROUP.QUEST,
    [Enum.ItemClass.Housing] = GROUP.DECOR,
}
local SOUL_SHARD_ID = 6265
local collapsedGroups = {}

-- whether a container id belongs to this bag frame
local function isOwnBagID(id)
    return (id >= BACKPACK_CONTAINER and id <= LAST_HELD_BAG) or (HAS_KEYRING and id == KEYRING_CONTAINER)
end

-- the keyring container knows whether it is open, blizzards keyring frame is never opened
local function isKeyringOpen()
    local cf = GwBagFrame and GwBagFrame.ItemFrame.Containers[KEYRING_CONTAINER]
    return cf and cf.shouldShow or false
end

local function isClassBag(section, cf)
    return section.id > BACKPACK_CONTAINER and section.id <= NUM_BAG_SLOTS
        and bit.band(cf.gw_bag_family or 0, CLASS_BAG_FAMILIES) > 0
end

-- the class bags move behind the other bags, ahead of the reagent bag and the keyring
local orderedSections = {}
local function sectionsWithClassBagsBehind(f)
    wipe(orderedSections)
    for group = 1, 3 do
        for _, section in ipairs(BAG_SECTIONS) do
            local sectionGroup = (section.isReagentBag or section.isKeyring) and 3
                or isClassBag(section, f.Containers[section.id]) and 2 or 1
            if sectionGroup == group then
                orderedSections[#orderedSections + 1] = section
            end
        end
    end
    return orderedSections
end

--[[
    Flavor modules.

    The shared bag core drives the bag bar, layout, events, settings and the frame itself.
    Flavor extras (e.g. the currency display on mists) plug in as modules, registered at
    file scope from the flavors inventory folder (the shared code loads before the flavor
    folders):

        GW.RegisterBagModule({
            onLoadBag = function(f) end,                             -- extras once the bag frame exists
            onMenu    = function(f, rootDescription, addCheck) end,  -- extra settings menu entries
        })
]]
local bagModules = {}
local function RegisterBagModule(module)
    bagModules[#bagModules + 1] = module
end
GW.RegisterBagModule = RegisterBagModule

local function callBagModules(hook, ...)
    for i = 1, #bagModules do
        local fn = bagModules[i][hook]
        if fn then
            fn(...)
        end
    end
end

-- the equipped bag behind a header index: the bag slots for the bags, the reagent bag
-- slot for the reagent bag, nothing for the backpack and the keyring
local function getHeaderBagItemID(headerIndex)
    if headerIndex >= 1 and headerIndex <= NUM_BAG_SLOTS then
        return GetInventoryItemID("player", (GetInventorySlotInfo("Bag" .. headerIndex - 1 .. "Slot")))
    elseif HAS_REAGENT_BAG and headerIndex == REAGENT_HEADER then
        return GetInventoryItemID("player", (GetInventorySlotInfo("ReagentBag0Slot")))
    end
end

-- whether a section has anything to show a header for: the backpack and the keyring
-- always, the bags only while one is equipped in their slot
local function isSectionPresent(section)
    if section.id == BACKPACK_CONTAINER or section.isKeyring then
        return true
    end
    return getHeaderBagItemID(section.header) ~= nil
end

-- sets a headers text: the custom name if one is set, else the bag name in its quality color
local function setHeaderName(header, headerIndex)
    local customName = GW.settings.bags.bag.headerNames[headerIndex]
    if customName and strlen(customName) > 0 then
        header.nameString:SetText(customName)
        header.nameString:SetTextColor(1, 1, 1, 1)
    elseif headerIndex == BACKPACK_CONTAINER then
        header.nameString:SetText(BACKPACK_TOOLTIP)
        header.nameString:SetTextColor(1, 1, 1, 1)
    elseif HAS_KEYRING and headerIndex == KEYRING_HEADER then
        header.nameString:SetText(KEYRING)
        header.nameString:SetTextColor(1, 1, 1, 1)
    else
        local itemID = getHeaderBagItemID(headerIndex)
        local itemName, _, itemRarity
        if itemID then
            itemName, _, itemRarity = C_Item.GetItemInfo(itemID)
        end
        local r, g, b = 1, 1, 1
        if itemRarity then r, g, b = C_Item.GetItemQualityColor(itemRarity) end
        header.nameString:SetText(itemName or UNKNOWN)
        header.nameString:SetTextColor(r, g, b, 1)
    end
end

local function setBagHeaders(frame)
    for _, section in ipairs(BAG_SECTIONS) do
        setHeaderName(frame["bagHeader" .. section.header], section.header)
    end
end

-- the placeholders are always given an explicit bag range: the keyring is not a bag and
-- must never be a drop target, and bag index 5 would be a bank bag on the classic flavors
-- a free slot that actually accepts what is on the cursor: profession bags and the
-- reagent bag only take their own item family, family 0 means a plain bag
local function findFreeSlotForCursor(fromBag, toBag, skipClassBags)
    local cursorType, cursorItemID = GetCursorInfo()
    local itemFamily = (cursorType == "item" and cursorItemID) and C_Item.GetItemFamily(cursorItemID) or 0

    for bag = fromBag, toBag do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        local skip = skipClassBags and bit.band(family or 0, CLASS_BAG_FAMILIES) > 0
        if not skip and free and free > 0 and (not family or family == 0 or (itemFamily and itemFamily > 0 and bit.band(itemFamily, family) > 0)) then
            local slots = C_Container.GetContainerFreeSlots(bag)
            if slots and slots[1] then
                return bag, slots[1]
            end
        end
    end
end

-- with the class bags set apart they have their own placeholders, the bag one leaves them out
local function countFreeSlots(fromBag, toBag, skipClassBags)
    local free = 0
    for bag = fromBag, toBag do
        local bagFree, family = C_Container.GetContainerNumFreeSlots(bag)
        if not (skipClassBags and bit.band(family or 0, CLASS_BAG_FAMILIES) > 0) then
            free = free + (bagFree or 0)
        end
    end
    return free
end

-- each placeholder only serves its own section, so a drop lands where it belongs
local function emptySlot_OnClick(self)
    if not GetCursorInfo() then
        return
    end
    local bag, slot = findFreeSlotForCursor(self.gwFromBag, self.gwToBag, self.gwSkipClassBags)
    if bag then
        C_Container.PickupContainerItem(bag, slot)
    end
end

local function emptySlot_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip_SetTitle(GameTooltip, L["Free Slots"])
    if self.gwFromBag == self.gwToBag then
        GameTooltip:AddLine(C_Container.GetBagName(self.gwFromBag))
    end
    GameTooltip:AddLine(tostring(countFreeSlots(self.gwFromBag, self.gwToBag, self.gwSkipClassBags)), 1, 1, 1)
    GameTooltip:Show()
end

-- one placeholder per section, created on first use: the bags get theirs at the end of
-- the bag rows, the reagent bag its own one behind its own rows
local function getEmptySlot(f, key)
    local slot = f[key]
    if slot then
        return slot
    end

    slot = CreateFrame("Button", nil, f)
    slot:RegisterForClicks("LeftButtonUp")
    slot.backdrop = slot:CreateTexture(nil, "BACKGROUND")
    slot.backdrop:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitembackdrop.png")
    slot.backdrop:SetAllPoints(slot)
    slot.icon = slot:CreateTexture(nil, "BORDER")
    slot.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    slot.icon:SetAlpha(0.4)
    slot.icon:SetAllPoints(slot)
    slot.border = slot:CreateTexture(nil, "ARTWORK")
    slot.border:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png")
    slot.border:SetAllPoints(slot)
    slot.count = slot:CreateFontString(nil, "OVERLAY")
    slot.count:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "THINOUTLINE")
    slot.count:SetPoint("CENTER", slot, "CENTER", 0, 0)
    slot:SetScript("OnClick", emptySlot_OnClick)
    slot:SetScript("OnReceiveDrag", emptySlot_OnClick)
    slot:SetScript("OnEnter", emptySlot_OnEnter)
    slot:SetScript("OnLeave", GameTooltip_Hide)

    f[key] = slot
    return slot
end

local function setupEmptySlot(f, key, fromBag, toBag, skipClassBags)
    local slot = getEmptySlot(f, key)
    slot.gwFromBag, slot.gwToBag, slot.gwSkipClassBags = fromBag, toBag, skipClassBags
    slot:SetSize(GW.settings.bags.bag.itemSize, GW.settings.bags.bag.itemSize)
    slot.count:SetText(countFreeSlots(fromBag, toBag, skipClassBags))
    slot.icon:SetTexture(fromBag == toBag and GetInventoryItemTexture("player", C_Container.ContainerIDToInventoryID(fromBag)) or nil)
    slot:Show()
    return slot
end

-- closes a section with half a slot of air as separation, returns the new flow position
local function placeEmptySlot(f, key, fromBag, toBag, col, row, max_col, item_off_x, item_off_y, skipClassBags)
    local slot = setupEmptySlot(f, key, fromBag, toBag, skipClassBags)
    local gapX = item_off_x * 0.5
    if col >= max_col then
        col = 0
        row = row + 1
        gapX = 0
    end

    slot:ClearAllPoints()
    slot:SetPoint("TOPLEFT", f, "TOPLEFT", col * item_off_x + gapX, -row * item_off_y)

    col = col + 1
    if col >= max_col then
        col = 0
        row = row + 1
    end
    return col, row
end

-- finishes a started row and adds `gap` rows of air, returns the new flow position
local function closeRow(col, row, gap)
    if col > 0 then
        col = 0
        row = row + 1
    end
    return col, row + (gap or 0)
end

local function getItemGroup(bagID, button)
    if button.gw_slotQuality == Enum.ItemQuality.Poor and not button.gw_slotNoValue then
        return GROUP.JUNK
    end
    local slotID = button:GetID()
    if GW.GetEquipmentSetIcon(bagID, slotID) then
        return GROUP.SETS
    end
    local questInfo = C_Container.GetContainerItemQuestInfo(bagID, slotID)
    if questInfo and (questInfo.questID or questInfo.isQuestItem) then
        return GROUP.QUEST
    end
    if button.gw_slotItemID == SOUL_SHARD_ID then
        return GROUP.SOUL_SHARDS
    end
    local group = CLASS_GROUPS[select(6, C_Item.GetItemInfoInstant(button.gw_slotItemID))] or GROUP.OTHER
    local info = group == GROUP.GEAR and C_Container.GetContainerItemInfo(bagID, slotID)
    return info and not info.isBound and GROUP.UNBOUND or group
end

-- puts up to three groups side by side, always as many as need the least height per group
local function planGroups(groups, max_col, headerRows)
    local plan = {cols = max_col, planned = {}}
    local shown = {}
    for id = 1, GROUP.FREE do
        if #groups[id] > 0 then
            shown[#shown + 1] = id
            plan.planned[id] = true
        end
    end

    local first = 1
    while first <= #shown do
        local best
        for num = 1, math.min(3, #shown - first + 1) do
            local cols = math.floor(max_col - (num - 1) * 0.5)
            for rows = 1, num > 1 and 4 or math.huge do
                local line = {spare = cols, height = (rows + headerRows) / num}
                for i = 1, num do
                    local id = shown[first + i - 1]
                    local count = #groups[id]
                    local width = math.min(max_col, math.max(3, math.ceil(count / rows)))
                    line[i] = {id = id, count = count, width = width}
                    line.spare = line.spare - width
                end
                if line.spare >= 0 then
                    if not best or line.height <= best.height then
                        best = line
                    end
                    break
                end
            end
        end

        for _ = 1, best.spare do
            local fullest = best[1]
            for _, group in ipairs(best) do
                if group.count / group.width > fullest.count / fullest.width then
                    fullest = group
                end
            end
            fullest.width = fullest.width + 1
        end
        plan[#plan + 1] = best
        first = first + #best
    end
    return plan
end

local function layoutGroupedItems(f, max_col, item_off_x, item_off_y)
    local parent = f:GetParent()
    local settings = GW.settings.bags.bag
    local groups = {}
    for id = 1, GROUP.FREE do
        groups[id] = {}
    end

    local numSections = #BAG_SECTIONS
    for n = 1, numSections do
        local section = BAG_SECTIONS[settings.reverseSort and (numSections - n + 1) or n]
        local cf = f.Containers[section.id]
        parent["bagHeader" .. section.header]:Hide()
        cf:Show()
        for i = cf.gw_num_slots, 1, -1 do
            local button = cf.gw_items[i]
            if button.gw_slotItemID then
                tinsert(groups[getItemGroup(section.id, button)], button)
            else
                button:Hide()
            end
        end
    end
    if f.gwEmptyReagentSlot then
        f.gwEmptyReagentSlot:Hide()
    end
    groups[GROUP.FREE][1] = setupEmptySlot(f, "gwEmptySlot", BACKPACK_CONTAINER, NUM_BAG_SLOTS, HAS_CLASS_BAGS)
    for _, section in ipairs(BAG_SECTIONS) do
        local cf = f.Containers[section.id]
        if cf.gw_num_slots > 0 and (section.isReagentBag or HAS_CLASS_BAGS and isClassBag(section, cf)) then
            local key = section.isReagentBag and "gwEmptyReagentSlot" or "gwEmptyClassSlot" .. section.id
            tinsert(groups[GROUP.FREE], setupEmptySlot(f, key, section.id, section.id))
        end
    end

    local headerRows = inv.headerRows(settings.itemSize, settings.itemSpacingY)
    -- while the bag is open the groups keep their place, only a new group or width plans again
    local plan = f.gw_groupPlan
    local isValid = plan and plan.cols == max_col
    for id = 1, GROUP.FREE do
        isValid = isValid and (#groups[id] == 0 or plan.planned[id])
    end
    if not isValid then
        plan = planGroups(groups, max_col, headerRows)
        f.gw_groupPlan = plan
    end

    f.gw_firstItem = nil
    local row = 0
    for _, line in ipairs(plan) do
        local col, rows = 0, 0
        for _, group in ipairs(line) do
            local buttons, width, collapsed = groups[group.id], group.width, collapsedGroups[group.id]
            local header = parent.groupHeaders[group.id]
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", f, "TOPLEFT", col * item_off_x, -row * item_off_y)
            header:SetWidth(width * item_off_x - settings.itemSpacingX)
            header.count:SetText(group.id ~= GROUP.FREE and #buttons or "")
            header.icon:SetShown(not collapsed)
            header.icon2:SetShown(collapsed)
            header:Show()

            for i, button in ipairs(buttons) do
                button:SetShown(not collapsed)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", f, "TOPLEFT", (col + (i - 1) % width) * item_off_x, -(row + headerRows + math.floor((i - 1) / width)) * item_off_y)
            end
            if not collapsed then
                rows = math.max(rows, math.ceil(#buttons / width))
                f.gw_firstItem = f.gw_firstItem or buttons[1]
            end
            col = col + width + 0.5
        end
        row = row + headerRows + rows
    end
    parent.gw_layout_rows = row
end

-- adjusts the ItemButton layout flow when the bag window size changes (or on open)
local function layoutBagItems(f)
    local parent = f:GetParent()
    local settings = GW.settings.bags.bag
    local max_col = parent.gw_bag_cols
    if not max_col or not settings.itemSize or not settings.itemSpacingX or not settings.itemSpacingY then
        -- acedb can have the profile defaults detached (logout, profile operations)
        return
    end
    local rev = settings.reverseSort
    local sep = settings.separateBags
    -- an empty bag would collapse to nothing in the separate view and leave a header
    -- with no slots under it, so the compact flow only applies to the combined one
    local compact = settings.compactEmptySlots == true and not sep
    local item_off_x = settings.itemSize + settings.itemSpacingX
    local item_off_y = settings.itemSize + settings.itemSpacingY
    local lcf = inv.layoutContainerFrame

    local col, row = 0, 0
    local bagSlotPlaced = false
    local reagentSlotPlaced = false
    local classBagsApart = HAS_CLASS_BAGS and settings.separateClassBags and not sep
    local prevClassBag = false

    local sections = classBagsApart and sectionsWithClassBagsBehind(f) or BAG_SECTIONS
    for id = 1, NUM_BAG_SLOTS do
        if f["gwEmptyClassSlot" .. id] then
            f["gwEmptyClassSlot" .. id]:Hide()
        end
    end
    for _, header in ipairs(parent.groupHeaders) do
        header:Hide()
    end
    if settings.groupItems then
        layoutGroupedItems(f, max_col, item_off_x, item_off_y)
        return
    end
    local numSections = #sections
    for n = 1, numSections do
        local section = sections[rev and (numSections - n + 1) or n]
        local cf = f.Containers[section.id]
        local header = parent["bagHeader" .. section.header]
        local hasSlots = cf.gw_num_slots > 0
        cf.gw_compact = compact

        if sep then
            -- one header row per present section, its items below while it is expanded
            local present = isSectionPresent(section)
            header:SetShown(present)
            if present then
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -row * item_off_y)
                header:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -row * item_off_y)
                row = row + inv.headerRows(settings.itemSize, settings.itemSpacingY)
                if cf.shouldShow and hasSlots then
                    col, row = lcf(cf, max_col, row, 0, false, item_off_x, item_off_y)
                    col, row = closeRow(col, row)
                    cf:Show()
                else
                    cf:Hide()
                end
            else
                cf:Hide()
            end
        else
            header:Hide()
            -- combined flow; the extra sections (reagent bag, keyring) can be set off from
            -- the bags with half a row of air: above them in normal order, below reversed
            local setOff = hasSlots and (
                (section.isReagentBag and settings.separateReagentBag)
                or (section.isKeyring and settings.separateKeyring)
            )
            -- the class bags are one block, the gap goes on the side facing the other bags
            local isClass = classBagsApart and isClassBag(section, cf)
            local classGap = hasSlots and classBagsApart and (rev and prevClassBag and not isClass or not rev and isClass and not prevClassBag)
            if hasSlots then
                prevClassBag = isClass
            end
            if (setOff and not rev) or classGap then
                -- close the bag rows with their own placeholder before the gap
                if compact and not rev and not bagSlotPlaced then
                    col, row = placeEmptySlot(f, "gwEmptySlot", BACKPACK_CONTAINER, NUM_BAG_SLOTS, col, row, max_col, item_off_x, item_off_y, classBagsApart)
                    bagSlotPlaced = true
                end
                col, row = closeRow(col, row, 0.5)
            end
            col, row = lcf(cf, max_col, row, col, false, item_off_x, item_off_y)
            cf:Show()
            if compact and isClass then
                col, row = placeEmptySlot(f, "gwEmptyClassSlot" .. section.id, section.id, section.id, col, row, max_col, item_off_x, item_off_y)
            end
            if compact and section.isReagentBag and hasSlots then
                col, row = placeEmptySlot(f, "gwEmptyReagentSlot", REAGENT_CONTAINER, REAGENT_CONTAINER, col, row, max_col, item_off_x, item_off_y)
                reagentSlotPlaced = true
            end
            if setOff and rev then
                col, row = closeRow(col, row, 0.5)
            end
        end
    end

    if compact and not bagSlotPlaced then
        col, row = placeEmptySlot(f, "gwEmptySlot", BACKPACK_CONTAINER, NUM_BAG_SLOTS, col, row, max_col, item_off_x, item_off_y, classBagsApart)
    end
    if f.gwEmptySlot and not compact then
        f.gwEmptySlot:Hide()
    end
    if f.gwEmptyReagentSlot and not reagentSlotPlaced then
        f.gwEmptyReagentSlot:Hide()
    end

    -- the rows the layout actually used (headers, gaps and placeholders included),
    -- snapFrameSize sizes the frame by them
    parent.gw_layout_rows = row + (col > 0 and 1 or 0)

    if sep then
        setBagHeaders(parent)
    end
end


-- adjusts the ItemButton layout flow when the bag window size changes (or on open)
local function layoutItems(f)
    if f.ItemFrame:IsShown() then
        layoutBagItems(f.ItemFrame)
    end
    -- shown or hidden sections change the buttons
    GW.Gamepad.RefreshWindow(f)
end


-- adjusts the bag frame size to snap to the exact row/col sizing of contents
local function snapFrameSize(f)
    local cfs
    if f.ItemFrame:IsShown() then
        cfs = f.ItemFrame.Containers
    end
    inv.snapFrameSize(f, cfs, GW.settings.bags.bag.itemSize, GW.settings.bags.bag.itemSpacingX, GW.settings.bags.bag.itemSpacingY, 350)
end


local function updateMoney(self)
    if not self then
        return
    end
    local money = GetMoney()

    local gold = math.floor(money / (COPPER_PER_SILVER * SILVER_PER_GOLD))
    local silver = math.floor((money - (gold * COPPER_PER_SILVER * SILVER_PER_GOLD)) / COPPER_PER_SILVER)
    local copper = mod(money, COPPER_PER_SILVER)

    self.bronze:SetText(copper)
    self.silver:SetText(silver)
    self.gold:SetText(GW.GetLocalizedNumber(gold))

    UpdateMoney()
end

-- update the number of free bag slots available and set the display for it
local function updateFreeBagSlots()
    inv.updateFreeSlots(GwBagFrame.spaceString, 1, LAST_HELD_BAG, BACKPACK_CONTAINER)
end


-- A pure content change moves no button: the flow only depends on the slot counts, the layout
-- settings, the keyring state and - in compact mode, where empty slots drop out of the flow
-- (layoutContainerFrame) - on which slots are filled. This tracks that fingerprint so an item
-- update does not drag a full relayout of every button behind it. The bag frame is a singleton,
-- so one module wide state array is enough.
local lastLayoutState = {}
local function layoutStateChanged(f)
    local sep = GW.settings.bags.bag.separateBags
    local compact = GW.settings.bags.bag.compactEmptySlots == true and not sep
    local changed = false
    local idx = 1

    local flags = (sep and 1 or 0) + (compact and 2 or 0)
        + ((HAS_KEYRING and isKeyringOpen()) and 4 or 0)
    if lastLayoutState[idx] ~= flags then
        changed, lastLayoutState[idx] = true, flags
    end

    idx = idx + 1
    if lastLayoutState[idx] ~= f.gw_bag_cols then
        changed, lastLayoutState[idx] = true, f.gw_bag_cols
    end

    for _, section in ipairs(BAG_SECTIONS) do
        local cf = f.ItemFrame.Containers[section.id]
        local numSlots = cf and cf.gw_num_slots or 0

        idx = idx + 1
        if lastLayoutState[idx] ~= numSlots then
            changed, lastLayoutState[idx] = true, numSlots
        end

        -- outside of compact mode the empty slots stay in the flow, so which ones hold an
        -- item makes no difference for the layout and does not need to be tracked
        local filled = -1
        if compact and cf and cf.gw_items then
            filled = 0
            for slot = 1, numSlots do
                local button = cf.gw_items[slot]
                if button and button.hasItem then
                    filled = filled + 1
                end
            end
        end

        idx = idx + 1
        if lastLayoutState[idx] ~= filled then
            changed, lastLayoutState[idx] = true, filled
        end
    end

    return changed
end

local function invalidateLayoutState()
    wipe(lastLayoutState)
end


-- update all backpack bag items
local function updateBagContainers(f)
    if f.ItemFrame:IsShown() then
        updateFreeBagSlots()
        if layoutStateChanged(f) or GW.settings.bags.bag.groupItems then
            layoutItems(f)
            snapFrameSize(f)
        end
    end
end


-- rescan bag ItemButtons; without dirtyBags every container is rescanned, with it only the
-- ones a BAG_UPDATE named - a looted or used item touches one bag, not all of them
local function rescanBagContainers(f, dirtyBags)
    if not dirtyBags then
        -- the callers of the full rescan are the structural ones (open, bag un/equipped,
        -- keyring toggled): those also change things the layout fingerprint cannot see, like
        -- the header name of a swapped bag, so they always lay out
        invalidateLayoutState()
    end
    for _, section in ipairs(BAG_SECTIONS) do
        if not dirtyBags or dirtyBags[section.id] then
            GW.SetupOwnContainerItemButtons(f.ItemFrame.Containers[section.id], section.id)
        end
    end
    updateBagContainers(f)
end


-- opens or closes a section of the separate view, used by its header and its bag slot
local function setSectionOpen(f, headerIndex, open)
    local header = f["bagHeader" .. headerIndex]
    f.ItemFrame.Containers[headerIndex].shouldShow = open
    header.icon:SetShown(open)
    header.icon2:SetShown(not open)
    PlaySound(open and SOUNDKIT.IG_BACKPACK_OPEN or SOUNDKIT.IG_BACKPACK_CLOSE)
    layoutItems(f)
    snapFrameSize(f)
end

-- a held item goes into the clicked bag, else the separate view opens or closes its section
local function bag_OnClick(self, button)
    if button ~= "LeftButton" then
        return
    end
    if CursorHasItem() then
        if self.gwSection == BACKPACK_CONTAINER then
            PutItemInBackpack()
        else
            PutItemInBag(self:GetID())
        end
    elseif GW.settings.bags.bag.separateBags and not GW.settings.bags.bag.groupItems then
        setSectionOpen(GwBagFrame, self.gwSection, not GwBagFrame.ItemFrame.Containers[self.gwSection].shouldShow)
    end
end


-- syncs the keyring buttons pressed state with the keyrings open state
local function updateKeyringButtonState()
    if not HAS_KEYRING or not GWkeyringbutton then
        return
    end
    local open = isKeyringOpen()
    GWkeyringbutton.border:SetShown(open)
    GWkeyringbutton.IconBorder:SetShown(not open)

    local header = GwBagFrame and GwBagFrame["bagHeader" .. KEYRING_HEADER]
    if header then
        header.icon:SetShown(open)
        header.icon2:SetShown(not open)
    end
end

-- toggles the keyring and brings its button and header in line, used by the keyring button and its header
local function setKeyringOpen(f, open)
    f.ItemFrame.Containers[KEYRING_CONTAINER].shouldShow = open
    rescanBagContainers(f)
    PlaySound(open and SOUNDKIT.KEY_RING_OPEN or SOUNDKIT.KEY_RING_CLOSE)
    updateKeyringButtonState()
    if open and GWkeyringbutton and GWkeyringbutton:IsMouseOver() then
        ExecuteFrameScript(GWkeyringbutton, "OnEnter")
    end
end


-- creates the keyring toggle button for a flavors bag bar, positioning is up to the caller
local function createKeyringButton(f)
    local parent = f:GetParent()
    local b = CreateFrame("Button", "GWkeyringbutton", f, "GwKeyRingButtonTemp")
    b:SetHighlightTexture('Interface/AddOns/GW2_UI/textures/uistuff/ui-quickslot-depress.png')
    GW.SetItemButtonQualityForBags(b, 1)
    b:SetScript("OnClick",
        function()
            setKeyringOpen(parent, not isKeyringOpen())
        end
    )
    return b
end


-- draws the backpack bag slots in the correct order
local function setBagBarOrder(f)
    local x = -40
    local bag_size = 28
    local bag_padding = 4
    local rev = GW.settings.bags.bag.reverseSort
    -- f.bags runs from the backpack at 0 through the bag slots to the extras, # gives the last
    local last = #f.bags
    local y = rev and (5 - ((bag_size + bag_padding) * last)) or 5

    for bag_idx = BACKPACK_CONTAINER, last do
        local b = f.bags[bag_idx]
        b.ClearAllPoints = nil
        b.SetPoint = nil
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        if rev then
            y = y + bag_size + bag_padding
        else
            y = y - bag_size - bag_padding
        end
        -- blizzards bags bar relayouts its bag slot buttons on login and edit mode
        -- updates, lock the stolen buttons in place
        b.ClearAllPoints = GW.NoOp
        b.SetPoint = GW.NoOp
        b:Show()
    end
end


-- creates the bag slot icons for the ItemFrame by stealing blizzards real bag
-- slot buttons, like on retail
local function createBagBar(f)
    f.bags = {}

    -- steal the existing main backpack button
    local bp = MainMenuBarBackpackButton
    bp:SetParent(f)
    inv.reskinBagBar(bp)
    if bp.FreeSlots then
        bp.FreeSlots:SetAlpha(0)
    end
    bp:RegisterForClicks("LeftButtonUp")
    if bp.SetChecked then
        bp:SetChecked(false)
    end
    bp.gwSection = BACKPACK_CONTAINER
    bp:SetScript("OnClick", bag_OnClick)
    bp:HookScript("OnMouseDown", inv.bag_OnMouseDown)
    bp.gwBackdrop = true -- checked by some things to see if this is a reskinned button
    f.bags[BACKPACK_CONTAINER] = bp
    inv.hookBagHighlight(f, bp, BACKPACK_CONTAINER)
    -- the count is our free slots display inside the bag frame, keep it visible
    -- regardless of blizzards displayFreeBagSlots cvar handling
    local function updateBackpackFreeSlots()
        bp.Count:SetText(bp.freeSlots)
        bp.Count:Show()
    end
    if MainMenuBarBackpackButton_UpdateFreeSlots then
        hooksecurefunc("MainMenuBarBackpackButton_UpdateFreeSlots", updateBackpackFreeSlots)
    else
        hooksecurefunc(bp, "UpdateFreeSlots", updateBackpackFreeSlots)
    end
    updateBackpackFreeSlots()
    GW.SetItemButtonQualityForBags(bp, 1)

    -- steal the bag slot buttons for equippable bags
    for bag_idx = 1, NUM_BAG_SLOTS do
        local b = _G["CharacterBag" .. bag_idx - 1 .. "Slot"]
        b:SetParent(f)
        if b.SetChecked then
            b:SetChecked(false)
        end
        b:RegisterForClicks("LeftButtonUp")
        b.gwSection = bag_idx
        b:SetScript("OnClick", bag_OnClick)
        b:SetScript("OnMouseDown", inv.bag_OnMouseDown)

        inv.reskinBagBar(b)
        inv.hookBagHighlight(f, b, bag_idx)

        f.bags[bag_idx] = b
    end

    if HAS_REAGENT_BAG then
        -- steal the reagent bag slot button; like the bags it sits at its container id
        local b = CharacterReagentBag0Slot
        b:SetParent(f)
        if b.SetChecked then
            b:SetChecked(false)
        end
        b:RegisterForClicks("LeftButtonUp")
        b.gwSection = REAGENT_HEADER
        b:SetScript("OnClick", bag_OnClick)
        b:SetScript("OnMouseDown", inv.bag_OnMouseDown)
        inv.reskinBagBar(b)
        inv.hookBagHighlight(f, b, REAGENT_CONTAINER)
        f.bags[REAGENT_CONTAINER] = b
    end
    if HAS_KEYRING then
        -- the keyring is not a bag, its toggle goes behind the bag slots
        f.bags[#f.bags + 1] = createKeyringButton(f)
        inv.hookBagHighlight(f, f.bags[#f.bags], KEYRING_CONTAINER)
    end

    setBagBarOrder(f)
end


-- updates the contents of the backpack bag slots
local function updateBagBar(f)
    for bag_idx = 1, LAST_HELD_BAG do
        local b = f.bags[bag_idx]
        local inv_id = C_Container.ContainerIDToInventoryID(bag_idx)
        local bag_tex = GetInventoryItemTexture("player", inv_id)
        local _, slot_tex = GetInventorySlotInfo("Bag" .. bag_idx)

        b.icon:Show()
        b.gwHasBag = false -- flag used by OnClick hook to pop up context menu when valid
        local norm = b:GetNormalTexture()
        if norm then
            norm:SetVertexColor(1, 1, 1, 0.75)
        end
        if bag_tex ~= nil then
            b.gwHasBag = true
            b.icon:SetTexture(bag_tex)
            if IsInventoryItemLocked(inv_id) then
                b.icon:SetDesaturated(true)
            else
                b.icon:SetDesaturated(false)
            end
        elseif slot_tex ~= nil then
            b.tooltipText = BANK_BAG
            b.icon:SetTexture(slot_tex)
            b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        else
            b.icon:Hide()
        end
        local bagLink = GetInventoryItemLink("player", inv_id)
        if bagLink then
            GW.SetItemButtonQualityForBags(b, select(3, C_Item.GetItemInfo(bagLink)))
        else
            if b.SetChecked then
                b:SetChecked(false)
            end
            GW.SetItemButtonQualityForBags(b, 1)
        end
    end
end


-- Blizzards bag functions only drive our frame, we never open or close its container frames
-- ourselves: done from our code that would taint them, and escape reads them in combat.
-- Blizzards open state can therefore differ from ours, so a toggle goes by our frame and runs
-- after the open or close blizzard did on the way; the last change wins. Next frame by our own
-- OnUpdate: a C_Timer started inside blizzards bag functions taints the gamepad interface.
local bagShownDriver = CreateFrame("Frame")
bagShownDriver:Hide()
bagShownDriver:SetScript("OnUpdate", function(self)
    self:Hide()
    GwBagFrame:SetShown(self.shown)
end)

local function setBagShown(shown)
    -- blizzards gamepad radial opens the bags along with the character window through ToggleBackpack (its
    -- bags entry calls ToggleBackpack_Combined directly), the hero panel opens alone
    if GW.loadedWithGamepadInterface then
        local stack = debugstack()
        if stack:find("GamepadRadial", 1, true) and stack:find("'ToggleBackpack'", 1, true) then
            return
        end
        -- blizzard gives addon windows no pad focus in combat
        if shown and InCombatLockdown() and not GwBagFrame:IsShown() then
            UIErrorsFrame:AddExternalErrorMessage(ERR_NOT_IN_COMBAT)
            return
        end
    end
    bagShownDriver.shown = shown
    bagShownDriver:Show()
end

local function hookOpenBag(bag_id)
    if bag_id == BACKPACK_CONTAINER then
        setBagShown(true)
    end
end

local function hookOpenBackpack()
    setBagShown(true)
end

local function hookCloseBag(bag_id)
    if bag_id == BACKPACK_CONTAINER then
        setBagShown(false)
    end
end

local function hookCloseBackpack()
    setBagShown(false)
end

local function hookToggleBackpack()
    setBagShown(not GwBagFrame:IsShown())
end

local function hookToggleBag(bag_id)
    if bag_id == BACKPACK_CONTAINER then
        hookToggleBackpack()
    end
end


-- what X (a right click) does: it sells to an open merchant, moves into an open bank and places into
-- mail, trade and auction instead of using the item
local GAMEPAD_USE_LABELS = Enum.PlayerInteractionType and {
    [Enum.PlayerInteractionType.Merchant] = CONTEXT_ACTION_LABEL_SELL,
    [Enum.PlayerInteractionType.Banker] = CONTEXT_ACTION_LABEL_MOVE,
    [Enum.PlayerInteractionType.GuildBanker] = CONTEXT_ACTION_LABEL_MOVE,
    [Enum.PlayerInteractionType.MailInfo] = CONTEXT_ACTION_LABEL_PLACE,
    [Enum.PlayerInteractionType.TradePartner] = CONTEXT_ACTION_LABEL_PLACE,
    [Enum.PlayerInteractionType.Auctioneer] = CONTEXT_ACTION_LABEL_PLACE,
}
local function gamepadUseLabel(event, interactionType)
    -- the closing interaction may still count as active while its hide event runs
    local closed = event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and interactionType
    for interaction, label in pairs(GAMEPAD_USE_LABELS) do
        if interaction ~= closed and C_PlayerInteractionManager.IsInteractingWithNpcOfType(interaction) then
            return label
        end
    end
    return CONTEXT_ACTION_LABEL_USE
end

-- the gamepad navigation starts here instead of the bag bar
local function firstShownItem(f)
    if GW.settings.bags.bag.groupItems then
        return f.ItemFrame.gw_firstItem
    end
    local numSections = #BAG_SECTIONS
    local rev = GW.settings.bags.bag.reverseSort
    for n = 1, numSections do
        local cf = f.ItemFrame.Containers[BAG_SECTIONS[rev and (numSections - n + 1) or n].id]
        if cf:IsShown() then
            -- the layout places a container's slots from the highest index down
            for i = cf.gw_num_slots, 1, -1 do
                local item = cf.gw_items[i]
                if item and item:IsShown() then
                    return item
                end
            end
        end
    end
end

local function bag_OnShow(self)
    PlaySound(SOUNDKIT.IG_BACKPACK_OPEN)
    self:RegisterEvent("ITEM_LOCKED")
    self:RegisterEvent("ITEM_UNLOCKED")
    self:RegisterEvent("BAG_UPDATE")
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("BAG_UPDATE_COOLDOWN")
    self:RegisterEvent("INVENTORY_SEARCH_UPDATE")
    self:RegisterEvent("QUEST_ACCEPTED")
    self:RegisterEvent("QUEST_REMOVED")

    updateKeyringButtonState()
    updateBagBar(self.ItemFrame)
    self.ItemFrame.gw_groupPlan = nil
    rescanBagContainers(self)

    if GW.settings.bags.autoSortOnOpen then
        -- the sort button's path, minus its click sound
        if GW.SortBags then GW.SortBags() else C_Container.SortBags() end
    end
end


local function bag_OnHide(self)
    PlaySound(SOUNDKIT.IG_BACKPACK_CLOSE)
    -- closed by hand (or by anything else): the auto open no longer owns this bag,
    -- so the matching close event must not re-close it later
    self.gwAutoOpenedContext = nil
    self:UnregisterAllEvents()
    if C_NewItems and C_NewItems.RemoveNewItem then
        for _, cf in pairs(self.ItemFrame.Containers) do
            GW.ClearOwnContainerNewItems(cf)
        end
    end
    if self.searchBox:GetText() ~= "" then
        -- blizzard leaves the filter active when the bags close, which then hides items
        -- on the next open with no visible reason; SetText drives the templates
        -- OnTextChanged so the item search is really dropped, not just the display
        self.searchBox:SetText("")
        self.searchBox:ClearFocus()
    end
    wipe(self.gw_dirtyBags)
    self.gw_need_bag_update = false
    self.gw_need_bag_rescan = false
    -- like blizzards keyring it is closed again on the next open
    if HAS_KEYRING then
        self.ItemFrame.Containers[KEYRING_CONTAINER].shouldShow = false
    end
end


local function getEventContainer(self, bag)
    -- Containers only holds the ids this flavor actually uses
    return bag and self.ItemFrame.Containers[bag] or nil
end

local function bag_OnEvent(self, event, ...)
    if event == "ITEM_LOCKED" or event == "ITEM_UNLOCKED" then
        -- check if the item un/locked is a character bag and gray it out if so
        local bag = select(1, ...)
        local slot = select(2, ...)
        local cb0_id = CharacterBag0Slot:GetID()

        if slot == nil and bag >= cb0_id and bag <= cb0_id + LAST_HELD_BAG then
            local bag_id = bag - cb0_id + 1
            local b = self.ItemFrame.bags[bag_id]
            if b and b.icon and b.icon.SetDesaturated then
                if event == "ITEM_LOCKED" then
                    b.icon:SetDesaturated(true)
                else
                    b.icon:SetDesaturated(false)
                end
            end
            self.gw_need_bag_rescan = true
        elseif slot ~= nil then
            -- lock state of one of our own item buttons
            GW.UpdateOwnContainerLockedState(getEventContainer(self, bag), slot)
        end
    elseif event == "BAG_UPDATE" then
        local bag_id = select(1, ...)
        if bag_id and isOwnBagID(bag_id) then
            self.gw_dirtyBags[bag_id] = true
            self.gw_need_bag_update = true
        end
    elseif event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
        -- an items quest marker can change without the item itself changing, and the content
        -- updates only look at the container api, so those two need an explicit refresh
        GW.UpdateAllOwnBagItemButtons()
    elseif event == "BAG_UPDATE_DELAYED" then
        if self.gw_need_bag_rescan then
            updateBagBar(self.ItemFrame)
            updateKeyringButtonState()
        end
        if self.gw_need_bag_rescan or self.gw_need_bag_update then
            -- a bag itself changed (added, removed, swapped): every container can have shifted,
            -- so that case keeps the full rescan
            rescanBagContainers(self, not self.gw_need_bag_rescan and self.gw_dirtyBags or nil)
        end
        wipe(self.gw_dirtyBags)
        self.gw_need_bag_rescan = false
        self.gw_need_bag_update = false
    elseif event == "BAG_UPDATE_COOLDOWN" then
        for _, cf in pairs(self.ItemFrame.Containers) do
            GW.UpdateOwnContainerCooldowns(cf)
        end
    elseif event == "INVENTORY_SEARCH_UPDATE" then
        for _, cf in pairs(self.ItemFrame.Containers) do
            GW.UpdateOwnContainerSearchResults(cf)
        end
    end
end


local function bagHeader_OnClick(self, btn)
    -- the header id is the section header index; the keyring aside, that is the container id
    local headerIndex = self:GetID()
    if btn == "LeftButton" then
        if HAS_KEYRING and headerIndex == KEYRING_HEADER then
            setKeyringOpen(self:GetParent(), not isKeyringOpen())
        else
            setSectionOpen(self:GetParent(), headerIndex, not self.icon:IsShown())
        end
    elseif btn == "RightButton" then
        GW.ShowPopup({text = L["New Bag Name"],
            OnAccept = function(promptFrame)
                GW.settings.bags.bag.headerNames[headerIndex] = promptFrame.input:GetText()
                setHeaderName(self, headerIndex)
            end,
            hasEditBox = true,
            button1 = SAVE,
            button2 = RESET,
            EditBoxOnEscapePressed = function(popup) popup:Hide() end,
            OnCancel = function()
                GW.settings.bags.bag.headerNames[headerIndex] = ""
                setHeaderName(self, headerIndex)
            end,
            -- the header already shows the effective name (custom or the bags own)
            inputText = self.nameString:GetText()
        })
    end
end

local function groupHeader_OnClick(self)
    local id = self:GetID()
    collapsedGroups[id] = not collapsedGroups[id]
    PlaySound(collapsedGroups[id] and SOUNDKIT.IG_BACKPACK_CLOSE or SOUNDKIT.IG_BACKPACK_OPEN)
    layoutItems(GwBagFrame)
    snapFrameSize(GwBagFrame)
end

local function bagHeader_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT", 0, -45)
    GameTooltip:ClearLines()
    GameTooltip_SetTitle(GameTooltip, L["Right click to customize the bag title."])
    GameTooltip:Show()
end

local function onBagResizeStop(self)
    GW.settings.bags.bag.width = self:GetWidth()
    GwBagFrame.Header:SetWidth(GW.settings.bags.bag.width)
    inv.onMoved(self, "bag", snapFrameSize)
end


local function onBagFrameChangeSize(self, _, _, skip)
    self.Header:SetWidth(self:GetWidth())

    local size = GW.settings.bags.bag.itemSize
    local spacing = GW.settings.bags.bag.itemSpacingX
    if not size or not spacing then
        -- OnSizeChanged can fire while acedb has the profile defaults detached
        -- (logout, profile operations) - values equal to a default read as nil then
        return
    end
    local cols = inv.colCount(size, spacing, self:GetWidth())

    if not self.gw_bag_cols or self.gw_bag_cols ~= cols then
        self.gw_bag_cols = cols
        if not skip then
            layoutItems(self)
        end
    end
end


-- skins blizzards stack split popup; classic flavors name the children globally instead of by key
local function skinStackSplit()
    local frame = StackSplitFrame
    if not frame then
        return
    end
    frame:GwStripTextures()
    frame:GwCreateBackdrop(GW.BackdropTemplates.Default)

    local okay = frame.OkayButton or StackSplitOkayButton
    local cancel = frame.CancelButton or StackSplitCancelButton
    local right = frame.RightButton or StackSplitRightButton
    local left = frame.LeftButton or StackSplitLeftButton

    if okay then
        okay:GwSkinButton(false, true)
    end
    if cancel then
        cancel:GwSkinButton(false, true)
    end

    if right then
        GW.HandleNextPrevButton(right, "right")
        right:SetSize(25, 25)
        right:SetPoint("LEFT", frame, "CENTER", 51, 18)
    end
    if left then
        GW.HandleNextPrevButton(left, "left")
        left:SetSize(25, 25)
        left:SetPoint("RIGHT", frame, "CENTER", -50, 18)
    end

    StackSplitFrame.textboxbg = StackSplitFrame:CreateTexture(nil, "BACKGROUND")
    StackSplitFrame.textboxbg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar-bg.png")
    StackSplitFrame.textboxbg:SetPoint("TOPLEFT", 35, -20)
    StackSplitFrame.textboxbg:SetPoint("BOTTOMRIGHT", -35, 55)
end

-- Opens the bag with its interaction window (merchant, mail, auction house, bank, guild bank, trade)
-- and closes it again with it. Only what the auto open opened is closed: a bag the player
-- opened stays, and the ownership dies as soon as the bag is closed by hand (see OnHide).
local AUTO_OPEN_EVENTS = {
    MERCHANT_SHOW = "merchant", MERCHANT_CLOSED = "merchant",
    MAIL_SHOW = "mail", MAIL_CLOSED = "mail",
    AUCTION_HOUSE_SHOW = "auctionHouse", AUCTION_HOUSE_CLOSED = "auctionHouse",
    BANKFRAME_OPENED = "bank", BANKFRAME_CLOSED = "bank",
    TRADE_SHOW = "trade", TRADE_CLOSED = "trade",
}

local function setupAutoOpenClose(f)
    local function Update(context, isOpen)
        if isOpen then
            -- an already visible bag was opened by someone else, leave it theirs
            if GW.settings.bags.autoOpenContexts[context] and not f:IsShown() then
                f.gwAutoOpenedContext = context
                f:Show()
            end
        elseif f.gwAutoOpenedContext == context then
            f.gwAutoOpenedContext = nil
            f:Hide()
        end
    end

    local watcher = CreateFrame("Frame")
    for event in pairs(AUTO_OPEN_EVENTS) do
        watcher:RegisterEvent(event)
    end
    watcher:SetScript("OnEvent", function(_, event)
        Update(AUTO_OPEN_EVENTS[event], not event:find("_CLOSED", 1, true))
    end)

    -- the classic clients open the guild bank without GUILDBANKFRAME_OPENED, its frame tells it on every client
    GW.RegisterLoadHook(function()
        GuildBankFrame:HookScript("OnShow", function() Update("guildBank", true) end)
        GuildBankFrame:HookScript("OnHide", function() Update("guildBank", false) end)
    end, "Blizzard_GuildBankUI", GuildBankFrame)
end

local function isCombinedView()
    return not (GW.settings.bags.bag.separateBags or GW.settings.bags.bag.groupItems)
end

local function LoadBag(helpers)
    inv = helpers

    -- create bag frame, restore its saved size, and init its many pieces
    local f = CreateFrame("Frame", "GwBagFrame", UIParent, "GwBagFrameTemplate")
    tinsert(UISpecialFrames, "GwBagFrame")
    -- the bag ids a BAG_UPDATE named since the last BAG_UPDATE_DELAYED
    f.gw_dirtyBags = {}
    f:ClearAllPoints()
    f:SetWidth(GW.settings.bags.bag.width)
    f.Header:SetWidth(GW.settings.bags.bag.width)
    onBagFrameChangeSize(f, nil, nil, true)
    f:SetClampedToScreen(true)
    f:SetClampRectInsets(-f.Left:GetWidth(), 0, f.Header:GetHeight() - 10, -35)

    -- setup show/hide
    f:SetScript("OnShow", bag_OnShow)
    f:SetScript("OnHide", bag_OnHide)
    setupAutoOpenClose(f)
    GW.Gamepad.RegisterWindow(f, {
        startButton = firstShownItem,
        -- back (the touchpad on playstation pads) focuses or leaves the search
        bindings = {PADBACK = function()
            if f.searchBox:HasFocus() then
                f.searchBox:ClearFocus()
            else
                f.searchBox:SetFocus()
            end
        end},
        legend = {
            {"PAD1", ACTION_LABEL_SELECT},
            {"PAD3", gamepadUseLabel},
            {"PAD4", CONTEXT_ACTION_LABEL_DESTROY_ITEM},
            {"PADBACK", SEARCH},
            {"DIRPAD", FRAME_ACTION_NAVIGATE},
            {"PAD2", FRAME_ACTION_CLOSE},
        },
        legendOffset = -40,
    })
    if GW.loadedWithGamepadInterface then
        -- the gamepad radial menu toggles the bags through this one, not ToggleBackpack
        hooksecurefunc("ToggleBackpack_Combined", hookToggleBackpack)
    end

    -- setup movable stuff
    local pos = GW.settings.bags.bag.pos
    f:SetPoint(pos.point, UIParent, pos.relativePoint, pos.xOfs, pos.yOfs)
    f.mover:RegisterForDrag("LeftButton")
    f.mover.onMoveSetting = "bag"
    f.mover:SetScript("OnDragStart", inv.onMoverDragStart)
    f.mover:SetScript("OnDragStop", inv.onMoverDragStop)

    -- setup resizer stuff
    f:SetResizeBounds(340, 340)
    f:SetScript("OnSizeChanged", onBagFrameChangeSize)
    f.sizer.onResizeStop = onBagResizeStop
    f.sizer:SetScript("OnMouseDown", inv.onSizerMouseDown)
    f.sizer:SetScript("OnMouseUp", inv.onSizerMouseUp)
    f.sizer:SetScript("OnEnter", GW.ShowResizeHandleTooltip)
    f.sizer:SetScript("OnLeave", GameTooltip_Hide)

    -- setup bagheader stuff; the template ships headers for every section any flavor
    -- has (bags, reagent bag, keyring), the ones a flavor does not use never show
    local headerIndex = 0
    while f["bagHeader" .. headerIndex] do
        local header = f["bagHeader" .. headerIndex]
        header.nameString:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        header.nameString:SetTextColor(1, 1, 1)
        header.nameString:SetShadowColor(0, 0, 0, 0)
        if HAS_KEYRING and headerIndex == KEYRING_HEADER then
            header.icon:Hide()
            header.icon2:Show()
        else
            header.icon2:Hide()
        end
        header:Hide()
        header:SetScript("OnClick", bagHeader_OnClick)
        header:SetScript("OnEnter", bagHeader_OnEnter)
        header:SetScript("OnLeave", GameTooltip_Hide)
        headerIndex = headerIndex + 1
    end

    f.groupHeaders = {}
    for id, name in ipairs(GROUP_NAMES) do
        local header = CreateFrame("Button", nil, f, "GwBagHeaderTemplate", id)
        header.count = header:CreateFontString(nil, "OVERLAY")
        header.count:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        header.count:SetPoint("RIGHT", header, "TOPRIGHT", -5, -11)
        header.nameString:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        header.nameString:SetTextColor(1, 1, 1)
        header.nameString:SetPoint("RIGHT", header.count, "LEFT", -3, 0)
        header.nameString:SetWordWrap(false)
        header.nameString:SetText(name)
        header:Hide()
        header:SetScript("OnClick", groupHeader_OnClick)
        f.groupHeaders[id] = header
    end

    -- an own box without a global name: blizzards BagItemSearchBox stays in its ContainerFrame1, taking it over
    -- (a new frame under its name or a hook on ContainerFrame1:UpdateSearchBox) tainted blizzards bag code
    local searchBox = CreateFrame("EditBox", nil, f, "BagSearchBoxTemplate")
    inv.reskinSearchBox(searchBox)
    inv.relocateSearchBox(searchBox, f)
    f.searchBox = searchBox

    -- our own item buttons need parent containers with IDs set to the bagId, in order
    -- for all of the inherited ItemButton functionality to work normally
    f.ItemFrame.Containers = {}
    for _, section in ipairs(BAG_SECTIONS) do
        local cf = CreateFrame("Frame", nil, f.ItemFrame)
        cf.gw_items = {}
        cf.gw_num_slots = 0
        cf:SetAllPoints(f.ItemFrame)
        cf:SetID(section.id)
        -- the keyring starts collapsed, it only shows while its bag is open
        cf.shouldShow = not section.isKeyring
        -- the retail item button mixin asks its parent for these
        cf.GetBagID = cf.GetID
        cf.IsCombinedBagContainer = function() return true end
        f.ItemFrame.Containers[section.id] = cf
    end

    -- anytime a ContainerFrame is shown we set the stolen backpack button back to unchecked
    if ContainerFrame_OnShow then
        hooksecurefunc("ContainerFrame_OnShow", function()
            if MainMenuBarBackpackButton.SetChecked then
                MainMenuBarBackpackButton:SetChecked(false)
            end
            GW.SetItemButtonQualityForBags(MainMenuBarBackpackButton, 1)
        end)
    end

    -- create our backpack bag slots
    createBagBar(f.ItemFrame)

    -- skin some things not done in XML
    f.headerString:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader, nil, 2)
    f.headerString:SetText(INVENTORY_TOOLTIP)
    f.spaceString:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    f.spaceString:SetTextColor(1, 1, 1)
    f.spaceString:SetShadowColor(0, 0, 0, 0)

    -- setup initial events (more are added when open in bag_OnEvent)
    f:SetScript("OnEvent", bag_OnEvent)

    -- the bag frame drops its events when closed, so the buttons are prepared by their own frame:
    -- once after loading (the lockdown of a reload in combat only follows it) and at the start of
    -- every fight for bags that grew since; without new slots that is just a size check per bag
    local prepare = CreateFrame("Frame")
    prepare:RegisterEvent("PLAYER_ENTERING_WORLD")
    prepare:RegisterEvent("PLAYER_REGEN_DISABLED")
    prepare:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_ENTERING_WORLD" then
            self:UnregisterEvent(event)
        end
        for _, section in ipairs(BAG_SECTIONS) do
            GW.PrepareOwnContainerItemButtons(f.ItemFrame.Containers[section.id], section.id)
        end
    end)
    hooksecurefunc("OpenBag", hookOpenBag)
    hooksecurefunc("CloseBag", hookCloseBag)
    hooksecurefunc("ToggleBag", hookToggleBag)
    hooksecurefunc("OpenBackpack", hookOpenBackpack)
    hooksecurefunc("CloseBackpack", hookCloseBackpack)
    hooksecurefunc("ToggleBackpack", hookToggleBackpack)
    hooksecurefunc("ToggleAllBags", hookToggleBackpack)
    local bindings = GW.isModern and {"TOGGLEBACKPACK", "TOGGLEREAGENTBAG1", "TOGGLEBAG1", "TOGGLEBAG2", "TOGGLEBAG3", "TOGGLEBAG4"} or {"TOGGLEBAG1", "TOGGLEBAG2", "TOGGLEBAG3", "TOGGLEBAG4"}
    for _, b in pairs(bindings) do
        local key = GetBindingKey(b)
        if key then
            SetOverrideBinding(f, false, key, GW.isModern and "OPENALLBAGS" or "TOGGLEBACKPACK")
        end
    end

    -- setup settings button and its dropdown items
    f.buttonSort:HookScript(
        "OnClick",
        function()
            PlaySound(SOUNDKIT.UI_BAG_SORTING_01)
            if GW.SortBags then
                GW.SortBags()
            else
                C_Container.SortBags()
            end
        end
    )
    EnableTooltip(f.buttonSort, BAG_CLEANUP_BAGS)
    EnableTooltip(f.buttonSettings, BAG_SETTINGS_TOOLTIP)

    local newEntries = GW.CreateMenuNewTracker("bag", f.buttonSettings)
    f.buttonSettings:SetupMenu(function(ownerRegion, rootDescription)
        newEntries:Begin(rootDescription)

        local function addCheck(label, getter, setter, key)
            local check = rootDescription:CreateCheckbox(newEntries:Label(label, key), getter, setter)
            check:AddInitializer(function(button, description, menu)
                GW.BlizzardDropdownCheckButtonInitializer(button, description, menu, getter)
            end)
            return check
        end

        GW.CreateMenuTitle(rootDescription, L["Layout"])
        inv.addItemSizeMenuEntries(rootDescription, "BAG")
        addCheck(L["Reverse Bag Order"], function() return GW.settings.bags.bag.reverseSort end,
                 function() GW.settings.bags.bag.reverseSort = not GW.settings.bags.bag.reverseSort; layoutItems(f); snapFrameSize(f) end, "bags.bag.reverseSort")

        GW.CreateMenuTitle(rootDescription, L["Item Display"])
        addCheck(L["Show Quality Color"], function() return GW.settings.bags.items.qualityBorder end,
                 function() GW.settings.bags.items.qualityBorder = not GW.settings.bags.items.qualityBorder; GW.UpdateAllOwnBagItemButtons() end, "bags.items.qualityBorder")
        local compactCheck = addCheck(L["Hide Empty Slots"], function() return GW.settings.bags.bag.compactEmptySlots end,
                 function() GW.settings.bags.bag.compactEmptySlots = not GW.settings.bags.bag.compactEmptySlots; layoutItems(f); snapFrameSize(f) end, "bags.bag.compactEmptySlots")
        compactCheck:SetEnabled(isCombinedView)
        compactCheck:SetTooltip(function(tooltip, elementDescription)
            tooltip:SetText(MenuUtil.GetElementText(elementDescription), 1, 1, 1)
            tooltip:AddLine(L["Only available in the combined bag view"], 1, 1, 1, true)
        end)
        if C_NewItems and C_NewItems.IsNewItem then
            addCheck(L["Mark New Items"], function() return GW.settings.bags.items.newItemGlow end,
                     function() GW.settings.bags.items.newItemGlow = not GW.settings.bags.items.newItemGlow; GW.UpdateAllOwnBagItemButtons() end, "bags.items.newItemGlow")
        end
        addCheck(L["Mark Unusable Items"], function() return GW.settings.bags.items.markUnusable end,
                 function() GW.settings.bags.items.markUnusable = not GW.settings.bags.items.markUnusable; GW.UpdateAllOwnBagItemButtons() end, "bags.items.markUnusable")
        addCheck(L["Grey out Junk"], function() return GW.settings.bags.items.junkDesaturate end,
                 function() GW.settings.bags.items.junkDesaturate = not GW.settings.bags.items.junkDesaturate; GW.UpdateAllOwnBagItemButtons() end, "bags.items.junkDesaturate")
        addCheck(L["Show Junk Icon"], function() return GW.settings.bags.items.junkIcon end,
                 function() GW.settings.bags.items.junkIcon = not GW.settings.bags.items.junkIcon; GW.UpdateAllOwnBagItemButtons() end, "bags.items.junkIcon")
        addCheck(L["Show Profession Bag Coloring"], function() return GW.settings.bags.professionBagColor end,
                 function() GW.settings.bags.professionBagColor = not GW.settings.bags.professionBagColor; GW.UpdateAllOwnBagItemButtons() end, "bags.professionBagColor")
        addCheck(L["Show Quality Color for Profession Bags"], function() return GW.settings.bags.professionBagQualityColor end,
                 function() GW.settings.bags.professionBagQualityColor = not GW.settings.bags.professionBagQualityColor; GW.UpdateAllOwnBagItemButtons() end, "bags.professionBagQualityColor")
        addCheck(SHOW_ITEM_LEVEL:gsub("-\n", ""):gsub("\n", " "), function() return GW.settings.bags.items.showItemLevel end,
                 function() GW.settings.bags.items.showItemLevel = not GW.settings.bags.items.showItemLevel; GW.UpdateAllOwnBagItemButtons() end, "bags.items.showItemLevel")
        GW.AddMenuSliderDescription(rootDescription, {
            title = L["Item Level Threshold"],
            minValue = 0,
            maxValue = 1000,
            step = 10,
            getValue = function() return GW.settings.bags.items.levelThreshold end,
            setValue = function(value)
                value = math.floor(value + 0.5)
                if GW.settings.bags.items.levelThreshold ~= value then
                    GW.settings.bags.items.levelThreshold = value
                    GW.UpdateAllOwnBagItemButtons()
                end
                return value
            end
        })


        -- flavor item display entries (scrap icon on retail, equipment set names on mists)
        callBagModules("onMenu", f, rootDescription, addCheck)

        GW.CreateMenuTitle(rootDescription, L["Loot & Sorting"])
        addCheck(L["Loot to leftmost Bag"], function() return GW.settings.bags.bag.reverseNewLoot end,
                 function() local ns = not GW.settings.bags.bag.reverseNewLoot; C_Container.SetInsertItemsLeftToRight(ns); GW.settings.bags.bag.reverseNewLoot = ns end, "bags.bag.reverseNewLoot")
        addCheck(L["Sort to Last Bag"], function() return GW.settings.bags.bag.reverseItemSort end,
                 function() local ns = not GW.settings.bags.bag.reverseItemSort; if GW.isModern then C_Container.SetSortBagsRightToLeft(ns) end; GW.settings.bags.bag.reverseItemSort = ns end, "bags.bag.reverseItemSort")

        addCheck(L["Sort when opening"], function() return GW.settings.bags.autoSortOnOpen end,
                 function() GW.settings.bags.autoSortOnOpen = not GW.settings.bags.autoSortOnOpen end, "bags.autoSortOnOpen")



        GW.CreateMenuTitle(rootDescription, L["Behavior"])
        local contexts, contextKeys = {}, {}
        for _, context in ipairs({
            {key = "merchant", label = MERCHANT},
            {key = "mail", label = MAIL_LABEL},
            {key = "auctionHouse", label = AUCTIONS},
            {key = "bank", label = BANK},
            {key = "guildBank", label = GUILD_BANK, hidden = GW.Classic},
            {key = "trade", label = TRADE},
        }) do
            if not context.hidden then
                tinsert(contexts, context)
                tinsert(contextKeys, "bags.autoOpenContexts." .. context.key)
            end
        end
        local autoOpenMenu = rootDescription:CreateButton(newEntries:GroupLabel(L["Open automatically at"], contextKeys))
        for index, context in ipairs(contexts) do
            local check = autoOpenMenu:CreateCheckbox(newEntries:Label(context.label, contextKeys[index]),
                function() return GW.settings.bags.autoOpenContexts[context.key] end,
                function() GW.settings.bags.autoOpenContexts[context.key] = not GW.settings.bags.autoOpenContexts[context.key] end)
            check:AddInitializer(function(button, description, menu)
                GW.BlizzardDropdownCheckButtonInitializer(button, description, menu,
                    function() return GW.settings.bags.autoOpenContexts[context.key] end)
            end)
        end

        GW.CreateMenuTitle(rootDescription, L["Bag Sections"])
        local groupCheck = addCheck(L["Group items"], function() return GW.settings.bags.bag.groupItems end,
                 function() GW.settings.bags.bag.groupItems = not GW.settings.bags.bag.groupItems; layoutItems(f); snapFrameSize(f) end, "bags.bag.groupItems")
        groupCheck:SetTooltip(function(tooltip, elementDescription)
            tooltip:SetText(MenuUtil.GetElementText(elementDescription), 1, 1, 1)
            tooltip:AddLine(L["Shows the items by type, they stay in their bag slots."], 1, 1, 1, true)
        end)
        local separateCheck = addCheck(L["Separate bags"], function() return GW.settings.bags.bag.separateBags end,
                 function() local ns = not GW.settings.bags.bag.separateBags; GW.settings.bags.bag.separateBags = ns; layoutItems(f); snapFrameSize(f) end, "bags.bag.separateBags")
        separateCheck:SetEnabled(function() return not GW.settings.bags.bag.groupItems end)
        if HAS_KEYRING then
            local keyringCheck = addCheck(L["Separate keyring"], function() return GW.settings.bags.bag.separateKeyring end,
                     function() local ns = not GW.settings.bags.bag.separateKeyring; GW.settings.bags.bag.separateKeyring = ns; layoutItems(f); snapFrameSize(f) end, "bags.bag.separateKeyring")
            keyringCheck:SetEnabled(isCombinedView)
            keyringCheck:SetTooltip(function(tooltip, elementDescription)
                tooltip:SetText(MenuUtil.GetElementText(elementDescription), 1, 1, 1)
                tooltip:AddLine(L["Only available in the combined bag view"], 1, 1, 1, true)
            end)
        end
        if HAS_CLASS_BAGS then
            local classBagCheck = addCheck(L["Separate class bags"], function() return GW.settings.bags.bag.separateClassBags end,
                     function() local ns = not GW.settings.bags.bag.separateClassBags; GW.settings.bags.bag.separateClassBags = ns; layoutItems(f); snapFrameSize(f) end, "bags.bag.separateClassBags")
            classBagCheck:SetEnabled(isCombinedView)
            classBagCheck:SetTooltip(function(tooltip, elementDescription)
                tooltip:SetText(MenuUtil.GetElementText(elementDescription), 1, 1, 1)
                tooltip:AddLine(L["Quivers, ammo pouches and soul bags start on their own row behind the other bags."], 1, 1, 1, true)
                tooltip:AddLine(L["Only available in the combined bag view"], 1, 1, 1, true)
            end)
        end
        if HAS_REAGENT_BAG then
            local reagentCheck = addCheck(L["Separate reagent bag"], function() return GW.settings.bags.bag.separateReagentBag end,
                     function() local ns = not GW.settings.bags.bag.separateReagentBag; GW.settings.bags.bag.separateReagentBag = ns; layoutItems(f); snapFrameSize(f) end, "bags.bag.separateReagentBag")
            reagentCheck:SetEnabled(isCombinedView)
            reagentCheck:SetTooltip(function(tooltip, elementDescription)
                tooltip:SetText(MenuUtil.GetElementText(elementDescription), 1, 1, 1)
                tooltip:AddLine(L["Only available in the combined bag view"], 1, 1, 1, true)
            end)
        end
        newEntries:Finish()
    end)

    -- setup money frame
    GW.StyleMoneyText(f.bronze, "Copper", GW.Enum.TextSizeType.Small)
    GW.StyleMoneyText(f.silver, "Silver", GW.Enum.TextSizeType.Small)
    GW.StyleMoneyText(f.gold, "Gold", GW.Enum.TextSizeType.Small)

    -- money frame tooltip
    f.moneyFrame:SetScript("OnEnter", GW.Money_OnEnter)
    f.moneyFrame.info = {canPickup = true}
    f.moneyFrame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.moneyFrame:SetScript("OnClick", function(self, button)
        if button == "LeftButton" then
            MoneyInputFrame_OpenPopup(self)
        else
            GW.Money_OnClick(self, button)
        end
    end)
    f.moneyFrame:SetScript("OnHide", function(self)
        if self.hasPickup == 1 then
            MoneyInputFrame_ClosePopup()
            self.hasPickup = 0
        end
    end)

    -- update money when applicable
    f.moneyFrame:SetScript("OnEvent", function(self, event)
        if event == "MODIFIER_STATE_CHANGED" then
            if GameTooltip:IsOwned(self) then
                GW.Money_OnEnter(self)
            end
            return
        end
        if event == "PLAYER_ENTERING_WORLD" then
            self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        end
        if GW.inWorld then
            updateMoney(self:GetParent())
        end
        GW.MoneyOnEvent()
    end)
    f.moneyFrame:RegisterEvent("PLAYER_MONEY")
    f.moneyFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    f.moneyFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
    if GW.isModern then
        f.moneyFrame:RegisterEvent("ACCOUNT_MONEY")
    end
    updateMoney(f)

    skinStackSplit()

    -- flavor specific extras once the frame is complete
    callBagModules("onLoadBag", f)

    -- return a callback that should be called when item size changes
    local changeItemSize = function()
        layoutItems(f)
        snapFrameSize(f)
    end

    -- Create sell junk banner
    local smsj = CreateFrame("FRAME", nil, MerchantFrame)
    smsj:ClearAllPoints()
    smsj:SetPoint("BOTTOMLEFT", 4, 4)
    smsj:SetSize(160, 22)
    smsj:SetToplevel(true)
    smsj:Hide()

    smsj.shadow = smsj:CreateTexture(nil, "BACKGROUND")
    smsj.shadow:SetAllPoints()
    smsj.shadow:SetColorTexture(0.1, 0.1, 0.1, 1.0)

    smsj.text = smsj:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    smsj.text:SetAllPoints();
    smsj.text:SetText(L["Selling Junk"])

    f.smsj = smsj

    return changeItemSize
end
GW.LoadBag = LoadBag
