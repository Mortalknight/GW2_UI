---@class GW2
local GW = select(2, ...)

local ROW_PAD_X = 8
local ROW_PAD_Y = 8
local COL_GAP   = 8
local CONTENT_W = 550
local DEFAULT_ROW_EXTENT = 40
local MASTER_TOGGLE_SEPARATOR_EXTENT = 5
local GROUP_GAP_EXTENT = 12 -- empty spacer row between different option groups (proximity grouping)

local CreateOrGetOptionWidget
-- the option widgets wait here while the settings menu does not show them
local stash = CreateFrame("Frame", nil, UIParent)
stash:Hide()

local optionTypes = {
    boolean     = {template = "GwOptionBoxTmpl", frame = "Button", newLine = false},
    slider      = {template = "GwOptionBoxSliderTmpl", frame = "Button", newLine = true},
    dropdown    = {template = "GwOptionBoxDropDownTmpl", frame = "Button", newLine = true},
    list        = {template = "GwOptionBoxListTmpl", frame = "Button", newLine = true},
    spellList   = {template = "GwOptionBoxSpellListTmpl", frame = "Button", newLine = true},
    spellInput  = {template = "GwOptionBoxSpellInputTmpl", frame = "Button", newLine = true},
    text        = {template = "GwOptionBoxTextTmpl", frame = "Button", newLine = true},
    button      = {template = "GwButtonTextTmpl", frame = "Button", newLine = false},
    colorPicker = {template = "GwOptionBoxColorPickerTmpl", frame = "Button", newLine = true},
    header      = {template = "GwOptionBoxHeader", frame = "Frame", newLine = true},
    subHeader   = {template = "GwOptionBoxSubHeader", frame = "Frame", newLine = true},
    note        = {template = "GwOptionBoxNote", frame = "Frame", newLine = true},
    tagDesigner = {template = "GwOptionBoxTagDesignerTmpl", frame = "Frame", newLine = true},
    tabs        = {template = "GwOptionBoxTagDesignerTmpl", frame = "Frame", newLine = true},
}

-- =========================
-- Utils
-- =========================
local function Norm(s)
    if not s or s == "" then return "" end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r","")
    s = s:lower():gsub("ä","ae"):gsub("ö","oe"):gsub("ü","ue"):gsub("ß","ss")
    return s
end

local function ResolveForceNewLine(opt)
    local conf = optionTypes[opt.optionType] or {}
    local fnl = (opt.forceNewLine ~= nil) and opt.forceNewLine or (conf.newLine == true)
    if opt.optionType == "dropdown" and opt.noNewLine ~= nil then
        fnl = not opt.noNewLine
    end
    return fnl and true or false
end

local function IsMasterToggle(opt)
    return opt and opt.isMasterToggle == true
end

local function NeedsFullRowWidth(opt)
    local conf = optionTypes[opt.optionType] or {}
    if opt.optionType == "dropdown" and opt.noNewLine then
        return false
    end
    return conf.newLine == true
end

local function GetOptionRowExtent(opt)
    if opt and opt.optionType == "note" then
        -- height follows the wrapped text; the FontString has a fixed width from the
        -- template, so it can be measured before the row gets anchored
        local textHeight = CreateOrGetOptionWidget(opt).title:GetStringHeight()
        return math.max(DEFAULT_ROW_EXTENT, ROW_PAD_Y * 2 + math.ceil(textHeight) + 8)
    end

    if opt and opt.optionType == "list" then
        local optionsList = GW.GetSettingsListOptions(opt) or {}
        local entryCount = math.max(#optionsList, 1)
        local entryHeight = opt.entryHeight or 24
        local maxVisibleRows = tonumber(opt.maxVisibleRows)

        if maxVisibleRows and maxVisibleRows > 0 then
            entryCount = math.min(entryCount, maxVisibleRows)
        end

        return math.max(DEFAULT_ROW_EXTENT, ROW_PAD_Y * 2 + (entryCount * entryHeight))
    end

    if opt and opt.optionType == "spellList" then
        -- entry count is dynamic (user managed) — reserve a fixed window of
        -- maxVisibleRows entries plus the input row, overflow scrolls inside
        local entryHeight = opt.entryHeight or 24
        local visibleRows = tonumber(opt.maxVisibleRows) or 5

        return math.max(DEFAULT_ROW_EXTENT, ROW_PAD_Y * 2 + 30 + (visibleRows * entryHeight))
    end

    if opt and opt.optionType == "tabs" then
        return ROW_PAD_Y * 2 + 222
    end

    if opt and opt.optionType == "tagDesigner" then
        return ROW_PAD_Y * 2 + GW.GetTagDesignerHeight(opt.target, opt.__widget or opt)
    end

    return DEFAULT_ROW_EXTENT
end

local function GetPackedRowExtent(row)
    if row and row.kind == "masterToggleSeparator" then
        return MASTER_TOGGLE_SEPARATOR_EXTENT
    end
    if row and row.kind == "groupGap" then
        return GROUP_GAP_EXTENT
    end

    local extent = DEFAULT_ROW_EXTENT
    for _, opt in ipairs((row and row.cols) or {}) do
        extent = math.max(extent, GetOptionRowExtent(opt))
    end

    return extent
end

local function StashWidget(w)
    w:Hide()
    w:ClearAllPoints()
    w:SetParent(stash)
end


local function AnchorLeftHalf(row, w)
    local half = floor((CONTENT_W - COL_GAP) / 2)
    w:ClearAllPoints()
    w:SetParent(row)
    w:SetPoint("TOPLEFT", ROW_PAD_X, -ROW_PAD_Y)
    w:SetPoint("BOTTOMLEFT", ROW_PAD_X, ROW_PAD_Y)
    w:SetWidth(half)
    w:Show()
end

local function AnchorRightHalf(row, w)
    local half = floor((CONTENT_W - COL_GAP) / 2)
    local startX = ROW_PAD_X + half + COL_GAP
    w:ClearAllPoints()
    w:SetParent(row)
    w:SetPoint("TOPLEFT", startX, -ROW_PAD_Y)
    w:SetPoint("BOTTOMLEFT", startX, ROW_PAD_Y)
    w:SetWidth(half)
    w:Show()
end

local function AnchorFullWidth(row, w)
    w:ClearAllPoints()
    w:SetParent(row)
    w:SetPoint("TOPLEFT", ROW_PAD_X, -ROW_PAD_Y)
    w:SetPoint("BOTTOMLEFT", ROW_PAD_X, ROW_PAD_Y)
    w:SetWidth(CONTENT_W)
    w:Show()
end

local function SetRowMasterToggleSeparatorShown(row, show)
    if show then
        if not row.masterToggleSeparator then
            row.masterToggleSeparator = row:CreateTexture(nil, "ARTWORK")
            row.masterToggleSeparator:SetTexture("Interface/AddOns/GW2_UI/textures/hud/levelreward-sep.png")
            row.masterToggleSeparator:SetTexCoord(0.5, 1, 0, 1)
            row.masterToggleSeparator:SetSize(floor(CONTENT_W / 2), 2)
        end

        row.masterToggleSeparator:ClearAllPoints()
        row.masterToggleSeparator:SetPoint("TOPLEFT", ROW_PAD_X, 5)
        row.masterToggleSeparator:Show()
    elseif row.masterToggleSeparator then
        row.masterToggleSeparator:Hide()
    end
end

local function UpdateMasterToggleStyle(of, hovered)
    if not of or not of.isMasterToggle then return end

    local checked = of.checkbutton and of.checkbutton:GetChecked()
    local r, g, b = GW.Colors.TextColors.LightHeader:GetRGB()

    if of.masterToggleBg then
        local textWidth = of.title:GetStringWidth() + (of.gwNewLabelWidth or 0)
        of.masterToggleBg:SetWidth(math.max(80, math.min(textWidth + 22, of:GetWidth() - 36)))
        of.masterToggleBg:SetColorTexture(r, g, b, hovered and 0.16 or (checked and 0.08 or 0))
    end

    of.masterToggleAccent:SetColorTexture(r, g, b, checked and 0.75 or (hovered and 0.35 or 0))
end

local function SetupMasterToggleStyle(of)
    if not of or not of.isMasterToggle or of.masterToggleStyleHooked then return end

    of.masterToggleStyleHooked = true
    of.masterToggleBg = of:CreateTexture(nil, "BACKGROUND")
    of.masterToggleBg:SetPoint("LEFT", of.title, "LEFT", -9, 0)
    of.masterToggleBg:SetHeight(24)

    of.masterToggleAccent = of:CreateTexture(nil, "ARTWORK")
    of.masterToggleAccent:SetPoint("TOPLEFT", -2, -3)
    of.masterToggleAccent:SetPoint("BOTTOMLEFT", -2, 3)
    of.masterToggleAccent:SetWidth(2)

    of:HookScript("OnEnter", function(self)
        UpdateMasterToggleStyle(self, true)
    end)
    of:HookScript("OnLeave", function(self)
        UpdateMasterToggleStyle(self, false)
    end)
    of:HookScript("OnClick", function(self)
        UpdateMasterToggleStyle(self, self:IsMouseOver())
    end)

    if of.checkbutton then
        of.checkbutton:HookScript("OnEnter", function()
            UpdateMasterToggleStyle(of, true)
        end)
        of.checkbutton:HookScript("OnLeave", function()
            UpdateMasterToggleStyle(of, false)
        end)
        of.checkbutton:HookScript("OnClick", function()
            UpdateMasterToggleStyle(of, of:IsMouseOver())
        end)
        hooksecurefunc(of.checkbutton, "SetChecked", function()
            UpdateMasterToggleStyle(of, of:IsMouseOver())
        end)
    end

    UpdateMasterToggleStyle(of)
end

-- =========================
-- New marker: an option is new until its page was open once
-- =========================
local NEVER_NEW = {header = true, subHeader = true, note = true, tabs = true}

local NEW_LABEL_SCALE = 0.8
local NEW_LABEL_GAP = 6

-- lists and multiple choices with entries of our own, spell lists and lists built by a function change on their own
local function HasFixedEntries(opt)
    return type(opt.optionsList) == "table" and (opt.optionType == "list" or opt.hasCheckbox) and opt.tooltipType ~= "spell"
end

local function IsNewOption(opt)
    local seen = GW.global.seenSettings
    if not seen or NEVER_NEW[opt.optionType] then return false end
    if not seen[opt.seenKey] then return true end

    local entries = GW.global.seenEntries[opt.seenKey]
    for _, value in ipairs(entries and opt.optionsList or {}) do
        if not entries[value] then return true end
    end
    return false
end

local function IsSeenThisVersion(opt)
    local seen = GW.global.seenSettings
    return seen ~= nil and seen[opt.seenKey] == GW.GetVersionString()
end

local function PanelHasNewOptions(panel)
    for _, opt in ipairs(panel.gwOptions) do
        if IsNewOption(opt) then return true end
    end
    return false
end

local function PlaceNewLabel(of)
    local title = of.title
    local isCentered = title:GetJustifyH() == "CENTER"
    local offset = title:GetWrappedWidth() / (isCentered and 2 or 1) + NEW_LABEL_GAP
    of.gwNewLabel:SetPoint("LEFT", title, isCentered and "CENTER" or "LEFT", offset / NEW_LABEL_SCALE, 0)
end

local function CreateNewLabel(of)
    local label = CreateFrame("Frame", nil, of, "NewFeatureLabelTemplate")
    label:SetScale(NEW_LABEL_SCALE)
    of.gwNewLabel = label
    of.gwNewLabelWidth = label:GetTextWidth() * NEW_LABEL_SCALE + NEW_LABEL_GAP
    -- a long name wraps earlier, the label would run into the controls
    of.title:SetWidth(of.title:GetWidth() - of.gwNewLabelWidth)
    hooksecurefunc(of.title, "SetText", function() PlaceNewLabel(of) end)
    PlaceNewLabel(of)
end

-- glows until the option was seen, then stays dimmed for the rest of this version
local function UpdateNewLabel(of)
    local isNew = IsNewOption(of)
    local isMarked = (isNew or IsSeenThisVersion(of)) and of.title:IsShown()
    if isMarked and not of.gwNewLabel then
        CreateNewLabel(of)
    end
    if of.gwNewLabel then
        of.gwNewLabel:SetShown(isMarked)
        of.gwNewLabel.Glow:SetShown(isNew)
        of.gwNewLabel:SetAlpha(isNew and 1 or 0.5)
    end
end

-- the first run knows every option, except the ones marked by hand as new in this version
local function SeedSeenSettings()
    if not GW.global then return end
    local isFirstRun = not GW.global.seenSettings
    local seen = GW.global.seenSettings or CopyTable(GW.HiddenSettingKeys)
    local seenEntries = GW.global.seenEntries or {}
    GW.global.seenSettings, GW.global.seenEntries = seen, seenEntries
    for _, panel in ipairs(GW.SettingsPanels) do
        for _, opt in ipairs(panel.gwOptions) do
            if isFirstRun and not opt.legacyNew then
                seen[opt.seenKey] = true
            end
            if HasFixedEntries(opt) and not seenEntries[opt.seenKey] then
                local entries = {}
                for _, value in ipairs(opt.optionsList) do
                    entries[value] = true
                end
                seenEntries[opt.seenKey] = entries
            end
        end
    end
end

-- leaving a page marks its options as seen, except those of tabs that were not opened
local function MarkOptionsSeen(opts)
    local seen = GW.global and GW.global.seenSettings
    if not seen then return end
    for _, opt in ipairs(opts) do
        if IsNewOption(opt) and (not opt.tab or opt.gwPanel.seenTabs[opt.tab]) then
            seen[opt.seenKey] = GW.GetVersionString()
            local entries = GW.global.seenEntries[opt.seenKey]
            for _, value in ipairs(entries and opt.optionsList or {}) do
                entries[value] = true
            end
            if opt.__widget then
                UpdateNewLabel(opt.__widget)
            end
        end
    end
end

function GW.UpdateGameMenuNewLabel(button)
    if not button.gwNewLabel then
        button.gwNewLabel = CreateFrame("Frame", nil, button, "NewFeatureLabelTemplate")
        button.gwNewLabel:SetScale(0.8)
        button.gwNewLabel:SetPoint("CENTER", button:GetFontString(), "LEFT", -18, 7)
    end
    local hasNew = false
    for _, panel in ipairs(GW.SettingsPanels) do
        hasNew = hasNew or PanelHasNewOptions(panel)
    end
    button.gwNewLabel:SetShown(hasNew)
end

-- =========================
-- Panels / Options
-- =========================
CreateOrGetOptionWidget = function(opt)
    if opt.__widget then
        return opt.__widget
    end
    local conf = optionTypes[opt.optionType]
    if not conf then return nil end

    local of = CreateFrame(conf.frame, nil, stash, conf.template)
    of:Hide()

    of.displayName = opt.name
    for k, val in pairs(opt) do of[k] = val end
    of.forceNewLine = ResolveForceNewLine(opt)

    -- Basistitle (falls vorhanden im Template)
    of.title:SetFont(DAMAGE_TEXT_FONT, 12)
    of.title:SetShadowColor(0, 0, 0, 1)
    of.title:SetText(of.displayName or "")
    if of.isMasterToggle then
        of.title:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    else
        of.title:SetTextColor(1, 1, 1)
    end
    -- Deine vorhandene Typ-spezifische Logik hier hinein:
    GW.SettingsInitOptionWidget(of, opt)
    UpdateNewLabel(of)
    SetupMasterToggleStyle(of)

    -- subtle hover feedback on every interactive row (master toggles have their own)
    if not of.isMasterToggle and opt.optionType ~= "header" and opt.optionType ~= "subHeader" and opt.optionType ~= "note"
        and opt.optionType ~= "tagDesigner" and opt.optionType ~= "tabs" then
        local hover = of:CreateTexture(nil, "BACKGROUND")
        hover:SetAlpha(0)
        hover:SetAllPoints(of)
        of:HookScript("OnEnter", function(self)
            local blocked = (self.isIncompatibleAddonLoaded and not self.isIncompatibleAddonLoadedButOverride) or self.gamepadReplaced or self.missingRequiredAddon
            hover:SetColorTexture((blocked and GW.Colors.SkinColors.Negative or GW.Colors.TextColors.LightHeader):GetRGB())
            hover:SetAlpha(blocked and 0.1 or 0.05)
        end)
        of:HookScript("OnLeave", function() hover:SetAlpha(0) end)
    end

    opt.__widget = of
    -- built after the last dependency check, so it catches up on its own
    GW.UpdateSettingsWidgetDependencies(of)

    return of
end

-- group key used for the visual proximity grouping: a header starts the group that
-- carries its name, options belong to the group named by their group/groupHeaderName.
-- "group" exists for options that belong together but should not carry a header.
local function GetGroupKey(opt)
    if opt.optionType == "header" or opt.optionType == "subHeader" then
        return Norm(opt.name or "")
    end
    return Norm(opt.group or opt.groupHeaderName or "")
end

-- An empty key means "not specified", NOT "a group of its own" — several panels set
-- groupHeaderName on only some options of a section, and treating the gaps as their own
-- group tore those sections apart. Unspecified options join whatever surrounds them.
local function SameGroup(a, b)
    local ka, kb = GetGroupKey(a), GetGroupKey(b)
    return ka == kb or ka == "" or kb == ""
end

-- Options may carry an isVisible predicate (notes that only apply in a certain state).
-- Unlike "hidden", which is evaluated once at creation, this is re-checked on every
-- rebuild — see GW.RefreshSettingsHub.
local function IsOptionVisible(opt)
    if not opt.isVisible then return true end
    local ok, visible = pcall(opt.isVisible)
    if not ok then return true end -- a broken predicate must not swallow the option
    return visible == true
end

local function PackOptionsIntoRows(allOptions)
    local options = {}
    for _, opt in ipairs(allOptions) do
        if IsOptionVisible(opt) then
            options[#options + 1] = opt
        end
    end

    local rows, i = {}, 1
    local lastGroupKey

    local function AddMasterToggleSeparatorIfNeeded(lastIndex)
        if IsMasterToggle(options[lastIndex]) and options[lastIndex + 1] and not IsMasterToggle(options[lastIndex + 1]) then
            rows[#rows+1] = { kind = "masterToggleSeparator" }
        end
    end

    -- spacer between two rows whose group differs — proximity does the grouping
    -- without needing a visible header. Skipped right after a header/separator row,
    -- those already separate visually.
    local function AddGroupGapIfNeeded(opt)
        local groupKey = GetGroupKey(opt)
        local wantsGap = opt.startsGroup == true

        if groupKey ~= "" then
            wantsGap = wantsGap or (lastGroupKey ~= nil and groupKey ~= lastGroupKey)
            lastGroupKey = groupKey -- an unspecified key must not reset the current group
        end

        if not wantsGap then return end

        local lastRow = rows[#rows]
        if not (lastRow and lastRow.cols) then return end

        local lastOpt = lastRow.cols[1]
        if lastOpt and lastOpt.optionType ~= "header" and lastOpt.optionType ~= "subHeader" then
            rows[#rows+1] = { kind = "groupGap" }
        end
    end

    while i <= #options do
        local a = options[i]; if not a then break end
        AddGroupGapIfNeeded(a)
        if ResolveForceNewLine(a) then
            rows[#rows+1] = { cols = {a} }
            AddMasterToggleSeparatorIfNeeded(i)
            i = i + 1
        else
            local b = options[i + 1]
            if b and not ResolveForceNewLine(b) and IsMasterToggle(a) == IsMasterToggle(b)
                and SameGroup(a, b) and not b.startsGroup then
                rows[#rows+1] = { cols = {a, b} }
                AddMasterToggleSeparatorIfNeeded(i + 1)
                i = i + 2
            else
                rows[#rows+1] = { cols = {a} }
                AddMasterToggleSeparatorIfNeeded(i)
                i = i + 1
            end
        end
    end
    return rows
end

-- the callers change the widget, so it is built if it does not exist yet
function GW.FindSettingsWidgetByOption(settingName)
    local opt = GW.SettingsOptionsByName[settingName]
    return opt and CreateOrGetOptionWidget(opt)
end

-- the widget if it is built, otherwise the option data it would be built from
function GW.FindSettingsOption(settingName)
    local opt = GW.SettingsOptionsByName[settingName]
    return opt and (opt.__widget or opt)
end

-- the built widgets; buildMissing builds the rest too
function GW.GetAllSettingsWidgets(buildMissing)
    local out = {}
    for _, panel in ipairs(GW.SettingsPanels) do
        for _, opt in ipairs(panel.gwOptions) do
            out[#out + 1] = buildMissing and CreateOrGetOptionWidget(opt) or opt.__widget
        end
    end
    return out
end

function GW.LoadSettingsPanels()
    GW.LoadGeneralPanel()
    GW.LoadHudPanel()
    GW.LoadActionbarPanel()
    GW.LoadPlayerPanel()
    GW.LoadTargetPanel()
    GW.LoadRaidPanel()
    GW.LoadInterfaceFeaturesPanel()
    GW.LoadObjectivesPanel()
    GW.LoadChatPanel()
    GW.LoadTooltipPanel()
    GW.LoadNotificationsPanel()
    GW.LoadSkinsPanel()
    GW.LoadFontsPanel()
    SeedSeenSettings()
    GW.SettingsPanelsLoaded = true
end

-- the settings menu (settingsHub.lua) lays out the option widgets
GW.SettingsRows = {
    ROW_PAD_X = ROW_PAD_X,
    ROW_PAD_Y = ROW_PAD_Y,
    CONTENT_W = CONTENT_W,
    Norm = Norm,
    CreateOrGetOptionWidget = CreateOrGetOptionWidget,
    StashWidget = StashWidget,
    PackOptionsIntoRows = PackOptionsIntoRows,
    IsOptionVisible = IsOptionVisible,
    GetOptionRowExtent = GetOptionRowExtent,
    GetPackedRowExtent = GetPackedRowExtent,
    NeedsFullRowWidth = NeedsFullRowWidth,
    AnchorLeftHalf = AnchorLeftHalf,
    AnchorRightHalf = AnchorRightHalf,
    AnchorFullWidth = AnchorFullWidth,
    SetRowMasterToggleSeparatorShown = SetRowMasterToggleSeparatorShown,
    IsNewOption = IsNewOption,
    IsSeenThisVersion = IsSeenThisVersion,
    MarkOptionsSeen = MarkOptionsSeen,
}
