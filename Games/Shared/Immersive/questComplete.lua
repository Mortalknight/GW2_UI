---@class GW2
local GW = select(2, ...)

local HOLD_TIME = 4

local EVENTS = {"QUEST_COMPLETE", "QUEST_TURNED_IN"}

local banner, showTimer, shownQuest
local turnIn = {}

local function AddItem(details, rewardType, index)
    local name, icon, count, quality = GetQuestItemInfo(rewardType, index)
    if not name or name == "" then return end
    local color = ITEM_QUALITY_COLORS[quality] or ITEM_QUALITY_COLORS[Enum.ItemQuality.Common]
    local text = CreateTextureMarkup(icon, 64, 64, 20, 20, 0.08, 0.92, 0.08, 0.92) .. " " .. color.color:WrapTextInColorCode(name)
    tinsert(details, count > 1 and text .. " x" .. count or text)
end

-- the rewards are only known while the quest window is open, the event follows once the server accepted it
local function RememberTurnIn(choice)
    local items = {}
    for index = 1, GetNumQuestRewards() do
        AddItem(items, "reward", index)
    end
    if choice and choice > 0 then
        AddItem(items, "choice", choice)
    end
    turnIn = {questID = GetQuestID(), title = GetTitleText(), items = items}
end

local function ShowBanner(isPreview)
    local xp, money = shownQuest.xp, shownQuest.money
    local details = {}
    if xp > 0 then
        tinsert(details, GW.Colors.StatusBarColors.Xp:WrapTextInColorCode(XP_GAIN:format(GW.CommaValue(xp))))
    end
    if money > 0 then
        tinsert(details, GW.FormatMoneyForChat(money, true))
    end
    tAppendAll(details, shownQuest.items)

    banner.title:SetText(shownQuest.title)
    banner.details:SetText(table.concat(details, "  ·  "))
    -- above the settings window
    banner:SetFrameStrata(isPreview and "DIALOG" or "LOW")
    banner:Show()
    banner.animation:Stop()
    banner.animation:Play()
end

local function CancelShow()
    if showTimer then
        showTimer:Cancel()
    end
end

local function ShowTurnIn()
    CancelShow()
    banner:Hide()
    if GW.IsToasting() or GwZoneBanner and GwZoneBanner:IsShown() or GwImmersiveQuestFrame and GwImmersiveQuestFrame:IsShown() then
        showTimer = C_Timer.NewTimer(1, ShowTurnIn)
    else
        ShowBanner()
    end
end

local function OnEvent(_, event, questID, xp, money)
    if event == "QUEST_COMPLETE" then
        -- other addons can turn in past our hook or already did
        if turnIn.questID ~= GetQuestID() then
            RememberTurnIn()
        end
        return
    end
    if questID ~= turnIn.questID then return end
    shownQuest = turnIn
    shownQuest.xp, shownQuest.money = xp, money
    CancelShow()
    -- a level up from the quest follows shortly after the event and goes first
    showTimer = C_Timer.NewTimer(0.5, ShowTurnIn)
end

local function CreateQuestCompleteBanner()
    banner = GW.CreateBanner("GwQuestCompleteBanner")
    banner:SetScript("OnEvent", OnEvent)
    banner.fadeOut:SetStartDelay(HOLD_TIME)
    banner.title:SetTextScale(0.7)
    banner.title:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
    banner.details:SetWidth(600)

    banner.header = banner:CreateFontString(nil, "OVERLAY")
    banner.header:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Header, "SHADOW")
    banner.header:SetTextColor(GW.Colors.SkinColors.QuestGold:GetRGB())
    banner.header:SetPoint("BOTTOM", banner.title, "TOP", 0, 4)
    banner.header:SetText(QUEST_COMPLETE)

    GW.RegisterMovableFrame(banner, QUEST_COMPLETE, "questComplete", nil, nil, {GW.MoverOption.Scale})
    banner:ClearAllPoints()
    banner:SetPoint("CENTER", banner.gwMover)

    hooksecurefunc("GetQuestReward", RememberTurnIn)
    if GwImmersiveQuestFrame then
        -- the next quest would cover the banner
        GwImmersiveQuestFrame:HookScript("OnShow", function()
            if banner:IsShown() then
                ShowTurnIn()
            end
        end)
    end
end

function GW.UpdateQuestCompleteBanner()
    local enabled = GW.settings.questComplete.enabled
    if not banner then
        if not enabled then return end
        CreateQuestCompleteBanner()
    end

    GW.ToggleMover(banner.gwMover, enabled)
    if enabled then
        FrameUtil.RegisterFrameForEvents(banner, EVENTS)
    else
        banner:UnregisterAllEvents()
        CancelShow()
        banner:Hide()
    end
end

function GW.PreviewQuestCompleteBanner()
    if not banner then
        CreateQuestCompleteBanner()
        GW.ToggleMover(banner.gwMover, false)
    end
    shownQuest = {title = GetZoneText(), xp = 2450, money = 3550, items = {}}
    ShowBanner(true)
end
