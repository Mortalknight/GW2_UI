---@class GW2
local GW = select(2, ...)

local ROW_HEIGHT = 22
local WINNER_HEIGHT = 30
-- the place of each value in the returns of GetBattlefieldScore
local VALUES = {killingBlows = 2, honorableKills = 3, deaths = 4, honorGained = 5, damageDone = 11, healingDone = 12}
local rows = {}
local best = {}

local function GetScore(index, isArena)
    local score = {GetBattlefieldScore(index)}
    local values = {}
    for key, position in pairs(VALUES) do
        values[key] = score[position]
    end
    for i = 1, GetNumBattlefieldStats() do
        values[i] = GetBattlefieldStatData(index, i)
    end
    -- arenas show the rating there
    if isArena then
        values.honorGained = nil
    end
    return values, score[1], score[6], score[10]
end

local function UpdateRows()
    local isArena = IsActiveBattlefieldArena()
    wipe(best)
    for i = 1, GetNumBattlefieldScores() do
        for key, value in pairs(GetScore(i, isArena)) do
            best[key] = max(best[key] or 0, value)
        end
    end
    best.deaths = nil

    for i, row in ipairs(rows) do
        if row:IsShown() then
            local values, name, faction, classToken = GetScore(row.index, isArena)
            local r, g, b = row.factionLeft:GetVertexColor()
            if not isArena then
                r, g, b = GW.Colors.FactionColors[faction == 1 and "Alliance" or "Horde"]:GetRGB()
            end
            GW.UpdateScoreRow(row, name == GW.myname, i % 2 == 0, r, g, b)
            if classToken then
                row.name.text:SetVertexColor(GW.GWGetClassColor(classToken, true):GetRGB())
            end
            for key, text in pairs(row.gwTexts) do
                GW.ColorScoreValue(text, values[key], best[key])
            end
        end
    end
end

-- each value hangs on the one above it
local function UpdateSpacing()
    for i = 2, #rows do
        for _, text in pairs(rows[i].gwTexts) do
            local point, relativeTo, relativePoint, x = text:GetPoint()
            text:SetPoint(point, relativeTo, relativePoint, x, -ROW_HEIGHT)
        end
    end
end

local function SkinRow(row)
    row:GwStripTextures()
    row:SetHeight(ROW_HEIGHT)
    local previous = rows[#rows]
    if previous then
        row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT")
        row:SetPoint("TOPRIGHT", previous, "BOTTOMRIGHT")
    end

    local icon = row.class or row.rankButton
    icon:SetPoint("LEFT", 5, 0)
    row.name:SetPoint("LEFT", 24, 0)
    row.name.text:ClearAllPoints()
    row.name.text:SetPoint("LEFT")
    row.name.text:SetPoint("RIGHT")

    row.gwTexts = {team = row.team, matchmakingRating = row.matchmakingRating}
    for key in pairs(VALUES) do
        row.gwTexts[key] = row[key]
    end
    for i = 1, 7 do
        row.gwTexts[i] = _G[row:GetName() .. "Column" .. i .. "Text"]
    end
    tinsert(rows, row)
end

local function SkinTabs(frame)
    local previous
    for i = 1, 3 do
        local tab = _G["WorldStateScoreFrameTab" .. i]
        GW.HandleTabs(tab)
        tab:SetHeight(24)
        tab.selectedTextY, tab.deselectedTextY = 0, 0
        if previous then
            tab:SetPoint("LEFT", previous, "RIGHT")
        else
            tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 10, 75)
        end
        previous = tab
    end
end

-- /run WorldStateScoreFrame:Show()
local function LoadWorldStateScoreSkin()
    if not GW.settings.skins.pvpMatch.enabled then return end

    local frame = WorldStateScoreFrame
    GW.SkinClassicListWindow(frame, WorldStateScoreFrameLabel, "Interface/AddOns/GW2_UI/textures/character/statistics-window-icon.png", WorldStateScoreFrameCloseButton, 111)
    GW.WhitenFontStrings(frame)
    SkinTabs(frame)
    while _G["WorldStateScoreButton" .. #rows + 1] do
        SkinRow(_G["WorldStateScoreButton" .. #rows + 1])
    end
    frame:SetHeight(230 + #rows * ROW_HEIGHT)

    local nameTitle = _G.WorldStateScoreFrameNameText
    nameTitle:ClearAllPoints()
    nameTitle:SetPoint("LEFT", rows[1], "LEFT", 24, 30)
    WorldStateScoreFrameLeaveButton:GwSkinButton(false, true)
    WorldStateScoreFrameLeaveButton:SetPoint("BOTTOM", -50, 81)
    WorldStateScoreFrameTimerLabel:SetPoint("BOTTOMLEFT", 20, 86)

    local scrollFrame = WorldStateScoreScrollFrame
    scrollFrame:GwStripTextures()
    _G.WorldStateScoreScrollFrameScrollBar:GwSkinScrollBar()
    scrollFrame:GwSkinScrollFrame()
    scrollFrame:ClearAllPoints()
    scrollFrame:SetPoint("TOPLEFT", rows[1])
    scrollFrame:SetPoint("BOTTOMRIGHT", rows[#rows])

    local winner = WorldStateScoreWinnerFrame
    winner:GwStripTextures()
    winner:SetHeight(WINNER_HEIGHT)
    winner:SetPoint("TOPLEFT", 17, -44)
    winner:SetPoint("TOPRIGHT", -120, -44)
    _G.WorldStateScoreWinnerFrameText:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.BigHeader)

    local firstTitle = WorldStateScoreFrameClass or WorldStateScoreFrameName
    local _, _, _, titleX, titleY = firstTitle:GetPoint()
    hooksecurefunc("WorldStateScoreFrame_Resize", UpdateSpacing)
    hooksecurefunc("WorldStateScoreFrame_Update", function()
        local offset = winner:IsShown() and WINNER_HEIGHT or 0
        firstTitle:SetPoint("TOPLEFT", titleX, titleY - offset)
        rows[1]:SetPoint("TOPLEFT", 17, -75 - offset)
        rows[1]:SetPoint("TOPRIGHT", scrollFrame:IsShown() and -146 or -120, -75 - offset)
        UpdateRows()
    end)
end
GW.LoadWorldStateScoreSkin = LoadWorldStateScoreSkin
