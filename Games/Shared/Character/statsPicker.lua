---@class GW2
local GW = select(2, ...)
local L = GW.L

-- Stats picker for the attribute box of the hero panel, used by every game version:
-- * the cog button toggles an edit mode in which every tile of the spec is shown, hidden ones dimmed
-- * a click on a tile toggles its visibility, drag and drop changes the order inside of its group
-- * a click on a group header collapses the group, in the edit mode drag and drop moves the whole group
-- * a right click on the cog switches between names and icons, in the edit mode it resets everything
-- The choices live in the private settings (GW.private.heroPanel.stats).
-- Tiles are children of the scroll child of the stats box; the box carries the edit state and the registered tiles.
local ROW_HEIGHT = 18
local ROW_WIDTH = 168
local ICON_TILE_HEIGHT = 30
local ICON_TILE_WIDTH = ROW_WIDTH / 2
local GROUP_SPACING = 9
local LIST_HEIGHT = 18 * ROW_HEIGHT
local HEADER_HEIGHT = 35
local LABEL_SUFFIX = STAT_FORMAT:gsub("%%s", "")
local Layout, statsBox

local ICON_SPRITE = {width = 256, height = 512, colums = 4, rows = 8}
-- column and row in the sprite
local STAT_ICONS = {
    STRENGTH = {1, 5},
    AGILITY = {2, 5},
    INTELLECT = {3, 5},
    SPIRIT = {4, 2},
    STAMINA = {1, 2},
    HEALTH = {1, 2},
    POWER = {4, 2},
    MANAREGEN = {4, 2},
    ARMOR = {3, 1},
    ARMORPEN = {3, 1},
    CRITCHANCE = {2, 2},
    HASTE = {1, 3},
    HITCHANCE = {4, 5},
    EXPERTISE = {4, 5},
    SPELLPOWER = {2, 3},
    SPELLHEALING = {2, 4},
    SPELLPENETRATION = {4, 1},
    VERSATILITY = {2, 3},
    LIFESTEAL = {2, 4},
    AVOIDANCE = {1, 4},
    DODGE = {3, 3},
    DEFENSE = {4, 3},
    BLOCK = {4, 3},
    PARRY = {1, 1},
    MOVESPEED = {3, 2},
    DURABILITY = {2, 1},
    ATTACKRATING = {4, 5},
    DAMAGE = {4, 4},
    MAINHAND_DAMAGE = {4, 4},
    OFFHAND_DAMAGE = {4, 4},
    ATTACKPOWER = {1, 6},
    ATTACK_AP = {1, 6},
    RANGEDATTACK = {2, 6},
    RANGEDDAMAGE = {3, 6},
    RANGED_DAMAGE = {3, 6},
    RANGEDATTACKPOWER = {4, 6},
    RANGED_ATTACK_AP = {4, 6},
    Holy = {1, 7},
    Fire = {2, 7},
    FIRE_RESIST = {2, 7},
    Nature = {3, 7},
    NATURE_RESIST = {3, 7},
    Frost = {4, 7},
    FROST_RESIST = {4, 7},
    Shadow = {1, 8},
    SHADOW_RESIST = {1, 8},
    Arcane = {2, 8},
    ARCANE_RESIST = {2, 8},
}
-- stats without an icon
local STAT_GLYPHS = {SETBONUS = "Set", DUNGEONSCORE = "M+"}

local function IsEditMode(stats)
    return stats.gwEditMode == true
end

-- user choice (true / false) wins, otherwise the automatic rule of the caller
local function IsStatVisible(key, autoVisible)
    local forced = GW.private.heroPanel.stats.visibility[key]
    if forced ~= nil then
        return forced
    end
    return autoVisible
end

-- a row shows the name on the left and the value on the right
local function SetupRow(frame)
    frame.Value:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    frame.Label:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    frame.Label:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    frame.glyph:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Header)
    frame.stripe:SetColorTexture(GW.Colors.SkinColors.RowStripe:GetRGBA())
end

local function SetStatIcon(icon, stat)
    if stat == "MASTERY" then
        icon:SetTexture("Interface/AddOns/GW2_UI/textures/party/classicons.png")
        GW.SetClassIcon(icon, GW.myClassID)
    else
        icon:SetTexture("Interface/AddOns/GW2_UI/textures/character/statsicon-classic.png")
        icon:SetTexCoord(GW.getSprite(ICON_SPRITE, unpack(STAT_ICONS[stat] or STAT_ICONS.PARRY)))
    end
end

-- as a row with its name or as an icon with the value next to it
local function StyleTile(frame, stat, asIcon)
    local glyph = asIcon and STAT_GLYPHS[stat]
    frame.glyph:SetText(glyph or "")
    frame.icon:SetShown(asIcon and not glyph)
    frame.Label:SetShown(not asIcon)
    frame.Value:ClearAllPoints()
    if asIcon then
        SetStatIcon(frame.icon, stat)
        frame:SetSize(ICON_TILE_WIDTH, ICON_TILE_HEIGHT)
        frame.Value:SetPoint("LEFT", frame.icon, "RIGHT", 4, 0)
        GW.FitTextToWidth(frame.Value, ICON_TILE_WIDTH - 34, 0.7)
    else
        frame:SetSize(ROW_WIDTH, ROW_HEIGHT)
        frame.Value:SetPoint("RIGHT")
        frame.Value:SetTextScale(1)
    end
end

-- blizzard writes the names with a colon
local function StripColon(frame)
    local name = frame.Label:GetText()
    if name and name:sub(-#LABEL_SUFFIX) == LABEL_SUFFIX then
        frame.Label:SetText(name:sub(1, -#LABEL_SUFFIX - 1))
    end
end

---------- drag and drop ----------

local dragState = {}
local dragGhost

local function ShowDragGhost(source)
    if not dragGhost then
        dragGhost = CreateFrame("Frame", "GwPaperDollStatDragGhost", UIParent, "GwPaperDollStat")
        dragGhost:EnableMouse(false)
        dragGhost:SetFrameStrata("TOOLTIP")
        dragGhost:SetAlpha(0.85)
        SetupRow(dragGhost)
    end

    dragGhost.Label:SetText(source.Label:GetText())
    dragGhost.Value:SetText(source.Value and source.Value:GetText() or "")
    if source.Value then
        dragGhost.Value:SetTextColor(source.Value:GetTextColor())
    end
    StyleTile(dragGhost, source.stat, source.stat ~= nil and GW.settings.windows.character.statIcons)
    dragGhost:SetScale(source:GetEffectiveScale() / UIParent:GetEffectiveScale())
    dragGhost:Show()
end

local function FindTileUnderCursor(stats)
    for _, frame in ipairs(stats.gwTiles) do
        if frame:IsShown() and frame:IsMouseOver() then
            return frame
        end
    end
end

-- the displayed sequence is the truth, the moved tile or group is inserted before (moving up) or after
-- (moving down) the drop target and the whole sequence is stored
local function Reorder(stats, sequence, order, fromKey, toKey)
    local fromIndex, toIndex = tIndexOf(sequence, fromKey), tIndexOf(sequence, toKey)
    if not (fromIndex and toIndex) or fromIndex == toIndex then return end

    -- after the removal the same index means "after the target" when moving down and "before" when moving up
    tremove(sequence, fromIndex)
    tinsert(sequence, toIndex, fromKey)

    wipe(order)
    tAppendAll(order, sequence)
    stats.gwRefresh()
end

local function CancelStatDrag()
    local source = dragState.source
    if source then
        source:SetScript("OnUpdate", nil)
        source:SetAlpha(source.gwStatVisible == false and 0.35 or 1)
    end
    dragState.source = nil
    dragState.dragging = false
    if dragGhost then
        dragGhost:Hide()
    end
end

local function tile_DragOnUpdate(self)
    local x, y = GetCursorPosition()
    if not dragState.dragging then
        if abs(x - dragState.startX) + abs(y - dragState.startY) < 8 then
            return
        end
        dragState.dragging = true
        ShowDragGhost(self)
        self:SetAlpha(0.3)
    end
    -- keep the grab point: the ghost has the tile's effective scale, so cursor / scale is in tile units
    local scale = dragGhost:GetEffectiveScale()
    dragGhost:ClearAllPoints()
    dragGhost:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - dragState.offsetX, y / scale - dragState.offsetY)
end

local function tile_OnMouseDown(self, button)
    if button ~= "LeftButton" or not IsEditMode(self.gwPickerBox) then
        return
    end
    dragState.source = self
    dragState.startX, dragState.startY = GetCursorPosition()
    dragState.dragging = false
    -- grab offset from the tile's top left corner, in tile units
    local scale = self:GetEffectiveScale()
    dragState.offsetX = dragState.startX / scale - self:GetLeft()
    dragState.offsetY = dragState.startY / scale - self:GetTop()
    self:SetScript("OnUpdate", tile_DragOnUpdate)
end

local function tile_OnMouseUp(self, button)
    if button ~= "LeftButton" then
        return
    end
    local stats, saved = self.gwPickerBox, GW.private.heroPanel.stats
    local isDragged = dragState.source == self and dragState.dragging
    CancelStatDrag()

    if isDragged then
        local target = FindTileUnderCursor(stats)
        if target and not self.stat then
            Reorder(stats, stats.gwGroupSequence, saved.groupOrder, self.group, target.group)
        elseif target and target.group == self.group then
            Reorder(stats, stats.gwSequence, saved.order, self.stat, target.stat)
        end
    elseif not self.stat then
        saved.collapsed[self.group] = not saved.collapsed[self.group]
        Layout(stats, stats.gwEntries)
    elseif IsEditMode(stats) and self.stat ~= "DURABILITY" then
        -- force the stat to the opposite of its current visibility, durability always stays
        saved.visibility[self.stat] = not self.gwStatVisible
        stats.gwRefresh()
    end
end

-- appended to the tooltip the tile itself has opened
local function tile_OnEnterHint(self)
    if IsEditMode(self.gwPickerBox) and self.stat ~= "DURABILITY" and GameTooltip:IsShown() and GameTooltip:GetOwner() == self then
        GameTooltip:AddLine(L["Click a stat to hide or show it"], 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end
end

---------- api ----------

-- installs the mouse handling and remembers the tile for the layout; call once per tile after the
-- setup and after the tile's own OnEnter script is set
local function RegisterTile(stats, frame)
    frame.gwPickerBox = stats
    tinsert(stats.gwTiles, frame)
    frame:SetParent(stats.gwTileParent)
    frame:SetScript("OnMouseDown", tile_OnMouseDown)
    frame:SetScript("OnMouseUp", tile_OnMouseUp)
    frame:HookScript("OnEnter", tile_OnEnterHint)
end

local function GetGroupHeader(stats, group)
    local header = stats.gwGroupHeaders[group]
    if not header then
        header = CreateFrame("Frame", nil, stats.gwTileParent, "GwPaperDollStatGroup")
        header.Label:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
        header.Label:SetTextColor(GW.Colors.TextColors.WindowTitle:GetRGB())
        header.Label:SetText(group)
        header.line:SetColorTexture(GW.Colors.SkinColors.HeaderBorder:GetRGBA())
        GW.AddRowHover(header, "Interface/AddOns/GW2_UI/textures/character/menu-hover.png")
        header.gwHover:SetPoint("LEFT", -4, 0)
        RegisterTile(stats, header)
        header.group = group
        stats.gwGroupHeaders[group] = header
    end
    return header
end

-- stored order first; a key the stored order does not know yet (new stat, first mythic+ rating)
-- goes right behind its predecessor of the default order instead of to the end
local function ApplyOrder(keys, order)
    local orderIndex, ordered = tInvert(order), {}
    for _, key in ipairs(keys) do
        if orderIndex[key] then
            tinsert(ordered, key)
        end
    end
    sort(ordered, function(a, b) return orderIndex[a] < orderIndex[b] end)
    for i, key in ipairs(keys) do
        if not orderIndex[key] then
            tinsert(ordered, i > 1 and tIndexOf(ordered, keys[i - 1]) + 1 or 1, key)
        end
    end
    return ordered
end

-- entries: registered tiles with .stat, .group and .gwStatVisible in default order. Visible tiles (in edit
-- mode all of them) are placed below the header of their group, every other registered tile is hidden.
function Layout(stats, entries)
    local saved = GW.private.heroPanel.stats
    local frames, keys, groups = {}, {}, {}
    for _, frame in ipairs(entries) do
        if frame.gwStatVisible or IsEditMode(stats) then
            frames[frame.stat] = frame
            tinsert(keys, frame.stat)
            if not tContains(groups, frame.group) then
                tinsert(groups, frame.group)
            end
        end
    end
    keys = ApplyOrder(keys, saved.order)
    groups = ApplyOrder(groups, saved.groupOrder)

    local asIcons = GW.settings.windows.character.statIcons
    local placed, top, height, visibleHeight = {}, 0, 0, 1
    local function Place(frame, column)
        if column == 0 then
            top, height = height, height + frame:GetHeight()
        end
        if height <= LIST_HEIGHT then
            visibleHeight = height -- the list ends with a whole row
        end
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", stats.gwTileParent, "TOPLEFT", 8 + column * ICON_TILE_WIDTH, -top)
        placed[frame] = true
    end
    for i, group in ipairs(groups) do
        local header = GetGroupHeader(stats, group)
        GW.SetCollapseArrow(header.arrow, saved.collapsed[group])
        height = i > 1 and height + GROUP_SPACING or 0
        Place(header, 0)

        local numInGroup = 0
        for _, key in ipairs(keys) do
            local frame = frames[key]
            if frame.group == group and not saved.collapsed[group] then
                StyleTile(frame, key, asIcons)
                Place(frame, asIcons and numInGroup % 2 or 0)
                StripColon(frame)
                frame:SetAlpha(frame.gwStatVisible and 1 or 0.35)
                frame.stripe:SetShown(not asIcons and numInGroup % 2 == 1)
                numInGroup = numInGroup + 1
            end
        end
    end
    for _, frame in ipairs(stats.gwTiles) do
        frame:SetShown(placed[frame] == true)
    end
    stats.gwEntries, stats.gwSequence, stats.gwGroupSequence = entries, keys, groups
    stats.gwTileParent:SetHeight(math.max(1, height))
    stats.gwTileParent:GetParent():SetHeight(visibleHeight)
end

local function RefreshView()
    if statsBox and statsBox.gwEntries then
        Layout(statsBox, statsBox.gwEntries)
    end
end

local function SetupScroll(stats)
    stats:SetHeight(HEADER_HEIGHT + LIST_HEIGHT)
    local scroll = CreateFrame("ScrollFrame", nil, stats)
    scroll:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT)
    scroll:SetSize(stats:GetWidth(), LIST_HEIGHT)
    stats.gwTileParent = CreateFrame("Frame", nil, scroll)
    stats.gwTileParent:SetSize(stats:GetWidth(), 1)
    scroll:SetScrollChild(stats.gwTileParent)

    local scrollBar = CreateFrame("EventFrame", nil, stats, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 2, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 2, 0)
    ScrollUtil.InitScrollFrameWithScrollBar(scroll, scrollBar)
    scroll:SetPanExtent(2 * ROW_HEIGHT)
    GW.SkinSlimScrollBar(scrollBar)

    stats.gwTiles, stats.gwGroupHeaders = {}, {}
end

-- shown with the window until it was confirmed once, the help button brings it back
local function AddHelpTip(stats, editButton)
    local tip = CreateFrame("Frame", nil, stats, "HelpTipTemplate")
    tip:SetScript("OnHide", nil) -- blizzard would release it into its own pool
    tip.Arrow.Arrow:SetTexture("Interface/AddOns/GW2_UI/textures/uistuff/arrowdown_down.png")
    tip.Arrow.Arrow:SetTexCoord(0, 1, 0, 1)
    tip.Arrow.Arrow:SetSize(40, 40)
    tip:HookScript("OnShow", function(self)
        GW.StyleHelpTipFrame(self)
        self.Arrow:SetAlpha(1)
        self.Arrow.Glow:Hide()
    end)
    tip.OkayButton:SetScript("OnClick", function()
        GW.global.statsHelpSeen = true
        tip:Hide()
    end)
    tip:Init(stats, {
        text = L["Right-click the cog to switch between names and icons, left-click it to hide or move stats. A click on a header collapses its group."],
        buttonStyle = HelpTip.ButtonStyle.GotIt,
        targetPoint = HelpTip.Point.RightEdgeCenter,
        autoEdgeFlipping = true,
    }, editButton)
    tip:SetShown(not GW.global.statsHelpSeen)

    local helpButton = CreateFrame("Button", nil, stats)
    GW.SkinHelpIconButton(helpButton, 20)
    helpButton:SetPoint("RIGHT", editButton, "LEFT", -4, 0)
    helpButton:SetFrameLevel(editButton:GetFrameLevel())
    helpButton:SetAlpha(0.6)
    helpButton:SetScript("OnClick", function()
        tip:SetShown(not tip:IsShown())
    end)
end

-- cog button, edit mode marker (gold border, header text) and reset; refresh rebuilds the tiles
local function Setup(stats, dressingRoom, refresh)
    statsBox = stats
    stats.gwRefresh = refresh
    SetupScroll(stats)

    local editButton = CreateFrame("Button", nil, stats)
    editButton:SetSize(16, 16)
    editButton:SetPoint("TOPRIGHT", stats, "TOPRIGHT", -8, -12)
    editButton:SetFrameLevel(stats:GetFrameLevel() + 10)
    editButton:SetNormalTexture("Interface/AddOns/GW2_UI/textures/character/settings-window-icon.png")
    editButton:SetHighlightTexture("Interface/AddOns/GW2_UI/textures/character/settings-window-icon.png", "ADD")
    editButton:GetHighlightTexture():SetAlpha(0.3)
    editButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    stats:GwCreateBackdrop(GW.BackdropTemplates.ColorableBorderOnly, true, 2, 2)
    stats.backdrop:SetFrameLevel(stats:GetFrameLevel() + 5)
    stats.backdrop:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    stats.backdrop:Hide()

    local headerText = stats.header:GetText()
    local headerColor = {stats.header:GetTextColor()}
    local function SetEditMode(enabled)
        stats.gwEditMode = enabled
        editButton:GetNormalTexture():SetDesaturated(not enabled)
        editButton:SetAlpha(enabled and 1 or 0.6)
        stats.backdrop:SetShown(enabled)
        stats.header:SetText(enabled and HUD_EDIT_MODE_MENU or headerText)
        if enabled then
            stats.header:SetTextColor(1, 0.82, 0)
        else
            stats.header:SetTextColor(unpack(headerColor))
        end
    end
    SetEditMode(false)

    editButton:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if not stats.gwEditMode then
                GW.settings.windows.character.statIcons = not GW.settings.windows.character.statIcons
                RefreshView()
                return
            end
            -- back to the defaults: automatic visibility and default order
            for _, choices in pairs(GW.private.heroPanel.stats) do
                wipe(choices)
            end
        else
            SetEditMode(not stats.gwEditMode)
        end
        refresh()
    end)
    editButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Choose stats"], 1, 1, 1)
        GameTooltip:AddLine(L["Click a stat to hide or show it"], nil, nil, nil, true)
        GameTooltip:AddLine(L["Drag a stat to change the order"], nil, nil, nil, true)
        GameTooltip:AddLine(L["Drag a header to move the whole group"], nil, nil, nil, true)
        GameTooltip:AddLine(stats.gwEditMode and L["Right-click to reset to the defaults"] or L["Right-click to switch between names and icons"], nil, nil, nil, true)
        GameTooltip:Show()
    end)
    editButton:SetScript("OnLeave", GameTooltip_Hide)
    AddHelpTip(stats, editButton)

    dressingRoom:HookScript("OnHide", function()
        if stats.gwEditMode then
            SetEditMode(false)
            CancelStatDrag()
            refresh() -- back to the normal layout for the next open
        end
    end)
end

GW.StatsPicker = {
    Setup = Setup,
    SetupRow = SetupRow,
    StripColon = StripColon,
    RegisterTile = RegisterTile,
    Layout = Layout,
    RefreshView = RefreshView,
    IsVisible = IsStatVisible,
    IsEditMode = IsEditMode,
}
