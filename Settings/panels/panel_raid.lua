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

-- preview buttons share one handler: registers with the settings preview
-- tracker so only one preview is active and it closes with the window
local function GridPreviewOnClick(profileKey)
    return function()
        if InCombatLockdown() then return end
        local header = GW.GridGroupHeaders[profileKey]
        if header.forceShow then
            GW.ToggleGridConfigurationMode(header, nil)
            GW.DeactivateSettingsPreview(profileKey)
        else
            GW.ActivateSettingsPreview(profileKey, function()
                GW.ToggleGridConfigurationMode(GW.GridGroupHeaders[profileKey], nil)
            end)
            GW.ToggleGridConfigurationMode(header, true)
        end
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

-- Profiles
local function LoadRaid10Profile()
    local raid10 = GW.CreateSettingsPanel("raid10", L["Group Frames"], RAID..": 10")

    raid10.preview = GridPreviewOnClick("raid10")
    raid10.previewEnabled = function() return GW.settings.groupFrames.raid10.enabled end

    raid10:AddOptionNote(format(L["Group frames are disabled entirely: enable them under %s."], L["Group Frames"] .. " - " .. GENERAL), {
        isVisible = function() return GW.settings.groupFrames.enabled ~= true end,
        group = "gridPageNote",
    })
    raid10:AddOption(ENABLE, L["Display a separate raid grid for groups from 1 to 10 players"], {getterSetter = "groupFrames.raid10.enabled", isMasterToggle = true, callback = function(value) GW.UpdateGridSettings("raid10", nil, true) GW.UpdateGridSettings("raid25", nil, true) GW.UpdateGridSettings("raid40", nil, true) end, dependence = {["groupFrames.enabled"] = true}})
    raid10:AddOption(RAID_USE_CLASS_COLORS, L["Use the class color instead of class icons."], {getterSetter = "groupFrames.raid10.classColor", callback = function() GW.UpdateGridSettings("raid10") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}, group = "gridClass"})
    raid10:AddOption(L["Hide class icon"], nil, {getterSetter = "groupFrames.raid10.hideClassIcon", callback = function() GW.UpdateGridSettings("raid10") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true, ["groupFrames.raid10.classColor"] = false}, group = "gridClass"})

    raid10:AddOption(RAID_TARGET_ICON, L["Displays the Target Markers on the Raid Unit Frames"], {getterSetter = "groupFrames.raid10.unitMarkers", callback = function() GW.UpdateGridSettings("raid10") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}, group = "gridIcons"})

    raid10:AddOption(L["Show absorb bar"], nil, {getterSetter = "groupFrames.raid10.showAbsorbBar", callback = function() GW.UpdateGridSettings("raid10") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}, hidden = GW.Classic or GW.TBC, group = "gridBars"})
    raid10:AddOptionDropdown(DISPLAY_POWER_BARS, L["Display the power bars on the raid units."], {getterSetter = "groupFrames.raid10.showPowerBar", callback = function() GW.UpdateGridSettings("raid10") end, optionsList = {"NONE", "HEALER", "ALL"}, optionNames = {NONE, HEALER, ALL}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}, group = "gridBars"})
    raid10:AddOptionDropdown(L["Healthbar texture"], nil, { getterSetter = "groupFrames.raid10.healthBarTexture", callback = function() GW.UpdateGridSettings("raid10") end, optionsList = statusBarTexturesOptions, optionNames = statusBarTexturesLables, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}, group = "gridBars"})

    raid10:AddOptionDropdown(L["Show Aura Tooltips"], L["Show tooltips of buffs and debuffs."], { getterSetter = "groupFrames.raid10.auraTooltipInCombat", callback = function() GW.UpdateGridSettings("raid10") end, optionsList = {"ALWAYS", "NEVER", "IN_COMBAT", "OUT_COMBAT"}, optionNames = {ALWAYS, NEVER, GARRISON_LANDING_STATUS_MISSION_COMBAT, L["Out of combat"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}, group = "gridMisc"})

    raid10:AddOption(L["Start Near Center"], L["The initial group will start near the center and grow out."], {getterSetter = "groupFrames.raid10.anchorFromCenter", callback = function() GW.UpdateGridSettings("raid10", true) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}, group = "gridLayout"})

    local dirs, grow = {"Down", "Up", "Right", "Left"}, {}
    for i in pairs(dirs) do
        local k = i <= 2 and 3 or 1
        for j = k, k + 1 do
            tinsert(grow, StrUpper(dirs[i] .. "+" .. dirs[j]))
        end
    end

    CreateAuraFilterSection(raid10, "raid10", "groupFrames.raid10.buffFilter", "groupFrames.raid10.debuffFilter", "groupFrames.raid10.showBuffs", "groupFrames.raid10.showDebuffs", "groupFrames.raid10.enabled")
    raid10:AddOption(DISPLAY_ONLY_DISPELLABLE_DEBUFFS, L["Only displays the debuffs that you are able to dispel."], {getterSetter = "groupFrames.raid10.onlyDispellableDebuffs", callback = function() GW.UpdateGridSettings("raid10") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true, ["groupFrames.raid10.showDebuffs"] = true}, groupHeaderName = L["Debuffs"]})
    raid10:AddOption(L["Dungeon & Raid Debuffs"], L["Show important Dungeon & Raid debuffs"], {getterSetter = "groupFrames.raid10.showRaidInstanceDebuffs", callback = function() GW.UpdateGridSettings("raid10") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}, groupHeaderName = L["Debuffs"]})
    raid10:AddOption(L["Pandemic Highlight"], L["Highlights your own auras while they are inside their refresh window, where refreshing adds the remaining time on top."], {getterSetter = "groupFrames.raid10.pandemicHighlight", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.raid10.enabled"] = true}, hidden = not GW.isModern})
    raid10:AddOptionDropdown(L["Show Dispel Type Icon"], L["Shows the dispel type as a small icon in the corner of the aura - on every aura with a dispel type, or only on those your group can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.raid10.dispelIcon", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.raid10.enabled"] = true}, hidden = not GW.isModern})
    raid10:AddOptionDropdown(L["Show Dispel Type Border"], L["Outlines the whole frame in the dispel type color - on every debuff with a dispel type, or only on those you can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.raid10.dispelBorder", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.raid10.enabled"] = true}})
    CreateIgnoredAuraSection(raid10, "raid10", "groupFrames.raid10.ignoredAuras", "groupFrames.raid10.enabled")

    --fader
    raid10:AddGroupHeader(L["Fader"])
    raid10:AddOption(L["Range"], nil, {getterSetter = "groupFrames.raid10.faderRange", callback = function() GW.UpdateGridSettings("raid10") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}, groupHeaderName = L["Fader"]})
    raid10:AddOptionDropdown(L["Fader"], GW.FADER_DROPDOWN_DESC, {
        getterSetter = "groupFrames.raid10.fader", callback = function() GW.UpdateGridSettings("raid10") end, optionsList = select(1, GW.GetFaderDropdownOptions()), optionNames = select(2, GW.GetFaderDropdownOptions()), optionTooltips = select(3, GW.GetFaderDropdownOptions()), tooltipType = "text", dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true, ["groupFrames.raid10.faderRange"] = false}, checkbox = true, groupHeaderName = L["Fader"]
    })

    raid10:AddOptionSlider(L["Smooth"], nil, { getterSetter = "groupFrames.raid10.fader.smooth", callback = function() UpdateGridSettingsThrottled("raid10") end, min = 0, max = 3, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionSlider(L["Min Alpha"], nil, { getterSetter = "groupFrames.raid10.fader.minAlpha", callback = function() UpdateGridSettingsThrottled("raid10") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionSlider(L["Max Alpha"], nil, { getterSetter = "groupFrames.raid10.fader.maxAlpha", callback = function() UpdateGridSettingsThrottled("raid10") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})

    -- Size and Positions
    raid10:AddGroupHeader( L["Size and Positions"])
    raid10:AddOptionDropdown(L["Set Raid Growth Direction"], L["Set the grow direction for raid frames."], { getterSetter = "groupFrames.raid10.grow", callback = function() GW.UpdateGridSettings("raid10", true) end, optionsList = grow, optionNames = MapTable(
            grow,
            function(dir)
                local g1, g2 = strsplit("+", dir)
                return L["%s and then %s"]:format(L[StrLower(g1, 2)], L[StrLower(g2, 2)])
            end
       ), dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})

    raid10:AddOptionSlider(L["Groups Per Row/Column"], nil, { getterSetter = "groupFrames.raid10.groupsPerColumn", callback = function() UpdateGridSettingsThrottled("raid10", true) end, min = 1, max = 2, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionSlider(L["Set Raid Unit Width"], L["Set the width of the raid units."], { getterSetter = "groupFrames.raid10.width", callback = function() UpdateGridSettingsThrottled("raid10", false, true) end, min = 45, max = 300, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionSlider(L["Set Raid Unit Height"], L["Set the height of the raid units."], { getterSetter = "groupFrames.raid10.height", callback = function() UpdateGridSettingsThrottled("raid10", false, true) end, min = 15, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionSlider(L["Horizontal Spacing"], nil, { getterSetter = "groupFrames.raid10.horizontalSpacing", callback = function() UpdateGridSettingsThrottled("raid10", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionSlider(L["Vertical Spacing"], nil, { getterSetter = "groupFrames.raid10.verticalSpacing", callback = function() UpdateGridSettingsThrottled("raid10", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionSlider(L["Group Spacing"], L["Additional spacing between each individual group."], { getterSetter = "groupFrames.raid10.groupSpacing", callback = function() UpdateGridSettingsThrottled("raid10", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})

    -- Sorting
    raid10:AddGroupHeader(L["Grouping & Sorting"])
    raid10:AddOption(L["Raid-Wide Sorting"], L["Enabling this allows raid-wide sorting however you will not be able to distinguish between groups."], {getterSetter = "groupFrames.raid10.wideSorting", callback = function() UpdateGridSettingsAndRefreshPreview("raid10", false, true) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionDropdown(L["Group By"], L["Set the order that the group will sort."], { getterSetter = "groupFrames.raid10.groupBy", callback = function() UpdateGridSettingsAndRefreshPreview("raid10", true) end, optionsList = {"CLASS", "GROUP", "INDEX", "NAME", "ROLE"}, optionNames = {CLASS, GROUP, "Index", NAME, ROLE}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionDropdown(L["Sort Direction"], nil, { getterSetter = "groupFrames.raid10.sortDirection", callback = function() UpdateGridSettingsAndRefreshPreview("raid10", true) end, optionsList = {"ASC", "DESC"}, optionNames = {L["Ascending"], L["Descending"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
    raid10:AddOptionDropdown(L["Sort Method"], nil, { getterSetter = "groupFrames.raid10.sortMethod", callback = function() UpdateGridSettingsAndRefreshPreview("raid10", true) end, optionsList = {"INDEX", "NAME"}, optionNames = {L["Index"], NAME}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true, ["groupFrames.raid10.groupBy"] = {"CLASS", "GROUP", "NAME", "ROLE"}}})

    CreateClassSortebalList(raid10, "groupFrames.raid10.groupByClassOrder", "groupFrames.raid10.groupBy")

    raid10:AddGroupHeader(L["Design Texts"])
    raid10:AddOptionTagDesigner(L["Design Texts"], L["Build the name line and the health text from blocks."], {target = GW.GetGridTextTarget("raid10"), dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid10.enabled"] = true}})
end

local function LoadRaid25Profile()
    local raid25 = GW.CreateSettingsPanel("raid25", L["Group Frames"], RAID..": 25")

    raid25.preview = GridPreviewOnClick("raid25")
    raid25.previewEnabled = function() return GW.settings.groupFrames.raid25.enabled end

    raid25:AddOptionNote(format(L["Group frames are disabled entirely: enable them under %s."], L["Group Frames"] .. " - " .. GENERAL), {
        isVisible = function() return GW.settings.groupFrames.enabled ~= true end,
        group = "gridPageNote",
    })
    raid25:AddOption(ENABLE, L["Display a separate raid grid for groups from 11 to 25 players"], {getterSetter = "groupFrames.raid25.enabled", isMasterToggle = true, callback = function(value) GW.UpdateGridSettings("raid10", nil, true); GW.UpdateGridSettings("raid25", nil, true); GW.UpdateGridSettings("raid40", nil, true) end, dependence = {["groupFrames.enabled"] = true}})
    raid25:AddOption(RAID_USE_CLASS_COLORS, L["Use the class color instead of class icons."], {getterSetter = "groupFrames.raid25.classColor", callback = function() GW.UpdateGridSettings("raid25") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}, group = "gridClass"})
    raid25:AddOption(L["Hide class icon"], nil, {getterSetter = "groupFrames.raid25.hideClassIcon", callback = function() GW.UpdateGridSettings("raid25") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true, ["groupFrames.raid25.classColor"] = false}, group = "gridClass"})

    raid25:AddOption(RAID_TARGET_ICON, L["Displays the Target Markers on the Raid Unit Frames"], {getterSetter = "groupFrames.raid25.unitMarkers", callback = function() GW.UpdateGridSettings("raid25") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}, group = "gridIcons"})

    raid25:AddOption(L["Show absorb bar"] , nil, {getterSetter = "groupFrames.raid25.showAbsorbBar", callback = function() GW.UpdateGridSettings("raid25") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}, hidden = GW.Classic or GW.TBC, group = "gridBars"})
    raid25:AddOptionDropdown(DISPLAY_POWER_BARS, L["Display the power bars on the raid units."], {getterSetter = "groupFrames.raid25.showPowerBar", callback = function() GW.UpdateGridSettings("raid25") end, optionsList = {"NONE", "HEALER", "ALL"}, optionNames = {NONE, HEALER, ALL}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}, group = "gridBars"})
    raid25:AddOptionDropdown(L["Healthbar texture"], nil, { getterSetter = "groupFrames.raid25.healthBarTexture", callback = function() GW.UpdateGridSettings("raid25") end, optionsList = statusBarTexturesOptions, optionNames = statusBarTexturesLables, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}, group = "gridBars"})

    raid25:AddOptionDropdown(L["Show Aura Tooltips"], L["Show tooltips of buffs and debuffs."], { getterSetter = "groupFrames.raid25.auraTooltipInCombat", callback = function() GW.UpdateGridSettings("raid25") end, optionsList = {"ALWAYS", "NEVER", "IN_COMBAT", "OUT_COMBAT"}, optionNames = {ALWAYS, NEVER, GARRISON_LANDING_STATUS_MISSION_COMBAT, L["Out of combat"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}, group = "gridMisc"})

    raid25:AddOption(L["Start Near Center"], L["The initial group will start near the center and grow out."], {getterSetter = "groupFrames.raid25.anchorFromCenter", callback = function() GW.UpdateGridSettings("raid25", true) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}, group = "gridLayout"})

    local dirs, grow = {"Down", "Up", "Right", "Left"}, {}
    for i in pairs(dirs) do
        local k = i <= 2 and 3 or 1
        for j = k, k + 1 do
            tinsert(grow, StrUpper(dirs[i] .. "+" .. dirs[j]))
        end
    end

    CreateAuraFilterSection(raid25, "raid25", "groupFrames.raid25.buffFilter", "groupFrames.raid25.debuffFilter", "groupFrames.raid25.showBuffs", "groupFrames.raid25.showDebuffs", "groupFrames.raid25.enabled")
    raid25:AddOption(DISPLAY_ONLY_DISPELLABLE_DEBUFFS, L["Only displays the debuffs that you are able to dispel."], {getterSetter = "groupFrames.raid25.onlyDispellableDebuffs", callback = function() GW.UpdateGridSettings("raid25") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true, ["groupFrames.raid25.showDebuffs"] = true}, groupHeaderName = L["Debuffs"]})
    raid25:AddOption(L["Dungeon & Raid Debuffs"], L["Show important Dungeon & Raid debuffs"], {getterSetter = "groupFrames.raid25.showRaidInstanceDebuffs", callback = function() GW.UpdateGridSettings("raid25") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}, groupHeaderName = L["Debuffs"]})
    raid25:AddOption(L["Pandemic Highlight"], L["Highlights your own auras while they are inside their refresh window, where refreshing adds the remaining time on top."], {getterSetter = "groupFrames.raid25.pandemicHighlight", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.raid25.enabled"] = true}, hidden = not GW.isModern})
    raid25:AddOptionDropdown(L["Show Dispel Type Icon"], L["Shows the dispel type as a small icon in the corner of the aura - on every aura with a dispel type, or only on those your group can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.raid25.dispelIcon", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.raid25.enabled"] = true}, hidden = not GW.isModern})
    raid25:AddOptionDropdown(L["Show Dispel Type Border"], L["Outlines the whole frame in the dispel type color - on every debuff with a dispel type, or only on those you can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.raid25.dispelBorder", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.raid25.enabled"] = true}})
    CreateIgnoredAuraSection(raid25, "raid25", "groupFrames.raid25.ignoredAuras", "groupFrames.raid25.enabled")

    --fader
    raid25:AddGroupHeader(L["Fader"])
    raid25:AddOption(L["Range"], nil, {getterSetter = "groupFrames.raid25.faderRange", callback = function() GW.UpdateGridSettings("raid25") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}, groupHeaderName = L["Fader"]})

    raid25:AddOptionDropdown(L["Fader"], GW.FADER_DROPDOWN_DESC, {
        getterSetter = "groupFrames.raid25.fader", callback = function() GW.UpdateGridSettings("raid25") end, optionsList = select(1, GW.GetFaderDropdownOptions()), optionNames = select(2, GW.GetFaderDropdownOptions()), optionTooltips = select(3, GW.GetFaderDropdownOptions()), tooltipType = "text", dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true, ["groupFrames.raid25.faderRange"] = false}, checkbox = true, groupHeaderName = L["Fader"]
    })
    raid25:AddOptionSlider(L["Smooth"], nil, { getterSetter = "groupFrames.raid25.fader.smooth", callback = function() UpdateGridSettingsThrottled("raid25") end, min = 0, max = 3, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionSlider(L["Min Alpha"], nil, { getterSetter = "groupFrames.raid25.fader.minAlpha", callback = function() UpdateGridSettingsThrottled("raid25") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionSlider(L["Max Alpha"], nil, { getterSetter = "groupFrames.raid25.fader.maxAlpha", callback = function() UpdateGridSettingsThrottled("raid25") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})

    -- Size and Positions
    raid25:AddGroupHeader( L["Size and Positions"])
    raid25:AddOptionDropdown(L["Set Raid Growth Direction"], L["Set the grow direction for raid frames."], { getterSetter = "groupFrames.raid25.grow", callback = function() GW.UpdateGridSettings("raid25", true) end, optionsList = grow, optionNames = MapTable(
        grow,
        function(dir)
            local g1, g2 = strsplit("+", dir)
            return L["%s and then %s"]:format(L[StrLower(g1, 2)], L[StrLower(g2, 2)])
        end
   ), dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})

    raid25:AddOptionSlider(L["Groups Per Row/Column"], nil, { getterSetter = "groupFrames.raid25.groupsPerColumn", callback = function() UpdateGridSettingsThrottled("raid25", true) end, min = 1, max = 5, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionSlider(L["Set Raid Unit Width"], L["Set the width of the raid units."], { getterSetter = "groupFrames.raid25.width", callback = function() UpdateGridSettingsThrottled("raid25", false, true) end, min = 45, max = 300, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionSlider(L["Set Raid Unit Height"], L["Set the height of the raid units."], { getterSetter = "groupFrames.raid25.height", callback = function() UpdateGridSettingsThrottled("raid25", false, true) end, min = 15, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionSlider(L["Horizontal Spacing"], nil, { getterSetter = "groupFrames.raid25.horizontalSpacing", callback = function() UpdateGridSettingsThrottled("raid25", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionSlider(L["Vertical Spacing"], nil, { getterSetter = "groupFrames.raid25.verticalSpacing", callback = function() UpdateGridSettingsThrottled("raid25", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionSlider(L["Group Spacing"], L["Additional spacing between each individual group."], { getterSetter = "groupFrames.raid25.groupSpacing", callback = function() UpdateGridSettingsThrottled("raid25", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})

    -- Sorting
    raid25:AddGroupHeader(L["Grouping & Sorting"])
    raid25:AddOption(L["Raid-Wide Sorting"], L["Enabling this allows raid-wide sorting however you will not be able to distinguish between groups."], {getterSetter = "groupFrames.raid25.wideSorting", callback = function() UpdateGridSettingsAndRefreshPreview("raid25", false, true) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionDropdown(L["Group By"], L["Set the order that the group will sort."], { getterSetter = "groupFrames.raid25.groupBy", callback = function() UpdateGridSettingsAndRefreshPreview("raid25", true) end, optionsList = {"CLASS", "GROUP", "INDEX", "NAME", "ROLE"}, optionNames = {CLASS, GROUP, "Index", NAME, ROLE}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionDropdown(L["Sort Direction"], nil, { getterSetter = "groupFrames.raid25.sortDirection", callback = function() UpdateGridSettingsAndRefreshPreview("raid25", true) end, optionsList = {"ASC", "DESC"}, optionNames = {L["Ascending"], L["Descending"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
    raid25:AddOptionDropdown(L["Sort Method"], nil, { getterSetter = "groupFrames.raid25.sortMethod", callback = function() UpdateGridSettingsAndRefreshPreview("raid25", true) end, optionsList = {"INDEX", "NAME"}, optionNames = {L["Index"], NAME}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true, ["groupFrames.raid25.groupBy"] = {"CLASS", "GROUP", "NAME", "ROLE"}}})

    CreateClassSortebalList(raid25, "groupFrames.raid25.groupByClassOrder", "groupFrames.raid25.groupBy")

    raid25:AddGroupHeader(L["Design Texts"])
    raid25:AddOptionTagDesigner(L["Design Texts"], L["Build the name line and the health text from blocks."], {target = GW.GetGridTextTarget("raid25"), dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid25.enabled"] = true}})
end

local function LoadRaid40Profile()
    local raid40 = GW.CreateSettingsPanel("raid40", L["Group Frames"], RAID..": 40")

    raid40.preview = GridPreviewOnClick("raid40")
    raid40.previewEnabled = function() return GW.settings.groupFrames.enabled and GW.settings.groupFrames.raid40.enabled end

    raid40:AddOptionNote(format(L["Group frames are disabled entirely: enable them under %s."], L["Group Frames"] .. " - " .. GENERAL), {
        isVisible = function() return GW.settings.groupFrames.enabled ~= true end,
        group = "gridPageNote",
    })
    raid40:AddOption(ENABLE, L["Display a separate raid grid for groups from 26 to 40 players"], {getterSetter = "groupFrames.raid40.enabled", isMasterToggle = true, callback = function(value) GW.UpdateGridSettings("raid40", nil, true) end, dependence = {["groupFrames.enabled"] = true}})
    raid40:AddOption(RAID_USE_CLASS_COLORS, L["Use the class color instead of class icons."], {getterSetter = "groupFrames.raid40.classColor", callback = function() GW.UpdateGridSettings("raid40") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, group = "gridClass"})
    raid40:AddOption(L["Hide class icon"], nil, {getterSetter = "groupFrames.raid40.hideClassIcon", callback = function() GW.UpdateGridSettings("raid40") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true, ["groupFrames.raid40.classColor"] = false}, group = "gridClass"})

    raid40:AddOption(RAID_TARGET_ICON, L["Displays the Target Markers on the Raid Unit Frames"], {getterSetter = "groupFrames.raid40.unitMarkers", callback = function() GW.UpdateGridSettings("raid40") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, group = "gridIcons"})

    raid40:AddOption(L["Show absorb bar"], nil, {getterSetter = "groupFrames.raid40.showAbsorbBar", callback = function() GW.UpdateGridSettings("raid40") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, hidden = GW.Classic or GW.TBC, group = "gridBars"})
    raid40:AddOptionDropdown(DISPLAY_POWER_BARS, L["Display the power bars on the raid units."], {getterSetter = "groupFrames.raid40.showPowerBar", callback = function() GW.UpdateGridSettings("raid40") end, optionsList = {"NONE", "HEALER", "ALL"}, optionNames = {NONE, HEALER, ALL}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, group = "gridBars"})
    raid40:AddOptionDropdown(L["Healthbar texture"], nil, { getterSetter = "groupFrames.raid40.healthBarTexture", callback = function() GW.UpdateGridSettings("raid40") end, optionsList = statusBarTexturesOptions, optionNames = statusBarTexturesLables, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, group = "gridBars"})

    raid40:AddOptionDropdown(L["Show Aura Tooltips"], L["Show tooltips of buffs and debuffs."], { getterSetter = "groupFrames.raid40.auraTooltipInCombat", callback = function() GW.UpdateGridSettings("raid40") end, optionsList = {"ALWAYS", "NEVER", "IN_COMBAT", "OUT_COMBAT"}, optionNames = {ALWAYS, NEVER, GARRISON_LANDING_STATUS_MISSION_COMBAT, L["Out of combat"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, group = "gridMisc"})

    raid40:AddOption(L["Start Near Center"], L["The initial group will start near the center and grow out."], {getterSetter = "groupFrames.raid40.anchorFromCenter", callback = function() GW.UpdateGridSettings("raid40", true) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, group = "gridLayout"})

    local dirs, grow = {"Down", "Up", "Right", "Left"}, {}
    for i in pairs(dirs) do
        local k = i <= 2 and 3 or 1
        for j = k, k + 1 do
            tinsert(grow, StrUpper(dirs[i] .. "+" .. dirs[j]))
        end
    end

    CreateAuraFilterSection(raid40, "raid40", "groupFrames.raid40.buffFilter", "groupFrames.raid40.debuffFilter", "groupFrames.raid40.showBuffs", "groupFrames.raid40.showDebuffs", "groupFrames.raid40.enabled")
    raid40:AddOption(DISPLAY_ONLY_DISPELLABLE_DEBUFFS, L["Only displays the debuffs that you are able to dispel."], {getterSetter = "groupFrames.raid40.onlyDispellableDebuffs", callback = function() GW.UpdateGridSettings("raid40") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true, ["groupFrames.raid40.showDebuffs"] = true}, groupHeaderName = L["Debuffs"]})
    raid40:AddOption(L["Dungeon & Raid Debuffs"], L["Show important Dungeon & Raid debuffs"], {getterSetter = "groupFrames.raid40.showRaidInstanceDebuffs", callback = function() GW.UpdateGridSettings("raid40") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, groupHeaderName = L["Debuffs"]})
    raid40:AddOption(L["Pandemic Highlight"], L["Highlights your own auras while they are inside their refresh window, where refreshing adds the remaining time on top."], {getterSetter = "groupFrames.raid40.pandemicHighlight", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, hidden = not GW.isModern})
    raid40:AddOptionDropdown(L["Show Dispel Type Icon"], L["Shows the dispel type as a small icon in the corner of the aura - on every aura with a dispel type, or only on those your group can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]},
        getterSetter = "groupFrames.raid40.dispelIcon", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, hidden = not GW.isModern
    })
    raid40:AddOptionDropdown(L["Show Dispel Type Border"], L["Outlines the whole frame in the dispel type color - on every debuff with a dispel type, or only on those you can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]},
        getterSetter = "groupFrames.raid40.dispelBorder", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}
    })
    CreateIgnoredAuraSection(raid40, "raid40", "groupFrames.raid40.ignoredAuras", "groupFrames.raid40.enabled")

    --fader
    raid40:AddGroupHeader(L["Fader"])
    raid40:AddOption(L["Range"], nil, {getterSetter = "groupFrames.raid40.faderRange", callback = function() GW.UpdateGridSettings("raid40") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}, groupHeaderName = L["Fader"]})
    raid40:AddOptionDropdown(L["Fader"], GW.FADER_DROPDOWN_DESC, {
        getterSetter = "groupFrames.raid40.fader", callback = function() GW.UpdateGridSettings("raid40") end, optionsList = select(1, GW.GetFaderDropdownOptions()), optionNames = select(2, GW.GetFaderDropdownOptions()), optionTooltips = select(3, GW.GetFaderDropdownOptions()), tooltipType = "text", dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true, ["groupFrames.raid40.faderRange"] = false}, checkbox = true, groupHeaderName = L["Fader"]
    })
    raid40:AddOptionSlider(L["Smooth"], nil, { getterSetter = "groupFrames.raid40.fader.smooth", callback = function() UpdateGridSettingsThrottled("raid40") end, min = 0, max = 3, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true}})
    raid40:AddOptionSlider(L["Min Alpha"], nil, { getterSetter = "groupFrames.raid40.fader.minAlpha", callback = function() UpdateGridSettingsThrottled("raid40") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true}})
    raid40:AddOptionSlider(L["Max Alpha"], nil, { getterSetter = "groupFrames.raid40.fader.maxAlpha", callback = function() UpdateGridSettingsThrottled("raid40") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true}})

    -- Size and Positions
    raid40:AddGroupHeader(L["Size and Positions"])
    raid40:AddOptionDropdown(L["Set Raid Growth Direction"], L["Set the grow direction for raid frames."], { getterSetter = "groupFrames.raid40.grow", callback = function() GW.UpdateGridSettings("raid40", true) end, optionsList = grow, optionNames = MapTable(
        grow,
        function(dir)
            local g1, g2 = strsplit("+", dir)
            return L["%s and then %s"]:format(L[StrLower(g1, 2)], L[StrLower(g2, 2)])
        end
   ), dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})

    raid40:AddOptionSlider(L["Groups Per Row/Column"], nil, { getterSetter = "groupFrames.raid40.groupsPerColumn", callback = function() UpdateGridSettingsThrottled("raid40", true) end, min = 1, max = 8, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})
    raid40:AddOptionSlider(L["Set Raid Unit Width"], L["Set the width of the raid units."], { getterSetter = "groupFrames.raid40.width", callback = function() UpdateGridSettingsThrottled("raid40", false, true) end, min = 45, max = 300, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})
    raid40:AddOptionSlider(L["Set Raid Unit Height"], L["Set the height of the raid units."], { getterSetter = "groupFrames.raid40.height", callback = function() UpdateGridSettingsThrottled("raid40", false, true) end, min = 15, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})
    raid40:AddOptionSlider(L["Horizontal Spacing"], nil, { getterSetter = "groupFrames.raid40.horizontalSpacing", callback = function() UpdateGridSettingsThrottled("raid40", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})
    raid40:AddOptionSlider(L["Vertical Spacing"], nil, { getterSetter = "groupFrames.raid40.verticalSpacing", callback = function() UpdateGridSettingsThrottled("raid40", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})
    raid40:AddOptionSlider(L["Group Spacing"], L["Additional spacing between each individual group."], { getterSetter = "groupFrames.raid40.groupSpacing", callback = function() UpdateGridSettingsThrottled("raid40", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence ={["groupFrames.enabled"] = true}})

    -- Sorting
    raid40:AddGroupHeader(L["Grouping & Sorting"])
    raid40:AddOption(L["Raid-Wide Sorting"], L["Enabling this allows raid-wide sorting however you will not be able to distinguish between groups."], {getterSetter = "groupFrames.raid40.wideSorting", callback = function() UpdateGridSettingsAndRefreshPreview("raid40", false, true) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})
    raid40:AddOptionDropdown(L["Group By"], L["Set the order that the group will sort."], { getterSetter = "groupFrames.raid40.groupBy", callback = function() UpdateGridSettingsAndRefreshPreview("raid40", true) end, optionsList = {"CLASS", "GROUP", "INDEX", "NAME", "ROLE"}, optionNames = {CLASS, GROUP, "Index", NAME, ROLE}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})
    raid40:AddOptionDropdown(L["Sort Direction"], nil, { getterSetter = "groupFrames.raid40.sortDirection", callback = function() UpdateGridSettingsAndRefreshPreview("raid40", true) end, optionsList = {"ASC", "DESC"}, optionNames = {L["Ascending"], L["Descending"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})
    raid40:AddOptionDropdown(L["Sort Method"], nil, { getterSetter = "groupFrames.raid40.sortMethod", callback = function() UpdateGridSettingsAndRefreshPreview("raid40", true) end, optionsList = {"INDEX", "NAME"}, optionNames = {L["Index"], NAME}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true, ["groupFrames.raid40.groupBy"] = {"CLASS", "GROUP", "NAME", "ROLE"}}})
    CreateClassSortebalList(raid40, "groupFrames.raid40.groupByClassOrder", "groupFrames.raid40.groupBy")

    raid40:AddGroupHeader(L["Design Texts"])
    raid40:AddOptionTagDesigner(L["Design Texts"], L["Build the name line and the health text from blocks."], {target = GW.GetGridTextTarget("raid40"), dependence = {["groupFrames.enabled"] = true, ["groupFrames.raid40.enabled"] = true}})
end

local function LoadMaintankProfile()
    local tank = GW.CreateSettingsPanel("raid_maintank", L["Group Frames"], MAINTANK)

    tank.preview = GridPreviewOnClick("maintank")
    tank.previewEnabled = function() return GW.settings.groupFrames.maintank.enabled end

    tank:AddOptionNote(format(L["Group frames are disabled entirely: enable them under %s."], L["Group Frames"] .. " - " .. GENERAL), {
        isVisible = function() return GW.settings.groupFrames.enabled ~= true end,
        group = "gridPageNote",
    })
    tank:AddOption(ENABLE, L["Enable Maintank grid"], {getterSetter = "groupFrames.maintank.enabled", isMasterToggle = true, callback = function(value) GW.UpdateGridSettings("maintank", nil, true) end, dependence = {["groupFrames.enabled"] = true}})
    tank:AddOption(RAID_USE_CLASS_COLORS, L["Use the class color instead of class icons."], {getterSetter = "groupFrames.maintank.classColor", callback = function() GW.UpdateGridSettings("maintank") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}, group = "gridClass"})
    tank:AddOption(L["Hide class icon"], nil, {getterSetter = "groupFrames.maintank.hideClassIcon", callback = function() GW.UpdateGridSettings("maintank") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true, ["groupFrames.maintank.classColor"] = false}, group = "gridClass"})

    tank:AddOption(RAID_TARGET_ICON, L["Displays the Target Markers on the Raid Unit Frames"], {getterSetter = "groupFrames.maintank.unitMarkers", callback = function() GW.UpdateGridSettings("maintank") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}, group = "gridIcons"})

    tank:AddOption(L["Show absorb bar"], nil, {getterSetter = "groupFrames.maintank.showAbsorbBar", callback = function() GW.UpdateGridSettings("maintank") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}, hidden = GW.Classic or GW.TBC, group = "gridBars"})
    tank:AddOptionDropdown(L["Healthbar texture"], nil, { getterSetter = "groupFrames.maintank.healthBarTexture", callback = function() GW.UpdateGridSettings("maintank") end, optionsList = statusBarTexturesOptions, optionNames = statusBarTexturesLables, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}, group = "gridBars"})

    tank:AddOptionDropdown(L["Show Aura Tooltips"], L["Show tooltips of buffs and debuffs."], { getterSetter = "groupFrames.maintank.auraTooltipInCombat", callback = function() GW.UpdateGridSettings("maintank") end, optionsList = {"ALWAYS", "NEVER", "IN_COMBAT", "OUT_COMBAT"}, optionNames = {ALWAYS, NEVER, GARRISON_LANDING_STATUS_MISSION_COMBAT, L["Out of combat"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}, group = "gridMisc"})

    local dirs, grow = {"Down", "Up", "Right", "Left"}, {}
    for i in pairs(dirs) do
        local k = i <= 2 and 3 or 1
        for j = k, k + 1 do
            tinsert(grow, StrUpper(dirs[i] .. "+" .. dirs[j]))
        end
    end

    CreateAuraFilterSection(tank, "maintank", "groupFrames.maintank.buffFilter", "groupFrames.maintank.debuffFilter", "groupFrames.maintank.showBuffs", "groupFrames.maintank.showDebuffs", "groupFrames.maintank.enabled")
    tank:AddOption(DISPLAY_ONLY_DISPELLABLE_DEBUFFS, L["Only displays the debuffs that you are able to dispel."], {getterSetter = "groupFrames.maintank.onlyDispellableDebuffs", callback = function() GW.UpdateGridSettings("maintank") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true, ["groupFrames.maintank.showDebuffs"] = true}, groupHeaderName = L["Debuffs"]})
    tank:AddOption(L["Dungeon & Raid Debuffs"], L["Show important Dungeon & Raid debuffs"], {getterSetter = "groupFrames.maintank.showRaidInstanceDebuffs", callback = function() GW.UpdateGridSettings("maintank") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}, groupHeaderName = L["Debuffs"]})
    tank:AddOption(L["Pandemic Highlight"], L["Highlights your own auras while they are inside their refresh window, where refreshing adds the remaining time on top."], {getterSetter = "groupFrames.maintank.pandemicHighlight", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.maintank.enabled"] = true}, hidden = not GW.isModern})
    tank:AddOptionDropdown(L["Show Dispel Type Icon"], L["Shows the dispel type as a small icon in the corner of the aura - on every aura with a dispel type, or only on those your group can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.maintank.dispelIcon", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.maintank.enabled"] = true}, hidden = not GW.isModern})
    tank:AddOptionDropdown(L["Show Dispel Type Border"], L["Outlines the whole frame in the dispel type color - on every debuff with a dispel type, or only on those you can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.maintank.dispelBorder", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.maintank.enabled"] = true}})
    CreateIgnoredAuraSection(tank, "maintank", "groupFrames.maintank.ignoredAuras", "groupFrames.maintank.enabled")

    --fader
    tank:AddGroupHeader(L["Fader"])
    tank:AddOption(L["Range"], nil, {getterSetter = "groupFrames.maintank.faderRange", callback = function() GW.UpdateGridSettings("maintank") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}, groupHeaderName = L["Fader"]})
    tank:AddOptionDropdown(L["Fader"], GW.FADER_DROPDOWN_DESC, {
        getterSetter = "groupFrames.maintank.fader",
        callback = function() GW.UpdateGridSettings("maintank") end,
        optionsList = select(1, GW.GetFaderDropdownOptions()),
        optionNames = select(2, GW.GetFaderDropdownOptions()), optionTooltips = select(3, GW.GetFaderDropdownOptions()), tooltipType = "text",
        dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true, ["groupFrames.maintank.faderRange"] = false},
        checkbox = true,
        groupHeaderName = L["Fader"]
    })
    tank:AddOptionSlider(L["Smooth"], nil, { getterSetter = "groupFrames.maintank.fader.smooth", callback = function() UpdateGridSettingsThrottled("maintank") end, min = 0, max = 3, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}})
    tank:AddOptionSlider(L["Min Alpha"], nil, { getterSetter = "groupFrames.maintank.fader.minAlpha", callback = function() UpdateGridSettingsThrottled("maintank") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}})
    tank:AddOptionSlider(L["Max Alpha"], nil, { getterSetter = "groupFrames.maintank.fader.maxAlpha", callback = function() UpdateGridSettingsThrottled("maintank") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}})

    -- Size and Positions
    tank:AddGroupHeader( L["Size and Positions"])
    tank:AddOptionDropdown(L["Set Raid Growth Direction"], L["Set the grow direction for raid frames."], { getterSetter = "groupFrames.maintank.grow", callback = function() GW.UpdateGridSettings("maintank", true) end, optionsList = grow, optionNames = MapTable(
        grow,
        function(dir)
            local g1, g2 = strsplit("+", dir)
            return L["%s and then %s"]:format(L[StrLower(g1, 2)], L[StrLower(g2, 2)])
        end
   ), dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}})

    tank:AddOptionSlider(L["Set Raid Unit Width"], L["Set the width of the raid units."], { getterSetter = "groupFrames.maintank.width", callback = function() UpdateGridSettingsThrottled("maintank", false, true) end, min = 45, max = 300, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}})
    tank:AddOptionSlider(L["Set Raid Unit Height"], L["Set the height of the raid units."], { getterSetter = "groupFrames.maintank.height", callback = function() UpdateGridSettingsThrottled("maintank", false, true) end, min = 15, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}})
    tank:AddOptionSlider(L["Horizontal Spacing"], nil, { getterSetter = "groupFrames.maintank.horizontalSpacing", callback = function() UpdateGridSettingsThrottled("maintank", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}})
    tank:AddOptionSlider(L["Vertical Spacing"], nil, { getterSetter = "groupFrames.maintank.verticalSpacing", callback = function() UpdateGridSettingsThrottled("maintank", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}})

    tank:AddGroupHeader(L["Design Texts"])
    tank:AddOptionTagDesigner(L["Design Texts"], L["Build the name line and the health text from blocks."], {target = GW.GetGridTextTarget("maintank"), dependence = {["groupFrames.enabled"] = true, ["groupFrames.maintank.enabled"] = true}})
end

local function LoadRaidPetProfile()
    local p = GW.CreateSettingsPanel("raid_pet", L["Group Frames"], PET)

    p.preview = GridPreviewOnClick("raidPet")
    p.previewEnabled = function() return GW.settings.groupFrames.raidPet.enabled end

    p:AddOptionNote(format(L["Group frames are disabled entirely: enable them under %s."], L["Group Frames"] .. " - " .. GENERAL), {
        isVisible = function() return GW.settings.groupFrames.enabled ~= true end,
        group = "gridPageNote",
    })
    p:AddOption(ENABLE, L["Show a separate grid for raid pets"], {getterSetter = "groupFrames.raidPet.enabled", isMasterToggle = true, callback = function(value) GW.UpdateGridSettings("raidPet", nil, true) end, dependence = {["groupFrames.enabled"] = true}})
    p:AddOption(RAID_TARGET_ICON, L["Displays the Target Markers on the Raid Unit Frames"], {getterSetter = "groupFrames.raidPet.unitMarkers", callback = function() GW.UpdateGridSettings("raidPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}, group = "gridIcons"})

    p:AddOption(L["Show absorb bar"], nil, {getterSetter = "groupFrames.raidPet.showAbsorbBar", callback = function() GW.UpdateGridSettings("raidPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}, hidden = GW.Classic or GW.TBC, group = "gridBars"})
    p:AddOptionDropdown(L["Healthbar texture"], nil, { getterSetter = "groupFrames.raidPet.healthBarTexture", callback = function() GW.UpdateGridSettings("raidPet") end, optionsList = statusBarTexturesOptions, optionNames = statusBarTexturesLables, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}, group = "gridBars"})

    p:AddOptionDropdown(L["Show Aura Tooltips"], L["Show tooltips of buffs and debuffs."], { getterSetter = "groupFrames.raidPet.auraTooltipInCombat", callback = function() GW.UpdateGridSettings("raidPet") end, optionsList = {"ALWAYS", "NEVER", "IN_COMBAT", "OUT_COMBAT"}, optionNames = {ALWAYS, NEVER, GARRISON_LANDING_STATUS_MISSION_COMBAT, L["Out of combat"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}, group = "gridMisc"})

    p:AddOption(L["Start Near Center"], L["The initial group will start near the center and grow out."], {getterSetter = "groupFrames.raidPet.anchorFromCenter", callback = function() GW.UpdateGridSettings("raidPet", true) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}, group = "gridLayout"})

    local dirs, grow = {"Down", "Up", "Right", "Left"}, {}
    for i in pairs(dirs) do
        local k = i <= 2 and 3 or 1
        for j = k, k + 1 do
            tinsert(grow, StrUpper(dirs[i] .. "+" .. dirs[j]))
        end
    end

    CreateAuraFilterSection(p, "raidPet", "groupFrames.raidPet.buffFilter", "groupFrames.raidPet.debuffFilter", "groupFrames.raidPet.showBuffs", "groupFrames.raidPet.showDebuffs", "groupFrames.raidPet.enabled")
    p:AddOption(DISPLAY_ONLY_DISPELLABLE_DEBUFFS, L["Only displays the debuffs that you are able to dispel."], {getterSetter = "groupFrames.raidPet.onlyDispellableDebuffs", callback = function() GW.UpdateGridSettings("raidPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true, ["groupFrames.raidPet.showDebuffs"] = true}, groupHeaderName = L["Debuffs"]})
    p:AddOption(L["Dungeon & Raid Debuffs"], L["Show important Dungeon & Raid debuffs"], {getterSetter = "groupFrames.raidPet.showRaidInstanceDebuffs", callback = function() GW.UpdateGridSettings("raidPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}, groupHeaderName = L["Debuffs"]})
    p:AddOption(L["Pandemic Highlight"], L["Highlights your own auras while they are inside their refresh window, where refreshing adds the remaining time on top."], {getterSetter = "groupFrames.raidPet.pandemicHighlight", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.raidPet.enabled"] = true}, hidden = not GW.isModern})
    p:AddOptionDropdown(L["Show Dispel Type Icon"], L["Shows the dispel type as a small icon in the corner of the aura - on every aura with a dispel type, or only on those your group can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.raidPet.dispelIcon", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.raidPet.enabled"] = true}, hidden = not GW.isModern})
    CreateIgnoredAuraSection(p, "raidPet", "groupFrames.raidPet.ignoredAuras", "groupFrames.raidPet.enabled")

    --fader
    p:AddGroupHeader(L["Fader"])
    p:AddOption(L["Range"], nil, {getterSetter = "groupFrames.raidPet.faderRange", callback = function() GW.UpdateGridSettings("raidPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}, groupHeaderName = L["Fader"]})
    p:AddOptionDropdown(L["Fader"], GW.FADER_DROPDOWN_DESC, {
        getterSetter = "groupFrames.raidPet.fader", callback = function() GW.UpdateGridSettings("raidPet") end, optionsList = select(1, GW.GetFaderDropdownOptions()), optionNames = select(2, GW.GetFaderDropdownOptions()), optionTooltips = select(3, GW.GetFaderDropdownOptions()), tooltipType = "text", dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true, ["groupFrames.raidPet.faderRange"] = false}, checkbox = true, groupHeaderName = L["Fader"]
    })
    p:AddOptionSlider(L["Smooth"], nil, { getterSetter = "groupFrames.raidPet.fader.smooth", callback = function() UpdateGridSettingsThrottled("raidPet") end, min = 0, max = 3, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
    p:AddOptionSlider(L["Min Alpha"], nil, { getterSetter = "groupFrames.raidPet.fader.minAlpha", callback = function() UpdateGridSettingsThrottled("raidPet") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
    p:AddOptionSlider(L["Max Alpha"], nil, { getterSetter = "groupFrames.raidPet.fader.maxAlpha", callback = function() UpdateGridSettingsThrottled("raidPet") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})

    -- Size and Positions
    p:AddGroupHeader( L["Size and Positions"])
    p:AddOptionDropdown(L["Set Raid Growth Direction"], L["Set the grow direction for raid frames."], { getterSetter = "groupFrames.raidPet.grow", callback = function() GW.UpdateGridSettings("raidPet", true) end, optionsList = grow, optionNames = MapTable(
        grow,
        function(dir)
            local g1, g2 = strsplit("+", dir)
            return L["%s and then %s"]:format(L[StrLower(g1, 2)], L[StrLower(g2, 2)])
        end
   ), dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})

    p:AddOptionSlider(L["Groups Per Row/Column"], nil, { getterSetter = "groupFrames.raidPet.groupsPerColumn", callback = function() UpdateGridSettingsThrottled("raidPet", true) end, min = 1, max = 8, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
    p:AddOptionSlider(L["Set Raid Unit Width"], L["Set the width of the raid units."], { getterSetter = "groupFrames.raidPet.width", callback = function() UpdateGridSettingsThrottled("raidPet", false, true) end, min = 45, max = 300, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
    p:AddOptionSlider(L["Set Raid Unit Height"], L["Set the height of the raid units."], { getterSetter = "groupFrames.raidPet.height", callback = function() UpdateGridSettingsThrottled("raidPet", false, true) end, min = 15, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
    p:AddOptionSlider(L["Horizontal Spacing"], nil, { getterSetter = "groupFrames.raidPet.horizontalSpacing", callback = function() UpdateGridSettingsThrottled("raidPet", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
    p:AddOptionSlider(L["Vertical Spacing"], nil, { getterSetter = "groupFrames.raidPet.verticalSpacing", callback = function() UpdateGridSettingsThrottled("raidPet", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
    p:AddOptionSlider(L["Group Spacing"], L["Additional spacing between each individual group."], { getterSetter = "groupFrames.raidPet.groupSpacing", callback = function() UpdateGridSettingsThrottled("raidPet", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})

    -- Sorting
    p:AddGroupHeader(L["Grouping & Sorting"])
    p:AddOption(L["Raid-Wide Sorting"], L["Enabling this allows raid-wide sorting however you will not be able to distinguish between groups."], {getterSetter = "groupFrames.raidPet.wideSorting", callback = function() UpdateGridSettingsAndRefreshPreview("raidPet", false, true) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
    p:AddOptionDropdown(L["Sort Direction"], nil, { getterSetter = "groupFrames.raidPet.sortDirection", callback = function() UpdateGridSettingsAndRefreshPreview("raidPet", true) end, optionsList = {"ASC", "DESC"}, optionNames = {L["Ascending"], L["Descending"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
    p:AddOptionDropdown(L["Sort Method"], nil, { getterSetter = "groupFrames.raidPet.sortMethod", callback = function() UpdateGridSettingsAndRefreshPreview("raidPet", true) end, optionsList = {"INDEX", "NAME"}, optionNames = {L["Index"], NAME}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})

    p:AddGroupHeader(L["Design Texts"])
    p:AddOptionTagDesigner(L["Design Texts"], L["Build the name line and the health text from blocks."], {target = GW.GetGridTextTarget("raidPet"), dependence = {["groupFrames.enabled"] = true, ["groupFrames.raidPet.enabled"] = true}})
end
local function LoadPartyProfile()
    -- "Party Grid", not just "Party": the stylised party frames have their own page under
    -- Unitframes and users kept mixing the two up while both were labelled "Party"
    local party = GW.CreateSettingsPanel("raid_party", L["Group Frames"], L["Party Grid"])
    -- the grid is displayed both when it replaces the party frames and in "show both" mode,
    -- so the preview has to follow the same condition as the settings on this page
    local function IsPartyGridActive()
        return GW.settings.groupFrames.party.enabled == true or GW.settings.groupFrames.party.withPartyFrames == true
    end
    party.preview = GridPreviewOnClick("party")
    party.previewEnabled = IsPartyGridActive

    -- the whole page depends on {RAID_FRAMES = true, PARTY_GRID_ACTIVE = true}; these two notes
    -- name whichever of the two conditions is currently failing. RAID_FRAMES lives on the
    -- "Raid: 40" page, so without this the reason is invisible from here.
    party:AddOptionNote(format(L["Group frames are disabled entirely: enable them under %s."], L["Group Frames"] .. " - " .. GENERAL), {
        isVisible = function() return GW.settings.groupFrames.enabled ~= true end,
        group = "partyPageNote",
    })
    party:AddOptionNote(format(L["This grid is not in use: the stylised party frames are shown instead. Enable '%s' below to replace them with this grid."], USE_RAID_STYLE_PARTY_FRAMES), {
        isVisible = function() return GW.settings.groupFrames.enabled == true and not IsPartyGridActive() end,
        group = "partyPageNote",
    })
    party:AddOption(USE_RAID_STYLE_PARTY_FRAMES, OPTION_TOOLTIP_USE_RAID_STYLE_PARTY_FRAMES, {getterSetter = "groupFrames.party.enabled", callback = function(value) GW.UpdateGridSettings("party", false, true); GW.UpdatePlayerInPartySetting(value) end, isMasterToggle = true, dependence = {["groupFrames.enabled"] = true}})
    -- deliberately without a dependence: when this grid is off, every other option on this
    -- page is greyed out and this link is the only thing left that still explains why
    party:AddOptionButton(L["Go to the party frame settings"], L["The stylised party frames and the raid style party grid are two separate displays, each with its own settings page. This opens the other one."], {
        callback = function() GW.ShowSettingsHub("party_general") end,
        forceNewLine = true,
        group = "partyPageLink",
    })
    party:AddOption(RAID_USE_CLASS_COLORS, L["Use the class color instead of class icons."], {getterSetter = "groupFrames.party.classColor", callback = function() GW.UpdateGridSettings("party") end, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridClass"})
    party:AddOption(L["Hide class icon"], nil, {getterSetter = "groupFrames.party.hideClassIcon", callback = function() GW.UpdateGridSettings("party") end, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true, ["groupFrames.party.classColor"] = false}, group = "gridClass"})

    party:AddOption(RAID_TARGET_ICON, L["Displays the Target Markers on the Raid Unit Frames"], {getterSetter = "groupFrames.party.unitMarkers", callback = function() GW.UpdateGridSettings("party") end, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridIcons"})

    party:AddOption(L["Show absorb bar"], nil, {getterSetter = "groupFrames.party.showAbsorbBar", callback = function() GW.UpdateGridSettings("party") end, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, hidden = GW.Classic or GW.TBC, group = "gridBars"})
    party:AddOptionDropdown(DISPLAY_POWER_BARS, L["Display the power bars on the raid units."], {getterSetter = "groupFrames.party.showPowerBar", callback = function() GW.UpdateGridSettings("party") end, optionsList = {"NONE", "HEALER", "ALL"}, optionNames = {NONE, HEALER, ALL}, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridBars"})
    party:AddOptionDropdown(L["Healthbar texture"], nil, { getterSetter = "groupFrames.party.healthBarTexture", callback = function() GW.UpdateGridSettings("party") end, optionsList = statusBarTexturesOptions, optionNames = statusBarTexturesLables, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridBars"})

    party:AddOptionDropdown(L["Show Aura Tooltips"], L["Show tooltips of buffs and debuffs."], { getterSetter = "groupFrames.party.auraTooltipInCombat", callback = function() GW.UpdateGridSettings("party") end, optionsList = {"ALWAYS", "NEVER", "IN_COMBAT", "OUT_COMBAT"}, optionNames = {ALWAYS, NEVER, GARRISON_LANDING_STATUS_MISSION_COMBAT, L["Out of combat"]}, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridMisc"})

    party:AddOption(L["Start Near Center"], L["The initial group will start near the center and grow out."], {getterSetter = "groupFrames.party.anchorFromCenter", callback = function() GW.UpdateGridSettings("party", true) end, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridLayout"})
    party:AddOption(L["Player frame in group"], L["Show your player frame as part of the group"], {getterSetter = "groupFrames.party.showPlayer", callback = function() GW.UpdateGridSettings("party", true) end, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridLayout"})

    local dirs, grow = {"Down", "Up", "Right", "Left"}, {}
    for i in pairs(dirs) do
        local k = i <= 2 and 3 or 1
        for j = k, k + 1 do
            tinsert(grow, StrUpper(dirs[i] .. "+" .. dirs[j]))
        end
    end

    CreateAuraFilterSection(party, "party", "groupFrames.party.buffFilter", "groupFrames.party.debuffFilter", "groupFrames.party.showBuffs", "groupFrames.party.showDebuffs", "PARTY_GRID_ACTIVE")
    party:AddOption(DISPLAY_ONLY_DISPELLABLE_DEBUFFS, L["Only displays the debuffs that you are able to dispel."], {getterSetter = "groupFrames.party.onlyDispellableDebuffs", callback = function() GW.UpdateGridSettings("party") end, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true, ["groupFrames.party.showDebuffs"] = true}, groupHeaderName = L["Debuffs"]})
    party:AddOption(L["Dungeon & Raid Debuffs"], L["Show important Dungeon & Raid debuffs"], {getterSetter = "groupFrames.party.showRaidInstanceDebuffs", callback = function() GW.UpdateGridSettings("party") end, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, groupHeaderName = L["Debuffs"]})
    party:AddOption(L["Pandemic Highlight"], L["Highlights your own auras while they are inside their refresh window, where refreshing adds the remaining time on top."], {getterSetter = "groupFrames.party.pandemicHighlight", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["PARTY_GRID_ACTIVE"] = true}, hidden = not GW.isModern})
    party:AddOptionDropdown(L["Show Dispel Type Icon"], L["Shows the dispel type as a small icon in the corner of the aura - on every aura with a dispel type, or only on those your group can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.party.dispelIcon", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["PARTY_GRID_ACTIVE"] = true}, hidden = not GW.isModern})
    party:AddOptionDropdown(L["Show Dispel Type Border"], L["Outlines the whole frame in the dispel type color - on every debuff with a dispel type, or only on those you can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.party.dispelBorder", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["PARTY_GRID_ACTIVE"] = true}})
    CreateIgnoredAuraSection(party, "party", "groupFrames.party.ignoredAuras", "PARTY_GRID_ACTIVE")

    --fader
    party:AddGroupHeader(L["Fader"])
    party:AddOption(L["Range"], nil, {getterSetter = "groupFrames.party.faderRange", callback = function() GW.UpdateGridSettings("party") end, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, groupHeaderName = L["Fader"]})
    party:AddOptionDropdown(L["Fader"], GW.FADER_DROPDOWN_DESC, {
        getterSetter = "groupFrames.party.fader",
        callback = function() GW.UpdateGridSettings("party") end,
        optionsList = select(1, GW.GetFaderDropdownOptions()),
        optionNames = select(2, GW.GetFaderDropdownOptions()), optionTooltips = select(3, GW.GetFaderDropdownOptions()), tooltipType = "text",
        dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true, ["groupFrames.party.faderRange"] = false},
        checkbox = true,
        groupHeaderName = L["Fader"]
    })
    party:AddOptionSlider(L["Smooth"], nil, { getterSetter = "groupFrames.party.fader.smooth", callback = function() UpdateGridSettingsThrottled("party") end, min = 0, max = 3, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
    party:AddOptionSlider(L["Min Alpha"], nil, { getterSetter = "groupFrames.party.fader.minAlpha", callback = function() UpdateGridSettingsThrottled("party") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
    party:AddOptionSlider(L["Max Alpha"], nil, { getterSetter = "groupFrames.party.fader.maxAlpha", callback = function() UpdateGridSettingsThrottled("party") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence =  {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})

    -- Size and Positions
    party:AddGroupHeader(L["Size and Positions"])
    party:AddOptionDropdown(L["Set Raid Growth Direction"], L["Set the grow direction for raid frames."], { getterSetter = "groupFrames.party.grow", callback = function() GW.UpdateGridSettings("party", true) end, optionsList = grow, optionNames = MapTable(
        grow,
        function(dir)
            local g1, g2 = strsplit("+", dir)
            return L["%s and then %s"]:format(L[StrLower(g1, 2)], L[StrLower(g2, 2)])
        end
   ), dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})

    party:AddOptionSlider(L["Set Raid Unit Width"], L["Set the width of the raid units."], { getterSetter = "groupFrames.party.width", callback = function() UpdateGridSettingsThrottled("party", false, true) end, min = 45, max = 300, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
    party:AddOptionSlider(L["Set Raid Unit Height"], L["Set the height of the raid units."], { getterSetter = "groupFrames.party.height", callback = function() UpdateGridSettingsThrottled("party", false, true) end, min = 15, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
    party:AddOptionSlider(L["Horizontal Spacing"], nil, { getterSetter = "groupFrames.party.horizontalSpacing", callback = function() UpdateGridSettingsThrottled("party", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
    party:AddOptionSlider(L["Vertical Spacing"], nil, { getterSetter = "groupFrames.party.verticalSpacing", callback = function() UpdateGridSettingsThrottled("party", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
    -- Sorting
    party:AddGroupHeader(L["Grouping & Sorting"])
    party:AddOptionDropdown(L["Group By"], L["Set the order that the group will sort."], { getterSetter = "groupFrames.party.groupBy", callback = function() UpdateGridSettingsAndRefreshPreview("party", true) end, optionsList = {"CLASS", "GROUP", "INDEX", "NAME", "ROLE"}, optionNames = {CLASS, GROUP, "Index", NAME, ROLE}, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
    party:AddOptionDropdown(L["Sort Direction"], nil, { getterSetter = "groupFrames.party.sortDirection", callback = function() UpdateGridSettingsAndRefreshPreview("party", true) end, optionsList = {"ASC", "DESC"}, optionNames = {L["Ascending"], L["Descending"]}, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
    party:AddOptionDropdown(L["Sort Method"], nil, { getterSetter = "groupFrames.party.sortMethod", callback = function() UpdateGridSettingsAndRefreshPreview("party", true) end, optionsList = {"INDEX", "NAME"}, optionNames = {L["Index"], NAME}, dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true, ["groupFrames.party.groupBy"] = {"CLASS", "GROUP", "NAME", "ROLE"}}})
    CreateClassSortebalList(party, "groupFrames.party.groupByClassOrder", "groupFrames.party.groupBy")

    party:AddGroupHeader(L["Design Texts"])
    party:AddOptionTagDesigner(L["Design Texts"], L["Build the name line and the health text from blocks."], {target = GW.GetGridTextTarget("party"), dependence = {["groupFrames.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
end

local function LoadPartyPetProfile()
    local p = GW.CreateSettingsPanel("party_pet", L["Group Frames"], L["Party Grid"] .. ": " .. PET)

    p.preview = GridPreviewOnClick("partyPet")
    p.previewEnabled = function() return GW.settings.groupFrames.partyPet.enabled end

    p:AddOptionNote(format(L["Group frames are disabled entirely: enable them under %s."], L["Group Frames"] .. " - " .. GENERAL), {
        isVisible = function() return GW.settings.groupFrames.enabled ~= true end,
        group = "gridPageNote",
    })
    p:AddOption(ENABLE, L["Show a separate grid for party pets"], {getterSetter = "groupFrames.partyPet.enabled", isMasterToggle = true, callback = function(value) GW.UpdateGridSettings("partyPet", nil, true) end, dependence = {["groupFrames.enabled"] = true}})
    p:AddOption(RAID_TARGET_ICON, L["Displays the Target Markers on the Raid Unit Frames"], {getterSetter = "groupFrames.partyPet.unitMarkers", callback = function() GW.UpdateGridSettings("partyPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridIcons"})

    p:AddOption(L["Show absorb bar"], nil, {getterSetter = "groupFrames.partyPet.showAbsorbBar", callback = function() GW.UpdateGridSettings("partyPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, hidden = GW.Classic or GW.TBC, group = "gridBars"})
    p:AddOptionDropdown(L["Healthbar texture"], nil, { getterSetter = "groupFrames.partyPet.healthBarTexture", callback = function() GW.UpdateGridSettings("partyPet") end, optionsList = statusBarTexturesOptions, optionNames = statusBarTexturesLables, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridBars"})

    p:AddOptionDropdown(L["Show Aura Tooltips"], L["Show tooltips of buffs and debuffs."], { getterSetter = "groupFrames.partyPet.auraTooltipInCombat", callback = function() GW.UpdateGridSettings("partyPet") end, optionsList = {"ALWAYS", "NEVER", "IN_COMBAT", "OUT_COMBAT"}, optionNames = {ALWAYS, NEVER, GARRISON_LANDING_STATUS_MISSION_COMBAT, L["Out of combat"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}, group = "gridMisc"})

    p:AddOption(L["Start Near Center"], L["The initial group will start near the center and grow out."], {getterSetter = "groupFrames.partyPet.anchorFromCenter", callback = function() GW.UpdateGridSettings("partyPet", true) end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}, group = "gridLayout"})

    local dirs, grow = {"Down", "Up", "Right", "Left"}, {}
    for i in pairs(dirs) do
        local k = i <= 2 and 3 or 1
        for j = k, k + 1 do
            tinsert(grow, StrUpper(dirs[i] .. "+" .. dirs[j]))
        end
    end

    CreateAuraFilterSection(p, "partyPet", "groupFrames.partyPet.buffFilter", "groupFrames.partyPet.debuffFilter", "groupFrames.partyPet.showBuffs", "groupFrames.partyPet.showDebuffs", "groupFrames.partyPet.enabled")
    p:AddOption(DISPLAY_ONLY_DISPELLABLE_DEBUFFS, L["Only displays the debuffs that you are able to dispel."], {getterSetter = "groupFrames.partyPet.onlyDispellableDebuffs", callback = function() GW.UpdateGridSettings("partyPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true, ["groupFrames.partyPet.showDebuffs"] = true}, groupHeaderName = L["Debuffs"]})
    p:AddOption(L["Dungeon & Raid Debuffs"], L["Show important Dungeon & Raid debuffs"], {getterSetter = "groupFrames.partyPet.showRaidInstanceDebuffs", callback = function() GW.UpdateGridSettings("partyPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}, groupHeaderName = L["Debuffs"]})
    p:AddOption(L["Pandemic Highlight"], L["Highlights your own auras while they are inside their refresh window, where refreshing adds the remaining time on top."], {getterSetter = "groupFrames.partyPet.pandemicHighlight", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.partyPet.enabled"] = true}, hidden = not GW.isModern})
    p:AddOptionDropdown(L["Show Dispel Type Icon"], L["Shows the dispel type as a small icon in the corner of the aura - on every aura with a dispel type, or only on those your group can dispel."], {optionsList = {"OFF", "ALL", "DISPELLABLE"}, optionNames = {OFF, ALL, L["Only Dispellable"]}, getterSetter = "groupFrames.partyPet.dispelIcon", callback = function() GW.UpdateGridSettings("ALL", false) end, dependence = {["groupFrames.partyPet.enabled"] = true}, hidden = not GW.isModern})
    CreateIgnoredAuraSection(p, "partyPet", "groupFrames.partyPet.ignoredAuras", "groupFrames.partyPet.enabled")

    --fader
    p:AddGroupHeader(L["Fader"])
    p:AddOption(L["Range"], nil, {getterSetter = "groupFrames.partyPet.faderRange", callback = function() GW.UpdateGridSettings("partyPet") end, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}, groupHeaderName = L["Fader"]})
    p:AddOptionDropdown(L["Fader"], GW.FADER_DROPDOWN_DESC, {
        getterSetter = "groupFrames.partyPet.fader",
        callback = function() GW.UpdateGridSettings("partyPet") end,
        optionsList = select(1, GW.GetFaderDropdownOptions()),
        optionNames = select(2, GW.GetFaderDropdownOptions()), optionTooltips = select(3, GW.GetFaderDropdownOptions()), tooltipType = "text",
        dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true, ["groupFrames.partyPet.faderRange"] = false},
        checkbox = true,
        groupHeaderName = L["Fader"]
    })
    p:AddOptionSlider(L["Smooth"], nil, { getterSetter = "groupFrames.partyPet.fader.smooth", callback = function() UpdateGridSettingsThrottled("partyPet") end, min = 0, max = 3, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})
    p:AddOptionSlider(L["Min Alpha"], nil, { getterSetter = "groupFrames.partyPet.fader.minAlpha", callback = function() UpdateGridSettingsThrottled("partyPet") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})
    p:AddOptionSlider(L["Max Alpha"], nil, { getterSetter = "groupFrames.partyPet.fader.maxAlpha", callback = function() UpdateGridSettingsThrottled("partyPet") end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.01, groupHeaderName = L["Fader"], dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})

    -- Size and Positions
    p:AddGroupHeader( L["Size and Positions"])
    p:AddOptionDropdown(L["Set Raid Growth Direction"], L["Set the grow direction for raid frames."], { getterSetter = "groupFrames.partyPet.grow", callback = function() GW.UpdateGridSettings("partyPet", true) end, optionsList = grow, optionNames = MapTable(
        grow,
        function(dir)
            local g1, g2 = strsplit("+", dir)
            return L["%s and then %s"]:format(L[StrLower(g1, 2)], L[StrLower(g2, 2)])
        end
   ), dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})

    p:AddOptionSlider(L["Set Raid Unit Width"], L["Set the width of the raid units."], { getterSetter = "groupFrames.partyPet.width", callback = function() UpdateGridSettingsThrottled("partyPet", false, true) end, min = 45, max = 300, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})
    p:AddOptionSlider(L["Set Raid Unit Height"], L["Set the height of the raid units."], { getterSetter = "groupFrames.partyPet.height", callback = function() UpdateGridSettingsThrottled("partyPet", false, true) end, min = 15, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})
    p:AddOptionSlider(L["Horizontal Spacing"], nil, { getterSetter = "groupFrames.partyPet.horizontalSpacing", callback = function() UpdateGridSettingsThrottled("partyPet", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})
    p:AddOptionSlider(L["Vertical Spacing"], nil, { getterSetter = "groupFrames.partyPet.verticalSpacing", callback = function() UpdateGridSettingsThrottled("partyPet", true) end, min = -1, max = 100, decimalNumbers = 0, step = 1, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})

    -- Sorting
    p:AddGroupHeader(L["Grouping & Sorting"])
    p:AddOptionDropdown(L["Sort Direction"], nil, { getterSetter = "groupFrames.partyPet.sortDirection", callback = function() UpdateGridSettingsAndRefreshPreview("partyPet", true) end, optionsList = {"ASC", "DESC"}, optionNames = {L["Ascending"], L["Descending"]}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})
    p:AddOptionDropdown(L["Sort Method"], nil, { getterSetter = "groupFrames.partyPet.sortMethod", callback = function() UpdateGridSettingsAndRefreshPreview("partyPet", true) end, optionsList = {"INDEX", "NAME"}, optionNames = {L["Index"], NAME}, dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true,  ["PARTY_GRID_ACTIVE"] = true}})

    p:AddGroupHeader(L["Design Texts"])
    p:AddOptionTagDesigner(L["Design Texts"], L["Build the name line and the health text from blocks."], {target = GW.GetGridTextTarget("partyPet"), dependence = {["groupFrames.enabled"] = true, ["groupFrames.partyPet.enabled"] = true, ["PARTY_GRID_ACTIVE"] = true}})
end

local function LoadRaidPanel()
    LoadGeneralGridSettings()
    GW.LoadGroupAuraPanels()
    LoadRaid40Profile()
    LoadRaid25Profile()
    LoadRaid10Profile()
    LoadRaidPetProfile()
    LoadMaintankProfile()
    LoadPartyProfile()
    LoadPartyPetProfile()
end
GW.LoadRaidPanel = LoadRaidPanel
