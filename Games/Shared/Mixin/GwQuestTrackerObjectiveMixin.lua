---@class GW2
local GW = select(2, ...)

GwQuestTrackerObjectiveMixin = {}

local START_PERCENTAGE_YELLOW = 0.66
local START_PERCENTAGE_RED = 0.33
local function GetTextColor(self, timeRemaining)
	local elapsed = self.duration - timeRemaining
	local percentageLeft = 1 - (elapsed / self.duration)
	if percentageLeft > START_PERCENTAGE_YELLOW then
		return 1, 1, 1
	elseif percentageLeft > START_PERCENTAGE_RED then -- Start fading to yellow by eliminating blue
		local blueOffset = (percentageLeft - START_PERCENTAGE_RED) / (START_PERCENTAGE_YELLOW - START_PERCENTAGE_RED)
		return 1, 1, blueOffset
	else
		local greenOffset = percentageLeft / START_PERCENTAGE_RED -- Fade to red by eliminating green
		return 1, greenOffset, 0
	end
end

local function TimerBarOnUpdate(self, elapsed)
    -- The clock text only has second resolution; updating ~10x/s instead of every frame keeps
    -- the bar smooth enough while skipping the per-frame SecondsToClock/SetText/SetTextColor work.
    self.gwTimerThrottle = (self.gwTimerThrottle or 0) + (elapsed or 0)
    if self.gwTimerThrottle < 0.1 then
        return
    end
    self.gwTimerThrottle = 0

    local timeNow = GetTime()
	local timeRemaining = self.duration - (timeNow - self.startTime)
    if timeRemaining < 0 then
		-- hold at 0 for a moment
		if timeRemaining > -1 then
			timeRemaining = 0
        else
            self.TimerBar:Hide()
            self:GetParent():GetParent():UpdateLayout()
            self:SetScript("OnUpdate", nil)
		end
	end
	self.TimerBar.Label:SetText(SecondsToClock(timeRemaining))
	local r, g, b = GetTextColor(self, timeRemaining)
	self.TimerBar.Label:SetTextColor(r, g, b)
	self.TimerBar.clock:SetVertexColor(r, g, b)
end

local function statusBarSetValue(self, v)
    local f = self:GetParent()
    if not f then
        return
    end
    local min, mx = f.StatusBar:GetMinMaxValues()

    local width = math.max(1, math.min(10, 10 * ((v / mx) / 0.1)))
    f.StatusBar.Spark:SetPoint("RIGHT", f.StatusBar, "LEFT", 280 * (v / mx), 0)
    f.StatusBar.Spark:SetWidth(width)
    if f.StatusBar.precentage == nil or f.StatusBar.precentage == false then
        f.StatusBar.progress:SetText(GW.GetLocalizedNumber(v) .. " / " .. GW.GetLocalizedNumber(mx))
    elseif f.isMythicKeystone then
        f.StatusBar.progress:SetText(GW.RoundDec((v / mx) * 100, 2) .. "%")
    else
        f.StatusBar.progress:SetText(math.floor((v / mx) * 100) .. "%")
    end

    f.StatusBar.Spark:SetShown(v ~= mx and v ~= min)
end

-- a slim bar has no room for its value, it stands next to the text unless the text already has it
function GwQuestTrackerObjectiveMixin:SetSlimBar(slim)
    local bar, text = self.StatusBar, self.ObjectiveText
    local progress = bar.progress
    if slim then
        local label = text:GetText()
        local showValue = not (label:find("%d%s*/%s*%d") or label:find("%d%s*%%"))
        progress:SetShown(showValue)
        if showValue then
            text:SetWidth(bar:GetWidth() - progress:GetStringWidth() - 8)
        end
    end
    local borderScale = slim and PixelUtil.GetPixelToUIUnitFactor() / bar:GetEffectiveScale() or 1
    for _, border in ipairs(bar.borders) do
        border:SetScale(borderScale)
        border:SetAlpha(slim and 0.7 or 1)
    end
    if slim == (bar.notHide or false) then return end

    bar.notHide = slim
    bar:SetHeight(slim and 4 or 10)
    bar.Spark:SetHeight(bar:GetHeight())
    progress:ClearAllPoints()
    if slim then
        progress:SetPoint("TOPLEFT", text, "TOPLEFT", 0, -1)
    else
        progress:SetPoint("CENTER")
        progress:SetShown(self:GetParent().hover:IsShown())
    end
    progress:SetJustifyH(slim and "RIGHT" or "CENTER")
    progress:SetTextColor((slim and GW.Colors.SkinColors.SubText or GW.Colors.FallbackWhite):GetRGB())
end

function GwQuestTrackerObjectiveMixin:AddTimer(duration, startTime)
    if not self.TimerBar then return end
    self.TimerBar:Show()
    self.startTime = startTime
    self.duration = duration

    -- Same visual distance in both cases: below the text rect its padding already provides
    -- empty space, below the status bar the border texture overhangs instead.
    local anchorToBar = self.StatusBar:IsShown()
    local offset = GW.GetObjectivesTimerGap()
    if anchorToBar then
        offset = offset + GW.GetObjectivesStatusBarBorderOverhang()
    else
        offset = offset - GW.GetObjectivesTextPadding()
    end

    self:SetHeight(self:GetHeight() + offset + GW.GetObjectivesTimerLabelHeight())

    self.TimerBar:ClearAllPoints()
    self.TimerBar:SetPoint("TOPLEFT", anchorToBar and self.StatusBar or self.ObjectiveText, "BOTTOMLEFT", 0, -offset)

    self:SetScript("OnUpdate", TimerBarOnUpdate)
end

function GwQuestTrackerObjectiveMixin:ApplyLayoutStyle()
    self.ObjectiveText:GwSetFontTemplate(UNIT_NAME_FONT, GW.IsObjectivesTrackerCompactMode() and GW.Enum.TextSizeType.Small or GW.Enum.TextSizeType.Normal, "SHADOW")
    self.StatusBar.progress:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
    self.TimerBar.Label:GwSetFontTemplate(UNIT_NAME_FONT, GW.Enum.TextSizeType.Small, "SHADOW")
    self.ObjectiveText:ClearAllPoints()
    self.ObjectiveText:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -GW.GetObjectivesRowTextOffset())
    -- both bars stack below the text in both modes; the row height in AddObjective is
    -- derived from exactly this geometry, so the two cannot drift apart
    self.StatusBar:ClearAllPoints()
    self.StatusBar:SetPoint("TOPLEFT", self.ObjectiveText, "BOTTOMLEFT", 0, -GW.GetObjectivesStatusBarGap())
    self.TimerBar:ClearAllPoints()
    self.TimerBar:SetHeight(GW.GetObjectivesTimerLabelHeight())
    self.TimerBar:SetPoint("TOPLEFT", self.ObjectiveText, "BOTTOMLEFT", 0, -(GW.GetObjectivesTimerGap() - GW.GetObjectivesTextPadding()))
    -- clock size and the text offset behind it are the only mode dependent parts, the
    -- elements themselves come from the template
    local iconSize = GW.GetObjectivesTimerIconSize()
    self.TimerBar.clock:SetSize(iconSize, iconSize)
    self.TimerBar.Label:ClearAllPoints()
    self.TimerBar.Label:SetPoint("TOPLEFT", self.TimerBar, "TOPLEFT", iconSize + 3, 0)
    self.TimerBar.Label:SetPoint("BOTTOMRIGHT", self.TimerBar, "BOTTOMRIGHT", 0, 0)
end

function GwQuestTrackerObjectiveMixin:OnShow()
    if not self.notChangeSize then
        self:SetHeight(50)
    end
    self.StatusBar.statusbarBg:Show()
end

function GwQuestTrackerObjectiveMixin:OnHide()
    if not self.notChangeSize then
        self:SetHeight(20)
    end
    self.StatusBar.statusbarBg:Hide()
end

function GwQuestTrackerObjectiveMixin:OnLoad()
    self:ApplyLayoutStyle()
    hooksecurefunc(self.StatusBar, "SetValue", statusBarSetValue)
end

function GwQuestTrackerObjectiveMixin:SetCompletedLineState(showLine)
    GW.SetStrikeLines(self.ObjectiveText, showLine)
end
