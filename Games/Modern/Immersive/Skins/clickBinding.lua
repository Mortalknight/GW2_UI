---@class GW2
local GW = select(2, ...)

local TEXTURES = "Interface/AddOns/GW2_UI/textures/character/"
local EMPTY_SLOT = "Interface/AddOns/GW2_UI/textures/uistuff/spelliconempty.png"

local function AddIconBorder(icon)
    icon:GwCreateBackdrop(GW.BackdropTemplates.ColorableBorderOnly, true)
    icon.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors.IconBorder:GetRGB())
end

local function UpdateRowIcon(row, elementData)
    if elementData.bindingInfo then
        row.Icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    else
        row.Icon:SetTexture(EMPTY_SLOT)
        row.Icon:SetTexCoord(0, 1, 0, 1)
    end
end

local function SkinRow(row, elementData)
    if row.gwSkinned then return end
    row.gwSkinned = true
    row.Name:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Normal)
    if not row.Icon then
        row.Name:SetTextColor(GW.Colors.TextColors.LightHeader:GetRGB())
        return
    end

    GW.AddListItemChildHoverTexture(row, true)
    row.FrameHighlight:SetAlpha(0)
    row.EmptySlotIconHighlight:SetAlpha(0)
    row.Name:SetTextColor(GW.Colors.FallbackWhite:GetRGB())
    row.BindingText:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    row.BindingText:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    row.Icon:SetPoint("LEFT", 6, 0)
    row.Icon:SetSize(32, 32)
    AddIconBorder(row.Icon)
    UpdateRowIcon(row, elementData)
    hooksecurefunc(row, "Init", UpdateRowIcon)
    row.DeleteButton:GwSkinButton(true)
    row.DeleteButton:SetSize(20, 20)
    row.DeleteButton:SetPoint("CENTER", row, "RIGHT", -18, 0)
end

local function SetSelectedState(portrait, isSelected)
    portrait.Portrait:SetDesaturated(not isSelected)
    portrait.Portrait.backdrop:SetBackdropBorderColor(GW.Colors.SkinColors[isSelected and "CreamBorder" or "IconBorder"]:GetRGB())
end

local function SkinPortrait(portrait, icon)
    portrait:SetSize(28, 28)
    portrait.Portrait:SetTexture(icon)
    portrait.Portrait:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    AddIconBorder(portrait.Portrait)
    portrait.Highlight:SetColorTexture(GW.Colors.SkinColors.HighlightWhite:GetRGBA())
    portrait.Highlight:SetAllPoints(portrait.Portrait)
    portrait.Frame:SetAlpha(0)
    portrait.UnselectedFrame:SetAlpha(0)
    SetSelectedState(portrait, false)
    hooksecurefunc(portrait, "SetSelectedState", SetSelectedState)
end

-- blizzard only gets there by minimizing the window, addons like DeModal turn that off
local function ShowSpellBook(_, frame)
    if frame == PlayerSpellsFrame and not frame:IsFrameTabActive(PlayerSpellsUtil.FrameTabs.SpellBook) then
        frame:TrySetTab(PlayerSpellsUtil.FrameTabs.SpellBook)
    end
end

local function ApplyClickBindingSkin()
    local frame = ClickBindingFrame
    GW.HandlePortraitFrameArt(frame)
    GW.SkinSmallWindow(frame, frame.TitleContainer.TitleText, TEXTURES .. "spellbook-window-icon.png", frame.CloseButton)
    frame.ScrollBoxBackground.NineSlice:Hide()
    frame.ScrollBoxBackground:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 10, 535)
    GW.AddDetailsBackground(frame.ScrollBoxBackground)

    GW.HandleTrimScrollBar(frame.ScrollBar)
    GW.HandleScrollControls(frame)
    hooksecurefunc(frame.ScrollBox, "Update", function(scrollBox) scrollBox:ForEachFrame(SkinRow) end)

    for _, button in ipairs({frame.SaveButton, frame.AddBindingButton, frame.ResetButton}) do
        button:GwSkinButton(false, true)
    end
    frame.SaveButton:SetPoint("BOTTOMRIGHT", -10, 12)
    frame.AddBindingButton:SetPoint("RIGHT", frame.SaveButton, "LEFT", -5, 0)
    frame.ResetButton:SetPoint("BOTTOMLEFT", 10, 12)

    frame.EnableMouseoverCastCheckbox:GwSkinCheckButton(false, 20)
    frame.EnableMouseoverCastCheckbox:SetPoint("TOPLEFT", 10, -38)
    frame.EnableMouseoverCastCheckbox.Label:SetPoint("LEFT", frame.EnableMouseoverCastCheckbox, "RIGHT", 6, 0)
    frame.MouseoverCastKeyDropdown:GwHandleDropDownBox()
    frame.MouseoverCastKeyDropdown:SetPoint("TOPLEFT", frame.EnableMouseoverCastCheckbox, "BOTTOMLEFT", -3, -20)
    frame.MouseoverCastKeyDropdown.Label:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small)
    frame.MouseoverCastKeyDropdown.Label:SetTextColor(GW.Colors.SkinColors.SubText:GetRGB())
    SkinPortrait(frame.PlayerSpellsPortrait, "Interface/Icons/INV_Misc_Book_09")
    SkinPortrait(frame.MacrosPortrait, "Interface/Icons/INV_Misc_Note_01")
    frame.PlayerSpellsPortrait.GetTooltipText = function() return SPELLBOOK end
    frame.PlayerSpellsPortrait:SetPoint("TOPRIGHT", -12, -34)
    frame.MacrosPortrait:SetPoint("RIGHT", frame.PlayerSpellsPortrait, "LEFT", -10, 0)
    hooksecurefunc(frame, "SetFocusedFrame", ShowSpellBook)

    GW.SkinHelpButton(frame.TutorialButton, 20)
    frame.TutorialButton:ClearAllPoints()
    frame.TutorialButton:SetPoint("RIGHT", frame.CloseButton, "LEFT", -6, 0)
    frame.TutorialButton:SetFrameLevel(frame.CloseButton:GetFrameLevel())

    local tutorial = frame.TutorialFrame
    GW.HandlePortraitFrameArt(tutorial)
    GW.SkinSmallWindow(tutorial, tutorial.TitleContainer.TitleText, TEXTURES .. "questlog-window-icon.png", tutorial.CloseButton)
    tutorial.Tutorial:SetDrawLayer("BORDER")
end

function GW.LoadClickBindingSkin()
    if not GW.settings.skins.clickBinding.enabled then return end
    GW.RegisterLoadHook(ApplyClickBindingSkin, "Blizzard_ClickBindingUI", ClickBindingFrame)
end
