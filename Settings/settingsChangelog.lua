---@class GW2
local GW = select(2, ...)

local L = GW.L

local function getChangeLogIcon(self, tag)
    self:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/changelogicons.png")
    if tonumber(tag) == GW.Enum.ChangelogType.bug then
        self:SetTexCoord(0, 0.5, 0, 0.5)
    elseif tonumber(tag) == GW.Enum.ChangelogType.feature then
        self:SetTexCoord(0.5, 1, 0, 0.5)
    else
        self:SetTexCoord(0, 0.5, 0.5, 1)
    end
end

local CHANGELOG_GROUP_ORDER = {
    GW.Enum.ChangelogType.feature,
    GW.Enum.ChangelogType.change,
    GW.Enum.ChangelogType.bug
}

local CHANGELOG_COLLAPSED_VERSIONS = {}
local CHANGELOG_COLLAPSED_GROUPS = {}
local CHANGELOG_COLLAPSE_INIT = false
local SETTINGS_SPLASH_ART_PATH = "Interface/AddOns/GW2_UI/textures/uistuff/splashscreen/"
local SETTINGS_SPLASH_ART_FILES = {
    {enabled = "TWW", file = "settingartwork-tww.png"},
    {enabled = "Retail", file = "settingartwork-retail.png"},
    {enabled = "Forever", file = "settingartwork-forever.png"},
    {enabled = "Mists", file = "settingartwork-mists.png"},
    {enabled = "Cata", file = "settingartwork-cata.png"},
    {enabled = "Wrath", file = "settingartwork-wrath.png"},
    {enabled = "TBC", file = "settingartwork-tbc.png"},
    {enabled = "Classic", file = "settingartwork-classic.png"},
}

local function GetChangeLogGroupLabel(changeType)
    if changeType == GW.Enum.ChangelogType.feature then
        return L["New Features"]
    elseif changeType == GW.Enum.ChangelogType.change then
        return L["Changes"]
    end

    return L["Fixes"]
end

local function GetSettingsSplashArt()
    for _, splashArt in ipairs(SETTINGS_SPLASH_ART_FILES) do
        if GW[splashArt.enabled] then
            return SETTINGS_SPLASH_ART_PATH .. splashArt.file
        end
    end
    return SETTINGS_SPLASH_ART_PATH .. "settingartwork-retail.png"
end
GW.GetSettingsSplashArt = GetSettingsSplashArt

local function GetGroupCollapseKey(version, changeType)
    return (version or "") .. "|" .. tostring(changeType or "")
end

local function EnsureChangelogCollapseDefaults()
    if CHANGELOG_COLLAPSE_INIT then
        return
    end

    for index, line in ipairs(GW.changelog) do
        if line and line.version ~= nil and CHANGELOG_COLLAPSED_VERSIONS[line.version] == nil then
            CHANGELOG_COLLAPSED_VERSIONS[line.version] = index ~= 1
        end
    end

    CHANGELOG_COLLAPSE_INIT = true
end

local function NormalizeSearchQuery(query)
    query = strtrim((query or ""):lower())
    return query
end

local function ConvertChangeLogSearchTable(query)
    local table = {}
    local normalizedQuery = NormalizeSearchQuery(query)

    for _, line in ipairs(GW.changelog) do
        local version = tostring(line.version or "")
        local versionMatch = version:lower():find(normalizedQuery, 1, true) ~= nil

        for _, change in ipairs(line.changes or {}) do
            local changeText = tostring(change[2] or "")
            local textMatch = changeText:lower():find(normalizedQuery, 1, true) ~= nil
            if normalizedQuery == "" or versionMatch or textMatch then
                tinsert(table, {
                    kind = "entry",
                    version = version,
                    changeType = change[1],
                    text = format("[%s] %s", version, changeText)
                })
            end
        end
    end

    if #table == 0 then
        tinsert(table, {
            kind = "typeHeader",
            text = SETTINGS_SEARCH_NOTHING_FOUND or NOT_FOUND or "No results found",
            changeType = GW.Enum.ChangelogType.change
        })
    end

    return table
end

local function ConvertChangeLogTableToOneTable()
    EnsureChangelogCollapseDefaults()

    local table = {}
    for _, line in ipairs(GW.changelog) do
        local version = line.version
        local groupedChanges = {
            [GW.Enum.ChangelogType.feature] = {},
            [GW.Enum.ChangelogType.change] = {},
            [GW.Enum.ChangelogType.bug] = {}
        }

        for _, change in ipairs(line.changes or {}) do
            local changeType = change[1]
            if not groupedChanges[changeType] then
                groupedChanges[changeType] = {}
            end
            tinsert(groupedChanges[changeType], change[2])
        end

        local featureCount = #groupedChanges[GW.Enum.ChangelogType.feature]
        local changeCount = #groupedChanges[GW.Enum.ChangelogType.change]
        local bugCount = #groupedChanges[GW.Enum.ChangelogType.bug]

        tinsert(table, {
            kind = "version",
            version = version,
            text = line.version,
            summaryText = format("• %d %s | %d %s | %d %s", featureCount, L["New Features"], changeCount, L["Changes"] or "Changes", bugCount, L["Fixes"] or "Fixes")
        })

        local isVersionCollapsed = CHANGELOG_COLLAPSED_VERSIONS[version] == true
        if not isVersionCollapsed then
            for _, changeType in ipairs(CHANGELOG_GROUP_ORDER) do
                local entries = groupedChanges[changeType]
                if entries and #entries > 0 then
                    local groupKey = GetGroupCollapseKey(version, changeType)
                    tinsert(table, {
                        kind = "typeHeader",
                        version = version,
                        changeType = changeType,
                        text = format("%s (%d)", GetChangeLogGroupLabel(changeType), #entries)
                    })

                    if not CHANGELOG_COLLAPSED_GROUPS[groupKey] then
                        for _, text in ipairs(entries) do
                            tinsert(table, {kind = "entry", version = version, changeType = changeType, text = text})
                        end
                    end
                end
            end
        end

    end

    return table
end

-- refresh runs after a version or group was collapsed
local function GetChangelogLines(query, refresh)
    query = NormalizeSearchQuery(query)
    local lines = query ~= "" and ConvertChangeLogSearchTable(query) or ConvertChangeLogTableToOneTable()
    local visibleEntryIndex = 0
    for index, line in ipairs(lines) do
        line.index = index
        line.type = "changelog"
        line.refresh = refresh
        if line.kind == "entry" then
            visibleEntryIndex = visibleEntryIndex + 1
            line.zebraIndex = visibleEntryIndex
        else
            line.zebraIndex = nil
        end
    end
    return lines
end

local function SetTitleTextAnchors(button, xOffset, yOffset)
    button.title.text:ClearAllPoints()
    button.title.text:SetPoint("TOPLEFT", button.title, "TOPLEFT", xOffset, yOffset)
    button.title.text:SetPoint("TOPRIGHT", button.title, "TOPRIGHT", -6, yOffset)
end

local function InitButton(button, elementData)
    if not button.gwSkinned then
        button.title.text:SetFont(DAMAGE_TEXT_FONT, 14)
        button.title.text:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
        button.title.text:SetJustifyV("TOP")
        button.title.icon = button.title:CreateTexture(nil, "BORDER")
        button.title.icon:SetSize(16, 16)
        button.title.icon:Hide()

        button.content.text:SetFont(UNIT_NAME_FONT, 12)
        button.content.text:SetTextColor(181 / 255, 160 / 255, 128 / 255)
        button.content.text:SetJustifyV("MIDDLE")
        GW.AddListItemChildHoverTexture(button)

        button.gwSkinned = true
    end

    button:SetScript("OnClick", nil)
    SetTitleTextAnchors(button, 5, -5)
    button.title.icon:Hide()
    button.title.text:SetJustifyV("TOP")
    button.title.text:SetFont(DAMAGE_TEXT_FONT, 14)

    -- Reset shared row layout defaults (changelog template) before applying type-specific layout.
    button.content.icon:Show()
    button.content.icon:ClearAllPoints()
    button.content.icon:SetPoint("TOPLEFT", button.content, "TOPLEFT", 10, -10)
    button.content.icon:SetSize(16, 16)
    button.content.text:ClearAllPoints()
    button.content.text:SetPoint("TOPLEFT", button.content, "TOPLEFT", 46, -10)
    button.content.text:SetJustifyH("LEFT")
    button.content.text:SetJustifyV("TOP")
    button.content.text:SetFont(UNIT_NAME_FONT, 12)
    button.content.text:SetTextColor(181 / 255, 160 / 255, 128 / 255)

    if elementData.type == "changelog" and elementData.kind == "version" then
        local versionCollapsed = CHANGELOG_COLLAPSED_VERSIONS[elementData.version] == true
        button.content:Hide()
        button.title.text:SetText((versionCollapsed and "[+] " or "[-] ") .. (elementData.text or "") .. "  |cffbfbfbf" .. (elementData.summaryText or "") .. "|r")
        button.title.text:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
        button.title:Show()
        elementData.isHeader = true
        button:SetScript("OnClick", function()
            CHANGELOG_COLLAPSED_VERSIONS[elementData.version] = not CHANGELOG_COLLAPSED_VERSIONS[elementData.version]
            elementData.refresh()
        end)
    elseif elementData.type == "changelog" and elementData.kind == "typeHeader" then
        local groupKey = GetGroupCollapseKey(elementData.version, elementData.changeType)
        local groupCollapsed = CHANGELOG_COLLAPSED_GROUPS[groupKey] == true
        SetTitleTextAnchors(button, 10, -1)
        button.content:Hide()
        button.title.text:SetText((groupCollapsed and "[+] " or "[-] ") .. elementData.text)
        button.title.text:SetTextColor(1, 0.93, 0.73, 1)
        button.title:Show()
        elementData.isHeader = true
        button:SetScript("OnClick", function()
            CHANGELOG_COLLAPSED_GROUPS[groupKey] = not CHANGELOG_COLLAPSED_GROUPS[groupKey]
            elementData.refresh()
        end)
    else
        if elementData.type == "changelog" then
            button.content.text:SetText(elementData.text or "")
            getChangeLogIcon(button.content.icon, elementData.changeType)
            if elementData.changeType == GW.Enum.ChangelogType.bug then
                button.content.text:SetTextColor(1, 0.75, 0.75, 1)
            elseif elementData.changeType == GW.Enum.ChangelogType.feature then
                button.content.text:SetTextColor(0.78, 0.96, 0.78, 1)
            else
                button.content.text:SetTextColor(1, 0.93, 0.73, 1)
            end
        end

        button.title:Hide()
        button.content:Show()
        elementData.isHeader = false
    end

    if elementData.type == "changelog" and elementData.kind == "typeHeader" then
        elementData.neededHeight = 28
    else
        elementData.neededHeight = elementData.isHeader and 36 or math.max(34, button.content.text:GetStringHeight() + 16)
    end

    button:SetHeight(elementData.neededHeight)

    -- set zebra color by idx or watch status
    if elementData.type == "changelog" and elementData.kind == "entry" then
        if (elementData.zebraIndex % 2) == 1 then
            button.content.background:SetVertexColor(1, 1, 1, 1)
        else
            button.content.background:SetVertexColor(0, 0, 0, 0)
        end
    elseif elementData.type == "changelog" and (elementData.kind == "version" or elementData.kind == "typeHeader") then
        button.content.background:SetVertexColor(0, 0, 0, 0)
    elseif (elementData.index % 2) == 1 then
        button.content.background:SetVertexColor(1, 1, 1, 1)
    else
        button.content.background:SetVertexColor(0, 0, 0, 0)
    end
end

-- the settings menu (settingsHub.lua) shows the changelog
GW.SettingsChangelog = {GetLines = GetChangelogLines, InitButton = InitButton}
