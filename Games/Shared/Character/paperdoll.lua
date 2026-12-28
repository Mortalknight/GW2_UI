---@class GW2
local GW = select(2, ...)
local L = GW.L

local modelPositions = {
    Human = {0.4, 0, -0.05},
    Worgen = {0.1, 0, -0.1},
    Tauren = {0.6, 0, 0},
    HighmountainTauren = {0.6, 0, 0},
    BloodElf = {0.5, 0, 0},
    VoidElf = {0.5, 0, 0},
    Draenei = {0.3, 0, -0.15},
    LightforgedDraenei = {0.3, 0, -0.15},
    NightElf = {0.3, 0, -0.15},
    Nightborne = {0.3, 0, -0.15},
    Pandaren = {0.3, 0, -0.15},
    KulTiran = {0.3, 0, -0.15},
    Goblin = {0.2, 0, -0.05},
    Vulpera = {0.2, 0, -0.05},
    Troll = {0.2, 0, -0.05},
    ZandalariTroll = {0.2, 0, -0.05},
    Scourge = {0.2, 0, -0.05},
    Dwarf = {0.3, 0, 0},
    DarkIronDwarf = {0.3, 0, 0},
    Gnome = {0.2, 0, -0.05},
    Mechagnome = {0.2, 0, -0.05},
    Orc = {0.1, 0, -0.15},
    MagharOrc = {0.1, 0, -0.15},
    Dracthyr = {0.1, 0, -0.15},
}

local function EquipCursorItem()
    if InCombatLockdown() then return end
    local cursorItem = C_Cursor.GetCursorItem()
    if cursorItem and cursorItem.bagID and cursorItem.slotIndex then
        local itemID = C_Container.GetContainerItemID(cursorItem.bagID, cursorItem.slotIndex)
        if itemID then
            if C_Item.IsEquippableItem(itemID) and not  C_Item.IsEquippedItem(itemID) then
                C_Timer.After(1.1, function() C_Item.EquipItemByName(itemID) end)
            end
        end
        ClearCursor()
    end
end

-- forever draws the model as if our window had no scale, the camera moves back by the window scale
function GW.UpdatePaperDollModelScale(model)
    if GW.Forever and GwCharacterWindow then
        model:SetCamDistanceScale(1 / GwCharacterWindow:GetScale())
    end
end

function GW.SetPaperDollModelPosition(model)
    model:SetUnit("player")
    model:SetPosition(0.8, 0, 0)

    local pos = modelPositions[GW.myrace]
    if pos then
        model:SetPosition(unpack(pos))
    else
        model:SetPosition(0.8, 0, 0) -- fallback
    end

    model:SetRotation(-0.15)
    Model_OnLoad(model, 4, 0, -0.1, CharacterModelFrame_OnMouseUp)

    model:SetScript("OnReceiveDrag", EquipCursorItem)
    model:HookScript("OnMouseDown", EquipCursorItem)
    GW.UpdatePaperDollModelScale(model)
end

local function ItemLevel_OnEnter(self)
    local average, _, pvp, averageLocal, equippedLocal, pvpLocal = GW.GetPlayerItemLevel()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(STAT_AVERAGE_ITEM_LEVEL, 1, 1, 1)
    GameTooltip:AddDoubleLine(CURRENTLY_EQUIPPED, equippedLocal, nil, nil, nil, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["With your bags"], averageLocal, nil, nil, nil, 1, 1, 1)
    if pvp ~= average then
        GameTooltip:AddLine(STAT_AVERAGE_PVP_ITEM_LEVEL:gsub("%%d", "%%s"):format(pvpLocal))
    end
    GameTooltip:Show()
end

-- the equipped item level, the best possible one only if it is at least a whole level higher
function GW.UpdatePaperDollItemLevel(dressingRoom)
    local average, equipped = GW.GetPlayerItemLevel()
    average, equipped = math.floor(average), math.floor(equipped)
    dressingRoom.itemLevel:SetText(equipped)
    dressingRoom.bestItemLevel:SetText(average > equipped and "/ " .. average or "")
end

function GW.SetupPaperDollItemLevel(dressingRoom)
    local itemLevel, hover = dressingRoom.itemLevel, dressingRoom.itemLevelFrame
    itemLevel:ClearAllPoints()
    itemLevel:SetSize(0, 0)
    itemLevel:SetPoint("BOTTOMLEFT", dressingRoom.classIcon, "RIGHT", 10, -6)

    dressingRoom.bestItemLevel = dressingRoom:CreateFontString(nil, "OVERLAY")
    dressingRoom.bestItemLevel:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
    dressingRoom.bestItemLevel:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    dressingRoom.bestItemLevel:SetPoint("BOTTOMLEFT", itemLevel, "BOTTOMRIGHT", 5, 3)

    local label = dressingRoom:CreateFontString(nil, "OVERLAY")
    label:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    label:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    label:SetPoint("TOPLEFT", itemLevel, "BOTTOMLEFT")
    label:SetText(STAT_AVERAGE_ITEM_LEVEL)

    hover:SetSize(125, 40)
    hover:SetScript("OnEnter", ItemLevel_OnEnter)
    hover:SetScript("OnLeave", GameTooltip_Hide)
end
