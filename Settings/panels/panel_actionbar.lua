---@class GW2
local GW = select(2, ...)
local L = GW.L

local function LoadActionbarPanel()
    local general = GW.CreateSettingsPanel("actionbar_general", BINDING_HEADER_ACTIONBAR)
    local mainBar = GW.CreateSettingsPanel("actionbar_main", BINDING_HEADER_ACTIONBAR, L["Main Action Bar"])
    local extraBars = GW.CreateSettingsPanel("actionbar_extra", BINDING_HEADER_ACTIONBAR, BINDING_HEADER_MULTIACTIONBAR)
    local stanceBar = GW.CreateSettingsPanel("actionbar_stance", BINDING_HEADER_ACTIONBAR, HUD_EDIT_MODE_STANCE_BAR_LABEL or L["Stance Bar"])
    local totemBar = GW.CreateSettingsPanel("actionbar_totem", BINDING_HEADER_ACTIONBAR, L["Class Totems"])


    local barDependence = {["actionbars.enabled"] = true}
    if GW.isModern then
        barDependence["actionbars.barLayout"] = true
    end

    local hotkeyDependence = {["actionbars.enabled"] = true, ["actionbars.buttonAssignments"] = true}
    local macroNameDependence = {["actionbars.enabled"] = true, ["actionbars.showMacroNames"] = true}

    local function UpdateButtonTexts()
        GW.UpdateHotkeyPositions()
        GW.UpdateMainBarHot()
        GW.UpdateMultibarButtons()
        if GwPlayerPetFrame then
            GwPlayerPetFrame:UpdatePetBarButtons()
        end
    end

    -- position and offset of keybind and macro name, the placement puts them into the group of their bar
    local function AddButtonTextOptions(panel, key, placement)
        local function Options(setting, dependence, extra)
            local options = {getterSetter = key .. setting, callback = UpdateButtonTexts, dependence = dependence, incompatibleAddons = "Actionbars", group = placement.group, groupHeaderName = placement.groupHeaderName, tab = placement.tab}
            for k, v in pairs(extra) do
                options[k] = v
            end
            return options
        end
        local positions = {optionsList = {"TOP", "CENTER", "BOTTOM"}, optionNames = {L["Top"], L["Center"], L["Bottom"]}}
        local offset = {min = -20, max = 20, decimalNumbers = 0, step = 1}
        panel:AddOptionDropdown(L["Action Button Labels Position"], nil, Options("hotkeyPosition", hotkeyDependence, positions))
        panel:AddOptionSlider(L["X-Offset"], nil, Options("hotkeyX", hotkeyDependence, offset))
        panel:AddOptionSlider(L["Y-Offset"], nil, Options("hotkeyY", hotkeyDependence, offset))
        panel:AddOptionDropdown(L["Macro Name Position"], nil, Options("macroNamePosition", macroNameDependence, positions))
        panel:AddOptionSlider(L["X-Offset"], nil, Options("macroNameX", macroNameDependence, offset))
        panel:AddOptionSlider(L["Y-Offset"], nil, Options("macroNameY", macroNameDependence, offset))
    end

    local function AddBarPageNotes(panel)
        panel:AddOptionNote(format(L["The action bars are disabled entirely: enable them under %s."], BINDING_HEADER_ACTIONBAR .. " - " .. GENERAL), {
            isVisible = function() return GW.settings.actionbars.enabled ~= true end,
            group = "actionbarPageNote",
        })
        panel:AddOptionNote(format(L["The automatic bar layout is disabled: position, visibility and columns of these bars are managed by Blizzard's Edit Mode. Enable '%s' under %s to manage them here."], L["Automatic Bar Layout"], BINDING_HEADER_ACTIONBAR .. " - " .. GENERAL), {
            isVisible = function() return GW.isModern and GW.settings.actionbars.enabled == true and GW.settings.actionbars.barLayout ~= true end,
            group = "actionbarPageNote",
        })
    end

    -- GENERAL
    general:AddOption(ENABLE, L["Use the GW2 UI improved action bars."], {getterSetter = "actionbars.enabled", callback = function() GW.ShowRlPopup = true end, incompatibleAddons = "Actionbars", isMasterToggle = true, gamepadReplaced = true})
    general:AddOption(L["Automatic Bar Layout"], L["Enable or disable the automatic layout management of the primary action bars and associated frames (pet, buffs); required for auto bar fading and some other features"], { getterSetter = "actionbars.barLayout", callback = function() GW.ShowRlPopup = true end, dependence = {["actionbars.enabled"] = true}, incompatibleAddons = "Actionbars", hidden = not GW.isModern, group = "autoLayout"})
    general:AddOption(L["Add space for Healthglobe"], nil, { getterSetter = "actionbars.healthGlobeSpace", callback = function() GW.ShowRlPopup = true end, dependence = {["actionbars.enabled"] = true, ["actionbars.barLayout"] = false}, incompatibleAddons = "Actionbars", hidden = not GW.isModern, group = "autoLayout"})
    general:AddOption(L["Action Button Labels"], L["Enable or disable the action button assignment text"], { getterSetter = "actionbars.buttonAssignments", callback = function() GW.UpdateMainBarHot(); GW.UpdateMultibarButtons() end, dependence = {["actionbars.enabled"] = true}, incompatibleAddons = "Actionbars", group = "buttonText"})
    general:AddOption(L["Action Button Labels only on used slots"], L["Shows the assignments only on used slots"], { getterSetter = "actionbars.buttonAssignmentsUsedOnly", callback = function() GW.UpdateMainBarHot(); GW.UpdateMultibarButtons() end, dependence = {["actionbars.enabled"] = true, ["actionbars.buttonAssignments"] = true}, incompatibleAddons = "Actionbars", group = "buttonText"})
    general:AddOption(L["Show Macro Name"], L["Shows the macro name on the action button."], { getterSetter = "actionbars.showMacroNames", callback = function() GW.UpdateMainBarHot(); GW.UpdateMultibarButtons(); if GwPlayerPetFrame then GwPlayerPetFrame:UpdatePetBarButtons() end end, dependence = {["actionbars.enabled"] = true}, incompatibleAddons = "Actionbars", group = "buttonText"})

    general:AddOption(L["Hide Empty Slots"], L["Needs an own edit mode layout, Blizzard's preset layouts can not be changed."], { getterSetter = "actionbars.hideEmptySlots", callback = function() GW.ShowRlPopup = true end, dependence = barDependence, incompatibleAddons = "Actionbars", group = "emptySlots"})
    general:AddOptionSlider(L["Empty slots alpha"], L["Set the empty action bar slots alpha value."], { getterSetter = "actionbars.backgroundAlpha", callback = function() GW.UpdateMainBarHot(); GW.UpdateMultibarButtons(); GW.UpdateEmptySlots() end, isPercent = true, min = 0, max = 1, decimalNumbers = 1, step = 0.1, dependence = {["actionbars.enabled"] = true}, group = "emptySlots"})

    -- MAINBAR
    AddBarPageNotes(mainBar)
    mainBar:AddOptionSlider(L["Button Spacing"], nil, { getterSetter = "actionbars.mainbarMargin", callback = function() GW.UpdateMainBarHot() end, min = 0, max = 10, decimalNumbers = 1, step = 0.1, dependence = barDependence, group = "buttonAppearance"})

    mainBar:AddOptionDropdown(L["Main Bar Range Indicator"], nil, { getterSetter = "actionbars.rangeIndicator", callback = GW.UpdateMainBarHot, optionsList = {"NONE", "RED_INDICATOR", "RED_OVERLAY", "BOTH"}, optionNames = {NONE, L["%s Indicator"]:format(RED_GEM), L["Red Overlay"], STATUS_TEXT_BOTH}, dependence = {["actionbars.enabled"] = true}, incompatibleAddons = "Actionbars", group = "buttonAppearance"})
    mainBar:AddOptionDropdown(BINDING_HEADER_ACTIONBAR .. ": " .. SHOW, L["When the main action bar is shown."], { getterSetter = "actionbars.mainBar.fade", optionsList = {"ALWAYS", "INCOMBAT", "MOUSE_OVER"}, optionNames = {ALWAYS, GARRISON_LANDING_STATUS_MISSION_COMBAT, L["Only on Mouse Over"]}, dependence = barDependence, incompatibleAddons = "Actionbars", group = "barVisibility"})
    mainBar:AddOption(L["Hide While Mounted or in a Vehicle"], L["The main bar stays while it shows the skyriding, vehicle or possess abilities."], { getterSetter = "actionbars.mainBar.hideMounted", dependence = barDependence, incompatibleAddons = "Actionbars", group = "barVisibility"})
    local skyridingDependence = CopyTable(barDependence)
    skyridingDependence["actionbars.mainBar.hideMounted"] = true
    mainBar:AddOption(L["Also while skyriding"], nil, { getterSetter = "actionbars.mainBar.hideSkyriding", dependence = skyridingDependence, incompatibleAddons = "Actionbars", hidden = not GW.Retail, group = "barVisibility"})
    AddButtonTextOptions(mainBar, "actionbars.mainBar.", {group = "buttonText"})

    --EXTRABARS
    AddBarPageNotes(extraBars)
    extraBars:AddOptionSlider(L["Button Spacing"], nil, { getterSetter = "actionbars.multibarMargin", callback = function() GW.UpdateMultibarButtons() end, min = 0, max = 10, decimalNumbers = 1, step = 0.1, dependence = barDependence})

    local bars = {"MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7"}
    local function DrawBarPreview(frame, barName)
        local settings = GW.settings.actionbars.bars[barName]
        local columns, rows = GW.GetMultibarSize(settings)
        local step = settings.size + GW.settings.actionbars.multibarMargin
        local scale = math.min(28 / settings.size, 380 / (columns * step), (frame:GetHeight() - 16) / (rows * step))
        local size = settings.size * scale
        step = step * scale
        frame.slots = frame.slots or {}
        for i = 1, 12 do
            local slot = frame.slots[i]
            if not slot then
                slot = frame:CreateTexture(nil, "ARTWORK")
                slot:SetTexCoord(0.1, 0.9, 0.1, 0.9)
                slot.number = frame:CreateFontString(nil, "OVERLAY")
                slot.number:SetFont(UNIT_NAME_FONT, 10, "OUTLINE")
                slot.number:SetPoint("BOTTOMRIGHT", slot, -1, 1)
                slot.number:SetText(i)
                frame.slots[i] = slot
            end
            local column, row = GW.GetMultibarCell(settings, i)
            local button = _G[barName .. "Button" .. i]
            if button and button.icon:IsShown() then
                slot:SetTexture(button.icon:GetTexture())
            else
                slot:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/spelliconempty.png")
            end
            slot:SetSize(size, size)
            slot:SetPoint("TOPLEFT", frame, "LEFT", 8 + column * step, (rows / 2 - row) * step)
            slot:SetShown(i <= settings.numButtons)
            slot.number:SetShown(i <= settings.numButtons and size > 14)
        end
    end

    extraBars:AddOptionTabs(BINDING_HEADER_ACTIONBAR, {optionsList = bars, optionNames = {"2", "3", "4", "5", "6", "7", "8"}, preview = DrawBarPreview, dependence = barDependence, incompatibleAddons = "Actionbars", applyToAll = function()
        GW.UpdateMultibarButtons()
        GW.CombatQueue:RunOrQueue("multibar_visibility", GW.UpdateAllMultibarVisibility)
    end})

    local function AddExtraBarOptions(barName, barNumber)
        local header = OPTION_SHOW_ACTION_BAR:format(barNumber)
        local key = "actionbars.bars." .. barName .. "."
        extraBars:AddGroupHeader(header, {tab = barName})
        extraBars:AddOptionDropdown(SHOW, nil, { getterSetter = key .. "fade", callback = GW.UpdateAllMultibarVisibility, optionsList = {"ALWAYS", "INCOMBAT", "HIDE_IN_COMBAT", "MOUSE_OVER"}, optionNames = {ALWAYS, GARRISON_LANDING_STATUS_MISSION_COMBAT, HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING_OUT_OF_COMBAT, L["Only on Mouse Over"]}, dependence = barDependence, groupHeaderName = header, tab = barName, incompatibleAddons = "Actionbars"})
        extraBars:AddOption(L["Hide While Mounted or in a Vehicle"], nil, { getterSetter = key .. "hideMounted", callback = GW.UpdateAllMultibarVisibility, dependence = barDependence, groupHeaderName = header, tab = barName, incompatibleAddons = "Actionbars"})
        extraBars:AddOptionSlider(HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_ICONS, nil, { getterSetter = key .. "numButtons", callback = GW.UpdateMultibarButtons, min = 1, max = 12, decimalNumbers = 0, step = 1, dependence = barDependence, groupHeaderName = header, tab = barName, incompatibleAddons = "Actionbars"})
        extraBars:AddOptionDropdown(HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_COLUMNS, nil, { getterSetter = key .. "ButtonsPerRow", callback = GW.UpdateMultibarButtons, optionsList = {1, 2, 3, 4, 6, 12}, optionNames = {"1", "2", "3", "4", "6", "12"}, dependence = barDependence, groupHeaderName = header, tab = barName, incompatibleAddons = "Actionbars"})
        extraBars:AddOptionDropdown(HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION, nil, { getterSetter = key .. "orientation", callback = GW.UpdateMultibarButtons, optionsList = {"HORIZONTAL", "VERTICAL"}, optionNames = {HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_HORIZONTAL, HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_VERTICAL}, dependence = barDependence, groupHeaderName = header, tab = barName, incompatibleAddons = "Actionbars"})
        extraBars:AddOption(L["Invert"], nil, { getterSetter = key .. "invert", callback = GW.UpdateMultibarButtons, dependence = barDependence, groupHeaderName = header, tab = barName, incompatibleAddons = "Actionbars"})
        AddButtonTextOptions(extraBars, key, {groupHeaderName = header, tab = barName})
    end
    for i, barName in ipairs(bars) do
        AddExtraBarOptions(barName, i + 1)
    end

    -- STANCEBAR
    local stanceBarDependence = CopyTable(barDependence)
    stanceBarDependence["stanceBar.enabled"] = true
    AddBarPageNotes(stanceBar)
    stanceBar:AddOption(ENABLE, nil, { getterSetter = "stanceBar.enabled", isMasterToggle = true ,callback = function() if GwStanceBar then GwStanceBar:UpdateVisibility(); GwStanceBar:UpdateAlpha() end end, dependence = barDependence, incompatibleAddons = "Actionbars"})
    stanceBar:AddOptionDropdown(L["Growth Direction"], L["Set the growth direction of the stance bar."], {getterSetter = "stanceBar.growDirection", callback = function() if GwStanceBar then GwStanceBar:AdjustMaxStanceButtons() end end, optionsList = {"UP", "DOWN", "LEFT", "RIGHT"}, optionNames = {L["Up"], L["Down"], L["Left"], L["Right"]}, dependence = stanceBarDependence, incompatibleAddons = "Actionbars", group = "barLayout"})
    stanceBar:AddOptionSlider(L["Button Size"], nil, {getterSetter = "stanceBar.buttonSize", callback = function() if GwStanceBar then GwStanceBar:AdjustMaxStanceButtons() end end, min = 20, max = 60, decimalNumbers = 0, step = 1, dependence = stanceBarDependence, incompatibleAddons = "Actionbars", group = "barLayout"})
    stanceBar:AddOptionSlider(L["Button Spacing"], nil, {getterSetter = "stanceBar.spacing", callback = function() if GwStanceBar then GwStanceBar:AdjustMaxStanceButtons() end end, min = 0, max = 10, decimalNumbers = 0, step = 1, dependence = stanceBarDependence, incompatibleAddons = "Actionbars", group = "barLayout"})
    stanceBar:AddOptionSlider(L["Alpha"], nil, {getterSetter = "stanceBar.alpha", callback = function() if GwStanceBar then GwStanceBar:UpdateAlpha() end end, isPercent = true, min = 0, max = 1, decimalNumbers = 2, step = 0.05, dependence = stanceBarDependence, incompatibleAddons = "Actionbars", group = "barVisibility"})
    stanceBar:AddOption(L["Only on Mouse Over"], nil, {getterSetter = "stanceBar.mouseOver", callback = function() if GwStanceBar then GwStanceBar:UpdateAlpha() end end, dependence = stanceBarDependence, incompatibleAddons = "Actionbars", group = "barVisibility"})

    --TOTEMBAR
    totemBar:AddOption(ENABLE, nil, { getterSetter = "totemBar.enabled", isMasterToggle = true, callback = function() if GwTotemBar then GwTotemBar:UpdateVisibility() end end, dependence = {["unitframes.healthGlobe.enabled"] = true}, incompatibleAddons = "Actionbars"})
    totemBar:AddOptionDropdown(L["Sorting"], nil, { getterSetter = "totemBar.sortDirection", callback = function() if GwTotemBar then GwTotemBar:PositionAndSizeUpdate() end end, optionsList = {"ASC", "DSC"}, optionNames = {L["Ascending"], L["Descending"]}, dependence = {["unitframes.healthGlobe.enabled"] = true, ["totemBar.enabled"] = true}, incompatibleAddons = "Actionbars"})
    totemBar:AddOptionDropdown(L["Growth Direction"], nil, { getterSetter = "totemBar.growDirection", callback = function() if GwTotemBar then GwTotemBar:PositionAndSizeUpdate() end end, optionsList = {"HORIZONTAL", "VERTICAL"}, optionNames = {L["Horizontal"], L["Vertical"]}, dependence = {["unitframes.healthGlobe.enabled"] = true, ["totemBar.enabled"] = true}, incompatibleAddons = "Actionbars"})
    totemBar:AddOptionSlider(L["Button Spacing"], nil, {
        getterSetter = "totemBar.spacing",
        callback = function() if GwTotemBar then GwTotemBar:PositionAndSizeUpdate() end end,
        min = 0,
        max = 10,
        decimalNumbers = 0,
        step = 1,
        dependence = {["unitframes.healthGlobe.enabled"] = true, ["totemBar.enabled"] = true},
        incompatibleAddons = "Actionbars"
    })
    totemBar:AddOptionSlider(L["Button Size"], nil, {
        getterSetter = "totemBar.buttonSize",
        callback = function() if GwTotemBar then GwTotemBar:PositionAndSizeUpdate() end end,
        min = 20,
        max = 60,
        decimalNumbers = 0,
        step = 1,
        dependence = {["unitframes.healthGlobe.enabled"] = true, ["totemBar.enabled"] = true},
        incompatibleAddons = "Actionbars"
    })

    -- blizzards totem selection bar, only shamans on the clients that have it
    if GW.myclass == "SHAMAN" and MultiCastActionBarFrame then
        local totemSelection = GW.CreateSettingsPanel("actionbar_totemselection", BINDING_HEADER_ACTIONBAR, L["Totem Selection Bar"])
        -- loaded with our action bars, the automatic bar layout does not matter for it
        local totemSelectionDependence = {["actionbars.enabled"] = true, ["totemSelection.enabled"] = true}
        totemSelection:AddOption(ENABLE, nil, {getterSetter = "totemSelection.enabled", isMasterToggle = true, callback = function() if GwTotemSelectionBar then GwTotemSelectionBar:UpdateVisibility() end end, dependence = {["actionbars.enabled"] = true}, incompatibleAddons = "Actionbars"})
        totemSelection:AddOptionSlider(L["Button Size"], nil, {getterSetter = "totemSelection.buttonSize", callback = function() if GwTotemSelectionBar then GwTotemSelectionBar:UpdateLayout() end end, min = 20, max = 60, decimalNumbers = 0, step = 1, dependence = totemSelectionDependence, incompatibleAddons = "Actionbars"})
        totemSelection:AddOptionSlider(L["Button Spacing"], nil, {getterSetter = "totemSelection.spacing", callback = function() if GwTotemSelectionBar then GwTotemSelectionBar:UpdateLayout() end end, min = 0, max = 10, decimalNumbers = 0, step = 1, dependence = totemSelectionDependence, incompatibleAddons = "Actionbars"})
    end
end
GW.LoadActionbarPanel = LoadActionbarPanel
