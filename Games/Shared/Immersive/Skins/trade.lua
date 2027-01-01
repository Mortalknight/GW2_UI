---@class GW2
local GW = select(2, ...)
local L = GW.L

-- blizzards buttons stay in charge, only their place and look change; the gold input is a forbidden frame,
-- it keeps blizzards look and place and the rest is built around it
local HIDDEN_ART = {"TradeFramePlayerPortrait", "TradeFrameRecipientPortrait", "TradeRecipientPortraitFrame", "TradeRecipientMoneyBg"}
local COLUMN_WIDTH, ROW_HEIGHT = 264, 36
local LEFT, MONEY_Y, ITEMS_Y, ENCHANT_Y = 6, -58, -88, -328

-- what the partner has offered in each slot and what was there before the last change
local offers, changedOffers = {}, {}

local function GetPreviousOffer(id, itemID, count)
    local offer = offers[id]
    if itemID == 0 then return offer end
    if offer and (offer.itemID ~= itemID or offer.count ~= count) then
        changedOffers[id] = offer
    end
    offers[id] = {itemID = itemID, count = count}
    return changedOffers[id]
end

local function UpdateRow(slot, name, count, itemID, link, enchantment, previousOffer)
    local id, hasItem = slot:GetID(), itemID > 0
    local details, detailsColor, stripeColor, stripeAlpha = "", GW.Colors.SkinColors.SubText, GW.Colors.SkinColors.ListStripe, nil
    if hasItem then
        local nameText = _G[slot:GetName() .. "Name"]
        slot.gwQuality:SetVertexColor(GW.ColorByQuality(link, nameText, _G[slot:GetName() .. "ItemButtonIconTexture"].backdrop))
        if id == TRADE_ENCHANT_SLOT then
            nameText:SetText(name)
            details = enchantment or TRADEFRAME_NOT_MODIFIED_TEXT
            detailsColor = enchantment and GW.Colors.SkinColors.Positive or detailsColor
        else
            details = GW.GetItemRowDetails(link, count > 1 and "x" .. count or nil)
        end
    end
    if previousOffer then
        local previousName = C_Item.GetItemNameByID(previousOffer.itemID) or UNKNOWN
        details = format(L["Before: %s"], previousOffer.count > 1 and previousName .. " x" .. previousOffer.count or previousName)
        detailsColor, stripeColor, stripeAlpha = GW.Colors.SkinColors.TalentGold, GW.Colors.SkinColors.TalentGold, 0.25
    end

    local r, g, b, a = stripeColor:GetRGBA()
    slot.gwStripe:SetColorTexture(r, g, b, stripeAlpha or a)
    slot.gwStripe:SetShown(previousOffer ~= nil or id % 2 == 1)
    slot.gwQuality:SetShown(hasItem)
    -- a click beside the icon of an empty row has to reach the window, it adds the item or gold on the cursor
    GW.SetItemRowClickArea(_G[slot:GetName() .. "ItemButton"], hasItem)
    slot.gwDetails:SetText(details)
    slot.gwDetails:SetTextColor(detailsColor:GetRGB())
end

local function UpdatePlayerRow(id)
    local name, _, count, _, enchantment, _, _, itemID = GetTradePlayerItemInfo(id)
    UpdateRow(_G["TradePlayerItem" .. id], name, count, itemID, GetTradePlayerItemLink(id), enchantment)
end

local function UpdateTargetRow(id)
    local name, _, count, _, _, enchantment, itemID = GetTradeTargetItemInfo(id)
    UpdateRow(_G["TradeRecipientItem" .. id], name, count, itemID, GetTradeTargetItemLink(id), enchantment, GetPreviousOffer(id, itemID, count))
end

local function SkinTradeItem(slot)
    local button = _G[slot:GetName() .. "ItemButton"]
    local icon = _G[slot:GetName() .. "ItemButtonIconTexture"]
    slot:GwStripTextures()
    button:GwStripTextures()
    button:GwStyleButton()
    icon:GwSetInside(button)
    GW.HandleIcon(icon, true, GW.BackdropTemplates.ColorableBorderOnly)
    GW.HandleIconBorder(button.IconBorder, icon.backdrop, GW.Colors.SkinColors.IconBorder)
    GW.SkinItemRow(slot, button, _G[slot:GetName() .. "Name"])
    button.Alert:SetSize(52, 52)
end

local function SkinSide(side, moneyInset, x)
    local function Place(frame, y, height)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", TradeFrame, "TOPLEFT", x, y)
        frame:SetSize(COLUMN_WIDTH, height)
    end

    local itemsInset, enchantInset = _G["Trade" .. side .. "ItemsInset"], _G["Trade" .. side .. "EnchantInset"]
    Place(moneyInset, MONEY_Y, 24)
    Place(itemsInset, ITEMS_Y, MAX_TRADABLE_ITEMS * ROW_HEIGHT)
    Place(enchantInset, ENCHANT_Y, ROW_HEIGHT)
    for _, inset in ipairs({moneyInset, itemsInset, enchantInset}) do
        inset:GwStripTextures()
        if inset.NineSlice then
            inset.NineSlice:Hide()
        end
        GW.AddDetailsBackground(inset)
    end

    for i = 1, MAX_TRADE_ITEMS do
        local slot = _G["Trade" .. side .. "Item" .. i]
        Place(slot, i == TRADE_ENCHANT_SLOT and ENCHANT_Y or ITEMS_Y - (i - 1) * ROW_HEIGHT, ROW_HEIGHT)
        SkinTradeItem(slot)
    end
    local enchantText = _G["TradeFrame" .. side .. "EnchantText"]
    enchantText:ClearAllPoints()
    enchantText:SetPoint("BOTTOMLEFT", enchantInset, "TOPLEFT", 2, 4)

    -- the green glow when a side accepted
    local highlight, enchantHighlight = _G["TradeHighlight" .. side], _G["TradeHighlight" .. side .. "Enchant"]
    highlight:SetAllPoints(itemsInset)
    enchantHighlight:SetAllPoints(enchantInset)
    local r, g, b = GW.Colors.SkinColors.Positive:GetRGB()
    for _, frame in ipairs({highlight, enchantHighlight}) do
        for _, part in ipairs({"Top", "Middle", "Bottom"}) do
            local texture = _G[frame:GetName() .. part]
            texture:SetColorTexture(r, g, b, 0.2)
            texture:SetWidth(COLUMN_WIDTH)
        end
    end

    -- the names sit in the header by default, they move above their money row
    local nameText = _G["TradeFrame" .. side .. "NameText"]
    local status = nameText:GetParent():CreateFontString(nil, "ARTWORK")
    status:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    status:SetPoint("BOTTOMRIGHT", moneyInset, "TOPRIGHT", -4, 6)
    local function UpdateStatus()
        status:SetText(highlight:IsShown() and CALENDAR_STATUS_ACCEPTED or PENDING_INVITE)
        status:SetTextColor((highlight:IsShown() and GW.Colors.SkinColors.Positive or GW.Colors.SkinColors.SubText):GetRGB())
    end
    highlight:HookScript("OnShow", UpdateStatus)
    highlight:HookScript("OnHide", UpdateStatus)
    nameText:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    nameText:SetJustifyH("LEFT")
    nameText:ClearAllPoints()
    nameText:SetPoint("BOTTOMLEFT", moneyInset, "TOPLEFT", 2, 6)
    nameText:SetPoint("RIGHT", status, "LEFT", -6, 0)
end

local function ApplyTradeSkin()
    TradeFrame:GwStripTextures()
    TradeFrame:SetSize(2 * (LEFT + COLUMN_WIDTH) + 12, 400)
    GW.HandlePortraitFrameArt(TradeFrame)
    if TradeFrame.RecipientOverlay then
        TradeFrame.RecipientOverlay:GwStripTextures()
        TradeFrame.RecipientOverlay.portrait:SetAlpha(0)
    end
    for _, name in ipairs(HIDDEN_ART) do
        if _G[name] then
            _G[name]:SetAlpha(0)
        end
    end

    GW.SkinSmallWindow(TradeFrame, TRADE, nil, TradeFrame.CloseButton or TradeFrameCloseButton)
    -- our own portrait in the header, the partner is named above their column
    local icon = TradeFrame.gwHeader.windowIcon
    icon:SetSize(48, 48)
    TradeFrame:HookScript("OnShow", function()
        SetPortraitTexture(icon, "player")
        wipe(offers)
        wipe(changedOffers)
    end)

    SkinSide("Player", TradePlayerInputMoneyInset, LEFT)
    SkinSide("Recipient", TradeRecipientMoneyInset, LEFT + COLUMN_WIDTH + 12)
    hooksecurefunc("TradeFrame_UpdatePlayerItem", UpdatePlayerRow)
    hooksecurefunc("TradeFrame_UpdateTargetItem", UpdateTargetRow)

    local warning = TradeFrame:CreateFontString(nil, "ARTWORK")
    warning:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    warning:SetTextColor(GW.Colors.SkinColors.TalentGold:GetRGB())
    warning:SetPoint("BOTTOMLEFT", LEFT + 2, 10)
    warning:SetText(L["The offer has changed"])
    warning:Hide()
    hooksecurefunc("TradeFrame_UpdateWarnings", function() warning:SetShown(TradeFrameTradeButton.warningTooltip ~= nil) end)

    TradeFrameTradeButton:GwSkinButton(false, true)
    TradeFrameCancelButton:GwSkinButton(false, true)
    -- blizzard gives the cancel button its own button text, the template text is not the one shown
    TradeFrameCancelButton:GetFontString():SetTextColor(GW.Colors.Fallback:GetRGB())
    TradeFrameCancelButton:GetFontString():SetShadowOffset(0, 0)
end

local function LoadTradeSkin()
    if not GW.settings.skins.trade.enabled then return end
    GW.RegisterLoadHook(ApplyTradeSkin, "Blizzard_UIPanels_Game", TradeFrame)
end
GW.LoadTradeSkin = LoadTradeSkin
