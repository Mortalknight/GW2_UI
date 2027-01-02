---@class GW2
local GW = select(2, ...)

local RANKED_VALUES = {"killingBlows", "honorableKills", "damageDone", "healingDone", "honorGained"}
local best = {}

-- the values are secret until the match is over
local function UpdateBestValues()
    wipe(best)
    for i = 1, GetNumBattlefieldScores() do
        local info = C_PvP.GetScoreInfo(i)
        if not info or GW.IsSecretValue(info.killingBlows) then return end
        for _, key in ipairs(RANKED_VALUES) do
            best[key] = max(best[key] or 0, info[key])
        end
        for _, stat in ipairs(info.stats) do
            best[stat.pvpStatID] = max(best[stat.pvpStatID] or 0, stat.pvpStatValue)
        end
    end
end

local function UpdateRow(row, rowData, index)
    if not row.gwEdge then
        for _, background in ipairs(row.Backgrounds) do
            background:Hide()
        end
        row.gwStripe = row:CreateTexture(nil, "BACKGROUND")
        row.gwStripe:SetAllPoints()
        row.gwEdge = row:CreateTexture(nil, "BORDER")
        row.gwEdge:SetPoint("TOPLEFT")
        row.gwEdge:SetPoint("BOTTOMLEFT")
        row.gwEdge:SetWidth(3)
    end
    local isOwn = rowData.name == GW.myname
    local stripe = isOwn and GW.Colors.SkinColors.ListOwn or index % 2 == 0 and GW.Colors.SkinColors.ListStripe or GW.Colors.Transparent
    row.gwStripe:SetColorTexture(stripe:GetRGBA())
    local team = row.backgroundColor or PVPMatchUtil.GetCellColor(rowData.faction, row.useAlternateColor)
    row.gwEdge:SetColorTexture(team:GetRGB())
end

local function UpdateName(cell, rowData)
    cell.text:SetVertexColor(GW.GWGetClassColor(rowData.classToken, true):GetRGB())
end

local function ColorValue(cell, value)
    local color = GW.Colors.FallbackWhite
    if GW.NotSecretValue(value) then
        if value == 0 then
            color = GW.Colors.SkinColors.Disabled
        elseif value and value == best[cell.dataProviderKey] then
            color = GW.Colors.SkinColors.QuestGold
        end
    end
    cell.text:SetVertexColor(color:GetRGB())
end

local function UpdateValue(cell, rowData)
    ColorValue(cell, rowData[cell.dataProviderKey])
end

local function UpdateStat(cell, rowData)
    local value
    if GW.NotSecretValue(rowData.killingBlows) then
        for _, stat in ipairs(rowData.stats) do
            if stat.pvpStatID == cell.dataProviderKey then
                value = stat.pvpStatValue
            end
        end
    end
    ColorValue(cell, value)
end

-- hooked before blizzard creates the first row, rows and cells copy these functions
local function HookTable()
    hooksecurefunc(PVPRowMixin, "Populate", UpdateRow)
    hooksecurefunc(PVPCellNameMixin, "Populate", UpdateName)
    hooksecurefunc(PVPSoloShuffleCellNameMixin, "Populate", UpdateName)
    hooksecurefunc(PVPCellStringMixin, "Populate", UpdateValue)
    hooksecurefunc(PVPCellStatMixin, "Populate", UpdateStat)
    hooksecurefunc(PVPNewRatingMixin, "Populate", ColorValue)

    hooksecurefunc(PVPMatchResults, "BeginShow", UpdateBestValues)
    hooksecurefunc(PVPMatchResults, "OnTabGroupClicked", UpdateBestValues)
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("UPDATE_BATTLEFIELD_SCORE")
    watcher:SetScript("OnEvent", UpdateBestValues)
end

-- retail and forever name a few parts differently, the content is the same
local function SkinContent(content, scrollBar, tabs)
    content:GwStripTextures()
    GW.AddDetailsBackground(content)
    local categories = content.ScrollCategories or content.scrollCategories
    if categories then
        categories:GwStripTextures()
    end
    local scrollBox = content.ScrollBox or content.scrollBox
    if scrollBox.Background then
        scrollBox.Background:Hide()
    end
    GW.HandleTrimScrollBar(scrollBar)
    for _, tab in ipairs(tabs) do
        GW.HandleTabs(tab)
    end
end

local function SkinWindow(frame, closeButton)
    frame:GwStripTextures()
    GW.HandlePortraitFrameArt(frame)
    -- the opaque body of our windows, the tooltip background would let the world shine through
    local body = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    body:SetAllPoints()
    body:SetTexture("Interface/AddOns/GW2_UI/textures/character/worldmap-background.png")
    frame:GwCreateBackdrop(GW.BackdropTemplates.OnlyBorder)
    closeButton:GwSkinButton(true)
    closeButton:SetSize(20, 20)
    -- retail puts its metal border on with every match, after a reload before we get here
    if frame.SetupArtwork then
        local function HideBorder() NineSliceUtil.SetLayoutShown(frame, false) end
        HideBorder()
        hooksecurefunc(frame, "SetupArtwork", HideBorder)
    end
end

-- the scoreboard during the match (/run PVPMatchScoreboard:Show()) and the results at its end (/run PVPMatchResults:Show())
local function ApplyPVPMatchSkin()
    if not GW.settings.skins.pvpMatch.enabled then return end

    local scoreboard = PVPMatchScoreboard
    local content = scoreboard.Content
    local tabs = content.TabContainer.TabGroup
    SkinWindow(scoreboard, scoreboard.CloseButton or scoreboard.ClosePanelButton)
    SkinContent(content, content.ScrollBar, {tabs.Tab1, tabs.Tab2, tabs.Tab3})
    content.TabContainer:GwStripTextures()

    local results = PVPMatchResults
    content = results.content
    tabs = content.tabContainer.tabGroup
    SkinWindow(results, results.CloseButton)
    SkinContent(content, content.scrollBar, {tabs.tab1, tabs.tab2, tabs.tab3})
    content.tabContainer:GwStripTextures()

    local buttons = results.buttonContainer
    buttons.leaveButton:GwSkinButton(false, true)
    if buttons.requeueButton then
        buttons.requeueButton:GwSkinButton(false, true)
    end

    -- forever names the winner only in the small title
    if results.HeaderContainer then
        results:SetHeight(results:GetHeight() + 24)
        results.HeaderContainer:SetHeight(44)
        content:SetPoint("TOPLEFT", 8, -47)
        results.header:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.BigHeader)
    end

    HookTable()
end

local function LoadPVPMatchSkin()
    GW.RegisterLoadHook(ApplyPVPMatchSkin, "Blizzard_PVPMatch", PVPMatchScoreboard)
end
GW.LoadPVPMatchSkin = LoadPVPMatchSkin
