---@class GW2
local GW = select(2, ...)
local L = GW.L

local iconString = "|T%s:14:14:0:0:64:64:4:60:4:60|t "
local REAGENT_BAG = Enum.BagIndex and Enum.BagIndex.ReagentBag

-- quivers, soul bags, reagent bags, ...: their slots are no free bag space
local function IsSpecialBag(bagID, bagFamily)
    return (bagFamily or 0) ~= 0 or bagID == REAGENT_BAG
end

local function GetFreeBagSlots()
    local free = 0
    for i = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
        local numFree, bagFamily = C_Container.GetContainerNumFreeSlots(i)
        if numFree and not IsSpecialBag(i, bagFamily) then
            free = free + numFree
        end
    end
    return free
end
GW.GetFreeBagSlots = GetFreeBagSlots

local function Bags_OnEnter(self)
    GameTooltip:ClearLines()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    -- get blizzard tooltip infos:
    GameTooltip_SetTitle(GameTooltip, self.tooltipText)
    if not self:IsEnabled() then
        if self.factionGroup == "Neutral" then
            GameTooltip:AddLine(FEATURE_NOT_AVAILBLE_PANDAREN, RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b, true)
        elseif self.minLevel then
            GameTooltip:AddLine(format(FEATURE_BECOMES_AVAILABLE_AT_LEVEL, self.minLevel), RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b, true)
        elseif self.disabledTooltip then
            local disabledTooltipText = GetValueOrCallFunction(self, "disabledTooltip")
            GameTooltip:AddLine(disabledTooltipText, RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b, true)
        end
    end
    GameTooltip:AddLine(" ")
    local label = GW.Colors.TextColors.LightHeader
    GameTooltip:AddDoubleLine(L["Free Slots"], GetFreeBagSlots(), label.r, label.g, label.b, 1, 1, 1)
    GameTooltip:AddLine(" ")

    for i = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
        local bagName = C_Container.GetBagName(i)
        if bagName then
            local numSlots = C_Container.GetContainerNumSlots(i)
            local freeSlots, bagFamily = C_Container.GetContainerNumFreeSlots(i)
            local usedSlots = numSlots - freeSlots

            local r2, g2, b2 = GW.ColorGradient(usedSlots / numSlots, 0.1, 1, 0.1, 1, 1, 0.1, 1, 0.1, 0.1)
            local icon
            local color = {r = 1, g = 1, b = 1}

            if i > 0 then
                local slotId = C_Container.ContainerIDToInventoryID(i)
                color = GW.GetQualityColor(GetInventoryItemQuality("player", slotId) or 1)
                icon = GetInventoryItemTexture("player", slotId)
            end

            bagName = GW.settings.bags.bag.separateBags and strlen(GW.settings.bags.bag.headerNames[i]) > 0 and GW.settings.bags.bag.headerNames[i] or bagName
            local link = i > 0 and IsSpecialBag(i, bagFamily) and GetInventoryItemLink("player", C_Container.ContainerIDToInventoryID(i))
            if link then
                local subType = select(7, C_Item.GetItemInfo(link))
                if subType then
                    bagName = bagName .. " " .. GW.Colors.SkinColors.Disabled:WrapTextInColorCode("(" .. subType .. ")")
                end
            end

            GameTooltip:AddDoubleLine(format(iconString, icon or "Interface/Buttons/Button-Backpack-Up") .. bagName, format("%d/%d", usedSlots, numSlots), color.r or 1, color.g or 1, color.b or 1, r2, g2, b2)
        end
    end

    if GW.Retail then
        for i = 1, BackpackTokenFrame:GetMaxTokensWatched() do
            local info = C_CurrencyInfo.GetBackpackCurrencyInfo(i)
            if info then
                if i == 1 then
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(CURRENCY, GW.Colors.TextColors.LightHeader:GetRGB())
                end
                if info.quantity then
                    GameTooltip:AddDoubleLine(format(iconString, info.iconFileID) .. info.name, info.quantity, 1, 1, 1, 1, 1, 1)
                end
            end
        end
    end

    GameTooltip:Show()
end
GW.Bags_OnEnter = Bags_OnEnter
