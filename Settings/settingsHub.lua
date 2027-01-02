---@class GW2
local GW = select(2, ...)
local L = GW.L

-- the settings menu. It shows the options of the settings panels (GW.CreateSettingsPanel), their widgets are built on
-- first use and go back to the stash when a row lets them go.
local S
local hub
local areas
local ROW_W
local TOP_EXTENT = 70
local TITLE_EXTENT = 34
local NAV_W = 220
local TILE_W, TILE_H, TILE_GAP = 195, 72, 10
local TILE_TEXTURE = "Interface/AddOns/GW2_UI/textures/uistuff/settingshub/tile.png"
local HOLIDAY_DECOR = {[141] = "winterveil", [181] = "noblegarden", [321] = "harvestfestival", [324] = "hallowsend", [327] = "lunarfestival", [335] = "love", [341] = "midsummer", [423] = "love"}
local GRID_W = 4 * TILE_W + 3 * TILE_GAP
local tabWidgets = {}

local function IsHeader(opt)
    return opt.optionType == "header" or opt.optionType == "subHeader"
end

local function HasNew(opts)
    for _, opt in ipairs(opts) do
        if S.IsNewOption(opt) then return true end
    end
    return false
end

local function HasContent(opts)
    for _, opt in ipairs(opts) do
        if not IsHeader(opt) and opt.optionType ~= "note" then return true end
    end
    return false
end

-- pages of other addons get an area of their own
local function GetAddonArea()
    local known = {}
    for _, area in ipairs(GW.SettingsHubAreas) do
        for _, section in ipairs(area.sections) do
            known[section.panel] = true
        end
    end
    local area = {name = ADDONS, icon = "Interface/AddOns/GW2_UI/textures/character/settings-window-icon.png", sections = {}, top = {}}
    for _, panel in ipairs(GW.SettingsPanels) do
        if not known[panel.panelId] then
            tinsert(area.sections, {panel = panel.panelId})
        end
    end
    return area
end

local function ResolveAreas()
    local panels = {}
    for _, panel in ipairs(GW.SettingsPanels) do
        panels[panel.panelId] = panel
    end

    local all = {unpack(GW.SettingsHubAreas)}
    tinsert(all, GetAddonArea())
    local taken = {}
    for _, filtered in ipairs({true, false}) do
        for _, area in ipairs(all) do
            for _, section in ipairs(area.sections) do
                section.opts = section.opts or {}
                local panel = panels[section.panel]
                if panel and (section.filter ~= nil) == filtered then
                    section.panelData = panel
                    local header
                    for _, opt in ipairs(panel.gwOptions) do
                        if opt.optionType == "header" then header = opt.name end
                        if not taken[opt] and (not filtered or section.filter(opt, header)) then
                            taken[opt] = true
                            tinsert(section.opts, opt)
                        end
                    end
                end
            end
        end
    end

    local list = {}
    for _, area in ipairs(all) do
        area.shownSections = {}
        for _, section in ipairs(area.sections) do
            if section.panelData and HasContent(section.opts) then
                local crumb = section.panelData.breadcrumb
                local header = section.panelData.header
                section.name = section.name
                    or (crumb and crumb ~= "" and crumb ~= GENERAL and crumb)
                    or (header and header ~= GENERAL and header ~= area.name and header)
                    or GENERAL
                section.area = area
                tinsert(area.shownSections, section)
            end
        end
        area.topOpts = {}
        for _, top in ipairs(area.top) do
            local key, label = top, nil
            if type(top) == "table" then
                key, label = top[1], top[2]
            end
            local opt = GW.SettingsOptionsByName[key]
            if opt then
                tinsert(area.topOpts, {opt = opt, label = label})
            end
        end
        if #area.shownSections > 0 then
            tinsert(list, area)
        end
    end
    return list
end

-- =========================
-- Rows
-- =========================
local function ReleaseRow(row)
    if row.labeled then
        row.labeled.title:SetText(row.labeledText)
        row.labeled = nil
    end
    for _, key in ipairs({"leftAssigned", "rightAssigned"}) do
        local w = row[key]
        if w then
            if w:GetParent() == row then
                S.StashWidget(w)
            end
            row[key] = nil
        end
    end
    S.SetRowMasterToggleSeparatorShown(row, false)
    if row.titleButton then row.titleButton:Hide() end
    if row.desc then row.desc:SetText("") end
    if row.card then row.card:Hide() end
end

local function Borrow(row, key, opt)
    local w = S.CreateOrGetOptionWidget(opt)
    if not w then return end
    row[key] = w
    return w
end

local function InitTitleRow(row, item)
    if not row.titleButton then
        local button = CreateFrame("Button", nil, row)
        button:SetAllPoints()
        button.text = button:CreateFontString(nil, "OVERLAY")
        button.text:SetFont(DAMAGE_TEXT_FONT, 16)
        button.text:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
        button.text:SetPoint("LEFT", S.ROW_PAD_X, -4)
        button.line = button:CreateTexture(nil, "ARTWORK")
        button.line:SetColorTexture(GW.Colors.SkinColors.HeaderBorder:GetRGBA())
        button.line:SetHeight(1)
        button.line:SetPoint("BOTTOMLEFT", S.ROW_PAD_X, 2)
        button.line:SetPoint("BOTTOMRIGHT", -S.ROW_PAD_X, 2)
        button:SetScript("OnEnter", function(self) self.text:SetTextColor(GW.Colors.FallbackWhite:GetRGB()) end)
        button:SetScript("OnLeave", function(self) self.text:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB()) end)
        button:SetScript("OnClick", function(self)
            self.section.panelData.shownTab = self.tab or self.section.panelData.shownTab
            hub:OpenArea(self.section.area, self.section)
        end)
        row.titleButton = button
    end
    row.titleButton.section, row.titleButton.tab = item.section, item.tab
    row.titleButton.text:SetText(item.section.area.name .. "  " .. GW.Colors.SkinColors.SubText:WrapTextInColorCode(">") .. "  " .. item.section.name)
    row.titleButton:Show()
end

local function InitTopRow(row, item)
    if not row.card then
        row.card = row:CreateTexture(nil, "BACKGROUND")
        row.card:SetColorTexture(GW.Colors.SkinColors.Chip:GetRGBA())
        row.card:SetPoint("TOPLEFT", 2, -2)
        row.card:SetPoint("BOTTOMRIGHT", -2, 4)
        row.desc = row:CreateFontString(nil, "OVERLAY")
        row.desc:SetFont(UNIT_NAME_FONT, 12)
        row.desc:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
        row.desc:SetJustifyH("LEFT")
        row.desc:SetJustifyV("TOP")
        row.desc:SetWidth(S.CONTENT_W - 8)
        row.desc:SetPoint("TOPLEFT", S.ROW_PAD_X + 4, -38)
        row.desc:SetMaxLines(2)
    end
    row.card:Show()
    local w = Borrow(row, "leftAssigned", item.opt)
    if not w then return end
    w:ClearAllPoints()
    w:SetParent(row)
    w:SetPoint("TOPLEFT", S.ROW_PAD_X, -S.ROW_PAD_Y)
    w:SetSize(S.NeedsFullRowWidth(w) and S.CONTENT_W or math.floor((S.CONTENT_W - 8) / 2), 24)
    w:Show()
    if item.label then
        row.labeled, row.labeledText = w, w.title:GetText()
        w.title:SetText(item.label)
    end
    row.desc:SetText(item.opt.desc or "")
end

local function InitRow(row, item)
    ReleaseRow(row)
    row:SetWidth(ROW_W)

    if item.kind == "masterToggleSeparator" then
        S.SetRowMasterToggleSeparatorShown(row, true)
        return
    elseif item.kind == "groupGap" then
        return
    elseif item.kind == "title" then
        InitTitleRow(row, item)
        return
    elseif item.kind == "top" then
        InitTopRow(row, item)
        return
    end

    local leftOpt, rightOpt = item.cols[1], item.cols[2]
    local leftW = Borrow(row, "leftAssigned", leftOpt)
    local rightW = rightOpt and not leftOpt.forceNewLine and Borrow(row, "rightAssigned", rightOpt)
    if leftW and rightW then
        S.AnchorLeftHalf(row, leftW)
        S.AnchorRightHalf(row, rightW)
    elseif leftW then
        if S.NeedsFullRowWidth(leftW) then
            S.AnchorFullWidth(row, leftW)
        else
            S.AnchorLeftHalf(row, leftW)
        end
    end
end

local function GetExtent(_, item)
    if item.kind == "top" then return TOP_EXTENT end
    if item.kind == "title" then return TITLE_EXTENT end
    return S.GetPackedRowExtent(item)
end

-- a section leaves out the header with its own name, the options of the other tabs and the header of the shown one
local function AddPackedRows(dp, opts, section)
    local list = {}
    for _, opt in ipairs(opts) do
        local isTabLeftOut = opt.tab and (opt.optionType == "header" or opt.tab ~= opt.gwPanel.shownTab)
        if not section or not (isTabLeftOut or IsHeader(opt) and opt.name == section.name) then
            tinsert(list, opt)
        end
    end
    for _, row in ipairs(S.PackOptionsIntoRows(list)) do
        dp:Insert(row)
    end
end

-- what decides the rows: the isVisible notes and the height of the text designers
local function VisibilitySignature(opts)
    local parts = {}
    for _, opt in ipairs(opts or {}) do
        if opt.isVisible then
            local ok, visible = pcall(opt.isVisible)
            parts[#parts + 1] = (not ok or visible) and "1" or "0"
        end
        if opt.optionType == "tagDesigner" then
            parts[#parts + 1] = math.floor(S.GetOptionRowExtent(opt))
        end
    end
    return table.concat(parts)
end

-- =========================
-- Content
-- =========================
local function LeaveRows()
    if not hub.shownSearch then
        S.MarkOptionsSeen(hub.shownOpts or {})
    end
    hub.shownOpts = nil
end

local function ShowRows(dp, opts, isSearch)
    if hub.shownOpts ~= opts then
        LeaveRows()
    end
    hub.shownOpts, hub.shownSearch = opts, isSearch
    hub.signature = VisibilitySignature(opts)
    hub.content.ScrollBox:SetDataProvider(dp, ScrollBoxConstants.RetainScrollPosition)
    hub.content.empty:SetShown(dp:IsEmpty())
end

local function SetContentTitle(context, title)
    hub.content.context:SetText(context or "")
    hub.content.title:SetText(title or "")
end

-- sections of panels with a preview button get one in the header that clicks it
local function UpdatePreviewButton()
    local preview = hub.content.preview
    preview:SetShown(preview.target ~= nil)
    if preview.target then
        local enabled = not preview.target.previewEnabled or preview.target.previewEnabled()
        preview:SetEnabled(enabled)
        preview:SetAlpha(enabled and 1 or 0.4)
    end
end

local function ShowSection(section, keepScroll)
    local dp = CreateDataProvider()
    if section == "top" then
        local opts = {}
        for _, top in ipairs(hub.area.topOpts) do
            dp:Insert({kind = "top", opt = top.opt, label = top.label})
            tinsert(opts, top.opt)
        end
        SetContentTitle(hub.area.name, L["Most important"])
        ShowRows(dp, opts)
    else
        if section.panelData.shownTab then
            section.panelData.seenTabs[section.panelData.shownTab] = true
        end
        AddPackedRows(dp, section.opts, section)
        SetContentTitle(hub.area.name, section.name)
        ShowRows(dp, section.opts)
    end
    if not keepScroll then
        hub.content.ScrollBox:ScrollToBegin()
    end
    hub.section = section
    hub.content.preview.target = section ~= "top" and section.panelData.preview and section.panelData or nil
    UpdatePreviewButton()
    for _, button in ipairs(hub.navButtons) do
        GW.SetSettingsMenuButtonActive(button, button:IsShown() and button.section == section)
        button.newIcon:SetShown(button:IsShown() and button.section ~= "top" and HasNew(button.section.opts))
    end
end

local function Search(text, keepScroll)
    local q = S.Norm(text)
    local findNew = q == "new" or q == S.Norm(NEW)
    local dp, all = CreateDataProvider(), {}
    for _, area in ipairs(areas) do
        for _, section in ipairs(area.shownSections) do
            local hits, headers, tab = {}, {}, nil
            for _, opt in ipairs(section.opts) do
                opt.gwSearchText = opt.gwSearchText or strjoin("\n", S.Norm(opt.name), S.Norm(opt.groupHeaderName), S.Norm(opt.desc))
                if IsHeader(opt) then
                    if opt.optionType == "header" then wipe(headers) end
                    headers[opt.optionType] = opt.name ~= section.name and opt or nil
                elseif opt.optionType ~= "tabs" and (opt.gwSearchText:find(q, 1, true) or findNew and (S.IsNewOption(opt) or S.IsSeenThisVersion(opt))) then
                    tinsert(all, opt)
                    if S.IsOptionVisible(opt) then
                        -- the headers above the hit, once per group
                        hits[#hits + 1] = headers.header
                        hits[#hits + 1] = headers.subHeader
                        wipe(headers)
                        tinsert(hits, opt)
                        tab = tab or opt.tab
                    end
                end
            end
            if #hits > 0 then
                dp:Insert({kind = "title", section = section, tab = tab})
                AddPackedRows(dp, hits)
            end
        end
    end
    SetContentTitle(nil, SETTINGS_SEARCH_RESULTS or SEARCH)
    hub.content.preview.target = nil
    UpdatePreviewButton()
    if not keepScroll then
        hub.content.ScrollBox:ScrollToBegin()
    end
    ShowRows(dp, all, true)
end

-- =========================
-- Views
-- =========================
local function SetLongBanner(t)
    hub.home.art:SetHeight(GW.lerp(200, 336, t))
    for _, tex in ipairs({hub.home.art, hub.home.decor}) do
        tex:SetAlpha(GW.lerp(1, 0.4, t))
        tex:SetTexCoord(0, 0.763671875, 0.24, GW.lerp(0.65, 0.93, t))
    end
end

local function SetTint(hour)
    local r, g, b = GW.Colors.DayTint:EvaluateUnpacked(hour)
    hub.home.art:SetVertexColor(r, g, b)
    hub.home.decor:SetVertexColor(r, g, b)
end

local function ShowHoliday(id)
    hub.home.decor:SetTexture(HOLIDAY_DECOR[id] and "Interface/AddOns/GW2_UI/textures/uistuff/settingshub/holiday-" .. HOLIDAY_DECOR[id] .. ".png")
end

-- the offsets of the calendar count from the month it shows
local function GetTodaysHoliday()
    local today, shown = C_DateAndTime.GetCurrentCalendarTime(), C_Calendar.GetMonthInfo()
    local offset = (today.year - shown.year) * 12 + today.month - shown.month
    for i = 1, C_Calendar.GetNumDayEvents(offset, today.monthDay) do
        local event = C_Calendar.GetDayEvent(offset, today.monthDay, i)
        if GW.NotSecretValue(event.calendarType) and event.calendarType == "HOLIDAY" and HOLIDAY_DECOR[event.eventID] then
            return event
        end
    end
end

local function UpdateTint()
    local hour, minute = GetGameTime()
    local event = GetTodaysHoliday()
    SetTint(hour + minute / 60)
    ShowHoliday(event and event.eventID)
end

local function ResetBreadcrumb()
    hub.headerBreadcrumb:SetText(hub.view ~= "home" and hub.area and hub.area.name or "")
end

local function SetHomeSearch(on)
    local home, content = hub.home, hub.content
    home.searching = on
    home.grid:SetShown(not on)
    for _, part in ipairs(content.header) do
        part:SetShown(not on)
    end
    content:ClearAllPoints()
    if on then
        content:SetPoint("TOPLEFT", home.left - 10, -32)
        content:SetPoint("BOTTOMRIGHT", -home.left, 56)
    else
        content:SetPoint("TOPLEFT", NAV_W + 21, 0)
        content:SetPoint("BOTTOMRIGHT")
        LeaveRows()
        hub.UpdateTilesNew()
        content.ScrollBox:SetDataProvider(CreateDataProvider())
    end
    content:SetShown(on)
    content:SetAlpha(on and 0 or 1)
    GW.AddToAnimation("GW_SETTINGS_HUB_SEARCH", home.searchProgress or 0, on and 1 or 0, GetTime(), 0.25, function(p)
        home.searchProgress = p
        home.question:SetPoint("TOP", 0, GW.lerp(-55, -16, p))
        if not home.infoPage then
            SetLongBanner(p)
        end
        if home.searching then
            content:SetAlpha(p)
        else
            home.grid:SetAlpha(1 - p)
        end
    end)
end

local function SetView(view)
    if hub.home.searching and view ~= "home" then
        SetHomeSearch(false)
    end
    hub.view = view
    hub.home:SetShown(view == "home")
    hub.nav:SetShown(view ~= "home")
    hub.content:SetShown(view ~= "home")
    if view == "home" then
        LeaveRows()
        hub.UpdateTilesNew()
        hub.content.ScrollBox:SetDataProvider(CreateDataProvider())
        hub.headerBreadcrumb:SetText("")
    end
end

local function LayoutNav(area)
    local index = 0
    local function AddButton(text, section)
        index = index + 1
        local button = hub.navButtons[index]
        if not button then
            button = CreateFrame("Button", nil, hub.nav, "GwCharacterPanelMenuButtonTemplate")
            button:SetSize(NAV_W, 32)
            button:SetText(text)
            GW.SettingsMenuButtonSetUp(button, index % 2 == 1)
            button.newIcon = CreateFrame("Frame", nil, button, "NewFeatureLabelTemplate")
            button.newIcon:SetScale(0.8)
            button.newIcon:SetPoint("RIGHT", -36, 0)
            button:SetScript("OnClick", function(self) hub:OpenArea(hub.area, self.section) end)
            hub.navButtons[index] = button
        end
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", hub.nav, "TOPLEFT", 0, -78 - (index - 1) * 32)
        button:SetText(text)
        button.section = section
        button:Show()
    end
    if area then
        if #area.topOpts > 0 then
            AddButton(L["Most important"], "top")
        end
        for _, section in ipairs(area.shownSections) do
            AddButton(section.name, section)
        end
    end
    for i = index + 1, #hub.navButtons do
        hub.navButtons[i]:Hide()
        hub.navButtons[i].section = nil
    end
end

local function ClearSearch()
    hub.ignoreSearch = true
    for _, box in ipairs({hub.home.search, hub.nav.search}) do
        box:SetText("")
        box:ClearFocus()
    end
    hub.ignoreSearch = false
end

local function OnSearchChanged(self)
    local text = self:GetText()
    if hub.ignoreSearch then return end
    if text == "" then
        if hub.home.searching then
            SetHomeSearch(false)
        elseif hub.view == "search" then
            if hub.area then
                hub:OpenArea(hub.area, hub.section)
            else
                ClearSearch()
                SetView("home")
            end
        end
        return
    end
    if hub.view == "home" then
        if not hub.home.searching then
            SetHomeSearch(true)
        end
    else
        hub.view = "search"
    end
    Search(text)
end

function GW.RefreshSettingsHub()
    if not hub or not hub:IsShown() or (hub.view == "home" and not hub.home.searching) then return end
    if VisibilitySignature(hub.shownOpts) ~= hub.signature then
        if hub.home.searching then
            Search(hub.home.search:GetText(), true)
        elseif hub.view == "search" then
            Search(hub.nav.search:GetText(), true)
        else
            ShowSection(hub.section, true)
        end
    end
    for _, of in ipairs(tabWidgets) do
        if of:IsVisible() then of.RefreshTabs() end
    end
    UpdatePreviewButton()
    hub.UpdateReloadHint()
end

-- =========================
-- Build
-- =========================
local function SetTileHighlight(tile, on)
    tile.hover:SetShown(on)
    tile.accent:SetShown(on)
end

local function CreateTile(parent, text, desc, icon, onClick)
    local tile = CreateFrame("Button", nil, parent)
    tile:SetSize(TILE_W, TILE_H)
    tile.bg = tile:CreateTexture(nil, "BACKGROUND")
    tile.bg:SetAllPoints()
    tile.bg:SetTexture(TILE_TEXTURE)
    tile.hover = tile:CreateTexture(nil, "BORDER")
    tile.hover:SetAllPoints()
    tile.hover:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
    tile.hover:SetVertexColor(GW.Colors.SkinColors.CardHover:GetRGBA())
    tile.hover:Hide()
    tile.accent = tile:CreateTexture(nil, "ARTWORK")
    tile.accent:SetColorTexture(GW.Colors.Accent:GetRGB())
    tile.accent:SetPoint("TOPLEFT")
    tile.accent:SetPoint("BOTTOMLEFT")
    tile.accent:SetWidth(3)
    tile.accent:Hide()
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon:SetSize(40, 40)
    tile.icon:SetPoint("LEFT", 12, 0)
    tile.icon:SetTexture(icon)
    tile.name = tile:CreateFontString(nil, "OVERLAY")
    tile.name:SetFont(DAMAGE_TEXT_FONT, 15)
    tile.name:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    tile.name:SetJustifyH("LEFT")
    tile.name:SetMaxLines(2)
    tile.name:SetText(text)
    if desc then
        tile.name:SetWidth(TILE_W - 70)
        tile.desc = tile:CreateFontString(nil, "OVERLAY")
        tile.desc:SetFont(UNIT_NAME_FONT, 11)
        tile.desc:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
        tile.desc:SetJustifyH("LEFT")
        tile.desc:SetWidth(TILE_W - 70)
        tile.desc:SetPoint("TOPLEFT", tile.name, "BOTTOMLEFT", 0, -4)
        tile.desc:SetMaxLines(tile.name:GetNumLines() > 1 and 1 or 2)
        tile.desc:SetText(desc)
        tile.name:SetPoint("TOPLEFT", tile.icon, "RIGHT", 10, (tile.name:GetStringHeight() + 4 + tile.desc:GetStringHeight()) / 2)
    end
    tile:SetScript("OnEnter", function(self)
        SetTileHighlight(self, true)
        if desc and (self.name:IsTruncated() or self.desc:IsTruncated()) then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(text)
            GameTooltip_AddHighlightLine(GameTooltip, desc, true)
            GameTooltip:Show()
        end
    end)
    tile:SetScript("OnLeave", function(self)
        SetTileHighlight(self, self.active)
        if GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
    tile:SetScript("OnClick", function(...)
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
        onClick(...)
    end)
    return tile
end

local function SetTileActive(tile, active)
    tile.active = active
    SetTileHighlight(tile, active)
end

local function ShowInfo(page)
    local home = hub.home
    if page == home.infoPage then
        page = nil
    end
    if home.searching then
        ClearSearch()
        SetHomeSearch(false)
    end
    home.infoPage = page
    home.pageTitle:SetText(page and page.name or "")
    home.grid:SetShown(not page)
    home.question:SetShown(not page)
    home.search:SetShown(not page)
    SetLongBanner(page and 1 or 0)
    home.info:SetShown(page ~= nil)
    for _, other in ipairs(home.infoPages) do
        SetTileActive(other.tile, other == page)
        other.view:SetShown(other.view == (page and page.view))
    end
    if page then
        page.show(page)
    end
end

local function ShowChangelog(page, keepScroll)
    local list = hub.home.changelog
    local dp = CreateDataProvider()
    for _, line in ipairs(GW.SettingsChangelog.GetLines(list.search:GetText(), function() ShowChangelog(page, true) end)) do
        dp:Insert(line)
    end
    list:SetDataProvider(dp, ScrollBoxConstants.RetainScrollPosition)
    if not keepScroll then
        list:ScrollToBegin()
    end
end

local function ShowPageFrame(page)
    local scroll = hub.home.pageScroll
    if scroll:GetScrollChild() then
        scroll:GetScrollChild():Hide()
    end
    page.frame:SetWidth(GRID_W)
    -- OnShow lays the page out and sets its contentHeight
    page.frame:Show()
    page.frame:SetHeight(page.frame.contentHeight)
    scroll:SetScrollChild(page.frame)
    scroll:SetVerticalScroll(0)
end

-- =========================
-- Profiles
-- =========================
local PROFILE_ROW_H = 40

local function CreateChip(parent, text, onClick, height)
    local chip = CreateTile(parent, text, nil, nil, onClick)
    chip.name:SetFont(UNIT_NAME_FONT, 12)
    chip.name:SetPoint("CENTER")
    chip:SetSize(chip.name:GetUnboundedStringWidth() + 20, height or 24)
    return chip
end

local function ApplyTabToAll(opt)
    local panel, shown = opt.gwPanel, opt.gwPanel.shownTab
    local targets = {}
    for i, key in ipairs(opt.optionsList) do
        if key ~= shown and tContains(opt.applyTabs, key) then
            tinsert(targets, opt.optionsNames[i])
        end
    end
    GW.ShowPopup({text = format(L["Apply the settings of '%s' to %s?"], panel.tabNames[shown], table.concat(targets, ", ")), OnAccept = function()
        for _, other in ipairs(panel.gwOptions) do
            if tContains(opt.applyTabs, other.tab) and other.tab ~= shown and other.optionName and not other.keepOnApply then
                local value = GW.GetSetting((other.optionName:gsub(other.tab, shown)))
                if type(value) == "table" then
                    GW.SetSetting(other.optionName, CopyTable(value))
                    GW.updateSettingsFrameSettingsValue(other.optionName, value)
                else
                    GW.updateSettingsFrameSettingsValue(other.optionName, value, true)
                end
            end
        end
        opt.applyToAll(shown)
        GW.CheckDependencies()
    end})
end

-- draws count equal cells into the preview of a tab row, shrunk to fit. position(i) returns the top left corner in real size
function GW.LayoutTabPreview(frame, count, width, height, maxScale, position)
    local x, y = {}, {}
    local left, right, top, bottom = math.huge, -math.huge, -math.huge, math.huge
    for i = 1, count do
        x[i], y[i] = position(i)
        left, right = math.min(left, x[i]), math.max(right, x[i] + width)
        top, bottom = math.max(top, y[i]), math.min(bottom, y[i] - height)
    end
    local scale = math.min(maxScale, 370 / (right - left), (frame:GetHeight() - 16) / (top - bottom))

    frame.cells = frame.cells or {}
    for i = 1, math.max(count, #frame.cells) do
        local cell = frame.cells[i]
        if not cell then
            cell = frame:CreateTexture(nil, "ARTWORK")
            cell.text = frame:CreateFontString(nil, "OVERLAY")
            cell.text:SetFont(UNIT_NAME_FONT, 10, "OUTLINE")
            cell.text:SetPoint("BOTTOMRIGHT", cell, -1, 1)
            frame.cells[i] = cell
        end
        cell:SetShown(i <= count)
        cell.text:SetShown(i <= count and math.min(width, height) * scale > 14)
        if i <= count then
            cell:SetSize(width * scale, height * scale)
            cell:SetPoint("TOPLEFT", frame, "LEFT", 8 + (x[i] - left) * scale, (y[i] - (top + bottom) / 2) * scale)
        end
    end
    return frame.cells
end

function GW.CreateSettingsTabs(of, opt)
    of.title:Hide()
    local header = CreateFrame("Frame", nil, of, "GwOptionBoxHeader")
    header.title:SetFont(DAMAGE_TEXT_FONT, 16)
    header.title:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    header.title:SetText(opt.name)

    local tabs, left = {}, 5
    for i, key in ipairs(opt.optionsList) do
        local tab = CreateChip(of, opt.optionsNames[i], function()
            opt.gwPanel.shownTab = key
            ShowSection(hub.section, true)
        end)
        tab:SetWidth(math.max(44, tab:GetWidth()))
        tab:SetPoint("TOPLEFT", left, -54)
        left = left + tab:GetWidth() + 2
        tab.hover:SetVertexColor(GW.Colors.FallbackWhite:GetRGB())
        tabs[key] = tab
    end

    local preview = CreateFrame("Frame", nil, of)
    preview:SetSize(535, 136)
    preview:SetPoint("TOPLEFT", 5, -86)
    preview.bg = preview:CreateTexture(nil, "BACKGROUND")
    preview.bg:SetAllPoints()
    preview.bg:SetColorTexture(GW.Colors.SkinColors.Chip:GetRGBA())

    if opt.applyToAll then
        local apply = CreateFrame("Button", nil, preview, "GwStandardButton")
        apply:SetText(opt.applyText or L["Apply to all"])
        apply:SetSize(apply:GetFontString():GetStringWidth() + 24, 22)
        apply:SetPoint("BOTTOMRIGHT", -8, 8)
        apply:SetScript("OnClick", function() ApplyTabToAll(opt) end)
        apply:GwSkinPassiveButton(GW.Colors.TextColors.LightHeader)
        of.applyButton = apply
    end

    of.RefreshTabs = function()
        for key, tab in pairs(tabs) do
            local active = key == opt.gwPanel.shownTab
            SetTileActive(tab, active)
            tab.name:SetTextColor((active and GW.Colors.TextColors.LightHeader or GW.Colors.SkinColors.SubText):GetRGB())
        end
        if of.applyButton then
            of.applyButton:SetShown(tContains(opt.applyTabs, opt.gwPanel.shownTab))
        end
        opt.preview(preview, opt.gwPanel.shownTab)
    end
    of:SetScript("OnShow", of.RefreshTabs)
    tinsert(tabWidgets, of)
end

local function CreateBackChip(parent, onClick)
    local back = CreateChip(parent, OVERVIEW, onClick)
    back:SetWidth(back:GetWidth() + 14)
    back.name:SetPoint("CENTER", 7, 0)
    back.arrow = back:CreateTexture(nil, "OVERLAY")
    back.arrow:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrow_right.png")
    back.arrow:SetTexCoord(1, 0, 0, 1)
    back.arrow:SetSize(10, 10)
    back.arrow:SetPoint("LEFT", 10, 0)
    return back
end

local function CurrentProfile()
    return GW.globalSettings:GetCurrentProfile()
end

local function UpdateSpecRows(page)
    local _, _, activeSpec, reason = GW.SpecProfiles.GetInfo()
    local enabled = not reason and GW.globalSettings:IsDualSpecEnabled()
    page.specCheck:SetEnabled(not reason)
    page.specCheck:SetChecked(enabled)
    page.specReason:SetText(reason and RED_FONT_COLOR:WrapTextInColorCode(reason) or "")
    for i, row in ipairs(page.specRows) do
        row.label:SetTextColor(((i == activeSpec) and GW.Colors.TextColors.LightHeader or GW.Colors.SkinColors.SubText):GetRGB())
        row.dropDown:SetEnabled(enabled)
        row.dropDown:GenerateMenu()
    end
end

-- the texts end before the action chips while they show
local function SetRowTextEnd(row, anchor)
    for _, text in ipairs({row.name, row.sub}) do
        text:SetPoint("RIGHT", anchor or row, anchor and "LEFT" or "RIGHT", -8, 0)
    end
end

local function RowLeave(row)
    if row:IsMouseOver() then return end
    row.hover:Hide()
    for _, chip in ipairs(row.actions or {}) do
        chip:Hide()
    end
    SetRowTextEnd(row)
end

local function RowEnter(row)
    row.hover:Show()
    for _, chip in ipairs(row.actions or {}) do
        chip:Show()
    end
    SetRowTextEnd(row, row.actions and row.actions[#row.actions])
end

local function AddRowActions(row, list)
    local chips, anchor = {}, nil
    for _, action in ipairs(list) do
        local chip = CreateChip(row, action[1], function() action[2](row) end, 22)
        chip:SetPoint("RIGHT", anchor or row, anchor and "LEFT" or "RIGHT", anchor and -4 or -8, 0)
        chip:HookScript("OnLeave", function() RowLeave(row) end)
        if action[3] then
            chip.name:SetTextColor(GW.Colors.SkinColors.Negative:GetRGB())
        end
        chip:Hide()
        tinsert(chips, chip)
        anchor = chip
    end
    return chips
end

local function ProfileDateText(prof)
    return prof.profileChangedDate and (L["Last updated: "] .. prof.profileChangedDate) or prof.profileCreatedDate and (L["Created: "] .. prof.profileCreatedDate) or ""
end

local function InitProfileRow(row, item)
    if not row.icon then
        row:EnableMouse(true)
        row.hover = row:CreateTexture(nil, "BACKGROUND")
        row.hover:SetAllPoints()
        row.hover:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
        row.hover:SetVertexColor(GW.Colors.SkinColors.CardHover:GetRGBA())
        row.hover:Hide()
        row.line = row:CreateTexture(nil, "BORDER")
        row.line:SetColorTexture(GW.Colors.SkinColors.HeaderBorder:GetRGBA())
        row.line:SetHeight(1)
        row.line:SetPoint("BOTTOMLEFT")
        row.line:SetPoint("BOTTOMRIGHT")
        row.accent = row:CreateTexture(nil, "ARTWORK")
        row.accent:SetColorTexture(GW.Colors.Accent:GetRGB())
        row.accent:SetPoint("TOPLEFT")
        row.accent:SetPoint("BOTTOMLEFT")
        row.accent:SetWidth(3)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(28, 28)
        row.icon:SetPoint("LEFT", 10, 0)
        row.name = row:CreateFontString(nil, "OVERLAY")
        row.name:SetFont(UNIT_NAME_FONT, 13)
        row.name:SetJustifyH("LEFT")
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, 1)
        row.name:SetWordWrap(false)
        row.sub = row:CreateFontString(nil, "OVERLAY")
        row.sub:SetFont(UNIT_NAME_FONT, 11)
        row.sub:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
        row.sub:SetJustifyH("LEFT")
        row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 10, -1)
        row.sub:SetWordWrap(false)
        row:SetScript("OnEnter", RowEnter)
        row:SetScript("OnLeave", RowLeave)
        local P = GW.SettingsProfiles
        row.profileActions = AddRowActions(row, {
            {DELETE, function(r) P.ShowDeleteProfilePopup(r.profileName) end, true},
            {PET_RENAME, function(r) P.ShowRenamePopup(r.profileName) end},
            {L["Export"], function(r) P.ShowExportPopup(r.profileName) end},
            {CALENDAR_COPY_EVENT, function(r) P.CopyProfile(r.profileName) end},
            {ACTIVATE, function(r) P.ShowActivateProfilePopup(r.profileName) end},
        })
        row.characterActions = AddRowActions(row, {
            {DELETE, function(r)
                P.ShowDeleteCharacterPopup(r.character.key, P.StoredData(r.character), function() hub.home.profiles.Refresh() end)
            end, true},
        })
    end
    for _, chip in ipairs(row.actions or {}) do
        chip:Hide()
    end
    SetRowTextEnd(row)
    row.hover:Hide()
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    if item.profileName then
        local prof, icon = GW.SettingsProfiles.GetProfileData(item.profileName)
        row.profileName, row.character = item.profileName, nil
        row.actions = row.profileActions
        row.accent:Hide()
        row.icon:SetTexture(icon)
        row.name:SetText(item.profileName)
        row.name:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
        local dateText = ProfileDateText(prof)
        row.sub:SetText(L["Created by: "] .. (prof.profileCreatedCharacter or GW.globalDefault.profile.profileCreatedCharacter)
            .. (dateText ~= "" and ("   " .. dateText) or ""))
        return
    end

    local character = item.character
    row.profileName, row.character = nil, character
    row.actions = character.isCurrent and {} or row.characterActions
    row.accent:SetShown(character.isCurrent)
    local class = GW.CLASS_ICONS[character.class] and character.class or 0
    row.icon:SetTexture("Interface/AddOns/GW2_UI/textures/party/classicons.png")
    GW.SetClassIcon(row.icon, class)
    local color = class ~= 0 and GW.GWGetClassColor(class, true, true) or GW.Colors.FallbackWhite
    row.name:SetText(character.key)
    row.name:SetTextColor(color.r, color.g, color.b)
    local parts = {}
    if character.profile then
        tinsert(parts, L["Current profile:"] .. " " .. character.profile)
    end
    if character.money then
        tinsert(parts, GW.FormatMoneyForChat(character.money, true))
    end
    if character.isCurrent then
        tinsert(parts, L["This character"])
    elseif character.lastSeen then
        tinsert(parts, L["Last seen:"] .. " " .. date(L["TimeStamp m/d/y h:m:s"], character.lastSeen))
    end
    row.sub:SetText(table.concat(parts, "   "))
end

local function ShowProfiles()
    local page = hub.home.profiles
    local current = CurrentProfile()
    local prof, icon = GW.SettingsProfiles.GetProfileData(current)
    page.icon:SetTexture(icon)
    page.name:SetText(current)
    page.created:SetText(L["Created by: "] .. (prof.profileCreatedCharacter or GW.globalDefault.profile.profileCreatedCharacter))
    page.changed:SetText(ProfileDateText(prof))
    UpdateSpecRows(page)

    local profiles = GW.globalSettings:GetProfiles() or {}
    sort(profiles)
    local characters = {}
    local currentKey = GW.globalSettings.keys.char
    for key, character in pairs(GW.SettingsProfiles.CollectCharacters()) do
        character.isCurrent = key == currentKey
        tinsert(characters, character)
    end
    sort(characters, function(a, b)
        if a.isCurrent ~= b.isCurrent then return a.isCurrent end
        if a.realm ~= b.realm then return a.realm < b.realm end
        return a.name < b.name
    end)

    local subText = GW.Colors.SkinColors.SubText
    page.profilesTab.name:SetText(L["Profiles"] .. "  " .. subText:WrapTextInColorCode(#profiles))
    page.charactersTab.name:SetText(L["Character data"] .. "  " .. subText:WrapTextInColorCode(#characters))
    for _, tab in ipairs({page.profilesTab, page.charactersTab}) do
        tab:SetWidth(tab.name:GetUnboundedStringWidth() + 24)
        SetTileActive(tab, tab.mode == page.mode)
    end
    page.newProfile:SetShown(page.mode == "profiles")
    page.import:SetShown(page.mode == "profiles")

    local dp = CreateDataProvider()
    if page.mode == "profiles" then
        for _, name in ipairs(profiles) do
            if name ~= current then
                dp:Insert({profileName = name})
            end
        end
    else
        for _, character in ipairs(characters) do
            dp:Insert({character = character})
        end
    end
    page.ScrollBox:SetDataProvider(dp, ScrollBoxConstants.RetainScrollPosition)
end

-- a profile was added, changed or removed
function GW.RefreshProfileScrollBox()
    if hub and hub.home.profiles:IsVisible() then
        ShowProfiles()
    end
end

local function CreateLinkTile(parent, text, icon, onClick, width, height)
    local tile = CreateTile(parent, text, nil, icon, onClick)
    tile:SetSize(width, height)
    tile.icon:SetSize(math.min(20, height - 8), math.min(20, height - 8))
    tile.icon:SetPoint("LEFT", 10, 0)
    tile.name:SetFont(UNIT_NAME_FONT, 12)
    tile.name:SetPoint("LEFT", tile.icon, "RIGHT", 8, 0)
    tile.name:SetPoint("RIGHT", -6, 0)
    return tile
end

local function BuildInfo(home, left)
    local info = CreateFrame("Frame", nil, home)
    info:SetPoint("TOPLEFT", left, -80)
    info:SetPoint("BOTTOMRIGHT", -left, 66)
    info:Hide()
    home.info = info

    home.pageTitle = info:CreateFontString(nil, "OVERLAY")
    home.pageTitle:SetFont(DAMAGE_TEXT_FONT, 24)
    home.pageTitle:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    home.pageTitle:SetShadowColor(0, 0, 0, 1)
    home.pageTitle:SetShadowOffset(2, -2)
    home.pageTitle:SetPoint("BOTTOMLEFT", info, "TOPLEFT", 0, 10)

    local back = CreateBackChip(info, function() ShowInfo(nil) end)
    back:SetPoint("BOTTOMLEFT", home.pageTitle, "TOPLEFT", 0, 8)

    local changelogView = CreateFrame("Frame", nil, info)
    changelogView:SetAllPoints()
    home.changelog = CreateFrame("Frame", nil, changelogView, "WowScrollBoxList")
    home.changelog:SetAllPoints()
    local search = CreateFrame("EditBox", nil, changelogView, "GwEditBoxTemplate")
    search:SetSize(260, 28)
    search:SetPoint("BOTTOMRIGHT", info, "TOPRIGHT", 0, 8)
    search:SetAutoFocus(false)
    GW.SkinEditBox(search, {search = true})
    search:SetScript("OnEnterPressed", search.ClearFocus)
    search:HookScript("OnTextChanged", function(_, userInput)
        if userInput then
            ShowChangelog()
        end
    end)
    home.changelog.search = search
    changelogView:SetScript("OnHide", function()
        search:SetText("")
        search:ClearFocus()
    end)
    local changelogBar = CreateFrame("EventFrame", nil, home.changelog, "MinimalScrollBar")
    changelogBar:SetPoint("TOPLEFT", home.changelog, "TOPRIGHT", 6, 0)
    changelogBar:SetPoint("BOTTOMLEFT", home.changelog, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementInitializer("GwSettingsChangeLogCreditsTemplate", GW.SettingsChangelog.InitButton)
    view:SetElementExtentCalculator(function(_, item)
        return item.isHeader and 36 or item.neededHeight or 36
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(home.changelog, changelogBar, view)
    ScrollUtil.AddResizableChildrenBehavior(home.changelog)
    GW.HandleTrimScrollBar(changelogBar)
    changelogBar:SetHideIfUnscrollable(true)

    home.pageScroll = CreateFrame("ScrollFrame", nil, info)
    home.pageScroll:SetAllPoints()
    local pageBar = CreateFrame("EventFrame", nil, home.pageScroll, "MinimalScrollBar")
    pageBar:SetPoint("TOPLEFT", home.pageScroll, "TOPRIGHT", 6, 0)
    pageBar:SetPoint("BOTTOMLEFT", home.pageScroll, "BOTTOMRIGHT", 6, 0)
    ScrollUtil.InitScrollFrameWithScrollBar(home.pageScroll, pageBar)
    GW.HandleTrimScrollBar(pageBar)
    pageBar:SetHideIfUnscrollable(true)

    local P = GW.SettingsProfiles
    local profiles = CreateFrame("Frame", nil, info)
    profiles:SetAllPoints()
    profiles:Hide()
    profiles.mode = "profiles"
    profiles.Refresh = ShowProfiles
    home.profiles = profiles

    local card = CreateFrame("Frame", nil, profiles)
    card:SetPoint("TOPLEFT")
    card:SetSize(250, 156)
    local cardBg = card:CreateTexture(nil, "BACKGROUND")
    cardBg:SetAllPoints()
    cardBg:SetColorTexture(GW.Colors.SkinColors.Chip:GetRGBA())
    local cardAccent = card:CreateTexture(nil, "ARTWORK")
    cardAccent:SetColorTexture(GW.Colors.Accent:GetRGB())
    cardAccent:SetPoint("TOPLEFT")
    cardAccent:SetPoint("BOTTOMLEFT")
    cardAccent:SetWidth(3)
    profiles.icon = card:CreateTexture(nil, "ARTWORK")
    profiles.icon:SetSize(44, 44)
    profiles.icon:SetPoint("TOPLEFT", 14, -12)
    profiles.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local label = card:CreateFontString(nil, "OVERLAY")
    label:SetFont(UNIT_NAME_FONT, 11)
    label:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    label:SetPoint("TOPLEFT", profiles.icon, "TOPRIGHT", 10, -3)
    label:SetText(L["Current profile:"])
    profiles.name = card:CreateFontString(nil, "OVERLAY")
    profiles.name:SetFont(DAMAGE_TEXT_FONT, 16)
    profiles.name:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    profiles.name:SetJustifyH("LEFT")
    profiles.name:SetWordWrap(false)
    profiles.name:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    profiles.name:SetPoint("RIGHT", -10, 0)
    profiles.created = card:CreateFontString(nil, "OVERLAY")
    profiles.created:SetFont(UNIT_NAME_FONT, 11)
    profiles.created:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    profiles.created:SetJustifyH("LEFT")
    profiles.created:SetWordWrap(false)
    profiles.created:SetPoint("TOPLEFT", 14, -64)
    profiles.created:SetPoint("RIGHT", -10, 0)
    profiles.changed = card:CreateFontString(nil, "OVERLAY")
    profiles.changed:SetFont(UNIT_NAME_FONT, 11)
    profiles.changed:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    profiles.changed:SetJustifyH("LEFT")
    profiles.changed:SetWordWrap(false)
    profiles.changed:SetPoint("TOPLEFT", profiles.created, "BOTTOMLEFT", 0, -4)
    profiles.changed:SetPoint("RIGHT", -10, 0)
    local cardActions = {
        {PET_RENAME, function() P.ShowRenamePopup(CurrentProfile()) end},
        {L["Edit Icon"], function() P.ShowIconPicker(CurrentProfile(), hub) end},
        {CALENDAR_COPY_EVENT, function() P.CopyProfile(CurrentProfile()) end},
        {L["Export"], function() P.ShowExportPopup(CurrentProfile()) end},
    }
    for i, action in ipairs(cardActions) do
        local chip = CreateChip(card, action[1], action[2], 24)
        chip:SetWidth(108)
        chip:SetPoint("TOPLEFT", 14 + ((i - 1) % 2) * 114, -100 - math.floor((i - 1) / 2) * 28)
    end

    local numSpecs, specNames = GW.SpecProfiles.GetInfo()
    local spec = CreateFrame("Frame", nil, profiles)
    spec:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -8)
    spec:SetSize(250, 40 + numSpecs * 26)
    local specBg = spec:CreateTexture(nil, "BACKGROUND")
    specBg:SetAllPoints()
    specBg:SetColorTexture(GW.Colors.SkinColors.Chip:GetRGBA())
    profiles.specCheck = CreateFrame("CheckButton", nil, spec)
    profiles.specCheck:SetSize(16, 16)
    profiles.specCheck:SetPoint("TOPLEFT", 12, -10)
    profiles.specCheck:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/checkbox.png")
    profiles.specCheck:SetCheckedTexture("Interface/AddOns/GW2_UI/textures/uistuff/checkboxchecked.png")
    profiles.specCheck:SetDisabledTexture("Interface/AddOns/GW2_UI/textures/uistuff/checkbox-disabled.png")
    profiles.specCheck:SetScript("OnClick", function(self)
        GW.SpecProfiles.SetEnabled(self:GetChecked())
        UpdateSpecRows(profiles)
    end)
    local specLabel = spec:CreateFontString(nil, "OVERLAY")
    specLabel:SetFont(UNIT_NAME_FONT, 13)
    specLabel:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    specLabel:SetPoint("LEFT", profiles.specCheck, "RIGHT", 8, 0)
    specLabel:SetText(L["Enable spec profiles"])
    profiles.specReason = spec:CreateFontString(nil, "OVERLAY")
    profiles.specReason:SetFont(UNIT_NAME_FONT, 11)
    profiles.specReason:SetJustifyH("LEFT")
    profiles.specReason:SetPoint("TOPLEFT", 12, -30)
    profiles.specReason:SetPoint("RIGHT", -10, 0)
    profiles.specRows = {}
    for i = 1, numSpecs do
        local row = {}
        row.label = spec:CreateFontString(nil, "OVERLAY")
        row.label:SetFont(UNIT_NAME_FONT, 12)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row.label:SetPoint("TOPLEFT", 12, -38 - (i - 1) * 26)
        row.label:SetWidth(92)
        row.label:SetText(specNames[i])
        row.dropDown = CreateFrame("DropdownButton", nil, spec, "WowStyle1DropdownTemplate")
        row.dropDown:GwHandleDropDownBox(nil, nil, nil, 130)
        row.dropDown:SetSize(130, 22)
        row.dropDown:SetPoint("TOPRIGHT", -10, -33 - (i - 1) * 26)
        GW.SpecProfiles.SetupDropdown(row.dropDown, i)
        profiles.specRows[i] = row
    end

    local defaults = CreateFrame("Button", nil, profiles)
    defaults:SetSize(250, 44)
    defaults:SetPoint("BOTTOMLEFT")
    defaults.text = defaults:CreateFontString(nil, "OVERLAY")
    defaults.text:SetFont(UNIT_NAME_FONT, 12)
    defaults.text:SetTextColor(GW.Colors.SkinColors.Negative:GetRGB())
    defaults.text:SetPoint("TOPLEFT")
    defaults.text:SetText(L["Default Settings"])
    defaults.desc = defaults:CreateFontString(nil, "OVERLAY")
    defaults.desc:SetFont(UNIT_NAME_FONT, 11)
    defaults.desc:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    defaults.desc:SetJustifyH("LEFT")
    defaults.desc:SetPoint("TOPLEFT", defaults.text, "BOTTOMLEFT", 0, -3)
    defaults.desc:SetPoint("RIGHT")
    defaults.desc:SetText(L["Load the default addon settings to the current profile."])
    defaults:SetScript("OnEnter", function(self) self.text:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB()) end)
    defaults:SetScript("OnLeave", function(self) self.text:SetTextColor(GW.Colors.SkinColors.Negative:GetRGB()) end)
    defaults:SetScript("OnClick", P.ShowLoadDefaultsPopup)

    local function SwitchMode(self)
        profiles.mode = self.mode
        ShowProfiles()
    end
    profiles.profilesTab = CreateChip(profiles, L["Profiles"], SwitchMode, 26)
    profiles.profilesTab.mode = "profiles"
    profiles.profilesTab:SetPoint("TOPLEFT", 262, 0)
    profiles.charactersTab = CreateChip(profiles, L["Character data"], SwitchMode, 26)
    profiles.charactersTab.mode = "characters"
    profiles.charactersTab:SetPoint("LEFT", profiles.profilesTab, "RIGHT", 4, 0)
    profiles.import = CreateChip(profiles, L["Import Profile"], P.ShowImportPopup, 26)
    profiles.import:SetPoint("TOPRIGHT")
    profiles.newProfile = CreateChip(profiles, NEW_COMPACT_UNIT_FRAME_PROFILE, P.ShowNewProfilePopup, 26)
    profiles.newProfile:SetPoint("RIGHT", profiles.import, "LEFT", -4, 0)

    profiles.ScrollBox = CreateFrame("Frame", nil, profiles, "WowScrollBoxList")
    profiles.ScrollBox:SetPoint("TOPLEFT", 262, -34)
    profiles.ScrollBox:SetPoint("BOTTOMRIGHT")
    local listBg = profiles:CreateTexture(nil, "BACKGROUND")
    listBg:SetAllPoints(profiles.ScrollBox)
    listBg:SetColorTexture(GW.Colors.SkinColors.Chip:GetRGBA())
    local profilesBar = CreateFrame("EventFrame", nil, profiles, "MinimalScrollBar")
    profilesBar:SetPoint("TOPLEFT", profiles.ScrollBox, "TOPRIGHT", 6, 0)
    profilesBar:SetPoint("BOTTOMLEFT", profiles.ScrollBox, "BOTTOMRIGHT", 6, 0)
    local profilesView = CreateScrollBoxListLinearView()
    profilesView:SetElementInitializer("GwFrameTemplate", InitProfileRow)
    profilesView:SetElementExtent(PROFILE_ROW_H)
    ScrollUtil.InitScrollBoxListWithScrollBar(profiles.ScrollBox, profilesBar, profilesView)
    GW.HandleTrimScrollBar(profilesBar)
    profilesBar:SetHideIfUnscrollable(true)

    home.infoPages = {
        {id = "profiles", name = L["Profiles"], icon = "uistuff/settingshub/profiles", view = profiles, show = ShowProfiles},
        {id = "changelog", name = L["Changelog"], icon = "character/questlog-window-icon", view = changelogView, show = ShowChangelog},
        {id = "systemInfo", name = L["System info"], icon = "character/statistics-window-icon", view = home.pageScroll, show = ShowPageFrame, frame = GW.CreateSystemInfoPage(home.pageScroll, TILE_TEXTURE)},
        {id = "credits", name = L["Credits"], icon = "character/achievements-window-icon", view = home.pageScroll, show = ShowPageFrame, frame = GW.CreateCreditsPage(home.pageScroll, TILE_TEXTURE)},
    }
end

local function CreateSearchBox(parent, width)
    local box = CreateFrame("EditBox", nil, parent, "GwEditBoxTemplate")
    box:SetSize(width, 28)
    box:SetAutoFocus(false)
    GW.SkinEditBox(box, {search = true})
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:HookScript("OnTextChanged", OnSearchChanged)
    return box
end

-- wow opens no links, the popup offers the url to copy. Returns the last button to anchor more to.
local function AddLinkButtons(parent, anchor)
    for _, link in ipairs({
        {key = "github", text = "GitHub", url = "https://github.com/Mortalknight/GW2_UI"},
        {key = "discord", text = L["Join Discord"], url = "https://discord.gg/MZZtRWt"},
        {key = "translate", text = L["Help translate"], url = "https://www.curseforge.com/wow/addons/gw2-ui/localization"},
    }) do
        local button = CreateFrame("Button", nil, parent)
        button:SetSize(22, 22)
        button:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
        button:SetNormalTexture("Interface/AddOns/GW2_UI/textures/uistuff/settings-" .. link.key .. "-normal.png")
        button:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/uistuff/settings-" .. link.key .. "-hover.png")
        button:SetScript("OnClick", function()
            GW.ShowPopup({text = link.text,
                hasEditBox = true,
                inputText = link.url,
                EditBoxOnEscapePressed = function(popup) popup:Hide() end,
                hideOnEscape = true})
        end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(link.text, GW.Colors.TextColors.LightHeader:GetRGB())
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
        anchor = button
    end
    return anchor
end

-- another window takes over: no close sound, no reload question
local function StepAside()
    hub.switching = true
    hub:Hide()
    hub.switching = false
end

local function OpenOther(func)
    return function()
        StepAside()
        func()
    end
end

local function BuildHome()
    local home = CreateFrame("Frame", nil, hub)
    home:SetAllPoints()

    local art = home:CreateTexture(nil, "BACKGROUND", nil, 1)
    home.art = art
    art:SetPoint("TOPLEFT")
    art:SetPoint("TOPRIGHT")
    art:SetTexture((GW.GetSettingsSplashArt()))
    home.decor = home:CreateTexture(nil, "BACKGROUND", nil, 2)
    home.decor:SetAllPoints(art)
    local shade = home:CreateTexture(nil, "BACKGROUND", nil, 3)
    shade:SetAllPoints(art)
    shade:SetColorTexture(GW.Colors.SkinColors.Chip:GetRGBA())
    local mask = home:CreateMaskTexture()
    mask:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/settingshub-artmask.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(art)
    art:AddMaskTexture(mask)
    shade:AddMaskTexture(mask)
    home.decor:AddMaskTexture(mask)

    local question = home:CreateFontString(nil, "OVERLAY")
    question:SetFont(DAMAGE_TEXT_FONT, 28)
    question:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    question:SetShadowColor(0, 0, 0, 1)
    question:SetShadowOffset(2, -2)
    question:SetPoint("TOP", 0, -55)
    question:SetText(L["What would you like to change?"])
    home.question = question

    home.search = CreateSearchBox(home, 380)
    home.search:SetPoint("TOP", question, "BOTTOM", 0, -18)
    home.search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)

    home.grid = CreateFrame("Frame", nil, home)
    home.grid:SetAllPoints()

    -- a newer GW2 UI version that someone in the group or guild uses
    local update = home.grid:CreateFontString(nil, "OVERLAY")
    update:SetFont(UNIT_NAME_FONT, 13)
    update:SetShadowColor(0, 0, 0, 1)
    update:SetShadowOffset(1, -1)
    update:SetTextColor(GW.Colors.SkinColors.QuestGold:GetRGB())
    update:SetWidth(GRID_W)
    update:SetMaxLines(2)
    update:SetPoint("TOP", home.search, "BOTTOM", 0, -14)
    function hub.UpdateAddonUpdateHint()
        local version = GW.GetAvailableAddonUpdate()
        if not version then
            update:SetText("")
            return
        end
        local summary = GW.GetAddonUpdateSummary()
        update:SetText("|TInterface/AddOns/GW2_UI/textures/icons/microicons/updatemicrobutton-up.png:16:16|t "
            .. format(L["Update available: %s (installed: %s)"], version, GW.GetVersionString()) .. (summary and ("  •  " .. summary) or ""))
    end
    local tiles = {}
    for _, area in ipairs(areas) do
        local tile = CreateTile(home.grid, area.name, area.desc, area.icon, function() hub:OpenArea(area) end)
        tile.area = area
        tile.newIcon = CreateFrame("Frame", nil, tile, "NewFeatureLabelTemplate")
        tile.newIcon:SetScale(0.8)
        tile.newIcon:SetPoint("TOPRIGHT", -4, -4)
        tinsert(tiles, tile)
    end
    function hub.UpdateTilesNew()
        for _, tile in ipairs(tiles) do
            local new = false
            for _, section in ipairs(tile.area.shownSections) do
                new = new or HasNew(section.opts)
            end
            tile.newIcon:SetShown(new)
        end
    end

    local left = math.floor((hub:GetWidth() - GRID_W) / 2)
    home.left = left
    for i, tile in ipairs(tiles) do
        local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
        tile:SetPoint("TOPLEFT", left + col * (TILE_W + TILE_GAP), -214 - row * (TILE_H + TILE_GAP))
    end

    BuildInfo(home, left)
    local links = {
        {L["Setup"], "character/professions-window-icon", OpenOther(GW.ShowWelcomePanel)},
        -- the hub comes back once the HUD is locked again
        {L["Move HUD"], "uistuff/settingshub/movehud", function()
            if InCombatLockdown() then
                GW.Notice(L["You cannot move elements during combat!"])
                return
            end
            GW.moveHudObjects(GW.MoveHudScaleableFrame)
        end},
        {KEY_BINDING, "character/macro-window-icon", OpenOther(GW.DisplayHoverBinding)},
    }
    for _, page in ipairs(home.infoPages) do
        tinsert(links, {page.name, page.icon, function() ShowInfo(page) end, page})
    end
    -- icon and padding take 44 of a tile, the rest of the row is shared out evenly
    local linkTiles, textWidth = {}, 0
    for i, link in ipairs(links) do
        linkTiles[i] = CreateLinkTile(home, link[1], "Interface/AddOns/GW2_UI/textures/" .. link[2] .. ".png", link[3], 0, 40)
        textWidth = textWidth + linkTiles[i].name:GetUnboundedStringWidth()
        if link[4] then
            link[4].tile = linkTiles[i]
        end
    end
    local rowWidth = GRID_W - (#links - 1) * TILE_GAP
    local spare = (rowWidth - #links * 44 - textWidth) / #links
    local x = left
    for _, tile in ipairs(linkTiles) do
        local width = spare < 0 and rowWidth / #links or 44 + tile.name:GetUnboundedStringWidth() + spare
        tile:SetWidth(width)
        tile:SetPoint("BOTTOMLEFT", x, 16)
        x = x + width + TILE_GAP
    end

    return home
end

local function BuildNav()
    local nav = CreateFrame("Frame", nil, hub)
    nav:SetPoint("TOPLEFT", 10, -10)
    nav:SetPoint("BOTTOMLEFT", 10, 10)
    nav:SetWidth(NAV_W)
    local bg = nav:CreateTexture(nil, "BACKGROUND", nil, 3)
    bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/236menubg.png")
    bg:SetAllPoints()

    nav.back = CreateBackChip(nav, function()
        ClearSearch()
        hub.area = nil
        SetView("home")
    end)
    nav.back:SetPoint("TOPLEFT", 10, -10)

    nav.search = CreateSearchBox(nav, NAV_W - 20)
    nav.search:SetPoint("TOP", 0, -42)
    hub.navButtons = {}
    return nav
end

local function BuildContent()
    local content = CreateFrame("Frame", nil, hub)
    content:SetPoint("TOPLEFT", NAV_W + 21, 0)
    content:SetPoint("BOTTOMRIGHT")
    local sep = content:CreateTexture(nil, "BACKGROUND")
    sep:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/settingspanelsep.png")
    sep:SetSize(4, 512)
    sep:SetPoint("TOPLEFT")

    content.context = content:CreateFontString(nil, "OVERLAY")
    content.context:SetFont(UNIT_NAME_FONT, 11, "")
    content.context:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    content.context:SetPoint("TOPLEFT", 16, -10)
    content.title = content:CreateFontString(nil, "OVERLAY")
    content.title:SetFont(DAMAGE_TEXT_FONT, 24, "")
    content.title:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    content.title:SetPoint("TOPLEFT", 25, -26)
    local accent = content:CreateTexture(nil, "OVERLAY")
    accent:SetColorTexture(GW.Colors.Accent:GetRGB())
    accent:SetSize(3, 18)
    accent:SetPoint("LEFT", content.title, "LEFT", -9, 0)
    local line = content:CreateTexture(nil, "OVERLAY")
    line:SetColorTexture(GW.Colors.SkinColors.HeaderBorder:GetRGBA())
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 16, -58)
    line:SetPoint("TOPRIGHT", -14, -58)
    content.header = {sep, content.context, content.title, accent, line}

    content.preview = CreateFrame("Button", nil, content)
    content.preview:SetSize(120, 20)
    content.preview:SetPoint("BOTTOMRIGHT", line, "TOPRIGHT", 0, 8)
    content.preview.text = content.preview:CreateFontString(nil, "OVERLAY")
    content.preview.text:SetFont(UNIT_NAME_FONT, 12)
    content.preview.text:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    content.preview.text:SetPoint("RIGHT")
    content.preview.text:SetText(PREVIEW)
    content.preview:SetScript("OnEnter", function(self) self.text:SetTextColor(GW.Colors.FallbackWhite:GetRGB()) end)
    content.preview:SetScript("OnLeave", function(self) self.text:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB()) end)
    content.preview:SetScript("OnClick", function(self) self.target.preview() end)

    content.ScrollBox = CreateFrame("Frame", nil, content, "WowScrollBoxList")
    content.ScrollBox:SetPoint("TOPLEFT", 10, -64)
    content.ScrollBox:SetPoint("BOTTOMRIGHT", 0, 10)
    content.ScrollBar = CreateFrame("EventFrame", nil, content, "MinimalScrollBar")
    content.ScrollBar:SetPoint("TOPLEFT", content.ScrollBox, "TOPRIGHT", -20, 0)
    content.ScrollBar:SetPoint("BOTTOMLEFT", content.ScrollBox, "BOTTOMRIGHT", -20, 0)

    local view = CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(GetExtent)
    view:SetElementInitializer("GwFrameTemplate", InitRow)
    view:SetElementResetter(ReleaseRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(content.ScrollBox, content.ScrollBar, view)
    GW.HandleTrimScrollBar(content.ScrollBar)
    GW.HandleScrollControls(content)
    content.ScrollBar:SetHideIfUnscrollable(true)

    content.empty = content:CreateFontString(nil, "OVERLAY")
    content.empty:SetFont(UNIT_NAME_FONT, 13, "")
    content.empty:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    content.empty:SetPoint("TOP", 0, -90)
    content.empty:SetText(SETTINGS_SEARCH_NOTHING_FOUND or NOT_FOUND)
    content.empty:Hide()

    return content
end

local function BuildHeader()
    local header = hub:CreateTexture(nil, "BACKGROUND")
    header:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagheader.png")
    header:SetSize(512, 64)
    header:SetPoint("BOTTOMLEFT", hub, "TOPLEFT")
    local headerRight = hub:CreateTexture(nil, "BACKGROUND")
    headerRight:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bagheader-right.png")
    headerRight:SetSize(512, 64)
    headerRight:SetPoint("BOTTOMRIGHT", hub, "TOPRIGHT")

    -- centered 20 px above the frame, like the window titles
    local logo = GW.CreateBrandLogo(hub, 28)
    logo:SetPoint("CENTER", hub, "TOPLEFT", 30, 20)
    local title = hub:CreateFontString(nil, "OVERLAY")
    title:SetFont(DAMAGE_TEXT_FONT, 24)
    title:SetTextColor(GW.Colors.TextColors.WindowTitle:GetRGB())
    title:SetPoint("LEFT", logo, "RIGHT", 10, 0)
    title:SetText(CHAT_CONFIGURATION)
    hub.headerBreadcrumb = hub:CreateFontString(nil, "OVERLAY")
    hub.headerBreadcrumb:SetFont(DAMAGE_TEXT_FONT, 14)
    hub.headerBreadcrumb:SetTextColor(GW.Colors.TextColors.WindowTitle:GetRGB())
    hub.headerBreadcrumb:SetPoint("LEFT", title, "RIGHT", 10, -2)

    local close = CreateFrame("Button", "$parentCloseButton", hub, "GwWindowCloseButtonTemplate")
    close:SetPoint("TOPRIGHT", -10, 30)

    local version = CreateFrame("Button", nil, hub)
    version:SetPoint("RIGHT", AddLinkButtons(hub, close), "LEFT", -14, 0)
    version.text = version:CreateFontString(nil, "OVERLAY")
    version.text:SetFont(UNIT_NAME_FONT, 12)
    version.text:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    version.text:SetPoint("RIGHT")
    version.text:SetText(GW.GetSettingsVersionText())
    version:SetSize(version.text:GetStringWidth(), 20)
    version:SetScript("OnEnter", function(self)
        self.text:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Click to copy the version for bug reports."], 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    version:SetScript("OnLeave", function(self)
        self.text:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
        GameTooltip_Hide()
    end)
    version:SetScript("OnClick", GW.ShowVersionCopyPopup)

    local reload = CreateFrame("Button", nil, hub)
    reload:SetHeight(24)
    reload:SetPoint("LEFT", hub.headerBreadcrumb, "RIGHT", 14, 2)
    reload.text = reload:CreateFontString(nil, "OVERLAY")
    reload.text:SetFont(UNIT_NAME_FONT, 12)
    reload.text:SetPoint("LEFT")
    reload.text:SetTextColor(GW.Colors.TextColors.Warning:GetRGB())
    reload.text:SetText("|TInterface/DialogFrame/UI-Dialog-Icon-AlertNew:14:14|t " .. L["Reload required to take effect"])
    reload:SetWidth(reload.text:GetStringWidth())
    reload:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(RELOADUI, GW.Colors.TextColors.Warning:GetRGB())
        for _, entry in pairs(GW.GetPendingReloadSettings()) do
            GameTooltip_AddHighlightLine(GameTooltip, entry.name)
        end
        GameTooltip:Show()
    end)
    reload:SetScript("OnLeave", GameTooltip_Hide)
    reload:SetScript("OnClick", function()
        GW.SaveEditModeLayout()
        C_UI.Reload()
    end)
    hub.UpdateReloadHint = function()
        reload:SetShown(next(GW.GetPendingReloadSettings()) ~= nil)
    end

    local drag = CreateFrame("Frame", nil, hub)
    drag:SetPoint("BOTTOMLEFT", hub, "TOPLEFT")
    drag:SetPoint("BOTTOMRIGHT", hub, "TOPRIGHT", -40, 0)
    drag:SetHeight(50)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() hub:StartMoving() end)
    drag:SetScript("OnDragStop", function() hub:StopMovingOrSizing() end)
    drag:SetFrameLevel(hub:GetFrameLevel())
end

local function BuildHub()
    S = GW.SettingsRows
    ROW_W = S.ROW_PAD_X * 2 + S.CONTENT_W
    areas = ResolveAreas()

    hub = CreateFrame("Frame", "GwSettingsHub", UIParent)
    hub:SetSize(853, 627)
    hub:SetPoint("CENTER")
    hub:SetFrameStrata("HIGH")
    hub:EnableMouse(true)
    hub:SetMovable(true)
    hub:SetClampedToScreen(true)
    hub:SetClampRectInsets(0, 0, 64, 0)
    hub:Hide()
    tinsert(UISpecialFrames, "GwSettingsHub")

    local bg = hub:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/settingspanelbg.png")
    bg:SetSize(853, 853)
    bg:SetPoint("TOPLEFT")

    BuildHeader()
    hub.home = BuildHome()
    SetLongBanner(0)
    local watermark = hub:CreateTexture(nil, "BACKGROUND", nil, 1)
    watermark:SetTexture("Interface/AddOns/GW2_UI/textures/gwlogo.png")
    watermark:SetAlpha(0.06)
    watermark:SetSize(200, 200)
    watermark:SetPoint("BOTTOMRIGHT", -hub.home.left, 66)
    hub.nav = BuildNav()
    hub.content = BuildContent()

    function hub:OpenArea(area, section)
        ClearSearch()
        hub.area = area
        SetView("area")
        hub.headerBreadcrumb:SetText(area.name)
        LayoutNav(area)
        ShowSection(section or (#area.topOpts > 0 and "top") or area.shownSections[1])
    end

    hub:SetScript("OnShow", function()
        if GetCVarBool("useUiScale") then
            local of = GW.FindSettingsWidgetByOption("general.pixelPerfection")
            if of then
                of.checkbutton:SetChecked(false)
                GW.settings.general.pixelPerfection = false
            end
        end
        GW.CheckDependencies()
        hub.UpdateReloadHint()
        hub.UpdateAddonUpdateHint()
        PlaySoundFile("Interface/AddOns/GW2_UI/Sounds/dialog_open.ogg", "SFX")
        UpdateTint()
        hub.UpdateTilesNew()
        -- the rows went back to the stash on hide
        if hub.home.searching then
            Search(hub.home.search:GetText())
        elseif hub.view == "search" then
            Search(hub.nav.search:GetText())
        elseif hub.view == "area" then
            ShowSection(hub.section)
        elseif hub.home.infoPage then
            hub.home.infoPage.show(hub.home.infoPage)
        end
    end)
    hub:SetScript("OnHide", function()
        LeaveRows()
        hub.content.ScrollBox:SetDataProvider(CreateDataProvider())
        GW.CloseActiveSettingsPreview()
        if not hub.switching and not GW.InMoveHudMode then
            PlaySoundFile("Interface/AddOns/GW2_UI/Sounds/dialog_close.ogg", "SFX")
            if GW.ShowRlPopup then
                GW.ShowPopup({text = L["One or more of the changes you have made require a UI reload."],
                    OnAccept = function() GW.SaveEditModeLayout() C_UI.Reload() end,
                    button1 = ACCEPT,
                    button2 = CANCEL})
            end
        end
    end)
    hub:RegisterEvent("PLAYER_REGEN_DISABLED")
    hub:RegisterEvent("PLAYER_REGEN_ENABLED")
    hub:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
    -- the calendar loads its events from the server first, the holiday follows once they are there
    if not (CalendarFrame and CalendarFrame:IsShown()) then
        C_Calendar.OpenCalendar()
    end
    hub:SetScript("OnEvent", function(self, event)
        if event == "CALENDAR_UPDATE_EVENT_LIST" then
            if self:IsShown() then UpdateTint() end
        elseif event == "PLAYER_REGEN_DISABLED" and self:IsShown() then
            self:Hide()
            GW.Notice(L["Settings are not available in combat!"])
            self.wasOpen = true
        elseif event == "PLAYER_REGEN_ENABLED" and self.wasOpen then
            self.wasOpen = false
            self:Show()
        end
    end)

    SetView("home")
end

-- target: a panel id or an info page id
function GW.ShowSettingsHub(target, tab)
    if InCombatLockdown() then
        GW.Notice(L["Settings are not available in combat!"])
        return
    end
    if not hub then
        BuildHub()
    end
    hub:Show()
    for _, page in ipairs(hub.home.infoPages) do
        if page.id == target then
            SetView("home")
            if hub.home.infoPage ~= page then ShowInfo(page) end
            return
        end
    end
    for _, area in ipairs(areas) do
        for _, section in ipairs(area.shownSections) do
            if section.panel == target then
                section.panelData.shownTab = tab or section.panelData.shownTab
                hub:OpenArea(area, section)
                return
            end
        end
    end
end

-- /gw2 daytime: runs the banner tint through one day in 12 seconds, the header shows the hour
function GW.SimulateSettingsHubDayTime()
    GW.ShowSettingsHub()
    if not hub:IsShown() then return end
    GW.AddToAnimation("GW_SETTINGS_HUB_DAYTIME", 0, 24, GetTime(), 12, function(hour)
        SetTint(hour)
        hub.headerBreadcrumb:SetFormattedText("%02d:%02d", math.floor(hour), math.floor(hour % 1 * 60))
    end, "LINEAR", function()
        ResetBreadcrumb()
        UpdateTint()
    end)
end

-- /gw2 holiday: shows each holiday decor for 2 seconds, the header names it
function GW.SimulateSettingsHubHolidays()
    GW.ShowSettingsHub()
    if not hub:IsShown() then return end
    local ids, seen = {}, {}
    for id, name in pairs(HOLIDAY_DECOR) do
        if not seen[name] then
            seen[name] = true
            tinsert(ids, id)
        end
    end
    local step = 0
    local function Next()
        step = step + 1
        if ids[step] then
            ShowHoliday(ids[step])
            hub.headerBreadcrumb:SetText(HOLIDAY_DECOR[ids[step]])
        else
            ResetBreadcrumb()
            UpdateTint()
        end
    end
    if hub.holidayTicker then
        hub.holidayTicker:Cancel()
    end
    Next()
    hub.holidayTicker = C_Timer.NewTicker(2, Next, #ids)
end
