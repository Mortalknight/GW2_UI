---@class GW2
local GW = select(2, ...)

local WINDOW_ICON = "Interface/AddOns/GW2_UI/textures/character/questlog-window-icon.png"
local HEADER_BOTTOM = -32
local BUTTON_ROW = 30
local RANK_CONTENT_TOP = -64

local function SetLightHeader(...)
    for _, text in ipairs({...}) do
        text:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    end
end

local function AddDetails(frame, top, bottom)
    local details = GW.CreateDetailsBackgroundTexture(frame)
    details:SetPoint("TOPLEFT", 0, top)
    details:SetPoint("BOTTOMRIGHT", 0, bottom)
end

local function SkinGuildWindow(frame, title, buttons)
    frame:GwStripTextures()
    GW.HandlePortraitFrameArt(frame)
    frame.Inset:Hide()
    title:SetSize(0, 0)
    GW.SkinSmallWindow(frame, title, WINDOW_ICON, frame.CloseButton)
    AddDetails(frame, HEADER_BOTTOM, BUTTON_ROW)
    for _, button in ipairs(buttons) do
        button:GwSkinButton(false, true)
    end
end

local function UseNpcPortrait(frame, portrait)
    portrait:Hide()
    local icon = frame.gwHeader.windowIcon
    icon:SetSize(48, 48)
    icon:SetPoint("CENTER", frame.gwHeader, "BOTTOMLEFT", 30, 19)
    frame:HookScript("OnShow", function() GW.SetHeaderPortrait(frame.gwHeader, "npc") end)
end

---------- guild registrar ----------

local function SkinRegistrar()
    SkinGuildWindow(GuildRegistrarFrame, GuildRegistrarFrameNpcNameText,
        {GuildRegistrarFrameGoodbyeButton, GuildRegistrarFrameCancelButton, GuildRegistrarFramePurchaseButton})
    UseNpcPortrait(GuildRegistrarFrame, GuildRegistrarFramePortrait)
    GuildRegistrarFrame.ScrollBar:Hide()

    for _, panel in ipairs({GuildRegistrarGreetingFrame, GuildRegistrarPurchaseFrame}) do
        GW.WhitenFontStrings(panel)
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", 0, 22)
        panel:SetPoint("BOTTOMRIGHT", 0, 22)
    end
    SetLightHeader(_G.AvailableServicesText or _G.GuildAvailableServicesText, GuildRegistrarCostLabel)

    for _, button in ipairs({GuildRegistrarButton1, GuildRegistrarButton2}) do
        GW.AddListItemChildHoverTexture(button)
        local text = button:GetFontString()
        if text.SetFixedColor then
            text:SetFixedColor(true)
        end
        text:SetTextColor(GW.Colors.SkinColors.QuestGold:GetRGB())
    end

    GuildRegistrarFrameEditBox:GwStripTextures()
    GuildRegistrarFrameEditBox:SetSize(200, 24)
    GW.SkinEditBox(GuildRegistrarFrameEditBox)
end

---------- petition ----------

local function SkinPetition()
    SkinGuildWindow(PetitionFrame, PetitionFrameNpcNameText,
        {PetitionFrameCancelButton, PetitionFrameSignButton, PetitionFrameRequestButton, PetitionFrameRenameButton})
    PetitionFrame.ScrollBar:Hide()
    GW.WhitenFontStrings(PetitionFrame)
    SetLightHeader(PetitionFrameCharterTitle, PetitionFrameMasterTitle, PetitionFrameMemberTitle)
    PetitionFrameCharterTitle:SetPoint("TOPLEFT", 12, -46)
    PetitionFrameRenameButton:SetPoint("LEFT", PetitionFrameRequestButton, "RIGHT", 4, 0)
    PetitionFrameRenameButton:SetPoint("RIGHT", PetitionFrameCancelButton, "LEFT", -4, 0)
    -- with the guild name the title is too long for our header
    hooksecurefunc("PetitionFrame_Update", function(self)
        if self.petitionType == "guild" then
            PetitionFrameNpcNameText:SetText(GUILD_CHARTER)
        end
    end)
end

---------- tabard designer ----------

local function SkinTabard()
    SkinGuildWindow(TabardFrame, TabardFrameNameText, {TabardFrameAcceptButton, TabardFrameCancelButton})
    UseNpcPortrait(TabardFrame, TabardFramePortrait)
    TabardFrameAcceptButton:SetPoint("CENTER", TabardFrame, "TOPLEFT", 210, -409)
    TabardFrameGreetingText:SetWidth(310)
    TabardFrameGreetingText:SetPoint("TOP", 0, -40)
    TabardFrameCostFrame.NineSlice:Hide()
    -- blizzard shows both again for a guild tabard
    TabardFrameMoneyInset:SetAlpha(0)
    TabardFrameMoneyBg:SetAlpha(0)

    GW.HandleClassicRotateButton(TabardCharacterModelRotateLeftButton, "left")
    GW.HandleClassicRotateButton(TabardCharacterModelRotateRightButton, "right")
    TabardCharacterModelRotateRightButton:SetPoint("TOPLEFT", TabardCharacterModelRotateLeftButton, "TOPRIGHT", 3, 0)

    TabardFrameCustomizationFrame:GwStripTextures()
    for i = 1, 5 do
        local name = "TabardFrameCustomization" .. i
        local row = _G[name]
        row:GwStripTextures()
        local plate = row:CreateTexture(nil, "BACKGROUND", nil, -1)
        plate:SetPoint("TOPLEFT", 0, -3)
        plate:SetPoint("BOTTOMRIGHT", 0, -3)
        plate:SetColorTexture(GW.Colors.SkinColors.Chip:GetRGBA())
        GW.HandleNextPrevButton(_G[name .. "LeftButton"], "left")
        GW.HandleNextPrevButton(_G[name .. "RightButton"], "right")
    end
end

---------- guild ranks ----------

local function SkinRankRow(row)
    SetLightHeader(row.rankLabel)
    row.nameBox:SetHeight(22)
    GW.SkinEditBox(row.nameBox)
    GW.HandleNextPrevButton(row.upButton, "up")
    GW.HandleNextPrevButton(row.downButton, "down")
    row.deleteButton:GwSkinButton(true)
    row.deleteButton:SetSize(18, 18)
    row.deleteButton:GetDisabledTexture():SetAlpha(0.4)
end

local function SkinBankTab(tab)
    _G[tab:GetName() .. "Bg"]:SetColorTexture(GW.Colors.SkinColors.ListStripe:GetRGBA())
    GW.HandleIcon(tab.owned.tabIcon, true, GW.BackdropTemplates.DefaultWithSmallBorder)
    tab.owned.viewCB:GwSkinCheckButton(false, 15, true)
    tab.owned.depositCB:GwSkinCheckButton(false, 15, true)
    -- blizzard greys out a locked field before we skin it
    local r, g, b = tab.owned.editBox:GetTextColor()
    GW.SkinEditBox(tab.owned.editBox, {compact = true})
    tab.owned.editBox:SetTextColor(r, g, b)
    tab.buy.button:GwSkinButton(false, true)
end

local function SkinDiscordPage(page)
    page.button:GwSkinButton(false, true)
    if page.SeparateStream then
        page.SeparateStream.Button:GwSkinCheckButton(false, 15, true)
    end
end

local function SkinOnce(frame, func)
    if frame and not frame.gwSkinned then
        frame.gwSkinned = true
        func(frame)
    end
end

-- blizzard creates these on demand
local function SkinCreatedParts()
    for i = 1, MAX_GUILDRANKS do
        SkinOnce(_G["GuildControlUIRankOrderFrameRank" .. i], SkinRankRow)
    end
    for i = 1, MAX_GUILDBANK_TABS do
        SkinOnce(_G["GuildControlBankTab" .. i], SkinBankTab)
    end
    SkinOnce(_G.DiscordLinkFrame, SkinDiscordPage)
    SkinOnce(_G.DiscordUnlinkFrame, SkinDiscordPage)
end

local function SkinDropdown(dropdown)
    for _, region in ipairs({dropdown:GetRegions()}) do
        if region:IsObjectType("FontString") then
            SetLightHeader(region)
        end
    end
    dropdown:GwHandleDropDownBox(nil, true, nil, dropdown:GetWidth())
end

local function SkinGuildControl()
    local frame = GuildControlUI
    local ranks, bank, discord = frame.rankPermFrame, frame.bankTabFrame, frame.discordFrame

    frame:GwStripTextures()
    GuildControlUIHbar:GwStripTextures()
    GW.SkinSmallWindow(frame, GuildControlUITitle, WINDOW_ICON, GuildControlUICloseButton)
    AddDetails(frame, RANK_CONTENT_TOP, 0)

    -- the pages hang off this strip, the dropdown moves from the title below our header
    GuildControlUITopBg:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -12, RANK_CONTENT_TOP)
    frame:SetHeight(456)
    SkinDropdown(frame.dropdown)
    frame.dropdown:ClearAllPoints()
    frame.dropdown:SetPoint("TOP", 0, -36)

    frame.orderFrame.newButton:GwSkinButton(false, true)
    frame.orderFrame.dupButton:GwSkinButton(false, true)

    SkinDropdown(ranks.dropdown)
    for _, key in ipairs({"OfficerBg", "RosterBg", "BankBg"}) do
        _G["GuildControlUIRankSettingsFrame" .. key]:SetColorTexture(GW.Colors.SkinColors.ListStripe:GetRGBA())
    end
    for _, child in ipairs({ranks:GetChildren()}) do
        if child:IsObjectType("CheckButton") then
            child:GwSkinCheckButton(false, 15, true)
        end
    end
    SetLightHeader(GuildControlUIRankSettingsFrameBankLabel)
    ranks.goldBox:SetHeight(18)
    GW.SkinEditBox(ranks.goldBox, {compact = true})

    SkinDropdown(bank.dropdown)
    bank.inset:GwStripTextures()
    GW.SkinSlimScrollFrame(bank.inset.scrollFrame)

    if discord then
        SkinDropdown(discord.serverDropdown)
        SkinDropdown(discord.channelDropdown)
        discord.channelButton:GwSkinButton(false, true)
        discord:HookScript("OnEvent", SkinCreatedParts)
        hooksecurefunc("GuildControlUI_Discord_Update", SkinCreatedParts)
    end
    hooksecurefunc("GuildControlUI_RankOrder_Update", SkinCreatedParts)
    hooksecurefunc("GuildControlUI_BankTabPermissions_Update", SkinCreatedParts)
    -- the first page keeps its update function from before our hooks
    frame:HookScript("OnEvent", SkinCreatedParts)
    SkinCreatedParts()
end

function GW.LoadGuildWindowsSkin()
    if not GW.settings.skins.guildWindows.enabled then return end

    SkinRegistrar()
    SkinPetition()
    SkinTabard()
    GW.RegisterLoadHook(SkinGuildControl, "Blizzard_GuildControlUI", GuildControlUI)
end
