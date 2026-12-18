---@class GW2
local GW = select(2, ...)
local L = GW.L
local ResetToDefault = GW.ResetToDefault

local ICONS = {}
local ProfileWin
local IconSelectionFrame

local function ConvertImportedValuesToNumbers(tbl)
    for key, value in next, tbl do
        if type(value) == "table" then
            ConvertImportedValuesToNumbers(value)
        elseif tonumber(value) then
            tbl[key] = tonumber(value)
        end
    end
    return tbl
end

------------------------------------------------------------
-- Data / ScrollBox
------------------------------------------------------------
local function UpdateScrollBox(scrollBox)
    if not scrollBox or not scrollBox:IsVisible() then return end

    local dataProvider = CreateDataProvider()
    local profiles = GW.globalSettings:GetProfiles() or {}
    local currentProfile = GW.globalSettings:GetCurrentProfile()

    sort(profiles, function(a, b) return a < b end)

    for index, profile in ipairs(profiles) do
        dataProvider:Insert({ index = index, data = profile, currentProfile = currentProfile })
    end

    scrollBox:SetDataProvider(dataProvider, ScrollBoxConstants.RetainScrollPosition)
end
GW.RefreshProfileScrollBox = function() UpdateScrollBox(ProfileWin) end

------------------------------------------------------------
-- Profile ops
------------------------------------------------------------
local function deleteProfile(name)
    if not name then return end
    GW.globalSettings:DeleteProfile(name, true)

    local layoutName = L["Profiles"] .. " - " .. name
    if GW.GetAllLayouts()[layoutName] then
        GW.global.layouts[layoutName] = nil
        GW.DeletePrivateLayoutByLayoutName(layoutName)
        if GW.private.Layouts.currentSelected == layoutName then
            GW.private.Layouts.currentSelected = nil
        end
    end
end


local function setProfile(profileName)
    if not profileName then return end
    GW.globalSettings:SetProfile(profileName)
    GW.SaveEditModeLayout()
    C_UI.Reload()
end


------------------------------------------------------------
-- Item handlers
------------------------------------------------------------
-- the actions take the profile name, the new settings menu calls them too
local function ShowDeleteProfilePopup(name)
    GW.ShowPopup({
        which = "DELETE_PROFILE",
        text = L["Are you sure you want to delete this profile?"] .. "\n\n'" .. (name or UNKNOWN) .. "'",
        OnAccept = function()
            deleteProfile(name)
            GW.RefreshProfileScrollBox()
        end
    })
end

local function delete_OnClick(self)
    ShowDeleteProfilePopup(self:GetParent().profileName)
end

local function ShowActivateProfilePopup(name)
    GW.ShowPopup({
        which = "ACTIVATE_PROFILE",
        text = L["Do you want to activate profile"] .. "\n\n'" .. (name or UNKNOWN) .. "'?",
        OnAccept = function()
            setProfile(name)
        end
    })
end

local function activate_OnClick(self, _, upInside)
    local p = self:GetParent()
    if not p.canActivate or not upInside then return end
    ShowActivateProfilePopup(p.profileName)
end

local function ShowExportPopup(name)
    local exportString = GW.GetExportString(name)

    GW.ShowPopup({
        text = format("%s - '%s'\n%s", L["Export Profile"], name or UNKNOWN, L["Profile string to share your settings:"]),
        hasEditBox = true,
        inputText = exportString or "",
        maxLetters = 0,
        hideCancel = true,
        button1 = CLOSE,
        hideOnEscape = true,
        -- keep the string intact and selected — the box is only there for Ctrl+C
        EditBoxOnTextChanged = function(popup, userInput)
            if not userInput then return end
            popup.input:SetText(exportString or "")
            popup.input:HighlightText()
        end,
    })
end

local function export_OnClick(self)
    ShowExportPopup(self:GetParent().profileName)
end


-- created on first use: the template registers with blizzards gamepad transitions in its OnLoad and,
-- in gamepad mode, sets the gamepad up right away; from our login that taints blizzards gamepad bindings
local function CreateIconSelectionFrame()
    IconSelectionFrame = CreateFrame("Frame", nil, UIParent, "IconSelectorPopupFrameTemplate")
    IconSelectionFrame:Hide()
    IconSelectionFrame:OnLoad()
    IconSelectionFrame:EnableMouse(true)
    IconSelectionFrame:SetScript("OnShow", function(self)
        self:OnShow()
        if self.iconDataProvider then return end
        self.iconDataProvider = CreateAndInitFromMixin(IconDataProviderMixin, IconDataProviderExtraType.Equipment)
        self:SetIconFilter(IconSelectorPopupFrameIconFilterTypes.All)

        self.IconSelector:SetSelectedCallback(function(selectionIndex, icon)
            self.BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture(icon)
            self.BorderBox.SelectedIconArea.SelectedIconText.SelectedIconDescription:SetText(ICON_SELECTION_CLICK)
            self.BorderBox.SelectedIconArea.SelectedIconText.SelectedIconDescription:SetFontObject(GameFontHighlightSmall)
        end)

        GW.HandleIconSelectionFrame(self)
    end)
    IconSelectionFrame:SetScript("OnHide", IconSelectionFrame.OnHide)
    IconSelectionFrame:SetScript("OnEvent", IconSelectionFrame.OnEvent)
    IconSelectionFrame.BorderBox.IconSelectorEditBox:Hide()
    IconSelectionFrame.Update = function(self, texture)
        self.IconSelector:SetSelectedIndex(self:GetIndexOfIcon(texture))
        self.BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture(texture)
        local getSelection = GenerateClosure(self.GetIconByIndex, self)
        local getNumSelections = GenerateClosure(self.GetNumIcons, self)
        self.IconSelector:SetSelectionsDataProvider(getSelection, getNumSelections)
        self.IconSelector:ScrollToSelectedIndex()
        self:SetSelectedIconText()
        self.BorderBox.OkayButton:Enable()
    end
end

-- the picker opens next to the window it was called from
local function ShowIconPicker(name, window)
    if not IconSelectionFrame then
        CreateIconSelectionFrame()
    end
    IconSelectionFrame:SetParent(window)
    IconSelectionFrame:ClearAllPoints()
    IconSelectionFrame:SetPoint("TOPLEFT", window, "TOPRIGHT")
    IconSelectionFrame.OkayButton_OnClick = function()
        local iconTexture = IconSelectionFrame.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture()
        if iconTexture then
            if name and GW.globalSettings.profiles[name] then
                GW.globalSettings.profiles[name].profileIcon = iconTexture
                GW.RefreshProfileScrollBox()
            end
            IconSelectionFrame:Hide()
        end
    end

    if IconSelectionFrame:IsShown() then
        IconSelectionFrame:Hide()
    else
        local ic = name and GW.globalSettings.profiles[name] and GW.globalSettings.profiles[name].profileIcon
        IconSelectionFrame:Show()
        IconSelectionFrame:Update(ic)
    end
end

local function changeIcon_OnClick(btn)
    ShowIconPicker(btn:GetParent().profileName, GW2ProfileSettingsView)
end

-- AceDB has no rename: move the same table, so the active profile stays live and nothing has to be reapplied
local function RenameProfileInDb(db, oldName, newName)
    local profiles = db.sv.profiles
    if profiles then
        profiles[newName], profiles[oldName] = profiles[oldName], nil
    end
    if db.keys.profile == oldName then
        db.keys.profile = newName
    end
    for _, child in pairs(db.children or {}) do
        RenameProfileInDb(child, oldName, newName)
    end
end

local function RenameProfile(oldName, newName)
    local db = GW.globalSettings
    RenameProfileInDb(db, oldName, newName)
    for charKey, profileName in pairs(db.sv.profileKeys) do
        if profileName == oldName then
            db.sv.profileKeys[charKey] = newName
        end
    end
    for _, specs in pairs(db.db and db.db.sv.char or {}) do
        for spec, profileName in pairs(specs) do
            if profileName == oldName then
                specs[spec] = newName
            end
        end
    end
end

local function ShowRenamePopup(oldName)
    GW.ShowPopup({
        text = GARRISON_SHIP_RENAME_LABEL,
        hasEditBox = true,
        inputText = oldName,
        maxLetters = 50,
        notHideOnAccept = true,
        OnAccept = function(popup)
            local newName = popup.input:GetText()
            if not newName or newName:find("^ *$") then return end
            if GW.globalSettings.profiles[newName] then
                GW.Notice(L["Profile with that name already exists"])
                GW.ShowPopup({ text = L["Profile with that name already exists"] })
                return
            end

            RenameProfile(oldName, newName)

            local oldLayoutName = L["Profiles"] .. " - " .. oldName
            local newLayoutName = L["Profiles"] .. " - " .. newName
            local layout = GW.global.layouts[oldLayoutName]
            if layout then
                layout.name = newLayoutName
                layout.profileName = newName
                GW.global.layouts[newLayoutName] = layout
                GW.global.layouts[oldLayoutName] = nil

                -- every character keeps the profile, so the layout entries of all characters follow
                for _, private in pairs(GW.charSettings.sv.profiles) do
                    local layouts = private.Layouts
                    if layouts then
                        for _, entry in pairs(layouts) do
                            if type(entry) == "table" and entry.layoutName == oldLayoutName then
                                entry.layoutName = newLayoutName
                            end
                        end
                        if layouts.currentSelected == oldLayoutName then
                            layouts.currentSelected = newLayoutName
                        end
                    end
                end
                if GwSmallSettingsContainer and GwSmallSettingsContainer.layoutView then
                    GwSmallSettingsContainer.layoutView.savedLayoutDropDown:GenerateMenu()
                end
            end

            GW.RefreshProfileScrollBox()
            for _, dropDown in pairs(ProfileWin:GetParent().profileSpec.dropdown) do
                dropDown:GenerateMenu()
            end
            popup:Hide()
        end
    })
end

local function rename_OnClick(self)
    ShowRenamePopup(self:GetParent().profileName)
end

local function CopyProfile(profileNameToCopy)
    -- create a new profile, activate that and copydata into that profile
    if not profileNameToCopy then return end

    local currentProfile = GW.globalSettings:GetCurrentProfile()
    GW.globalSettings:SetProfile(L["Copy of"] .. " " .. profileNameToCopy)
    GW.globalSettings:CopyProfile(profileNameToCopy, true)
    GW.globalSettings.profile.profileCreatedCharacter = GW.myname .. " - " .. GW.myrealm
    GW.globalSettings.profile.profileCreatedDate = date(L["TimeStamp m/d/y h:m:s"])
    GW.CreateProfileLayout()
    GW.globalSettings:SetProfile(currentProfile)

    GW.RefreshProfileScrollBox()
    GW.RefreshSettingsAfterProfileSwitch()
end

local function copy_OnClick(self)
    CopyProfile(self:GetParent().profileName)
end

local function item_OnLoad(self)
    self.name:SetFont(UNIT_NAME_FONT, 14)
    self.desc:SetFont(UNIT_NAME_FONT, 10)
    self.activateButton.hint:SetFont(DAMAGE_TEXT_FONT, 10)
    self.activateButton.hint:SetShadowColor(0, 0, 0, 1)
    self.activateButton.hint:SetShadowOffset(1, -1)
    self.desc:SetTextColor(0.49, 0.49, 0.49)
    self.export:GetFontString():SetText(L["Export"])
    self.changeIcon:GetFontString():SetText(L["Edit Icon"])

    self.delete:SetScript("OnClick", delete_OnClick)
    self.delete:GwSkinNegativeButton()
    self.export:SetScript("OnClick", export_OnClick)
    self.rename:SetScript("OnClick", rename_OnClick)
    self.changeIcon:SetScript("OnClick", changeIcon_OnClick)
    self.copy:SetScript("OnClick", copy_OnClick)
end


local function ItemActivateButtonOnEnter(self, triggeredFromParent)
    if self:GetParent().canActivate then
        self.icon:SetAlpha(0.5)
        self.hint:Show()
        if not triggeredFromParent then
            self:GetParent():GetScript("OnEnter")(self:GetParent())
        end
    end
end

local function ItemActivateButtonOnLeave(self, triggeredFromParent)
    self.icon:SetAlpha(1)
    self.hint:Hide()
    if not triggeredFromParent then
        self:GetParent():GetScript("OnLeave")(self:GetParent())
    end
end


local function item_OnEnter(self)
    if self.canActivate then
        self.activateButton:GetScript("OnEnter")(self.activateButton, true)
    end

    self.delete:SetShown(self.canDelete)
    self.rename:SetShown(self.canRename)
    self.export:SetShown(self.canExport)
    self.changeIcon:SetShown(self.canChangeIcon)
    self.copy:SetShown(self.canCopy)

    self.delete:SetEnabled(self.canDelete)
    self.rename:SetEnabled(self.canRename)
    self.export:SetEnabled(self.canExport)
    self.copy:SetEnabled(self.canCopy)
end


local function item_OnLeave(self)
    if self:IsMouseOver() or self.isSelected then return end
    if self.canActivate then
        self.activateButton:GetScript("OnLeave")(self.activateButton, true)
    end
    if self.canDelete then self.delete:Hide() end
    if self.canRename then self.rename:Hide() end
    if self.canExport then self.export:Hide() end
    if self.canCopy then self.copy:Hide() end
    if self.canChangeIcon then self.changeIcon:Hide() end
end


------------------------------------------------------------
-- Add Profile (API)
------------------------------------------------------------
local function AddProfile(name, addNewProfile, importProfileString)
    if not name or name == "" then name = UNKNOWN end

    local profileList = GW.globalSettings:GetProfiles() or {}
    local importCounter = 1
    for _, v in pairs(profileList) do
        if name == v then
            if importProfileString then
                name = name .. "-" .. importCounter
                importCounter = importCounter + 1
            else
                GW.Notice(L["Profile with that name already exists"])
                GW.ShowPopup({ text = L["Profile with that name already exists"] })
                return
            end
        end
    end

    if importProfileString then
        GW.globalSettings.profiles[name] = ConvertImportedValuesToNumbers(importProfileString)
        GW.MigrateProfileSettings(GW.globalSettings.profiles[name])
    elseif addNewProfile then
        local currentProfile = GW.globalSettings:GetCurrentProfile()
        GW.globalSettings:SetProfile(name)
        GW.globalSettings:ResetProfile(nil, true)
        GW.globalSettings.profile.profileCreatedCharacter = GW.myname .. " - " .. GW.myrealm
        GW.globalSettings.profile.profileCreatedDate = date(L["TimeStamp m/d/y h:m:s"])
        GW.CreateProfileLayout()
        GW.globalSettings:SetProfile(currentProfile)
    end

    GW.RefreshProfileScrollBox()
end
GW.AddProfile = AddProfile

------------------------------------------------------------
-- Row initializer
------------------------------------------------------------
-- the saved data of a profile and its icon, a profile without one gets a random icon once
local function GetProfileData(profileName)
    local prof = GW.globalSettings.profiles[profileName] or {}
    if prof.profileCreatedDate == UNKNOWN then prof.profileCreatedDate = nil end
    if prof.profileCreatedCharacter == UNKNOWN then prof.profileCreatedCharacter = nil end
    prof.profileIcon = prof.profileIcon or ICONS[random(1, #ICONS > 0 and #ICONS or 1)]
    GW.globalSettings.profiles[profileName] = prof -- ensure back

    -- custom icons of icon packs come with their path, older profiles saved the bare file name
    local icon = prof.profileIcon
    if type(icon) == "string" and not strfind(strlower(icon), "^interface") then
        icon = "INTERFACE/ICONS/" .. icon
    end
    return prof, icon
end

local function InitButton(button, elementData)
    if not button.gwSkinned then
        button:SetScript("OnEnter", item_OnEnter)
        button:SetScript("OnLeave", item_OnLeave)
        item_OnLoad(button)

        button.activateButton:SetScript("OnEnter", ItemActivateButtonOnEnter)
        button.activateButton:SetScript("OnLeave", ItemActivateButtonOnLeave)
        button.activateButton:SetScript("OnMouseUp", activate_OnClick)

        GW.AddListItemChildHoverTexture(button)

        button.gwSkinned = true
    end

    local profileName = elementData.data
    button.profileName = profileName
    button.name:SetText(profileName or UNKNOWN)

    button.hasOptions   = true
    button.canDelete    = true
    button.canExport    = true
    button.canChangeIcon= true
    button.canRename    = true
    button.canCopy      = true
    button.canActivate  = true
    button.activeProfile:Hide()

    if elementData.currentProfile == profileName then
        button.canActivate = false
        button.canDelete = false
        button.activeProfile:Show()
    end

    local prof, icon = GetProfileData(profileName)
    button.activateButton.icon:SetTexture(icon)

    local lines = {}
    if prof.profileCreatedDate then
        tinsert(lines, L["Created: "] .. prof.profileCreatedDate)
    end
    tinsert(lines, L["Created by: "] .. (prof.profileCreatedCharacter or GW.globalDefault.profile.profileCreatedCharacter))
    if prof.profileChangedDate then
        tinsert(lines, L["Last updated: "] .. prof.profileChangedDate)
    end
    button.desc:SetText(table.concat(lines, "\n"))
end

------------------------------------------------------------
-- Icons
------------------------------------------------------------
local function collectAllIcons()
    wipe(ICONS)
    local activeIcons = {}

    local function addIcon(fileID)
        if fileID then activeIcons[fileID] = true end
    end

    if GW.isModern then
        local lines = C_SpellBook.GetNumSpellBookSkillLines() or 0
        for i = 1, lines do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(i)
            if info then
                local startIndex = (info.itemIndexOffset or 0) + 1
                local endIndex = startIndex + (info.numSpellBookItems or 0) - 1
                for j = startIndex, endIndex do
                    local itemInfo = C_SpellBook.GetSpellBookItemInfo(j, Enum.SpellBookSpellBank.Player)
                    if itemInfo and itemInfo.itemType ~= "FUTURESPELL" then
                        addIcon(C_SpellBook.GetSpellBookItemTexture(j, Enum.SpellBookSpellBank.Player))
                    end
                    if itemInfo and itemInfo.itemType == "FLYOUT" then
                        local _, _, numSlots, isKnown = GetFlyoutInfo(itemInfo.actionID)
                        if isKnown and numSlots and numSlots > 0 then
                            for k = 1, numSlots do
                                local spellID, _, isKnownSlot = GetFlyoutSlotInfo(itemInfo.actionID, k)
                                if isKnownSlot and spellID then
                                    addIcon(C_Spell.GetSpellTexture(spellID))
                                end
                            end
                        end
                    end
                end
            end
        end
    else
        local numTabs = GetNumSpellTabs()
        for i = 1, numTabs do
            local _, _, offset, numSpells = GetSpellTabInfo(i)
            local startIndex = (offset or 0) + 1
            local endIndex = startIndex + (numSpells or 0) - 1
            for j = startIndex, endIndex do
                local itemType, actionID = GetSpellBookItemInfo(j, "player")
                if itemType ~= "FUTURESPELL" then
                    addIcon(GetSpellBookItemTexture(j, "player"))
                end
                if itemType == "FLYOUT" then
                    local _, _, numSlots, isKnown = GetFlyoutInfo(actionID)
                    if isKnown and numSlots and numSlots > 0 then
                        for k = 1, numSlots do
                            local spellID, _, isKnownSlot = GetFlyoutSlotInfo(actionID, k)
                            if isKnownSlot and spellID then
                                addIcon(GetSpellTexture(spellID))
                            end
                        end
                    end
                end
            end
        end
    end

    for fileDataID in pairs(activeIcons) do
        ICONS[#ICONS + 1] = fileDataID
    end

    GetLooseMacroIcons(ICONS)
    GetLooseMacroItemIcons(ICONS)
    GetMacroIcons(ICONS)
    GetMacroItemIcons(ICONS)

    if #ICONS == 0 then
        ICONS[1] = 134400 -- fallback icon fileID
    end
end

------------------------------------------------------------
-- Characters: what GW2 UI keeps per character, keyed "Name - Realm" like AceDB
------------------------------------------------------------
local CharacterWin
local selectedCharacter

-- the AceDB key of a storage entry: clients without realms (forever) name a character without its realm
local function StorageKey(storageRealm, name)
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
        return name
    end
    return name .. " - " .. storageRealm
end

-- every character one of the databases, their namespaces (spec switch) or the character storage knows
local function CollectCharacters()
    local characters = {}
    local function Add(key)
        if not characters[key] then
            local name, realm = key:match("^(.-) %- (.+)$")
            characters[key] = {key = key, name = name or key, realm = realm or ""}
        end
        return characters[key]
    end

    for _, sv in ipairs({GW.globalSettings.sv, GW.charSettings.sv}) do
        for key in pairs(sv.profileKeys or {}) do Add(key) end
        for key in pairs(sv.char or {}) do Add(key) end
        for _, namespace in pairs(sv.namespaces or {}) do
            for key in pairs(namespace.char or {}) do Add(key) end
        end
    end
    -- the private profiles are named after their character
    for key in pairs(GW.charSettings.sv.profiles or {}) do
        if key:find(" - ", 1, true) then Add(key) end
    end
    for key, profile in pairs(GW.globalSettings.sv.profileKeys or {}) do
        Add(key).profile = profile
    end
    for realm, names in pairs(GW.global.chars) do
        for name, data in pairs(names) do
            local character = Add(StorageKey(realm, name))
            character.class, character.money, character.lastSeen, character.lastUpdate = data.class, data.money, data.lastSeen, data.lastUpdate
        end
    end
    return characters
end

-- the private profile of a character, as long as no other character uses it
local function OwnPrivateProfile(key)
    local privateSv = GW.charSettings.sv
    local profile = privateSv.profileKeys and privateSv.profileKeys[key] or key
    if not (privateSv.profiles and privateSv.profiles[profile]) then return end
    for other, otherProfile in pairs(privateSv.profileKeys or {}) do
        if other ~= key and otherProfile == profile then return end
    end
    return profile
end

-- what removing the character deletes, in the words of the page
local function StoredData(character)
    local key = character.key
    local globalSv, privateSv = GW.globalSettings.sv, GW.charSettings.sv
    local data = {}
    if (globalSv.profileKeys and globalSv.profileKeys[key]) or (privateSv.profileKeys and privateSv.profileKeys[key]) then
        data[#data + 1] = L["Profile Assignment"]
    end
    if OwnPrivateProfile(key) or (globalSv.char and globalSv.char[key]) or (privateSv.char and privateSv.char[key]) then
        data[#data + 1] = L["Character Settings"]
    end
    local hasSpecProfiles = false
    for _, sv in ipairs({globalSv, privateSv}) do
        for _, namespace in pairs(sv.namespaces or {}) do
            hasSpecProfiles = hasSpecProfiles or (namespace.char and namespace.char[key] ~= nil)
        end
    end
    if hasSpecProfiles then
        data[#data + 1] = L["Spec Profiles"]
    end
    if character.money or character.class then
        data[#data + 1] = L["Gold and Character Info"]
    end
    return data
end

local function ForgetCharacter(sv, key)
    if sv.profileKeys then sv.profileKeys[key] = nil end
    if sv.char then sv.char[key] = nil end
    for _, namespace in pairs(sv.namespaces or {}) do
        if namespace.profileKeys then namespace.profileKeys[key] = nil end
        if namespace.char then namespace.char[key] = nil end
    end
end

-- the shared profiles stay, only the character's own data goes
local function DeleteCharacter(key)
    local privateSv = GW.charSettings.sv
    local privateProfile = OwnPrivateProfile(key)
    ForgetCharacter(GW.globalSettings.sv, key)
    ForgetCharacter(privateSv, key)
    if privateProfile then
        privateSv.profiles[privateProfile] = nil
    end

    for realm, names in pairs(GW.global.chars) do
        for name in pairs(names) do
            if StorageKey(realm, name) == key then
                names[name] = nil
            end
        end
        if not next(names) then
            GW.global.chars[realm] = nil
        end
    end
end

local InitCharacterButton

-- this character gets the card above the list, the others are listed by realm and name
local function UpdateCharacterScrollBox()
    local currentKey = GW.globalSettings.keys.char
    local list = {}
    for key, character in pairs(CollectCharacters()) do
        if key == currentKey then
            character.isCurrent = true
            InitCharacterButton(CharacterWin:GetParent().current, {character = character, index = 1})
        else
            list[#list + 1] = character
        end
    end
    sort(list, function(a, b)
        if a.realm ~= b.realm then return a.realm < b.realm end
        return a.name < b.name
    end)

    local dataProvider = CreateDataProvider()
    for index, character in ipairs(list) do
        dataProvider:Insert({character = character, index = index})
    end
    CharacterWin:SetDataProvider(dataProvider, ScrollBoxConstants.RetainScrollPosition)
end

local function ShowDeleteCharacterPopup(key, storedData, onDeleted)
    GW.ShowPopup({
        text = L["Remove all GW2 UI data of this character?"] .. "\n\n'" .. key .. "'\n\n" .. table.concat(storedData, "\n") .. "\n\n" .. L["The shared profiles are kept."],
        OnAccept = function()
            DeleteCharacter(key)
            onDeleted()
        end
    })
end

local function characterDelete_OnClick(self)
    local button = self:GetParent()
    ShowDeleteCharacterPopup(button.characterKey, button.storedData, function()
        selectedCharacter = nil
        UpdateCharacterScrollBox()
    end)
end

-- a click keeps the row highlighted with its delete button, a second click releases it
local function characterRow_OnClick(self)
    selectedCharacter = selectedCharacter ~= self.characterKey and self.characterKey or nil
    UpdateCharacterScrollBox()
end

function InitCharacterButton(button, elementData)
    if not button.gwSkinned then
        button:SetScript("OnEnter", item_OnEnter)
        button:SetScript("OnLeave", item_OnLeave)
        item_OnLoad(button)
        button.delete:SetScript("OnClick", characterDelete_OnClick)
        button:SetScript("OnClick", characterRow_OnClick)
        button.activateButton.icon:SetTexture("Interface/AddOns/GW2_UI/textures/party/classicons.png")
        GW.AddListItemChildHoverTexture(button)
        button.gwSkinned = true
    end

    local character = elementData.character
    button.characterKey = character.key
    button.canDelete = not character.isCurrent
    button.activeProfile:SetShown(character.isCurrent)
    -- zebra rows: the template's background and the one of the list hover helper
    local zebra = elementData.index % 2 == 1
    button.background:SetShown(zebra)
    button.Background:SetShown(zebra)

    button.isSelected = not character.isCurrent and character.key == selectedCharacter
    button.gwSelected:SetShown(button.isSelected)
    button.delete:SetShown(button.isSelected and button.canDelete)

    local class = GW.CLASS_ICONS[character.class] and character.class or 0
    GW.SetClassIcon(button.activateButton.icon, class)
    local color = class ~= 0 and GW.GWGetClassColor(class, true, true) or GW.Colors.FallbackWhite
    button.name:SetText(character.key)
    button.name:SetTextColor(color.r, color.g, color.b)

    -- profile and gold, what would be deleted, and when the character was last seen
    local overview = {}
    if character.profile then
        overview[#overview + 1] = L["Current profile:"] .. " " .. character.profile
    end
    if character.money then
        overview[#overview + 1] = MONEY .. ": " .. GW.FormatMoneyForChat(character.money, true)
    end
    button.storedData = StoredData(character)
    local lines = {}
    if #overview > 0 then
        lines[1] = table.concat(overview, "   ")
    end
    lines[#lines + 1] = L["Saved:"] .. " " .. table.concat(button.storedData, ", ")
    local times = {}
    if character.isCurrent then
        times[1] = L["This character"]
    elseif character.lastSeen then
        times[1] = L["Last seen:"] .. " " .. date(L["TimeStamp m/d/y h:m:s"], character.lastSeen)
    end
    if character.lastUpdate then
        times[#times + 1] = L["Last updated: "] .. date(L["TimeStamp m/d/y h:m:s"], character.lastUpdate)
    end
    if #times > 0 then
        lines[#lines + 1] = table.concat(times, "   ")
    end
    button.desc:SetText(table.concat(lines, "\n"))
end

-- the tab shows one of its pages at a time, the menu marks it
local function ShowPage(panel, page)
    for _, other in ipairs({panel.profilesPage, panel.characterDataPage}) do
        other:SetShown(other == page)
        GW.SetSettingsMenuButtonActive(other.menuButton, other == page)
    end
end

------------------------------------------------------------
-- New, import, defaults (also used by the new settings menu)
------------------------------------------------------------
local function ShowNewProfilePopup()
    GW.ShowPopup({
        text = NEW_COMPACT_UNIT_FRAME_PROFILE,
        hasEditBox = true,
        OnAccept = function(popup)
            local txt = popup.input:GetText()
            AddProfile((txt and txt ~= "" and txt) or UNKNOWN, true)
        end
    })
end

local function TryImportFromPopup(popup, silent)
    local txt = strtrim(popup.input:GetText() or "")
    if txt == "" then return end

    local profileName, profilePlayer = GW.ImportProfile(txt)
    if profileName and profilePlayer then
        GW.Notice(format("%s (%s - %s)", L["Import string successfully imported!"], profileName, profilePlayer))
        popup:Hide()
    elseif not silent then
        GW.Notice(L["Error importing profile: Invalid or corrupt string!"])
    end
end

local function ShowImportPopup()
    GW.ShowPopup({
        text = format("%s\n%s", L["Import Profile"], L["Paste your profile string here to import the profile."]),
        hasEditBox = true,
        maxLetters = 0,
        hideOnEscape = true,
        -- a failed attempt keeps the popup open (success hides it itself)
        notHideOnAccept = true,
        -- a pasted string is validated and imported right away; while it does not
        -- look like a profile string yet (no prefix match) we stay silent so
        -- manual typing does not spam error notices
        EditBoxOnTextChanged = function(popup, userInput)
            if not userInput then return end
            TryImportFromPopup(popup, GW.GetImportStringType(strtrim(popup.input:GetText() or "")) == "")
        end,
        OnAccept = function(popup)
            TryImportFromPopup(popup, false)
        end,
    })
end

local function ShowLoadDefaultsPopup()
    GW.ShowPopup({
        text = L["Are you sure you want to load the default settings?\n\nAll previous settings will be lost."],
        OnAccept = function()
            ResetToDefault()
            GW.SaveEditModeLayout()
            C_UI.Reload()
        end
    })
end

GW.SettingsProfiles = {
    GetProfileData = GetProfileData,
    ShowActivateProfilePopup = ShowActivateProfilePopup,
    ShowDeleteProfilePopup = ShowDeleteProfilePopup,
    ShowExportPopup = ShowExportPopup,
    ShowRenamePopup = ShowRenamePopup,
    ShowIconPicker = ShowIconPicker,
    CopyProfile = CopyProfile,
    ShowNewProfilePopup = ShowNewProfilePopup,
    ShowImportPopup = ShowImportPopup,
    ShowLoadDefaultsPopup = ShowLoadDefaultsPopup,
    CollectCharacters = CollectCharacters,
    StoredData = StoredData,
    ShowDeleteCharacterPopup = ShowDeleteCharacterPopup,
}

------------------------------------------------------------
-- Entry point
------------------------------------------------------------
local function LoadSettingsProfileTab(container)
    local settingsProfile = CreateFrame("Frame", "GW2ProfileSettingsView", container, "GwSettingsProfilePanelTmpl")

    settingsProfile.name = "GwSettingsProfilePanel"
    settingsProfile.headerBreadcrumbText = L["Profiles"]
    container:AddTab("Interface/AddOns/GW2_UI/textures/uistuff/tabicon_profiles.png", settingsProfile)

    collectAllIcons()

    GW.SettingsMenuButtonSetUp(settingsProfile.menu.profiles, true)
    GW.SettingsMenuButtonSetUp(settingsProfile.menu.characterData, false)
    GW.SettingsMenuButtonSetUp(settingsProfile.menu.newProfile, true)
    GW.SettingsMenuButtonSetUp(settingsProfile.menu.importProfile, false)

    -- List
    local view = CreateScrollBoxListLinearView()
    view:SetElementInitializer("GwProfileItemTmpl", function(button, elementData)
        InitButton(button, elementData)
    end)
    local profilesPage = settingsProfile.profilesPage
    ScrollUtil.InitScrollBoxListWithScrollBar(profilesPage.ScrollBox, profilesPage.ScrollBar, view)
    GW.HandleTrimScrollBar(profilesPage.ScrollBar)
    GW.HandleScrollControls(profilesPage)
    profilesPage.ScrollBar:SetHideIfUnscrollable(true)
    ProfileWin = profilesPage.ScrollBox
    profilesPage:HookScript("OnShow", function() UpdateScrollBox(ProfileWin) end)

    -- character data page, filled whenever it is opened
    local characterDataPage = settingsProfile.characterDataPage
    local characterView = CreateScrollBoxListLinearView()
    characterView:SetElementInitializer("GwProfileItemTmpl", InitCharacterButton)
    ScrollUtil.InitScrollBoxListWithScrollBar(characterDataPage.ScrollBox, characterDataPage.ScrollBar, characterView)
    GW.HandleTrimScrollBar(characterDataPage.ScrollBar)
    GW.HandleScrollControls(characterDataPage)
    characterDataPage.ScrollBar:SetHideIfUnscrollable(true)
    CharacterWin = characterDataPage.ScrollBox
    characterDataPage:SetScript("OnShow", UpdateCharacterScrollBox)

    -- Header/sub of both pages
    for _, page in ipairs({profilesPage, characterDataPage}) do
        page.header:SetFont(DAMAGE_TEXT_FONT, 20)
        page.sub:SetFont(UNIT_NAME_FONT, 12)
    end
    profilesPage.header:SetText(L["Profiles"])
    profilesPage.sub:SetText(L["Profiles are an easy way to share your settings across characters and realms."])
    characterDataPage.header:SetText(L["Character data"])
    characterDataPage.sub:SetText(L["Everything GW2 UI keeps for each character: its profile, the gold for the money data text and more. Remove the characters you no longer play."])

    -- Spec switch block
    GW.InititateProfileSpecSwitchSettings(profilesPage)

    -- Reset to default card
    profilesPage.resetToDefaultFrame:SetScript("OnEnter", item_OnEnter)
    profilesPage.resetToDefaultFrame:SetScript("OnLeave", item_OnLeave)
    item_OnLoad(profilesPage.resetToDefaultFrame)

    profilesPage.resetToDefaultFrame.activateButton.icon:SetTexture("Interface/AddOns/GW2_UI/textures/gwlogo.png")
    profilesPage.resetToDefaultFrame.activateButton.icon:SetTexCoord(0, 1, 0, 1)

    profilesPage.resetToDefaultFrame.hasOptions = false
    profilesPage.resetToDefaultFrame.canDelete = false
    profilesPage.resetToDefaultFrame.canExport = false
    profilesPage.resetToDefaultFrame.canChangeIcon = false
    profilesPage.resetToDefaultFrame.canRename = false
    profilesPage.resetToDefaultFrame.canCopy = false
    profilesPage.resetToDefaultFrame.canActivate = false
    profilesPage.resetToDefaultFrame.background:SetTexCoord(0, 1, 0, 0.5)

    profilesPage.resetToDefaultFrame.name:SetText(L["Default Settings"])
    profilesPage.resetToDefaultFrame.desc:SetText(L["Load the default addon settings to the current profile."])
    profilesPage.resetToDefaultFrame.defaultSettings:Show()
    profilesPage.resetToDefaultFrame.defaultSettings:SetText(L["Load"])
    profilesPage.resetToDefaultFrame.defaultSettings:GwSkinNegativeButton()
    profilesPage.resetToDefaultFrame.defaultSettings:SetScript("OnClick", ShowLoadDefaultsPopup)
    profilesPage.resetToDefaultFrame:Show()

    settingsProfile.menu.newProfile:SetText(NEW_COMPACT_UNIT_FRAME_PROFILE)
    settingsProfile.menu.newProfile:SetScript("OnClick", ShowNewProfilePopup)

    -- the page entries of the menu
    profilesPage.menuButton = settingsProfile.menu.profiles
    characterDataPage.menuButton = settingsProfile.menu.characterData
    profilesPage.menuButton:SetText(L["Profiles"])
    profilesPage.menuButton:SetScript("OnClick", function()
        ShowPage(settingsProfile, profilesPage)
    end)
    characterDataPage.menuButton:SetText(L["Character data"])
    characterDataPage.menuButton:SetScript("OnClick", function()
        ShowPage(settingsProfile, characterDataPage)
    end)
    ShowPage(settingsProfile, profilesPage)

    settingsProfile.menu.importProfile:SetText(L["Import Profile"])
    settingsProfile.menu.importProfile:SetScript("OnClick", ShowImportPopup)


    -- Build import/export frame last (needs fonts/colors already loaded)

    return settingsProfile
end
GW.LoadSettingsProfileTab = LoadSettingsProfileTab
