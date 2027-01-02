---@class GW2
local GW = select(2, ...)

local function SkinSocket(socket)
    -- the frame stays, it carries the color name for the colorblind mode
    socket.BracketFrame.ClosedBracket:SetAlpha(0)
    socket.BracketFrame.OpenBracket:SetAlpha(0)
    socket.Icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    GW.HandleItemButtonCrop(socket)
    for _, region in ipairs({socket:GetRegions()}) do
        local layer = region:GetDrawLayer()
        if layer == "BACKGROUND" or layer == "BORDER" and region ~= socket.Background then
            region:SetAlpha(0)
        end
    end
end

local function MakeMovable(frame)
    local header = frame.gwHeader
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    header:EnableMouse(true)
    header:SetHitRectInsets(0, 35, 0, 0) -- the close button
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() frame:StartMoving() end)
    header:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
end

local function ApplySocketUISkin()
    if not GW.settings.skins.socket.enabled then return end

    local frame = ItemSocketingFrame
    local title
    for _, region in ipairs({frame:GetRegions()}) do
        if region:IsObjectType("FontString") and region:GetText() == ITEM_SOCKETING then
            title = region
        end
    end

    frame:SetFrameStrata("DIALOG")
    frame:GwStripTextures()
    GW.HandlePortraitFrameArt(frame)
    frame.Inset:Hide()
    GW.SkinSmallWindow(frame, title, "Interface/AddOns/GW2_UI/textures/character/questlog-window-icon.png", frame.CloseButton)
    MakeMovable(frame)

    ItemSocketingDescription:DisableDrawLayer("BORDER")
    ItemSocketingDescription:DisableDrawLayer("BACKGROUND")
    ItemSocketingScrollFrame:GwStripTextures()
    ItemSocketingScrollFrame:SetPoint("TOPLEFT", 22, -44)
    ItemSocketingScrollFrame:SetHeight(288)
    GW.AddDetailsBackground(ItemSocketingScrollFrame)
    GW.HandleTrimScrollBar(ItemSocketingScrollFrame.ScrollBar)
    GW.HandleScrollControls(ItemSocketingScrollFrame)

    for _, socket in ipairs(frame.SocketingContainer.SocketFrames) do
        SkinSocket(socket)
    end
    frame.SocketingContainer.ApplySocketsButton:GwSkinButton(false, true)
end

local function LoadSocketUISkin()
    GW.RegisterLoadHook(ApplySocketUISkin, "Blizzard_ItemSocketingUI", ItemSocketingFrame)
end
GW.LoadSocketUISkin = LoadSocketUISkin
