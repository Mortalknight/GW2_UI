---@class GW2
local GW = select(2, ...)
local L = GW.L

local READY_CHECK_TEXTURE = "Interface/AddOns/GW2_UI/textures/party/readycheck.png"
local WINDOW_WIDTH = 360
local PROPOSAL_TIME = 40 -- the api does not tell it

local function StyleText(text, size, color)
    text:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType[size], "SHADOW")
    text:SetTextColor(color:GetRGB())
end

local function SkinPanel(frame, title)
    frame.Border:Hide()
    frame:GwCreateBackdrop(GW.BackdropTemplates.Default)
    GW.CreateReadyCheckPanel(frame, title)

    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface/AddOns/GW2_UI/textures/Groups/dungeon-window-icon.png")
    icon:SetSize(36, 36)
    icon:SetPoint("TOPLEFT", 16, -6)
end

local function SkinCloseButton(button)
    button:GwSkinButton(true)
    button:SetSize(20, 20)
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", -12, -14)
end

local function SkinAnswerButton(button, scheme, point, x)
    button:SetSize(136, 26)
    button:GwSkinButton(false, true)
    GW.StylePopupButton(button)
    GW.SetPopupButtonScheme(button, scheme)
    button:ClearAllPoints()
    button:SetPoint(point, x, 14)
end

local function CreateTimeBar(frame, y)
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetPoint("BOTTOMLEFT", 20, y)
    bar:SetPoint("BOTTOMRIGHT", -52, y)
    bar:SetHeight(6)
    bar:SetStatusBarTexture("Interface/AddOns/GW2_UI/textures/uistuff/gwstatusbar.png")
    bar:SetStatusBarColor(GW.Colors.SkinColors.TalentGold:GetRGB())
    bar:SetMinMaxValues(0, PROPOSAL_TIME)
    bar.endTime = 0
    frame.gwTimeBar = bar

    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(GW.Colors.SkinColors.TimerTrack:GetRGBA())

    local seconds = bar:CreateFontString(nil, "OVERLAY")
    StyleText(seconds, "Small", GW.Colors.TextColors.LightHeader)
    seconds:SetPoint("LEFT", bar, "RIGHT", 8, 0)

    bar:RegisterEvent("LFG_PROPOSAL_SHOW")
    bar:RegisterEvent("LFG_PROPOSAL_FAILED")
    bar:SetScript("OnEvent", function(self, event)
        self.endTime = event == "LFG_PROPOSAL_SHOW" and GetTime() + PROPOSAL_TIME or 0
    end)
    bar:SetScript("OnUpdate", function(self)
        local left = max(0, self.endTime - GetTime())
        self:SetAlpha(left > 0 and 1 or 0)
        self:SetValue(left)
        seconds:SetFormattedText(SECOND_ONELETTER_ABBR, ceil(left))
    end)
end

local function UseOwnRoleIcon(texture)
    hooksecurefunc(texture, "SetAtlas", function(_, atlas)
        for _, role in ipairs({"TANK", "HEALER", "DAMAGER"}) do
            if atlas == GetIconForRole(role, false) then
                texture:SetTexture(GW.nameRoleIconPure[role])
                texture:SetTexCoord(0, 1, 0, 1)
            end
        end
    end)
end

-------------------------------------------------------LFGDungeonReadyStatus-------------------------------------------------------
local function SkinStatusSlot(slot, states)
    slot.texture:ClearAllPoints()
    slot.texture:SetSize(36, 36)
    slot.texture:SetPoint("TOP", 0, -6)
    UseOwnRoleIcon(slot.texture)

    slot.statusIcon:SetSize(18, 18)
    slot.statusIcon:ClearAllPoints()
    slot.statusIcon:SetPoint("BOTTOMRIGHT", slot.texture, 6, -4)

    local card = slot:CreateTexture(nil, "BACKGROUND")
    card:SetPoint("TOPLEFT", 2, 0)
    card:SetPoint("BOTTOMRIGHT", -2, 0)
    card:SetColorTexture(GW.Colors.SkinColors.Chip:GetRGBA())

    local strip = slot:CreateTexture(nil, "BORDER")
    strip:SetPoint("BOTTOMLEFT", card)
    strip:SetPoint("BOTTOMRIGHT", card)
    strip:SetHeight(3)

    hooksecurefunc(slot.statusIcon, "SetAtlas", function(icon, atlas)
        local state = states[atlas]
        icon:SetTexture(READY_CHECK_TEXTURE)
        icon:SetTexCoord(0, 1, state.top, state.top + 0.25)
        strip:SetColorTexture(state.color:GetRGBA())
    end)
end

local function SkinLFGDungeonReadyStatus()
    local colors = GW.Colors.SkinColors
    local states = {
        [READY_CHECK_WAITING_ATLAS] = {top = 0, color = colors.StatusBarTrack},
        [READY_CHECK_NOT_READY_ATLAS] = {top = 0.25, color = colors.Negative},
        [READY_CHECK_READY_ATLAS] = {top = 0.5, color = colors.Positive},
    }

    SkinPanel(LFGDungeonReadyStatus, LFGDungeonReadyStatusLabel)
    LFGDungeonReadyStatusLabel:SetText(L["Waiting for the group"])
    LFGDungeonReadyStatus:SetSize(WINDOW_WIDTH, 174)
    SkinCloseButton(LFGDungeonReadyStatusCloseButton)
    CreateTimeBar(LFGDungeonReadyStatus, 13)

    for _, group in ipairs({LFGDungeonReadyStatusIndividual, LFGDungeonReadyStatusGrouped, LFGDungeonReadyStatusRoleless}) do
        group:ClearAllPoints()
        group:SetPoint("TOP", 0, -54)
    end
    for i = 1, NUM_LFD_MEMBERS do
        SkinStatusSlot(_G["LFGDungeonReadyStatusIndividualPlayer" .. i], states)
    end
    for _, role in ipairs({"Tank", "Healer", "Damager"}) do
        SkinStatusSlot(_G["LFGDungeonReadyStatusGrouped" .. role], states)
    end

    local count = LFGDungeonReadyStatus:CreateFontString(nil, "OVERLAY")
    StyleText(count, "Small", GW.Colors.TextColors.LightHeader)
    count:SetPoint("BOTTOM", 0, 27)

    hooksecurefunc("LFGDungeonReadyPopup_Update", function()
        local ready, members = 0, select(11, GetLFGProposal()) or 0
        for i = 1, members do
            if select(5, GetLFGProposalMember(i)) then
                ready = ready + 1
            end
        end
        count:SetFormattedText(L["%d of %d ready"], ready, members)
    end)
end

-------------------------------------------------------LFGDungeonReadyDialog-------------------------------------------------------
local function SkinReward(reward)
    if reward.gwSkinned then return end
    reward.gwSkinned = true

    if reward.CircleMask then
        reward.texture:RemoveMaskTexture(reward.CircleMask)
    end
    _G[reward:GetName() .. "Border"]:Hide()
    GW.HandleIcon(reward.texture, true, GW.BackdropTemplates.ColorableBorderOnly, true)
    reward.texture.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.IconBorder:GetRGB())
end

local function LayoutRewards()
    local rewardsFrame = LFGDungeonReadyDialogRewardsFrame
    rewardsFrame:ClearAllPoints()
    rewardsFrame:SetPoint("TOPRIGHT", LFGDungeonReadyDialog, -16, -152)

    local x = 0
    for i = #rewardsFrame.Rewards, 1, -1 do
        local reward = rewardsFrame.Rewards[i]
        if reward:IsShown() then
            SkinReward(reward)
            reward:ClearAllPoints()
            reward:SetPoint("BOTTOMRIGHT", x, 0)
            x = x - reward:GetWidth()
        end
    end
end

local function SkinLFGDungeonReadyDialog()
    local dialog = LFGDungeonReadyDialog
    local info, inProgress = dialog.instanceInfo, dialog.randomInProgress
    local textColors, skinColors = GW.Colors.TextColors, GW.Colors.SkinColors

    local title = dialog:CreateFontString(nil, "OVERLAY")
    SkinPanel(dialog, title)
    title:SetText(L["Group ready"])
    LFGDungeonReadyPopup:SetWidth(WINDOW_WIDTH)
    SkinCloseButton(LFGDungeonReadyDialogCloseButton)
    SkinAnswerButton(dialog.leaveButton, "cancel", "BOTTOMLEFT", 35)
    SkinAnswerButton(dialog.enterButton, "confirm", "BOTTOMRIGHT", -35)
    CreateTimeBar(dialog, 54)

    dialog.bottomArt:Hide()
    info.underline:SetTexture()
    inProgress:GwStripTextures()

    dialog.background:ClearAllPoints()
    dialog.background:SetPoint("TOPLEFT", 5, -45)
    dialog.background:SetPoint("TOPRIGHT", -5, -45)
    dialog.background:SetHeight(104)

    local strip = dialog:CreateTexture(nil, "ARTWORK")
    strip:SetPoint("BOTTOMLEFT", dialog.background)
    strip:SetPoint("BOTTOMRIGHT", dialog.background)
    strip:SetColorTexture(skinColors.AfkShade:GetRGBA())
    info:SetAllPoints(strip)
    inProgress:SetAllPoints(strip)

    for _, text in ipairs({dialog.label, info.name}) do
        text:ClearAllPoints()
        text:SetPoint("TOP", strip, 0, -6)
        text:SetWidth(WINDOW_WIDTH - 30)
        text:SetMaxLines(1)
    end
    for _, text in ipairs({info.statusText, LFGDungeonReadyDialogRandomInProgressFrameStatusText}) do
        StyleText(text, "Small", skinColors.SubText)
        text:ClearAllPoints()
        text:SetPoint("BOTTOM", strip, 0, 6)
    end

    LFGDungeonReadyDialogRoleIcon:SetSize(40, 40)
    LFGDungeonReadyDialogRoleIcon:ClearAllPoints()
    LFGDungeonReadyDialogRoleIcon:SetPoint("TOPLEFT", 20, -156)
    LFGDungeonReadyDialogRoleIconTexture:SetAllPoints()
    UseOwnRoleIcon(LFGDungeonReadyDialogRoleIconTexture)

    StyleText(LFGDungeonReadyDialogYourRoleDescription, "Small", skinColors.SubText)
    LFGDungeonReadyDialogYourRoleDescription:ClearAllPoints()
    LFGDungeonReadyDialogYourRoleDescription:SetPoint("TOPLEFT", LFGDungeonReadyDialogRoleIcon, "TOPRIGHT", 8, -3)
    StyleText(LFGDungeonReadyDialogRoleLabel, "Header", textColors.LightHeader)
    LFGDungeonReadyDialogRoleLabel:ClearAllPoints()
    LFGDungeonReadyDialogRoleLabel:SetPoint("TOPLEFT", LFGDungeonReadyDialogYourRoleDescription, "BOTTOMLEFT", 0, -3)

    LFGDungeonReadyDialogRewardsFrame:SetSize(72, 48)
    StyleText(LFGDungeonReadyDialogRewardsFrameLabel, "Small", skinColors.SubText)
    LFGDungeonReadyDialogRewardsFrameLabel:ClearAllPoints()
    LFGDungeonReadyDialogRewardsFrameLabel:SetPoint("TOPRIGHT", -4, 0)

    hooksecurefunc("LFGDungeonReadyPopup_Update", function()
        if not dialog:IsShown() then return end

        LFGDungeonReadyPopup:SetHeight(268)
        dialog.background:SetDrawLayer("BORDER")
        dialog.background:SetTexCoord(0, 1, 0.2, 0.8)

        -- blizzard names the dungeon only if it is not a random one
        dialog.label:SetShown(not info:IsShown())
        StyleText(dialog.label, "Normal", textColors.LightHeader)
        StyleText(info.name, "Normal", textColors.LightHeader)
        local hasSecondLine = inProgress:IsShown() or info:IsShown() and info.statusText:GetText()
        strip:SetHeight(hasSecondLine and 42 or 26)

        LayoutRewards()
    end)
end

local function SkinRoleField(button, x)
    button:SetFrameLevel(button:GetParent():GetFrameLevel() + 2)
    button:SetSize(100, 72)
    button:ClearAllPoints()
    button:SetPoint("TOP", x, -54)
    button:GwCreateBackdrop(GW.BackdropTemplates.DefaultWithColorableBorder)

    local icon = GW.nameRoleIconPure[button.role]
    button:SetNormalTexture(icon)
    button:SetDisabledTexture(icon)
    for _, texture in ipairs({button:GetNormalTexture(), button:GetDisabledTexture()}) do
        texture:SetTexCoord(0, 1, 0, 1)
        texture:ClearAllPoints()
        texture:SetSize(38, 38)
        texture:SetPoint("TOP", 0, -8)
    end
    button:GetDisabledTexture():SetAlpha(0.4)

    -- the field shows the choice itself, blizzards lock sits on the hidden check box
    button.checkButton:ClearAllPoints()
    button.checkButton:SetPoint("TOPLEFT", 6, -6)
    button.gwCheck = button:CreateTexture(nil, "OVERLAY")
    button.gwCheck:SetSize(18, 18)
    button.gwCheck:SetPoint("TOPLEFT", 5, -5)
    button.gwCheck:SetTexture(READY_CHECK_TEXTURE)
    button.gwCheck:SetTexCoord(0, 1, 0.5, 0.75)

    button.gwName = button:CreateFontString(nil, "OVERLAY")
    StyleText(button.gwName, "Small", GW.Colors.TextColors.LightHeader)
    button.gwName:SetPoint("BOTTOM", 0, 8)
    button.gwName:SetText(_G[button.role])
end

local function SkinRolePopup(popup, title)
    local name = popup:GetName()
    local colors = GW.Colors.SkinColors

    popup:SetWidth(WINDOW_WIDTH)
    SkinPanel(popup, title)
    SkinAnswerButton(_G[name .. "DeclineButton"], "cancel", "BOTTOMLEFT", 35)
    SkinAnswerButton(_G[name .. "AcceptButton"], "confirm", "BOTTOMRIGHT", -35)

    local buttons = {}
    for i, role in ipairs({"Tank", "Healer", "DPS"}) do
        buttons[i] = _G[name .. "RoleButton" .. role]
        SkinRoleField(buttons[i], (i - 2) * 108)
    end

    hooksecurefunc(name .. "_UpdateAcceptButton", function()
        for _, button in ipairs(buttons) do
            local checked = LFGRole_GetChecked(button)
            button.checkButton:SetAlpha(0)
            button.gwCheck:SetShown(checked)
            button.backdrop:SetBackdropBorderColor((checked and colors.TalentGold or colors.DisabledBorder):GetRGB())
            button.gwName:SetTextColor((button:IsEnabled() and GW.Colors.TextColors.LightHeader or colors.Disabled):GetRGB())
        end
    end)
end

-------------------------------------------------------LFDRoleCheckPopup-------------------------------------------------------
local function SkinLFDRoleCheckPopup()
    local popup, description = LFDRoleCheckPopup, LFDRoleCheckPopupDescription
    SkinRolePopup(popup, popup.Text)

    hooksecurefunc("LFDRoleCheckPopup_Update", function()
        popup.Text:SetText((CONFIRM_YOUR_ROLE:gsub("%s*:$", "")))
        description:ClearAllPoints()
        description:SetPoint("BOTTOM", 0, 55)
        popup:SetHeight(190 + description:GetHeight())
    end)
end

-------------------------------------------------------LFGInvitePopup-------------------------------------------------------
local function SkinLFGInvitePopup()
    local popup, text, warning = LFGInvitePopup, LFGInvitePopupText, LFGInvitePopup.QueueWarningText
    local title = popup:CreateFontString(nil, "OVERLAY")
    SkinRolePopup(popup, title)
    title:SetText(L["Group invitation"])

    StyleText(text, "Normal", GW.Colors.TextColors.LightHeader)
    text:SetSize(WINDOW_WIDTH - 40, 0)
    text:ClearAllPoints()
    text:SetPoint("TOP", 0, -135)
    StyleText(warning, "Small", GW.Colors.SkinColors.SubText)
    warning:SetWidth(WINDOW_WIDTH - 40)
    warning:ClearAllPoints()
    warning:SetPoint("TOP", text, "BOTTOM", 0, -8)

    hooksecurefunc("LFGInvitePopup_Update", function()
        popup:SetHeight(198 + text:GetStringHeight() + warning:GetStringHeight())
    end)
end

local function LoadLFGSkins()
    if not GW.settings.skins.lfgFrames.enabled then return end

    SkinLFGInvitePopup()
    if not LFGDungeonReadyPopup then return end -- forever has no dungeon finder
    SkinLFDRoleCheckPopup()
    SkinLFGDungeonReadyDialog()
    SkinLFGDungeonReadyStatus()
end
GW.LoadLFGSkins = LoadLFGSkins
