---@class GW2
local GW = select(2, ...)
local L = GW.L
local MapTable = GW.MapTable
local StrUpper = GW.StrUpper
local StrLower = GW.StrLower

-- tri-state aura filters: properties block + filter token block
local auraOptions = {
    "HEADER", "isAuraPlayer", "isAuraRaidPlayerDispellable", "isAuraStealable", "isAuraBoss", "isAuraPriority", "isAuraRole",
    "HEADER", "isAuraRaid", "isAuraRaidInCombat", "isAuraCancelable", "isAuraCrowdControl", "isAuraBigDefensive", "isAuraExternalDefensive", "isAuraImportant"
}
local auraOptionsNames = {
    L["Aura Properties"], PLAYER, L["Dispellable"], L["Stealable"], L["Boss Aura"], L["Priority Debuff"], L["Role Aura"],
    FILTERS, RAID, RAID_FRAMES_LABEL, L["Is Cancelable"], L["Crowd Control"], L["Big Defensive"], L["External Defensives"], L["Important"]
}
local statusBarTexturesOptions, statusBarTexturesLables = GW.GetStatusBarTextures()

local classOrderValues, classOrderNames = {}, {}
local pendingGridSettingUpdates = {}
local pendingGridSettingTimers = {}

for _, classFile in ipairs({"DEATHKNIGHT","DEMONHUNTER","DRUID","EVOKER","HUNTER","MAGE","PALADIN","PRIEST","ROGUE","SHAMAN","WARLOCK","WARRIOR","MONK"}) do
    local maleName = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile]
    local femaleName = LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[classFile]
    local className = maleName or femaleName
    if className then
        local index = #classOrderValues + 1
        local color = RAID_CLASS_COLORS[classFile]

        classOrderValues[index] = classFile
        classOrderNames[index] =  color:WrapTextInColorCode(className)
    end
end

local function IsGridPreviewActive(profile)
    local header = GW.GridGroupHeaders[profile]
    return header and header.forceShow
end

-- registers with the settings preview tracker so only one preview is active and it closes with the window
local function ToggleGridPreview(profileKey)
    if InCombatLockdown() then return end
    local header = GW.GridGroupHeaders[profileKey]
    if header.forceShow then
        GW.ToggleGridConfigurationMode(header, nil)
        GW.DeactivateSettingsPreview(profileKey)
    else
        GW.ActivateSettingsPreview(profileKey, function()
            GW.ToggleGridConfigurationMode(header, nil)
        end)
        GW.ToggleGridConfigurationMode(header, true)
    end
end

local function UpdateGridSettingsThrottled(profile, onlyHeaderUpdate, updateHeaderAndFrames)
    if not IsGridPreviewActive(profile) then
        GW.UpdateGridSettings(profile, onlyHeaderUpdate, updateHeaderAndFrames)
        return
    end

    pendingGridSettingUpdates[profile] = true

    if pendingGridSettingTimers[profile] then return end

    pendingGridSettingTimers[profile] = C_Timer.NewTimer(0.1, function()
        pendingGridSettingTimers[profile] = nil

        local hasPendingUpdate = pendingGridSettingUpdates[profile]
        pendingGridSettingUpdates[profile] = nil
        if hasPendingUpdate then
            GW.UpdateGridSettings(profile, true)
            GW.RefreshGridConfigurationMode(profile, nil, true)
        end
    end)
end

--general Grid Settings
local function LoadGeneralGridSettings()
    local general = GW.CreateSettingsPanel("raid_general", L["Group Frames"])

    -- module master for ALL group frames (raid grids, party grid, pets, tank); the
    -- individual raid grids carry their own enable on their pages
    general:AddOption(ENABLE, RAID_FRAMES_SUBTEXT, {getterSetter = "groupFrames.enabled", callback = function() GW.ShowRlPopup = true end, isMasterToggle = true})

    general:AddOptionSlider(L["Name Update Rate"], L["Maximum tick rate allowed for name updates per second."], { getterSetter = "groupFrames.tagUpdateRate", callback = function(value) GW.oUF.Tags:SetEventUpdateTimer(value) end, min = 0.05, max = 0.5, decimalNumbers = 2, step = 0.01})
    general:AddOptionDropdown(L["Show Role Bar"], L["Whether to display a floating bar showing your group or raid's role composition. This can be moved via the 'Move HUD' interface."], { getterSetter = "roleBar.mode", callback = GW.UpdateRaidCounterVisibility, optionsList = {"ALWAYS", "NEVER", "IN_GROUP", "IN_RAID", "IN_RAID_IN_PARTY"}, optionNames = {ALWAYS, NEVER, AGGRO_WARNING_IN_PARTY, L["Raid Only"], L["Party / Raid"]}})
    general:AddOption(L["Fade Group Manage Button"], L["The Group Manage Button will fade when you move the cursor away."], {getterSetter = "hud.fadeGroupManageButton", callback = GW.ToggleRaidControllFrame, dependence = {["unitframes.party.enabled"] = true}})
    general:AddOption(L["Ready Check Preparation"], L["Shows below the ready check whether food, flask, weapon oil, repair, ammo or a buff from your group is missing. A click on a missing consumable uses the item from your bags."], {getterSetter = "general.readyCheckPreparation"})

end

-- the party page depends on a virtual condition (PARTY_GRID_ACTIVE), no setting of its own
local function IsDependenceOn(key)
    local virtual = GW.SettingsVirtualConditions[key]
    if virtual then
        return virtual.get() == true
    end
    return GW.GetSetting(key) == true
end

-- the filters are a multiselect table, the proxy can only set single entries
local function ResetAuraFilter(db)
    GW.SetSetting(db, CopyTable(GW.GetSettingDefault(db)))
    GW.updateSettingsFrameSettingsValue(db, nil, false)
end

local function CreateAuraFilterSection(panel, profile, buffDb, debuffDb, showBuffs, showDebuffs, dependence)
    if GW.isModern then
        panel:AddOptionNote(L["Every selected filter narrows the display further - only auras matching all selected filters are shown. No selection shows everything."]
            .. "\n" .. L["Clicking an entry cycles through three states: off (ignored) - check (only auras with this property are shown) - red cross (auras with this property are hidden)."]
            .. "\n" .. L["Important and dispellable debuffs always render through their own scaled groups, no matter what is selected here."], {
            isVisible = function() return GW.settings.groupFrames.enabled == true and IsDependenceOn(dependence) and (GW.GetSetting(showBuffs) == true or GW.GetSetting(showDebuffs) == true) end,
            group = "gridAuraFilterNote",
        })
    end

    panel:AddGroupHeader(L["Buffs"])

    panel:AddOption(SHOW_BUFFS, nil, {getterSetter = showBuffs, callback = function() GW.UpdateGridSettings(profile) end, dependence = {["groupFrames.enabled"] = true, [dependence] = true}, groupHeaderName = L["Buffs"]})
    panel:AddOptionSlider(L["Buff size"], nil, {getterSetter = "groupFrames." .. profile .. ".buffSize", callback = function() UpdateGridSettingsThrottled(profile) end, min = 10, max = 32, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, [dependence] = true, [showBuffs] = true}, groupHeaderName = L["Buffs"]})
    panel:AddOptionDropdown(L["Buffs"], L["Every selected filter narrows the display further - only auras matching all selected filters are shown. No selection shows everything."], {getterSetter = buffDb, callback = function() GW.UpdateGridSettings(profile) end, resetFunc = function() ResetAuraFilter(buffDb) GW.UpdateGridSettings(profile) end, optionsList = auraOptions, optionNames = auraOptionsNames, checkbox = true, triState = true, dependence = {["groupFrames.enabled"] = true, [dependence] = true, [showBuffs] = true}, groupHeaderName = L["Buffs"], hidden = not GW.isModern})

    panel:AddGroupHeader(L["Debuffs"])
    panel:AddOption(SHOW_DEBUFFS, OPTION_TOOLTIP_SHOW_ALL_ENEMY_DEBUFFS, {getterSetter = showDebuffs, callback = function() GW.UpdateGridSettings(profile) end, dependence = {["groupFrames.enabled"] = true, [dependence] = true}, groupHeaderName = L["Debuffs"]})
    panel:AddOptionSlider(L["Debuff size"], L["Important and dispellable debuffs scale from this size."], {getterSetter = "groupFrames." .. profile .. ".debuffSize", callback = function() UpdateGridSettingsThrottled(profile) end, min = 10, max = 32, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, [dependence] = true, [showDebuffs] = true}, groupHeaderName = L["Debuffs"]})
    panel:AddOptionDropdown(L["Debuffs"], L["Every selected filter narrows the display further - only auras matching all selected filters are shown. No selection shows everything."], {getterSetter = debuffDb, callback = function() GW.UpdateGridSettings(profile) end, resetFunc = function() ResetAuraFilter(debuffDb) GW.UpdateGridSettings(profile) end, optionsList = auraOptions, optionNames = auraOptionsNames, checkbox = true, triState = true, dependence = {["groupFrames.enabled"] = true, [dependence] = true, [showDebuffs] = true}, groupHeaderName = L["Debuffs"], hidden = not GW.isModern})
end

-- per grid ignore list (all game versions: retail containers exclude the spell ids,
-- the classic engine checks them in its aura filter). Own function: it is called
-- AFTER the classic only debuff options of each grid page, since the panel layout
-- follows the creation order
local function CreateIgnoredAuraSection(panel, profile, ignoredSetting, dependence)
    panel:AddGroupHeader(L["Ignored Auras"])
    panel:AddOptionSpellList(L["Ignored Auras"], GW.IgnoredAurasDesc, {getterSetter = ignoredSetting, callback = function() GW.UpdateGridSettings(profile) end, dependence = {["groupFrames.enabled"] = true, [dependence] = true}, groupHeaderName = L["Ignored Auras"]})
end

local function CreateClassSortebalList(panel, setting, dependence)
    panel:AddOptionSortableList(L["Class Order"], L["Set the order of classes."], {
        getterSetter = setting,
        callback = nil,
        optionsList = classOrderValues,
        optionNames = classOrderNames,
        maxVisibleRows = 6,
        dependence = {[dependence] = {"CLASS"}}
    })
end

local function UpdateGridSettingsAndRefreshPreview(profile, onlyHeaderUpdate, updateHeaderAndFrames)
    if IsGridPreviewActive(profile) then
        GW.UpdateGridSettings(profile, true)
        if GW.RefreshGridConfigurationMode then
            GW.RefreshGridConfigurationMode(profile, true)
        end
        return
    end

    GW.UpdateGridSettings(profile, onlyHeaderUpdate, updateHeaderAndFrames)
end

local function DrawGridPreview(frame, profile)
    local settings = GW.settings.groupFrames[profile]
    local stepX, stepY = settings.width + settings.horizontalSpacing, settings.height + settings.verticalSpacing
    local groupSpacing = settings.wideSorting and 0 or settings.groupSpacing
    local signX, signY = settings.grow:find("LEFT") and -1 or 1, settings.grow:find("UP") and 1 or -1
    local inColumns = settings.grow:find("^DOWN") or settings.grow:find("^UP")
    local size = tonumber(profile:match("%d+")) or profile == "raidPet" and 40 or profile == "maintank" and 2 or settings.showPlayer == false and 4 or 5
    local cells = GW.LayoutTabPreview(frame, size, settings.width, settings.height, 0.6, function(i)
        local group = math.floor((i - 1) / 5)
        local line, place = math.floor(group / settings.groupsPerColumn), group % settings.groupsPerColumn
        local unit = place * 5 + (i - 1) % 5
        if inColumns then
            return line * (stepX + groupSpacing) * signX, (unit * stepY + place * groupSpacing) * signY
        end
        return (unit * stepX + place * groupSpacing) * signX, line * (stepY + groupSpacing) * signY
    end)
    for i = 1, size do
        local color = settings.classColor and GW.GWGetClassColor(classOrderValues[(i - 1) % #classOrderValues + 1], true) or GW.oUF.colors.health
        cells[i]:SetTexture(GW.Libs.LSM:Fetch("statusbar", settings.healthBarTexture))
        cells[i]:SetVertexColor(color.r, color.g, color.b)
        cells[i].text:SetText(i % 5 == 1 and not settings.wideSorting and math.ceil(i / 5) or "")
    end
end

-- the party grid also shows next to the party frames, without being enabled itself
local function GetActiveKey(profile)
    return profile == "party" and "PARTY_GRID_ACTIVE" or "groupFrames." .. profile .. ".enabled"
end

local function LoadGrids()
    local grids = GW.CreateSettingsPanel("grids", L["Group Frames"], L["Grids"])
    local raidSizes = {"raid10", "raid25", "raid40"}

    grids.preview = function() ToggleGridPreview(grids.shownTab) end
    -- the grids are built at login, there is none yet after turning the group frames on
    grids.previewEnabled = function() return GW.GridGroupHeaders[grids.shownTab] ~= nil and GW.settings.groupFrames.enabled and IsDependenceOn(GetActiveKey(grids.shownTab)) end

    grids:AddOptionNote(format(L["Group frames are disabled entirely: enable them under %s."], L["Group Frames"] .. " - " .. GENERAL), {
        isVisible = function() return GW.settings.groupFrames.enabled ~= true end,
        group = "gridPageNote",
    })
    grids:AddOptionTabs(TYPE, {
        optionsList = {"party", "partyPet", "raid10", "raid25", "raid40", "raidPet", "maintank"},
        optionNames = {PARTY, PARTY .. ": " .. PET, "10", "25", "40", RAID .. ": " .. PET, MAINTANK},
        preview = DrawGridPreview, dependence = {["groupFrames.enabled"] = true}, applyTabs = raidSizes, applyText = L["Apply to 10/25/40"], applyToAll = function(shownTab)
        -- the text designer has no setting name of its own
        local shown = GW.settings.groupFrames[shownTab]
        for _, profile in ipairs(raidSizes) do
            for _, line in ipairs({"nameText", "healthText"}) do
                GW.settings.groupFrames[profile][line] = shown[line] and CopyTable(shown[line])
            end
            UpdateGridSettingsAndRefreshPreview(profile, nil, true)
        end
    end})

    local dirs, grow = {"Down", "Up", "Right", "Left"}, {}
    for i in pairs(dirs) do
        local k = i <= 2 and 3 or 1
        for j = k, k + 1 do
            tinsert(grow, StrUpper(dirs[i] .. "+" .. dirs[j]))
        end
    end

    -- each size covers the range of the others that are off
    local function UpdateRaidGrids()
        for _, profile in ipairs(raidSizes) do
            GW.UpdateGridSettings(profile, nil, true)
        end
    end

    local function AddGridOptions(profile, name, desc)
        local key = "groupFrames." .. profile .. "."
        local size = tonumber(profile:match("%d+"))
        local isParty, isTank, isPet = profile == "party", profile == "maintank", profile == "raidPet" or profile == "partyPet"
        local hasGroups = size or profile == "raidPet"
        local activeKey = GetActiveKey(profile)
        local dependence = {["groupFrames.enabled"] = true, [activeKey] = true}
        if profile == "partyPet" then
            dependence.PARTY_GRID_ACTIVE = true
        end
        local function EnabledAnd(setting, value)
            local extended = CopyTable(dependence)
            extended[key .. setting] = value
            return extended
        end

        grids:StartTab(profile, name)
        if isParty then
            grids:AddOptionNote(format(L["This grid is not in use: the stylised party frames are shown instead. Enable '%s' below to replace them with this grid."], USE_RAID_STYLE_PARTY_FRAMES), {
                isVisible = function() return GW.settings.groupFrames.enabled == true and not IsDependenceOn(activeKey) end,
                group = "partyPageNote",
            })
            grids:AddOption(USE_RAID_STYLE_PARTY_FRAMES, desc, {getterSetter = key .. "enabled", isMasterToggle = true, callback = function(value) GW.UpdateGridSettings("party", false, true); GW.UpdatePlayerInPartySetting(value) end, dependence = {["groupFrames.enabled"] = true}})
            -- deliberately without a dependence: when this grid is off, every other option of this
            -- tab is greyed out and this link is the only thing left that still explains why
            grids:AddOptionButton(L["Go to the party frame settings"], L["The stylised party frames and the raid style party grid are two separate displays, each with its own settings page. This opens the other one."], {
                callback = function() GW.ShowSettingsHub("party_general") end,
                forceNewLine = true,
                group = "partyPageLink",
            })
        else
            grids:AddOption(ENABLE, desc, {getterSetter = key .. "enabled", isMasterToggle = true, keepOnApply = true, callback = size and UpdateRaidGrids or function() GW.UpdateGridSettings(profile, nil, true) end, dependence = {["groupFrames.enabled"] = true}})
        end
        if not isPet then
            grids:AddOption(RAID_USE_CLASS_COLORS, L["Use the class color instead of class icons."], {getterSetter = key .. "classColor", callback = function() GW.UpdateGridSettings(profile) end, dependence = dependence, group = "gridClass"})
            grids:AddOption(L["Hide class icon"], nil, {getterSetter = key .. "hideClassIcon", callback = function() GW.UpdateGridSettings(profile) end, dependence = EnabledAnd("classColor", false), group = "gridClass"})
        end

        grids:AddOption(RAID_TARGET_ICON, L["Displays the Target Markers on the Raid Unit Frames"], {getterSetter = key .. "unitMarkers", callback = function() GW.UpdateGridSettings(profile) end, dependence = dependence, group = "gridIcons"})

        grids:AddOption(L["Show absorb bar"], nil, {getterSetter = key .. "showAbsorbBar", callback = function() GW.UpdateGridSettings(profile) end, dependence = dependence, hidden = GW.Classic or GW.TBC, group = "gridBars"})
        if size or isParty then
            grids:AddOptionDropdown(DISPLAY_POWER_BARS, L["Display the power bars on the raid units."], {getterSetter = key .. "showPowerBar", callback = function() GW.UpdateGridSettings(profile) end, optionsList = {"NONE", "HEALER", "ALL"}, optionNames = {NONE, HEALER, ALL}, dependence = dependence, group = "gridBars"})
        end
        grids:AddOptionDropdown(L["Healthbar texture"], nil, { getterSetter = key .. "healthBarTexture", callback = function() GW.UpdateGridSettings(profile) end, optionsList = statusBarTexturesOptions, optionNames = statusBarTexturesLables, dependence = dependence, group = "gridBars"})

        grids:AddOptionDropdown(L["Show Aura Tooltips"], L["Show tooltips of buffs and debuffs."], { getterSetter = key .. "auraTooltipInCombat", callback = function() GW.UpdateGridSettings(profile) end, optionsList = {"ALWAYS", "NEVER", "IN_COMBAT", "OUT_COMBAT"}, optionNames = {ALWAYS, NEVER, GARRISON_LANDING_STATUS_MISSION_COMBAT, L["Out of combat"]}, dependence = dependence, group = "gridMisc"})

        if not isTank then
            grids:AddOption(L["Start Near Center"], L["The initial group will start near the center and grow out."], {getterSetter = key .. "anchorFromCenter", callback = function() GW.UpdateGridSettings(profile, true) end, dependence = dependence, group = "gridLayout"})
        end
        if isParty then
            grids:AddOption(L["Player frame in group"], L["Show your player frame as part of the group"], {getterSetter = key .. "showPlayer", callback = function() GW.UpdateGridSettings(profile, true) end, dependence = dependence, group = "gridLayout"})
        end

        CreateAuraFilterSection(grids, profile, key .. "buffFilter", key .. "debuffFilter", key .. "showBuffs", key .. "showDebuffs", activeKey)
        grids:AddOption(DISPLAY_ONLY_DISPELLABLE_DEBUFFS, L["Only displays the debuffs that you are able to dispel."], {getterSetter = key .. "onlyDispellableDebuffs", callback = function() GW.UpdateGridSettings(profile) end, dependence = EnabledAnd("showDebuffs", true), groupHeaderName = L["Debuffs"]})
        grids:AddOption(L["Show debuff time"], L["Shows the remaining time as a number on the debuff icons."], {getterSetter = key .. "showDebuffDuration", callback = function() GW.UpdateGridSettings(profile) end, dependence = EnabledAnd("showDebuffs", true), groupHeaderName = L["Debuffs"]})
        grids:AddOption(L["Dungeon & Raid Debuffs"], L["Show important Dungeon & Raid debuffs"], {getterSetter = key .. "showRaidInstanceDebuffs", callback = function() GW.UpdateGridSettings(profile) end, dependence = dependence, groupHeaderName = L["Debuffs"]})
        grids:AddOption(L["Pandemic Highlight"], L["Highlights your own auras while they are inside their refresh window, where refreshing adds the remaining time on top."], {getterSetter = key .. "pandemicHighlight", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = dependence, hidden = not GW.isModern})
        grids:AddOptionDropdown(L["Show Dispel Type Icon"], L["Shows the dispel type as a small icon in the corner of the aura - on every aura with a dispel type, or only on those your group can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = key .. "dispelIcon", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = dependence, hidden = not GW.isModern})
        if not isPet then
            grids:AddOptionDropdown(L["Show Dispel Type Border"], L["Outlines the whole frame in the dispel type color - on every debuff with a dispel type, or only on those you can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = key .. "dispelBorder", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = dependence})
        end
        CreateIgnoredAuraSection(grids, profile, key .. "ignoredAuras", activeKey)

        --fader
        grids:AddGroupHeader(L["Fader"])
        grids:AddOption(L["Range"], nil, {getterSetter = key .. "faderRange", callback = function() GW.UpdateGridSettings(profile) end, dependence = dependence, groupHeaderName = L["Fader"]})
        grids:AddOptionDropdown(L["Fader"], GW.FADER_DROPDOWN_DESC, {
            getterSetter = key .. "fader", callback = function() GW.UpdateGridSettings(profile) end, optionsList = select(1, GW.GetFaderDropdownOptions()), optionNames = select(2, GW.GetFaderDropdownOptions()), optionTooltips = select(3, GW.GetFaderDropdownOptions()), tooltipType = "text", dependence = EnabledAnd("faderRange", false), checkbox = true, groupHeaderName = L["Fader"]
        })

        grids:AddOptionSlider(L["Smooth"], nil, { getterSetter = key .. "fader.smooth", callback = function() UpdateGridSettingsThrottled(profile) end, min = 0, max = 3, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence = dependence})
        grids:AddOptionSlider(L["Min Alpha"], nil, { getterSetter = key .. "fader.minAlpha", callback = function() UpdateGridSettingsThrottled(profile) end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence = dependence})
        grids:AddOptionSlider(L["Max Alpha"], nil, { getterSetter = key .. "fader.maxAlpha", callback = function() UpdateGridSettingsThrottled(profile) end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence = dependence})

        -- Size and Positions
        grids:AddGroupHeader(L["Size and Positions"])
        grids:AddOptionDropdown(L["Set Raid Growth Direction"], L["Set the grow direction for raid frames."], { getterSetter = key .. "grow", callback = function() GW.UpdateGridSettings(profile, true) end, optionsList = grow, optionNames = MapTable(
                grow,
                function(dir)
                    local g1, g2 = strsplit("+", dir)
                    return L["%s and then %s"]:format(L[StrLower(g1, 2)], L[StrLower(g2, 2)])
                end
           ), dependence = dependence})

        if hasGroups then
            grids:AddOptionSlider(L["Groups Per Row/Column"], nil, { getterSetter = key .. "groupsPerColumn", callback = function() UpdateGridSettingsThrottled(profile, true) end, min = 1, max = size and size / 5 or 8, decimalNumbers = 0, step = 1, keepOnApply = true, dependence = dependence})
        end
        grids:AddOptionSlider(L["Set Raid Unit Width"], L["Set the width of the raid units."], { getterSetter = key .. "width", callback = function() UpdateGridSettingsThrottled(profile, false, true) end, min = 45, max = 300, decimalNumbers = 0, step = 1, dependence = dependence})
        grids:AddOptionSlider(L["Set Raid Unit Height"], L["Set the height of the raid units."], { getterSetter = key .. "height", callback = function() UpdateGridSettingsThrottled(profile, false, true) end, min = 15, max = 100, decimalNumbers = 0, step = 1, dependence = dependence})
        grids:AddOptionSlider(L["Horizontal Spacing"], nil, { getterSetter = key .. "horizontalSpacing", callback = function() UpdateGridSettingsThrottled(profile, true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = dependence})
        grids:AddOptionSlider(L["Vertical Spacing"], nil, { getterSetter = key .. "verticalSpacing", callback = function() UpdateGridSettingsThrottled(profile, true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = dependence})
        if hasGroups then
            grids:AddOptionSlider(L["Group Spacing"], L["Additional spacing between each individual group."], { getterSetter = key .. "groupSpacing", callback = function() UpdateGridSettingsThrottled(profile, true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = dependence})
        end

        -- Sorting
        if not isTank then
            grids:AddGroupHeader(L["Grouping & Sorting"])
            if hasGroups then
                grids:AddOption(L["Raid-Wide Sorting"], L["Enabling this allows raid-wide sorting however you will not be able to distinguish between groups."], {getterSetter = key .. "wideSorting", callback = function() UpdateGridSettingsAndRefreshPreview(profile, false, true) end, dependence = dependence})
            end
            if size or isParty then
                grids:AddOptionDropdown(L["Group By"], L["Set the order that the group will sort."], { getterSetter = key .. "groupBy", callback = function() UpdateGridSettingsAndRefreshPreview(profile, true) end, optionsList = {"CLASS", "GROUP", "INDEX", "NAME", "ROLE"}, optionNames = {CLASS, GROUP, "Index", NAME, ROLE}, dependence = dependence})
            end
            grids:AddOptionDropdown(L["Sort Direction"], nil, { getterSetter = key .. "sortDirection", callback = function() UpdateGridSettingsAndRefreshPreview(profile, true) end, optionsList = {"ASC", "DESC"}, optionNames = {L["Ascending"], L["Descending"]}, dependence = dependence})
            grids:AddOptionDropdown(L["Sort Method"], nil, { getterSetter = key .. "sortMethod", callback = function() UpdateGridSettingsAndRefreshPreview(profile, true) end, optionsList = {"INDEX", "NAME"}, optionNames = {L["Index"], NAME}, dependence = (size or isParty) and EnabledAnd("groupBy", {"CLASS", "GROUP", "NAME", "ROLE"}) or dependence})
            if size or isParty then
                CreateClassSortebalList(grids, key .. "groupByClassOrder", key .. "groupBy")
            end
        end

        grids:AddGroupHeader(L["Design Texts"])
        grids:AddOptionTagDesigner(L["Design Texts"], L["Build the name line and the health text from blocks."], {target = GW.GetGridTextTarget(profile), dependence = dependence})
    end
    AddGridOptions("party", L["Party Grid"], OPTION_TOOLTIP_USE_RAID_STYLE_PARTY_FRAMES)
    AddGridOptions("partyPet", L["Party Grid"] .. ": " .. PET, L["Show a separate grid for party pets"])
    AddGridOptions("raid10", RAID .. ": 10", L["Display a separate raid grid for groups from 1 to 10 players"])
    AddGridOptions("raid25", RAID .. ": 25", L["Display a separate raid grid for groups from 11 to 25 players"])
    AddGridOptions("raid40", RAID .. ": 40", L["Display a separate raid grid for groups from 26 to 40 players"])
    AddGridOptions("raidPet", RAID .. ": " .. PET, L["Show a separate grid for raid pets"])
    AddGridOptions("maintank", MAINTANK, L["Enable Maintank grid"])
end

local function LoadRaidPanel()
    LoadGeneralGridSettings()
    GW.LoadGroupAuraPanels()
    LoadGrids()
end
GW.LoadRaidPanel = LoadRaidPanel
