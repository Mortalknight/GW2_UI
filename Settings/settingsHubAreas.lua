---@class GW2
local GW = select(2, ...)
local L = GW.L

-- a filter picks by setting key or by option name
local function Keys(...)
    local set = {}
    for i = 1, select("#", ...) do
        local key = select(i, ...)
        if key then set[key] = true end
    end
    return function(opt) return set[opt.optionName] or set[opt.name] end
end

-- a filter picks everything below these group headers
local function Headers(...)
    local set = {}
    for i = 1, select("#", ...) do
        local name = select(i, ...)
        if name then set[name] = true end
    end
    return function(_, header) return header ~= nil and set[header] end
end

-- top: a setting key, or {key, label} for a switch that is only called "Enable" on its page

-- every option lands in one section: filtered sections pick first, a section
-- without filter takes what is left of its panel
GW.SettingsHubAreas = {
    {
        name = BINDING_HEADER_ACTIONBAR,
        desc = L["Bars, keys and cooldowns"],
        icon = "Interface/AddOns/GW2_UI/textures/uistuff/settingshub/actionbars.png",
        sections = {
            {panel = "actionbar_general"},
            {panel = "actionbar_main"},
            {panel = "actionbar_extra"},
            {panel = "actionbar_stance"},
            {panel = "actionbar_totem"},
            {panel = "actionbar_totemselection"},
        },
        top = {{"actionbars.enabled", BINDING_HEADER_ACTIONBAR}, "actionbars.buttonAssignments", "actionbars.mainBar.fade", "actionbars.hideEmptySlots", "actionbars.showMacroNames"},
    },
    {
        name = PLAYER,
        desc = L["Globe, cast bar and buffs"],
        icon = "Interface/AddOns/GW2_UI/textures/character/character-window-icon.png",
        sections = {
            {panel = "player_general"},
            {panel = "player_castbar"},
            {panel = "player_aura"},
            {panel = "auras_general", name = L["Missing Buffs"], filter = Keys("playerAuras.missingAuras")},
            {panel = "player_classpower"},
            {panel = "player_powerbar"},
            {panel = "player_fader"},
            {panel = "player_pet"},
            {panel = "hud_fct"},
        },
        top = {{"unitframes.healthGlobe.enabled", PLAYER}, "unitframes.player.enabled", {"castingbar.enabled", L["Cast Bar"]}, "unitframes.player.showCastbar", {"playerAuras.enabled", L["Auras"]}, {"classpower.enabled", L["Class Power"]}, "combatText.mode"},
    },
    {
        name = L["Target and Focus"],
        desc = L["Target, focus and bosses"],
        icon = "Interface/AddOns/GW2_UI/textures/uistuff/settingshub/target.png",
        sections = {
            {panel = "target_general"},
            {panel = "target_of_target"},
            {panel = "focus_general"},
            {panel = "target_of_focus"},
            {panel = "objectives_general", name = HUD_EDIT_MODE_BOSS_FRAMES_LABEL, filter = Headers(HUD_EDIT_MODE_BOSS_FRAMES_LABEL)},
            {panel = "objectives_general", name = HUD_EDIT_MODE_ARENA_FRAMES_LABEL, filter = Headers(HUD_EDIT_MODE_ARENA_FRAMES_LABEL)},
        },
        top = {{"unitframes.target.enabled", TARGET}, {"unitframes.focus.enabled", FOCUS}, "unitframes.targettarget.enabled", "unitframes.target.aurasOnTop", "unitframes.target.threatValue"},
    },
    {
        name = L["Group and Raid"],
        desc = L["Party, raid and debuffs"],
        icon = "Interface/AddOns/GW2_UI/textures/uistuff/settingshub/group.png",
        sections = {
            {panel = "party_general"},
            {panel = "raid_party"},
            {panel = "raid10"},
            {panel = "raid25"},
            {panel = "raid40"},
            {panel = "raid_maintank"},
            {panel = "raid_pet"},
            {panel = "party_pet"},
            {panel = "raid_general", name = GENERAL},
            {panel = "auras_general"},
            {panel = "auras_indicators"},
            {panel = "objectives_general", name = L["Boss Times"], filter = Headers(L["Boss Times"])},
        },
        top = {{"unitframes.party.enabled", PARTY}, {"groupFrames.enabled", RAID_FRAMES_LABEL or RAID}, "groupFrames.party.enabled", "groupFrames.party.onlyDispellableDebuffs", "groupFrames.party.showRaidInstanceDebuffs", "groupFrames.party.classColor", "roleBar.mode"},
    },
    {
        name = CHAT,
        desc = L["Window, history and alerts"],
        icon = "Interface/AddOns/GW2_UI/textures/uistuff/settingshub/chat.png",
        sections = {
            {panel = "chat_general"},
            {panel = "chat_general", name = L["History"], filter = Keys("chat.history.enabled", "chat.history.size", "chat.maxCopyLines", L["Reset History"], L["Save Chat Layout to Profile"], L["Apply Chat Layout from Profile"])},
            {panel = "chat_general", name = L["Alerts"], filter = Keys("chat.interruptAnnounce", "chat.keywords.alertNew", "chat.whisperSound", "chat.spamInterval", "chat.inCombatTextRepeat", "chat.keywords.list", L["Keyword highlight color"])},
            {panel = "chat_bubbles"},
            {panel = "chat_name"},
        },
        top = {{"chat.enabled", CHAT}, {"chat.bubbles.enabled", CHAT_BUBBLES_TEXT}, "chat.fade", "chat.keywords.emoji", "chat.classColorMentions"},
    },
    {
        name = L["Map and Quests"],
        desc = L["Minimap, tracker and quest window"],
        icon = "Interface/AddOns/GW2_UI/textures/character/worldmap-window-icon.png",
        sections = {
            {panel = "hud_minimap"},
            {panel = "hud_worldmap"},
            {panel = "objectives_general", name = L["Tracker"]},
            {panel = "objectives_general", name = L["Quest Frame"], filter = Headers(L["Quest Frame"])},
            {panel = "hud_questing"},
        },
        top = {{"minimap.enabled", MINIMAP_LABEL or MINIMAP_ZOOM}, {"objectives.enabled", L["Tracker"]}, {"immersiveQuesting.enabled", L["Immersive Questing"]}, "minimap.coords.enabled", "minimap.size", "objectives.compactMode", "objectives.nearlyDone"},
    },
    {
        name = L["World Events"],
        desc = L["Timers and reminders"],
        icon = "Interface/AddOns/GW2_UI/textures/character/calendar_window_icon.png",
        sections = {
            {panel = "hud_worldevents"},
        },
        top = {},
    },
    {
        name = L["Windows and Bags"],
        desc = L["Character, bags and talents"],
        icon = "Interface/AddOns/GW2_UI/textures/character/loot-window-icon.png",
        sections = {
            {panel = "windows"},
            {panel = "general_general", name = MERCHANT, filter = Keys("bags.extendedVendorPages")},
        },
        top = {"windows.character.enabled", "bags.enabled", "windows.talent.enabled", "windows.spellbook.enabled", "windows.profession.enabled", "windows.character.itemInfo"},
    },
    {
        name = L["Tooltips and Notices"],
        desc = L["Tooltips, toasts and loot"],
        icon = "Interface/AddOns/GW2_UI/textures/uistuff/settingshub/notices.png",
        sections = {
            {panel = "tooltips_general", name = L["Tooltips"]},
            {panel = "tooltips_general", name = L["Position and Combat"], filter = Keys("tooltip.anchor.toCursor", "tooltip.anchor.cursorType", "tooltip.anchor.cursorOffsetX", "tooltip.anchor.cursorOffsetY", "tooltip.hideInCombat.enabled", "tooltip.hideInCombat.overrideKey", L["Hide Units"])},
            {panel = "notifications_general", name = COMMUNITIES_NOTIFICATION_SETTINGS_DIALOG_SETTINGS_LABEL},
            {panel = "general_general", name = L["Loot and Errors"], filter = Keys("lootFeed.enabled", "lootFeed.minQuality", "lootFeed.showMoney", "general.hideErrorsInCombat", L["Show Lua errors"])},
        },
        top = {{"tooltip.enabled", L["Tooltips"]}, {"notifications.enabled", COMMUNITIES_NOTIFICATION_SETTINGS_DIALOG_SETTINGS_LABEL}, "tooltip.anchor.toCursor", "tooltip.hideInCombat.enabled", "tooltip.unit.dungeonScore", "general.hideErrorsInCombat"},
    },
    {
        name = L["Convenience"],
        desc = L["Automation and helpers"],
        icon = "Interface/AddOns/GW2_UI/textures/character/settings-window-icon.png",
        sections = {
            {panel = "general_general", name = L["Automation"], filter = Headers(L["Automation"])},
            {panel = "general_general", name = L["Helpers"]},
        },
        top = {"general.autoRepair", "bags.vendorGrays", "general.fastLoot", "general.autoAcceptInvite", "general.afkMode"},
    },
    {
        name = L["Appearance"],
        desc = L["Scale, fonts and skins"],
        icon = "Interface/AddOns/GW2_UI/textures/uistuff/settingshub/appearance.png",
        sections = {
            {panel = "general_general", name = L["Scale"], filter = Headers(L["Scale"])},
            {panel = "fonts_general"},
            {panel = "hud_general", name = L["HUD"]},
            {panel = "hud_microbar"},
            {panel = "hud_xpbar"},
            {panel = "general_classcolors"},
            {panel = "unitframes_general", name = L["Reaction Colors"]},
            {panel = "general_general", name = L["Number format"], filter = Keys("unitframes.shortValueDecimals", "unitframes.shortValuePrefixStyle", "general.numberFormat")},
            {panel = "general_blizzardfix"},
        },
        top = {"hud.scale", "fonts.styleTemplate", {"micromenu.enabled", L["Micro Bar"]}, {"hud.xpBar", XPBAR_LABEL}, "hud.background", "hud.screenBorder"},
    },
    {
        name = L["Skins"],
        desc = L["The look of the Blizzard windows"],
        icon = "Interface/AddOns/GW2_UI/textures/character/addon-window-icon.png",
        sections = {
            {panel = "skins_general"},
            {panel = "skins_game_frames"},
            {panel = "skins_addons"},
        },
        top = {},
    },
}
