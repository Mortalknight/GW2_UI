---@class GW2
local GW = select(2, ...)
local L = GW.L

local function LootAll()
    for slot = GetNumLootItems(), 1, -1 do
        LootSlot(slot)
    end
end

-- the same quest icon as in the bags
function GW.StyleLootQuestIcon(icon, item)
    icon:SetTexture("Interface/AddOns/GW2_UI/textures/icons/icon-quest.png")
    icon:SetVertexColor(GW.Colors.SkinColors.QuestGold:GetRGB())
    icon:SetSize(25, 25)
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", item, "TOPLEFT", -7, 1)
end

function GW.CreateLootAllButton()
    local button = CreateFrame("Button", nil, LootFrame, "GwStandardButton")
    button:SetPoint("TOPLEFT", LootFrame, "BOTTOMLEFT", 0, -4)
    button:SetPoint("TOPRIGHT", LootFrame, "BOTTOMRIGHT", 0, -4)
    button:SetText(L["Take all"])
    button:SetScript("OnClick", LootAll)
    -- the master looter window needs the item that was clicked
    LootFrame:HookScript("OnShow", function()
        button:SetShown(C_PartyInfo.GetLootMethod() ~= Enum.LootMethod.Masterlooter)
    end)
end
