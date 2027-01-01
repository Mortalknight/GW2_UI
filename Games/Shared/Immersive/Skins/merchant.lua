---@class GW2
local GW = select(2, ...)
local L = GW.L

local ROW_WIDTH, ROW_HEIGHT, ROWS = 318, 36, 10
local WHITE = "Interface/AddOns/GW2_UI/textures/uistuff/white.png"
local ITEM_BORDER = "Interface/AddOns/GW2_UI/textures/bag/bagitemborder.png"

-- repair and junk buttons: the modern clients have a full icon each, the classic ones a crop of the repair sheet
local REPAIR_BUTTONS = {
    { name = "MerchantRepairItemButton", classicCoords = { 0.04, 0.24, 0.06, 0.5 } },
    { name = "MerchantGuildBankRepairButton", classicCoords = { 0.6, 0.8, 0.06, 0.5 } },
    { name = "MerchantRepairAllButton" },
    { name = "MerchantSellAllJunkButton" },
}

local skinned = false
local isList
local columns = 1
local junkBackground
local skinnedSlots = {}

local function StyleItemIcon(icon)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
end

-- comparison tooltips need the place blizzard has calculated for them
local function AnchorTooltip(button)
    local first, second = unpack(GameTooltip.shoppingTooltips)
    if first:IsShown() or second:IsShown() then return end
    GameTooltip:SetAnchorType("ANCHOR_RIGHT", button:GetParent():GetRight() - button:GetRight(), 0)
end

-- blizzards button stays in charge, its click area covers the whole row
local function SkinRow(slot, button)
    slot:SetSize(ROW_WIDTH, ROW_HEIGHT)
    button:SetSize(30, 30)
    button:ClearAllPoints()
    button:SetPoint("LEFT", 6, 0)
    button:SetHitRectInsets(-6, 36 - ROW_WIDTH, -3, -3)
    button:SetFrameLevel(slot:GetFrameLevel() + 3)
    _G[button:GetName() .. "Stock"]:SetAlpha(0)

    if button.IconQuestTexture then
        button.IconQuestTexture:ClearAllPoints()
        button.IconQuestTexture:SetAllPoints()
    end

    slot.gwStripe = slot:CreateTexture(nil, "BACKGROUND")
    slot.gwStripe:SetAllPoints()
    slot.gwStripe:SetColorTexture(GW.Colors.SkinColors.ListStripe:GetRGBA())

    slot.gwHover = slot:CreateTexture(nil, "BACKGROUND", nil, 1)
    slot.gwHover:SetAllPoints()
    slot.gwHover:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
    slot.gwHover:SetVertexColor(GW.Colors.SkinColors.ListHover:GetRGBA())
    slot.gwHover:Hide()

    slot.gwQuality = slot:CreateTexture(nil, "ARTWORK")
    slot.gwQuality:SetTexture(WHITE)
    slot.gwQuality:SetPoint("LEFT")
    slot.gwQuality:SetSize(3, 30)

    slot.Name:SetDrawLayer("ARTWORK")
    slot.Name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    slot.gwDetails = slot:CreateFontString(nil, "ARTWORK")
    slot.gwDetails:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, nil, -1)
    for text, y in pairs({[slot.Name] = 7, [slot.gwDetails] = -7}) do
        text:ClearAllPoints()
        text:SetPoint("LEFT", button, "RIGHT", 8, y)
        text:SetHeight(14)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
    end

    _G[slot:GetName() .. "AltCurrencyFrame"]:SetFrameLevel(button:GetFrameLevel() + 1)
    button:HookScript("OnEnter", function()
        slot.gwHover:Show()
        AnchorTooltip(button)
    end)
    button:HookScript("OnLeave", function() slot.gwHover:Hide() end)
    button:HookScript("OnHide", function() slot.gwHover:Hide() end)
    hooksecurefunc(button, "UpdateTooltip", AnchorTooltip)
    -- the rows cover the space where a dragged item could be dropped to sell it
    button:SetScript("OnReceiveDrag", function() MerchantItemButton_OnClick(MerchantFrame, "LeftButton") end)
end

-- the extended vendor adds slots later, so this is safe to call again
local function SkinMerchantFrameItemButton(index)
    local slot = _G["MerchantItem" .. index]
    if skinnedSlots[slot] then return end
    skinnedSlots[slot] = true

    slot:GwStripTextures(true)
    if not isList then
        slot:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithSmallBorder, true, 6, 6)
        slot.backdrop:SetFrameLevel(slot:GetFrameLevel())
    end

    local button = _G["MerchantItem" .. index .. "ItemButton"]
    button:GwStripTextures()
    GW.HandleItemButtonCrop(button)
    button:GwStyleButton()
    button:SetPoint("TOPLEFT", slot, "TOPLEFT", 4, -4)
    StyleItemIcon(button.icon)

    button.IconBorder:SetTexture(ITEM_BORDER)
    button.IconBorder:SetAllPoints(button)
    GW.HandleIcon(button.icon, true, GW.BackdropTemplates.ColorableBorderOnly)
    GW.HandleIconBorder(button.IconBorder, button.icon.backdrop)
    if isList then
        SkinRow(slot, button)
    end
end
GW.SkinMerchantFrameItemButton = SkinMerchantFrameItemButton

local function GetNumItemSlots()
    return max(MERCHANT_ITEMS_PER_PAGE, BUYBACK_ITEMS_PER_PAGE)
end

-- prices sit next to the item; a second currency follows the gold price
local function PlacePrices()
    for index = 1, GetNumItemSlots() do
        local button = _G["MerchantItem" .. index .. "ItemButton"]
        local money = _G["MerchantItem" .. index .. "MoneyFrame"]
        local currency = _G["MerchantItem" .. index .. "AltCurrencyFrame"]

        money:ClearAllPoints()
        money:SetPoint("BOTTOMLEFT", button, "BOTTOMRIGHT", 5, -3)
        currency:ClearAllPoints()
        if button.price and button.extendedCost then
            currency:SetPoint("LEFT", money, "RIGHT", -8, 0)
        else
            currency:SetPoint("BOTTOMLEFT", button, "BOTTOMRIGHT", 5, -3)
        end
    end
end

-- the junk button sits between the two repair buttons; without guild repair Blizzard puts the label behind them
local function PlaceRepairButtons()
    -- only the classic clients label the repair buttons
    if MerchantRepairText then
        MerchantRepairText:ClearAllPoints()
        MerchantRepairText:SetPoint("BOTTOMLEFT", MerchantFrame, "BOTTOMLEFT", 14, 69)
    end
    MerchantRepairAllButton:ClearAllPoints()
    MerchantRepairAllButton:SetPoint("BOTTOMRIGHT", MerchantFrame, "BOTTOMLEFT", 90, MerchantRepairText and 32 or 36)
    MerchantRepairItemButton:ClearAllPoints()
    MerchantRepairItemButton:SetPoint("RIGHT", MerchantRepairAllButton, "LEFT", -5, 0)
    if MerchantSellAllJunkButton then
        MerchantSellAllJunkButton:ClearAllPoints()
        MerchantSellAllJunkButton:SetPoint("RIGHT", MerchantRepairAllButton, "LEFT", 123, 0)
        junkBackground:SetShown(not MerchantRepairAllButton:IsShown())
    end
end

-- item name and border in quality color, white without one
local function ColorByQuality(item, name, backdrop)
    local quality = item and C_Item.GetItemQualityByID(item)
    local r, g, b = GW.Colors.FallbackWhite:GetRGB()
    if quality then
        r, g, b = C_Item.GetItemQualityColor(quality)
    end
    backdrop:SetBackdropBorderColor(r, g, b)
    if name then
        name:SetTextColor(r, g, b)
    end
    return r, g, b
end

local function IsRed(text, color)
    return text and text ~= "" and color and color.r > 0.9 and color.g < 0.2 and color.b < 0.2
end

-- the first red line of the tooltip tells what the player lacks or that the item is known
local function GetRedText(index)
    if C_TooltipInfo and C_TooltipInfo.GetMerchantItem then
        local data = C_TooltipInfo.GetMerchantItem(index)
        for _, line in ipairs(data and data.lines or {}) do
            if IsRed(line.leftText, line.leftColor) then return line.leftText end
            if IsRed(line.rightText, line.rightColor) then return line.rightText end
        end
        return
    end

    local tooltip = GW.ScanTooltip
    tooltip:SetOwner(UIParent, "ANCHOR_NONE")
    tooltip:SetMerchantItem(index)
    for i = 2, tooltip:NumLines() do
        for _, side in ipairs({"Left", "Right"}) do
            local line = _G["GW2_UIScanTooltipText" .. side .. i]
            if line:IsShown() and IsRed(line:GetText(), CreateColor(line:GetTextColor())) then return line:GetText() end
        end
    end
end

local function CanUse(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(index)
        return info and info.isPurchasable and info.isUsable
    end
    local isPurchasable, isUsable = select(6, GetMerchantItemInfo(index))
    return isPurchasable and isUsable
end

local function GetItemDetails(link, numInStock)
    local details = {}
    if numInStock and numInStock >= 0 then
        tinsert(details, format(L["%d in stock"], numInStock))
    end
    if link and GW.IsItemEligibleForItemLevelDisplay(link) then
        tinsert(details, format(ITEM_LEVEL, C_Item.GetDetailedItemLevelInfo(link) or 0))
    end
    local subType = link and select(3, C_Item.GetItemInfoInstant(link))
    if subType and subType ~= "" then
        tinsert(details, subType)
    end
    return table.concat(details, ", ")
end

-- the price stands at the right edge, a second currency behind the gold
local function PlaceRowPrices(slot, tooExpensive)
    local money, currency = _G[slot:GetName() .. "MoneyFrame"], _G[slot:GetName() .. "AltCurrencyFrame"]
    local width = 0
    if currency:IsShown() then
        for i = 1, MAX_ITEM_COST do
            local cost = _G[currency:GetName() .. "Item" .. i]
            if cost:IsShown() then
                width = width + cost:GetWidth() + 4
                if tooExpensive then
                    cost.Text:SetTextColor(GW.Colors.SkinColors.Negative:GetRGB())
                end
            end
        end
    end
    SetMoneyFrameColor(money:GetName(), tooExpensive and "red" or nil)
    -- blizzards money frame has 13 pixels of free space on its right
    money:ClearAllPoints()
    money:SetPoint("RIGHT", 7 - width, 0)
    currency:ClearAllPoints()
    currency:SetPoint("LEFT", slot, "RIGHT", -2 - width, 0)

    local price = money:IsShown() and money or currency
    slot.Name:SetPoint("RIGHT", price, "LEFT", -6, 7)
    slot.gwDetails:SetPoint("RIGHT", price, "LEFT", -6, -7)
end

local function UpdateRow(slot, button, isBuyback)
    local index = button:GetID()
    local link = (isBuyback and GetBuybackItemLink or GetMerchantItemLink)(index)
    if link and not C_Item.GetItemInfo(link) then
        MerchantFrame_RegisterForQualityUpdates()
    end

    slot.gwQuality:SetVertexColor(ColorByQuality(link, slot.Name, button.icon.backdrop))
    local redText = not isBuyback and GetRedText(index)
    local isKnown = redText == ITEM_SPELL_KNOWN
    if redText and (isKnown or not CanUse(index)) then
        slot.gwDetails:SetText(redText)
        slot.gwDetails:SetTextColor((isKnown and GW.Colors.SkinColors.Disabled or GW.Colors.SkinColors.Negative):GetRGB())
    else
        slot.gwDetails:SetText(GetItemDetails(link, not isBuyback and button.numInStock))
        slot.gwDetails:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    end
    -- blizzard does not reset it for the buyback
    if isKnown or isBuyback then
        button.icon:SetDesaturated(isKnown)
    end
    if isKnown then
        slot.Name:SetTextColor(GW.Colors.SkinColors.Disabled:GetRGB())
        button.icon:SetVertexColor(GW.Colors.SkinColors.Disabled:GetRGB())
    end
    PlaceRowPrices(slot, not isBuyback and CanAffordMerchantItem(index) == false)
end

local function ResizeList()
    MerchantFrame:SetHeight(552)
    MerchantFrame:SetWidth(30 + columns * (ROW_WIDTH + 12))
end

-- ten rows below each other, the window gets as many columns as the merchant fills, up to the pages of the extended vendor
local function UpdateRows()
    local neededColumns = Clamp(ceil(GetMerchantNumItems() / ROWS), 1, MERCHANT_ITEMS_PER_PAGE / ROWS)
    if columns ~= neededColumns then
        columns = neededColumns
        ResizeList()
        UpdateUIPanelPositions(MerchantFrame)
    end

    local isBuyback = MerchantFrame.selectedTab == 2
    for i = 1, GetNumItemSlots() do
        local slot, button = _G["MerchantItem" .. i], _G["MerchantItem" .. i .. "ItemButton"]
        local column = min(floor((i - 1) / ROWS), columns - 1)
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", MerchantFrame, "TOPLEFT", 24 + column * (ROW_WIDTH + 12), -69 - (i - 1 - column * ROWS) * ROW_HEIGHT)
        slot:SetShown(i <= (isBuyback and BUYBACK_ITEMS_PER_PAGE or MERCHANT_ITEMS_PER_PAGE))

        local hasItem = slot:IsShown() and button:IsShown()
        slot.gwStripe:SetShown(hasItem and i % 2 == 1)
        slot.gwQuality:SetShown(hasItem)
        slot.gwDetails:SetShown(hasItem)
        if hasItem then
            UpdateRow(slot, button, isBuyback)
        end
    end
end

-- the classic merchant leaves names and borders uncolored
local function ColorItemsByQuality()
    local firstIndex = (MerchantFrame.page - 1) * MERCHANT_ITEMS_PER_PAGE
    for index = 1, isList and 0 or min(MERCHANT_ITEMS_PER_PAGE, GetMerchantNumItems() - firstIndex) do
        local button = _G["MerchantItem" .. index .. "ItemButton"]
        ColorByQuality(button.link, _G["MerchantItem" .. index .. "Name"], button.icon.backdrop)
    end

    local buybackName = GetBuybackItemInfo(GetNumBuybackItems())
    ColorByQuality(buybackName, buybackName and MerchantBuyBackItemName, MerchantBuyBackItemItemButtonIconTexture.backdrop)
end

local function OnMerchantInfoUpdate()
    GW.SetHeaderPortrait(MerchantFrame.gwHeader, "NPC")
    if not GW.isModern then
        ColorItemsByQuality()
    end
    if isList then
        UpdateRows()
    else
        PlacePrices()
    end
end

local function SkinHeader()
    -- the classic clients write the merchant name into their own font string, not into the frame title
    local title = GW.isModern and MerchantFrame:GetTitleText() or MerchantNameText

    GW.CreateFrameHeaderWithBody(MerchantFrame, title, "Interface/AddOns/GW2_UI/textures/character/macro-window-icon.png", { MerchantFrameInset, MerchantMoneyInset }, nil, false, true)
    local icon = MerchantFrame.gwHeader.windowIcon
    icon:SetSize(48, 48)
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", MerchantFrame.gwHeader, "BOTTOMLEFT", 30, 19)
    title:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.BigHeader, nil, 2)
end

local function SkinBuyback()
    MerchantBuyBackItem:ClearAllPoints()
    if isList then
        MerchantBuyBackItem:SetPoint("TOPLEFT", MerchantFrame, "BOTTOMLEFT", 189, 73)
    else
        MerchantBuyBackItem:SetPoint("TOPLEFT", MerchantItem10, "BOTTOMLEFT", 0, -50)
    end
    MerchantBuyBackItem:GwStripTextures(true)
    local detailsBackground = GW.CreateDetailsBackgroundTexture(MerchantBuyBackItem)
    detailsBackground:SetPoint("TOPLEFT", -6, 6)
    detailsBackground:SetPoint("BOTTOMLEFT", -6, -6)
    detailsBackground:SetPoint("RIGHT", MerchantItem10, "RIGHT", 6, 0)

    local button = MerchantBuyBackItemItemButton
    button:GwStripTextures()
    GW.HandleItemButtonCrop(button)
    button:GwStyleButton()
    local frameSize = button:GetWidth() > 40 and 2 or 1
    local frame = CreateFrame("Frame", nil, button, "GwActionButtonBackdropTmpl")
    frame:SetPoint("TOPLEFT", -frameSize, frameSize)
    frame:SetPoint("BOTTOMRIGHT", frameSize, -frameSize)
    frame:SetFrameLevel(MerchantBuyBackItem:GetFrameLevel() + 1)
    button:SetFrameLevel(frame:GetFrameLevel() + 1)
    button.gwBackdrop = frame
    if UndoFrame then
        UndoFrame.Arrow:SetPoint("CENTER", button, "CENTER")
    end

    -- Blizzard resets the border texture along with its quality color
    button.IconBorder:SetTexture(ITEM_BORDER)
    button.IconBorder:SetAllPoints(button)
    hooksecurefunc(button.IconBorder, "SetVertexColor", function(border) border:SetTexture(ITEM_BORDER) end)

    StyleItemIcon(MerchantBuyBackItemItemButtonIconTexture)
    if not GW.isModern then
        GW.HandleIcon(MerchantBuyBackItemItemButtonIconTexture, true, GW.BackdropTemplates.ColorableBorderOnly)
        GW.HandleIconBorder(button.IconBorder, MerchantBuyBackItemItemButtonIconTexture.backdrop)
    end
end

-- reaches from the first button to the buyback slot
local function CreateButtonBackground(parent, firstButton)
    local background = CreateFrame("Frame", nil, parent)
    background:SetFrameLevel(MerchantBuyBackItem:GetFrameLevel())
    background:SetPoint("TOP", MerchantBuyBackItem, "TOP", 0, 6)
    background:SetPoint("BOTTOM", MerchantBuyBackItem, "BOTTOM", 0, -6)
    background:SetPoint("LEFT", firstButton, "LEFT", -6, 0)
    background:SetPoint("RIGHT", MerchantBuyBackItem, "LEFT", -6, 0)
    GW.CreateDetailsBackgroundTexture(background):SetAllPoints()
    return background
end

local function SkinButtons()
    for _, info in ipairs(REPAIR_BUTTONS) do
        local button = _G[info.name]
        if button then
            button:GwSkinButton(false, false, true)
            button:GetRegions():GwSetInside()
            button:SetFrameLevel(MerchantBuyBackItem:GetFrameLevel() + 1)
            if button.Icon then
                button.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            elseif info.classicCoords then
                button:GetRegions():SetTexCoord(unpack(info.classicCoords))
            end
        end
    end
    -- the classic repair all icon is a rotated quarter of the repair sheet
    if not MerchantRepairAllButton.Icon then
        MerchantRepairAllIcon:SetTexCoord(0.34, 0.1, 0.34, 0.535, 0.535, 0.1, 0.535, 0.535)
    end
    MerchantGuildBankRepairButton:SetPoint("LEFT", MerchantRepairAllButton, "RIGHT", 5, 0)

    local repairBackground = CreateButtonBackground(MerchantRepairAllButton, MerchantRepairItemButton)
    if MerchantSellAllJunkButton then
        junkBackground = CreateButtonBackground(MerchantSellAllJunkButton, MerchantSellAllJunkButton)
    end
    if MerchantRepairText then
        MerchantRepairText:SetParent(repairBackground)
    end

    for _, button in ipairs({ MerchantNextPageButton, MerchantPrevPageButton }) do
        GW.HandleNextPrevButton(button, nil, true)
        for _, region in ipairs({ button:GetRegions() }) do
            if region:GetObjectType() == "FontString" then
                region:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
                break
            end
        end
    end
    MerchantPageText:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
    MerchantNextPageButton:ClearAllPoints()
    MerchantNextPageButton:SetPoint("LEFT", MerchantPageText, "RIGHT", 100, 4)

    MerchantFrameCloseButton:GwSkinButton(true)
    MerchantFrameCloseButton:SetSize(20, 20)
    MerchantFrameCloseButton:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -10, -2)
end

local function SkinTabs()
    local previous
    for _, tab in ipairs({ MerchantFrameTab1, MerchantFrameTab2 }) do
        GW.HandleTabs(tab)
        tab:SetSize(80, 24)
        tab:ClearAllPoints()
        if previous then
            tab:SetPoint("LEFT", previous, "RIGHT", 0, 0)
        else
            tab:SetPoint("TOPLEFT", MerchantFrame, "BOTTOMLEFT", 0, 0)
        end
        previous = tab
    end
end

local function LoadMerchantFrameSkin()
    -- also runs after a profile switch, the skin can not be undone anyway
    if skinned or not GW.settings.skins.merchant.enabled then return end
    skinned = true
    isList = not GW.HasVendorAddon()

    for _, region in ipairs({ MerchantMoneyBg, MerchantMoneyInset, MerchantFrame }) do
        region:GwStripTextures()
    end
    MerchantFrame.NineSlice:Hide()
    MerchantFrame.TopTileStreaks:Hide()
    MerchantFrameInset.NineSlice:Hide()
    MerchantFramePortrait:Hide()
    if MerchantExtraCurrencyInset then
        MerchantExtraCurrencyInset:GwStripTextures()
        MerchantExtraCurrencyBg:GwStripTextures()
    end
    if MerchantFrame.FilterDropdown then
        MerchantFrame.FilterDropdown:GwHandleDropDownBox()
    end

    SkinHeader()
    -- the background follows the width the extended vendor sets
    hooksecurefunc(MerchantFrame, "SetWidth", function()
        local width, height = MerchantFrame:GetSize()
        MerchantFrame.tex:SetSize(width + 50, height + 50)
    end)
    if isList then
        local blizzardWidth = Round(MerchantFrame:GetWidth())
        ResizeList()
        -- an addon with an own tab restores blizzards size when it is left
        hooksecurefunc(MerchantFrame, "SetSize", function(_, width)
            if Round(width) == blizzardWidth then
                ResizeList()
            end
        end)
    else
        MerchantItem1:SetPoint("TOPLEFT", MerchantFrame, "TOPLEFT", 24, -69)
        MerchantFrame:SetWidth(360)
    end

    for index = 1, GetNumItemSlots() do
        SkinMerchantFrameItemButton(index)
    end
    SkinBuyback()
    SkinButtons()
    SkinTabs()

    hooksecurefunc("MerchantFrame_UpdateMerchantInfo", OnMerchantInfoUpdate)
    if isList then
        hooksecurefunc("MerchantFrame_UpdateBuybackInfo", UpdateRows)
        hooksecurefunc("MerchantFrame_UpdateItemQualityBorders", UpdateRows)
    end
    hooksecurefunc("MerchantFrame_UpdateRepairButtons", PlaceRepairButtons)
end
GW.LoadMerchantFrameSkin = LoadMerchantFrameSkin
