---@class GW2
local GW = select(2, ...)
local L = GW.L
local EnableTooltip = GW.EnableTooltip
local inv

local GetInventorySlotInfo = C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo or GetInventorySlotInfo

-- sets the bank header names in separate bags mode: custom name, bag item name or the bank default
local function setBankHeaders(frame)
    for i = 1, NUM_BANKBAGSLOTS do
        local customBagHeaderName = GW.settings.bags.bank.headerNames[i]
        local header = frame["bagHeader" .. i]
        local itemID = GetInventoryItemID("player", C_Container.ContainerIDToInventoryID(NUM_BAG_SLOTS + i))

        if itemID then
            local r, g, b = 1, 1, 1
            local itemName, _, itemRarity = C_Item.GetItemInfo(itemID)
            if itemRarity then r, g, b = C_Item.GetItemQualityColor(itemRarity) end

            header.nameString:SetText(strlen(customBagHeaderName) > 0 and customBagHeaderName or itemName or UNKNOWN)
            header.nameString:SetTextColor(r, g, b, 1)
        else
            header:Hide()
        end
    end
    local customBagHeaderName = GW.settings.bags.bank.headerNames[0]
    frame.bagHeader0.nameString:SetText(strlen(customBagHeaderName) > 0 and customBagHeaderName or BANK)
    frame.bagHeader0.nameString:SetTextColor(1, 1, 1, 1)
end

-- adjusts the ItemButton layout flow when the bank window size changes (or on open)
local function layoutBankItems(f)
    local parent = f:GetParent()
    local max_col = parent.gw_bank_cols
    local col = 0
    local rev = GW.settings.bags.bank.reverseSort
    local sep = GW.settings.bags.bank.separateBags

    if not GW.settings.bags.bank.itemSize or not GW.settings.bags.bank.itemSpacingX or not GW.settings.bags.bank.itemSpacingY then
        -- acedb can have the profile defaults detached (logout, profile operations)
        return
    end
    local item_off_x = GW.settings.bags.bank.itemSize + GW.settings.bags.bank.itemSpacingX
    local item_off_y = GW.settings.bags.bank.itemSize + GW.settings.bags.bank.itemSpacingY
    local header_rows = inv.headerRows(GW.settings.bags.bank.itemSize, GW.settings.bags.bank.itemSpacingY)
    local row = sep and header_rows or 0

    local iS = NUM_BAG_SLOTS
    local iE = NUM_BAG_SLOTS + NUM_BANKBAGSLOTS
    local iD = 1
    if rev then
        iS = iE
        iE = NUM_BAG_SLOTS
        iD = -1
    end
    parent.unfinishedRow = 0
    parent.finishedRow = 0

    local lcf = inv.layoutContainerFrame
    for i = iS, iE, iD do
        local bag_id = i
        if bag_id == NUM_BAG_SLOTS then
            bag_id = BANK_CONTAINER
        end
        local cf = f.Containers[bag_id]
        local header = parent["bagHeader" .. (i - NUM_BAG_SLOTS)]
        local itemID
        if bag_id ~= BANK_CONTAINER then
            itemID = GetInventoryItemID("player", C_Container.ContainerIDToInventoryID(bag_id))
        end

        if sep then
            header:Show()
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", f, "TOPLEFT", 0, (-row + header_rows) * item_off_y)
            header:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, (-row + header_rows) * item_off_y)
        else
            header:Hide()
        end

        if cf then
            if not sep or cf.shouldShow then
                local unfinishedRow, finishedRows
                col, row, unfinishedRow, finishedRows = lcf(cf, max_col, row, col, (bag_id == BANK_CONTAINER), item_off_x, item_off_y)
                cf:Show()
                if unfinishedRow then parent.unfinishedRow = parent.unfinishedRow + 1 end
                parent.finishedRow = parent.finishedRow + finishedRows
            else
                cf:Hide()
            end

            -- close the section under its header: the next header starts on a fresh row
            if sep and (bag_id == BANK_CONTAINER or itemID) then
                if col ~= 0 then
                    row = row + 1 + header_rows
                    col = 0
                else
                    row = row + header_rows
                end
            end
        end
    end

    if sep then
        setBankHeaders(parent)
    end
end


-- adjusts the ItemButton layout flow when the bank window size changes (or on open)
local function layoutItems(f)
    if f.ItemFrame:IsShown() then
        layoutBankItems(f.ItemFrame)
    end
end


-- adjusts the bank frame size to snap to the exact row/col sizing of contents
local function snapFrameSize(f)
    local cfs
    if f.ItemFrame:IsShown() then
        cfs = f.ItemFrame.Containers
    end
    inv.snapFrameSize(f, cfs, GW.settings.bags.bank.itemSize, GW.settings.bags.bank.itemSpacingX, GW.settings.bags.bank.itemSpacingY, 370)
end


-- update the number of free bank slots available and set the display for it
local function updateFreeBankSlots(self)
    local free, _ = inv.updateFreeSlots(GwBankFrame.spaceString, NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS, BANK_CONTAINER)
    local b = self.bags[0]
    if b then
        SetItemButtonCount(b, free)
        b.tooltipAddLine = string.format(NUM_FREE_SLOTS, free)
    end
end


-- The inherited container tooltip (SetBagItem) returns nothing for the main bank
-- container on classic — its slots are INVENTORY slots there. Mirror blizzards
-- BankFrameItemButton_OnEnter: resolve the inventory slot id and use SetInventoryItem
local function bankSlot_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local hasItem = GameTooltip:SetInventoryItem("player", BankButtonIDToInvSlotID(self:GetID()))
    if not hasItem then
        GameTooltip:Hide()
    else
        GameTooltip:Show()
    end
    CursorUpdate(self)
end

local bankSlotButtonOpts = {
    initButton = function(button)
        if not button.gwBankTooltipFixed then
            button.gwBankTooltipFixed = true
            button:SetScript("OnEnter", bankSlot_OnEnter)
            button.UpdateTooltip = bankSlot_OnEnter
        end
    end,
}

-- update all bank items and bank bags
local function updateBankContainers(f)
    GW.SetupOwnContainerItemButtons(f.ItemFrame.Containers[BANK_CONTAINER], BANK_CONTAINER, GW.settings.bags.bank.itemSize, true, bankSlotButtonOpts)
    if f:IsShown() then
        if f.ItemFrame:IsShown() then
            updateFreeBankSlots(f.ItemFrame)
        end
        layoutItems(f)
        snapFrameSize(f)
    end
end


-- rescan ALL bank ItemButtons
local function rescanBankContainers(f)
    for bag_id = NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS do
        GW.SetupOwnContainerItemButtons(f.ItemFrame.Containers[bag_id], bag_id, GW.settings.bags.bank.itemSize)
    end
    updateBankContainers(f)
end


-- draws the bank bag slots in the correct order
local function setBagBarOrder(f)
    local x = -40
    local y = 5
    local bag_size = 28
    local bag_padding = 4
    local rev = GW.settings.bags.bank.reverseSort
    if rev then
        y = 5 - ((bag_size + bag_padding) * NUM_BANKBAGSLOTS)
    end

    for bag_idx = 0, NUM_BANKBAGSLOTS do
        local b = f.bags[bag_idx]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        if rev then
            y = y + bag_size + bag_padding
        else
            y = y - bag_size - bag_padding
        end
    end
end


local function bag_OnClick(self, button)
    -- on left click, test if this is a purchase slot and do purchase confirm
    if button == "LeftButton" then
        if not self.gwHasBag and self.tooltipText == BANK_BAG_PURCHASE then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
            -- the confirm dialogs money frame reads BankFrame.nextSlotCost, which
            -- Blizzards (now inert) bank frame no longer maintains — set it here
            -- like Blizzards UpdateBagSlotStatus would
            if BankFrame and GetBankSlotCost then
                BankFrame.nextSlotCost = GetBankSlotCost(GetNumBankSlots())
            end
            StaticPopup_Show("CONFIRM_BUY_BANK_SLOT")
        end
    end
end


-- creates the bank bag slot icons for the ItemFrame
local function createBagBar(f)
    f.bags = {}

    local getBagId = function(self)
        return self:GetID() + NUM_BAG_SLOTS
    end

    for bag_idx = 1, NUM_BANKBAGSLOTS do
        local b = CreateFrame("Button", nil, f, "GwBankBagTemplate")

        -- We depend on a number of behaviors from the default BankItemButtonBagTemplate.
        -- The ID set here is NOT the usual bag_id; rather it is a 1-based index of bank
        -- bags used by helper methods provided by BankItemButtonBagTemplate.
        b:SetID(bag_idx)
        -- unlike BagSlotButtonTemplate, we must provide the GetBagID method ourself
        b.GetBagID = getBagId

        -- remove default of capturing right-click also (we handle right-click separately)
        b:RegisterForClicks("LeftButtonUp")
        b:HookScript("OnClick", bag_OnClick)
        b:HookScript("OnMouseDown", inv.bag_OnMouseDown)

        inv.reskinBagBar(b)
        inv.hookBagHighlight(f, b, b:GetBagID())

        f.bags[bag_idx] = b
    end

    -- create a fake bag frame for the base bank slots
    local b = CreateFrame("Button", nil, f, "GwBankBaseBagTemplate")
    b:SetID(0)
    b.GetBagID = function()
        return BANK_CONTAINER
    end
    inv.reskinBagBar(b)
    local norm = b:GetNormalTexture()
    norm:SetVertexColor(1, 1, 1, 0.75)
    GW.SetItemButtonQualityForBags(b, 1, nil)
    EnableTooltip(b, BANK, "ANCHOR_RIGHT", 0)
    b.icon:SetTexture(133633)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", CloseBankFrame)
    inv.hookBagHighlight(f, b, BANK_CONTAINER)
    f.bags[0] = b

    setBagBarOrder(f)
end


-- updates the contents of the bank bag slots
local function updateBagBar(f)
    local bank_slots, full = GetNumBankSlots()
    for bag_idx = 1, NUM_BANKBAGSLOTS do
        local b = f.bags[bag_idx]
        local inv_id = b:GetInventorySlot()
        local bag_tex = GetInventoryItemTexture("player", inv_id)
        local _, slot_tex = GetInventorySlotInfo("Bag" .. bag_idx)
        local bagLink = GetInventoryItemLink("player", inv_id)

        if bagLink then
            GW.SetItemButtonQualityForBags(b, select(3, C_Item.GetItemInfo(bagLink)))
        else
            GW.SetItemButtonQualityForBags(b, 1)
        end

        b.icon:Show()
        b.gwHasBag = false -- flag used by OnClick hook to pop up context menu when valid
        b.tooltipText = nil
        local norm = b:GetNormalTexture()
        norm:SetVertexColor(1, 1, 1, 0.75)
        b.icon:SetDesaturated(false)
        if bag_tex ~= nil then
            b.gwHasBag = true
            b.icon:SetTexture(bag_tex)
            if IsInventoryItemLocked(inv_id) then
                b.icon:SetDesaturated(true)
            else
                b.icon:SetDesaturated(false)
            end
        elseif bag_idx > bank_slots then
            if not full and bag_idx == bank_slots + 1 then
                b.tooltipText = BANK_BAG_PURCHASE
                b.icon:SetTexture("Interface/AddOns/GW2_UI/textures/talents/pvp_empty_icon.png")
                b.icon:SetTexCoord(0.2, 0.8, 0.2, 0.8)
            else
                b.tooltipText = GUILDBANK_TAB_LOCKED
                b.icon:SetTexture("Interface/AddOns/GW2_UI/textures/talents/lock.png")
                b.icon:SetTexCoord(0.15, 0.85, 0.07, 0.85)
            end
        elseif slot_tex ~= nil then
            b.tooltipText = BANK_BAG
            b.icon:SetTexture(slot_tex)
            b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        else
            b.icon:Hide()
        end
    end
end


local function onBankResizeStop(self)
    GW.settings.bags.bank.width = self:GetWidth()
    inv.onMoved(self, "bank", snapFrameSize)
end


local function onBankFrameChangeSize(self, _, _, skip)
    local size = GW.settings.bags.bank.itemSize
    local spacing = GW.settings.bags.bank.itemSpacingX
    if not size or not spacing then
        -- OnSizeChanged can fire while acedb has the profile defaults detached
        -- (logout, profile operations) - values equal to a default read as nil then
        return
    end
    local cols = inv.colCount(size, spacing, self:GetWidth())

    if not self.gw_bank_cols or self.gw_bank_cols ~= cols then
        self.gw_bank_cols = cols
        if not skip then
            layoutItems(self)
        end
    end
end


local function bank_OnShow(self)
    PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
    self:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
    self:RegisterEvent("PLAYERBANKBAGSLOTS_CHANGED")
    self:RegisterEvent("ITEM_LOCKED")
    self:RegisterEvent("ITEM_UNLOCKED")
    self:RegisterEvent("BAG_UPDATE")
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("BAG_UPDATE_COOLDOWN")
    self:RegisterEvent("INVENTORY_SEARCH_UPDATE")

    -- blizzards inert bank frame no longer opens the bags with the bank
    GwBagFrame:Show()
    updateBagBar(self.ItemFrame)
    rescanBankContainers(self)

    if GW.settings.bags.bank.autoSortOnOpen then
        GW.SortBankBags()
    end
end


local function bank_OnHide(self)
    PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
    self:UnregisterAllEvents()
    self:RegisterEvent("BANKFRAME_OPENED")
    self:RegisterEvent("BANKFRAME_CLOSED")
    CloseBankFrame()
end


local function bank_OnEvent(self, event, ...)
    if event == "BANKFRAME_OPENED" then
        self:Show()
    elseif event == "BANKFRAME_CLOSED" then
        self:Hide()
    elseif event == "PLAYERBANKSLOTS_CHANGED" then
        local slot = select(1, ...)
        if slot > NUM_BANKGENERIC_SLOTS then
            -- a bank bag was un/equipped
            updateBagBar(self.ItemFrame)
            rescanBankContainers(self)
        else
            -- an item was added to or removed from the base bank
            local cf = self.ItemFrame.Containers[BANK_CONTAINER]
            if cf and cf.gw_items and cf.gw_items[slot] then
                GW.UpdateOwnContainerItemButton(cf.gw_items[slot])
            end
            if self.ItemFrame:IsShown() then
                updateFreeBankSlots(self.ItemFrame)
            end
        end
    elseif event == "PLAYERBANKBAGSLOTS_CHANGED" then
        -- the # of bank bag slots has changed
        updateBagBar(self.ItemFrame)
    elseif event == "ITEM_LOCKED" or event == "ITEM_UNLOCKED" then
        local bag = select(1, ...)
        local slot = select(2, ...)
        if bag == BANK_CONTAINER and slot and slot > NUM_BANKGENERIC_SLOTS then
            -- the item un/locked is a bank bag, gray it out
            local bag_id = slot - NUM_BANKGENERIC_SLOTS
            local b = self.ItemFrame.bags[bag_id]
            if b and b.icon and b.icon.SetDesaturated then
                if event == "ITEM_LOCKED" then
                    b.icon:SetDesaturated(true)
                else
                    b.icon:SetDesaturated(false)
                end
            end
        elseif bag == BANK_CONTAINER and slot then
            GW.UpdateOwnContainerLockedState(self.ItemFrame.Containers[BANK_CONTAINER], slot)
        elseif bag and slot and bag > NUM_BAG_SLOTS and bag <= NUM_BAG_SLOTS + NUM_BANKBAGSLOTS then
            GW.UpdateOwnContainerLockedState(self.ItemFrame.Containers[bag], slot)
        end
    elseif event == "BAG_UPDATE" then
        local bag_id = select(1, ...)
        if bag_id == BANK_CONTAINER or bag_id > NUM_BAG_SLOTS then
            self.gw_need_bank_update = true
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        if self.gw_need_bank_update then
            self.gw_need_bank_update = false
            rescanBankContainers(self)
        end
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


local function bankHeader_OnClick(self, btn)
    local idx = self:GetID()
    local parent = self:GetParent()
    if btn == "LeftButton" then
        local bag_id = idx == 0 and BANK_CONTAINER or (NUM_BAG_SLOTS + idx)
        parent.ItemFrame.Containers[bag_id].shouldShow = not self.icon:IsShown()
        self.icon:SetShown(not self.icon:IsShown())
        self.icon2:SetShown(not self.icon:IsShown())

        layoutItems(parent)
        snapFrameSize(parent)
    elseif btn == "RightButton" then
        GW.ShowPopup({text = L["New Bag Name"],
            OnAccept = function(promptFrame)
                GW.settings.bags.bank.headerNames[idx] = promptFrame.input:GetText()
                self.nameString:SetText(GW.settings.bags.bank.headerNames[idx])
            end,
            hasEditBox = true,
            button1 = SAVE,
            button2 = RESET,
            EditBoxOnEscapePressed = function(popup) popup:Hide() end,
            OnCancel = function()
                GW.settings.bags.bank.headerNames[idx] = ""
                if idx > 0 then
                    local itemID = GetInventoryItemID("player", C_Container.ContainerIDToInventoryID(NUM_BAG_SLOTS + idx))

                    if itemID then
                        local color = {r = 1, g = 1, b = 1}
                        local itemName, _, itemRarity = C_Item.GetItemInfo(itemID)
                        if itemRarity then
                            color = GW.GetQualityColor(itemRarity)
                        end

                        self.nameString:SetText(itemName or UNKNOWN)
                        self.nameString:SetTextColor(color.r, color.g, color.b, 1)
                    end
                else
                    self.nameString:SetText(BANK)
                end
            end,
        inputText = (function()
            local customName = GW.settings.bags.bank.headerNames[idx]
                if string.len(customName) == 0 then
                    customName = nil
                end
                if idx > 0 then
                    local itemID = GetInventoryItemID("player", C_Container.ContainerIDToInventoryID(NUM_BAG_SLOTS + idx))

                    if itemID then
                        local itemName = C_Item.GetItemInfo(itemID)
                        return customName or itemName or UNKNOWN
                    end
                else
                    return customName or BANK
                end
        end)()}
        )
    end
end

local function bankHeader_OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT", 0, -45)
    GameTooltip:ClearLines()
    GameTooltip_SetTitle(GameTooltip, L["Right click to customize the bag title."])
    GameTooltip:Show()
end

local function LoadBank(helpers)
    inv = helpers

    -- create bank frame, restore its saved size, and init its many pieces
    local f = CreateFrame("Frame", "GwBankFrame", UIParent, "GwBankFrameTemplate")
    tinsert(UISpecialFrames, "GwBankFrame")
    f:ClearAllPoints()
    GW.settings.bags.bank.width = math.max(GW.settings.bags.bank.width, 508)
    f:SetWidth(GW.settings.bags.bank.width)
    onBankFrameChangeSize(f, nil, nil, true)
    f:SetClampedToScreen(true)
    f:SetClampRectInsets(-f.Left:GetWidth(), 0, f.Header:GetHeight() - 10, -35)

    -- setup show/hide
    f:SetScript("OnShow", bank_OnShow)
    f:SetScript("OnHide", bank_OnHide)

    -- make blizzards bank frame inert once, we only use its open/close lifecycle
    inv.disableBlizzardFrame(BankFrame, true)
    if GW.Mists then
        BankSlotsFrame:GwKill()
    else
        BankSlotsFrame:Hide()
    end

    -- setup movable stuff
    local pos = GW.settings.bags.bank.pos
    f:SetPoint(pos.point, UIParent, pos.relativePoint, pos.xOfs, pos.yOfs)
    f.mover:RegisterForDrag("LeftButton")
    f.mover.onMoveSetting = "bank"
    f.mover:SetScript("OnDragStart", inv.onMoverDragStart)
    f.mover:SetScript("OnDragStop", inv.onMoverDragStop)

    -- setup resizer stuff
    f:SetResizeBounds(508, 340)
    f:SetScript("OnSizeChanged", onBankFrameChangeSize)
    f.sizer.onResizeStop = onBankResizeStop
    f.sizer:SetScript("OnMouseDown", inv.onSizerMouseDown)
    f.sizer:SetScript("OnMouseUp", inv.onSizerMouseUp)
    f.sizer:SetScript("OnEnter", GW.ShowResizeHandleTooltip)
    f.sizer:SetScript("OnLeave", GameTooltip_Hide)

    -- setup bagheader stuff; the template ships headers for the largest flavor,
    -- flavors with fewer bank bags simply never show the leftover ones
    local headerIndex = 0
    while f["bagHeader" .. headerIndex] do
        local header = f["bagHeader" .. headerIndex]
        header.nameString:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        header.nameString:SetTextColor(1, 1, 1)
        header.nameString:SetShadowColor(0, 0, 0, 0)
        header.icon2:Hide()
        header:Hide()
        header:SetScript("OnClick", bankHeader_OnClick)
        header:SetScript("OnEnter", bankHeader_OnEnter)
        header:SetScript("OnLeave", GameTooltip_Hide)
        headerIndex = headerIndex + 1
    end

    -- take the original search box
    local BankItemSearchBox = CreateFrame("EditBox", "BankItemSearchBox", f, "BagSearchBoxTemplate")
    inv.reskinSearchBox(BankItemSearchBox)
    inv.relocateSearchBox(BankItemSearchBox, f)

    -- our own item buttons need parent containers with IDs set to the bagId, in order
    -- for all of the inherited ItemButton functionality to work normally
    f.ItemFrame.Containers = {}
    for i = 1, NUM_BANKBAGSLOTS + 1 do
        local bag_id
        if i == 1 then
            bag_id = BANK_CONTAINER
        else
            bag_id = i + NUM_BAG_SLOTS - 1
        end
        local cf = CreateFrame("Frame", nil, f.ItemFrame)
        cf.gw_items = {}
        cf.gw_num_slots = 0
        cf:SetAllPoints(f.ItemFrame)
        cf:SetID(bag_id)
        cf.shouldShow = true
        f.ItemFrame.Containers[bag_id] = cf
    end

    -- create our bank bag slots
    createBagBar(f.ItemFrame)

    -- skin some things not done in XML
    f.headerString:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader, nil, 2)
    f.headerString:SetText(BANK)
    f.spaceString:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    f.spaceString:SetTextColor(1, 1, 1)
    f.spaceString:SetShadowColor(0, 0, 0, 0)

    -- setup initial events (more are added when open in bank_OnEvent)
    f:SetScript("OnEvent", bank_OnEvent)
    f:RegisterEvent("BANKFRAME_OPENED")
    f:RegisterEvent("BANKFRAME_CLOSED")

    -- all bank buttons at once made the first open stutter, they are prepared like the bag ones: after
    -- loading and at the start of every fight; the bank bags once their size is known
    local prepare = CreateFrame("Frame")
    prepare:RegisterEvent("PLAYER_ENTERING_WORLD")
    prepare:RegisterEvent("PLAYER_REGEN_DISABLED")
    prepare:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_ENTERING_WORLD" then
            self:UnregisterEvent(event)
        end
        local size = GW.settings.bags.bank.itemSize
        GW.PrepareOwnContainerItemButtons(f.ItemFrame.Containers[BANK_CONTAINER], BANK_CONTAINER, size, bankSlotButtonOpts, NUM_BANKGENERIC_SLOTS)
        for bag_id = NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS do
            GW.PrepareOwnContainerItemButtons(f.ItemFrame.Containers[bag_id], bag_id, size)
        end
    end)

    -- setup settings button and its dropdown items
    f.buttonSort:HookScript(
        "OnClick",
        function(self)
            PlaySound(SOUNDKIT.UI_BAG_SORTING_01)
            if self:GetParent().ItemFrame:IsShown() then
                GW.SortBankBags()
            end
        end
    )
    EnableTooltip(f.buttonSort, BAG_CLEANUP_BANK)
    EnableTooltip(f.buttonSettings, BAG_SETTINGS_TOOLTIP)
    local newEntries = GW.CreateMenuNewTracker("bank", f.buttonSettings)
    f.buttonSettings:SetupMenu(function(ownerRegion, rootDescription)
        newEntries:Begin(rootDescription)

        local function addCheck(label, getter, setter, key)
            local check = rootDescription:CreateCheckbox(newEntries:Label(label, key), getter, setter)
            check:AddInitializer(function(button, description, menu)
                GW.BlizzardDropdownCheckButtonInitializer(button, description, menu, getter)
            end)
        end

        inv.addItemSizeMenuEntries(rootDescription, "BANK")
        addCheck(L["Reverse Bag Order"], function() return GW.settings.bags.bank.reverseSort end,
                 function() GW.settings.bags.bank.reverseSort = not GW.settings.bags.bank.reverseSort; setBagBarOrder(f.ItemFrame); layoutItems(f); snapFrameSize(f) end, "bags.bank.reverseSort")
        addCheck(L["Show Quality Color"], function() return GW.settings.bags.items.qualityBorder end, function() GW.settings.bags.items.qualityBorder = not GW.settings.bags.items.qualityBorder; GW.UpdateAllOwnBagItemButtons() end, "bags.items.qualityBorder")
        addCheck(L["Separate bags"], function() return GW.settings.bags.bank.separateBags end,
                 function() local ns = not GW.settings.bags.bank.separateBags; GW.settings.bags.bank.separateBags = ns; layoutItems(f); snapFrameSize(f) end, "bags.bank.separateBags")
        addCheck(L["Sort when opening"], function() return GW.settings.bags.bank.autoSortOnOpen end,
                 function() GW.settings.bags.bank.autoSortOnOpen = not GW.settings.bags.bank.autoSortOnOpen end, "bags.bank.autoSortOnOpen")
        newEntries:Finish()
    end)

    -- return a callback that should be called when item size changes
    local changeItemSize = function()
        f:SetWidth(GW.settings.bags.bank.width)
        onBankFrameChangeSize(f, nil, nil, true)
        layoutItems(f)
        snapFrameSize(f)
    end
    return changeItemSize
end
GW.LoadBank = LoadBank
