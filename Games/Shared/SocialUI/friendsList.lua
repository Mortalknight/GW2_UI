---@class GW2
local GW = select(2, ...)

-- the client data, icons and colors of the friends come from Social/friendsList.lua

-- Collapsible list headers (SocialUIScrollableHeaderTemplate) in the currency frame look:
-- pill texture removed, GW backdrop + separator, arrow instead of plus/minus
local function UpdateHeaderCollapseIcon(collapseButton)
    collapseButton.Icon:SetTexture("Interface/AddOns/GW2_UI/Textures/uistuff/arrowdown_down.png")
    collapseButton.Icon:SetSize(16, 16)
    collapseButton.Icon:SetRotation(collapseButton.collapsed and 1.570796325 or 0)

    local highlight = collapseButton:GetHighlightTexture()
    if highlight then
        highlight:SetTexture("Interface/AddOns/GW2_UI/Textures/uistuff/arrowdown_down.png")
        highlight:SetRotation(collapseButton.collapsed and 1.570796325 or 0)
    end
end

local function HandleActionButton(button)
    if not button or button.gwSkinned then return end

    button:GwCreateBackdrop(GW.BackdropTemplates.Default, true)

    if button.NormalTexture then button.NormalTexture:SetAlpha(0) end
    if button.PushedTexture then button.PushedTexture:SetAlpha(0) end
    if button.HighlightTexture then
        button.HighlightTexture:SetColorTexture(1, 1, 1, 0.25)
        button.HighlightTexture:SetAllPoints()
    end

    button.gwSkinned = true
end

local function HandleSocialCard(card)
    if not card or card.gwSkinned then return end
    card.gwSkinned = true

    card:GwStripTextures()
    -- the hover kit used to come from HandleItemListScrollBoxHover, which now skips rows marked as skinned
    GW.AddListItemChildHoverTexture(card, true)

    if card.CollapseButton then
        hooksecurefunc(card.CollapseButton, "UpdateCollapsedState", UpdateHeaderCollapseIcon)
        UpdateHeaderCollapseIcon(card.CollapseButton)
    end

    if card.ButtonText then
        card.gwBackground = card:CreateTexture(nil, "BACKGROUND")
        card.gwBackground:SetTexture("Interface/AddOns/GW2_UI/textures/bag/bag-sep.png")
        card.gwBackground:SetAllPoints(card)

        card.ButtonText:GwSetFontTemplate(DAMAGE_TEXT_FONT, GW.Enum.TextSizeType.Header)
        card.ButtonText:GwLockTextColor(1, 1, 1)
        -- the button sets its own fonts on hover
        local fontObject = card.ButtonText:GetFontObject()
        card:SetNormalFontObject(fontObject)
        card:SetHighlightFontObject(fontObject)
        return
    end

    if not card.Background and not card.PartyButton and not card.AcceptButton then
        return
    end

    if card.SetSelected then
        hooksecurefunc(card, "SetSelected", function(c, selected)
            if c.gwSelected then
                c.gwSelected:SetShown(selected)
            end
        end)
    end

    if card.Selected then
        -- color is owned by the hover kit (HandleItemListScrollBoxHover recolors
        -- Selected on every scroll update) — only pull the texture inside the card
        card.Selected:GwSetInside(card, 2, 2)
    end

    HandleActionButton(card.PartyButton)
    HandleActionButton(card.RAFSummonButton)

    -- back from the party button onto the card its tooltip comes again, the card gets no new OnEnter there
    if card.PartyButton then
        card.PartyButton:HookScript("OnLeave", function()
            local onEnter = card:GetScript("OnEnter")
            if onEnter and card:IsVisible() and card:IsMouseOver() then
                onEnter(card)
            end
        end)
    end

    if card.AcceptButton then
        card.AcceptButton:GwSkinButton(false, true)
    end

    if card.DeclineButton then
        card.DeclineButton:GwSkinButton(false, true)
        card.DeclineButton:GwSkinNegativeButton()
    end
end

local function HandleInitializedCard(card)
    HandleSocialCard(card)

    -- Blizzards InitializeBackground writes its card atlas on every element
    -- assignment, reset it to the GW zebra texture
    if card.gwSkinned and card.Background and not card.ButtonText then
        card.Background:SetTexture("Interface/AddOns/GW2_UI/textures/character/menu-bg.png")
    end
end

-- Shared base structure of all SocialUI tabs (SocialUIContactsFrameTemplate):
-- FilterBar (SearchBar + filter dropdown), ScrollBox/ScrollBar and ActionButton
-- cardContentHandler (optional): runs per card after every element initialization —
-- used by the list specific content passes (friends, recent allies) that rebuild
-- the Blizzard texts in the GW look
local function SkinSocialContactsView(view, cardContentHandler)
    if not view or view.gwContactsViewSkinned then return end
    view.gwContactsViewSkinned = true

    local FilterBar = view.FilterBar
    if FilterBar then
        if FilterBar.SearchBar then
            GW.SkinEditBox(FilterBar.SearchBar, {search = true})
            FilterBar.SearchBar:SetHeight(28)
        end
        if FilterBar.SearchFilterDropdown then
            FilterBar.SearchFilterDropdown:GwHandleDropDownBox()
            FilterBar.SearchFilterDropdown.Background:SetAlpha(0)
            FilterBar.SearchFilterDropdown:SetHeight(28)
        end
    end

    if view.ActionButton then
        view.ActionButton:GwSkinButton(false, true)
    end

    if view.ScrollBar then
        GW.HandleTrimScrollBar(view.ScrollBar)
        GW.HandleScrollControls(view)
    end
    if view.ScrollBox then
        view.ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, card)
            HandleInitializedCard(card)
            if cardContentHandler and card.elementData then
                cardContentHandler(card)
            end
        end, view)
        view.ScrollBox:ForEachFrame(function(card)
            HandleInitializedCard(card)
            if cardContentHandler and card.elementData then
                cardContentHandler(card)
            end
        end)

        view.ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnUpdate, function()
            GW.HandleItemListScrollBoxHover(view.ScrollBox)
        end, view)
        GW.HandleItemListScrollBoxHover(view.ScrollBox)
    end
end
GW.SkinSocialContactsView = SkinSocialContactsView

-- Content pass for the friends list cards (FriendsListSocialCardTemplate): Blizzard
-- bakes its colors into the display strings on EVERY refresh (WrapTextInColorCode in
-- FriendsListUtil), so this has to run after each ScrollBox update and rebuild the
-- texts and icons in the GW look. All data sits on card.elementData.accountInfo
-- (same shape as C_BattleNet.GetFriendAccountInfo).
local function UpdateFriendCardContent(card)
    local accountInfo = card.elementData and card.elementData.accountInfo
    if not accountInfo then return end
    -- invite cards use a different sub-template without the content regions but may
    -- still carry accountInfo — only restyle full friend cards
    if not card.PresenceHolder or not card.Name then return end
    local gameAccountInfo = accountInfo.gameAccountInfo or {}

    if not card.gwContentSkinned then
        card.gwContentSkinned = true
        card.FriendName:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
        card.Name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, nil, -1)
        card.Level:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, nil, -1)
        card.Class:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, nil, -1)
        card.Location:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, nil, -1)
    end

    -- status: GW square icons instead of the atlas dots
    local status
    if gameAccountInfo.isOnline then
        if accountInfo.isAFK or gameAccountInfo.isGameAFK then
            status = "AFK"
        elseif accountInfo.isDND or gameAccountInfo.isGameBusy then
            status = "DND"
        else
            status = "Online"
        end
    else
        status = "Offline"
    end
    card.PresenceHolder.PresenceIcon:SetTexture(GW.friendsList.statusIcons.square[status])
    card.PresenceHolder.PresenceIcon:SetTexCoord(0, 1, 0, 1)

    -- account name in the color of the game the friend is playing

    local gameName = gameAccountInfo.clientProgram and GW.friendsList.projectCodes[strupper(gameAccountInfo.clientProgram)]
    local clientColor = gameName and GW.friendsList.clientData[gameName] and GW.friendsList.clientData[gameName].color
    local accountName = accountInfo.accountName
    if accountName and accountName ~= "" and clientColor and gameAccountInfo.isOnline then
        card.FriendName:SetText(GW.StringWithRGB(accountName, clientColor))
    end

    if gameAccountInfo.characterName then
        local isOnline = gameAccountInfo.isOnline
        local classToken = gameAccountInfo.classFilename
        if not classToken or classToken == "" then
            classToken = GW.UnlocalizedClassName(gameAccountInfo.className)
        end
        local classColor = isOnline and classToken and GW.GWGetClassColor(classToken, true, true)
            or isOnline and GW.Colors.FallbackWhite or DARKGRAY_COLOR

        local row = GW.StringWithRGB(FriendsListUtil.GetFormattedCharacterName(accountInfo), classColor)
        local isWoW = not gameAccountInfo.clientProgram or gameName == "World of Warcraft"
        if isOnline and isWoW and RAID_CLASS_COLORS[classToken] then
            row = GW.GetClassIconStringWithStyle(strlower(classToken)) .. " " .. row
        end
        local level = tonumber(gameAccountInfo.characterLevel)
        if level and level > 0 then
            row = row .. GW.friendsList.delimiter .. GW.StringWithRGB(tostring(level), isOnline and GetQuestDifficultyColor(level) or DARKGRAY_COLOR)
        end
        if gameAccountInfo.className and gameAccountInfo.className ~= "" then
            row = row .. GW.friendsList.delimiter .. GW.StringWithRGB(gameAccountInfo.className, classColor)
        end

        card.Name:SetText(row)
        card.Name:SetPoint("RIGHT", card.TextHolder, "RIGHT")
        card.Level:SetText("")
        card.Class:SetText("")
    end

    if gameAccountInfo.isOnline then
        -- strip hex color codes AND the newer named-color tags ("|cnCOLOR_NAME:")
        local plain = gsub(gsub(gsub(card.Location:GetText() or "", "|c%x%x%x%x%x%x%x%x", ""), "|cn[^:]+:", ""), "|r", "")
        card.Location:SetText(GW.StringWithRGB(plain, { r = 1, g = 1, b = 1 }))
    end

    local iconHolder = card.GameIconHolder
    if iconHolder and iconHolder:IsShown() and iconHolder.Icon then
        local texture
        local wowID = gameAccountInfo.wowProjectID
        if gameName == "World of Warcraft" and wowID then
            if GW.friendsList.expansionData[wowID] then
                texture = GW.friendsList.expansionData[wowID].icon
            end
            if wowID == WOW_PROJECT_MAINLINE and gameAccountInfo.timerunningSeasonID and GW.friendsList.timerunningSeasonIcon[gameAccountInfo.timerunningSeasonID] then
                texture = GW.friendsList.timerunningSeasonIcon[gameAccountInfo.timerunningSeasonID]
            end
            if not texture and gameAccountInfo.factionName and GW.friendsList.factionIcons[gameAccountInfo.factionName] then
                texture = GW.friendsList.factionIcons[gameAccountInfo.factionName]
            end
        end

        if texture then
            iconHolder.Icon:SetTexture(texture)
            iconHolder.Icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
            iconHolder.Icon:SetAlpha(1)
        else
            iconHolder.Icon:SetTexCoord(0, 1, 0, 1)
        end
    end
end

function GW.SkinSocialUIFriendList()
    local FriendsList = SocialUIFrame.FriendsList
    local BattleNetBar = SocialUIFrame.BattleNetBar
    local BNetBar = BattleNetBar.ControlsContainer

    BNetBar.BattleNetBackground:SetAlpha(0)
    BattleNetBar.Background:SetAlpha(0)

    BattleNetBar:ClearAllPoints()
    BattleNetBar:SetPoint("TOPLEFT", SocialUIFrame.gwHeader, "BOTTOMLEFT", 0, 0)
    BattleNetBar:SetPoint("TOPRIGHT", SocialUIFrame.gwHeader, "BOTTOMRIGHT", 0, 0)

    BNetBar.OnlineStatusDropdown:GwHandleDropDownBox()
    BNetBar.OnlineStatusDropdown:SetSize(55, 24)
    BNetBar.OnlineStatusDropdown:ClearAllPoints()
    BNetBar.OnlineStatusDropdown:SetPoint("LEFT", BNetBar, "LEFT", 10, 0)
    BNetBar.OnlineStatusDropdown.Background:SetAlpha(0)

    -- small square icon button on the right, the menu icon is kept
    BNetBar.BattleNetMenuButton:GwSkinButton(false, nil, nil, nil, nil, true)
    BNetBar.BattleNetMenuButton:SetSize(24, 24)
    BNetBar.BattleNetMenuButton:ClearAllPoints()
    BNetBar.BattleNetMenuButton:SetPoint("RIGHT", BNetBar, "RIGHT", -10, 0)
    BNetBar.BattleNetMenuButton:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithSmallBorder, true)
    BNetBar.BattleNetMenuButton.Icon:SetDesaturated(true)
    BNetBar.BattleNetMenuButton.Icon:SetVertexColor(1, 1, 1)
    BNetBar.BattleNetMenuButton.Icon:SetSize(14, 14)

    BNetBar.PersonalBattleTagDisplay:ClearAllPoints()
    BNetBar.PersonalBattleTagDisplay:SetPoint("LEFT", BNetBar.OnlineStatusDropdown, "RIGHT", 5, 0)
    BNetBar.PersonalBattleTagDisplay:SetPoint("RIGHT", BNetBar.BattleNetMenuButton, "LEFT", -5, 0)
    BNetBar.PersonalBattleTagDisplay:SetHeight(24)

    SkinSocialContactsView(FriendsList, UpdateFriendCardContent)

    --View Friends BN Frame
    local button = CreateFrame("Button", nil, BNetBar.PersonalBattleTagDisplay, "GwStandardButton")
    button:SetAllPoints()
    button:GwCreateBackdrop(nil, true)
    button:GetNormalTexture():SetVertexColor(FRIENDS_BNET_BACKGROUND_COLOR.r, FRIENDS_BNET_BACKGROUND_COLOR.g, FRIENDS_BNET_BACKGROUND_COLOR.b, 0.5)

    button.hover.r = FRIENDS_BNET_BACKGROUND_COLOR.r
    button.hover.g = FRIENDS_BNET_BACKGROUND_COLOR.g
    button.hover.b = FRIENDS_BNET_BACKGROUND_COLOR.b

    BNetBar.PersonalBattleTagDisplay.DisplayText:SetParent(button)
    BNetBar.PersonalBattleTagDisplay.DisplayText:SetDrawLayer("OVERLAY", 7)
    if BNetBar.PersonalBattleTagDisplay.CopyBattleTagToClipboardButton then
        BNetBar.PersonalBattleTagDisplay.CopyBattleTagToClipboardButton:SetFrameLevel(button:GetFrameLevel() + 1)
    end
    if BNetBar.PersonalBattleTagDisplay.BattleNetUnavailableNoticeButton then
        BNetBar.PersonalBattleTagDisplay.BattleNetUnavailableNoticeButton:SetFrameLevel(button:GetFrameLevel() + 1)
    end

    FriendsFriendsFrame.ScrollFrameBorder:Hide()
    FriendsFriendsFrame.SendRequestButton:GwSkinButton(false, true)
    FriendsFriendsFrame.CloseButton:GwSkinButton(false, true)

    -- removed with 12.2
    local broadcastFrame = SocialUIFrame.BattleNetBroadcastFrame
    if broadcastFrame then
        button:SetScript("OnClick", function() BNetBar.BattleNetMenuButton:SocialUIRequestToggleSideWindow(SocialUISideWindowType.BattleNetBroadcastFrame) end)
        broadcastFrame:GwStripTextures()
        broadcastFrame:GwCreateBackdrop(GW.BackdropTemplates.Default)
        broadcastFrame:ClearAllPoints()
        broadcastFrame:SetPoint("TOPLEFT", SocialUIFrame.gwHeader, "BOTTOMRIGHT", 45, 1)
        broadcastFrame.EditBox:GwStripTextures()
        GW.SkinEditBox(broadcastFrame.EditBox)
        broadcastFrame.UpdateButton:GwSkinButton(false, true)
        broadcastFrame.CancelButton:GwSkinButton(false, true)
        broadcastFrame.CancelButton:GwSkinNegativeButton()
    end

    GW.SkinAddFriendFrame()
end
