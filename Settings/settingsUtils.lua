---@class GW2
local GW = select(2, ...)
local L = GW.L
local RoundDec = GW.RoundDec

local function FormatSliderValue(of, value)
    if of.isPercent then
        return RoundDec(value * 100, max(of.decimalNumbers - 2, 0)) .. "%"
    end
    return RoundDec(value, of.decimalNumbers)
end

-- =========================
-- Settings preview tracking: only one preview is active at a time, and the
-- active one closes with the settings window / on tab switch
-- =========================
local activeSettingsPreview
local previewCombatCloser

local function CloseActiveSettingsPreview()
    if not activeSettingsPreview then return end
    if InCombatLockdown() then
        -- previews drive protected frames, retry once combat ends
        if not previewCombatCloser then
            previewCombatCloser = CreateFrame("Frame")
            previewCombatCloser:SetScript("OnEvent", function(self)
                self:UnregisterAllEvents()
                CloseActiveSettingsPreview()
            end)
        end
        previewCombatCloser:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local preview = activeSettingsPreview
    activeSettingsPreview = nil
    preview.close()
end
GW.CloseActiveSettingsPreview = CloseActiveSettingsPreview

-- a preview turns ON: any other active preview closes first
function GW.ActivateSettingsPreview(key, close)
    if activeSettingsPreview and activeSettingsPreview.key ~= key then
        CloseActiveSettingsPreview()
    end
    activeSettingsPreview = {key = key, close = close}
end

-- a preview turned OFF through its own button
function GW.DeactivateSettingsPreview(key)
    if activeSettingsPreview and activeSettingsPreview.key == key then
        activeSettingsPreview = nil
    end
end

-- the version line for bug reports, shown in the settings menu
function GW.GetSettingsVersionText()
    return GW.GetVersionString() .. " (DB " .. (GW.settings.settingsVersion or 0) .. ")"
end

function GW.ShowVersionCopyPopup()
    local clientVersion, clientBuild = GetBuildInfo()
    GW.ShowPopup({text = L["Ctrl + C copies the version."],
        hasEditBox = true,
        hideOnEscape = true,
        EditBoxOnEnterPressed = function(popup) popup:Hide() end,
        EditBoxOnEscapePressed = function(popup) popup:Hide() end,
        button2 = CLOSE,
        inputText = format("GW2 UI %s | %s %s.%s | %s", GW.GetSettingsVersionText(), GW.GetClientFlavorName(), clientVersion, clientBuild, GetLocale()),
    })
end

--helper functions for settings
local function CreateSettingProxy(fullPath, isPrivateSetting, isMultiselect)
    local keys = {}
    for key in string.gmatch(fullPath, "[^%.]+") do
        table.insert(keys, key)
    end

    return {
        get = function(optionKey)
            local ref =(isPrivateSetting and GW.private) or GW.settings
            for i = 1, #keys - 1 do
                ref = ref[keys[i]]
                if not ref then return nil end
            end
            local setting = ref[keys[#keys]]
            if isMultiselect then
                if type(setting) == "table" and optionKey then
                    return setting[optionKey]
                end
                return setting
            end
            return setting
        end,

        set = function(value, optionKey)
            local ref = (isPrivateSetting and GW.private) or GW.settings
            for i = 1, #keys - 1 do
                if not ref[keys[i]] then ref[keys[i]] = {} end
                ref = ref[keys[i]]
            end
            if isMultiselect then
                if not ref[keys[#keys]] then ref[keys[#keys]] = {} end
                ref[keys[#keys]][optionKey] = value
            else
                ref[keys[#keys]] = value
            end
            GW.settings.profileChangedDate = date(L["TimeStamp m/d/y h:m:s"])
            GW.RefreshProfileScrollBox()
            GW.RefreshTagDesignerPreviews()
        end,

        getDefault = function(optionKey)
            local ref = (isPrivateSetting and GW.privateDefaults.profile) or GW.globalDefault.profile
            for i = 1, #keys - 1 do
                ref = ref[keys[i]]
                if not ref then return nil end
            end
            local setting = ref[keys[#keys]]
            if isMultiselect then
                if type(setting) == "table" and optionKey then
                    return setting[optionKey]
                end
                return setting
            end
            return setting
        end
    }
end
GW.CreateSettingProxy = CreateSettingProxy

-- Virtual dependence conditions: a dependence key that is no setting of its own but a
-- derived state. Needed wherever a page depends on an OR of several settings, which the
-- plain "key = expectedValue" form cannot express.
local VIRTUAL_CONDITIONS = {
    -- The party grid is displayed both when it REPLACES the stylised party frames and when
    -- the "show both" option is on — so its settings have to stay editable in either case.
    PARTY_GRID_ACTIVE = {
        label = function() return L["The party grid is displayed"] end,
        get = function()
            return GW.settings.groupFrames.party.enabled == true or GW.settings.groupFrames.party.withPartyFrames == true
        end,
    },
    -- The mirror image: the stylised party frames are only replaced when the grid module is
    -- actually loaded. With RAID_FRAMES off, RAID_STYLE_PARTY alone hides nothing, so the
    -- frames stay visible and must stay configurable.
    PARTY_GRID_REPLACES_FRAMES = {
        label = function() return L["The party grid replaces the party frames"] end,
        get = function()
            return GW.settings.groupFrames.enabled == true and GW.settings.groupFrames.party.enabled == true
        end,
    },
    -- the bar in the frame uses none of the options that depend on this
    CASTBAR_IN_PLAYER_FRAME = {
        label = function() return HUD_EDIT_MODE_SETTING_CAST_BAR_LOCK_TO_PLAYER_FRAME end,
        get = function() return GW.IsCastbarInPlayerFrame() end,
    },
}
GW.SettingsVirtualConditions = VIRTUAL_CONDITIONS

-- returns currentValue, displayName, exists
local function ResolveDependenceValue(settingName)
    local virtual = VIRTUAL_CONDITIONS[settingName]
    if virtual then
        local ok, value = pcall(virtual.get)
        return ok and value == true, virtual.label(), true
    end

    -- the option data is enough, its widget may not be built yet
    local widget = GW.FindSettingsOption(settingName)
    if not widget then
        return false, settingName, false
    end

    local currentVal = widget.get and widget.get()
    if (widget.isIncompatibleAddonLoaded and not widget.isIncompatibleAddonLoadedButOverride) or widget.gamepadReplaced or widget.missingRequiredAddon then
        currentVal = false
    end

    return currentVal, widget.displayName or widget.name or settingName, true
end

local function AddDependenciesToOptionWidgetTooltip(of)
    if of.dependence then
        of.dependenciesInfo = {}

        for settingName, expectedValue in pairs(of.dependence) do
            local currentVal, displayName, exists = ResolveDependenceValue(settingName)
            if exists then
                local settingsWidget = GW.FindSettingsOption(settingName)
                local match = false

                local expectedText
                if type(expectedValue) == "table" then
                    local valuesList = {}
                    for _, v in ipairs(expectedValue) do
                        if currentVal == v then
                            match = true
                        end

                        local display = tostring(v)

                        if settingsWidget and settingsWidget.optionsList and settingsWidget.optionsNames then
                            for i, real in ipairs(settingsWidget.optionsList) do
                                if real == v then
                                    display = settingsWidget.optionsNames[i]
                                    break
                                end
                            end
                        end

                        table.insert(valuesList, display)
                    end
                    expectedText = table.concat(valuesList, ", ")
                else
                    if currentVal == expectedValue then
                        match = true
                    end
                    expectedText = L[tostring(expectedValue)]
                end

                local color = match and "|cff66cc66" or "|cffcc6666"  -- green or red
                expectedText = color .. expectedText .. "|r"

                -- virtual conditions have no widget and therefore no settings path
                local settingsPath = settingsWidget and settingsWidget.settingsPath or ""
                table.insert(of.dependenciesInfo, { name = string.format("|cffaaaaaa%s|r", settingsPath .. displayName), expected = expectedText })
            end
        end
    end
end

-- reload tracking ------------------------------------------------------------
-- settings callbacks flag GW.ShowRlPopup when they need a UI reload; we track
-- WHICH settings did that (with their baseline value), so the header can show
-- a live indicator with a tooltip and toggling a setting back to its original
-- state removes it from the pending list again
local pendingReloadSettings = {}

local function ReloadValuesEqual(a, b)
    if type(a) == "table" or type(b) == "table" then
        return false -- table values (colors, lists) never auto-clear
    end
    return a == b
end

local function UpdateReloadIndicator()
    if GwSettingsHub then
        GwSettingsHub.UpdateReloadHint()
    end
end

function GW.GetPendingReloadSettings()
    return pendingReloadSettings
end

function GW.ClearPendingReloadSettings()
    wipe(pendingReloadSettings)
    GW.ShowRlPopup = false
    UpdateReloadIndicator()
end

local function GetReloadSettingName(opt)
    return table.concat({opt.gwPanel.header, opt.gwPanel.breadcrumb}, " > ") .. ": " .. opt.name
end

local function TrackReloadSetting(opt, oldValue)
    local key = opt.optionName or opt.name or tostring(opt)
    local hasValue = opt.get ~= nil
    local currentValue = hasValue and opt.get() or nil
    local entry = pendingReloadSettings[key]

    if entry then
        -- back to the original state -> no reload needed for this setting anymore
        if hasValue and not entry.sticky and ReloadValuesEqual(entry.baseline, currentValue) then
            pendingReloadSettings[key] = nil
        end
    elseif not hasValue or type(oldValue) == "table" or type(currentValue) == "table" then
        -- no comparable value: keep it pending until the reload happens
        pendingReloadSettings[key] = {name = GetReloadSettingName(opt), sticky = true}
    elseif not ReloadValuesEqual(oldValue, currentValue) then
        pendingReloadSettings[key] = {name = GetReloadSettingName(opt), baseline = oldValue}
    end

    GW.ShowRlPopup = next(pendingReloadSettings) ~= nil
    UpdateReloadIndicator()
end

local function WrapReloadTracking(opt)
    if opt.get and opt.set then
        local innerSet = opt.set
        opt.set = function(...)
            opt.gwValueBeforeSet = opt.get()
            return innerSet(...)
        end
    end

    if opt.callback then
        local innerCallback = opt.callback
        opt.callback = function(...)
            local oldValue = opt.gwValueBeforeSet
            opt.gwValueBeforeSet = nil

            -- detect whether this callback requested a reload
            local before = GW.ShowRlPopup
            GW.ShowRlPopup = false
            innerCallback(...)
            local flaggedReload = GW.ShowRlPopup
            GW.ShowRlPopup = before

            if flaggedReload then
                TrackReloadSetting(opt, oldValue)
            end
        end
    end
end

-- keys of options this client or character does not show, the first run marks them as seen too
GW.HiddenSettingKeys = {}

local function CreateOption(optionType, panel, name, desc, values)
    if panel.hidden then return end
    values = values or {}

    -- a hand set marker only seeds the first run of the automatic new marker
    local legacyNew = false
    if type(name) == "string" then
        local s, e = name:find(GW.NewSign, 1, true)
        if s then
            legacyNew = true
            name = name:sub(1, s - 1) .. name:sub(e + 1)
        end
    end
    local seenKey = values.getterSetter or (optionType .. ":" .. tostring(name))

    if values.hidden == true then
        if not legacyNew then
            GW.HiddenSettingKeys[seenKey] = true
        end
        return nil
    end

    local opt = {
        name = name,
        desc = desc or "",
        seenKey = seenKey,
        legacyNew = legacyNew,
        optionName = values.getterSetter, -- forbidden for addons
        gwPanel = panel,
        optionType = optionType,
        callback = values.callback,
        dependence = values.dependence,
        forceNewLine = values.forceNewLine,
        incompatibleAddonsType = values.incompatibleAddons,
        isIncompatibleAddonLoaded = false,
        isIncompatibleAddonLoadedButOverride = false,
        gamepadReplaced = values.gamepadReplaced and GW.Gamepad.IsInterface(), -- forever's gamepad interface replaces the module
        missingRequiredAddon = values.requiredAddon and not C_AddOns.IsAddOnLoaded(values.requiredAddon), -- the option only works with that addon
        groupHeaderName = values.groupHeaderName,
        group = values.group, -- groups options visually (extra spacing) without rendering a header
        startsGroup = values.startsGroup, -- forces the group spacing before this option
        tab = panel.currentTab, -- only shown while this tab of the panel is selected (AddOptionTabs)
        keepOnApply = values.keepOnApply, -- the apply to all button of the tabs leaves it alone
        isVisible = values.isVisible, -- predicate re-checked on every settings change
        isPrivateSetting = values.isPrivateSetting, -- forbidden for addons
        optionUpdateFunc = values.optionUpdateFunc,
        isMasterToggle = values.isMasterToggle,
        isNegativeButton = values.isNegativeButton,
        isPassiveButton = values.isPassiveButton, -- a small, faint negative button at the end of the cell for side actions like a reset
        previewFunc = values.previewFunc, -- a play button at the right edge of the row runs it

        getter = values.getter, --for addons
        setter = values.setter, --for addons
        getDefault = values.getDefault, --for addons
    }

    if values.getterSetter then
        local proxy = CreateSettingProxy(values.getterSetter, values.isPrivateSetting, values.checkbox)
        opt.get = proxy.get
        opt.set = proxy.set
        opt.getDefault = proxy.getDefault
    elseif values.getter and values.setter then
        opt.get = values.getter
        opt.set = values.setter
        opt.getDefault = values.getDefault
    end

    WrapReloadTracking(opt)

    table.insert(panel.gwOptions, opt)
    if opt.optionName then
        GW.SettingsOptionsByName[opt.optionName] = GW.SettingsOptionsByName[opt.optionName] or opt
    end

    if values.incompatibleAddons then
        local isLoaded, loadedAddons, isOverride = GW.GetIncompatibleAddonInfo(values.incompatibleAddons)

        if isLoaded then
            local baseMsg = "\n\n|cffffedba" .. L["The following addon(s) are loaded, which can cause conflicts. By default, this setting is disabled."] .. "|r"
            local addonList = "|cffff0000\n" .. loadedAddons .. "|r"
            local overrideHint = "\n\n|cffaaaaaa" .. L["Ctrl + Click to toggle override"] .. "|r"
            local overrideNote = isOverride and ("\n\n|cffffa500" .. L["You have overridden this behavior."] .. "|r") or ""

            opt.desc = opt.desc .. baseMsg .. addonList .. overrideNote .. overrideHint
            opt.isIncompatibleAddonLoaded = isLoaded
            opt.isIncompatibleAddonLoadedButOverride = isOverride
        end
    end

    if opt.gamepadReplaced then
        opt.desc = opt.desc .. "\n\n|cffffedba" .. L["The gamepad interface is active and brings its own version of this, so it is disabled."] .. "|r"
    end

    if opt.missingRequiredAddon then
        local title = C_AddOns.GetAddOnMetadata(values.requiredAddon, "Title") or values.requiredAddon
        opt.desc = (opt.desc or "") .. "\n\n|cffffedba" .. L["This setting needs the following addon, which is not loaded:"] .. "|r\n|cffff0000" .. title .. "|r"
    end

    return opt
end

-- what each fader option does, shown as the tooltip of its entry
GW.FADER_DROPDOWN_DESC = L["The frame shows with Max Alpha while one of the selected conditions applies, otherwise it fades to Min Alpha."]

function GW.GetFaderDropdownOptions(isPlayerFrame)
    local entries = {
        {"casting", L["Casting"], L["Shown while the unit is casting."]},
        {"combat", COMBAT, L["Shown while the unit is in combat."]},
        {"hover", L["Hover"], L["Shown while the mouse is over the frame."]},
        {"dynamicflight", DYNAMIC_FLIGHT, L["Shown while you are not skyriding."], "DynamicFlight"},
        {"vehicle", L["Vehicle"], L["Shown while the unit controls a vehicle."], "Vehicle"},
        {"unittarget", L["Unit Target"], L["Shown while the unit has a target."]},
        {"playertarget", isPlayerFrame and TARGET or L["Player Target"], L["Shown while you have a target."]},
    }
    local list, names, tooltips = {}, {}, {}
    for _, entry in ipairs(entries) do
        local faderOption = entry[4]
        if (not faderOption or GW.IsFrameFaderOptionAvailable(faderOption)) and not (isPlayerFrame and entry[1] == "unittarget") then
            tinsert(list, entry[1])
            tinsert(names, entry[2])
            tinsert(tooltips, entry[3])
        end
    end
    return list, names, tooltips
end

local PanelMixin = {}
function PanelMixin:AddOption(name, desc, values)
    return CreateOption("boolean", self, name, desc, values)
end

function PanelMixin:AddOptionButton(name, desc, values)
    return CreateOption("button", self, name, desc, values)
end

function PanelMixin:AddGroupHeader(name, values)
    return CreateOption(self.currentTab and "subHeader" or "header", self, name, nil, values)
end

function PanelMixin:AddSubGroupHeader(name, values)
    return CreateOption("subHeader", self, name, nil, values)
end

-- Wrapping explanatory text spanning the whole row. Pass values.isVisible to have it
-- appear only in the state it describes (re-evaluated on every settings change).
function PanelMixin:AddOptionNote(text, values)
    return CreateOption("note", self, text, nil, values)
end

function PanelMixin:AddOptionTagDesigner(name, desc, values)
    local opt = CreateOption("tagDesigner", self, name, desc, values)
    if not opt then return end

    opt.target = values.target

    return opt
end

-- one page for several equal frames: a row of tabs with a preview, the options added after StartTab only show while theirs
-- is selected.
--   optionsList, optionNames: the tabs, a key is the part of the setting names that differs between the frames
--   preview(frame, key): draws the selected tab, also runs after every settings change
--   applyToAll(key): optional, adds a button that copies the settings of the selected tab to the others, runs afterwards
function PanelMixin:AddOptionTabs(name, values)
    local opt = CreateOption("tabs", self, name, nil, values)
    if not opt then return end

    opt.optionsList = values.optionsList
    opt.optionsNames = values.optionNames
    opt.preview = values.preview
    opt.applyToAll = values.applyToAll
    opt.applyText = values.applyText
    opt.applyTabs = values.applyTabs or values.optionsList -- the tabs that share their settings
    self.shownTab = values.optionsList[1]
    self.tabNames, self.seenTabs = {}, {}

    return opt
end

-- the following options belong to this tab, their group headers sit below its header
function PanelMixin:StartTab(key, name)
    self.currentTab = key
    self.tabNames[key] = name
    CreateOption("header", self, name)
end

function PanelMixin:AddOptionColorPicker(name, desc, values)
    return CreateOption("colorPicker", self, name, desc, values)
end

function PanelMixin:AddOptionSlider(name, desc, values)
    local opt = CreateOption("slider", self, name, desc, values)
    if not opt then return end

    opt.min = values.min
    opt.max = values.max
    opt.decimalNumbers = values.decimalNumbers or 0
    opt.isPercent = values.isPercent
    opt.step = values.step

    return opt
end

function PanelMixin:AddOptionSortableList(name, desc, values)
    local opt = CreateOption("list", self, name, desc, values)
    if not opt then return end

    opt.optionsList = values.optionsList
    opt.optionsNames = values.optionNames or values.optionsNames
    opt.entryHeight = values.entryHeight or 24
    opt.maxVisibleRows = values.maxVisibleRows
    -- optional {get = function(value) -> bool, set = function(value, enabled), keys = {[value] = true}}: a checkbox per row,
    -- with keys only on these rows
    opt.toggle = values.toggle
    opt.resetFunc = values.resetFunc

    return opt
end

-- Spell ID list: an input box adds spell IDs to a table setting ({[spellID] = true}),
-- entries render below with icon, name, spell tooltip and a remove button
function PanelMixin:AddOptionSpellList(name, desc, values)
    values.checkbox = true -- table setting: proxy get(key)/set(value, key) semantics

    local opt = CreateOption("spellList", self, name, desc, values)
    if not opt then return end

    opt.entryHeight = values.entryHeight or 24
    opt.maxVisibleRows = values.maxVisibleRows or 5

    return opt
end

GW.IgnoredAurasDesc = L["A list of auras that should never be shown."] .. (GW.isModern and "\n" .. L["Blizzard does not allow ignoring most debuffs on friendly units or buffs on enemies."] or "")

-- ID list with its own lookup: like the spell list, but values.resolveEntry(id, storedValue) names the entry
-- ({name, iconID or atlas}, nil for an invalid id) and values.entryTooltip(tooltip, id, storedValue) fills the
-- row tooltip. The stored value may carry the name (the entry is added from where it is known).
function PanelMixin:AddOptionIDList(name, desc, values)
    local opt = self:AddOptionSpellList(name, desc, values)
    if not opt then return end

    opt.resolveEntry = values.resolveEntry
    opt.entryTooltip = values.entryTooltip
    opt.invalidInputText = values.invalidInputText

    return opt
end

-- Single spell setting: an input box takes a spell ID and the resolved spell is shown
-- next to it with icon, name and tooltip. Stores the ID, an empty input clears it.
function PanelMixin:AddOptionSpellInput(name, desc, values)
    return CreateOption("spellInput", self, name, desc, values)
end

function PanelMixin:AddOptionText(name, desc, values)
    local opt = CreateOption("text", self, name, desc, values)
    if not opt then return end

    opt.multiline = values.multiline

    return opt
end

function PanelMixin:AddOptionDropdown(name, desc, values)
    local opt = CreateOption("dropdown", self, name, desc, values)
    if not opt then return end

    opt.optionsList = values.optionsList
    opt.optionsNames = values.optionNames
    opt.hasCheckbox = values.checkbox
    -- checkbox entries cycle: off -> required (check) -> excluded (red cross, stored as 1)
    opt.triState = values.triState
    if opt.triState then
        opt.desc = (opt.desc ~= "" and (opt.desc .. "\n\n") or "") .. L["Clicking an entry cycles through three states: off (ignored) - check (only auras with this property are shown) - red cross (auras with this property are hidden)."]
    end
    opt.tooltipType = values.tooltipType
    opt.optionTooltips = values.optionTooltips
    opt.isOptionEnabled = values.isOptionEnabled
    opt.hasSound = values.hasSound
    opt.noNewLine = values.noNewLine
    opt.resetFunc = values.resetFunc -- a small reset button left of the dropdown runs it

    return opt
end

-- a panel holds the options of one page of the settings menu, header and breadcrumb name it. A hidden panel takes no
-- options (a page this client does not have). Other addons add their pages the same way: GW2_ADDON.CreateSettingsPanel
GW.SettingsPanels = {}
GW.SettingsOptionsByName = {}
function GW.CreateSettingsPanel(panelId, header, breadcrumb, hidden)
    local panel = Mixin({panelId = panelId, header = header, breadcrumb = breadcrumb, hidden = hidden, gwOptions = {}}, PanelMixin)
    if not hidden then
        tinsert(GW.SettingsPanels, panel)
    end
    return panel
end

-- a small reset button next to the control runs values.resetFunc
local function CreateResetButton(of, v)
    local reset = CreateFrame("Button", nil, of, "GwStandardButton")
    reset:SetText(RESET_TO_DEFAULT)
    reset:SetSize(reset:GetFontString():GetStringWidth() + 24, 22)
    reset:SetScript("OnClick", v.resetFunc)
    reset:GwSkinPassiveButton()
    of.resetButton = reset
    return of
end

local function setDependenciesOption(of, SetEnable, deactivateColor, overrideColor, missingAddon)
    local type = of.optionType

    local color = of.isMasterToggle and {GW.Colors.TextColors.LightHeader:GetRGB()} or {1, 1, 1}
    local inputColor, enabled = {0.82, 0.82, 0.82}, true
    local sliderInputColor = {1, 0.93, 0.73}

    if missingAddon then
        color = {0.82, 0, 0}
        inputColor = color
        sliderInputColor = color
        enabled = false
    elseif overrideColor then
        color = {1, 0.65, 0}
        inputColor = color
        sliderInputColor = color
        enabled = true
    elseif deactivateColor then
        color = {0.82, 0, 0}
        inputColor = color
        sliderInputColor = color
        enabled = true
    elseif not SetEnable then
        color = {0.4, 0.4, 0.4}
        inputColor = color
        sliderInputColor = color
        enabled = false
    end

    of:SetAlpha(enabled and 1 or 0.55)
    of.title:SetTextColor(unpack(color))

    if type == "slider" then
        if enabled then
            of.slider:Enable()
            of.inputFrame.input:Enable()
            of.slider.sliderMinText:SetTextColor(0.62, 0.58, 0.5, 0.9)
            of.slider.sliderMaxText:SetTextColor(0.62, 0.58, 0.5, 0.9)
        else
            of.slider:Disable()
            of.inputFrame.input:Disable()
            of.slider.sliderMinText:SetTextColor(inputColor[1], inputColor[2], inputColor[3], 0.75)
            of.slider.sliderMaxText:SetTextColor(inputColor[1], inputColor[2], inputColor[3], 0.75)
        end
        of.inputFrame.input:SetTextColor(unpack(sliderInputColor))
    elseif type == "text" then
        if of.inputFrame and of.inputFrame.input then
            of.inputFrame.input:SetEnabled(enabled)
            of.inputFrame.input:SetTextColor(unpack(inputColor))
        end
    elseif type == "spellInput" then
        of.inputFrame.input:SetEnabled(enabled)
        of.inputFrame.input:SetTextColor(unpack(inputColor))
        of.okButton:SetEnabled(enabled)
        of.spellPreview:SetShown(enabled)
        of.clearButton:SetShown(enabled and (tonumber(of.get()) or 0) > 0)
    elseif type == "dropdown" then
        if enabled then
            of.dropDown:Enable()
        else
            of.dropDown:Disable()
        end
        if of.dropDown.Text then
            of.dropDown.Text:SetTextColor(unpack(inputColor))
        end
        if of.resetButton then
            of.resetButton:SetEnabled(enabled)
        end
    elseif type == "button" then
        if of.passiveButton then
            of.passiveButton:SetEnabled(enabled)
        end
        if enabled then
            of:Enable()
            of.title:SetTextColor(0, 0, 0)
        else
            of:Disable()
        end
    elseif type == "colorPicker" then
        if of.button then
            of.button:SetEnabled(enabled)
        end
    elseif type == "boolean" then
        if of.checkbutton then
            of.checkbutton:SetEnabled(enabled)
        end
    elseif type == "list" then
        of:SetListEnabled(enabled, color)
    elseif type == "spellList" then
        of:SetSpellListEnabled(enabled, color)
    elseif type == "tagDesigner" then
        if not of.disabledBlocker then
            of.disabledBlocker = CreateFrame("Frame", nil, of)
            of.disabledBlocker:SetAllPoints()
            of.disabledBlocker:SetFrameLevel(of:GetFrameLevel() + 100)
            of.disabledBlocker:EnableMouse(true)
        end
        of.disabledBlocker:SetShown(not enabled)
    elseif type == "tabs" and of.applyButton then
        of.applyButton:SetEnabled(enabled and (overrideColor or not deactivateColor))
    end
end

-- one widget: its enabled state and the dependency lines of its tooltip
local function UpdateWidgetDependencies(v)
    if v.gamepadReplaced then
        setDependenciesOption(v, false)
    elseif v.missingRequiredAddon then
        setDependenciesOption(v, false, nil, nil, true)
    elseif v.isIncompatibleAddonLoaded or v.isIncompatibleAddonLoadedButOverride then
        setDependenciesOption(v, false, v.isIncompatibleAddonLoaded, v.isIncompatibleAddonLoadedButOverride)
    elseif v.dependence then
        local allDepsMet = true

        for settingName, expectedValue in pairs(v.dependence) do
            local currentVal = ResolveDependenceValue(settingName)

            if type(expectedValue) == "table" then
                local matched = false
                for _, val in ipairs(expectedValue) do
                    if currentVal == val then
                        matched = true
                        break
                    end
                end
                if not matched then
                    allDepsMet = false
                    break
                end
            else
                if currentVal ~= expectedValue then
                    allDepsMet = false
                    break
                end
            end
        end
        setDependenciesOption(v, allDepsMet)
    end
    AddDependenciesToOptionWidgetTooltip(v)
end
-- widgets are built when they show, they catch up here
GW.UpdateSettingsWidgetDependencies = UpdateWidgetDependencies

local function CheckDependencies()
    for _, v in pairs(GW.GetAllSettingsWidgets()) do
        UpdateWidgetDependencies(v)
    end

    -- notes gated by isVisible describe a state that may have just changed
    GW.RefreshSettingsHub()
end
GW.CheckDependencies = CheckDependencies

local function ColorPickerFrameCallback(restore, frame, buttonBackground)
    local newR, newG, newB
    if restore then
        -- the user cancelled, Blizzard hands back the values we opened with
        newR, newG, newB = restore.r, restore.g, restore.b
    else
        newR, newG, newB = ColorPickerFrame:GetColorRGB()
    end

    local color = frame.get()
    local changed = color.r ~= newR or color.g ~= newG or color.b ~= newB
    color.r = newR
    color.g = newG
    color.b = newB
    frame.set(color)
    buttonBackground:SetColorTexture(newR, newG, newB)

    if frame.callback then
        frame.callback(newR, newG, newB, changed)
    end
end

-- the picker belongs to the row that opened it, another tab or panel hides that row and closes the picker
local colorPickerOwner, colorPickerHooked
local function CloseColorPickerWithRow(row)
    if colorPickerOwner == row and ColorPickerFrame:IsShown() then
        HideUIPanel(ColorPickerFrame)
    end
end

local function ShowColorPicker(frame)
    local color = frame.get()
    local timer

    local function Apply(restore)
        ColorPickerFrameCallback(restore, frame, frame.button.bg)
    end

    -- dragging fires every frame, live updates are bundled so heavy callbacks stay smooth
    local function OnChanged()
        if not timer then
            timer = C_Timer.NewTimer(0.1, function()
                timer = nil
                Apply()
            end)
        end
    end

    local function OnCancel(restore)
        if timer then
            timer:Cancel()
            timer = nil
        end
        Apply(restore)
    end

    ColorPickerFrame:SetupColorPickerAndShow({
        r = color.r, g = color.g, b = color.b,
        hasOpacity = color.a ~= nil,
        opacity = color.a,
        swatchFunc = OnChanged,
        opacityFunc = OnChanged,
        cancelFunc = OnCancel,
        extraInfo = { gw2Default = frame.getDefault and frame.getDefault() },
    })
    ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    ColorPickerFrame:Raise()

    colorPickerOwner = frame
    if not colorPickerHooked then
        colorPickerHooked = true
        ColorPickerFrame:HookScript("OnHide", function() colorPickerOwner = nil end)
    end
    if not frame.gwClosesColorPicker then
        frame.gwClosesColorPicker = true
        frame:HookScript("OnHide", CloseColorPickerWithRow)
    end
end

local function updateSettingsFrameSettingsValue(setting, value, setSetting, toDefault)
    local of = GW.FindSettingsWidgetByOption(setting)
    if not of then return end

    if toDefault then
        value = of.getDefault()
    end

    if setSetting then
        of.set(value)
    end
    if of.optionType == "slider" then
        of.slider:SetValue(RoundDec(value, of.decimalNumbers))
        of.inputFrame.input:SetText(FormatSliderValue(of, value))
    elseif of.optionType == "boolean" then
        of.checkbutton:SetChecked(value)
    elseif of.optionType == "text" then
        of.inputFrame.input:SetText(value or "")
    elseif of.optionType == "colorPicker" then
        of.button.bg:SetColorTexture(value.r, value.g, value.b)
    elseif of.optionType == "dropdown" then
        of.dropDown:GenerateMenu()
    elseif of.optionType == "list" then
        of:RefreshList()
    elseif of.optionType == "spellList" then
        of:RefreshSpellList()
    elseif of.optionType == "spellInput" and of.RefreshSpellInput then
        of:RefreshSpellInput()
    end
end
GW.updateSettingsFrameSettingsValue = updateSettingsFrameSettingsValue

local function RefreshSettingsAfterProfileSwitch()
    GW.disableGridUpdate = true
    GW.IsInProfileSwitch = true
    -- the callbacks apply the new profile, so every widget has to exist here
    for _, of in pairs(GW.GetAllSettingsWidgets(true)) do
        if of.optionType == "slider" then
            -- the value comes from the new profile, setting it again would stamp the profile as changed
            of.gwSyncing = true
            of.slider:SetValue(RoundDec(of.get(), of.decimalNumbers))
            of.gwSyncing = nil
            of.inputFrame.input:SetText(FormatSliderValue(of, of.get()))
            if of.callback then
                of.callback()
            end
        elseif of.optionType == "boolean" then
            of.checkbutton:SetChecked(of.get())
            if of.callback then
                local toSet = of.checkbutton:GetChecked()
                of.callback(toSet, of.optionName)
            end
        elseif of.optionType == "text" then
            of.inputFrame.input:SetText(of.get() or "")
            if of.callback then
                of.callback(of.inputFrame.input)
            end
        elseif of.optionType == "colorPicker" then
            local color = of.get()
            of.button.bg:SetColorTexture(color.r, color.g, color.b)
        elseif of.optionType == "dropdown" then
            -- rebuild dynamic option lists first (e.g. the indicator dropdowns pick
            -- up custom spell ids carried by the incoming profile)
            if of.optionUpdateFunc then
                of.optionUpdateFunc()
            else
                of.dropDown:GenerateMenu()
            end
        elseif of.optionType == "list" then
            of:RefreshList()
            if of.callback then
                of.callback((of.GetListOrder and of:GetListOrder()) or of.get())
            end
        elseif of.optionType == "spellList" and of.RefreshSpellList then
            of:RefreshSpellList()
        elseif of.optionType == "spellInput" and of.RefreshSpellInput then
            of:RefreshSpellInput()
            if of.callback then
                of.callback(tonumber(of.get()) or 0)
            end
        end
    end
    -- the movers are not settings widgets, they have to be pulled over to the new profile as well
    GW.ApplyMoverPositionsFromSettings()

    CheckDependencies()
    GW.ClearPendingReloadSettings()
    GW.disableGridUpdate = false
    -- Update grids with new settings
    GW.UpdateGridSettings("ALL", nil, true)
    GW.IsInProfileSwitch = false
end
GW.RefreshSettingsAfterProfileSwitch = RefreshSettingsAfterProfileSwitch

-- sliders and text boxes pass no button, they only change a value while the override is on
local function HandleIncompatibility(v, button, override)
    if button == nil then
        return v.isIncompatibleAddonLoadedButOverride
    end
    if IsControlKeyDown() and button == "LeftButton" then
        GW.SetOverrideIncompatibleAddons(v.incompatibleAddonsType, override)
        return true
    end
    return false
end

local function ShouldHandleIncompatibility(v)
    if v.isIncompatibleAddonLoaded or v.isIncompatibleAddonLoadedButOverride then
        return true
    end
    return false
end

local function CopyListValues(values)
    local copy = {}
    if type(values) ~= "table" then return copy end

    for i = 1, #values do
        copy[i] = values[i]
    end

    return copy
end

-- the entries of a list may come from a function returning the values and their names, read on every refresh
local function GetListOptions(v)
    if type(v.optionsList) == "function" then
        return v.optionsList()
    end
    return v.optionsList, v.optionsNames
end
GW.GetSettingsListOptions = GetListOptions

local function BuildListLabelMap(optionsList, optionsNames)
    local labels = {}
    if type(optionsList) ~= "table" then return labels end

    for i, value in ipairs(optionsList) do
        labels[value] = (type(optionsNames) == "table" and optionsNames[i]) or tostring(value)
    end

    return labels
end

local function GetOrderedListValues(of, v)
    local optionsList = GetListOptions(v) or {}
    local validOptions = {}
    local usedOptions = {}
    local orderedValues = {}

    for _, value in ipairs(optionsList) do
        validOptions[value] = true
    end

    local currentValues = of.get and of.get()
    if type(currentValues) == "table" then
        for _, value in ipairs(currentValues) do
            if validOptions[value] and not usedOptions[value] then
                orderedValues[#orderedValues + 1] = value
                usedOptions[value] = true
            end
        end
    end

    for _, value in ipairs(optionsList) do
        if not usedOptions[value] then
            orderedValues[#orderedValues + 1] = value
            usedOptions[value] = true
        end
    end

    return orderedValues
end

local LIST_BUTTON_SPACE = 50
local LIST_SCROLLBAR_WIDTH = 12
local LIST_SCROLLBAR_GAP = 4
local LIST_SCROLL_ARROW = 12
local LIST_SCROLL_ARROW_GAP = 2

local function CreateListScrollArrows(parent, onScroll)
    local arrows = {}
    for _, direction in ipairs({"up", "down"}) do
        local button = CreateFrame("Button", nil, parent)
        button:SetSize(LIST_SCROLL_ARROW, LIST_SCROLL_ARROW)
        button:EnableMouseWheel(true)
        button.bg = button:CreateTexture(nil, "BACKGROUND")
        button.bg:SetAllPoints()
        button.bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/scrollbutton.png")
        if direction == "down" then
            button.bg:SetTexCoord(0, 1, 1, 0)
        end
        button:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrow" .. direction .. "_up.png")
        button:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrow" .. direction .. "_down.png")
        button:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrow" .. direction .. "_down.png")
        local delta = direction == "up" and 1 or -1
        button:SetScript("OnClick", function() onScroll(delta) end)
        button:SetScript("OnMouseWheel", function(_, wheel) onScroll(wheel) end)
        arrows[direction] = button
    end
    return arrows
end

local function LayoutListScrollbar(list, track, thumb, arrows, visibleRows, entryHeight, totalRows, offset)
    local trackHeight = (visibleRows * entryHeight) - 2 - 2 * (LIST_SCROLL_ARROW + LIST_SCROLL_ARROW_GAP)
    local thumbHeight = math.max(12, trackHeight * (visibleRows / totalRows))
    local maxOffset = math.max(totalRows - visibleRows, 1)
    local thumbOffset = (trackHeight - thumbHeight) * ((offset or 0) / maxOffset)

    arrows.up:ClearAllPoints()
    arrows.up:SetPoint("TOPLEFT", list, "TOPRIGHT", LIST_SCROLLBAR_GAP, -1)
    track:ClearAllPoints()
    track:SetPoint("TOP", arrows.up, "BOTTOM", 0, -LIST_SCROLL_ARROW_GAP)
    track:SetHeight(trackHeight)
    arrows.down:ClearAllPoints()
    arrows.down:SetPoint("TOP", track, "BOTTOM", 0, -LIST_SCROLL_ARROW_GAP)

    thumb:ClearAllPoints()
    thumb:SetPoint("TOP", track, "TOP", 0, -thumbOffset)
    thumb:SetHeight(thumbHeight)
end

local function SetListScrollbarShown(track, thumb, arrows, shown)
    track:SetShown(shown)
    thumb:SetShown(shown)
    arrows.up:SetShown(shown)
    arrows.down:SetShown(shown)
end

local function SetListButtonState(button, enabled)
    if not button then return end

    button:SetEnabled(enabled)
    button:SetAlpha(enabled and 1 or 0.35)
end

local function ClampListScrollOffset(of, totalRows, visibleRows)
    local maxOffset = math.max((totalRows or 0) - (visibleRows or 0), 0)
    of.listScrollOffset = math.min(math.max(of.listScrollOffset or 0, 0), maxOffset)
end

local function GetListVisibleRows(totalRows, v)
    local maxVisibleRows = tonumber(v.maxVisibleRows)
    if maxVisibleRows and maxVisibleRows > 0 then
        return math.min(totalRows, maxVisibleRows)
    end

    return totalRows
end

-- stored values the list does not offer right now keep their place behind the value stored before them
local function KeepHiddenValues(of, order)
    local stored = of.get and of.get()
    if type(stored) ~= "table" then return order end
    local inOrder = {}
    for _, value in ipairs(order) do
        inOrder[value] = true
    end
    for i, value in ipairs(stored) do
        if not inOrder[value] then
            local pos = 1
            for j, other in ipairs(order) do
                if other == stored[i - 1] then
                    pos = j + 1
                    break
                end
            end
            tinsert(order, pos, value)
            inOrder[value] = true
        end
    end
    return order
end

local function MoveListValue(of, v, fromIndex, toIndex)
    local order = GetOrderedListValues(of, v)

    if fromIndex == toIndex or fromIndex < 1 or toIndex < 1 or fromIndex > #order or toIndex > #order then
        return
    end

    local movedValue = table.remove(order, fromIndex)
    table.insert(order, toIndex, movedValue)
    of.set(CopyListValues(KeepHiddenValues(of, order)))

    if of.RefreshList then
        of:RefreshList()
    end

    if v.callback then
        v.callback(order, movedValue, fromIndex, toIndex)
    end
    CheckDependencies()
end

local function GetListDropIndex(of, v)
    local values = GetOrderedListValues(of, v)
    if #values == 0 then return nil end

    local cursorX, cursorY = GetCursorPosition()
    local scale = of.list:GetEffectiveScale() or 1
    if not cursorX or not cursorY then return nil end

    local cursorListX = cursorX / scale
    local cursorListY = cursorY / scale
    local left = of.list:GetLeft()
    local right = of.list:GetRight()
    local top = of.list:GetTop()
    local bottom = of.list:GetBottom()
    if not left or not right or not top or not bottom then return nil end

    if cursorListX < left or cursorListX > right or cursorListY > top or cursorListY < bottom then
        return nil
    end

    local entryHeight = v.entryHeight or 24
    local relativeY = top - cursorListY
    local visibleIndex = math.floor(relativeY / entryHeight) + 1
    local visibleRows = GetListVisibleRows(#values, v)

    visibleIndex = math.min(math.max(visibleIndex, 1), math.max(visibleRows, 1))

    return math.min((of.listScrollOffset or 0) + visibleIndex, #values)
end

local function EnsureListDragFrame(of, entryHeight)
    if of.dragFrame then return of.dragFrame end

    local dragFrame = CreateFrame("Frame", nil, UIParent)
    dragFrame:SetFrameStrata("TOOLTIP")
    dragFrame:SetHeight(entryHeight - 2)
    dragFrame:Hide()

    dragFrame.bg = dragFrame:CreateTexture(nil, "BACKGROUND")
    dragFrame.bg:SetAllPoints()
    dragFrame.bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbar.png")
    dragFrame.bg:SetAlpha(0.85)

    dragFrame.label = dragFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    dragFrame.label:SetFont(UNIT_NAME_FONT, 12)
    dragFrame.label:SetTextColor(1, 1, 1)
    dragFrame.label:SetJustifyH("LEFT")
    dragFrame.label:SetPoint("LEFT", 6, 0)
    dragFrame.label:SetPoint("RIGHT", -6, 0)

    of.dragFrame = dragFrame

    return dragFrame
end

local function EnsureListDropIndicator(of)
    if of.dropIndicator then return of.dropIndicator end

    local indicator = of.list:CreateTexture(nil, "OVERLAY")
    indicator:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbarborderpixel.png")
    indicator:SetVertexColor(1, 0.82, 0.25, 1)
    indicator:SetHeight(2)
    indicator:Hide()

    of.dropIndicator = indicator

    return indicator
end

local function UpdateListDragVisual(of, v)
    if not of.dragIndex then return end

    local cursorX, cursorY = GetCursorPosition()
    local dragFrame = EnsureListDragFrame(of, v.entryHeight or 24)
    local scale = dragFrame:GetEffectiveScale() or 1
    dragFrame:ClearAllPoints()
    dragFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (cursorX / scale) - (of.dragOffsetX or 0), (cursorY / scale) - (of.dragOffsetY or 0))

    local dropIndex = GetListDropIndex(of, v)
    local indicator = EnsureListDropIndicator(of)
    if dropIndex then
        local entryHeight = v.entryHeight or 24
        local visibleIndex = dropIndex - (of.listScrollOffset or 0)
        local values = GetOrderedListValues(of, v)
        local visibleRows = GetListVisibleRows(math.max(#values, 1), v)
        visibleIndex = math.min(math.max(visibleIndex, 1), visibleRows)

        indicator:ClearAllPoints()
        indicator:SetPoint("TOPLEFT", of.list, "TOPLEFT", 0, -((visibleIndex - 1) * entryHeight))
        indicator:SetPoint("TOPRIGHT", of.list, "TOPRIGHT", -LIST_BUTTON_SPACE, -((visibleIndex - 1) * entryHeight))
        indicator:Show()
    else
        indicator:Hide()
    end
end

local function StopListDrag(of, v)
    local fromIndex = of.dragIndex
    local dragRow = of.dragRow

    of.dragIndex = nil
    of.dragRow = nil
    of.list:SetScript("OnUpdate", nil)

    if dragRow then
        dragRow:SetAlpha(1)
    end
    if of.dragFrame then
        of.dragFrame:Hide()
    end
    if of.dropIndicator then
        of.dropIndicator:Hide()
    end
    if not fromIndex then return end

    local toIndex = GetListDropIndex(of, v)
    if not toIndex then return end

    MoveListValue(of, v, fromIndex, toIndex)
end

local function StartListDrag(of, v, row)
    if of.listEnabled == false then return end

    of.dragIndex = row.index
    of.dragRow = row
    row:SetAlpha(0.55)

    local dragFrame = EnsureListDragFrame(of, v.entryHeight or 24)
    dragFrame:SetScale(row:GetEffectiveScale() / UIParent:GetEffectiveScale())
    dragFrame:SetWidth((of.list:GetWidth() or 260) - LIST_BUTTON_SPACE)
    dragFrame.label:SetText(row.label:GetText() or "")
    local cursorX, cursorY = GetCursorPosition()
    local rowScale = row:GetEffectiveScale() or 1
    of.dragOffsetX = cursorX / rowScale - (row:GetLeft() or 0)
    of.dragOffsetY = cursorY / rowScale - (row:GetTop() or 0)
    dragFrame:Show()

    of.list:SetScript("OnUpdate", function()
        if not IsMouseButtonDown("LeftButton") then
            StopListDrag(of, v)
            return
        end

        UpdateListDragVisual(of, v)
    end)
    UpdateListDragVisual(of, v)
end

local function StopListScrollbarDrag(of)
    if of.listScrollTrack then
        of.listScrollTrack:SetScript("OnUpdate", nil)
    end
end

local function SetListScrollOffsetFromCursor(of, v)
    local values = GetOrderedListValues(of, v)
    local visibleRows = GetListVisibleRows(math.max(#values, 1), v)
    local maxOffset = math.max(#values - visibleRows, 0)
    if maxOffset <= 0 or not of.listScrollTrack or not of.listScrollThumb then return end

    local _, cursorY = GetCursorPosition()
    if not cursorY then return end

    local scale = of.listScrollTrack:GetEffectiveScale() or 1
    local top = of.listScrollTrack:GetTop()
    local trackHeight = of.listScrollTrack:GetHeight()
    local thumbHeight = of.listScrollThumb:GetHeight()
    if not top or not trackHeight or not thumbHeight then return end

    local availableHeight = math.max(trackHeight - thumbHeight, 1)
    local offset = math.min(math.max(top - (cursorY / scale) - (thumbHeight / 2), 0), availableHeight)

    of.listScrollOffset = math.floor((offset / availableHeight) * maxOffset + 0.5)
    ClampListScrollOffset(of, #values, visibleRows)
    of:RefreshList()
end

local function ScrollListOption(of, v, delta)
    local values = GetOrderedListValues(of, v)
    local visibleRows = GetListVisibleRows(math.max(#values, 1), v)

    of.listScrollOffset = (of.listScrollOffset or 0) + (delta > 0 and -1 or 1)

    ClampListScrollOffset(of, #values, visibleRows)
    of:RefreshList()
end

local function StartListScrollbarDrag(of, v)
    if of.listEnabled == false then return end

    SetListScrollOffsetFromCursor(of, v)

    of.listScrollTrack:SetScript("OnUpdate", function()
        if not IsMouseButtonDown("LeftButton") then
            StopListScrollbarDrag(of)
            return
        end

        SetListScrollOffsetFromCursor(of, v)
    end)
end

local function UpdateListScrollbar(of, v, totalRows, visibleRows, entryHeight)
    if not of.listScrollTrack then
        of.listScrollTrack = CreateFrame("Frame", nil, of)
        of.listScrollTrack:EnableMouse(true)
        of.listScrollTrack:EnableMouseWheel(true)
        of.listScrollTrack:SetSize(LIST_SCROLLBAR_WIDTH, 1)

        of.listScrollTrack.bg = of.listScrollTrack:CreateTexture(nil, "BACKGROUND")
        of.listScrollTrack.bg:SetAllPoints()
        of.listScrollTrack.bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/scrollbg.png")

        of.listScrollThumb = CreateFrame("Button", nil, of.listScrollTrack)
        of.listScrollThumb:EnableMouse(true)
        of.listScrollThumb:EnableMouseWheel(true)
        of.listScrollThumb:SetSize(LIST_SCROLLBAR_WIDTH, 1)

        of.listScrollThumb.texture = of.listScrollThumb:CreateTexture(nil, "ARTWORK")
        of.listScrollThumb.texture:SetAllPoints()
        of.listScrollThumb.texture:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/scrollbarmiddle.png")

        for _, frame in ipairs({of.listScrollTrack, of.listScrollThumb}) do
            frame:SetScript("OnMouseDown", function(_, button)
                if button == "LeftButton" then
                    StartListScrollbarDrag(of, v)
                end
            end)
            frame:SetScript("OnMouseUp", function(_, button)
                if button == "LeftButton" then
                    StopListScrollbarDrag(of)
                end
            end)
            frame:SetScript("OnMouseWheel", function(_, delta)
                ScrollListOption(of, v, delta)
            end)
        end
        of.listScrollArrows = CreateListScrollArrows(of, function(delta) ScrollListOption(of, v, delta) end)
    end

    local showScrollbar = totalRows > visibleRows
    SetListScrollbarShown(of.listScrollTrack, of.listScrollThumb, of.listScrollArrows, showScrollbar)
    if not showScrollbar then
        StopListScrollbarDrag(of)
        return
    end

    LayoutListScrollbar(of.list, of.listScrollTrack, of.listScrollThumb, of.listScrollArrows, visibleRows, entryHeight, totalRows, of.listScrollOffset)
end

local function CreateListMoveButton(parent, direction)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(20, 20)

    if GW.HandleNextPrevButton then
        GW.HandleNextPrevButton(button, direction, true)
    else
        button:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowup_down.png")
        button:SetPushedTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowup_down.png")
        button:SetDisabledTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowup_down.png")
        button:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowup_down.png")

        if direction == "down" then
            button:GetNormalTexture():SetRotation(3.14159)
            button:GetPushedTexture():SetRotation(3.14159)
            button:GetDisabledTexture():SetRotation(3.14159)
            button:GetHighlightTexture():SetRotation(3.14159)
        end
    end

    return button
end

local function RefreshListOption(of, v)
    local values = GetOrderedListValues(of, v)
    local labels = BuildListLabelMap(GetListOptions(v))
    local entryHeight = v.entryHeight or 24
    local visibleRows = GetListVisibleRows(math.max(#values, 1), v)
    local listEnabled = of.listEnabled ~= false
    local listTextColor = of.listTextColor or {1, 1, 1}

    ClampListScrollOffset(of, #values, visibleRows)

    of.listRows = of.listRows or {}
    of.list:SetHeight(visibleRows * entryHeight)
    UpdateListScrollbar(of, v, #values, visibleRows, entryHeight)

    for i = 1, #values do
        local row = of.listRows[i]
        if not row then
            row = CreateFrame("Button", nil, of.list)
            row:SetHeight(entryHeight - 2)
            row:EnableMouseWheel(true)

            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints()
            row.bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbar.png")
            row.bg:SetAlpha(0.45)

            row:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
            row:GetHighlightTexture():SetAllPoints()

            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.label:SetFont(UNIT_NAME_FONT, 12)
            row.label:SetTextColor(1, 1, 1)
            row.label:SetJustifyH("LEFT")
            row.label:SetPoint("LEFT", 6, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -50, 0)

            if v.toggle then
                row.toggle = CreateFrame("CheckButton", nil, row)
                row.toggle:SetSize(16, 16)
                row.toggle:SetPoint("LEFT", 4, 0)
                row.toggle:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/checkbox.png")
                row.toggle:SetCheckedTexture("Interface/AddOns/GW2_UI/textures/uistuff/checkboxchecked.png")
                row.toggle:SetScript("OnClick", function(self)
                    local parent = self:GetParent()
                    v.toggle.set(parent.value, self:GetChecked() and true or false)
                    of:RefreshList()
                    if v.callback then
                        v.callback(GetOrderedListValues(of, v), parent.value)
                    end
                end)
                row.label:SetPoint("LEFT", 24, 0)
            end

            row.upButton = CreateListMoveButton(row, "up")
            row.upButton:SetPoint("RIGHT", row, "RIGHT", -24, 0)
            row.upButton:SetScript("OnClick", function(self, button)
                if ShouldHandleIncompatibility(v) and not HandleIncompatibility(v, button, not v.isIncompatibleAddonLoadedButOverride) then
                    return
                end

                MoveListValue(of, v, self:GetParent().index, self:GetParent().index - 1)
            end)

            row.downButton = CreateListMoveButton(row, "down")
            row.downButton:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            row.downButton:SetScript("OnClick", function(self, button)
                if ShouldHandleIncompatibility(v) and not HandleIncompatibility(v, button, not v.isIncompatibleAddonLoadedButOverride) then
                    return
                end

                MoveListValue(of, v, self:GetParent().index, self:GetParent().index + 1)
            end)

            row:SetScript("OnMouseDown", function(self, button)
                if button == "LeftButton" then
                    StartListDrag(of, v, self)
                end
            end)
            row:SetScript("OnMouseUp", function(_, button)
                if button == "LeftButton" then
                    StopListDrag(of, v)
                end
            end)
            row:SetScript("OnMouseWheel", function(_, delta)
                ScrollListOption(of, v, delta)
            end)

            of.listRows[i] = row
        end

        local visibleIndex = i - (of.listScrollOffset or 0)
        local isVisible = visibleIndex >= 1 and visibleIndex <= visibleRows

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", of.list, "TOPLEFT", 0, -((visibleIndex - 1) * entryHeight))
        row:SetPoint("RIGHT", of.list, "RIGHT", 0, 0)
        row.value = values[i]
        row.index = i
        row.label:SetText(labels[values[i]] or tostring(values[i]))
        row.label:SetTextColor(unpack(listTextColor))
        if row.toggle then
            local hasToggle = not v.toggle.keys or v.toggle.keys[values[i]] ~= nil
            local enabled = not hasToggle or v.toggle.get(values[i]) and true or false
            row.toggle:SetShown(hasToggle)
            row.toggle:SetChecked(enabled)
            row.toggle:SetEnabled(listEnabled)
            row.label:SetAlpha(enabled and 1 or 0.5)
        end
        row:SetShown(isVisible)

        SetListButtonState(row.upButton, listEnabled and i > 1)
        SetListButtonState(row.downButton, listEnabled and i < #values)
    end

    for i = #values + 1, #of.listRows do
        of.listRows[i]:Hide()
    end
end

-- spell ID list widget (AddOptionSpellList): renders the entries of a
-- {[spellID] = true} table setting with icon, name, spell tooltip and remove button
local function GetSpellListIDs(of)
    local ids = {}
    for spellID, enabled in pairs(of.get() or {}) do
        if enabled and type(spellID) == "number" then
            tinsert(ids, spellID)
        end
    end
    table.sort(ids)
    return ids
end

local RefreshSpellListOption -- forward declaration, needed by the scrollbar closures

local function UpdateSpellListScrollbar(of, v, totalRows, visibleRows, entryHeight)
    if not of.spellScrollTrack then
        of.spellScrollTrack = CreateFrame("Frame", nil, of)
        of.spellScrollTrack:EnableMouse(true)
        of.spellScrollTrack:EnableMouseWheel(true)
        of.spellScrollTrack:SetSize(LIST_SCROLLBAR_WIDTH, 1)

        of.spellScrollTrack.bg = of.spellScrollTrack:CreateTexture(nil, "BACKGROUND")
        of.spellScrollTrack.bg:SetAllPoints()
        of.spellScrollTrack.bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/scrollbg.png")

        of.spellScrollThumb = CreateFrame("Button", nil, of.spellScrollTrack)
        of.spellScrollThumb:EnableMouse(true)
        of.spellScrollThumb:EnableMouseWheel(true)
        of.spellScrollThumb:SetSize(LIST_SCROLLBAR_WIDTH, 1)

        of.spellScrollThumb.texture = of.spellScrollThumb:CreateTexture(nil, "ARTWORK")
        of.spellScrollThumb.texture:SetAllPoints()
        of.spellScrollThumb.texture:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/scrollbarmiddle.png")

        -- drag: track cursor while held and translate into a scroll offset
        local function SetOffsetFromCursor()
            if not IsMouseButtonDown("LeftButton") then
                of.spellScrollTrack:SetScript("OnUpdate", nil)
                return
            end
            local ids = GetSpellListIDs(of)
            local vRows = tonumber(v.maxVisibleRows) or 5
            local maxOffset = math.max(0, #ids - vRows)
            if maxOffset == 0 then return end

            local scale = of.spellScrollTrack:GetEffectiveScale() or 1
            local top = of.spellScrollTrack:GetTop()
            local trackHeight = of.spellScrollTrack:GetHeight()
            local thumbHeight = of.spellScrollThumb:GetHeight()
            if not top or trackHeight <= thumbHeight then return end

            local _, cursorY = GetCursorPosition()
            local offsetInTrack = top - (cursorY / scale) - (thumbHeight / 2)
            local ratio = math.max(0, math.min(1, offsetInTrack / (trackHeight - thumbHeight)))

            local newOffset = GW.RoundInt(ratio * maxOffset)
            if newOffset ~= of.spellListScrollOffset then
                of.spellListScrollOffset = newOffset
                RefreshSpellListOption(of, v)
            end
        end

        for _, frame in ipairs({of.spellScrollTrack, of.spellScrollThumb}) do
            frame:SetScript("OnMouseDown", function(_, button)
                if button == "LeftButton" then
                    of.spellScrollTrack:SetScript("OnUpdate", SetOffsetFromCursor)
                    SetOffsetFromCursor()
                end
            end)
            frame:SetScript("OnMouseUp", function(_, button)
                if button == "LeftButton" then
                    of.spellScrollTrack:SetScript("OnUpdate", nil)
                end
            end)
            frame:SetScript("OnMouseWheel", function(_, delta)
                of.spellListScrollOffset = (of.spellListScrollOffset or 0) - delta
                RefreshSpellListOption(of, v)
            end)
        end
        of.spellScrollArrows = CreateListScrollArrows(of, function(delta)
            of.spellListScrollOffset = (of.spellListScrollOffset or 0) - delta
            RefreshSpellListOption(of, v)
        end)
    end

    local showScrollbar = totalRows > visibleRows
    SetListScrollbarShown(of.spellScrollTrack, of.spellScrollThumb, of.spellScrollArrows, showScrollbar)
    if not showScrollbar then
        of.spellScrollTrack:SetScript("OnUpdate", nil)
        return
    end

    LayoutListScrollbar(of.list, of.spellScrollTrack, of.spellScrollThumb, of.spellScrollArrows, visibleRows, entryHeight, totalRows, of.spellListScrollOffset)
end

local function GetListEntryInfo(v, id, stored)
    if v.resolveEntry then
        return v.resolveEntry(id, stored)
    end
    return C_Spell.GetSpellInfo(id)
end

RefreshSpellListOption = function(of, v)
    local ids = GetSpellListIDs(of)
    local entryHeight = v.entryHeight or 24
    local visibleRows = tonumber(v.maxVisibleRows) or 5
    local enabled = of.spellListEnabled ~= false
    local textColor = enabled and 1 or 0.4

    of.spellListScrollOffset = math.max(0, math.min(of.spellListScrollOffset or 0, math.max(0, #ids - visibleRows)))
    of.spellRows = of.spellRows or {}
    of.list:SetHeight(math.max(1, math.min(#ids, visibleRows)) * entryHeight)
    UpdateSpellListScrollbar(of, v, #ids, visibleRows, entryHeight)

    for i, spellID in ipairs(ids) do
        local row = of.spellRows[i]
        if not row then
            row = CreateFrame("Frame", nil, of.list)
            row:SetHeight(entryHeight - 2)
            row:EnableMouse(true)
            row:EnableMouseWheel(true)

            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints()
            row.bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/statusbar.png")
            row.bg:SetAlpha(0.45)

            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(entryHeight - 6, entryHeight - 6)
            row.icon:SetPoint("LEFT", 3, 0)
            row.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)

            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            row.label:SetFont(UNIT_NAME_FONT, 12)
            row.label:SetJustifyH("LEFT")
            row.label:SetWordWrap(false) -- keep rows single-line, the tooltip has the full name
            row.label:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
            row.label:SetPoint("RIGHT", -22, 0)

            row.removeButton = CreateFrame("Button", nil, row)
            row.removeButton:SetSize(15, 15)
            row.removeButton:SetPoint("RIGHT", -4, 0)
            row.removeButton:GwSkinButton(true)
            row.removeButton:SetScript("OnClick", function()
                of.set(false, row.spellID) -- false, not nil: AceDB would re-seed removed DEFAULT entries on the next login
                -- the list table is mutated in place — invalidate the aura containers'
                -- cached filter applications BEFORE the callback re-applies them
                if GW.BumpAuraContainerSettingsGeneration then
                    GW.BumpAuraContainerSettingsGeneration()
                end
                if v.callback then
                    v.callback(nil, row.spellID)
                end
                RefreshSpellListOption(of, v)
            end)

            row:SetScript("OnEnter", function(self)
                if not self.spellID then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if v.entryTooltip then
                    v.entryTooltip(GameTooltip, self.spellID, self.stored)
                else
                    GameTooltip:SetSpellByID(self.spellID)
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", GameTooltip_Hide)
            row:SetScript("OnMouseWheel", function(_, delta)
                of.spellListScrollOffset = (of.spellListScrollOffset or 0) - delta
                RefreshSpellListOption(of, v)
            end)

            of.spellRows[i] = row
        end

        local visibleIndex = i - (of.spellListScrollOffset or 0)
        local isVisible = visibleIndex >= 1 and visibleIndex <= visibleRows

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", of.list, "TOPLEFT", 0, -((visibleIndex - 1) * entryHeight))
        row:SetPoint("RIGHT", of.list, "RIGHT", 0, 0)
        row.spellID = spellID
        row.stored = (of.get() or {})[spellID]

        local spellInfo = GetListEntryInfo(v, spellID, row.stored)
        if spellInfo and spellInfo.atlas then
            row.icon:SetAtlas(spellInfo.atlas)
        else
            row.icon:SetTexture(spellInfo and spellInfo.iconID or 134400)
            row.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
        end
        row.label:SetText(format("%s |cFF888888(%d)|r", spellInfo and spellInfo.name or UNKNOWN, spellID))
        row.label:SetTextColor(textColor, textColor, textColor)
        row.removeButton:SetShown(enabled)
        row:SetShown(isVisible)
    end

    for i = #ids + 1, #of.spellRows do
        of.spellRows[i]:Hide()
    end
end

-- single spell widget (AddOptionSpellInput): shows the stored spell with icon and name,
-- or a hint that the tracked ability is picked automatically
local function RefreshSpellInputOption(of)
    local spellID = tonumber(of.get()) or 0
    local spellInfo = spellID > 0 and C_Spell.GetSpellInfo(spellID) or nil

    of.spellPreview.spellID = spellInfo and spellID or nil
    of.spellPreview.icon:SetShown(spellInfo ~= nil)
    of.clearButton:SetShown(spellID > 0)
    of.inputFrame.input:SetText(spellID > 0 and spellID or "")

    -- the label hangs on the icon, which keeps its rect while hidden - reanchor it to
    -- the preview itself in the automatic state so the text stays flush left
    local label = of.spellPreview.label
    label:ClearAllPoints()
    label:SetPoint("RIGHT", of.spellPreview, "RIGHT")
    if spellInfo then
        label:SetPoint("LEFT", of.spellPreview.icon, "RIGHT", 4, 0)
        of.spellPreview.icon:SetTexture(spellInfo.iconID)
        label:SetText(spellInfo.name)
        label:SetTextColor(1, 1, 1)
    else
        label:SetPoint("LEFT", of.spellPreview, "LEFT")
        label:SetText(L["Automatic"])
        label:SetTextColor(0.6, 0.6, 0.6)
    end
end

local function TrySetSpellInput(of, v)
    local input = (of.inputFrame.input:GetText() or ""):trim()
    local spellID = tonumber(input) or 0

    if input ~= "" and not C_Spell.GetSpellInfo(spellID) then
        UIErrorsFrame:AddMessage(L["Invalid spell ID"], 1, 0.2, 0.2)
        RefreshSpellInputOption(of)
        return
    end

    of.inputFrame.input:ClearFocus()
    of.set(spellID)
    RefreshSpellInputOption(of)
    if v.callback then
        v.callback(spellID)
    end
end

local function TryAddSpellToList(of, v)
    local spellID = tonumber((of.inputFrame.input:GetText() or ""):trim())
    local spellInfo = spellID and spellID > 0 and GetListEntryInfo(v, spellID)

    if not spellInfo then
        UIErrorsFrame:AddMessage(v.invalidInputText or L["Invalid spell ID"], 1, 0.2, 0.2)
        return
    end

    of.inputFrame.input:SetText("")
    of.inputFrame.input:ClearFocus()
    of.set(true, spellID)
    -- the list table is mutated in place — invalidate the aura containers' cached
    -- filter applications BEFORE the callback re-applies them
    if GW.BumpAuraContainerSettingsGeneration then
        GW.BumpAuraContainerSettingsGeneration()
    end
    if v.callback then
        v.callback(true, spellID)
    end
    RefreshSpellListOption(of, v)
end

local function SettingsInitOptionWidget(of, v)
    of.settingsPath = table.concat({v.gwPanel.header, v.gwPanel.breadcrumb}, "->") .. "->"

    if v.optionType == "dropdown" and v.noNewLine ~= nil and v.noNewLine then
        of.title:Hide()
        of.dropDown:ClearAllPoints()
        of.dropDown:SetPoint("LEFT", 50, 0)
    end

    of:SetScript("OnEnter", function()
        GameTooltip:SetOwner(of, "ANCHOR_CURSOR", 0, 0)
        GameTooltip:ClearLines()
        GameTooltip:AddLine(of.displayName, 1, 1, 1)
        GameTooltip:AddLine(of.desc, 1, 1, 1, true)

        if of.dependenciesInfo and #of.dependenciesInfo > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cffffedba" .. L["Required Settings:"] .. "|r")
            for _, info in ipairs(of.dependenciesInfo) do
                GameTooltip:AddDoubleLine(info.name, info.expected)
            end
        end

        GameTooltip:Show()
    end)
    of:SetScript("OnLeave", GameTooltip_Hide)

    if v.previewFunc then
        local play = of.previewButton
        if not play then
            play = CreateFrame("Button", nil, of)
            play:SetSize(14, 14)
            play:SetPoint("RIGHT", of, "RIGHT", -8, 0)
            play:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrow_right.png")
            play:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrow_right.png", "ADD")
            play:GetNormalTexture():SetVertexColor(0.8, 0.8, 0.8)
            play:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(PREVIEW, 1, 1, 1)
                GameTooltip:Show()
            end)
            play:SetScript("OnLeave", GameTooltip_Hide)
            of.previewButton = play
        end
        play:SetScript("OnClick", function() v.previewFunc() end)
        play:Show()
    elseif of.previewButton then
        of.previewButton:Hide()
    end

    if v.optionType == "colorPicker" then
        local setting = of.get()
        of.button.bg:SetColorTexture(setting.r, setting.g, setting.b)
        of.button:SetScript("OnClick", function()
            if ColorPickerFrame:IsShown() then
                HideUIPanel(ColorPickerFrame)
            else
                ShowColorPicker(of)
            end
        end)
    elseif v.optionType == "dropdown" then
        of.dropDown.OnButtonStateChanged = GW.NoOp
        of.dropDown:GwHandleDropDownBox(nil, nil, nil, 260)
        if v.resetFunc then
            CreateResetButton(of, v).resetButton:SetPoint("RIGHT", of.dropDown, "LEFT", -8, 0)
        end
        of.dropDown:HookScript("OnMouseDown", function(_, button)
            if ShouldHandleIncompatibility(v) then
                if not HandleIncompatibility(v, button, not v.isIncompatibleAddonLoadedButOverride) then
                    return
                end
            end
        end)
        of.dropDown:SetSelectionText(function(selections)
            if #selections == 0 then
                return L["No option selected"]
            elseif #selections > 5 then
                return L["More than 5 options selected (#%s)"]:format(#selections)
            end

            local texts = {}
            local text
            for _, selection in ipairs(selections) do
                if not selection:IsSelectionIgnored() then
                    local entryText = MenuUtil.GetElementText(selection)
                    if v.triState and of.get(selection:GetData().option) == 1 then
                        entryText = L["Not %s"]:format(entryText)
                    end
                    table.insert(texts, entryText)
                end
            end
            if #texts > 0 then
                text = table.concat(texts, LIST_DELIMITER)
            end

            return text
        end)

        of.dropDown:SetupMenu(function(drowpdown, rootDescription)
            local buttonSize = 20
            local maxButtons = 10
            rootDescription:SetScrollMode(buttonSize * maxButtons)

            for idx, option in pairs(v.optionsList) do
                if option == "HEADER" then
                    if idx > 1 then
                        rootDescription:CreateDivider()
                    end
                    local title = rootDescription:CreateTitle(v.optionsNames[idx])
                    title:AddInitializer(function(frame, description, menu)
                        frame.fontString:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
                    end)
                else
                    local function IsSelected(data)
                        if v.hasCheckbox then
                            local isSelected = of.get(data.option)
                            if GW.IsInProfileSwitch and v.callback and isSelected then
                                v.callback(isSelected, data.option)
                            end
                            return isSelected
                        else
                            local isSelected = of.get(data.optionName) == data.option
                            if GW.IsInProfileSwitch and v.callback and isSelected then
                                v.callback(data.option)
                            end
                            return isSelected
                        end
                    end
                    local function SetSelected(data)
                        if v.hasCheckbox then
                            local isSelected
                            if v.triState then
                                -- off -> required (true) -> excluded (1) -> off
                                local current = of.get(data.option)
                                isSelected = (current == true and 1) or (current ~= 1 and true) or false
                            else
                                isSelected = not of.get(data.option)
                            end
                            of.set(isSelected, data.option)

                            if v.callback then
                                v.callback(isSelected, data.option)
                            end
                        else
                            of.set(data.option)
                            if v.callback then
                                v.callback(data.option)
                            end
                        end
                        CheckDependencies()
                    end


                    local entryButton
                    if v.hasCheckbox then
                        entryButton = rootDescription:CreateCheckbox(v.optionsNames[idx], IsSelected, SetSelected, {optionName = v.optionName, option = option})
                    else
                        entryButton = rootDescription:CreateRadio(v.optionsNames[idx], IsSelected, SetSelected, {optionName = v.optionName, option = option})
                    end
                    if v.isOptionEnabled then
                        entryButton:SetEnabled(function() return v.isOptionEnabled(option) end)
                    end

                    entryButton:AddInitializer(function(button, description, menu)
                        if v.hasCheckbox then
                            GW.BlizzardDropdownCheckButtonInitializer(button, description, menu, IsSelected,  {optionName = v.optionName, option = option})
                            -- tri-state: the "excluded" state (1) shows a red cross instead
                            -- of the check; the menu re-runs this initializer on every click
                            if v.triState and button.leftTexture2 then
                                if of.get(option) == 1 then
                                    button.leftTexture2:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/checkboxcrossed.png")
                                else
                                    button.leftTexture2:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/checkboxchecked.png")
                                end
                            end
                        else
                            GW.BlizzardDropdownRadioButtonInitializer(button, description, menu, IsSelected,  {optionName = v.optionName, option = option})
                        end

                        if v.hasSound then
                            local soundButton = MenuTemplates.AttachAutoHideButton(button, "Interface/AddOns/GW2_UI/textures/chat/channel_vc_sound_on.png")
                            soundButton:SetSize(14, 14)
                            soundButton:SetPoint("RIGHT")
                            soundButton:SetScript("OnClick", function()
                                PlaySoundFile(GW.Libs.LSM:Fetch("sound", option), "Master")
                            end)
                        end
                    end)

                    if v.tooltipType then
                        if v.tooltipType == "spell" then
                            -- skip pseudo entries ("None" = 0, "Custom Spell ID..." = -1)
                            if type(option) == "number" and option > 0 then
                                entryButton:SetTooltip(function(tooltip, elementDescription)
                                    GameTooltip:SetSpellByID(option)
                                end)
                            end
                        elseif v.tooltipType == "text" and v.optionTooltips and v.optionTooltips[idx] then
                            entryButton:SetTooltip(function(tooltip, elementDescription)
                                GameTooltip:AddLine(v.optionsNames[idx], 1, 1, 1)
                                GameTooltip:AddLine(v.optionTooltips[idx], nil, nil, nil, true)
                            end)
                        elseif v.tooltipType == "encounter" then
                            entryButton:SetTooltip(function(tooltip, elementDescription)
                                local name, desc = EJ_GetEncounterInfo(option)
                                GameTooltip:AddLine(name, 1, 1, 1)
                                GameTooltip:AddLine(desc, 1, 1, 1, true)
                            end)
                        end
                    end
                end
            end
        end)

        of.dropDown.Text:SetFont(UNIT_NAME_FONT, 12)
        of.dropDown:Enable()
        of.dropDown.Text:SetTextColor(1, 1, 1)
    elseif v.optionType == "list" then
        of.title:ClearAllPoints()
        of.title:SetPoint("TOPLEFT", 5, 0)
        of.list:ClearAllPoints()
        -- same 260 units and right edge as a dropdown control (see the spellList branch)
        of.list:SetPoint("TOPRIGHT", of, "TOPRIGHT", -10, -2)

        if v.resetFunc then
            CreateResetButton(of, v).resetButton:SetPoint("TOPRIGHT", of.list, "TOPLEFT", -8, 0)
        end

        of.listEnabled = true
        of.SetListEnabled = function(self, enabled, titleColor)
            self.listEnabled = enabled
            if self.resetButton then
                self.resetButton:SetEnabled(enabled)
            end
            self.listTextColor = {enabled and 1 or 0.4, enabled and 1 or 0.4, enabled and 1 or 0.4, enabled and 1 or 0.4}
            if titleColor then
                self.title:SetTextColor(unpack(titleColor))
            else
                self.title:SetTextColor(enabled and 1 or 0.4, enabled and 1 or 0.4, enabled and 1 or 0.4, enabled and 1 or 0.4)
            end
            self:RefreshList()
        end
        of.RefreshList = function(self)
            RefreshListOption(self, v)
        end
        of.GetListOrder = function(self)
            return GetOrderedListValues(self, v)
        end
        of.list:EnableMouseWheel(true)
        of.list:SetScript("OnMouseUp", function(_, button)
            if button ~= "LeftButton" then return end

            StopListDrag(of, v)
        end)
        -- a closed window cancels the drag, the ghost sits on UIParent
        of.list:HookScript("OnHide", function()
            of.dragIndex = nil
            StopListDrag(of, v)
        end)
        of.list:SetScript("OnMouseWheel", function(_, delta)
            ScrollListOption(of, v, delta)
        end)

        of:RefreshList()
    elseif v.optionType == "spellInput" then
        GW.SkinEditBox(of.inputFrame.input, {compact = true, placeholder = L["Spell ID"]})
        of.inputFrame.input:SetNumeric(true)
        of.inputFrame.input:SetMaxLetters(10)
        of.spellPreview.label:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)

        -- resets the stored spell back to the automatic pick, only shown while set
        of.clearButton:GwSkinButton(true)
        of.clearButton:SetScript("OnClick", function()
            of.inputFrame.input:SetText("")
            TrySetSpellInput(of, v)
        end)
        of.clearButton:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(RESET .. ": " .. L["Automatic"], 1, 1, 1)
            GameTooltip:Show()
        end)
        of.clearButton:SetScript("OnLeave", GameTooltip_Hide)

        of.spellPreview:SetScript("OnEnter", function(self)
            if not self.spellID then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(self.spellID)
            GameTooltip:Show()
        end)
        of.spellPreview:SetScript("OnLeave", GameTooltip_Hide)

        of.okButton:GwSkinButton(false, true)
        of.inputFrame.input:SetScript("OnEnterPressed", function()
            TrySetSpellInput(of, v)
        end)
        of.okButton:SetScript("OnClick", function()
            TrySetSpellInput(of, v)
        end)

        of.RefreshSpellInput = RefreshSpellInputOption
        RefreshSpellInputOption(of)
    elseif v.optionType == "spellList" then
        of.title:ClearAllPoints()
        of.title:SetPoint("TOPLEFT", 5, 0)

        -- input + OK button together span exactly the same 260 units as a dropdown
        -- control, flush with its right edge at -10. The scrollbar hangs outside that
        -- edge into the unused row padding and only shows when the list overflows —
        -- reserving room for it here would indent the whole widget against every
        -- other control on the page.
        of.okButton:ClearAllPoints()
        of.okButton:SetPoint("TOPRIGHT", of, "TOPRIGHT", -10, -2)
        of.inputFrame:ClearAllPoints()
        of.inputFrame:SetPoint("TOPRIGHT", of.okButton, "TOPLEFT", -5, 0)
        of.inputFrame:SetWidth(205)
        of.list:ClearAllPoints()
        of.list:SetPoint("TOPRIGHT", of.okButton, "BOTTOMRIGHT", 0, -5)
        of.list:SetWidth(260)

        of.spellListEnabled = true
        of.SetSpellListEnabled = function(self, enabled, titleColor)
            self.spellListEnabled = enabled
            self.inputFrame.input:SetEnabled(enabled)
            self.okButton:SetEnabled(enabled)
            if titleColor then
                self.title:SetTextColor(unpack(titleColor))
            else
                self.title:SetTextColor(enabled and 1 or 0.4, enabled and 1 or 0.4, enabled and 1 or 0.4)
            end
            RefreshSpellListOption(self, v)
        end
        of.RefreshSpellList = function(self)
            RefreshSpellListOption(self, v)
        end

        of.okButton:GwSkinButton(false, true)
        GW.SkinEditBox(of.inputFrame.input, {placeholder = L["Spell ID"]})
        of.inputFrame.input:SetNumeric(true)
        of.inputFrame.input:SetScript("OnEnterPressed", function()
            TryAddSpellToList(of, v)
        end)
        of.okButton:SetScript("OnClick", function()
            TryAddSpellToList(of, v)
        end)

        of.list:EnableMouseWheel(true)
        of.list:SetScript("OnMouseWheel", function(_, delta)
            of.spellListScrollOffset = (of.spellListScrollOffset or 0) - delta
            RefreshSpellListOption(of, v)
        end)

        RefreshSpellListOption(of, v)
    elseif v.optionType == "slider" then
        GW.SkinEditBox(of.inputFrame.input, {compact = true})
        of.inputFrame.input:SetTextColor(1, 0.93, 0.73)

        GW.AddSliderValueFill(of.slider)
        of.slider:SetMinMaxValues(v.min, v.max)
        of.slider:SetValue(RoundDec(of.get(), of.decimalNumbers))
        of.slider.sliderMinText:SetText(FormatSliderValue(of, v.min))
        of.slider.sliderMaxText:SetText(FormatSliderValue(of, v.max))
        if v.step then of.slider:SetValueStep(v.step) end
        of.slider:SetObeyStepOnDrag(true)
        of.slider:SetScript("OnValueChanged", function(self)
            if of.gwSyncing then return end
            if ShouldHandleIncompatibility(v) then
                if not HandleIncompatibility(v, nil, not v.isIncompatibleAddonLoadedButOverride) then
                    self:SetValue(of.get())
                    return
                end
            end
            local roundValue = RoundDec(self:GetValue(), of.decimalNumbers)

            of.set(tonumber(roundValue))
            self:GetParent().inputFrame.input:SetText(FormatSliderValue(of, roundValue))
            if v.callback then
                v.callback(tonumber(roundValue))
            end
        end)
        of.inputFrame.input:SetText(FormatSliderValue(of, of.get()))
        of.inputFrame.input:SetScript("OnEnterPressed", function(self)
            if ShouldHandleIncompatibility(v) then
                if not HandleIncompatibility(v, nil, not v.isIncompatibleAddonLoadedButOverride) then
                    self:SetText(FormatSliderValue(of, of.get()))
                    return
                end
            end

            local number = tonumber((self:GetText():gsub("%%", "")))
            if not number then
                number = v.min
            elseif of.isPercent then
                number = number / 100
            end
            local roundValue = Clamp(RoundDec(number, of.decimalNumbers), v.min, v.max)
            self:ClearFocus()
            if v.step and v.step > 0 then
                local min_value = v.min or 0
                roundValue = RoundDec(floor((roundValue - min_value) / v.step + 0.5) * v.step + min_value, of.decimalNumbers)
            end
            self:GetParent():GetParent().slider:SetValue(roundValue)
            self:SetText(FormatSliderValue(of, roundValue))

            of.set(tonumber(roundValue))
            if v.callback then
                v.callback(tonumber(roundValue))
            end
        end)
    elseif v.optionType == "text" then
        GW.SkinEditBox(of.inputFrame.input)
        of.inputFrame.input:SetText(of.get() or "")
        of.inputFrame.input:SetScript("OnEnterPressed", of.inputFrame.input.ClearFocus)
        of.inputFrame.input:SetScript("OnEscapePressed", function(self)
            self:SetText(of.get() or "")
            self:ClearFocus()
        end)
        of.inputFrame.input:HookScript("OnEditFocusLost", function(self)
            if self:GetText() == (of.get() or "") then
                return
            end
            if ShouldHandleIncompatibility(v) then
                if not HandleIncompatibility(v, nil, not v.isIncompatibleAddonLoadedButOverride) then
                    self:SetText(of.get() or "")
                    return
                end
            end
            of.set(self:GetText())
            if v.callback then
                v.callback(self)
            end
        end)
    elseif v.optionType == "boolean" then
        local state = of.get()
        if v.isIncompatibleAddonLoaded and not v.isIncompatibleAddonLoadedButOverride then
            state = false
        end
        of.checkbutton:SetChecked(state)
        of.checkbutton:SetScript("OnClick", function(self, button)
            local toSet = false
            if self:GetChecked() then
                toSet = true
            end
            if ShouldHandleIncompatibility(v) then
                if not HandleIncompatibility(v, button, toSet) then
                    self:SetChecked(not self:GetChecked())
                    return
                end
            end
            of.set(toSet)

            if v.callback then
                v.callback(toSet, of.optionName)
            end
            --Check all dependencies on this option
            CheckDependencies()
        end)
        of:SetScript("OnClick", function(self, button)
            if not of.checkbutton:IsEnabled() then return end
            local toSet = true
            if self.checkbutton:GetChecked() then
                toSet = false
            end
            if ShouldHandleIncompatibility(v) then
                if not HandleIncompatibility(v, button, toSet) then
                    return
                end
            end
            self.checkbutton:SetChecked(toSet)
            of.set(toSet)

            if v.callback ~= nil then
                v.callback(toSet, of.optionName)
            end
            --Check all dependencies on this option
            CheckDependencies()
        end)
    elseif v.optionType == "button" then
        of:SetScript("OnClick", function(_, button)
            if ShouldHandleIncompatibility(v) then
                if not HandleIncompatibility(v, button, not v.isIncompatibleAddonLoadedButOverride) then
                    return
                end
            end
            if v.callback then
                v.callback()
            end
            --Check all dependencies on this option
            CheckDependencies()
        end)
        if v.isNegativeButton then
            of:GwSkinNegativeButton()
        elseif v.isPassiveButton then
            -- a small button at the end of its cell, in line with the dropdowns, the cell itself takes no mouse
            of:GwStripTextures()
            of:EnableMouse(false)
            of.title:Hide()
            local passive = CreateFrame("Button", nil, of, "GwStandardButton")
            passive:SetText(v.name)
            passive:SetSize(passive:GetFontString():GetStringWidth() + 24, 22)
            passive:SetPoint("RIGHT", of, "RIGHT", -10, 0)
            passive:SetScript("OnClick", function() of:Click() end)
            passive:SetScript("OnEnter", of:GetScript("OnEnter"))
            passive:SetScript("OnLeave", GameTooltip_Hide)
            passive:GwSkinPassiveButton()
            of.passiveButton = passive
        else
            of.title:SetTextColor(0, 0, 0)
        end
        of.title:SetShadowColor(0, 0, 0, 0)
    elseif v.optionType == "header" then
        of.title:SetFont(DAMAGE_TEXT_FONT, 16)
        of.title:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    elseif v.optionType == "subHeader" then
        of.title:SetFont(DAMAGE_TEXT_FONT, 14)
        of.title:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    elseif v.optionType == "note" then
        of.title:SetFont(UNIT_NAME_FONT, 12)
        of.title:SetTextColor(0.95, 0.85, 0.65, 1)
        of.title:SetWordWrap(true)
        of.title:SetText(v.name or "")
    elseif v.optionType == "tagDesigner" then
        of.title:Hide()
        of:SetScript("OnEnter", nil)
        of:SetScript("OnLeave", nil)
        GW.CreateTagDesigner(of, v.target, v.desc)
    elseif v.optionType == "tabs" then
        of:SetScript("OnEnter", nil)
        GW.CreateSettingsTabs(of, v)
    end
end
GW.SettingsInitOptionWidget = SettingsInitOptionWidget

local function SettingsMenuButtonSetUp(self, odd)
    self.hover:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
    self.limitHoverStripAmount = 1 --limit that value to 0.75 because we do not use the default hover texture
    if odd then
        self:ClearNormalTexture()
    else
        self:SetNormalTexture("Interface/AddOns/GW2_UI/textures/character/menu-bg.png")
    end

    self:GetFontString():SetJustifyH("LEFT")
    self:GetFontString():SetPoint("LEFT", self, "LEFT", 5, 0)
end
GW.SettingsMenuButtonSetUp = SettingsMenuButtonSetUp

function GW.SetSettingsMenuButtonActive(button, active)
    if not button.activeBar then
        button.activeBar = button:CreateTexture(nil, "OVERLAY")
        button.activeBar:SetPoint("TOPLEFT", 0, 0)
        button.activeBar:SetPoint("BOTTOMLEFT", 0, 0)
        button.activeBar:SetWidth(3)
        button.activeBar:SetColorTexture(GW.Colors.Accent:GetRGB())
    end
    button.activeTexture:SetShown(active)
    button.activeBar:SetShown(active)
end
