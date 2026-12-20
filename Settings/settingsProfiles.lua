---@class GW2
local GW = select(2, ...)
local L = GW.L
local ResetToDefault = GW.ResetToDefault

local ICONS = {}
local collectAllIcons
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
-- Popups
------------------------------------------------------------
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

local function ShowActivateProfilePopup(name)
    GW.ShowPopup({
        which = "ACTIVATE_PROFILE",
        text = L["Do you want to activate profile"] .. "\n\n'" .. (name or UNKNOWN) .. "'?",
        OnAccept = function()
            setProfile(name)
        end
    })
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
            popup:Hide()
        end
    })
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

------------------------------------------------------------
-- Add Profile (API)
------------------------------------------------------------
local function AddProfile(name, addNewProfile, importProfileString)
    if not name or name == "" then name = UNKNOWN end

    local profiles = GW.globalSettings.profiles
    if profiles[name] and not importProfileString then
        GW.Notice(L["Profile with that name already exists"])
        GW.ShowPopup({ text = L["Profile with that name already exists"] })
        return
    end
    local baseName, importCounter = name, 1
    while profiles[name] do
        name = baseName .. "-" .. importCounter
        importCounter = importCounter + 1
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
-- Profile data
------------------------------------------------------------
-- the saved data of a profile and its icon, a profile without one gets a random icon once
local function GetProfileData(profileName)
    local prof = GW.globalSettings.profiles[profileName] or {}
    if prof.profileCreatedDate == UNKNOWN then prof.profileCreatedDate = nil end
    if prof.profileCreatedCharacter == UNKNOWN then prof.profileCreatedCharacter = nil end
    if not prof.profileIcon then
        if #ICONS == 0 then collectAllIcons() end
        prof.profileIcon = ICONS[random(1, #ICONS)]
    end
    GW.globalSettings.profiles[profileName] = prof -- ensure back

    -- custom icons of icon packs come with their path, older profiles saved the bare file name
    local icon = prof.profileIcon
    if type(icon) == "string" and not strfind(strlower(icon), "^interface") then
        icon = "INTERFACE/ICONS/" .. icon
    end
    return prof, icon
end

------------------------------------------------------------
-- Icons
------------------------------------------------------------
collectAllIcons = function()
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

local function ShowDeleteCharacterPopup(key, storedData, onDeleted)
    GW.ShowPopup({
        text = L["Remove all GW2 UI data of this character?"] .. "\n\n'" .. key .. "'\n\n" .. table.concat(storedData, "\n") .. "\n\n" .. L["The shared profiles are kept."],
        OnAccept = function()
            DeleteCharacter(key)
            onDeleted()
        end
    })
end

------------------------------------------------------------
-- New, import, defaults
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
