---@class GW2
local GW = select(2, ...)
local PetPage = GW.PetPage

local PET_CLASSES = {[3] = true, [9] = true}

local function UpdatePetStats(stats)
    local damageModifier = select(7, UnitDamage("pet"))
    if GW.IsSecretValue(damageModifier) then return end
    local hasDamageData = damageModifier and damageModifier ~= 0

    local index = 0
    for _, category in ipairs(PAPERDOLL_STATCATEGORIES) do
        if category.unit == "pet" then
            for _, stat in ipairs(category.stats) do
                local info = PAPERDOLL_STATINFO[stat.stat]
                if info and (not stat.showFunc or stat.showFunc()) and (stat.stat ~= "MAINHAND_DAMAGE" or hasDamageData) then
                    local tile = PetPage.GetStatRow(stats, index + 1)
                    tile.unit = "pet"
                    tile.tooltip, tile.tooltip2, tile.onEnterFunc = nil, nil, nil
                    local ok = pcall(info.updateFunc, tile, "pet")
                    if not ok or (stat.hideAt ~= nil and stat.hideAt == tile.numericValue) then
                        tile:Hide()
                    else
                        index = index + 1
                    end
                end
            end
        end
    end
    PetPage.FinishStats(stats, index)
end

local function UpdatePetPanel(dressingRoom)
    if not HasPetUI() then return end

    PetPage.Update(dressingRoom)
    UpdatePetStats(dressingRoom.stats)
end
GW.PaperDollUpdatePetStats = function()
    if GwDressingRoomPet then
        UpdatePetPanel(GwDressingRoomPet)
    end
end

local function UpdatePetMenuState(petMenu)
    local hasUI = HasPetUI()
    petMenu:SetEnabled(hasUI and true or false)
    if not InCombatLockdown() then
        GwCharacterWindow:SetAttribute("HasPetUI", hasUI and true or false)
        if not hasUI and GwPetContainer and GwPetContainer:IsVisible() then
            GwCharacterWindow:SetAttribute("windowpanelopen", "paperdoll")
        end
    end
end

local function petStats_OnEvent(self, event, ...)
    if InCombatLockdown() then
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end

    local unit = ...
    if event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        UpdatePetMenuState(self.petMenu)
    elseif event == "PET_UI_UPDATE" or event == "PET_BAR_UPDATE" or event == "PET_UI_CLOSE" or (event == "UNIT_PET" and unit == "player") then
        UpdatePetMenuState(self.petMenu)
    end
    -- also while the page is closed, in combat it can not be filled anymore
    UpdatePetPanel(self:GetParent())
end

function GW.SetupPetMenuButton(petMenu)
    petMenu:SetShown(PET_CLASSES[GW.myClassID] == true)
    GwCharacterWindow:SetAttribute("myClassId", GW.myClassID)
    petMenu:SetAttribute("_onstate-petstate", [=[
        if newstate == "nopet" then
            self:Disable()
            self:GetFrameRef("GwCharacterWindow"):SetAttribute("HasPetUI", false)
        elseif newstate == "hasPet" then
            self:Enable()
            self:GetFrameRef("GwCharacterWindow"):SetAttribute("HasPetUI", true)
        end
    ]=])
    RegisterAttributeDriver(petMenu, "state-petstate", "[@pet,noexists] nopet; [@pet,help] hasPet; [@pet,harm] nopet")
    UpdatePetMenuState(petMenu)
end

function GW.LoadPetPanel(tabContainer, fmMenu)
    local petContainer = CreateFrame("Frame", "GwPetContainer", tabContainer, "GwPetContainer")
    local dressingRoom = CreateFrame("Button", "GwDressingRoomPet", petContainer, "GwPetPaperdoll")

    PetPage.Setup(dressingRoom)
    GW.HandleModelControlFrame(dressingRoom.model.controlFrame)
    GW.AddStatusBarFrame(dressingRoom.model.expBar)
    dressingRoom.model.expBar.value:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "THINOUTLINE")

    dressingRoom.stats.petMenu = fmMenu.petMenu
    dressingRoom.stats:SetScript("OnEvent", petStats_OnEvent)
    dressingRoom.stats:RegisterEvent("PET_UI_UPDATE")
    dressingRoom.stats:RegisterEvent("PET_BAR_UPDATE")
    dressingRoom.stats:RegisterEvent("PET_UI_CLOSE")
    dressingRoom.stats:RegisterUnitEvent("UNIT_PET", "player")
    dressingRoom.stats:RegisterUnitEvent("UNIT_DAMAGE", "pet")
    dressingRoom:HookScript("OnShow", function(self)
        if InCombatLockdown() then
            self.stats:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            UpdatePetPanel(self)
        end
    end)

    fmMenu:SetupBackButton(dressingRoom.backButton, CHARACTER .. ": " .. PET)
    UpdatePetPanel(dressingRoom)

    return petContainer
end
