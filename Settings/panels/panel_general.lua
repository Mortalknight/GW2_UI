---@class GW2
local GW = select(2, ...)
local L = GW.L

local HIGHEST_CLASS_ID = 13 -- api does not work in none retail clients

local function LoadGeneralPanel()
    local general = GW.CreateSettingsPanel("general_general", GENERAL)
    local classcolors = GW.CreateSettingsPanel("general_classcolors", GENERAL, L["Custom Class Colors"])
    local blizzardFix = GW.CreateSettingsPanel("general_blizzardfix", GENERAL, L["Blizzard Improvements"])

    general:AddOptionSlider(L["Shorten values decimal length"], L["Controls the amount of decimals used for shorted values"], { getterSetter = "unitframes.shortValueDecimals", callback = GW.UpdateNumberFormat, min = 0, max = GW.isModern and 3 or 4, decimalNumbers = 0, step = 1})
    general:AddOptionDropdown(L["Shorten value prefix style"], nil, { getterSetter = "unitframes.shortValuePrefixStyle", callback = GW.UpdateNumberFormat, optionsList = {"TCHINESE", "CHINESE", "ENGLISH", "GERMAN", "KOREAN", "METRIC"}, optionNames = {"萬, 億", "万, 亿", "K, M, B, T", "Tsd, Mio, Mrd, Bio", "천, 만, 억", "k, M, G, T"}})
    general:AddOptionDropdown(L["Number format"], L["Will be used for the most numbers"] .. (GW.isModern and L[" Not used for secret numbers like health, they follow the game language."] or ""), { getterSetter = "general.numberFormat", callback = GW.UpdateNumberFormat, optionsList = {"POINT", "COMMA"}, optionNames = {"1,000,000.00", "1.000.000,00"}})
    general:AddOption(L["AFK Mode"], L["When you go AFK, display the AFK screen."], {getterSetter = "general.afkMode", callback = GW.ToggelAfkMode})
    general:AddOption(L["Show Lua errors"], L["Shows Blizzard's error window for every Lua error and the GW2 error icon in the micro menu."] .. (BugGrabber and ("\n\n" .. L["BugSack is loaded and collects the errors anyway."]) or ""), {
        getter = function() return C_CVar.GetCVarBool("scriptErrors") end,
        setter = function(value) C_CVar.SetCVar("scriptErrors", value and "1" or "0") end,
        getDefault = function() return false end,
    })
    general:AddOption(L["Global Cooldown at the Cursor"], L["Shows the global cooldown as a ring around the mouse cursor."], {getterSetter = "general.cursorGcdRing", callback = function() GW.UpdateCursorGcdRing() end})
    general:AddOption(L["Loot Roll Details"], L["Shows under each roll how the group chose. Hover over it to see every player, a click opens the loot rolls."], {getterSetter = "general.lootRollDetails", callback = GW.UpdateLootRollDetails, dependence = {["skins.lootRoll.enabled"] = true}, hidden = not GW.isModern})
    general:AddOption(L["Zone Name"], L["Shows the name of a zone you enter with its details and celebrates a fully explored zone, like in Guild Wars 2."], {getterSetter = "zoneBanner.enabled", callback = function() GW.UpdateZoneBanner() end, previewFunc = function() GW.PreviewZoneBanner() end})
    general:AddOption(L["Loot Feed"], L["Shows the items and the money you receive in a short list that fades out, like in Guild Wars 2."], {getterSetter = "lootFeed.enabled", callback = function() GW.UpdateLootFeed() end})
    general:AddOptionDropdown(L["Loot Feed"] .. ": " .. LOOT_THRESHOLD, nil, {getterSetter = "lootFeed.minQuality", optionsList = {0, 1, 2, 3, 4}, optionNames = {ITEM_QUALITY_COLORS[0].hex .. ITEM_QUALITY0_DESC, ITEM_QUALITY_COLORS[1].hex .. ITEM_QUALITY1_DESC, ITEM_QUALITY_COLORS[2].hex .. ITEM_QUALITY2_DESC, ITEM_QUALITY_COLORS[3].hex .. ITEM_QUALITY3_DESC, ITEM_QUALITY_COLORS[4].hex .. ITEM_QUALITY4_DESC}, dependence = {["lootFeed.enabled"] = true}})
    general:AddOption(L["Loot Feed"] .. ": " .. MONEY, nil, {getterSetter = "lootFeed.showMoney", dependence = {["lootFeed.enabled"] = true}})
    general:AddOption(L["Hide error messages in combat"], L["Hides messages like 'Not enough rage' while in combat."], {getterSetter = "general.hideErrorsInCombat"})
    general:AddOption(CAMERA_FOLLOWING_STYLE .. ": " .. DYNAMIC, nil, {getterSetter = "general.dynamicCam",
        callback = function(value)
            C_CVar.SetCVar("test_cameraDynamicPitch", value and "1" or "0")
            C_CVar.SetCVar("cameraKeepCharacterCentered", value and "0" or "1")
            C_CVar.SetCVar("cameraReduceUnexpectedMovement", value and "0" or "1")
        end, incompatibleAddons = "DynamicCam"})

    general:AddOptionSlider(L["Extended Vendor"], L["The number of pages shown in the merchant frame. Set 1 to disable."], { getterSetter = "bags.extendedVendorPages", callback = function() GW.ShowRlPopup = true end, min = 1, max = 6, decimalNumbers = 0, step = 1})

    general:AddGroupHeader(L["Automation"])
    general:AddOptionDropdown(L["Auto Repair"], L["Automatically repair using the following method when visiting a merchant."], { getterSetter = "general.autoRepair", optionsList = {"NONE", "PLAYER", "GUILD"}, optionNames = {NONE, PLAYER, GUILD}})
    general:AddOption(L["Sell junk automatically"], L["Automatically sell poor quality items when visiting a merchant."], {getterSetter = "bags.vendorGrays", callback = GW.SetupVendorJunk})
    general:AddOption(L["Accept group invites"], L["Accepts group invites from friends and guild members, not while you are queued."], {getterSetter = "general.autoAcceptInvite"})
    general:AddOption(L["Set role from specialization"], L["Sets your group role to the role of your current specialization."], {getterSetter = "general.autoSetRole"})
    general:AddOption(L["Track reputation automatically"], L["Watches the faction you just gained reputation with."], {getterSetter = "general.autoTrackReputation"})
    general:AddOption(L["Fill in delete confirmation"], L["Fills in the confirmation word when deleting a valuable item."], {getterSetter = "general.autoFillDelete"})
    general:AddOption(L["Fast loot"], L["Loots all items at once when auto loot is active."], {getterSetter = "general.fastLoot"})
    general:AddOption(L["Release in battlegrounds"], L["Releases your spirit when you die in a battleground, not while a soulstone or similar is waiting."], {getterSetter = "general.autoReleasePvP"})
    general:AddOption(L["Train all button"], L["Adds a button to trainers that learns everything you can afford."], {getterSetter = "general.trainAllButton", callback = function() GW.UpdateTrainAllButton() end})

    general:AddGroupHeader(L["Scale"])
    general:AddOption(L["Pixel Perfect Mode"], L["Scales the UI into a Pixel Perfect Mode. This is dependent on screen resolution."], {getterSetter = "general.pixelPerfection", callback = function() C_CVar.SetCVar("useUiScale", "0") GW.PixelPerfection() end})
    general:AddOptionSlider(L["HUD Scale"], L["Change the HUD size."], { getterSetter = "hud.scale", callback = function() GW.UpdateHudScale(); GW.ShowRlPopup = true end, isPercent = true, min = 0.5, max = 1.5, decimalNumbers = 2, step = 0.01})
    general:AddOptionButton(L["Apply to all"], L["Applies the UI scale to all frames which can be scaled in 'Move HUD' mode."], {callback =
        function()
            local scale = GW.settings.hud.scale
            for _, mf in pairs(GW.scaleableFrames) do
                mf.parent:SetScale(scale)
                mf:SetScale(scale)
                local settings = GW.GetSetting(mf.setting)
                settings.scale = scale
                settings.hudScale = mf.mainHudFrame and scale
            end
        end})

    classcolors:AddOption(L["Blizzard Class Colors"], nil, {getterSetter = "general.blizzardClassColors", callback = function(value)
        for i = 1, HIGHEST_CLASS_ID do
            local classInfo = C_CreatureInfo.GetClassInfo(i)
            if classInfo then
                local settingsButton = GW.FindSettingsWidgetByOption("Gw2ClassColor." .. classInfo.classFile)
                local color = value == true and RAID_CLASS_COLORS[classInfo.classFile] or settingsButton.getDefault()

                settingsButton.button.bg:SetColorTexture(color.r,  color.g,  color.b)
                GW.UpdateGw2ClassColor(classInfo.classFile, color.r, color.g, color.b, true)
            end
        end
    end, groupHeaderName = L["Custom Class Colors"]})

    for i = 1, HIGHEST_CLASS_ID do
        local classInfo = C_CreatureInfo.GetClassInfo(i)
        if classInfo then
            classcolors:AddOptionColorPicker(classInfo.className, nil, {getterSetter = "Gw2ClassColor." .. classInfo.classFile, callback = function(r, g, b, changed) GW.UpdateGw2ClassColor(classInfo.classFile, r, g, b, changed) end, groupHeaderName = L["Custom Class Colors"], dependence = {["general.blizzardClassColors"] = false}, isPrivateSetting = true})
        end
    end

    -- blizzard improvements
    blizzardFix:AddOption(GUILD_NEWS, L["This will fix the current Guild News jam."], {getterSetter = "general.fixGuildNewsSpam", callback = function(value) if value then GW:FixBlizzardIssues() else GW.ShowRlPopup = true end end})
    blizzardFix:AddOption(L["Damage meter opens upwards"], L["Puts the title bar at the bottom of the damage meter, the list opens above it."], {getterSetter = "skins.damageMeter.opensUpwards", callback = function() if GW.UpdateDamageMeterDirection then GW.UpdateDamageMeterDirection() end end, dependence = {["skins.damageMeter.enabled"] = true}, hidden = not GW.isModern})
end
GW.LoadGeneralPanel = LoadGeneralPanel
