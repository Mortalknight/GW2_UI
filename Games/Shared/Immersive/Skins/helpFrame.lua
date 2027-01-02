---@class GW2
local GW = select(2, ...)

local function LoadHelperFrameSkin()
    if not GW.settings.skins.helpFrame.enabled then return end

    HelpFrame:GwStripTextures()
    GW.HandlePortraitFrameArt(HelpFrame)
    GW.SkinSmallWindow(HelpFrame, HelpFrameTitleText, "Interface/AddOns/GW2_UI/textures/character/questlog-window-icon.png", HelpFrame.CloseButton)

    HelpBrowser.BrowserInset:Hide()
    HelpBrowser:SetPoint("TOPLEFT", 6, -36)
    HelpBrowser:SetPoint("BOTTOMRIGHT", -6, 6)
end
GW.LoadHelperFrameSkin = LoadHelperFrameSkin
