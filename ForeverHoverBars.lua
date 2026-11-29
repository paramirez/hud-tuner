local addonName, addon = ...
local L = addon.L
local unitFrames = addon.UnitFrames
local profileCodec = addon.ProfileCodec
local addonTitle = "HUD Tuner"
local technicalCyan = { 0, 0xB4 / 255, 0xD8 / 255, 1 }

local function Notify(message)
    print(addonTitle .. ": " .. message)
end

local controller = CreateFrame("Frame")
local bars, panel = {}
local RefreshGroupUI
local hudEditor
local CreateOptions

local function ToggleOptions()
    if hudEditor and hudEditor:IsShown() then
        hudEditor:Hide()
        return
    end
    if not panel then CreateOptions() end
    panel:SetShown(not panel:IsShown())
end

local hoverValues = { fadeIn = 0.25, fadeOut = 0.5, hideDelay = 0.3, minAlpha = 0 }
local names = {
    "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7",
    "PetActionBar", "StanceBar", "BagsBar", "MicroMenu",
}
local labels = {}
for index = 1, 8 do
    labels[index] = L.ActionBar:format(index)
end
labels[9], labels[10], labels[11], labels[12] = L.PetBar, L.StanceBar, L.BagsBar, L.MicroMenu
local db
local minimapButton

local function PositionMinimapButton()
    if not minimapButton or not Minimap then return end
    local angle = math.rad(db.minimapButtonAngle or 225)
    local radius = Minimap:GetWidth() / 2 + 2
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(angle) * radius, math.sin(angle) * radius)
end
local function UpdateMinimapButton()
    if not minimapButton then return end
    minimapButton:SetShown(db.showMinimapButton ~= false)
end
local function CreateMinimapButton()
    if minimapButton or not Minimap then return end
    minimapButton = CreateFrame("Button", "ForeverHoverBarsMinimapButton", Minimap)
    minimapButton:SetSize(32, 32)
    minimapButton:SetFrameStrata("MEDIUM")
    minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    minimapButton:SetClampedToScreen(true)
    minimapButton:EnableMouse(true)
    minimapButton:RegisterForClicks("LeftButtonUp")
    minimapButton:RegisterForDrag("LeftButton")
    minimapButton.icon = minimapButton:CreateTexture(nil, "ARTWORK")
    minimapButton.icon:SetSize(20, 20)
    minimapButton.icon:SetPoint("CENTER")
    minimapButton.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
    minimapButton.border = minimapButton:CreateTexture(nil, "OVERLAY")
    minimapButton.border:SetSize(54, 54)
    -- Blizzard's tracking border includes transparent padding and is aligned
    -- to the button's top-left, not centered on the 32px button frame.
    minimapButton.border:SetPoint("TOPLEFT", minimapButton, "TOPLEFT", 0, 0)
    minimapButton.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    minimapButton.border:SetAlpha(0.82)
    minimapButton:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(1, 0.88, 0.62, 1)
        self.border:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(addonTitle)
        GameTooltip:AddLine(L.MinimapClick, 1, 1, 1)
        GameTooltip:AddLine(L.MinimapDrag, 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    minimapButton:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(1, 1, 1, 1)
        self.border:SetAlpha(0.82)
        GameTooltip_Hide()
    end)
    minimapButton:SetScript("OnClick", function(self, button)
        if button ~= "LeftButton" then return end
        if self.ignoreNextClick then
            self.ignoreNextClick = false
            return
        end
        ToggleOptions()
    end)
    minimapButton:SetScript("OnDragStart", function(self)
        self.dragging = true
        self.moved = false
    end)
    minimapButton:SetScript("OnDragStop", function(self)
        self.dragging = false
        self.ignoreNextClick = self.moved
    end)
    minimapButton:SetScript("OnUpdate", function(self)
        if not self.dragging then return end
        local cursorX, cursorY = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        local centerX, centerY = Minimap:GetCenter()
        cursorX, cursorY = cursorX / scale, cursorY / scale
        db.minimapButtonAngle = math.deg(math.atan2(cursorY - centerY, cursorX - centerX))
        self.moved = true
        PositionMinimapButton()
    end)
    PositionMinimapButton()
    UpdateMinimapButton()
end
local performance, performanceMoving
local performanceMetrics = { "showFPS", "showHome", "showWorld" }

local function PositionPerformance()
    local scale = performance:GetEffectiveScale() / UIParent:GetEffectiveScale()
    performance:ClearAllPoints()
    if db.performanceX and db.performanceY then
        performance:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            db.performanceX / scale, db.performanceY / scale)
    else
        performance:SetPoint("TOP", UIParent, "TOP", 0, -20 / scale)
    end
end

local function SavePerformancePosition(self)
    if not self.dragging then return end
    self:StopMovingOrSizing()
    self.dragging = false
    local x, y = self:GetCenter()
    if x and y then
        local scale = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        db.performanceX, db.performanceY = x * scale, y * scale
    end
    PositionPerformance()
end

local function SamplePerformance()
    local parts = {}
    if db.showFPS then
        parts[#parts + 1] = string.format("%.0f FPS", GetFramerate())
    end
    if db.showHome or db.showWorld then
        local _, _, home, world = GetNetStats()
        if db.showHome then parts[#parts + 1] = string.format(L.HomeLatency, home) end
        if db.showWorld then parts[#parts + 1] = string.format(L.WorldLatency, world) end
    end
    performance.label:SetText(#parts > 0 and table.concat(parts, "  |  ") or L.DragDisplay)
    performance:SetWidth(math.max(58, performance.label:GetStringWidth() + 14))
end

local function UpdatePerformance()
    local visible = performanceMoving
        or (db.showPerformance and (db.showFPS or db.showHome or db.showWorld))
    performance:EnableMouse(performanceMoving == true)
    performance.bg:SetColorTexture(0.071, 0.082, 0.094, performanceMoving and 0.96 or 0.84)
    performance:SetShown(visible and true or false)
    if visible then SamplePerformance() end
end

local function TogglePerformanceMover()
    if performanceMoving then SavePerformancePosition(performance) end
    performanceMoving = not performanceMoving
    UpdatePerformance()
    if performanceMoving then
        Notify(L.MovePerformanceHelp)
    end
end

local function ResetPerformancePosition()
    SavePerformancePosition(performance)
    db.performanceX, db.performanceY = nil, nil
    PositionPerformance()
end

local function CreatePerformance()
    performance = CreateFrame("Frame", nil, UIParent)
    performance:SetSize(58, 20)
    performance:SetScale(db.performanceScale)
    performance:SetFrameStrata("MEDIUM")
    performance:SetMovable(true)
    performance:SetClampedToScreen(true)
    performance:RegisterForDrag("LeftButton")
    performance.bg = performance:CreateTexture(nil, "BACKGROUND")
    performance.bg:SetAllPoints()
    performance.label = performance:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    performance.label:SetPoint("CENTER")
    performance:SetScript("OnDragStart", function(self)
        if not performanceMoving then return end
        self:StartMoving()
        self.dragging = true
    end)
    performance:SetScript("OnDragStop", SavePerformancePosition)
    performance:SetScript("OnMouseUp", function(_, button)
        if performanceMoving and button == "RightButton" then TogglePerformanceMover() end
    end)
    local sinceSample = 0
    performance:SetScript("OnUpdate", function(_, elapsed)
        sinceSample = sinceSample + elapsed
        if sinceSample < 1 then return end
        sinceSample = 0
        SamplePerformance()
    end)
    PositionPerformance()
    UpdatePerformance()
end

local function Fade(state, target, elapsed)
    local alpha = state.frame:GetAlpha()
    if alpha == target then return end
    local duration = target > alpha and db.fadeIn or db.fadeOut
    -- Constant speed: respond immediately, including when reversing midway.
    -- The duration describes the full visible-to-minimum opacity range.
    local distance = math.max(0.001, 1 - db.minAlpha)
    local step = duration == 0 and 1 or elapsed * distance / duration
    if target > alpha then
        alpha = math.min(target, alpha + step)
    else
        alpha = math.max(target, alpha - step)
    end
    state.frame:SetAlpha(alpha)
end
local function DiscoverBars()
    for _, name in ipairs(names) do
        local bar = _G[name]
        if bar and not bars[name] then
            bars[name] = { frame = bar, originalAlpha = bar:GetAlpha(), lastHover = GetTime() }
        end
    end
end
local function Hovered(bar)
    if bar:IsMouseOver() then return true end
    if bar.popup and bar.popup:IsShown() and bar.popup:IsMouseOver() then return true end
    if bar.popup and bar.popup:IsShown() then
        for _, child in ipairs({ bar.popup:GetChildren() }) do
            if child:IsShown() and child:IsMouseOver() then return true end
        end
    end
    for _, button in ipairs(bar.actionButtons or {}) do
        if button:IsShown() and button:IsMouseOver() then return true end
    end
    for _, child in ipairs({ bar:GetChildren() }) do
        if child:IsShown() and child:IsMouseOver() then return true end
    end
    return false
end
local groupPolicies = {
    { key = "hover", label = L.ShowOnHover },
    { key = "alwaysVisible", label = L.AlwaysVisible },
    { key = "alwaysHidden", label = L.AlwaysHidden },
    { key = "hideInCombat", label = L.HideInCombat },
}
local validGroupPolicies = {}
for _, policy in ipairs(groupPolicies) do validGroupPolicies[policy.key] = true end

local function IsValidGroupID(groupID)
    return type(groupID) == "number" and groupID % 1 == 0 and groupID >= 1 and groupID <= 8
end

local function FirstAvailableGroupID()
    for groupID = 1, 8 do
        if not db.groups[groupID] then return groupID end
    end
end

local function CreateGroup()
    local groupID = FirstAvailableGroupID()
    if not groupID then return end
    db.groups[groupID] = "hover"
    return groupID
end

local function GroupForBar(name)
    return db.barGroups[name]
end

local function GroupDisplayName(id)
    return db.groupNames[id] or L.GroupName:format(id)
end

local function CleanGroupName(name)
    if type(name) ~= "string" or #name > 128 or name:find("[%c|]") then return end
    local trimmed = name:match("^%s*(.-)%s*$")
    if trimmed ~= "" then return trimmed end
end

local function InitializeGroups(settings)
    if type(settings.groups) ~= "table" then settings.groups = {} end
    if type(settings.barGroups) ~= "table" then settings.barGroups = {} end

    for groupID, policy in pairs(settings.groups) do
        if not IsValidGroupID(groupID) then
            settings.groups[groupID] = nil
        elseif not validGroupPolicies[policy] then
            settings.groups[groupID] = "hover"
        end
    end

    if type(settings.groupNames) ~= "table" then settings.groupNames = {} end
    for id, name in pairs(settings.groupNames) do
        settings.groupNames[id] = settings.groups[id] and CleanGroupName(name) or nil
    end

    local validBars = {}
    for _, name in ipairs(names) do validBars[name] = true end
    for name, groupID in pairs(settings.barGroups) do
        if not validBars[name] or not IsValidGroupID(groupID) or not settings.groups[groupID] then
            settings.barGroups[name] = nil
        end
    end
end

local function GroupPolicyText(policyKey)
    for _, policy in ipairs(groupPolicies) do
        if policy.key == policyKey then return policy.label end
    end
    return L.ShowOnHover
end
local profileTables = { "groups", "groupNames", "barGroups" }
local profileDefaults = {
    enabled = true, showMinimapButton = true, minimapButtonAngle = 225,
    hideNativePlayerFrame = false, hideNativeTargetFrame = false,
    showMinimalPlayerFrame = false, showMinimalTargetFrame = false,
    hideBlizzardQuestTracker = false, showPerformance = true,
    showFPS = true, showHome = true, showWorld = true, performanceScale = 1,
}
local profileSettings = {
    minimalPlayerX = "number", minimalPlayerY = "number",
    minimalTargetX = "number", minimalTargetY = "number",
    performanceX = "number", performanceY = "number",
}
for key, value in pairs(profileDefaults) do profileSettings[key] = type(value) end
for key, value in pairs(unitFrames.profileSettings) do profileSettings[key] = value end
local profileKey

local function CopyMap(source)
    local result = {}
    if type(source) == "table" then
        for key, value in pairs(source) do result[key] = value end
    end
    return result
end

local function ProfileValue(value, expectedType)
    if type(value) ~= expectedType then return end
    if expectedType == "number" and (value ~= value or math.abs(value) > 100000) then return end
    if expectedType == "string" and (#value > 256 or value:find("[%c|]")) then return end
    return value
end

local function NormalizeProfile(settings)
    for key, expectedType in pairs(profileSettings) do
        local value = ProfileValue(settings[key], expectedType)
        if value == nil then value = profileDefaults[key] end
        settings[key] = value
    end
    if settings.performanceScale < 0.75 or settings.performanceScale > 1.5 then
        settings.performanceScale = profileDefaults.performanceScale
    end
    InitializeGroups(settings)
    return settings
end

local function CopyProfile(source, destination)
    for key in pairs(profileSettings) do destination[key] = source[key] end
    for _, key in ipairs(profileTables) do destination[key] = CopyMap(source[key]) end
    return NormalizeProfile(destination)
end

local function SaveCharacterProfile()
    if db and profileKey then
        HUDTunerCharacterProfiles[profileKey] = CopyProfile(db, {})
    end
end

local mutedUnitFrames = {}
local unitFrameAlphaHooks = {}
local unitFramesEditModeHooked
local unitFrameAppearancePending

local function KeepUnitFrameMuted(frame)
    local state = mutedUnitFrames[frame]
    if not state or state.applying then return end

    state.alpha = frame:GetAlpha()
    state.applying = true
    frame:SetAlpha(0)
    state.applying = false
end

local function SetNativeUnitFrameHidden(frame, hidden)
    if not frame then return end
    local state = mutedUnitFrames[frame]
    if hidden and not state then
        if not unitFrameAlphaHooks[frame] then
            hooksecurefunc(frame, "SetAlpha", KeepUnitFrameMuted)
            unitFrameAlphaHooks[frame] = true
        end
        mutedUnitFrames[frame] = {}
        KeepUnitFrameMuted(frame)
    elseif not hidden and state then
        mutedUnitFrames[frame] = nil
        frame:SetAlpha(state.alpha)
    end
end

local function ApplyNativeUnitFrameOptions(_, appearanceChanged)
    if not db then return end
    local editMode = EditModeManagerFrame
    if editMode and not unitFramesEditModeHooked
        and (db.hideNativePlayerFrame or db.hideNativeTargetFrame
            or db.showMinimalPlayerFrame or db.showMinimalTargetFrame) then
        unitFramesEditModeHooked = true
        editMode:HookScript("OnShow", ApplyNativeUnitFrameOptions)
        editMode:HookScript("OnHide", ApplyNativeUnitFrameOptions)
    end

    local editing = editMode and editMode:IsShown()
    local inCombat = InCombatLockdown()
    unitFrameAppearancePending = inCombat and (unitFrameAppearancePending or appearanceChanged == true)
    unitFrames.Apply(db, editing)
    SetNativeUnitFrameHidden(PlayerFrame,
        (db.hideNativePlayerFrame == true or unitFrames.IsActive("player")) and not editing)
    SetNativeUnitFrameHidden(TargetFrame,
        (db.hideNativeTargetFrame == true or unitFrames.IsActive("target")) and not editing)
    if panel and panel.unitFramesStatus then
        local pending = unitFrameAppearancePending or (inCombat and (
            (db.showMinimalPlayerFrame == true) ~= unitFrames.IsActive("player")
            or (db.showMinimalTargetFrame == true) ~= unitFrames.IsActive("target"))) or false
        panel.unitFramesStatus:SetShown(pending)
        local action = panel.unitFramePendingAction
        if pending then
            panel.unitFramesStatus:SetText(action and L.UnitFramePendingAction:format(action) or L.AfterCombat)
        else
            panel.unitFramePendingAction = nil
        end
        panel.SizeUnitFramesHeader()
        if panel.RefreshUnitFrameStates then panel.RefreshUnitFrameStates() end
        if panel.RefreshUnitFramePreview then panel.RefreshUnitFramePreview() end
    end
end

local questTrackerHooked
local questTrackerHidden
local questTrackerAlpha

local questTrackerPending
local function ApplyQuestTrackerVisibility()
    local tracker = ObjectiveTrackerFrame
    if not db or not tracker then return end

    local hide = db.hideBlizzardQuestTracker
    local locked = InCombatLockdown() and tracker:IsProtected()
    questTrackerPending = locked and ((hide and tracker:IsShown()) or (not hide and questTrackerHidden))
    if panel and panel.questTrackerStatus then
        panel.questTrackerStatus:SetShown(questTrackerPending and true or false)
    end
    if hide and not questTrackerHooked then
        questTrackerHooked = true
        tracker:HookScript("OnShow", ApplyQuestTrackerVisibility)
    end

    if hide and locked and tracker:IsShown() then
        if questTrackerAlpha == nil then questTrackerAlpha = tracker:GetAlpha() end
        tracker:SetAlpha(0)
        return
    end

    if questTrackerAlpha ~= nil then
        if tracker:GetAlpha() == 0 then tracker:SetAlpha(questTrackerAlpha) end
        questTrackerAlpha = nil
    end

    if locked then return end
    if hide and tracker:IsShown() then
        questTrackerHidden = true
        tracker:Hide()
    elseif not hide and questTrackerHidden then
        questTrackerHidden = nil
        tracker:Show()
    end
end

CreateOptions = function()
    local RefreshAll
    local width = math.min(1120, UIParent:GetWidth() - 32)
    local height = math.min(680, UIParent:GetHeight() - 32)
    local colors = {
        window = { 0x12 / 255, 0x15 / 255, 0x18 / 255, 0.93 },
        card = { 0x1E / 255, 0x23 / 255, 0x29 / 255, 0.94 },
        row = { 0x1E / 255, 0x23 / 255, 0x29 / 255, 1 },
        border = { 0.22, 0.26, 0.30, 1 },
        dropdownBorder = { 0.39, 0.47, 0.53, 1 },
        dropdownFill = { 0.09, 0.11, 0.13, 1 },
        accent = technicalCyan,
        text = { 0.91, 0.93, 0.97, 1 },
        muted = { 0.67, 0.72, 0.80, 1 },
        selected = { 0.075, 0.185, 0.225, 1 },
        activeGroupBar = { 0.055, 0.155, 0.185, 1 },
        otherGroup = { 0.145, 0.20, 0.235, 1 },
        danger = { 0.96, 0.56, 0.52, 1 },
        clear = { 0, 0, 0, 0 },
    }
    panel = CreateFrame("Frame", "ForeverHoverBarsOptions", UIParent)
    panel:SetSize(width, height)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)

    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(colors.window))
    local function AddRule(parent, point, relativePoint, x, y, width, height, r, g, b, a)
        local rule = parent:CreateTexture(nil, "BORDER")
        rule:SetPoint(point, parent, relativePoint, x, y)
        rule:SetSize(width, height)
        rule:SetColorTexture(r, g, b, a or 1)
        return rule
    end
    AddRule(panel, "TOPLEFT", "TOPLEFT", 0, 0, width, 2, unpack(colors.accent))
    AddRule(panel, "TOPLEFT", "TOPLEFT", 0, 0, 1, height, unpack(colors.border))
    AddRule(panel, "TOPRIGHT", "TOPRIGHT", 0, 0, 1, height, unpack(colors.border))
    AddRule(panel, "BOTTOMLEFT", "BOTTOMLEFT", 0, 0, width, 1, unpack(colors.border))

    local function ColorTexture(owner, layer, color)
        local texture = owner:CreateTexture(nil, layer)
        texture:SetAllPoints()
        texture:SetColorTexture(unpack(color))
        return texture
    end

    local function AddHoverBorder(button, restingColor)
        local edges = {
            { "TOPLEFT", "TOPRIGHT", true },
            { "BOTTOMLEFT", "BOTTOMRIGHT", true },
            { "TOPLEFT", "BOTTOMLEFT", false },
            { "TOPRIGHT", "BOTTOMRIGHT", false },
        }
        for _, edge in ipairs(edges) do
            local function DrawEdge(layer, color)
                local line = button:CreateTexture(nil, layer)
                line:SetPoint(edge[1])
                line:SetPoint(edge[2])
                if edge[3] then line:SetHeight(1) else line:SetWidth(1) end
                line:SetColorTexture(unpack(color))
            end
            if restingColor then DrawEdge("BORDER", restingColor) end
            DrawEdge("HIGHLIGHT", colors.accent)
        end
    end

    local function AddDropdownIndicator(button)
        local separator = button:CreateTexture(nil, "BORDER")
        separator:SetPoint("TOPRIGHT", -27, -5)
        separator:SetPoint("BOTTOMRIGHT", -27, 5)
        separator:SetWidth(1)
        separator:SetColorTexture(unpack(colors.dropdownBorder))

        for _, offset in ipairs({ -19, -9 }) do
            local line = button:CreateLine(nil, "OVERLAY")
            line:SetTexture("Interface\\Buttons\\WHITE8X8")
            line:SetVertexColor(unpack(colors.text))
            line:SetThickness(1.5)
            line:SetStartPoint("RIGHT", button, offset, 2)
            line:SetEndPoint("RIGHT", button, -14, -3)
        end
        button.label:SetPoint("BOTTOMRIGHT", -34, 0)
        button.label:SetWordWrap(false)
    end

    local function AddButton(parent, text, kind, leftAligned)
        local button = CreateFrame("Button", nil, parent)
        local background = kind == "primary" and colors.selected
            or kind == "dropdown" and colors.dropdownFill
            or (kind == "quiet" or kind == "danger") and colors.clear or colors.row
        button.bg = ColorTexture(button, "BACKGROUND", background)
        AddHoverBorder(button, kind == "dropdown" and colors.dropdownBorder)
        button:SetPushedTexture(ColorTexture(button, "ARTWORK", { 0, 0, 0, 0.22 }))
        local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", 10, 0)
        label:SetPoint("BOTTOMRIGHT", -10, 0)
        label:SetJustifyH(leftAligned and "LEFT" or "CENTER")
        label:SetJustifyV("MIDDLE")
        label:SetTextColor(unpack(kind == "primary" and colors.accent or colors.text))
        label:SetText(text)
        button.label = label
        if kind == "dropdown" then AddDropdownIndicator(button) end
        if kind == "danger" then
            label:SetTextColor(unpack(colors.muted))
            button:SetScript("OnEnter", function() label:SetTextColor(unpack(colors.danger)) end)
            button:SetScript("OnLeave", function() label:SetTextColor(unpack(colors.muted)) end)
        end
        return button
    end

    local function AddSelectionRow(parent, text)
        local button = AddButton(parent, text, "quiet", true)
        button.activeMark = AddRule(button, "TOPLEFT", "TOPLEFT", 0, -3, 2, 24,
            unpack(colors.accent))
        button.activeMark:Hide()
        return button
    end

    local function SetSelected(button, selected)
        button.bg:SetColorTexture(unpack(selected and colors.selected or colors.clear))
        button.label:SetTextColor(unpack(selected and colors.accent or colors.muted))
        button.activeMark:SetShown(selected)
    end

    local function AddCheckbox(parent)
        local check = CreateFrame("CheckButton", nil, parent)
        check:SetSize(16, 16)
        ColorTexture(check, "BACKGROUND", colors.border)
        local inset = ColorTexture(check, "BORDER", colors.card)
        inset:ClearAllPoints()
        inset:SetPoint("TOPLEFT", 1, -1)
        inset:SetPoint("BOTTOMRIGHT", -1, 1)
        check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
        local tick = check:GetCheckedTexture()
        tick:SetAllPoints()
        tick:SetDesaturated(true)
        tick:SetVertexColor(unpack(technicalCyan))
        AddHoverBorder(check)
        return check
    end

    local header = CreateFrame("Frame", nil, panel)
    header:SetPoint("TOPLEFT", 16, -2)
    header:SetPoint("TOPRIGHT", -16, -2)
    header:SetHeight(48)
    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT")
    title:SetText(addonTitle)
    title:SetTextColor(unpack(colors.accent))
    AddRule(header, "BOTTOMLEFT", "BOTTOMLEFT", 0, 0, width - 32, 1, unpack(colors.row))

    local close = AddButton(header, "×", "quiet")
    close:SetSize(36, 28)
    close:SetPoint("RIGHT")
    close:SetScript("OnClick", function() panel:Hide() end)

    local enabled = AddCheckbox(header)
    enabled:SetPoint("RIGHT", close, "LEFT", -6, 0)
    local enabledLabel = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    enabledLabel:SetPoint("RIGHT", enabled, "LEFT", -8, 0)
    enabledLabel:SetText(L.VisibilityEnabled)
    enabledLabel:SetTextColor(unpack(colors.muted))
    enabled:SetScript("OnClick", function(self)
        db.enabled = self:GetChecked() and true or false
    end)
    panel.enabled = enabled

    local editHud = AddButton(header, L.EditHUD, "primary")
    editHud:SetSize(100, 28)
    editHud:SetPoint("RIGHT", enabledLabel, "LEFT", -14, 0)

    hudEditor = CreateFrame("Frame", "HUDTunerLayoutEditor", UIParent)
    hudEditor:SetAllPoints(UIParent)
    hudEditor:SetFrameStrata("DIALOG")
    hudEditor:EnableMouse(false)
    hudEditor:Hide()

    local function MakeGuide()
        local line = hudEditor:CreateTexture(nil, "BACKGROUND")
        line:SetColorTexture(technicalCyan[1], technicalCyan[2], technicalCyan[3], 0.66)
        line:SetAlpha(0.42)
        return line
    end
    local centerVertical, centerHorizontal = MakeGuide(), MakeGuide()
    centerVertical:SetWidth(1)
    centerVertical:SetPoint("TOP")
    centerVertical:SetPoint("BOTTOM")
    centerHorizontal:SetHeight(1)
    centerHorizontal:SetPoint("LEFT")
    centerHorizontal:SetPoint("RIGHT")

    local function CenterInParent(frame)
        if not frame then return end
        local x, y = frame:GetCenter()
        if not x or not y then return end
        local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        return x * scale, y * scale
    end

    local function SnapPosition(x, y)
        local centerX, centerY = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
        return math.abs(x - centerX) < 10 and centerX or nil,
            math.abs(y - centerY) < 10 and centerY or nil
    end

    local function PositionMover(mover, x, y)
        local halfWidth, halfHeight = mover:GetWidth() / 2, mover:GetHeight() / 2
        x = math.max(halfWidth, math.min(UIParent:GetWidth() - halfWidth, x))
        y = math.max(halfHeight, math.min(UIParent:GetHeight() - halfHeight, y))
        mover:ClearAllPoints()
        mover:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    end

    local function ShowSnapGuides(mover)
        local x, y = CenterInParent(mover)
        if not x then return end
        local snapX, snapY = SnapPosition(x, y)
        centerVertical:SetAlpha(snapX and 1 or 0.42)
        centerHorizontal:SetAlpha(snapY and 1 or 0.42)
    end

    local function StopLayoutDrag(mover, keepPosition)
        if not mover.dragging then return end
        mover:StopMovingOrSizing()
        mover:SetScript("OnUpdate", nil)
        mover.dragging = nil
        centerVertical:SetAlpha(0.42)
        centerHorizontal:SetAlpha(0.42)
        if not keepPosition then return end
        local x, y = CenterInParent(mover)
        if x then
            local snapX, snapY = SnapPosition(x, y)
            PositionMover(mover, snapX or x, snapY or y)
            mover.changed = true
        end
    end

    local function LayoutBox(background)
        local frame = CreateFrame("Frame", nil, hudEditor, "BackdropTemplate")
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        frame:SetBackdropColor(unpack(background))
        frame:SetBackdropBorderColor(unpack(colors.border))
        frame:EnableMouse(true)
        return frame
    end

    local mover = CreateFrame("Frame", nil, hudEditor, "BackdropTemplate")
    mover:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    mover:SetBackdropBorderColor(technicalCyan[1], technicalCyan[2], technicalCyan[3], 0.8)
    mover:EnableMouse(true)
    mover:SetMovable(true)
    mover:SetClampedToScreen(true)
    mover:RegisterForDrag("LeftButton")

    local moverLabel = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    moverLabel:SetText(L.PerformanceLayout)
    moverLabel:SetTextColor(0.78, 0.78, 0.78)
    moverLabel:SetShadowColor(0, 0, 0, 0)
    moverLabel:SetPoint("TOP", mover, "BOTTOM", 0, -4)

    local sample = mover:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sample:SetPoint("CENTER")
    sample:SetAlpha(0.70)
    local originalPerformanceAlpha

    mover:SetScript("OnDragStart", function(self)
        self:StartMoving()
        self.dragging = true
        self:SetScript("OnUpdate", ShowSnapGuides)
    end)
    mover:SetScript("OnDragStop", function(self) StopLayoutDrag(self, true) end)

    local unitMovers = {}
    local function UnitMover()
        local preview = CreateFrame("Frame", nil, hudEditor)
        preview:EnableMouse(true)
        preview:SetMovable(true)
        preview:SetClampedToScreen(true)
        preview:RegisterForDrag("LeftButton")
        preview:SetScript("OnDragStart", mover:GetScript("OnDragStart"))
        preview:SetScript("OnDragStop", mover:GetScript("OnDragStop"))
        return preview
    end

    local editToolbar = LayoutBox(colors.window)
    editToolbar:SetFrameLevel(hudEditor:GetFrameLevel() + 5)
    editToolbar:SetSize(math.min(440, width), 100)
    editToolbar:SetPoint("TOP", 0, -62)
    editToolbar:SetMovable(true)
    editToolbar:SetClampedToScreen(true)
    editToolbar:RegisterForDrag("LeftButton")
    editToolbar:SetScript("OnDragStart", editToolbar.StartMoving)
    editToolbar:SetScript("OnDragStop", editToolbar.StopMovingOrSizing)
    editToolbar:SetScript("OnHide", editToolbar.StopMovingOrSizing)
    local editTitle = editToolbar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    editTitle:SetPoint("TOP", 0, -10)
    editTitle:SetText(L.EditHUD)
    editTitle:SetTextColor(unpack(colors.accent))
    local editHelp = editToolbar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    editHelp:SetPoint("TOPLEFT", 12, -36)
    editHelp:SetPoint("TOPRIGHT", -12, -36)
    editHelp:SetText(L.EditHUDHelp)
    editHelp:SetTextColor(unpack(colors.muted))

    local function CanEditHUD()
        if InCombatLockdown() then
            Notify(L.EditHUDOutOfCombat)
            return false
        end
        if EditModeManagerFrame and EditModeManagerFrame:IsShown() then
            Notify(L.ExitEditMode)
            return false
        end
        return true
    end

    editHud:SetScript("OnClick", function()
        if not CanEditHUD() then return end
        if performanceMoving then
            Notify(L.ClosePositionControls)
            return
        end
        local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
        local x, y = db.performanceX, db.performanceY
        if not x or not y then x, y = CenterInParent(performance) end
        local scale = performance and performance:GetEffectiveScale() / UIParent:GetEffectiveScale()
            or db.performanceScale or 1
        local previewWidth = (performance and performance:GetWidth() or 58) * scale
        local previewHeight = (performance and performance:GetHeight() or 20) * scale
        mover:SetSize(previewWidth, previewHeight)
        if performance then
            local font, fontSize, flags = performance.label:GetFont()
            if font and fontSize then sample:SetFont(font, fontSize * scale, flags) end
            sample:SetText(performance:IsShown() and performance.label:GetText() or "")
            originalPerformanceAlpha = performance:GetAlpha()
            performance:SetAlpha(0)
        else
            sample:SetText("")
        end
        PositionMover(mover, x or screenWidth / 2, y or screenHeight - 20 - previewHeight / 2)
        mover.changed = nil
        for _, unit in ipairs(unitFrames.units) do
            if unitFrames.IsActive(unit) then
                local preview = unitMovers[unit] or UnitMover()
                unitMovers[unit] = preview
                unitFrames.BuildPreview(preview, unit, db)
                local dx, dy = unitFrames.Position(unit, db)
                PositionMover(preview, screenWidth / 2 + dx, screenHeight / 2 + dy)
                preview.changed = nil
                preview:Show()
            end
        end
        unitFrames.SetPreviewing(true)
        panel:Hide()
        hudEditor:Show()
    end)

    local cancelLayout = AddButton(editToolbar, L.Cancel, "quiet")
    cancelLayout:SetSize(94, 28)
    cancelLayout:SetPoint("BOTTOMRIGHT", -108, 9)
    cancelLayout:SetScript("OnClick", function() hudEditor:Hide() end)

    local saveLayout = AddButton(editToolbar, L.Save, "primary")
    saveLayout:SetSize(94, 28)
    saveLayout:SetPoint("BOTTOMRIGHT", -10, 9)
    saveLayout:SetScript("OnClick", function()
        if not CanEditHUD() then
            hudEditor:Hide()
            return
        end
        StopLayoutDrag(mover, true)
        if mover.changed then
            local x, y = CenterInParent(mover)
            if x then
                db.performanceX, db.performanceY = x, y
                if performance then PositionPerformance() end
            end
        end
        for unit, preview in pairs(unitMovers) do
            StopLayoutDrag(preview, true)
            if preview:IsShown() and preview.changed then
                local x, y = CenterInParent(preview)
                if x and y then
                    unitFrames.SavePosition(unit, db, x - UIParent:GetWidth() / 2,
                        y - UIParent:GetHeight() / 2)
                end
            end
        end
        ApplyNativeUnitFrameOptions()
        hudEditor:Hide()
    end)
    hudEditor:SetScript("OnHide", function(self)
        if self:IsShown() then self:Hide() end
        StopLayoutDrag(mover, false)
        for _, preview in pairs(unitMovers) do
            StopLayoutDrag(preview, false)
            preview:Hide()
        end
        unitFrames.SetPreviewing(false)
        if performance and originalPerformanceAlpha ~= nil then
            performance:SetAlpha(originalPerformanceAlpha)
            originalPerformanceAlpha = nil
        end
        if not InCombatLockdown() and not (EditModeManagerFrame and EditModeManagerFrame:IsShown()) then
            panel:Show()
        end
    end)
    table.insert(UISpecialFrames, "HUDTunerLayoutEditor")

    local body = CreateFrame("Frame", nil, panel)
    body:SetPoint("TOPLEFT", 16, -64)
    body:SetPoint("BOTTOMRIGHT", -16, 16)
    local navigation = CreateFrame("Frame", nil, body)
    navigation:SetPoint("TOPLEFT")
    navigation:SetPoint("BOTTOMLEFT")
    local navigationWidth = width < 660 and 112 or 124
    navigation:SetWidth(navigationWidth)
    local divider = body:CreateTexture(nil, "BORDER")
    divider:SetPoint("TOPLEFT", navigation, "TOPRIGHT", 8, 0)
    divider:SetPoint("BOTTOMLEFT", navigation, "BOTTOMRIGHT", 8, 0)
    divider:SetWidth(1)
    divider:SetColorTexture(unpack(colors.row))

    local scroll = CreateFrame("ScrollFrame", "ForeverHoverBarsOptionsScroll",
        body, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", navigation, "TOPRIGHT", 18, 0)
    scroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local step = math.max(30, self:GetHeight() * 0.15)
        local maximum = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(maximum,
            (self:GetVerticalScroll() or 0) - delta * step)))
    end)
    local scrollBar = scroll.ScrollBar or _G[scroll:GetName() .. "ScrollBar"]
    local function UpdateScrollBar()
        if scrollBar then scrollBar:SetShown(scroll:GetVerticalScrollRange() > 0) end
    end
    scroll:HookScript("OnScrollRangeChanged", UpdateScrollBar)
    scroll:HookScript("OnShow", UpdateScrollBar)

    local pageOrder = {
        { id = "bars", label = L.BarsAndGroups },
        { id = "unitFrames", label = L.NativeUnitFrames },
        { id = "settings", label = L.Settings },
    }
    local pages, navButtons = {}, {}
    for index, item in ipairs(pageOrder) do
        local page = CreateFrame("Frame", nil, content)
        page:SetPoint("TOPLEFT")
        page:SetWidth(1)
        page:SetHeight(1)
        page:Hide()
        pages[item.id] = page

        local button = AddSelectionRow(navigation, item.label)
        button:SetHeight(30)
        button:SetPoint("TOPLEFT", 0, -(index - 1) * 36)
        button:SetPoint("RIGHT")
        navButtons[item.id] = button
    end
    scroll:SetScript("OnSizeChanged", function(self, newWidth)
        content:SetWidth(newWidth)
        for _, page in pairs(pages) do page:SetWidth(newWidth) end
    end)
    local initialContentWidth = width - navigationWidth - 72
    content:SetWidth(initialContentWidth)
    for _, page in pairs(pages) do page:SetWidth(initialContentWidth) end

    local function AddHeading(page, y, text, description)
        local heading = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        heading:SetPoint("TOPLEFT", 4, -y)
        heading:SetText(text)
        heading:SetTextColor(unpack(colors.text))
        local detail = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        detail:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -5)
        detail:SetPoint("RIGHT", page, "RIGHT", -8, 0)
        detail:SetJustifyH("LEFT")
        detail:SetText(description or "")
        detail:SetTextColor(unpack(colors.muted))
        return y + 48
    end
    local function AddRowLabel(page, y, text, detail)
        local label = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", 8, -y)
        label:SetText(text)
        if detail then
            local hint = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            hint:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
            hint:SetText(detail)
            return y + 46
        end
        return y + 34
    end
    local function AddCheck(page, y, text, getValue, setValue)
        local check = AddCheckbox(page)
        check:SetPoint("TOPLEFT", 4, -y)
        local label = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", check, "RIGHT", 8, 0)
        label:SetText(text)
        check:SetHitRectInsets(-4, -(label:GetStringWidth() or 0) - 12, -5, -5)
        check:SetScript("OnClick", function(self)
            setValue(self:GetChecked() and true or false)
        end)
        check.Refresh = function() check:SetChecked(getValue() and true or false) end
        return y + 32, check
    end
    local function CreateMenuItem(text, checked, callback, keepOpen)
        local info = UIDropDownMenu_CreateInfo()
        info.text = text
        info.checked = checked
        info.keepShownOnClick = keepOpen
        info.func = callback
        UIDropDownMenu_AddButton(info)
    end
    local function ScrollMenuToCurrent(menuFrame, selectedIndex)
        local menuScroll = menuFrame and menuFrame.ScrollBox
        if selectedIndex and menuScroll and menuScroll:IsShown() and menuScroll:HasDataProvider() then
            menuScroll:ScrollToElementDataIndex(selectedIndex, ScrollBoxConstants.AlignCenter, 0, true)
        end
    end

    local unitFramesHeader = CreateFrame("Frame", nil, body)
    unitFramesHeader:SetPoint("TOPLEFT", navigation, "TOPRIGHT", 18, 0)
    unitFramesHeader:SetPoint("RIGHT", body, "RIGHT", -22, 0)
    unitFramesHeader:SetHeight(1)
    unitFramesHeader:Hide()

    local function SetPage(pageID)
        if pageID == "unitFrames" then
            unitFramesHeader:Show()
            scroll:SetPoint("TOPLEFT", unitFramesHeader, "BOTTOMLEFT", 0, -4)
        else
            unitFramesHeader:Hide()
            scroll:SetPoint("TOPLEFT", navigation, "TOPRIGHT", 18, 0)
        end
        for id, page in pairs(pages) do
            page:SetShown(id == pageID)
            SetSelected(navButtons[id], id == pageID)
        end
        local page = pages[pageID]
        content:SetHeight(page.contentHeight or 400)
        scroll:SetVerticalScroll(0)
        UpdateScrollBar()
    end
    for _, item in ipairs(pageOrder) do
        local pageID = item.id
        navButtons[pageID]:SetScript("OnClick", function() SetPage(pageID) end)
    end

    local barPage = pages.bars
    barPage.contentHeight = AddHeading(barPage, 8, L.BarsAndGroups,
        L.GroupsHelp)

    local y
    local settingsPanes = {}
    do
        local page = pages.settings
        local tabTop = AddHeading(page, 8, L.Settings) - 16
        local paneTop = tabTop + 40
        local tabWidth = math.min(108, math.floor((initialContentWidth - 16) / 3))
        local tabs = {}
        local active = "general"
        local sections = {
            { id = "general", label = L.GeneralSettings },
            { id = "performance", label = L.Performance },
            { id = "profiles", label = L.Profiles },
        }

        local function SelectSettingsPane(id)
            active = id
            for key, pane in pairs(settingsPanes) do
                pane:SetShown(key == id)
                SetSelected(tabs[key], key == id)
            end
            page.contentHeight = paneTop + settingsPanes[id].contentHeight
            content:SetHeight(page.contentHeight)
            scroll:SetVerticalScroll(0)
            UpdateScrollBar()
        end

        for index, section in ipairs(sections) do
            local id = section.id
            local tab = AddSelectionRow(page, section.label)
            tab:SetSize(tabWidth, 30)
            tab:SetPoint("TOPLEFT", 4 + (index - 1) * (tabWidth + 4), -tabTop)
            tab:SetScript("OnClick", function() SelectSettingsPane(id) end)
            tabs[id] = tab

            local pane = CreateFrame("Frame", nil, page)
            pane:SetPoint("TOPLEFT", 0, -paneTop)
            pane:SetPoint("RIGHT")
            pane:SetHeight(1)
            pane:Hide()
            settingsPanes[id] = pane
        end
        page:SetScript("OnShow", function() SelectSettingsPane(active) end)
    end

    local generalPage = settingsPanes.general
    y = AddHeading(generalPage, 8, L.QuickAccess, L.QuickAccessHelp)
    local minimapButtonCheck
    y, minimapButtonCheck = AddCheck(generalPage, y, L.ShowMinimapButton,
        function() return db.showMinimapButton end, function(value)
            db.showMinimapButton = value
            UpdateMinimapButton()
        end)
    panel.minimapButtonCheck = minimapButtonCheck
    local questTop = y + 12

    local unitFramesPage = pages.unitFrames
    local refreshFrameProperties = {}

    local function BuildFrameSettings()
        local resetDimensionsDialog = "HUDTUNER_RESET_UNIT_FRAME_DIMENSIONS"
        StaticPopupDialogs[resetDimensionsDialog] = {
            text = L.UnitFrameConfirmResetDimensions,
            button1 = L.ConfirmReset,
            button2 = CANCEL,
            OnAccept = function(_, resetDimensions) resetDimensions() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }

        local modes = { { "auto", L.UnitFrameColorAuto }, { "health", L.UnitFrameColorHealth },
            { "reaction", L.UnitFrameColorReaction }, { "fixed", L.UnitFrameColorFixed } }
        local dropdown = CreateFrame("Frame", nil, unitFramesPage, "UIDropDownMenuTemplate")
        dropdown:Hide()

        local function CloseFrameDropdown()
            if UIDROPDOWNMENU_OPEN_MENU == dropdown then CloseDropDownMenus() end
        end

        local function Caption(parent, label, x, top)
            local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            text:SetPoint("TOPLEFT", x, -top)
            text:SetText(label)
            return text
        end

        local function ApplySetting(label)
            panel.unitFramePendingAction = label
            ApplyNativeUnitFrameOptions(nil, true)
        end

        local function Menu(button, items, getValue, setValue)
            local function Refresh()
                local value = getValue()
                for _, item in ipairs(items) do
                    if item[1] == value then button.label:SetText(item[2]); return end
                end
            end
            button:SetScript("OnClick", function(self)
                UIDropDownMenu_Initialize(dropdown, function()
                    for _, item in ipairs(items) do
                        local key, label = unpack(item)
                        CreateMenuItem(label, getValue() == key, function()
                            setValue(key)
                            Refresh()
                        end)
                    end
                end)
                ToggleDropDownMenu(1, nil, dropdown, self, 0, 0)
            end)
            table.insert(refreshFrameProperties, Refresh)
        end

        local function BuildHealthColor(section, unit, y, availableWidth)
            local function Get(property) return unitFrames.GetOption(db, unit, property) end
            local function Set(property, value)
                unitFrames.SetOption(db, unit, property, value)
                ApplySetting(L.UnitFrameHealthColor)
            end
            Caption(section, L.UnitFrameHealthColor, 12, y)
            y = y + 32
            local mode = AddButton(section, "", "dropdown", true)
            mode:SetSize(144, 28)
            mode:SetPoint("TOPLEFT", 12, -y + 14)
            local fixed = AddButton(section, L.UnitFramePickColor, "quiet")
            fixed:SetSize(99, 28)
            local inline = availableWidth >= 270
            if inline then
                fixed:SetPoint("LEFT", mode, "RIGHT", 8, 0)
            else
                fixed:SetPoint("TOPLEFT", mode, "BOTTOMLEFT", 0, -4)
            end
            local chip = fixed:CreateTexture(nil, "ARTWORK")
            chip:SetSize(12, 12)
            chip:SetPoint("LEFT", 7, 0)
            fixed.label:ClearAllPoints()
            fixed.label:SetPoint("LEFT", chip, "RIGHT", 4, 0)

            local function RefreshSwatch()
                fixed:SetShown(Get("colorMode") == "fixed")
                chip:SetColorTexture(unitFrames.FixedColor(db, unit))
            end
            table.insert(refreshFrameProperties, RefreshSwatch)
            Menu(mode, modes, function() return Get("colorMode") end, function(value)
                Set("colorMode", value)
                RefreshSwatch()
            end)
            fixed:SetScript("OnClick", function()
                local r, g, b = unitFrames.FixedColor(db, unit)
                local previous = Get("fixedColor")
                local opening = true
                ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
                    swatchFunc = function()
                        if opening then return end
                        local nr, ng, nb = ColorPickerFrame:GetColorRGB()
                        Set("fixedColor", ("%02X%02X%02X"):format(math.floor(nr * 255 + 0.5),
                            math.floor(ng * 255 + 0.5), math.floor(nb * 255 + 0.5)))
                        RefreshSwatch()
                    end,
                    cancelFunc = function()
                        Set("fixedColor", previous)
                        RefreshSwatch()
                    end,
                })
                opening = false
            end)

            return y + (inline and 24 or 56)
        end

        local function BuildFrameOptions(section, unit, y)
            local check
            y, check = AddCheck(section, y, L.UnitFrameShowIdentity, function()
                return unitFrames.GetOption(db, unit, "identity")
            end, function(value)
                unitFrames.SetOption(db, unit, "identity", value)
                ApplySetting(L.UnitFrameShowIdentity)
            end)
            table.insert(refreshFrameProperties, check.Refresh)
            return y
        end

        local barSettings = {
            health = { property = "health" },
            power = { property = "power" },
            castBar = { property = "casts", timer = true },
            swingBar = { property = "swings", timer = true },
        }
        local function BuildBarOptions(pane, unit, key, y, availableWidth)
            local bar = barSettings[key]
            if not bar then return y end

            local check
            y, check = AddCheck(pane, y, L.UnitFrameBarVisible, function()
                return unitFrames.GetOption(db, unit, bar.property)
            end, function(value)
                unitFrames.SetOption(db, unit, bar.property, value)
                ApplySetting(L.UnitFrameBarVisible)
            end)
            table.insert(refreshFrameProperties, check.Refresh)
            if key == "health" then y = BuildHealthColor(pane, unit, y, availableWidth) end
            if key == "swingBar" then
                local hint = Caption(pane, L.UnitFrameSwingDetails, 12, y)
                hint:SetPoint("RIGHT", pane, "RIGHT", -12, 0)
                hint:SetJustifyH("LEFT")
                hint:SetTextColor(unpack(colors.muted))
                y = y + 38
            end

            Caption(pane, L.UnitFrameTextFormat, 12, y)
            local selector = AddButton(pane, "", "dropdown", true)
            selector:SetSize(math.min(225, math.max(120, availableWidth - 24)), 28)
            selector:SetPoint("TOPLEFT", 12, -y - 18)
            Menu(selector, {
                { "none", L.UnitFrameTextNone },
                { "percent", bar.timer and L.UnitFrameTextTime or L.UnitFrameShowPercents },
                { "amount", bar.timer and L.UnitFrameTextName or L.UnitFrameShowAmounts },
                { "both", L.UnitFrameTextBoth },
            }, function()
                return unitFrames.GetTextMode(db, unit, key)
            end, function(value)
                unitFrames.SetOption(db, unit, key .. "Text", value)
                ApplySetting(L.UnitFrameTextFormat)
            end)
            return y + 58
        end

        local textStyles = {
            { "clean", L.UnitFrameCleanText },
            { "shadow", L.UnitFrameShadowText },
            { "outline", L.UnitFrameOutlineText },
        }

        local function BuildStyleSelector(pane, unit, label, property, kind, inherit, y)
            Caption(pane, label, 12, y)
            local selector = AddButton(pane, "", "dropdown", true)
            selector:SetHeight(28)
            selector:SetPoint("TOPLEFT", 12, -y - 18)
            selector:SetPoint("TOPRIGHT", -12, -y - 18)

            local function Choices()
                return kind and unitFrames.MediaChoices(kind, inherit) or textStyles
            end
            local function Get()
                return unitFrames.GetOption(db, unit, property)
            end
            local function Refresh()
                local value = Get()
                for _, item in ipairs(Choices()) do
                    if item[1] == value then
                        selector.label:SetText(item[2])
                        return
                    end
                end
                selector.label:SetText(L.UnitFrameUnavailableMedia:format(value))
            end

            selector:SetScript("OnClick", function(self)
                CloseFrameDropdown()
                local selectedValue = Get()
                local selectedIndex
                local menuFrame = MenuUtil.CreateContextMenu(self, function(_, menu)
                    menu:SetScrollMode(260)
                    for index, item in ipairs(Choices()) do
                        local value, name, texture = unpack(item)
                        if value == selectedValue then selectedIndex = index end
                        local row = menu:CreateRadio(name, function() return Get() == value end, function()
                            unitFrames.SetOption(db, unit, property, value)
                            Refresh()
                            ApplySetting(label)
                        end)
                        if texture then
                            row:AddInitializer(function(button)
                                local swatch = button:AttachTexture()
                                swatch:SetPoint("RIGHT", -5, 0)
                                swatch:SetSize(54, 9)
                                swatch:SetTexture(texture)
                                swatch:SetVertexColor(0.22, 0.72, 0.79)
                                local text = button.fontString
                                return math.max(224, text and text:GetUnboundedStringWidth() + 90 or 0), 22
                            end)
                        end
                    end
                end)

                ScrollMenuToCurrent(menuFrame, selectedIndex)
            end)
            Refresh()
            return y + 54, Refresh
        end

        local function BuildFrameInspector(section, unit)
            local inspectorNavWidth = initialContentWidth >= 490 and 182 or 150
            local paneWidth = initialContentWidth - inspectorNavWidth - 20
            local twoColumns = paneWidth >= 560
            local columnWidth = twoColumns and (paneWidth - 10) / 2 or paneWidth
            local targets = {}
            for _, group in ipairs(unitFrames.dimensionGroups) do
                if group.columns then
                    for _, row in ipairs(group.rows) do
                        if not row.playerOnly or unit == "player" then
                            targets[#targets + 1] = {
                                key = row.key, label = row.label,
                                fields = row.fields, labels = group.columns,
                            }
                        end
                    end
                else
                    local fields, labels = {}, {}
                    for _, row in ipairs(group.rows) do
                        fields[#fields + 1] = row.fields[1]
                        labels[#labels + 1] = row.label
                    end
                    targets[#targets + 1] = { key = group.key, label = group.title, fields = fields, labels = labels }
                end
            end

            local tabs, panes, refreshes = {}, {}, {}
            local selected = "frame"
            local function SizeSection()
                section.contentHeight = math.max(54 + #targets * 32, panes[selected]:GetHeight() + 12)
                if section:IsVisible() then
                    content:SetHeight(section.contentHeight)
                    UpdateScrollBar()
                end
            end
            function section.SelectedElement() return selected end
            local function Select(key)
                selected = key
                for id, tab in pairs(tabs) do
                    SetSelected(tab, id == key)
                    panes[id]:SetShown(id == key)
                end
                for _, refresh in ipairs(refreshes) do refresh() end
                SizeSection()
                scroll:SetVerticalScroll(0)
                panel.RefreshUnitFramePreview()
            end
            section.SelectElement = Select

            local function Control(pane, field, label, y, canAdjust)
                local valueLabel = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                valueLabel:SetPoint("TOPRIGHT", -12, -y)
                Caption(pane, label, 12, y)

                local slider = CreateFrame("Slider", nil, pane)
                slider:SetOrientation("HORIZONTAL")
                slider:SetPoint("TOPLEFT", 45, -y - 19)
                slider:SetPoint("TOPRIGHT", -45, -y - 19)
                slider:SetHeight(24)
                slider:EnableMouse(true)
                slider:SetMinMaxValues(field.min, field.max)
                slider:SetValueStep(1)
                slider:SetObeyStepOnDrag(true)
                slider:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
                local thumb = slider:GetThumbTexture()
                thumb:SetSize(10, 14)
                thumb:SetVertexColor(unpack(colors.accent))
                local track = slider:CreateTexture(nil, "BACKGROUND")
                track:SetPoint("LEFT")
                track:SetPoint("RIGHT")
                track:SetHeight(4)
                track:SetColorTexture(unpack(colors.border))
                local fill = slider:CreateTexture(nil, "BORDER")
                fill:SetPoint("LEFT", track, "LEFT")
                fill:SetPoint("RIGHT", thumb, "CENTER")
                fill:SetHeight(4)
                fill:SetColorTexture(unpack(colors.accent))

                local decrease = AddButton(pane, L.UnitFrameDecrease)
                local increase = AddButton(pane, L.UnitFrameIncrease)
                decrease:SetSize(25, 24)
                increase:SetSize(25, 24)
                decrease:SetPoint("RIGHT", slider, "LEFT", -7, 0)
                increase:SetPoint("LEFT", slider, "RIGHT", 7, 0)

                local function Maximum()
                    if field.auto then return math.min(field.max, unitFrames.GetOption(db, unit, "width") - 2) end
                    return field.max
                end
                local refreshing, manual, autoCheck
                local function Refresh(reset)
                    if reset then manual = nil end
                    refreshing = true
                    local stored = unitFrames.GetOption(db, unit, field.key)
                    local limit = Maximum()
                    local auto = field.auto == true and stored == 0
                    local value = auto and limit or math.min(stored, limit)
                    slider:SetMinMaxValues(field.min, limit)
                    slider:SetValue(value)
                    local available = not canAdjust or canAdjust()
                    local adjustable = available and not auto
                    slider:EnableMouse(adjustable)
                    slider:SetAlpha(adjustable and 1 or 0.45)
                    decrease:SetEnabled(adjustable and value > field.min)
                    increase:SetEnabled(adjustable and value < limit)
                    decrease:SetAlpha(adjustable and value > field.min and 1 or 0.45)
                    increase:SetAlpha(adjustable and value < limit and 1 or 0.45)
                    local formatted = field.percent and ("%d%%"):format(value) or tostring(value)
                    valueLabel:SetText(auto and L.UnitFrameAutoValue:format(value) or formatted)
                    valueLabel:SetAlpha(available and 1 or 0.45)
                    if autoCheck then autoCheck.Refresh() end
                    refreshing = false
                end
                local function Change(value)
                    if not refreshing and (not canAdjust or canAdjust())
                        and value ~= unitFrames.GetOption(db, unit, field.key) then
                        unitFrames.SetOption(db, unit, field.key, value)
                        -- Updating the frame width also changes the limits of its individual bars.
                        if field.key == "width" then
                            for _, refresh in ipairs(refreshes) do refresh() end
                        else
                            Refresh()
                        end
                        ApplySetting(label)
                    end
                end

                slider:SetScript("OnValueChanged", function(_, value) Change(math.floor(value + 0.5)) end)
                local function Nudge(step)
                    local stored = unitFrames.GetOption(db, unit, field.key)
                    if field.auto and stored == 0 then return end
                    local value = math.min(stored, Maximum())
                    Change(math.max(field.min, math.min(Maximum(), value + step)))
                end
                decrease:SetScript("OnClick", function() Nudge(-1) end)
                increase:SetScript("OnClick", function() Nudge(1) end)
                if field.auto then
                    local tail
                    tail, autoCheck = AddCheck(pane, y + 54, L.UnitFrameAutoWidth, function()
                        return unitFrames.GetOption(db, unit, field.key) == 0
                    end, function(auto)
                        if auto then
                            manual = unitFrames.GetOption(db, unit, field.key)
                            Change(0)
                        else
                            Change(math.min(manual or Maximum(), Maximum()))
                        end
                    end)
                    y = tail - 8
                else
                    y = y + 62
                end
                refreshes[#refreshes + 1] = Refresh
                table.insert(refreshFrameProperties, Refresh)
                Refresh()
                return y, Refresh
            end

            for index, target in ipairs(targets) do
                local key = target.key
                local tab = AddSelectionRow(section, target.label)
                tab:SetSize(inspectorNavWidth, 29)
                tab.activeMark:SetHeight(23)
                tab:SetPoint("TOPLEFT", 4, -8 - (index - 1) * 32)
                tab:SetScript("OnClick", function() Select(key) end)
                tabs[key] = tab

                local pane = CreateFrame("Frame", nil, section)
                pane:SetPoint("TOPLEFT", inspectorNavWidth + 14, -6)
                pane:SetPoint("TOPRIGHT", -6, -6)
                ColorTexture(pane, "BACKGROUND", colors.card)
                panes[key] = pane
                local heading = Caption(pane, target.label, 12, 11)
                heading:SetFontObject(GameFontHighlight)

                local left = CreateFrame("Frame", nil, pane)
                left:SetPoint("TOPLEFT", 0, -36)
                local right = CreateFrame("Frame", nil, pane)
                if twoColumns then
                    left:SetPoint("TOPRIGHT", pane, "TOP", -5, -36)
                    right:SetPoint("TOPLEFT", pane, "TOP", 5, -36)
                    right:SetPoint("TOPRIGHT", 0, -36)
                else
                    left:SetPoint("RIGHT")
                    right:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 0, -4)
                    right:SetPoint("RIGHT")
                end

                local y = 0
                local function Style(label, property, kind, inherit)
                    local refresh
                    y, refresh = BuildStyleSelector(left, unit, label, property, kind, inherit, y)
                    refreshes[#refreshes + 1] = refresh
                    table.insert(refreshFrameProperties, refresh)
                end
                if key == "frame" then
                    y = BuildFrameOptions(left, unit, y)
                    Style(L.UnitFrameBarTexture, "texture", "statusbar")
                elseif key == "text" then
                    Style(L.UnitFrameFont, "font", "font")
                    Style(L.UnitFrameTextStyle, "textStyle")
                else
                    y = BuildBarOptions(left, unit, key, y, columnWidth)
                    Style(L.UnitFrameTexture, key .. "Texture", "statusbar", true)
                end
                left:SetHeight(math.max(1, y))

                local fieldsBottom = 0
                for fieldIndex, field in ipairs(target.fields) do
                    fieldsBottom = Control(right, field, target.labels[fieldIndex], fieldsBottom)
                end
                if key == "frame" then
                    local hint = Caption(right, L.UnitFrameDimensionsHelp, 12, fieldsBottom)
                    hint:SetPoint("RIGHT", right, "RIGHT", -12, 0)
                    hint:SetJustifyH("LEFT")
                    hint:SetTextColor(unpack(colors.muted))
                    fieldsBottom = fieldsBottom + 36
                elseif key == "health" then
                    local check, refreshThreshold
                    local function CriticalEnabled() return unitFrames.GetOption(db, unit, "criticalHealth") end
                    fieldsBottom, check = AddCheck(right, fieldsBottom + 8, L.UnitFrameCriticalHealth,
                        CriticalEnabled, function(value)
                            unitFrames.SetOption(db, unit, "criticalHealth", value)
                            refreshThreshold()
                            ApplySetting(L.UnitFrameCriticalHealth)
                        end)
                    table.insert(refreshFrameProperties, check.Refresh)
                    fieldsBottom, refreshThreshold = Control(right, unitFrames.criticalHealthThreshold,
                        L.UnitFrameCriticalHealthThreshold, fieldsBottom, CriticalEnabled)
                end
                right:SetHeight(math.max(1, fieldsBottom))
                pane:SetHeight(44 + (twoColumns and math.max(y, fieldsBottom) or y + 4 + fieldsBottom))
                pane:SetShown(key == selected)
                SetSelected(tab, key == selected)
            end

            local reset = AddButton(section, L.UnitFrameResetDimensions, "quiet")
            reset:SetSize(inspectorNavWidth, 28)
            reset:SetPoint("TOPLEFT", 4, -16 - #targets * 32)
            reset:SetScript("OnClick", function()
                local unitLabel = unit == "player" and L.UnitFramePlayer or L.UnitFrameTarget
                StaticPopup_Show(resetDimensionsDialog, unitLabel, nil, function()
                    unitFrames.ResetDimensions(db, unit)
                    for _, refresh in ipairs(refreshes) do refresh(true) end
                    ApplySetting(L.UnitFrameResetDimensions)
                end)
            end)
            SizeSection()
        end

        local unitTabs, unitViews = {}, {}
        local RefreshSection
        local selectedUnit = db.showMinimalTargetFrame and not db.showMinimalPlayerFrame and "target" or "player"
        local unitKeys = { player = "showMinimalPlayerFrame", target = "showMinimalTargetFrame" }
        local compactTop = 40
        local previewHeight = math.max(62, math.min(112, height - 310))
        local headerBottom = compactTop + 24 + previewHeight + 33
        local samples = { player = { kind = "idle", percent = 94 }, target = { kind = "npc", percent = 94 } }

        local function NewSection()
            local section = CreateFrame("Frame", nil, unitFramesPage)
            section:SetPoint("TOPLEFT")
            section:SetPoint("RIGHT")
            section:SetHeight(1)
            return section
        end

        local pending = Caption(unitFramesHeader, L.AfterCombat, 6, 0)
        pending:SetTextColor(unpack(colors.accent))
        pending:SetShown(unitFrameAppearancePending == true)
        panel.unitFramesStatus = pending

        local unitHeader = CreateFrame("Frame", nil, unitFramesHeader)
        unitHeader:SetPoint("TOPLEFT", 0, -compactTop)
        unitHeader:SetPoint("RIGHT")
        unitHeader:SetHeight(headerBottom - compactTop)
        local _, compactCheck = AddCheck(unitHeader, 0, L.UseCompactFrame, function()
            return db[unitKeys[selectedUnit]]
        end, function(value)
            db[unitKeys[selectedUnit]] = value
            panel.unitFramePendingAction = L.UseCompactFrame
            ApplyNativeUnitFrameOptions()
        end)
        table.insert(refreshFrameProperties, compactCheck.Refresh)

        local previewCard = CreateFrame("Frame", nil, unitHeader)
        previewCard:SetPoint("TOPLEFT", 4, -24)
        previewCard:SetPoint("RIGHT", -6, 0)
        previewCard:SetHeight(previewHeight)
        ColorTexture(previewCard, "BACKGROUND", colors.card)
        local previewLabel = Caption(previewCard, L.UnitFramePreview, 10, 7)
        previewLabel:SetTextColor(unpack(colors.muted))
        local preview = CreateFrame("Frame", nil, previewCard)
        preview:SetPoint("CENTER", previewCard, "CENTER", 0, -7)
        local previewOutline = CreateFrame("Frame", nil, preview, "BackdropTemplate")
        previewOutline:SetFrameLevel(preview:GetFrameLevel() + 8)
        previewOutline:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        previewOutline:SetBackdropBorderColor(unpack(colors.accent))
        previewOutline:Hide()
        local place = AddButton(previewCard, L.UnitFramePlace, "quiet")
        place:SetSize(118, 23)
        place:SetPoint("TOPRIGHT", -5, -2)
        place:SetScript("OnClick", function() editHud:GetScript("OnClick")(editHud) end)

        local sampleMenus = {}
        for _, unitID in ipairs(unitFrames.units) do
            local unit = unitID
            local menu = AddButton(unitHeader, "", "dropdown", true)
            menu:SetSize(148, 24)
            menu:SetPoint("TOPLEFT", previewCard, "BOTTOMLEFT", 0, -4)
            local options = unit == "player" and {
                { "idle", L.UnitFrameSampleIdle }, { "cast", L.UnitFrameSampleCast },
            } or {
                { "npc", L.UnitFrameSampleHostile }, { "mage", L.UnitFrameSampleMageOption }, { "cast", L.UnitFrameSampleCast },
            }
            options[#options + 1] = { "critical", L.UnitFrameSampleCritical }
            local sample = samples[unit]
            Menu(menu, options, function() return sample.kind end, function(kind)
                if kind == "critical" then
                    sample.regularPercent = sample.regularPercent or sample.percent
                    local threshold = unitFrames.GetOption(db, unit, "criticalHealthThreshold")
                    sample.percent = math.max(1, threshold - 5)
                elseif sample.kind == "critical" then
                    sample.percent, sample.regularPercent = sample.regularPercent, nil
                end
                sample.kind = kind
                panel.RefreshUnitFramePreview()
            end)
            sampleMenus[unit] = menu
        end
        local sampleHealth = CreateFrame("Slider", nil, unitHeader, "OptionsSliderTemplate")
        sampleHealth:SetWidth(105)
        sampleHealth:SetPoint("TOPRIGHT", previewCard, "BOTTOMRIGHT", -3, -7)
        sampleHealth:SetMinMaxValues(0, 100)
        sampleHealth:SetValueStep(1)
        sampleHealth:SetObeyStepOnDrag(true)
        local sampleHealthLabel = unitHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sampleHealthLabel:SetPoint("RIGHT", sampleHealth, "LEFT", -8, 0)
        local refreshingSample
        sampleHealth:SetScript("OnValueChanged", function(_, value)
            if refreshingSample or not samples[selectedUnit] then return end
            samples[selectedUnit].percent = math.floor(value + 0.5)
            panel.RefreshUnitFramePreview()
        end)

        local sampleButtons = {}
        for key in pairs(barSettings) do
            local bar = key
            local button = CreateFrame("Button", nil, preview)
            button:SetFrameLevel(preview:GetFrameLevel() + 9)
            AddHoverBorder(button)
            button:SetScript("OnClick", function()
                if selectedUnit == "blizzard" then return end
                CloseFrameDropdown()
                unitViews[selectedUnit].SelectElement(bar)
            end)
            sampleButtons[bar] = button
        end

        function panel.RefreshUnitFrameStates()
            local editing = EditModeManagerFrame and EditModeManagerFrame:IsShown()
            for _, unit in ipairs(unitFrames.units) do
                local tab = unitTabs[unit]
                if tab and tab.status then
                    local hidden = unit == "player" and db.hideNativePlayerFrame == true
                        or unit == "target" and db.hideNativeTargetFrame == true
                    local status = L.UnitFrameStatusBlizzard
                    if not editing then
                        if unitFrames.IsActive(unit) then status = L.UnitFrameStatusCompact
                        elseif hidden then status = L.UnitFrameStatusHidden end
                    end
                    tab.status:SetText(status)
                end
            end
        end

        function panel.RefreshUnitFramePreview()
            if not unitViews[selectedUnit] or not unitFramesPage:IsVisible() then return end
            local selected = unitViews[selectedUnit].SelectedElement()
            local sample = samples[selectedUnit]
            local sampleOnly = unitFrames.BuildPreview(preview, selectedUnit, db, selected, sample)
            for unit, menu in pairs(sampleMenus) do menu:SetShown(unit == selectedUnit) end
            local showHealth = preview.health:IsShown() and (sample.kind == "critical" or selected == "health"
                or unitFrames.GetOption(db, selectedUnit, "colorMode") == "health"
                or unitFrames.GetOption(db, selectedUnit, "criticalHealth"))
            sampleHealth:SetShown(showHealth)
            sampleHealthLabel:SetShown(showHealth)
            if showHealth then
                refreshingSample = true
                sampleHealth:SetValue(sample.percent)
                local healthFormat = previewCard:GetWidth() < 410 and "%d%%" or L.UnitFrameSampleHealth
                sampleHealthLabel:SetText(healthFormat:format(sample.percent))
                refreshingSample = false
            end
            for key, button in pairs(sampleButtons) do
                local region = preview[key]
                button:ClearAllPoints()
                button:SetAllPoints(region)
                button:SetShown(region:IsShown())
            end
            local availableWidth = math.max(64, previewCard:GetWidth() - 18)
            local width, height = preview:GetWidth(), preview:GetHeight()
            preview:SetScale(math.min(1, availableWidth / width, (previewHeight - 26) / height))
            local bar = selected and selected ~= "frame" and selected ~= "text" and preview[selected]
            previewOutline:SetShown(bar and bar:IsShown() or false)
            if previewOutline:IsShown() then
                previewOutline:ClearAllPoints()
                previewOutline:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 2)
                previewOutline:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 2, -2)
            end
            if bar or selected == "frame" then
                local measured = bar or preview
                local format = sampleOnly and L.UnitFramePreviewHidden or L.UnitFramePreviewDimensions
                previewLabel:SetText(format:format(math.floor(measured:GetWidth() + 0.5),
                    math.floor(measured:GetHeight() + 0.5)))
            else
                previewLabel:SetText(L.UnitFramePreview)
            end
            place:SetEnabled(unitFrames.IsActive(selectedUnit))
            place:SetAlpha(unitFrames.IsActive(selectedUnit) and 1 or 0.42)
        end
        previewCard:HookScript("OnSizeChanged", panel.RefreshUnitFramePreview)

        for _, unit in ipairs(unitFrames.units) do
            local inspector = NewSection()
            inspector:Hide()
            BuildFrameInspector(inspector, unit)
            unitViews[unit] = inspector
        end

        local blizzard = NewSection()
        local y = AddHeading(blizzard, 0, L.BlizzardUnitFrames, L.BlizzardUnitFramesHelp)
        for _, entry in ipairs({ { L.HideNativePlayerFrame, "hideNativePlayerFrame" },
            { L.HideNativeTargetFrame, "hideNativeTargetFrame" } }) do
            local label, key = unpack(entry)
            local check
            y, check = AddCheck(blizzard, y, label, function() return db[key] end, function(value)
                db[key] = value
                ApplyNativeUnitFrameOptions()
            end)
            table.insert(refreshFrameProperties, check.Refresh)
        end
        blizzard.contentHeight = y + 16

        local function SizeHeader()
            local bottom = selectedUnit == "blizzard" and compactTop or headerBottom
            pending:ClearAllPoints()
            pending:SetPoint("TOPLEFT", 6, -bottom - 4)
            pending:SetPoint("RIGHT", -6, 0)
            pending:SetJustifyH("LEFT")
            unitFramesHeader:SetHeight(bottom + (pending:IsShown() and 20 or 0))
        end
        panel.SizeUnitFramesHeader = SizeHeader

        RefreshSection = function(resetScroll)
            local showCompact = selectedUnit ~= "blizzard"
            SizeHeader()
            for id, button in pairs(unitTabs) do SetSelected(button, id == selectedUnit) end
            for id, section in pairs(unitViews) do section:SetShown(id == selectedUnit) end
            unitHeader:SetShown(showCompact)
            blizzard:SetShown(not showCompact)
            local current = showCompact and unitViews[selectedUnit] or blizzard
            unitFramesPage.contentHeight = current.contentHeight
            content:SetHeight(current.contentHeight)
            compactCheck.Refresh()
            panel.RefreshUnitFrameStates()
            panel.RefreshUnitFramePreview()
            if resetScroll then scroll:SetVerticalScroll(0) end
            UpdateScrollBar()
        end

        local function AddFrameTab(tabs, id, label, size, x, top, selectTab)
            local tab = AddSelectionRow(unitFramesHeader, label)
            local unit = id == "player" or id == "target"
            tab:SetSize(size, unit and 37 or 30)
            tab:SetPoint("TOPLEFT", x, -top)
            if unit then
                tab.label:ClearAllPoints()
                tab.label:SetPoint("TOPLEFT", 10, -2)
                tab.label:SetPoint("BOTTOMRIGHT", -8, 15)
                tab.status = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                tab.status:SetPoint("BOTTOMLEFT", 10, 3)
                tab.status:SetTextColor(unpack(colors.muted))
            end
            tab:SetScript("OnClick", function()
                CloseFrameDropdown()
                selectTab(id)
                RefreshSection(true)
            end)
            tabs[id] = tab
        end

        local function SelectUnit(id) selectedUnit = id end
        local unitTabWidth = math.min(94, math.floor((initialContentWidth - 16) / 3))
        AddFrameTab(unitTabs, "player", L.UnitFramePlayer, unitTabWidth, 4, 0, SelectUnit)
        AddFrameTab(unitTabs, "target", L.UnitFrameTarget, unitTabWidth, unitTabWidth + 8, 0, SelectUnit)
        AddFrameTab(unitTabs, "blizzard", L.UnitFrameBlizzardTab, unitTabWidth, 2 * unitTabWidth + 12, 0, SelectUnit)
        unitFramesPage:HookScript("OnShow", function() RefreshSection(false) end)
        unitFramesPage:HookScript("OnHide", function()
            CloseFrameDropdown()
            StaticPopup_Hide(resetDimensionsDialog)
        end)
    end

    BuildFrameSettings()

    y = AddHeading(generalPage, questTop, L.Quests,
        L.QuestsHelp)
    local hideQuestTrackerCheck
    y, hideQuestTrackerCheck = AddCheck(generalPage, y, L.HideQuestTracker,
        function() return db.hideBlizzardQuestTracker end, function(value)
            db.hideBlizzardQuestTracker = value
            ApplyQuestTrackerVisibility()
        end)
    local questTrackerStatus = generalPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    questTrackerStatus:SetPoint("TOPLEFT", 28, -y)
    questTrackerStatus:SetText(L.AfterCombat)
    questTrackerStatus:SetTextColor(unpack(colors.accent))
    questTrackerStatus:SetShown(questTrackerPending and true or false)
    panel.questTrackerStatus = questTrackerStatus
    generalPage.contentHeight = y + 30

    local performancePage = settingsPanes.performance
    y = AddHeading(performancePage, 8, L.Performance,
        L.PerformanceHelp)
    local performanceChecks = {}
    local function AddPerformanceCheck(key, label)
        y, performanceChecks[key] = AddCheck(performancePage, y, label,
            function() return db[key] end, function(value)
                db[key] = value
                UpdatePerformance()
            end)
    end
    AddPerformanceCheck("showPerformance", L.ShowPerformance)
    AddPerformanceCheck("showFPS", L.ShowFPS)
    AddPerformanceCheck("showHome", L.ShowHomeLatency)
    AddPerformanceCheck("showWorld", L.ShowWorldLatency)
    y = AddRowLabel(performancePage, y + 8, L.DisplaySize)
    local scaleSlider = CreateFrame("Slider", nil, performancePage, "OptionsSliderTemplate")
    scaleSlider:SetPoint("TOPLEFT", 8, -y)
    scaleSlider:SetWidth(math.max(220, math.min(360, content:GetWidth() - 70)))
    scaleSlider:SetMinMaxValues(0.75, 1.5)
    scaleSlider:SetValueStep(0.05)
    scaleSlider:SetObeyStepOnDrag(true)
    local scaleLabel = performancePage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleLabel:SetPoint("LEFT", scaleSlider, "RIGHT", 12, 0)
    scaleLabel:SetTextColor(unpack(colors.accent))
    scaleSlider:SetScript("OnValueChanged", function(_, value)
        SavePerformancePosition(performance)
        db.performanceScale = math.floor(value * 20 + 0.5) / 20
        performance:SetScale(db.performanceScale)
        PositionPerformance()
        scaleLabel:SetText(string.format("%.0f%%", db.performanceScale * 100))
    end)
    local moveButton = AddButton(performancePage, L.MoveOrLockDisplay)
    moveButton:SetSize(174, 28)
    moveButton:SetPoint("TOPLEFT", 8, -y - 40)
    moveButton:SetScript("OnClick", function()
        panel:Hide()
        TogglePerformanceMover()
    end)
    local resetButton = AddButton(performancePage, L.ResetPosition)
    resetButton:SetSize(152, 28)
    if initialContentWidth >= 360 then
        resetButton:SetPoint("LEFT", moveButton, "RIGHT", 8, 0)
    else
        resetButton:SetPoint("TOPLEFT", moveButton, "BOTTOMLEFT", 0, -8)
    end
    resetButton:SetScript("OnClick", ResetPerformancePosition)
    performancePage.contentHeight = y + 110

    local barPreview = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    barPreview:SetFrameStrata("HIGH")
    barPreview:EnableMouse(false)
    barPreview:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
    barPreview:SetBackdropBorderColor(unpack(colors.accent))
    barPreview:Hide()

    local function PreviewBar(name)
        barPreview:Hide()
        local frame = _G[name]
        if not frame or not frame:IsVisible() then return end
        local left, bottom, width, height = frame:GetRect()
        if not left or not bottom or not width or not height or width <= 0 or height <= 0 then return end
        local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        barPreview:ClearAllPoints()
        barPreview:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale - 3, bottom * scale - 3)
        barPreview:SetSize(width * scale + 6, height * scale + 6)
        barPreview:Show()
    end

    local undoGroupChange
    local undoButton = AddButton(barPage, L.Undo, "primary")
    undoButton:SetSize(82, 24)
    undoButton:SetPoint("TOPRIGHT", -4, -4)
    undoButton:Hide()
    local groupNotice = barPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    groupNotice:SetPoint("TOPLEFT", 4, -42)
    groupNotice:SetPoint("TOPRIGHT", barPage, "TOPRIGHT", -4, -42)
    groupNotice:SetJustifyH("LEFT")
    groupNotice:SetTextColor(unpack(colors.accent))

    local function SetGroupUndo(message, action)
        undoGroupChange = action
        undoButton:SetShown(action ~= nil)
        groupNotice:SetText(message or "")
    end

    undoButton:SetScript("OnClick", function()
        if not undoGroupChange then return end
        undoGroupChange()
        SetGroupUndo(L.ChangeUndone)
        RefreshGroupUI()
    end)

    local selectorWidth = initialContentWidth < 435 and 106 or 142
    local selectorStartY = 64
    local groupRowHeight = 34
    local editorLeft = selectorWidth + 12
    local editorInset = 12

    local groupListTitle = barPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    groupListTitle:SetPoint("TOPLEFT", 4, -selectorStartY - 8)
    groupListTitle:SetText(L.Groups)
    groupListTitle:SetTextColor(unpack(colors.muted))

    local addGroup = AddButton(barPage, L.CreateGroup, "primary")
    addGroup:SetSize(66, 24)
    addGroup:SetPoint("TOPRIGHT", barPage, "TOPLEFT", selectorWidth, -selectorStartY)

    local selectedGroupID
    local groupNameInput
    local groupButtons = {}
    for id = 1, 8 do
        local button = AddSelectionRow(barPage, L.GroupName:format(id))
        button:SetSize(selectorWidth, 30)
        button:SetScript("OnClick", function()
            groupNameInput:ClearFocus()
            selectedGroupID = id
            RefreshGroupUI()
        end)
        groupButtons[id] = button
    end

    local groupEditor = CreateFrame("Frame", nil, barPage, "BackdropTemplate")
    groupEditor:SetPoint("TOPLEFT", editorLeft, -selectorStartY)
    groupEditor:SetPoint("RIGHT", barPage, "RIGHT", -4, 0)
    groupEditor:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    groupEditor:SetBackdropColor(unpack(colors.card))
    groupEditor:SetBackdropBorderColor(unpack(colors.border))

    local nameLabel = groupEditor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameLabel:SetPoint("TOPLEFT", editorInset, -14)
    nameLabel:SetText(L.GroupNameLabel)
    nameLabel:SetTextColor(unpack(colors.muted))

    groupNameInput = CreateFrame("EditBox", nil, groupEditor)
    groupNameInput:SetPoint("TOPLEFT", editorInset, -32)
    groupNameInput:SetPoint("TOPRIGHT", groupEditor, "TOPRIGHT", -80, -32)
    groupNameInput:SetHeight(26)
    groupNameInput:SetFontObject(GameFontHighlight)
    groupNameInput:SetTextInsets(8, 8, 0, 0)
    groupNameInput:SetMaxLetters(32)
    groupNameInput:SetAutoFocus(false)
    ColorTexture(groupNameInput, "BACKGROUND", colors.row)

    local saveNameButton = AddButton(groupEditor, L.Save, "quiet")
    saveNameButton:SetSize(68, 26)
    saveNameButton:SetPoint("LEFT", groupNameInput, "RIGHT", 4, 0)

    local function SaveGroupName()
        local id = selectedGroupID
        if not id then return end
        local input = groupNameInput:GetText()
        local value = CleanGroupName(input)
        if not value and input:match("%S") then
            groupNameInput:SetText(GroupDisplayName(id))
            groupNameInput:ClearFocus()
            return
        end
        if value == L.GroupName:format(id) then value = nil end
        if value ~= db.groupNames[id] then
            db.groupNames[id] = value
            SetGroupUndo()
        end
        groupNameInput:ClearFocus()
        RefreshGroupUI()
    end
    groupNameInput:SetScript("OnEnterPressed", SaveGroupName)
    groupNameInput:SetScript("OnEscapePressed", function(self)
        self:SetText(GroupDisplayName(selectedGroupID))
        self:ClearFocus()
    end)
    saveNameButton:SetScript("OnClick", SaveGroupName)
    groupEditor:HookScript("OnHide", function() groupNameInput:ClearFocus() end)

    local policyLabel = groupEditor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    policyLabel:SetPoint("TOPLEFT", editorInset, -64)
    policyLabel:SetText(L.Visibility)
    policyLabel:SetTextColor(unpack(colors.muted))
    local policyButton = AddButton(groupEditor, "", "dropdown", true)
    policyButton:SetSize(176, 28)
    policyButton.label:SetTextColor(unpack(colors.accent))
    policyButton:SetPoint("TOPLEFT", editorInset, -79)
    local policyDropdown = CreateFrame("Frame", nil, groupEditor, "UIDropDownMenuTemplate")
    policyDropdown:Hide()
    UIDropDownMenu_Initialize(policyDropdown, function()
        local id = selectedGroupID
        if not id then return end
        for _, item in ipairs(groupPolicies) do
            local key, label = item.key, item.label
            CreateMenuItem(label, db.groups[id] == key, function()
                SetGroupUndo()
                db.groups[id] = key
                RefreshGroupUI()
            end)
        end
    end)
    policyButton:SetScript("OnClick", function(self)
        ToggleDropDownMenu(1, nil, policyDropdown, self, 0, 0)
    end)
    groupEditor:SetScript("OnHide", function()
        if UIDROPDOWNMENU_OPEN_MENU == policyDropdown then CloseDropDownMenus() end
    end)
    local deleteGroup = AddButton(groupEditor, L.DeleteGroup, "danger")
    deleteGroup:SetSize(112, 22)
    deleteGroup:SetPoint("TOPRIGHT", -8, -8)
    deleteGroup:SetScript("OnClick", function()
        local id = selectedGroupID
        if not id then return end
        local policy, customName = db.groups[id], db.groupNames[id]
        local removed = {}
        for name, assignedGroup in pairs(db.barGroups) do
            if assignedGroup == id then
                removed[name] = true
                db.barGroups[name] = nil
            end
        end
        SetGroupUndo(L.GroupDeleted:format(GroupDisplayName(id)), function()
            db.groups[id], db.groupNames[id] = policy, customName
            for name in pairs(removed) do db.barGroups[name] = id end
            selectedGroupID = id
        end)
        db.groups[id], db.groupNames[id] = nil, nil
        selectedGroupID = nil
        RefreshGroupUI()
    end)

    local availableBars = groupEditor:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    availableBars:SetPoint("TOPLEFT", editorInset, -119)
    availableBars:SetText(L.Bars)
    availableBars:SetTextColor(unpack(colors.muted))
    local membershipGap = 8
    local editorWidth = initialContentWidth - editorLeft - 4
    local membershipColumns = editorWidth >= 372 and 2 or 1
    local membershipWidth =
        (editorWidth - 2 * editorInset - (membershipColumns - 1) * membershipGap) / membershipColumns
    local membershipRowsByBar = {}
    for index, barName in ipairs(names) do
        local name, label = barName, labels[index]
        local rowFrame = CreateFrame("Button", nil, groupEditor)
        local column = (index - 1) % membershipColumns
        local row = math.floor((index - 1) / membershipColumns)
        rowFrame:SetSize(membershipWidth, 30)
        rowFrame:SetPoint("TOPLEFT", editorInset + column * (membershipWidth + membershipGap),
            -135 - row * 34)
        rowFrame.bg = ColorTexture(rowFrame, "BACKGROUND", colors.row)
        AddHoverBorder(rowFrame)

        local check = AddCheckbox(rowFrame)
        check:SetPoint("LEFT", 8, 0)
        check:EnableMouse(false)
        local barLabel = rowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        barLabel:SetPoint("LEFT", check, "RIGHT", 8, 0)
        barLabel:SetTextColor(unpack(colors.text))
        barLabel:SetText(label)
        local stateLabel = rowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        stateLabel:SetPoint("RIGHT", -8, 0)
        stateLabel:SetWidth(membershipWidth * 0.44)
        stateLabel:SetJustifyH("RIGHT")
        stateLabel:SetWordWrap(false)
        stateLabel:SetTextColor(unpack(colors.muted))

        rowFrame:SetScript("OnEnter", function(self)
            local assignedGroup = GroupForBar(name)
            local action = L.ClickToAddBar
            if assignedGroup == selectedGroupID then
                action = L.ClickToRemoveBar
            elseif assignedGroup then
                action = L.ClickToMoveBar:format(GroupDisplayName(assignedGroup))
            end
            PreviewBar(name)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label)
            GameTooltip:AddLine(action, unpack(colors.muted, 1, 3))
            GameTooltip:Show()
        end)
        local function StopPreview()
            barPreview:Hide()
            GameTooltip_Hide()
        end
        rowFrame:SetScript("OnLeave", StopPreview)
        rowFrame:SetScript("OnHide", function(self)
            if GameTooltip:GetOwner() == self then StopPreview() end
        end)
        local rowData = {
            frame = rowFrame,
            state = stateLabel,
            check = check,
        }
        local function ToggleMembership()
            local id = selectedGroupID
            if not id then return end
            local previous = db.barGroups[name]
            SetGroupUndo()
            if previous == id then
                db.barGroups[name] = nil
            else
                db.barGroups[name] = id
                if previous then
                    SetGroupUndo(L.BarMoved:format(label, GroupDisplayName(id)), function()
                        db.barGroups[name] = previous
                    end)
                end
            end
            RefreshGroupUI()
        end
        rowFrame:SetScript("OnClick", ToggleMembership)
        rowFrame:HookScript("OnClick", function(self)
            if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
        end)
        membershipRowsByBar[name] = rowData
    end
    local membershipRows = math.ceil(#names / membershipColumns)
    groupEditor:SetHeight(143 + membershipRows * 34)
    local emptyGroupMessage = barPage:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    emptyGroupMessage:SetPoint("TOPLEFT", groupEditor, "TOPLEFT", 12, -12)
    emptyGroupMessage:SetPoint("RIGHT", barPage, "RIGHT", -8, 0)
    emptyGroupMessage:SetJustifyH("LEFT")
    emptyGroupMessage:SetTextColor(unpack(colors.muted))
    emptyGroupMessage:SetText(L.NoGroups)
    RefreshGroupUI = function()
        if not selectedGroupID or not db.groups[selectedGroupID] then
            selectedGroupID = nil
            for id = 1, 8 do
                if db.groups[id] then
                    selectedGroupID = id
                    break
                end
            end
        end
        local visibleGroupIndex = 0
        for id = 1, 8 do
            local exists = db.groups[id] ~= nil
            local button = groupButtons[id]
            button:SetShown(exists)
            if exists then
                visibleGroupIndex = visibleGroupIndex + 1
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", 0,
                    -(selectorStartY + 30 + (visibleGroupIndex - 1) * groupRowHeight))
                local memberCount = 0
                for _, name in ipairs(names) do
                    if db.barGroups[name] == id then memberCount = memberCount + 1 end
                end
                button.label:SetWordWrap(false)
                button.label:SetText(L.GroupWithCount:format(GroupDisplayName(id), memberCount))
                SetSelected(button, id == selectedGroupID)
            end
        end
        local canAddGroup = FirstAvailableGroupID() ~= nil
        addGroup:SetEnabled(canAddGroup)
        addGroup:SetAlpha(canAddGroup and 1 or 0.42)
        local hasSelection = selectedGroupID ~= nil
        groupEditor:SetShown(hasSelection)
        emptyGroupMessage:SetShown(not hasSelection)
        if hasSelection then
            groupNameInput:SetText(GroupDisplayName(selectedGroupID))
            groupNameInput:SetCursorPosition(0)
            policyButton.label:SetText(GroupPolicyText(db.groups[selectedGroupID]))
            for _, name in ipairs(names) do
                local row = membershipRowsByBar[name]
                local assignedGroup = db.barGroups[name]
                local selected = assignedGroup == selectedGroupID
                row.check:SetChecked(selected)
                local inOtherGroup = assignedGroup ~= nil and not selected
                row.state:SetText(inOtherGroup and GroupDisplayName(assignedGroup) or "")
                local background = selected and colors.activeGroupBar
                    or inOtherGroup and colors.otherGroup or colors.row
                row.frame.bg:SetColorTexture(unpack(background))
            end
        end
        barPage.contentHeight = selectorStartY + 12 + (hasSelection
            and math.max(groupEditor:GetHeight(), 30 + visibleGroupIndex * groupRowHeight) or 70)
        if barPage:IsShown() then
            content:SetHeight(barPage.contentHeight)
            UpdateScrollBar()
        end
    end
    addGroup:SetScript("OnClick", function()
        SetGroupUndo()
        selectedGroupID = CreateGroup()
        RefreshGroupUI()
    end)
    local function BuildProfileSettings(profilePage)
        local y = AddHeading(profilePage, 8, L.Profiles, L.ProfilesHelp)
        local selectedProfile, sourceCharacter
        local actionWidth = math.min(146, math.floor((initialContentWidth - 18) / 3))

        local nameLabel = profilePage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nameLabel:SetPoint("TOPLEFT", 4, -y)
        nameLabel:SetText(L.ProfileName)
        local nameInput = CreateFrame("EditBox", nil, profilePage, "InputBoxTemplate")
        nameInput:SetAutoFocus(false)
        nameInput:SetHeight(28)
        nameInput:SetMaxLetters(96)
        nameInput:SetPoint("TOPLEFT", 8, -y - 18)
        nameInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        local createButton = AddButton(profilePage, L.CreateProfile, "primary")
        createButton:SetSize(actionWidth, 28)
        createButton:SetPoint("TOPRIGHT", -4, -y - 18)
        nameInput:SetPoint("RIGHT", createButton, "LEFT", -12, 0)

        y = y + 58
        local chooseNamed = AddButton(profilePage, L.ChooseProfile, "dropdown", true)
        chooseNamed:SetHeight(30)
        chooseNamed:SetPoint("TOPLEFT", 4, -y)
        local applyButton = AddButton(profilePage, L.ApplyProfile, "primary")
        applyButton:SetSize(actionWidth, 30)
        applyButton:SetPoint("TOPRIGHT", -4, -y)
        chooseNamed:SetPoint("RIGHT", applyButton, "LEFT", -8, 0)

        local updateButton = AddButton(profilePage, L.UpdateProfile)
        updateButton:SetSize(actionWidth, 28)
        updateButton:SetPoint("TOPLEFT", chooseNamed, "BOTTOMLEFT", 0, -8)
        local renameButton = AddButton(profilePage, L.RenameProfile)
        renameButton:SetSize(actionWidth, 28)
        renameButton:SetPoint("LEFT", updateButton, "RIGHT", 8, 0)
        local profileChange = profilePage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        profileChange:SetPoint("TOPLEFT", updateButton, "BOTTOMLEFT", 0, -8)
        profileChange:SetPoint("RIGHT", profilePage, "RIGHT", -4, 0)
        profileChange:SetJustifyH("LEFT")
        profileChange:SetTextColor(unpack(colors.accent))

        y = y + 99
        local transferLabel = profilePage:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        transferLabel:SetPoint("TOPLEFT", 4, -y)
        transferLabel:SetText(L.ProfileTransfer)
        local transfer = CreateFrame("ScrollFrame", nil, profilePage, "InputScrollFrameTemplate")
        transfer:SetPoint("TOPLEFT", 9, -y - 26)
        transfer:SetPoint("RIGHT", -26, 0)
        transfer:SetHeight(86)
        transfer.hideCharCount = true
        InputScrollFrame_OnLoad(transfer)
        local codeBox = transfer.EditBox
        codeBox:SetAutoFocus(false)
        codeBox:SetMaxLetters(profileCodec.maxLength + 1)
        codeBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

        y = y + 124
        local importButton = AddButton(profilePage, L.ImportProfile, "primary")
        importButton:SetSize(actionWidth, 28)
        importButton:SetPoint("TOPLEFT", 4, -y)
        local exportButton = AddButton(profilePage, L.ExportProfile)
        exportButton:SetSize(actionWidth, 28)
        exportButton:SetPoint("LEFT", importButton, "RIGHT", 8, 0)
        local status = profilePage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        status:SetPoint("TOPLEFT", 4, -y - 38)
        status:SetPoint("RIGHT", profilePage, "RIGHT", -4, 0)
        status:SetJustifyH("LEFT")
        status:SetTextColor(unpack(colors.muted))
        status:SetText(L.ProfileTransferHelp)

        y = y + 86
        y = AddHeading(profilePage, y, L.CopyCharacterHeading, L.CopyReplacesSettings)
        local chooseCharacter = AddButton(profilePage, L.ChooseCharacter, "dropdown", true)
        chooseCharacter:SetHeight(30)
        chooseCharacter:SetPoint("TOPLEFT", 4, -y)
        local copyButton = AddButton(profilePage, L.CopySettings, "primary")
        copyButton:SetSize(actionWidth, 30)
        copyButton:SetPoint("TOPRIGHT", -4, -y)
        chooseCharacter:SetPoint("RIGHT", copyButton, "LEFT", -8, 0)
        profilePage.contentHeight = y + 46

        local function Available(store, excluded)
            local entries = {}
            for name, settings in pairs(store) do
                if name ~= excluded and profileCodec.CleanName(name) and type(settings) == "table" then
                    entries[#entries + 1] = name
                end
            end
            table.sort(entries)
            return entries
        end

        local function SetAvailable(button, available)
            button:SetEnabled(available)
            button:SetAlpha(available and 1 or 0.42)
        end

        local function Refresh()
            local named = HUDTunerNamedProfiles
            local characters = HUDTunerCharacterProfiles
            local inCombat = InCombatLockdown()
            local hasProfiles = #Available(named) > 0
            local hasCharacters = #Available(characters, profileKey) > 0
            if selectedProfile and type(named[selectedProfile]) ~= "table" then selectedProfile = nil end
            if sourceCharacter and type(characters[sourceCharacter]) ~= "table" then sourceCharacter = nil end
            chooseNamed.label:SetText(selectedProfile or (hasProfiles and L.ChooseProfile or L.NoNamedProfiles))
            chooseCharacter.label:SetText(sourceCharacter or (hasCharacters and L.ChooseCharacter or L.NoSavedCharacters))
            SetAvailable(chooseNamed, hasProfiles)
            SetAvailable(chooseCharacter, hasCharacters)
            SetAvailable(applyButton, selectedProfile ~= nil and not inCombat)
            SetAvailable(updateButton, selectedProfile ~= nil)
            SetAvailable(renameButton, selectedProfile ~= nil)
            SetAvailable(copyButton, sourceCharacter ~= nil and not inCombat)
            if inCombat then
                status:SetText(L.CopyAfterCombat)
            elseif status:GetText() == L.CopyAfterCombat then
                status:SetText(L.ProfileTransferHelp)
            end
        end

        local function Choose(button, entries, current, onSelect)
            local selectedIndex
            local menuFrame = MenuUtil.CreateContextMenu(button, function(_, menu)
                menu:SetScrollMode(260)
                for index, value in ipairs(entries) do
                    if value == current then selectedIndex = index end
                    menu:CreateRadio(value, function() return value == current end, function()
                        onSelect(value)
                        Refresh()
                    end)
                end
            end)
            ScrollMenuToCurrent(menuFrame, selectedIndex)
        end

        local function SaveNamed(name, settings, message)
            if not name then status:SetText(L.ProfileInvalidName); return end
            if HUDTunerNamedProfiles[name] then status:SetText(L.ProfileDuplicateName); return end
            HUDTunerNamedProfiles[name] = CopyProfile(settings, {})
            selectedProfile = name
            profileChange:SetText("")
            nameInput:SetText("")
            nameInput:ClearFocus()
            codeBox:ClearFocus()
            Refresh()
            status:SetText(message:format(name))
        end

        local function Apply(source, message)
            if not source or InCombatLockdown() then return end
            CopyProfile(source, db)
            SetGroupUndo()
            selectedGroupID = nil
            PositionMinimapButton()
            UpdateMinimapButton()
            ApplyNativeUnitFrameOptions()
            ApplyQuestTrackerVisibility()
            if performance then
                performance:SetScale(db.performanceScale)
                PositionPerformance()
                UpdatePerformance()
            end
            RefreshAll()
            SaveCharacterProfile()
            status:SetText(message)
        end

        createButton:SetScript("OnClick", function()
            SaveNamed(profileCodec.CleanName(nameInput:GetText()), db, L.ProfileCreated)
        end)
        nameInput:SetScript("OnEnterPressed", function()
            createButton:GetScript("OnClick")()
        end)
        chooseNamed:SetScript("OnClick", function(self)
            Choose(self, Available(HUDTunerNamedProfiles), selectedProfile, function(name)
                selectedProfile = name
                profileChange:SetText("")
            end)
        end)
        applyButton:SetScript("OnClick", function()
            if selectedProfile then
                Apply(HUDTunerNamedProfiles[selectedProfile], L.ProfileApplied:format(selectedProfile))
            end
        end)
        local updateDialog = "HUDTUNER_UPDATE_PROFILE"
        local renameDialog = "HUDTUNER_RENAME_PROFILE"
        StaticPopupDialogs[updateDialog] = {
            text = L.ProfileConfirmUpdate,
            button1 = L.UpdateProfile,
            button2 = CANCEL,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            OnAccept = function(_, name)
                if type(HUDTunerNamedProfiles[name]) ~= "table" then return end
                HUDTunerNamedProfiles[name] = CopyProfile(db, {})
                profileChange:SetText(L.ProfileUpdated:format(name))
            end,
        }
        StaticPopupDialogs[renameDialog] = {
            text = L.ProfileRenamePrompt,
            button1 = L.RenameProfile,
            button2 = CANCEL,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            hasEditBox = true,
            EditBoxOnEnterPressed = function(input) input:GetParent():GetButton1():Click() end,
            EditBoxOnEscapePressed = function() StaticPopup_Hide(renameDialog) end,
            OnShow = function(dialog, name)
                local input = dialog:GetEditBox()
                input:SetMaxLetters(96)
                input:SetText(name)
                input:HighlightText()
                input:SetFocus()
            end,
            OnAccept = function(dialog, oldName)
                local settings = HUDTunerNamedProfiles[oldName]
                if type(settings) ~= "table" then return end
                local name = profileCodec.CleanName(dialog:GetEditBox():GetText())
                if name == oldName then return end
                local message = not name and L.ProfileInvalidName
                    or (HUDTunerNamedProfiles[name] and L.ProfileNameTaken)
                if message then
                    dialog:GetTextFontString():SetText(message)
                    dialog:GetEditBox():SetFocus()
                    return true
                end

                HUDTunerNamedProfiles[name] = settings
                HUDTunerNamedProfiles[oldName] = nil
                if selectedProfile == oldName then selectedProfile = name end
                Refresh()
                profileChange:SetText(L.ProfileRenamed:format(oldName, name))
            end,
        }
        updateButton:SetScript("OnClick", function()
            if not selectedProfile then return end
            StaticPopup_Hide(renameDialog)
            StaticPopup_Show(updateDialog, selectedProfile, nil, selectedProfile)
        end)
        renameButton:SetScript("OnClick", function()
            if not selectedProfile then return end
            StaticPopup_Hide(updateDialog)
            StaticPopup_Show(renameDialog, selectedProfile, nil, selectedProfile)
        end)
        exportButton:SetScript("OnClick", function()
            local source = selectedProfile and HUDTunerNamedProfiles[selectedProfile] or db
            local name = selectedProfile or profileCodec.CleanName(nameInput:GetText()) or L.ProfileCurrentName
            local code = profileCodec.Encode(name, CopyProfile(source, {}))
            if not code then status:SetText(L.ProfileExportFailed); return end
            codeBox:SetText(code)
            codeBox:SetFocus()
            codeBox:HighlightText()
            status:SetText(L.ProfileExportReady)
        end)
        importButton:SetScript("OnClick", function()
            local name, settings = profileCodec.Decode(codeBox:GetText())
            if not settings then status:SetText(L.ProfileInvalidCode); return end
            local typed = nameInput:GetText()
            if typed:find("%S") then name = profileCodec.CleanName(typed) end
            SaveNamed(name, settings, L.ProfileImported)
        end)
        chooseCharacter:SetScript("OnClick", function(self)
            Choose(self, Available(HUDTunerCharacterProfiles, profileKey), sourceCharacter,
                function(name) sourceCharacter = name end)
        end)
        copyButton:SetScript("OnClick", function()
            if sourceCharacter then
                Apply(HUDTunerCharacterProfiles[sourceCharacter], L.SettingsCopied:format(sourceCharacter))
            end
        end)
        profilePage:SetScript("OnShow", Refresh)
        profilePage:SetScript("OnHide", function()
            nameInput:ClearFocus()
            codeBox:ClearFocus()
            StaticPopup_Hide(updateDialog)
            StaticPopup_Hide(renameDialog)
        end)
        return Refresh
    end
    local RefreshProfileControls = BuildProfileSettings(settingsPanes.profiles)
    panel.RefreshProfileControls = RefreshProfileControls

    RefreshAll = function()
        enabled:SetChecked(db.enabled)
        for _, refresh in ipairs(refreshFrameProperties) do refresh() end
        panel.RefreshUnitFramePreview()
        hideQuestTrackerCheck.Refresh()
        minimapButtonCheck.Refresh()
        for _, check in pairs(performanceChecks) do check.Refresh() end
        scaleSlider:SetValue(db.performanceScale)
        RefreshProfileControls()
        RefreshGroupUI()
    end
    panel:SetScript("OnShow", RefreshAll)
    table.insert(UISpecialFrames, "ForeverHoverBarsOptions")
    SetPage("bars")
    RefreshAll()
    panel:Hide()
end
controller:RegisterEvent("ADDON_LOADED")
controller:RegisterEvent("PLAYER_LOGOUT")
controller:RegisterEvent("PLAYER_LOGIN")
controller:RegisterEvent("PLAYER_ENTERING_WORLD")
controller:RegisterEvent("PLAYER_REGEN_DISABLED")
controller:RegisterEvent("PLAYER_REGEN_ENABLED")
controller:SetScript("OnEvent", function(_, event, loaded)
    if event == "ADDON_LOADED" and loaded == addonName then
        if type(HUDTunerCharacterProfiles) ~= "table" then HUDTunerCharacterProfiles = {} end
        if type(HUDTunerNamedProfiles) ~= "table" then HUDTunerNamedProfiles = {} end
        if type(ForeverHoverBarsDB) ~= "table" then ForeverHoverBarsDB = {} end
        db = NormalizeProfile(ForeverHoverBarsDB)
        for key, value in pairs(hoverValues) do db[key] = value end
        CreateMinimapButton()
    end
    if event == "PLAYER_LOGOUT" then
        SaveCharacterProfile()
        return
    end
    if event == "PLAYER_LOGIN" then
        CreateMinimapButton()
        local character, realm = UnitFullName("player")
        if character then
            if not realm or realm == "" then realm = GetRealmName() end
            profileKey = realm and realm ~= "" and character .. "-" .. realm or character
        end
        CreatePerformance()
    end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        ApplyNativeUnitFrameOptions()
    end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD"
        or event == "PLAYER_REGEN_ENABLED"
        or (event == "ADDON_LOADED" and loaded == "Blizzard_ObjectiveTracker") then
        ApplyQuestTrackerVisibility()
    end
    DiscoverBars()
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        if panel and panel.RefreshProfileControls then panel.RefreshProfileControls() end
        if event == "PLAYER_REGEN_DISABLED" and hudEditor and hudEditor:IsShown() then
            hudEditor:Hide()
            Notify(L.EditHUDCombatCanceled)
        end
        local inCombat = event == "PLAYER_REGEN_DISABLED"
        local hoveredGroups = {}
        if inCombat and db.enabled then
            for name, state in pairs(bars) do
                local groupID = GroupForBar(name)
                if state.frame:IsShown() and groupID
                    and db.groups[groupID] == "hideInCombat" and Hovered(state.frame) then
                    hoveredGroups[groupID] = true
                end
            end
        end
        for name, state in pairs(bars) do
            local groupID = GroupForBar(name)
            if db.enabled and groupID and db.groups[groupID] == "hideInCombat" then
                if inCombat then
                    if hoveredGroups[groupID] then
                        state.lastHover = GetTime()
                        state.frame:SetAlpha(1)
                    else
                        state.lastHover = GetTime() - db.hideDelay - 1
                        state.frame:SetAlpha(0)
                    end
                else
                    state.lastHover = GetTime()
                    state.frame:SetAlpha(1)
                end
            end
        end
    end

end)
controller:SetScript("OnUpdate", function(_, elapsed)
    if not db then return end
    local now = GetTime()
    local editing = EditModeManagerFrame and EditModeManagerFrame:IsShown()

    local binding = QuickKeybindFrame and QuickKeybindFrame:IsShown()
    local spellbook = (PlayerSpellsFrame and PlayerSpellsFrame:IsShown())
        or (SpellBookFrame and SpellBookFrame:IsShown())
    local groupHover = {}
    for name, state in pairs(bars) do
        if state.frame:IsShown() and Hovered(state.frame) then
            state.lastHover = now
            local groupID = GroupForBar(name)
            if groupID then groupHover[groupID] = true end
        end
    end
    for name, state in pairs(bars) do
        local groupID = GroupForBar(name)
        local policy = groupID and db.groups[groupID]
        if groupID and groupHover[groupID] then state.lastHover = now end
        if not groupID or not db.enabled then
            state.frame:SetAlpha(state.originalAlpha)
        elseif policy == "alwaysHidden" and not editing and not binding then
            state.frame:SetAlpha(0)
        elseif spellbook then
            -- Reveal immediately for placing spells, then use the normal hide delay on close.
            state.lastHover = now
            state.frame:SetAlpha(1)
        elseif state.frame:IsShown() then
            if policy == "alwaysVisible" then
                Fade(state, 1, elapsed)
            elseif policy == "hover" then
                local visible = editing or binding or now - state.lastHover <= db.hideDelay
                Fade(state, visible and 1 or db.minAlpha, elapsed)
            elseif policy == "hideInCombat" then
                local visible = not InCombatLockdown()
                    or editing or binding or now - state.lastHover <= db.hideDelay
                Fade(state, visible and 1 or db.minAlpha, elapsed)
            elseif policy == "alwaysHidden" and (editing or binding) then
                Fade(state, 1, elapsed)
            end
        end
    end
end)
SLASH_FOREVERHOVERBARS1 = "/fhb"
SLASH_FOREVERHOVERBARS2 = "/foreverhud"
SlashCmdList.FOREVERHOVERBARS = function(message)
    if not db then return end
    if hudEditor and hudEditor:IsShown() then
        hudEditor:Hide()
        return
    end
    message = (message or ""):lower():match("^%s*(.-)%s*$")
    if message == "tooltip" or message == "tooltip reset" then
        Notify(L.NativeTooltips)
    elseif message == "rendimiento" or message == "performance" then
        TogglePerformanceMover()
    elseif message == "rendimiento reset" or message == "performance reset" then
        ResetPerformancePosition()
    elseif message == "toggle" then
        db.enabled = not db.enabled
        Notify(db.enabled and L.HoverEnabled or L.BarsVisible)
    else
        ToggleOptions()
    end
end
