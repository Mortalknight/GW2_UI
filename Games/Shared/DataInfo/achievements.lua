---@class GW2
local GW = select(2, ...)

-- achievement micro button: player and guild achievement points (retail, mists and wrath)
local function Achievements_OnEnter(self)
    if not GetTotalAchievementPoints or not GW.EnsureMicroMenuTooltip(self) then return end

    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(ACHIEVEMENT_POINTS or ACHIEVEMENTS, BreakUpLargeNumbers(GetTotalAchievementPoints() or 0), 0.8, 0.8, 0.8, 1, 1, 1)
    if (GW.Retail or GW.Mists) and IsInGuild() then
        GameTooltip:AddDoubleLine(GUILD_ACHIEVEMENTS or GUILD, BreakUpLargeNumbers(GetTotalAchievementPoints(true) or 0), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    GameTooltip:Show()
end
GW.Achievements_OnEnter = Achievements_OnEnter

-- legacy micro button (forever): unspent points and the points spent in each tree
local function GetLegacyPoints()
    local treeID = Constants.LegacyConsts.LEGACY_TREE_PROFESSIONS_ID
    local configID = C_Traits.GetConfigIDByTreeID(treeID)
    local currencies = configID and C_Traits.GetTreeCurrencyInfo(configID, treeID, false)
    return currencies and currencies[1] and currencies[1].quantity or 0
end
GW.GetLegacyPoints = GetLegacyPoints

local function Legacy_OnEnter(self)
    if not self:IsEnabled() or not GW.EnsureMicroMenuTooltip(self) then return end
    local consts = Constants.LegacyConsts
    local trees = {
        {consts.LEGACY_TREE_PROFESSIONS_ID, "UI-Legacy-Tree-Professions", LEGACY_TREE_PROFESSIONS},
        {consts.LEGACY_TREE_ADVENTURE_ID, "UI-Legacy-Tree-Adventure", LEGACY_TREE_ADVENTURE},
        {consts.LEGACY_TREE_PROGRESSION_ID, "UI-Legacy-Tree-Progression", LEGACY_TREE_PROGRESSION},
    }

    GameTooltip:AddLine(" ")
    for index, tree in ipairs(trees) do
        local configID = C_Traits.GetConfigIDByTreeID(tree[1])
        local currencies = configID and C_Traits.GetTreeCurrencyInfo(configID, tree[1], false)
        local info = currencies and currencies[1]
        if info then
            if index == 1 then
                GameTooltip:AddLine(LEGACY_POINTS_AVAILABLE:format(LEGACY_POINTS_AMOUNT:format(info.quantity)), 1, 1, 1)
            end
            GameTooltip:AddDoubleLine(CreateAtlasMarkup(tree[2], 16, 16) .. " " .. tree[3], info.spentInTree, 0.8, 0.8, 0.8, 1, 1, 1)
        end
    end
    GameTooltip:Show()
end
GW.Legacy_OnEnter = Legacy_OnEnter
