local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local View = { rows = {}, rowsByQuestID = {}, groups = {}, popupRows = {}, extraRows = {},
    docks = {}, slots = {}, timers = {}, atlases = {} }
local EMPTY = {}
P.View = View
local GUI = YUI.GUI2
local Style = GUI.FontStyle
local Security = YUI.API.Security
local min, max, ceil, floor = math.min, math.max, math.ceil, math.floor
local unpack = unpack or table.unpack
local READY = P.TurnInTextColor
local OBJECTIVE_DONE = { 42/255, 221/255, 42/255 }
local GREEN = { 0.31, 1, 0.53 }
local GOLD = { 1, 0.82, 0.26 }
local WHITE = { 0.93, 0.94, 0.91 }
local QUEST_CLOCK_COLOR = { 1, 159/255, 85/255 }
local XP_COMPLETED = { 244/255, 139/255, 52/255 }
local XP_TOTAL = { 217/255, 178/255, 1 }
local RED = { 1, 0.50, 0.41 }
local WATCH_ACTIVE = { 0.73, 1, 0.50 }
local AREA_ACTIVE = { 0.48, 0.86, 1 }
local FILTER_WIDTH, FILTER_ICON_SIZE, FOLD_WIDTH = 20, 15, 16
local HEADER_BUTTON_SPACE = 2 * FILTER_WIDTH + FOLD_WIDTH + 9
local HEADER_GAP, HEADER_ICON_SIZE = 6, 20
local PROGRESS_LABEL_HEIGHT = 14
local PROGRESS_INSET, PROGRESS_GAP, PROGRESS_SHADOW_DEPTH = 3, 7, 2
local PROGRESS_SOLID = "Interface\\Buttons\\WHITE8X8"
local PROGRESS_SEAM = { 13/255, 19/255, 17/255, 1 }
local AUTO_ICON_WIDTH = 15
local CHECK = "checkmark-minimal"
local ITEM_GAP = 3
local ITEM_TOOLTIP_SIDE_SPACE = 220
local NAV_ATLAS_SIZE, MIN_TITLE_HEIGHT, NAV_WIDTH, NAV_GAP = 30, 24, 32, 2
local ROW_MORE_WIDTH = 17
local TITLE_PAD_X, TITLE_PAD_Y = 3, 2
local CLOCK_GAP, CLOCK_TEXT_PAD, MIN_CLOCK_ICON_SIZE = 4, 3, 16
local WHEEL_STEP = 40
local WHEEL_DURATION, WHEEL_TOOLTIP_DELAY = 0.12, 0.5
local SUBGROUP_INDENT = 14
local SUBGROUP_FONT_OFFSET = -2
local QUEST_BADGE_SIZE, QUEST_BADGE_SPACING = 13, 15
local TEXT_INSET = NAV_WIDTH + NAV_GAP
local ITEM = P.ItemAppearance
local ITEM_BORDER = { 17 / 255, 17 / 255, 17 / 255, 1 }
local ANCHOR_HEIGHT = 26
local function T(key, fallback) return P:T(key, fallback) end
local function SetColor(region, color)
    region:SetTextColor(color[1], color[2], color[3], color[4] or 1)
end

local function ResetClockScale(clock)
    if clock.questClockScaled then
        clock:SetTextScale(1)
        clock.questClockScaled = nil
    end
end

local function SetClockLabel(clock, text, color, naturalWidth)
    local changed = clock.questClockText ~= text
    local available = clock.questClockWidth
    if available and (changed or naturalWidth) then
        ResetClockScale(clock)
        local width = naturalWidth or clock:GetUnboundedStringWidthForText(text)
        if width > available then
            clock:SetTextScale(available / width)
            clock.questClockScaled = true
        end
    end
    if changed then
        clock.questClockText = text
        clock:SetText(text)
    end
    if clock.questClockColor ~= color then
        clock.questClockColor = color
        SetColor(clock, color)
    end
end

local function ClockLabel(row, remaining)
    if remaining <= 0 then
        return row.questID and T("state.expired", "Time expired") or T("state.timerExpired", "Expired"), RED
    end
    return ("%d:%02d"):format(floor(remaining / 60), remaining % 60), row.questID and QUEST_CLOCK_COLOR or GOLD
end

local function HasAtlas(atlas)
    local exists = View.atlases[atlas]
    if exists == nil then
        exists = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) ~= nil or false
        View.atlases[atlas] = exists
    end
    return exists
end

local function TryAtlas(texture, atlas)
    local exists = HasAtlas(atlas)
    if exists then texture:SetAtlas(atlas); texture:Show() else texture:Hide() end
    return exists
end

local function CompletionCheck(parent, size, layer)
    local icon = GUI:CreateTexture(parent, { layer = layer })
    icon:SetSize(size, size)
    if not TryAtlas(icon, CHECK) then icon:SetTexture(GUI:GetUIIcon("check")) end
    icon:SetVertexColor(GREEN[1], GREEN[2], GREEN[3])
    icon:Hide()
    return icon
end

local function Text(parent, template)
    local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    return text
end

local function SetFont(text, config, role, offset, color)
    local defaults, style = P.Defaults.fonts[role], config.fonts[role]
    local size = max(8, min(24, (style.size or defaults.size) + (offset or 0)))
    local base = View.baseFont
    local font = View.fontPaths[role]
    local outline = style.outline or defaults.outline
    local shadow = style.shadow
    if shadow == nil then shadow = defaults.shadow end
    local mono = style.monochrome == true
    local cache = text.questFont
    if not cache or cache.font ~= font or cache.size ~= size or cache.outline ~= outline
        or cache.shadow ~= shadow or cache.monochrome ~= mono or cache.fallback ~= base then
        cache = cache or {}
        cache.font, cache.size, cache.outline, cache.shadow, cache.monochrome, cache.fallback = font, size, outline, shadow, mono, base
        text.questFont = cache
        text.questFontVersion = (text.questFontVersion or 0) + 1
        local flags = Style.Flags(cache)
        if not Style.TryFont(text, font, size, flags) then
            if not Style.TryFont(text, base, size, flags) then Style.TryFont(text, STANDARD_TEXT_FONT, size, flags) end
        end
        text:SetShadowColor(0, 0, 0, shadow and 1 or 0)
        text:SetShadowOffset(shadow and 1 or 0, shadow and -1 or 0)
    end
    if color then SetColor(text, color)
    elseif defaults.color then text:SetTextColor(Style.ColorRGBA(style.color, defaults.color)) end
    return size
end

local function HeaderTooltip(tooltip)
    local formatter = GUI.Tooltip
    tooltip:SetText(T("tracker.title"), 1, 0.88, 0.63)
    tooltip:AddLine(" ")
    tooltip:AddLine(formatter:FormatAction({ button = "LeftButton",
        text = T(View.headerCollapsed and "tooltip.expand" or "tooltip.scrollTop") }))
    if not View.headerCollapsed then
        tooltip:AddLine(formatter:FormatAction({ button = "RightButton", text = T("tooltip.collapse") }))
    end
    tooltip:AddLine(formatter:FormatAction({ button = "LeftButton", modifiers = { "SHIFT" },
        text = T("tooltip.dragPanel"), textTone = "heading" }))
    tooltip:AddLine(" ")
    tooltip:AddLine(formatter:FormatAction({ button = "LeftButton", modifiers = { "ALT" },
        keyTone = "secondary", textTone = "secondary" }, true))
    tooltip:Show()
end

local function AutomationTooltip(tooltip)
    local accept, turnIn = P:GetAutomation()
    local formatter = GUI.Tooltip
    tooltip:SetText(T("automation.title"), 1, 0.88, 0.63)
    local function Status(enabled)
        return formatter:ColorText(T(enabled and "state.on" or "state.off"), enabled and "success" or "secondary")
    end
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine(T("automation.accept"), Status(accept))
    tooltip:AddDoubleLine(T("automation.turnIn"), Status(turnIn))
    tooltip:AddLine(" ")
    tooltip:AddLine(formatter:FormatAction({ button = "LeftButton",
        text = T((accept or turnIn) and "automation.disableBoth" or "automation.enableBoth") }))
    tooltip:AddLine(formatter:FormatAction({ button = "RightButton", text = T("automation.configure") }))
    tooltip:Show()
end

local function AddQuestTooltipSummary(tooltip, questID)
    local _, summary = P.Data:ReadQuestText(questID)
    local quest = P:GetQuest(questID)
    local objectives = quest and quest.objectives
    if not summary and (not objectives or #objectives == 0) then return end
    tooltip:AddLine(" ")
    if summary then tooltip:AddLine(summary, 1, 1, 1, true) end
    for _, objective in ipairs(objectives or {}) do
        local color = objective.finished and OBJECTIVE_DONE or WHITE
        if objective.text ~= summary then
            tooltip:AddLine(objective.text, color[1], color[2], color[3], true)
        end
    end
end

local function FormatTooltipNPCs(entries, green, gray)
    local labels = {}
    for index, entry in ipairs(entries) do
        local label = green .. entry.name .. "|r"
        if entry.region then label = label .. " " .. gray .. entry.region .. "|r" end
        labels[index] = label
    end
    return table.concat(labels, ", ")
end

local function AddQuestTooltipNPCs(tooltip, questID)
    local starter, finisher = P.Data:ReadQuestNPCs(questID)
    if not starter and not finisher then return false end
    local color = FACTION_GREEN_COLOR
    local green = color and color:GenerateHexColorMarkup() or "|cff2cb026"
    local gray = GRAY_FONT_COLOR and GRAY_FONT_COLOR:GenerateHexColorMarkup() or "|cff808080"
    tooltip:AddLine(" ")
    if starter then
        tooltip:AddLine(T("tooltip.questStarter") .. "  " .. FormatTooltipNPCs(starter, green, gray), 1, 1, 1, true)
    end
    if finisher then
        tooltip:AddLine(T("tooltip.questFinisher") .. "  " .. FormatTooltipNPCs(finisher, green, gray), 1, 1, 1, true)
    end
    return true
end

local function AddQuestTooltipActions(tooltip)
    local formatter = GUI.Tooltip
    tooltip:AddLine(" ")
    tooltip:AddLine(formatter:FormatAction({ button = "LeftButton", text = T("tooltip.openQuestMap") }))
    tooltip:AddLine(formatter:FormatAction({ key = "SHIFT", text = T("tooltip.questSummary") }))
    local ok, binding = Security.SafeCall("YQuestTracker.GetChatLinkBinding", GetModifiedClick, "CHATLINK")
    if ok and not Security.IsSecretValue(binding) and binding == "SHIFT-BUTTON1" then
        local linkAction = formatter:FormatAction({ modifiers = { "SHIFT" }, button = "LeftButton", text = T("tooltip.insertQuestLink") })
        tooltip:AddLine((linkAction:gsub(" %+ ", "+", 1)))
    end
    tooltip:AddLine(formatter:FormatAction({ button = "RightButton", text = T("tooltip.more") }))
end

local function AddXPTooltipLines(tooltip, completed, pending, levelXP)
    if not levelXP then
        tooltip:AddLine(T("progress.xpUnavailable"), 0.7, 0.72, 0.74)
        return
    end
    local scale = 100 / levelXP
    tooltip:AddDoubleLine(T("progress.xpCompleted"), ("%.1f%%"):format(completed * scale),
        1, 1, 1, unpack(XP_COMPLETED))
    tooltip:AddDoubleLine(T("progress.xpPending"), ("%.1f%%"):format(pending * scale),
        1, 1, 1, WHITE[1], WHITE[2], WHITE[3])
    tooltip:AddDoubleLine(T("progress.xpTotal"), ("%.1f%%"):format((completed + pending) * scale),
        1, 1, 1, XP_TOTAL[1], XP_TOTAL[2], XP_TOTAL[3])
end

local function GroupTooltip(button, update)
    local completed, pending, levelXP
    if P.snapshotReadable then
        View.groupXP = View.groupXP or {}
        completed, pending, levelXP = P.Data:ReadGroupXP(button.xpGroup, View.groupXP)
    end
    if update and button.readyXP == completed and button.pendingXP == pending and button.levelXP == levelXP then return end
    button.readyXP, button.pendingXP, button.levelXP = completed, pending, levelXP
    View.groupTooltipOwner = button
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText(button.tip, 1, 0.88, 0.63, 1, true)
    AddXPTooltipLines(GameTooltip, completed, pending, levelXP)
    GameTooltip:AddLine(button.tipDetail, 0.93, 0.94, 0.91, true)
    GameTooltip:Show()
end

function View:DeferScrollTooltip(owner, show)
    self.scrollHover, self.scrollHoverTooltip = owner, show
    return self.wheelTarget ~= nil or self.scrollTooltipAt ~= nil
end

local questIDFontHooked, questIDFontSize, originalQuestIDFontSize

local function RestoreQuestIDFontSize(tooltip)
    if not originalQuestIDFontSize then return end
    local line = tooltip.TextRight1
    local font, size, flags = line:GetFont()
    if size == questIDFontSize then line:SetFont(font, originalQuestIDFontSize, flags) end
    questIDFontSize, originalQuestIDFontSize = nil, nil
end

local function MatchQuestIDToBodySize(tooltip)
    local line, body = tooltip.TextRight1, tooltip.TextLeft2
    if not line or not body then return end
    local _, bodySize = body:GetFont()
    local font, size, flags = line:GetFont()
    if not font or not bodySize or size == bodySize then return end
    if not questIDFontHooked then
        tooltip:HookScript("OnTooltipCleared", RestoreQuestIDFontSize)
        tooltip:HookScript("OnHide", RestoreQuestIDFontSize)
        questIDFontHooked = true
    end
    questIDFontSize, originalQuestIDFontSize = bodySize, size
    line:SetFont(font, bodySize, flags)
end

local function AddQuestTooltipTitle(tooltip, text, r, g, b, idText)
    if idText then
        tooltip:AddDoubleLine(text, idText, r, g, b, 0.7, 0.72, 0.74, true)
        MatchQuestIDToBodySize(tooltip)
    else
        tooltip:AddLine(text, r, g, b, true)
    end
end

local function Tooltip(button)
    if button.scrollTooltip and View:DeferScrollTooltip(button, Tooltip) then return end
    if not GameTooltip then return end
    local anchorType = button.itemSize and View:GetItemTooltipAnchor(button) or "ANCHOR_LEFT"
    if button == View.header then
        if View.dragPoint then return end
        GameTooltip:SetOwner(button, anchorType)
        HeaderTooltip(GameTooltip)
        return
    end
    if button == View.auto then
        GameTooltip:SetOwner(button, anchorType)
        AutomationTooltip(GameTooltip)
        return
    end
    if button.xpGroup then
        GroupTooltip(button)
        return
    end
    local text = button.tip
    if not text then return end
    if button.tipLabel and not button.tipDetail and Security.SafeBoolean(button.tipLabel:IsTruncated()) ~= true then
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
        return
    end
    GameTooltip:SetOwner(button, anchorType)
    local questID = button.questTitle and button.questRow.questID
    local expanded = questID and IsShiftKeyDown() == true or false
    local showQuestID = questID and View.config.showQuestTooltipID
    local idText = expanded and showQuestID and tostring(questID)
    local r, g, b = 1, 0.88, 0.63
    if questID then r, g, b = button.questRow.label:GetTextColor() end
    local nativeProgress = false
    if questID and IsInGroup and Security.SafeBoolean(IsInGroup()) == true and GameTooltip.ProcessInfo then
        local ok, shown = Security.SafeCall("YQuestTracker.QuestPartyProgress", GameTooltip.ProcessInfo, GameTooltip, {
            getterName = "GetQuestPartyProgress",
            getterArgs = { questID, false, expanded },
            linePreCall = function(tooltip)
                if tooltip:NumLines() == 0 then
                    AddQuestTooltipTitle(tooltip, text, r, g, b, idText)
                    return true
                end
            end,
        })
        nativeProgress = ok and Security.SafeBoolean(shown) == true
    end
    if not nativeProgress then
        if not GameTooltip:IsOwned(button) then GameTooltip:SetOwner(button, anchorType) end
        if idText then
            GameTooltip:ClearLines()
            AddQuestTooltipTitle(GameTooltip, text, r, g, b, idText)
        else
            GameTooltip:SetText(text, r, g, b, 1, true)
        end
    end
    if button.tipDetail then GameTooltip:AddLine(button.tipDetail, 0.93, 0.94, 0.91, true) end
    if questID then
        local hasNPCs
        if expanded then
            AddQuestTooltipSummary(GameTooltip, questID)
            hasNPCs = AddQuestTooltipNPCs(GameTooltip, questID)
        end
        local hasRewards = P.Data:AddRewardTooltip(GameTooltip, questID)
        View.questTooltipActions = View.config.showQuestTooltipActions
        View.questTooltipID = showQuestID
        if View.questTooltipActions then
            AddQuestTooltipActions(GameTooltip)
        elseif hasNPCs and not hasRewards then
            GameTooltip:AddLine(" ")
        end
        View.questTooltipOwner, View.questTooltipExpanded = button, expanded
    end
    GameTooltip:Show()
end

local function IsTooltipOpen(owner)
    return GameTooltip and GameTooltip:IsOwned(owner) and GameTooltip:IsShown()
end

local function SetTooltipText(button, text, detail)
    if button.tip == text and button.tipDetail == detail then return end
    button.tip, button.tipDetail = text, detail
    if IsTooltipOpen(button) then Tooltip(button) end
end

local function EndTooltip(owner)
    if View.questTooltipOwner == owner then View.questTooltipOwner = nil end
    if View.groupTooltipOwner == owner then View.groupTooltipOwner = nil end
    if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

function View:ClearScrollHover(owner)
    if self.scrollHover == owner then self.scrollHover, self.scrollHoverTooltip = nil, nil end
end

local function ProgressTooltip(meter)
    local snapshot = View.snapshot
    if not snapshot or not GameTooltip or not meter.mode or meter.mode == "line" or not meter:IsVisible() then return end
    local area = meter.mode == "area"
    GameTooltip:SetOwner(meter, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    if area then
        local region = snapshot.inDungeon and snapshot.currentDungeon or snapshot.currentAreaName
        GameTooltip:AddDoubleLine(T("progress.area"):format(region or T("region.unknown")), meter.ratio,
            1, 0.88, 0.63, unpack(XP_COMPLETED))
    else
        GameTooltip:SetText(T("progress.capacity"), 1, 0.88, 0.63)
        GameTooltip:AddDoubleLine(T("progress.capacityCount"), meter.ratio, 1, 1, 1, GOLD[1], GOLD[2], GOLD[3])
        GameTooltip:AddDoubleLine(T("progress.ready"), tostring(meter.ready), 1, 1, 1, unpack(XP_COMPLETED))
    end

    meter.tipReadable = P.snapshotReadable == true
    if meter.tipReadable then
        if meter.xpSnapshot ~= snapshot or meter.xpMode ~= meter.mode then
            meter.xpSnapshot, meter.xpMode = snapshot, meter.mode
            meter.readyXP, meter.pendingXP, meter.levelXP = P.Data:ReadProgressXP(snapshot, area)
        end
        AddXPTooltipLines(GameTooltip, meter.readyXP, meter.pendingXP, meter.levelXP)
    else
        AddXPTooltipLines(GameTooltip)
    end
    GameTooltip:Show()
end

local function EndProgressTooltip(meter)
    EndTooltip(meter)
    meter.xpSnapshot, meter.xpMode, meter.tipReadable = nil, nil, nil
end

function View:InvalidateProgressXP()
    local meter = self.progress
    if not meter then return end
    meter.xpSnapshot, self.groupXP = nil, nil
    if IsTooltipOpen(meter) or self.groupTooltipOwner and IsTooltipOpen(self.groupTooltipOwner) then
        P:RequestRefresh(true)
    end
end

function View:UpdateQuestTooltipModifier()
    local owner = self.questTooltipOwner
    if owner and IsTooltipOpen(owner)
        and self.questTooltipExpanded ~= (IsShiftKeyDown() == true) then
        Tooltip(owner)
    end
end

local function SetRowActionsOwner(button)
    if button and (View.wheelTarget or not (button.questRow and button.questRow.more)) then button = nil end
    local previous = View.rowActionsOwner
    if previous == button then return end
    View.rowActionsOwner = button
    local previousRow, row = previous and previous.questRow, button and button.questRow
    if previousRow == row then return end
    if previousRow then previousRow.more:SetAlpha(0) end
    if row then row.more:SetAlpha(1) end
end

local function RestoreScrollFeedback()
    local owner, show, bar = View.scrollHover, View.scrollHoverTooltip, View.bar
    if View.wheelTarget or not owner or not owner:IsVisible() or not owner:IsMouseOver()
        or not View.scroll:IsMouseOver() or (bar:IsShown() and bar:IsMouseOver()) then return end
    SetRowActionsOwner(owner)
    if not View.scrollTooltipAt and GameTooltip and not GameTooltip:IsShown() then show(owner) end
end

local function RestoreAfterWheelPause()
    View.scrollTooltipTimer = nil
    local remaining = View.scrollTooltipAt - GetTime()
    if remaining > 0 then
        View.scrollTooltipTimer = C_Timer.NewTimer(remaining, RestoreAfterWheelPause)
        return
    end
    View.scrollTooltipAt = nil
    RestoreScrollFeedback()
end

local function DelayScrollTooltip()
    View.scrollTooltipAt = GetTime() + WHEEL_TOOLTIP_DELAY
    if View.scrollTooltipTimer then return end
    View.scrollTooltipTimer = C_Timer.NewTimer(WHEEL_TOOLTIP_DELAY, RestoreAfterWheelPause)
    local owner = View.scrollHover
    if owner and IsTooltipOpen(owner) then EndTooltip(owner) end
end

local function CancelScrollTooltipDelay()
    local timer = View.scrollTooltipTimer
    View.scrollTooltipAt, View.scrollTooltipTimer = nil, nil
    if timer then timer:Cancel() end
end

local function ClearButtonFeedback(button)
    View:ClearScrollHover(button)
    if button.titleHighlight then button.titleHighlight:Hide() end
    if View.rowActionsOwner == button then SetRowActionsOwner(nil) end
    EndTooltip(button)
end

function View:UpdateScrollbar()
    local scroll, bar = self.scroll, self.bar
    if not scroll or not bar then return end
    local mode = self.config and self.config.scrollbarMode
    local over = mode == "hover" and (scroll:IsMouseOver() or bar:IsShown() and bar:IsMouseOver())
    bar:SetShown((self.range or 0) > 0 and (mode == "always" or mode == "hover" and over))
end

local function Enter(button)
    SetRowActionsOwner(button)
    if button.titleHighlight and not (button == View.header and View.dragPoint) then
        button.titleHighlight:Show()
    end
    View:UpdateScrollbar()
    Tooltip(button)
end

local function Leave(button)
    View:UpdateScrollbar()
    ClearButtonFeedback(button)
end

local function Button(parent, handler)
    local button = CreateFrame("Button", nil, parent)
    local content = View.content
    button.scrollTooltip = content and (parent == content or parent:GetParent() == content)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", handler)
    button:SetScript("OnEnter", Enter)
    button:SetScript("OnLeave", Leave)
    button:SetScript("OnHide", ClearButtonFeedback)
    return button
end

local function AddTitleHighlight(button, label)
    local highlight = GUI:CreateTexture(button, { layer = "BACKGROUND", paint = "color.text.primary" })
    if label then highlight:SetPoint("LEFT", label, "LEFT", -TITLE_PAD_X, 0) end
    highlight:SetAlpha(0.14)
    highlight:Hide()
    button.titleHighlight = highlight
    return highlight
end

local function SizeTitleHighlight(highlight, textWidth, textHeight)
    highlight:SetSize(textWidth + 2 * TITLE_PAD_X, textHeight + 2 * TITLE_PAD_Y)
end

local function Icon(button, size)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER")
    icon:SetSize(size, size)
    button.icon = icon
    local glyph = Text(button)
    glyph:SetPoint("CENTER")
    glyph:SetJustifyH("CENTER")
    SetColor(glyph, GOLD)
    button.glyph = glyph
    return icon
end

local function Symbol(button, glyph, atlas, color)
    local icon = button.icon
    button.glyph:SetText(glyph or "")
    if color then SetColor(button.glyph, color) end
    local hasIcon = atlas and TryAtlas(icon, atlas)
    if hasIcon and color then icon:SetVertexColor(color[1], color[2], color[3]) end
    icon:SetShown(hasIcon == true)
    button.glyph:SetShown(not hasIcon)
end

local function FilterButton(parent, key, idleName, activeName, activeColor)
    local button = Button(parent, function(_, click)
        if click == "LeftButton" then P:ToggleFilter(key) end
    end)
    button:SetSize(FILTER_WIDTH, 22)
    button.idleIcon = GUI:GetUIIcon(idleName)
    button.activeIcon = GUI:GetUIIcon(activeName)
    button.activeColor = activeColor
    button.icon = GUI:CreateIcon(button, { icon = button.idleIcon, size = FILTER_ICON_SIZE, crop = false })
    button.icon:SetPoint("CENTER")
    button.filterActive = false
    return button
end

local function SetFilterVisual(button, active, tip)
    SetTooltipText(button, tip)
    if button.filterActive == active then return end
    button.filterActive = active
    GUI:SetIconTexture(button.icon, active and button.activeIcon or button.idleIcon)
    if active then
        local color = button.activeColor
        button.icon:SetVertexColor(color[1], color[2], color[3])
    else
        button.icon:SetVertexColor(1, 1, 1)
    end
end

function View:SyncItems()
    if self.dragPoint then return end
    -- Inline icons move during the tween, while their secure action hosts use screen coordinates.
    if not self.frame or not self.frame:IsVisible() or (YUI.Layout and YUI.Layout.editing)
        or (self.scrollAnimation and self.config.itemLayout == "row") then
        P.Items:Stop()
        return
    end
    P.Items:Sync(self.slots, self.scroll, self.rail)
end

function View:FreezeItemRail()
    if not P.Items:HasCombatRail() then return false end
    if self.itemRailFrozen then return true end
    local rail = self.rail
    local x, y = P.Items:GetCombatRailPoint(rail)
    if not x then
        P.Items:Stop()
        return false
    end
    if self.itemHoverOwner then self:ClearItemHover(self.itemHoverOwner) end
    rail:ClearAllPoints()
    rail:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    self.itemRailFrozen = true
    return true
end

function View:ScrollTo(value, preview)
    value = min(max(0, value), self.range or 0)
    local moved = self.scroll:GetVerticalScroll() ~= value
    if moved then
        if not self.rendering and not preview then P.Actions:CloseMenu() end
        SetRowActionsOwner(nil)
        self.scroll:SetVerticalScroll(value)
        self.settingScrollBar = true
        self.bar:SetValue(value)
        self.settingScrollBar = nil
        if not self.rendering and not preview then
            self:SyncItems()
            P:ResumeClock()
        end
    end
    if not preview then self:UpdateScrollbar() end
    return moved
end

function View:StopScrollAnimation()
    local motion = self.scrollAnimation
    self.scrollAnimation, self.wheelTarget = nil, nil
    if motion then motion:Stop() end
    return motion
end

function View:ManualScrollTo(value)
    local wheel = self.wheelTarget
    local motion = self:StopScrollAnimation()
    self.itemHoverOrigin = nil
    local moved = self:ScrollTo(value)
    if motion and not moved then
        if self.config.itemLayout == "row" then self:SyncItems() end
        P:ResumeClock()
    end
    if wheel then RestoreScrollFeedback() end
end

local function ApplyAnimatedScroll(value) View:ScrollTo(value, true) end

local function FinishAnimatedScroll(_, _, finished)
    if not finished then return end
    local wheel = View.wheelTarget
    View.scrollAnimation, View.wheelTarget = nil, nil
    if not View.itemHoverAnchor then View.itemHoverOrigin = nil end
    if View.config.itemLayout == "row" then View:SyncItems() end
    View:UpdateScrollbar()
    if wheel then RestoreScrollFeedback() end
    P:ResumeClock()
end

function View:AnimateScrollTo(target, wheel)
    local previousWheel = self.wheelTarget
    local previous = self:StopScrollAnimation()
    local from = self.scroll:GetVerticalScroll()
    target = min(max(0, target), self.range or 0)
    if from ~= target then
        P.Actions:CloseMenu()
        local motion = GUI:PlayControlMotion(self.scroll, "quest-scroll", {
            owner = self, from = from, to = target, duration = wheel and WHEEL_DURATION or 0.16, easing = "sineOut",
            onUpdate = ApplyAnimatedScroll, onFinished = FinishAnimatedScroll,
        })
        if motion and motion:IsPlaying() then
            self.scrollAnimation = motion
            self.wheelTarget = wheel and target or nil
            if wheel then
                if not previousWheel then SetRowActionsOwner(nil) end
                DelayScrollTooltip()
            end
            if not previous and self.config.itemLayout == "row" then self:SyncItems() end
            return
        end
        ApplyAnimatedScroll(target)
    end
    FinishAnimatedScroll(nil, nil, true)
    if previousWheel then RestoreScrollFeedback() end
end

function View:ScrollWheel(delta)
    if delta == 0 then return end
    local offset = self.scroll:GetVerticalScroll()
    local config = self.config
    if not config or not config.smoothScroll then
        self:ManualScrollTo(offset - delta * WHEEL_STEP)
        return
    end
    self.itemHoverOrigin = nil
    local step = -delta * config.smoothScrollStep
    local pending = self.wheelTarget
    -- Add to the destination in the same direction. Reverse from the visible position.
    local base = pending and (pending - offset) * step > 0 and pending or offset
    local target = min(max(0, base + step), self.range or 0)
    if target == pending or (target == offset and not self.scrollAnimation) then
        if self.scrollTooltipAt then DelayScrollTooltip() end
        return
    end
    self:AnimateScrollTo(target, true)
end

local function CanDragPanel(view)
    local layout = YUI.Layout
    return P.active and view.frame and view.frame:IsVisible() and not InCombatLockdown()
        and layout and layout.CommitFramePosition and not layout:IsEditing()
end

local function ShiftDragHeld()
    return IsShiftKeyDown() and not IsAltKeyDown() and not IsControlKeyDown()
end

local function PositionMoveHighlight(view)
    local highlight = view.moveHighlight
    highlight:ClearAllPoints()
    if view.headerCollapsed then
        highlight:SetAllPoints(view.header)
    else
        local top, bottom = view.moverTop or 0, view.moverBottom or ANCHOR_HEIGHT
        highlight:SetPoint("TOPLEFT", view.anchor, "TOPLEFT", 0, top)
        highlight:SetPoint("BOTTOMRIGHT", view.anchor, "TOPRIGHT", 0, -bottom)
    end
end

function View:UpdateMoveHighlight()
    local highlight = self.moveHighlight
    if not highlight then return end
    local visible = self.dragPoint ~= nil or (self.headerHovered and CanDragPanel(self) and ShiftDragHeld()) == true
    if highlight:IsShown() == visible then return end
    if visible then PositionMoveHighlight(self) end
    highlight:SetShown(visible)
end

function View:FinishPanelDrag(commit)
    local point = self.dragPoint
    if point then
        self.dragPoint = nil
        local anchor, layout = self.anchor, YUI.Layout
        anchor:StopMovingOrSizing()
        anchor:SetUserPlaced(false)
        if not (commit and CanDragPanel(self) and layout:CommitFramePosition(self.layoutID, anchor, "quest-tracker-shift-drag")) then
            anchor:ClearAllPoints()
            anchor:SetPoint(unpack(point, 1, 5))
            if P.active and layout and layout.RefreshFrame then layout:RefreshFrame(self.layoutID) end
        end
        if P.active then P:RequestRefresh(true) end
    end
    self:UpdateMoveHighlight()
end

local function CreateProgressTexture(meter, layer, subLevel)
    local texture = GUI:CreateTexture(meter, { layer = layer, subLevel = subLevel })
    -- The whole bar uses one rounded origin and whole-pixel dimensions.
    texture:SetSnapToPixelGrid(false)
    texture:SetTexelSnappingBias(0)
    return texture
end

function View:Start(layoutID)
    if self.frame then self.anchor:Show(); self.frame:Show(); return end
    self.layoutID = layoutID
    local anchor = CreateFrame("Frame", "YUI_QuestTracker", UIParent)
    anchor:SetSize(260, ANCHOR_HEIGHT)
    local placement = P.DefaultPlacement
    anchor:SetPoint(placement.anchor.point, UIParent, placement.anchor.relativePoint, placement.offset.x, placement.offset.y)
    anchor:SetClampedToScreen(true)
    self.anchor = anchor

    local frame = CreateFrame("Frame", nil, anchor)
    frame:SetSize(260, ANCHOR_HEIGHT)
    frame:SetPoint("TOPLEFT", anchor, "TOPLEFT")
    self.frame = frame
    local highlight = GUI:CreateFrame(frame)
    highlight:EnableMouse(false)
    highlight:SetFrameLevel(frame:GetFrameLevel() + 5)
    GUI:CreateBorder(highlight, "color.border.accent")
    highlight:Hide()
    self.moveHighlight = highlight

    local header = Button(frame, function(owner, click)
        if self.dragPoint then return end
        if click == "RightButton" then
            P:ToggleCollapsed()
        elseif click == "LeftButton" then
            if owner.skipDragClick or IsShiftKeyDown() then return end
            if IsAltKeyDown() then
                ClearButtonFeedback(owner)
                YUI:OpenSettings(P.SETTINGS_ENTRY, P.HOST_ID)
            elseif View.headerCollapsed then
                P:ToggleCollapsed()
            else
                View:ScrollToTop()
            end
        end
    end)
    self.headerPoint = "TOPLEFT"
    header:SetPoint(self.headerPoint, frame, self.headerPoint)
    self.header = header
    AddTitleHighlight(header):SetPoint("LEFT", header, "LEFT")
    header:RegisterForDrag("LeftButton")
    header:HookScript("OnEnter", function()
        self.headerHovered = true
        self:UpdateMoveHighlight()
    end)
    header:HookScript("OnLeave", function()
        self.headerHovered = false
        self:UpdateMoveHighlight()
    end)
    header:SetScript("OnMouseDown", function(owner, click)
        if click == "LeftButton" then owner.skipDragClick = IsShiftKeyDown() end
    end)
    header:SetScript("OnDragStart", function(owner, click)
        if click ~= "LeftButton" or self.dragPoint or not CanDragPanel(self) or not ShiftDragHeld() then return end
        local point, relative, relativePoint, x, y = anchor:GetPoint(1)
        if not point then return end
        owner.skipDragClick = true
        self.dragPoint = { point, relative, relativePoint, x, y }
        P.Actions:CloseMenu()
        CancelScrollTooltipDelay()
        self:ClearItemHover()
        ClearButtonFeedback(owner)
        P.Items:Stop()
        anchor:SetMovable(true)
        anchor:StartMoving()
        self:UpdateMoveHighlight()
    end)
    header:SetScript("OnDragStop", function() self:FinishPanelDrag(true) end)
    Icon(header, HEADER_ICON_SIZE)
    header.icon:ClearAllPoints()
    header.icon:SetPoint("LEFT")
    header.glyph:ClearAllPoints()
    header.glyph:SetPoint("LEFT")
    header.glyph:SetWidth(HEADER_ICON_SIZE)
    header.glyph:SetText("!")
    header.hasQuestIcon = TryAtlas(header.icon, "QuestNormal")
    header.icon:Hide()
    header.glyph:Hide()
    self.heading = Text(header)
    self.heading:SetWordWrap(false)
    self.heading:SetText(T("tracker.title", "Quests"))

    self.fold = Button(header, function(_, button) if button == "LeftButton" then P:ToggleCollapsed() end end)
    self.area = FilterButton(header, "localOnly", "globe", "map-pin", AREA_ACTIVE)
    self.watch = FilterButton(header, "watchedOnly", "list", "list-checks", WATCH_ACTIVE)
    self.fold:SetPoint("RIGHT", header, "RIGHT")
    self.area:SetPoint("RIGHT", self.fold, "LEFT", -2, 0)
    self.watch:SetPoint("RIGHT", self.area, "LEFT", -2, 0)
    self.fold:SetSize(FOLD_WIDTH, 22)
    Icon(self.fold, 14)
    Symbol(self.fold, "–", nil, WHITE)
    self.fold.tip = T("tooltip.collapse")

    local count = Text(header, "GameFontHighlightSmall")
    count:SetPoint("LEFT", self.heading, "RIGHT", HEADER_GAP, 0)
    count:SetWordWrap(false)
    self.count = count
    local auto = Button(header, function(owner, button) P:AutomationClick(owner, button) end)
    auto:SetPoint("RIGHT", self.watch, "LEFT", -5, 0)
    auto.label = Text(auto, "GameFontHighlightSmall")
    auto.label:SetPoint("LEFT")
    auto.label:SetWordWrap(false)
    auto.label:SetText(T("tracker.automation", "Auto Hand-in"))
    local box = auto:CreateTexture(nil, "BACKGROUND")
    box:SetPoint("RIGHT", -1, 0)
    box:SetSize(12, 12)
    box:SetColorTexture(0.36, 0.39, 0.32, 0.9)
    local inset = auto:CreateTexture(nil, "BORDER")
    inset:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
    inset:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    inset:SetColorTexture(0.08, 0.12, 0.10, 1)
    auto.check = CompletionCheck(auto, 10, "OVERLAY")
    auto.check:SetPoint("CENTER", box)
    auto.partial = GUI:CreateTexture(auto, { layer = "OVERLAY" })
    auto.partial:SetSize(6, 2)
    auto.partial:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    auto.partial:SetPoint("CENTER", box)
    self.auto = auto

    local progress = GUI:CreateFrame(frame)
    progress:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    progress:EnableMouse(false)
    progress.track = CreateProgressTexture(progress, "BACKGROUND")
    progress.shadow = CreateProgressTexture(progress, "BACKGROUND", -1)
    progress.shadow:SetPoint("TOPLEFT", progress.track, "BOTTOMLEFT")
    progress.shadow:SetTexture(PROGRESS_SOLID)
    progress.shadow:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.42))
    progress.fill = CreateProgressTexture(progress, "ARTWORK")
    progress.fill:SetPoint("LEFT", progress.track, "LEFT")
    progress.done = CreateProgressTexture(progress, "OVERLAY")
    progress.done:SetPoint("LEFT", progress.track, "LEFT")
    progress.seam = CreateProgressTexture(progress, "OVERLAY", 1)
    progress.seam:SetPoint("RIGHT", progress.done, "RIGHT")
    progress.fillEnd = CreateProgressTexture(progress, "OVERLAY", 1)
    progress.fillEnd:SetPoint("RIGHT", progress.fill, "RIGHT")
    progress.value = Text(progress, "GameFontHighlightSmall")
    progress.value:SetWordWrap(false)
    progress:SetScript("OnEnter", ProgressTooltip)
    progress:SetScript("OnLeave", EndProgressTooltip)
    progress:SetScript("OnHide", EndProgressTooltip)
    progress:Hide()
    self.progress = progress

    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetClipsChildren(true)
    scroll:EnableMouse(true)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) View:ScrollWheel(delta) end)
    scroll:SetScript("OnEnter", function() View:UpdateScrollbar() end)
    scroll:SetScript("OnLeave", function() View:UpdateScrollbar() end)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(260, 1)
    scroll:SetScrollChild(content)
    self.scroll, self.content = scroll, content
    local rail = CreateFrame("ScrollFrame", nil, frame)
    rail:SetClipsChildren(true)
    rail:EnableMouseWheel(true)
    rail:SetScript("OnMouseWheel", function(_, delta)
        if InCombatLockdown() and View:FreezeItemRail() then return end
        local offset = min(View.railRange, max(0, rail:GetVerticalScroll() - delta * 40))
        rail:SetVerticalScroll(offset)
        View:SyncItems()
    end)
    local railContent = CreateFrame("Frame", nil, rail)
    railContent:SetSize(25, 1)
    rail:SetScrollChild(railContent)
    rail:Hide()
    self.rail, self.railContent, self.railRange = rail, railContent, 0

    local bar = CreateFrame("Slider", nil, frame)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(8)
    bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT")
    bar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT")
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    local thumb = bar:GetThumbTexture()
    thumb:SetSize(4, 22)
    thumb:SetVertexColor(0.81, 0.85, 0.71, 0.66)
    bar:SetScript("OnValueChanged", function(_, value)
        if not View.settingScrollBar and not View.rendering then View:ManualScrollTo(value) end
    end)
    bar:HookScript("OnMouseDown", function()
        if View.wheelTarget or View.itemHoverOrigin then View:ManualScrollTo(scroll:GetVerticalScroll()) end
    end)
    bar:SetScript("OnEnter", function() View:UpdateScrollbar() end)
    bar:SetScript("OnLeave", function() View:UpdateScrollbar() end)
    bar:Hide()
    self.bar = bar
    frame:SetScript("OnHide", function()
        self.headerHovered, header.skipDragClick = nil, nil
        self:ClearScrollHover(self.scrollHover)
        CancelScrollTooltipDelay()
        SetRowActionsOwner(nil)
        self:FinishPanelDrag(false)
        self:ClearItemHover()
        EndProgressTooltip(progress)
        P.Items:Stop()
        ClearButtonFeedback(header)
    end)
    self:RefreshAutomation()
end

function View:RefreshAutomation()
    local button = self.auto
    if not button then return end
    local a, b = P:GetAutomation()
    button.check:SetShown(a and b)
    button.partial:SetShown(a ~= b)
    if IsTooltipOpen(button) then AutomationTooltip(GameTooltip) end
end

local function GroupButton(content)
    local button = Button(content, function(owner, click)
        if click == "LeftButton" then P:ToggleGroup(owner.groupKey) end
    end)
    button.label = Text(button)
    button.label:SetPoint("LEFT", TITLE_PAD_X, 0)
    button.label:SetJustifyV("MIDDLE")
    AddTitleHighlight(button, button.label)
    return button
end

local function ResetItemHighlight(view)
    local anchor = view.itemHoverAnchor
    if anchor then anchor:SetIconBorderColor(ITEM_BORDER) end
    local row = view.rowsByQuestID[view.itemHoverQuestID]
    if row then row.itemHighlight:Hide() end
    view.itemHoverAnchor, view.itemHoverOwner, view.itemHoverQuestID = nil, nil, nil
end

function View:ScrollToTop()
    ResetItemHighlight(self)
    self.itemHoverOrigin = nil
    if self.scrollAnimation or self.scroll:GetVerticalScroll() ~= 0 then self:AnimateScrollTo(0) end
end

function View:ClearItemHover(owner, animateReturn)
    if owner and owner ~= self.itemHoverAnchor and owner ~= self.itemHoverOwner then return end
    ResetItemHighlight(self)
    local origin = self.itemHoverOrigin
    if origin and animateReturn and not self.rendering and self.frame:IsVisible() then
        self:AnimateScrollTo(origin)
    elseif origin or not owner then
        self.itemHoverOrigin = nil
        self:StopScrollAnimation()
        if origin then self:ScrollTo(origin, true) end
    end
end

function View:HighlightItem(anchor, owner)
    if not anchor or not anchor.questID or not anchor:IsVisible() then return end
    if self.itemHoverAnchor == anchor and self.itemHoverOwner == owner then return end
    ResetItemHighlight(self)
    local previewScroll = anchor.previewScroll and not self.wheelTarget
    if previewScroll then self:StopScrollAnimation() end
    self.itemHoverAnchor, self.itemHoverOwner, self.itemHoverQuestID = anchor, owner, anchor.questID
    anchor:SetIconBorderColor(GOLD)
    local row = self.rowsByQuestID[anchor.questID]
    if row then
        row.itemHighlight:Show()
        -- Inline items move with the list. Preview only from a stationary dock.
        if previewScroll and self.range > 0 then
            local offset, height = self.scroll:GetVerticalScroll(), self.scroll:GetHeight()
            if row.titleTop < offset or row.titleBottom > offset + height then
                -- Preserve the starting offset when re-entering during the return.
                self.itemHoverOrigin = self.itemHoverOrigin or offset
                self:AnimateScrollTo(row.titleTop - min(20, height / 4))
            end
        end
    end
    self:UpdateScrollbar()
end

function View:GetItemTooltipAnchor(anchor)
    local preferLeft = not self.config or self.config.itemSide ~= "right"
    local left, right = anchor:GetLeft(), anchor:GetRight()
    local list = self.frame
    local listLeft, listRight = list:GetLeft(), list:GetRight()
    if left and right and listLeft and listRight then
        preferLeft = left + right <= listLeft + listRight
        local screenLeft, screenRight = UIParent:GetLeft(), UIParent:GetRight()
        if screenLeft and screenRight then
            local leftSpace, rightSpace = left - screenLeft, screenRight - right
            local preferred = preferLeft and leftSpace or rightSpace
            local opposite = preferLeft and rightSpace or leftSpace
            if preferred < ITEM_TOOLTIP_SIDE_SPACE and opposite > preferred then
                preferLeft = not preferLeft
            end
        end
    end
    return preferLeft and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
end

local function OnItemEnter(anchor)
    View:HighlightItem(anchor, anchor)
    Tooltip(anchor)
end

local function OnItemLeave(anchor)
    View:ClearScrollHover(anchor)
    View:ClearItemHover(anchor, true)
    EndTooltip(anchor)
    View:UpdateScrollbar()
end

local function OnItemHide(anchor)
    View:ClearScrollHover(anchor)
    View:ClearItemHover(anchor)
    EndTooltip(anchor)
end

local function ItemSlot(parent, size)
    local frame = GUI:CreateIconSlot(parent, {
        variant = "bare", size = size, shape = ITEM.shape, border = ITEM.border, zoom = ITEM.zoom, animate = false,
        borderColor = ITEM_BORDER,
    })
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", OnItemEnter)
    frame:SetScript("OnLeave", OnItemLeave)
    frame:SetScript("OnHide", OnItemHide)
    frame.shadowHandle = GUI:CreateShapeShadow(frame)
    frame.itemSize = size
    GUI:ApplyShapeShadow(frame.shadowHandle, ITEM, { anchor = frame, width = size, height = size })
    return frame
end

local function SizeItemSlot(frame, size)
    if frame.itemSize == size then return end
    frame.itemSize = size
    frame:SetIconAppearance({ size = size, shape = ITEM.shape, border = ITEM.border, zoom = ITEM.zoom })
    GUI:ApplyShapeShadow(frame.shadowHandle, ITEM, { anchor = frame, width = size, height = size })
end

local function AppendSlot(view, frame, row, viewport)
    if frame.questID ~= row.id or frame.itemID ~= row.item.id then OnItemHide(frame) end
    frame.questID, frame.itemID = row.id, row.item.id
    frame.scrollTooltip = viewport == view.scroll
    frame.previewScroll = viewport ~= view.scroll
    SetTooltipText(frame, row.title, T("item.unavailable", "This item is currently unavailable."))
    if frame.itemIcon ~= row.item.icon then
        frame.itemIcon = row.item.icon
        frame:SetIcon(row.item.icon)
    end
    local index = #view.slots + 1
    local slot = view.slotPool[index]
    if not slot then slot = {}; view.slotPool[index] = slot end
    slot.anchor, slot.questID, slot.item, slot.clipped = frame, row.id, row.item, viewport ~= nil
    slot.viewport = viewport
    view.slots[index] = slot
    frame:Show()
end

local function InsertQuestLink(questID)
    local insert = ChatFrameUtil and ChatFrameUtil.InsertLink
    if not insert then return end
    local ok, link = Security.SafeCall("YQuestTracker.GetQuestLink", GetQuestLink, questID)
    if ok and not Security.IsSecretValue(link) and type(link) == "string" and link ~= "" then
        Security.SafeCall("YQuestTracker.InsertQuestLink", insert, link)
    end
end

local function NewRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.nav = Button(row, function(owner, button)
        if button == "LeftButton" then P.Actions:ToggleNavigation(owner.questRow.questID) end
    end)
    local circle = row.nav:CreateTexture(nil, "BACKGROUND")
    circle:SetPoint("CENTER")
    row.nav.circle = circle
    Icon(row.nav, 16)
    row.nav.dots = {}
    for index = 1, 3 do
        local dot = row.nav:CreateTexture(nil, "ARTWORK")
        dot:SetSize(2, 2)
        dot:SetPoint("CENTER", (index - 2) * 4, 0)
        row.nav.dots[index] = dot
    end
    row.title = Button(row, function(owner, button)
        if button == "LeftButton" then
            EndTooltip(owner)
            local questID = owner.questRow.questID
            local ok, modified = Security.SafeCall("YQuestTracker.IsChatLinkClick", IsModifiedClick, "CHATLINK")
            if ok and not Security.IsSecretValue(modified) and modified == true then
                InsertQuestLink(questID)
            elseif not IsShiftKeyDown() then
                P.Actions:Open(questID, owner)
            end
        elseif button == "RightButton" then
            EndTooltip(owner)
            P.Actions:OpenMenu(owner, owner.questRow.questID)
        end
    end)
    row.title.questTitle = true
    row.itemHighlight = row.title:CreateTexture(nil, "BACKGROUND")
    row.itemHighlight:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.19)
    row.itemHighlight:Hide()
    row.label = Text(row.title)
    row.label:SetJustifyV("MIDDLE")
    row.itemHighlight:SetAllPoints(AddTitleHighlight(row.title, row.label))
    row.more = Button(row, function(owner)
        EndTooltip(owner)
        P.Actions:OpenMenu(owner, owner.questRow.questID)
    end)
    row.more.tip = T("tooltip.more", "Quest actions")
    row.more:SetSize(ROW_MORE_WIDTH, 18)
    Icon(row.more, 13)
    Symbol(row.more, "...", nil, WHITE)
    row.more:SetAlpha(0)
    row.nav.questRow, row.title.questRow, row.more.questRow = row, row, row
    row.badge = row:CreateTexture(nil, "ARTWORK")
    row.badge:SetSize(QUEST_BADGE_SIZE, QUEST_BADGE_SIZE)
    TryAtlas(row.badge, P.QuestTypeAtlas.dungeon)
    row.badge:Hide()
    row.eliteBadge = row:CreateTexture(nil, "ARTWORK")
    row.eliteBadge:SetSize(QUEST_BADGE_SIZE, QUEST_BADGE_SIZE)
    TryAtlas(row.eliteBadge, P.QuestTypeAtlas.elite)
    row.eliteBadge:Hide()
    row.clock = Text(row)
    row.clock:SetWordWrap(false)
    row.clockIcon = row:CreateTexture(nil, "ARTWORK")
    row.check = CompletionCheck(row, 12, "OVERLAY")
    row.objectives = {}
    return row
end

local function SetLabel(text, value, width, wrap, size, measureHeight)
    width = max(1, width)
    local layout = text.questLabelLayout
    if layout and layout.value == value and layout.width == width and layout.wrap == wrap
        and layout.font == text.questFontVersion then return layout.height, layout.natural end
    layout = layout or {}
    text.questLabelLayout = layout
    layout.value, layout.width, layout.wrap, layout.font = value, width, wrap, text.questFontVersion
    text:SetWidth(width)
    text:SetWordWrap(wrap)
    if text.SetMaxLines then text:SetMaxLines(wrap and 0 or 1) end
    text:SetText(value)
    layout.height = (wrap or measureHeight) and max(size, ceil(text:GetStringHeight())) or size
    layout.natural = min(width, max(1, ceil(text:GetStringWidth())))
    return layout.height, layout.natural, true
end

local function RenderObjectives(row, objectives, y, width, indent, config, timers)
    local count = objectives and #objectives or 0
    local lineWidth = width - indent - 2
    for index = 1, count do
        local objective = objectives[index]
        local line = row.objectives[index]
        if not line then
            line = Button(row)
            line.label = Text(line)
            line.tipLabel = line.label
            line.label:SetPoint("TOPLEFT", 12, 0)
            line.marker = Text(line)
            line.marker:SetPoint("TOPLEFT")
            line.marker:SetText("-")
            SetColor(line.marker, WHITE)
            line.check = CompletionCheck(line, 10, "ARTWORK")
            row.objectives[index] = line
        end
        local text = objective.text
        if objective.percent then
            text = T("scenario.percent"):format(text, objective.percent)
        elseif objective.quantity and objective.total then
            text = T("scenario.count"):format(objective.quantity, objective.total, text)
        end
        local size = SetFont(line.label, config, "objective")
        local done = objective.finished and not objective.failed
        local lineHeight, _, layoutChanged = SetLabel(line.label, text, lineWidth - 13, config.wrapObjectives, size)
        SetColor(line.label, objective.failed and RED or done and OBJECTIVE_DONE or WHITE)
        if line.markerFontSize ~= size then
            line.markerFontSize = size
            local checkSize = min(size, 10)
            line.check:SetSize(checkSize, checkSize)
            line.check:SetPoint("TOPLEFT", 0, -floor(max(0, size - 10) / 2))
        end
        line.marker:SetShown(not done and not objective.heading)
        line.check:SetShown(done == true)
        if timers and objective.expiresAt and not (objective.finished or objective.failed) then
            line.expiresAt = objective.expiresAt
            if not line.clock then
                line.clock = Text(line)
                line.clock:SetWordWrap(false)
            end
            line.clock:ClearAllPoints()
            line.clock:SetPoint("TOPLEFT", 12, -lineHeight - 1)
            line.clock:SetWidth(lineWidth - 13)
            lineHeight = lineHeight + 1 + SetFont(line.clock, config, "objective")
            line.clock:Show()
            timers[#timers + 1] = line
        elseif line.clock then
            line.clock:Hide()
        end
        line.tip, line.tipDetail = text, objective.detail
        line:ClearAllPoints()
        y = y + config.objectiveGap
        line:SetPoint("TOPLEFT", indent, -y)
        line:SetSize(lineWidth, lineHeight + 1)
        line:Show()
        if layoutChanged and IsTooltipOpen(line) then Tooltip(line) end
        y = y + lineHeight + 1
    end
    for index = count + 1, #row.objectives do row.objectives[index]:Hide() end
    return y
end

local function AddScenarioIcons(rows, entries, heading)
    if not entries then return end
    rows[#rows + 1] = { text = heading, heading = true }
    for _, entry in ipairs(entries) do
        local text = entry.name or heading
        if entry.icon then text = ("|T%d:0:0:0:0|t %s"):format(entry.icon, text) end
        rows[#rows + 1] = { text = text, detail = entry.description }
    end
end

local function ScenarioObjectives(scenario)
    local timer, bonus, spells, traits = scenario.timer, scenario.bonusSteps, scenario.spells, scenario.traits
    if not (timer or bonus or spells or traits) then return scenario.objectives end

    local rows = {}
    if timer then
        local challenge = timer.kind == "challenge"
        local label = T(challenge and "scenario.challengeTimer" or "scenario.provingTimer")
        if timer.level then label = T("scenario.challengeLevel"):format(timer.level) end
        if timer.wave and timer.wave > 0 then label = label .. " · " .. T("scenario.wave"):format(timer.wave) end
        rows[#rows + 1] = { text = label, heading = true, expiresAt = timer.expiresAt }
        if timer.deathCount then
            local detail = timer.timeLost and T("scenario.deathTime"):format(floor(timer.timeLost))
            rows[#rows + 1] = { text = T("scenario.deaths"):format(timer.deathCount), detail = detail }
        end
        if timer.score then rows[#rows + 1] = { text = T("scenario.score"):format(timer.score) } end
        AddScenarioIcons(rows, timer.affixes, T("scenario.affixes"))
    end
    for _, objective in ipairs(scenario.objectives or EMPTY) do rows[#rows + 1] = objective end
    for _, step in ipairs(bonus or EMPTY) do
        rows[#rows + 1] = { text = step.title or T("scenario.bonus"), heading = true,
            finished = step.complete, failed = step.failed }
        for _, objective in ipairs(step.objectives) do rows[#rows + 1] = objective end
    end
    AddScenarioIcons(rows, spells, T("scenario.spells"))
    AddScenarioIcons(rows, traits, T("scenario.traits"))
    return rows
end

local function ClickQuestPopup(button, click)
    local popup = button.popup
    if click ~= "LeftButton" or not popup or not button:IsVisible() then return end
    EndTooltip(button)
    P.Actions:OpenQuestPopup(popup.questID, popup.type)
end

function View:RenderPopups(popups, y, width)
    local count = 0
    for _, popup in ipairs(popups) do
        if popup.title then
            count = count + 1
            local button = self.popupRows[count]
            if not button then
                button = Button(self.content, ClickQuestPopup)
                button.label = Text(button)
                button.label:SetPoint("TOPLEFT", 2, -2)
                AddTitleHighlight(button):SetAllPoints()
                self.popupRows[count] = button
            end
            local offer = popup.type == "OFFER"
            local label = T(offer and "popup.offer" or "popup.complete"):format(popup.title)
            local detail = T(offer and "popup.viewOffer" or "popup.viewComplete")
            local size = SetFont(button.label, self.config, "title", nil, offer and GOLD or READY)
            local height = SetLabel(button.label, label, width - 4, self.config.wrapTitles, size) + 4
            button.popup = popup
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 0, -y)
            button:SetSize(width, height)
            button:Show()
            SetTooltipText(button, label, detail)
            y = y + height + self.config.questGap
        end
    end
    for i = count + 1, #self.popupRows do
        local button = self.popupRows[i]
        button.popup = nil
        button:Hide()
    end
    return y
end

function View:RenderScenario(scenario, y, width)
    local block = self.scenarioBlock
    if not scenario then
        if block then
            block.scenario, block.displayObjectives = nil, nil
            block:Hide()
        end
        return y
    end
    if not block then
        block = GUI:CreateFrame(self.content)
        block.title, block.stage, block.objectives = Text(block), Text(block), {}
        block.title:SetPoint("TOPLEFT", 2, 0)
        block.stage:SetPoint("TOPLEFT", block.title, "BOTTOMLEFT", 0, -3)
        self.scenarioBlock = block
    end
    local config = self.config
    local heading = scenario.title
    local stage
    if scenario.complete then
        stage = T("scenario.complete")
    else
        stage = T("scenario.stage"):format(scenario.current, scenario.total)
        if scenario.stepTitle and scenario.stepTitle ~= heading then stage = stage .. " · " .. scenario.stepTitle end
    end
    local titleSize = SetFont(block.title, config, "section", nil, P:GetSectionColor("current", config))
    local stageSize = SetFont(block.stage, config, "title", nil, scenario.failed and RED or scenario.complete and READY or GOLD)
    local height = SetLabel(block.title, heading, width - 4, config.wrapTitles, titleSize) + 3
    height = height + SetLabel(block.stage, stage, width - 4, config.wrapTitles, stageSize)
    if block.scenario ~= scenario then
        block.scenario, block.displayObjectives = scenario, ScenarioObjectives(scenario)
    end
    height = RenderObjectives(block, block.displayObjectives, height, width, SUBGROUP_INDENT, config, self.timers)
    if y > 0 then y = y + 5 end
    block:ClearAllPoints()
    block:SetPoint("TOPLEFT", 0, -y)
    block:SetSize(width, height)
    block:Show()
    return y + height + config.questGap
end

local function ApplyQuestColor(text, quest)
    if quest.ready then SetColor(text, READY); return end
    if quest.failed then SetColor(text, WHITE); return end
    local r, g, b = quest.r, quest.g, quest.b
    if not r and quest.level and quest.level > 0 and GetQuestDifficultyColor then
        local color = GetQuestDifficultyColor(quest.level)
        if color then r, g, b = color.r, color.g, color.b end
    end
    text:SetTextColor(r or GOLD[1], g or GOLD[2], b or GOLD[3])
end

local function SetNavigation(button, quest, current)
    local failed = quest.failed == true
    if button.questReady ~= quest.ready or button.questFailed ~= failed or button.currentNavigation ~= current then
        button.questReady, button.questFailed, button.currentNavigation = quest.ready, failed, current
        if not TryAtlas(button.circle, current and "ui-questpoi-questnumber-supertracked" or "ui-questpoi-questnumber") then
            local mask = GUI:GetIconAppearancePreset("circle").mask
            button.circle:SetSize(MIN_TITLE_HEIGHT, MIN_TITLE_HEIGHT)
            button.circle:SetTexture(mask)
            button.circle:SetVertexColor(current and 0.94 or 0.30, current and 0.68 or 0.17, current and 0.23 or 0.09)
            button.circle:Show()
        else
            button.circle:SetSize(NAV_ATLAS_SIZE, NAV_ATLAS_SIZE)
            button.circle:SetVertexColor(1, 1, 1)
        end
        if failed then
            TryAtlas(button.icon, "common-icon-redx")
            button.icon:SetVertexColor(1, 1, 1)
            button.glyph:Hide()
        elseif quest.ready then
            Symbol(button, "?", "questlog-questtypeicon-quest", GOLD)
        else
            button.icon:Hide()
            button.glyph:Hide()
        end
        local showDots = not (quest.ready or failed)
        for _, dot in ipairs(button.dots) do
            if showDots then
                if current then dot:SetColorTexture(0.25, 0.13, 0.04, 1)
                else dot:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) end
            end
            dot:SetShown(showDots)
        end
    end
    button:SetAlpha((current or quest.ready or failed) and 1 or quest.watched and 0.96 or 0.90)
    local tip = current and T("tooltip.navigating", "Stop navigating to this quest")
        or quest.navigable and T("tooltip.navigation", "Navigate to this quest")
        or T("tooltip.navigationUnavailable", "Select this quest for navigation. No waypoint is available.")
    SetTooltipText(button, tip)
end

function View:RenderRow(quest, y, width, indent)
    local config = self.config
    self.rowCount = self.rowCount + 1
    local row = self.rows[self.rowCount]
    if not row then row = NewRow(self.content); self.rows[self.rowCount] = row end
    if row.questID ~= quest.id then
        P.Actions:ReleaseRow(row)
        ClearButtonFeedback(row.title)
        ClearButtonFeedback(row.nav)
        ClearButtonFeedback(row.more)
        for _, line in ipairs(row.objectives) do EndTooltip(line) end
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", self.content, "TOPLEFT", indent, -y)
    row:SetWidth(width)
    row.questID, row.expiresAt = quest.id, not quest.failed and quest.expiresAt or nil
    self.rowsByQuestID[quest.id] = row
    row.itemHighlight:SetShown(self.itemHoverQuestID == quest.id)
    local itemID = quest.item and (quest.item.id or -quest.id)
    local inline = itemID and config.itemLayout == "row" and not self.seenInline[itemID]
    if inline then self.seenInline[itemID] = true end
    local leftItem = inline and config.itemSide == "left"
    local itemInset = inline and config.itemSize + 3 or 0
    local left = leftItem and itemInset or 0
    local right = inline and not leftItem and itemInset or 0
    row.nav:ClearAllPoints()
    row.nav:SetPoint("TOPLEFT", left, 0)
    SetNavigation(row.nav, quest, self.navigation == quest.id)
    row.more:ClearAllPoints()
    row.more:SetPoint("TOPRIGHT", -right, -1)
    if inline then
        if not row.item then row.item = ItemSlot(row, config.itemSize) end
        row.item:ClearAllPoints()
        row.item:SetPoint(leftItem and "TOPLEFT" or "TOPRIGHT")
        SizeItemSlot(row.item, config.itemSize)
        AppendSlot(self, row.item, quest, self.scroll)
    elseif row.item then
        row.item:Hide()
    end

    local title = P.Model.QuestTitle(quest)
    local titleSize = SetFont(row.label, config, "title")
    -- The visible glyphs sit slightly above the center of the font's layout box.
    local titleVisualOffset = titleSize / 8
    if row.titleVisualOffset ~= titleVisualOffset then
        row.titleVisualOffset = titleVisualOffset
        row.label:SetPoint("LEFT", row.nav, "RIGHT", NAV_GAP, -titleVisualOffset)
    end
    local showEliteBadge = config.showQuestTypeIcons and quest.elite == true and HasAtlas(P.QuestTypeAtlas.elite)
    local showDungeonBadge = config.showQuestTypeIcons and quest.dungeon == true and HasAtlas(P.QuestTypeAtlas.dungeon)
    local showCheck = quest.ready and config.completionMark
    local showClock = row.expiresAt ~= nil
    local eliteSpace = showEliteBadge and QUEST_BADGE_SPACING or 0
    local badgeSpace = eliteSpace + (showDungeonBadge and QUEST_BADGE_SPACING or 0)
    local metadata = badgeSpace + (showCheck and 13 or 0)
    local titleButtonWidth = width - left - right - TEXT_INSET - ROW_MORE_WIDTH
    local clock, clockIcon = row.clock, row.clockIcon
    local clockText, clockColor, clockTextWidth, clockSpan, iconSpace = nil, nil, nil, 0, 0
    local iconSize = 0
    local inlineClock = false
    if showClock or quest.failed then
        SetFont(clock, config, "title")
        ResetClockScale(clock)
        if showClock then
            clockText, clockColor = ClockLabel(row, ceil(row.expiresAt - GetTime()))
            if TryAtlas(clockIcon, "questlog-questtypeicon-clockyellow") then
                iconSize = max(MIN_CLOCK_ICON_SIZE, titleSize)
                clockIcon:SetSize(iconSize, iconSize)
                iconSpace = iconSize + CLOCK_GAP
            end
        else
            clockText, clockColor = T("state.failed", "Failed"), RED
        end
        clockTextWidth = clock:GetUnboundedStringWidthForText(clockText)
        clockSpan = iconSpace + ceil(clockTextWidth) + CLOCK_TEXT_PAD
        if showClock then
            local titleNatural = ceil(row.label:GetUnboundedStringWidthForText(title))
            inlineClock = titleNatural + metadata + CLOCK_GAP + clockSpan <= titleButtonWidth
        end
    end
    local avail = titleButtonWidth - metadata - (inlineClock and (clockSpan + CLOCK_GAP) or 0)
    local titleHeight, titleWidth = SetLabel(row.label, title, avail, config.wrapTitles, titleSize, true)
    local titleBandHeight = max(MIN_TITLE_HEIGHT, titleHeight + 4)
    local titleOffset = (titleBandHeight - titleHeight) / 2 + titleVisualOffset
    local height = max(titleBandHeight, titleOffset + titleHeight + 1)
    row.nav:SetSize(NAV_WIDTH, titleBandHeight)
    SizeTitleHighlight(row.title.titleHighlight, titleWidth, titleHeight)
    ApplyQuestColor(row.label, quest)
    row.title:ClearAllPoints()
    row.titleTop, row.titleBottom = y + titleOffset, y + titleOffset + titleHeight
    row.title:SetPoint("TOPLEFT", left + TEXT_INSET, -titleOffset)
    row.title:SetSize(max(1, titleButtonWidth), height - titleOffset)
    row.title.tip = title
    local elite = quest.elite and T("type.elite", "Elite quest")
    local dungeon = quest.dungeon and T("type.dungeon", "Dungeon quest")
    local ready = quest.ready and T("state.ready", "Ready to turn in")
    row.title.tipDetail = elite or dungeon or ready
    if elite and dungeon then row.title.tipDetail = elite .. " · " .. dungeon end
    local badgeX, badgeY = titleWidth + 2, 2 - titleSize / 2
    if showEliteBadge then row.eliteBadge:SetPoint("LEFT", row.title, "TOPLEFT", badgeX, badgeY) end
    if showDungeonBadge then row.badge:SetPoint("LEFT", row.title, "TOPLEFT", badgeX + eliteSpace, badgeY) end
    row.eliteBadge:SetShown(showEliteBadge == true)
    row.badge:SetShown(showDungeonBadge == true)
    row.check:ClearAllPoints()
    row.check:SetPoint("TOPLEFT", row.title, "TOPLEFT", badgeX + badgeSpace, -2)
    row.check:SetShown(showCheck == true)

    clock:ClearAllPoints()
    clockIcon:ClearAllPoints()
    if clockText then
        local clockX, clockY, limit = left + TEXT_INSET, height, width - right
        if inlineClock then
            clockX, clockY, limit = clockX + titleWidth + metadata + CLOCK_GAP, titleOffset, limit - ROW_MORE_WIDTH
        elseif showClock and limit - clockX < clockSpan then
            -- Use the full row under the title and any inline item before reducing the font.
            clockX, clockY, limit = TITLE_PAD_X, max(height, inline and config.itemSize or 0), width
        end
        local textWidth = max(1, limit - clockX - iconSpace)
        clock:SetWidth(textWidth)
        clock.questClockWidth = max(1, textWidth - CLOCK_TEXT_PAD)
        SetClockLabel(clock, clockText, clockColor, clockTextWidth)
        local textHeight = max(titleSize, ceil(clock:GetStringHeight()))
        local lineHeight = max(textHeight, iconSize)
        local textY = inlineClock and clockY or clockY + (lineHeight - textHeight) / 2
        clock:SetPoint("TOPLEFT", clockX + iconSpace, -textY)
        clock:Show()
        if iconSize > 0 then
            clockIcon:SetPoint("LEFT", clock, "LEFT", -iconSpace, 0)
        else
            clockIcon:Hide()
        end
        if showClock then self.timers[#self.timers + 1] = row end
        if not inlineClock then height = clockY + lineHeight + TITLE_PAD_Y end
    else
        clock:Hide()
        clockIcon:Hide()
    end

    if inline then height = max(height, config.itemSize) end
    height = RenderObjectives(row, not (quest.ready or quest.failed) and quest.objectives, height, width, TEXT_INSET, config)
    row:SetHeight(height)
    row:Show()
    return y + height + config.questGap
end

function View:RenderGroup(group, y, indent, width, closed, color)
    self.groupCount = self.groupCount + 1
    local button = self.groups[self.groupCount]
    if not button then button = GroupButton(self.content); self.groups[self.groupCount] = button end
    if button.groupKey ~= group.key then EndTooltip(button) end
    local current = group.key == "current"
    local size = SetFont(button.label, self.config, "section", current and 2 or indent > 0 and SUBGROUP_FONT_OFFSET or 0, color)
    local title = group.label or ""
    if closed then title = ("%s (%d)"):format(title, group.count) end
    local groupWidth = width - indent
    local textHeight, textWidth = SetLabel(button.label, title, groupWidth - 2 * TITLE_PAD_X, false, size, true)
    local height = textHeight + 2 * TITLE_PAD_Y
    button.groupKey = group.key
    button.xpGroup = group.isLocation and group or nil
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", indent, -y)
    button:SetSize(groupWidth, height)
    SizeTitleHighlight(button.titleHighlight, textWidth, textHeight)
    button:Show()
    local detail = closed and T("tooltip.expand") or T("tooltip.collapse")
    if button.tip == group.label and button.tipDetail == detail and button.xpGroup
        and self.groupTooltipOwner == button and IsTooltipOpen(button) then
        GroupTooltip(button, true)
    else
        SetTooltipText(button, group.label, detail)
    end
    return y + height
end

local function OpenExtraRow(button, click)
    local entry = button.entry
    if not entry or not entry.recipeID then return end
    if click == "LeftButton" then
        P.Recipes:Click(entry)
    elseif click == "RightButton" then
        P.Actions:OpenRecipeMenu(button, entry)
    end
end

local function ReleaseExtraRow(row)
    P.Actions:ReleaseRow(row)
    row.title.entry = nil
    ClearButtonFeedback(row.title)
    for _, line in ipairs(row.objectives) do EndTooltip(line) end
end

function View:RenderExtraSection(key, title, entries, y, width, state)
    if not entries or #entries == 0 then return y end
    local config = self.config
    local groupKey = "extra:" .. key
    local closed = state.closed[groupKey] == true
    if config.displayMode ~= "minimal" then
        if y > 0 then y = y + 5 end
        y = self:RenderGroup({ key = groupKey, label = title, count = #entries },
            y, 0, width, closed, P:GetSectionColor("current", config))
    end
    if closed then return y end

    local recipeSection = key == "recipes"
    local rowIndent, fontRole, fontOffset = 0, "title", 0
    if recipeSection then
        rowIndent, fontRole, fontOffset = SUBGROUP_INDENT, "section", SUBGROUP_FONT_OFFSET
    end
    local rowWidth = width - rowIndent
    local titleWidth = rowWidth - 2 - (recipeSection and TITLE_PAD_X or 2)
    for _, entry in ipairs(entries) do
        self.extraCount = self.extraCount + 1
        local row = self.extraRows[self.extraCount]
        if not row then
            row = GUI:CreateFrame(self.content)
            row.title, row.objectives = Button(row, OpenExtraRow), {}
            row.title.label = Text(row.title)
            row.title.tipLabel = row.title.label
            row.title:SetPoint("TOPLEFT", 2, 0)
            row.title.label:SetPoint("TOPLEFT")
            self.extraRows[self.extraCount] = row
        end
        if row.sectionKey ~= groupKey or row.entryKey ~= entry.key then
            ReleaseExtraRow(row)
        end
        local button = row.title
        if row.sectionKey ~= groupKey then
            if recipeSection and not button.recipeHighlight then
                button.recipeHighlight = AddTitleHighlight(button, button.label)
            end
            button.titleHighlight = recipeSection and button.recipeHighlight or nil
        end
        row.sectionKey, row.entryKey = groupKey, entry.key
        button.entry, button.questRow = entry, row
        button:SetMouseClickEnabled(entry.recipeID ~= nil)
        SetTooltipText(button, entry.title)
        local size = SetFont(button.label, config, fontRole, fontOffset, GOLD)
        local height, textWidth = SetLabel(button.label, entry.title, titleWidth, config.wrapTitles, size, recipeSection)
        if button.titleHighlight then SizeTitleHighlight(button.titleHighlight, textWidth, height) end
        button:SetSize(rowWidth - 4, height + 1)
        height = RenderObjectives(row, entry.objectives, height + 1, rowWidth, SUBGROUP_INDENT, config, self.timers)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.content, "TOPLEFT", rowIndent, -y)
        row:SetSize(rowWidth, height)
        row:Show()
        y = y + height + config.questGap
    end
    return y
end

function View:RenderDocks(items, size, width, mode, side, listHeight, railLimit)
    local gap = ITEM_GAP
    local columns = max(1, floor((width + gap) / (size + gap)))
    local dockCount = mode ~= "row" and #items or 0
    local sideMode = mode == "side" and dockCount > 0
    local stripHeight = (mode == "above" or mode == "below") and ceil(dockCount / columns) * (size + gap) or 0
    local left = side == "left"
    local rail = self.rail
    local shadowInset = ceil(size / 6)
    local shadowGutter = min(gap, shadowInset)
    rail:ClearAllPoints()
    rail:SetPoint(left and "TOPRIGHT" or "TOPLEFT", self.scroll, left and "TOPLEFT" or "TOPRIGHT",
        (left and -1 or 1) * (gap - shadowGutter), shadowInset)
    local contentHeight = max(size, dockCount * (size + gap) - gap)
    local railHeight = max(1, min(railLimit - shadowInset, contentHeight))
    rail:SetSize(size + 2 * shadowGutter, railHeight + 2 * shadowInset)
    self.railContent:SetSize(size + 2 * shadowGutter, contentHeight + 2 * shadowInset)
    self.railRange = contentHeight - railHeight
    rail:SetVerticalScroll(min(self.railRange, rail:GetVerticalScroll()))
    rail:SetShown(sideMode)
    for index = 1, dockCount do
        local item = items[index]
        local dock = self.docks[index]
        if not dock then dock = ItemSlot(self.frame, size); self.docks[index] = dock end
        local parent = sideMode and self.railContent or self.frame
        if dock:GetParent() ~= parent then dock:SetParent(parent) end
        SizeItemSlot(dock, size)
        dock:ClearAllPoints()
        if sideMode then
            dock:SetPoint("TOPLEFT", parent, "TOPLEFT", shadowGutter, -shadowInset - (index - 1) * (size + gap))
        else
            local row, col = floor((index - 1) / columns), (index - 1) % columns
            local y = mode == "above" and stripHeight or -(listHeight + gap)
            dock:SetPoint(left and "TOPLEFT" or "TOPRIGHT", self.frame, left and "TOPLEFT" or "TOPRIGHT",
                (left and 1 or -1) * col * (size + gap), y - row * (size + gap))
        end
        AppendSlot(self, dock, item, sideMode and rail or nil)
    end
    for index = dockCount + 1, #self.docks do self.docks[index]:Hide() end
    return stripHeight, sideMode and railHeight + shadowInset or 0
end

local function SetHeaderFonts(view, config, offset)
    local size = SetFont(view.heading, config, "heading", offset)
    SetFont(view.count, config, "heading", offset, WHITE)
    SetFont(view.auto.label, config, "heading", offset, WHITE)
    return size
end

function View:LayoutHeader(snapshot, config, collapsed)
    local header = self.header
    local point = collapsed and config.collapsedHeaderSide == "right" and "TOPRIGHT" or "TOPLEFT"
    if self.headerPoint ~= point then
        self.headerPoint = point
        header:ClearAllPoints()
        header:SetPoint(point, self.frame, point)
    end
    self.count:SetText(T("tracker.count", "%d/%d"):format(snapshot.count, snapshot.capacity))
    local size = SetHeaderFonts(self, config)
    local height = max(23, size + 4)
    local countWidth = ceil(self.count:GetUnboundedStringWidth())
    local titleWidth = ceil(self.heading:GetUnboundedStringWidth())
    local inset = collapsed and HEADER_ICON_SIZE + 3 or 0
    local width = config.width
    local minControls = collapsed and 0 or HEADER_BUTTON_SPACE + AUTO_ICON_WIDTH + HEADER_GAP
    local textSpace = width - inset - HEADER_GAP - minControls
    if titleWidth + countWidth > textSpace then
        local fittedSize = max(8, floor(size * textSpace / (titleWidth + countWidth)))
        SetHeaderFonts(self, config, fittedSize - size)
        countWidth = ceil(self.count:GetUnboundedStringWidth())
        titleWidth = ceil(self.heading:GetUnboundedStringWidth())
    end
    local autoWidth = ceil(self.auto.label:GetUnboundedStringWidth()) + 16
    local titleSpace = width - inset - HEADER_GAP - countWidth
    local showAutoLabel = not collapsed and titleWidth + HEADER_BUTTON_SPACE + autoWidth + HEADER_GAP <= titleSpace
    if not showAutoLabel then autoWidth = AUTO_ICON_WIDTH end

    if collapsed then
        width = min(width, inset + titleWidth + HEADER_GAP + countWidth + 4)
    else
        titleSpace = titleSpace - HEADER_BUTTON_SPACE - autoWidth - HEADER_GAP
    end
    self.heading:ClearAllPoints()
    self.heading:SetPoint("LEFT", header, "LEFT", inset, 0)
    local headingWidth = max(1, min(titleWidth, titleSpace))
    self.heading:SetWidth(headingWidth)
    self.count:SetWidth(countWidth)
    self.auto.label:SetShown(showAutoLabel)
    self.auto:SetSize(autoWidth, height)
    header:SetSize(width, height)
    header.titleHighlight:SetSize(min(width, inset + headingWidth + HEADER_GAP + countWidth + 4), height)

    if self.headerCollapsed ~= collapsed then
        self.headerCollapsed = collapsed
        header.icon:SetShown(collapsed and header.hasQuestIcon)
        header.glyph:SetShown(collapsed and not header.hasQuestIcon)
        self.auto:SetShown(not collapsed)
        self.watch:SetShown(not collapsed)
        self.area:SetShown(not collapsed)
        self.fold:SetShown(not collapsed)
        if IsTooltipOpen(header) then HeaderTooltip(GameTooltip) end
    end
    return height
end

local function SizeProgressTexture(texture, width, height)
    if width <= 0 then
        if texture:IsShown() then texture:Hide() end
        return
    end
    if texture.progressWidth ~= width or texture.progressHeight ~= height then
        texture:SetSize(width, height)
        texture.progressWidth, texture.progressHeight = width, height
    end
    if not texture:IsShown() then texture:Show() end
    return true
end

local function DrawProgressTexture(texture, width, height, color, material, fraction)
    if not SizeProgressTexture(texture, width, height) then return end
    if texture.progressMaterial ~= material then
        texture:SetTexture(material)
        texture.progressMaterial = material
        texture.progressColor, texture.progressFraction = nil, nil
    end
    if texture.progressColor ~= color then
        texture:SetVertexColor(unpack(color))
        texture.progressColor = color
    end
    if texture.progressFraction ~= fraction then
        texture:SetTexCoord(0, fraction, 0, 1)
        texture.progressFraction = fraction
    end
end

local function ProgressPixelSize(meter)
    -- Read the current resolution rather than the shared scale cache, which refreshes after the display event.
    local factor = PixelUtil and PixelUtil.GetPixelToUIUnitFactor and PixelUtil.GetPixelToUIUnitFactor()
    local scale = factor and GUI:GetPixelLayoutScale(meter)
    if scale and factor > 0 and factor < math.huge then return factor / scale end
    return GUI:GetPixelSize(meter, 1)
end

function View:LayoutProgress(plan, snapshot, config, collapsed, fresh)
    local meter = self.progress
    if collapsed or not config.showProgressBar then
        if meter:IsShown() then meter:Hide() end
        return 0
    end

    local mode = config.progressBarEnabled and config.progressMode or "line"
    local line, area = mode == "line", mode == "area"
    local width = config.width
    local pixel = ProgressPixelSize(meter)
    local stroke = pixel * (line and 1 or config.progressBarHeight)
    local shadowDepth = not line and config.progressBarShadow and PROGRESS_SHADOW_DEPTH * pixel or 0
    local rowHeight = area and max(stroke, PROGRESS_LABEL_HEIGHT) or stroke
    local rowInset = (rowHeight - stroke) / 2
    local top = self.header:GetBottom() or 0
    local headerInset = (self.header:GetHeight() - self.heading:GetStringHeight()) / 2
    local first = self.groupCount > 0 and self.groups[1]
    local sectionInset = first and (first:GetHeight() - first.label:GetStringHeight()) / 2 or 0
    -- Leave room for the shadow and the area label even at zero configured gap.
    local minTextGap = max(0, sectionInset + max(0, rowInset - shadowDepth))
    local preferredPixel = floor((top - pixel * config.progressBarOffset - rowInset) / pixel + 0.5)
    local highestPixel = floor((top + headerInset - minTextGap) / pixel)
    local trackTop = min(preferredPixel, highestPixel) * pixel - top
    local textGap = headerInset - trackTop
    local height = stroke - trackTop + shadowDepth + textGap - sectionInset
    local modeChanged = meter.mode ~= mode
    if modeChanged then
        meter.mode = mode
        meter:EnableMouse(not line)
        if line then EndProgressTooltip(meter) end
    end
    if meter:GetWidth() ~= width then meter:SetWidth(width) end
    if meter:GetHeight() ~= height then meter:SetHeight(height) end

    local maximum = area and plan.progressCount or snapshot.capacity
    local ready = plan.progressReady
    local value = area and ready or snapshot.count
    local previousValue, previousMaximum, previousReady = meter.current, meter.maximum, meter.ready
    meter.current, meter.maximum, meter.ready = value, maximum, ready
    if previousValue ~= value or previousMaximum ~= maximum then meter.ratio = value .. "/" .. maximum end

    local labelSpace = 0
    local done = P:GetProgressColor("done", config)
    if area then
        if meter.valueText ~= meter.ratio then
            meter.value:SetText(meter.ratio)
            meter.valueText = meter.ratio
        end
        local headingSize = config.fonts.heading.size or P.Defaults.fonts.heading.size
        SetFont(meter.value, config, "heading", min(0, 11 - headingSize), done)
        labelSpace = ceil(meter.value:GetUnboundedStringWidth()) + PROGRESS_GAP
        local labelY = trackTop - stroke / 2
        if meter.labelY ~= labelY then
            meter.value:SetPoint("RIGHT", meter, "TOPRIGHT", -PROGRESS_INSET, labelY)
            meter.labelY = labelY
        end
    end
    if meter.value:IsShown() ~= area then meter.value:SetShown(area) end

    local left = meter:GetLeft() or 0
    local startPixel = floor((left + PROGRESS_INSET) / pixel + 0.5)
    local endPixel = floor((left + width - PROGRESS_INSET - labelSpace) / pixel + 0.5)
    local trackPixels = max(1, endPixel - startPixel)
    local x = startPixel * pixel - left
    if meter.trackX ~= x or meter.trackY ~= trackTop then
        meter.track:SetPoint("TOPLEFT", meter, "TOPLEFT", x, trackTop)
        meter.trackX, meter.trackY = x, trackTop
    end

    local fillPixels, donePixels = 0, 0
    if not line and maximum > 0 then
        if area then
            donePixels = floor(trackPixels * min(value, maximum) / maximum + 0.5)
        else
            fillPixels = floor(trackPixels * min(value, maximum) / maximum + 0.5)
            if config.progressShowCompleted then
                donePixels = floor(trackPixels * min(ready, value, maximum) / maximum + 0.5)
            end
        end
    end
    local material = line and PROGRESS_SOLID or GUI:GetStatusBarTexture(config.progressBarTexture)
    local trackWidth = trackPixels * pixel
    SizeProgressTexture(meter.shadow, shadowDepth > 0 and trackWidth or 0, shadowDepth)
    DrawProgressTexture(meter.track, trackWidth, stroke, P:GetProgressColor(line and "line" or "track", config), material, 1)
    DrawProgressTexture(meter.fill, fillPixels * pixel, stroke, P:GetProgressColor("fill", config), material, fillPixels / trackPixels)
    DrawProgressTexture(meter.done, donePixels * pixel, stroke, done, material, donePixels / trackPixels)
    local seamWidth = donePixels > 1 and donePixels < fillPixels and pixel or 0
    local endWidth = fillPixels - donePixels > 1 and pixel or 0
    DrawProgressTexture(meter.seam, seamWidth, stroke, PROGRESS_SEAM, PROGRESS_SOLID, 1)
    DrawProgressTexture(meter.fillEnd, endWidth, stroke, PROGRESS_SEAM, PROGRESS_SOLID, 1)
    if not meter:IsShown() then meter:Show() end

    if fresh then meter.xpSnapshot = nil end
    if not line and IsTooltipOpen(meter) and (modeChanged or previousValue ~= value or previousMaximum ~= maximum
        or previousReady ~= ready or meter.tipReadable ~= (P.snapshotReadable == true)
        or meter.tipReadable and meter.xpSnapshot ~= snapshot) then
        ProgressTooltip(meter)
    end
    return height
end

function View:Render(plan, snapshot, config, state, fresh)
    local collapsed = plan.collapsed
    local mode, side = config.itemLayout, config.itemSide
    local fighting = InCombatLockdown()
    local canKeepRail = not collapsed and mode == "side" and self.frame:GetWidth() == config.width
    local keepRail = fighting and canKeepRail and self:FreezeItemRail()
    if not keepRail then
        if fighting and not canKeepRail then P.Items:Stop() end
        self.itemRailFrozen = nil
    end
    if collapsed then
        self:ClearScrollHover(self.scrollHover)
        CancelScrollTooltipDelay()
        self:ClearItemHover()
    end
    if fresh or self.snapshot ~= snapshot then self.groupXP = nil end
    self.config, self.snapshot = config, snapshot
    self.navigation = plan.navigation
    self.baseFont = YUI.GUI2:GetFont("font.family.body") or STANDARD_TEXT_FONT
    self.fontPaths = self.fontPaths or {}
    for role, style in pairs(config.fonts) do
        if P.Defaults.fonts[role] then
            self.fontPaths[role] = style.font and Style.FontPath(style.font, self.baseFont) or self.baseFont
        end
    end
    self.rowCount, self.groupCount, self.extraCount = 0, 0, 0
    for id in pairs(self.rowsByQuestID) do self.rowsByQuestID[id] = nil end
    self.slotPool = self.slotPool or {}
    self.seenInline = self.seenInline or {}
    for id in pairs(self.seenInline) do self.seenInline[id] = nil end
    for i = #self.slots, 1, -1 do self.slots[i] = nil end
    for i = #self.timers, 1, -1 do self.timers[i] = nil end
    self.rendering = true
    local width = config.width
    local sideSpace = mode == "side" and config.itemSize + ITEM_GAP + min(ITEM_GAP, ceil(config.itemSize / 6)) or 0
    local anchorWidth = width + sideSpace
    local bodyInset = side == "left" and sideSpace or 0
    if keepRail then anchorWidth, bodyInset = self.anchor:GetWidth(), self.bodyInset end
    if self.anchor:GetWidth() ~= anchorWidth then self.anchor:SetWidth(anchorWidth) end
    if self.frame:GetWidth() ~= width then self.frame:SetWidth(width) end
    if self.bodyInset ~= bodyInset then
        self.bodyInset = bodyInset
        self.frame:ClearAllPoints()
        self.frame:SetPoint("TOPLEFT", self.anchor, "TOPLEFT", bodyInset, 0)
    end
    local bodyWidth = width - 8
    local headerHeight = self:LayoutHeader(snapshot, config, collapsed)
    local watchedOnly = state.watchedOnly == true
    SetFilterVisual(self.watch, watchedOnly, T(watchedOnly and "tooltip.watchedOnly" or "tooltip.allQuests"))
    SetFilterVisual(self.area, plan.localOnly, T(plan.localOnly and "tooltip.localOnly" or "tooltip.allAreas"))

    local showPopups = not collapsed and P.snapshotReadable
    local y = self:RenderPopups(showPopups and snapshot.pendingPopups or EMPTY, 0, bodyWidth)
    y = self:RenderScenario(not collapsed and snapshot.scenario, y, bodyWidth)
    local showGroupTitles = config.displayMode ~= "minimal"
    local function LayoutGroup(group, indent, rowIndent, color)
        local closed = state.closed[group.key] == true
        if showGroupTitles then
            y = self:RenderGroup(group, y, indent, bodyWidth, closed, color)
        end
        if not closed then
            local rowWidth = bodyWidth - rowIndent
            for _, quest in ipairs(group.rows or EMPTY) do
                y = self:RenderRow(quest, y, rowWidth, rowIndent)
            end
            local childRowIndent = group.key == "current" and SUBGROUP_INDENT or 0
            for _, child in ipairs(group.subgroups or EMPTY) do
                if showGroupTitles then y = y + 2 end
                LayoutGroup(child, SUBGROUP_INDENT, childRowIndent, color)
            end
        end
    end
    if not collapsed then
        for _, group in ipairs(plan.groups) do
            local color
            if showGroupTitles then
                if y > 0 then y = y + 5 end
                local colorKey = group.isCurrentDungeon and "current" or group.colorKey or group.key
                color = P:GetSectionColor(colorKey, config)
            end
            LayoutGroup(group, 0, 0, color)
        end
        y = self:RenderExtraSection("recipes", _G.PROFESSIONS_TRACKER_HEADER_PROFESSION or T("section.professions"),
            P.recipeRows, y, bodyWidth, state)
        for _, section in ipairs(P.extraSections or EMPTY) do
            y = self:RenderExtraSection(section.key, section.title, section.rows, y, bodyWidth, state)
        end
    end
    for i = self.rowCount + 1, #self.rows do self.rows[i]:Hide() end
    for i = self.extraCount + 1, #self.extraRows do
        local row = self.extraRows[i]
        if row:IsShown() then
            ReleaseExtraRow(row)
            row:Hide()
        end
    end
    for i = self.groupCount + 1, #self.groups do
        local button = self.groups[i]
        if button:IsShown() then
            ClearButtonFeedback(button)
            button.xpGroup = nil
            button:Hide()
        end
    end

    if not collapsed and #plan.groups == 0 and P.snapshotReadable and (plan.localOnly or watchedOnly) then
        local hint = self.emptyHint
        if not hint then
            hint = Text(self.content)
            self.emptyHint = hint
        end
        if y > 0 then y = y + 5 end
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", 2, -y)
        local key = plan.localOnly and (watchedOnly and "tracker.emptyLocalTracked" or "tracker.emptyLocal") or "tracker.emptyTracked"
        local size = SetFont(hint, config, "objective")
        hint:SetTextColor(GUI:GetColor("color.text.secondary"))
        y = y + SetLabel(hint, T(key), bodyWidth - 2, true, size) + 4
        if not hint:IsShown() then hint:Show() end
    elseif self.emptyHint and self.emptyHint:IsShown() then
        self.emptyHint:Hide()
    end

    local contentTop = headerHeight + self:LayoutProgress(plan, snapshot, config, collapsed, fresh)
    local bodyLimit = max(0, config.height - contentTop)
    local railLimit = config.height
    local topEdge, screenBottom = self.anchor:GetTop(), UIParent:GetBottom()
    if topEdge and screenBottom then
        local space = max(0, topEdge - screenBottom - contentTop)
        bodyLimit, railLimit = min(bodyLimit, space), min(railLimit, space)
    end
    local bodyHeight = min(bodyLimit, y)
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, -contentTop)
    self.scroll:SetSize(width, max(1, bodyHeight))
    self.scroll:SetShown(bodyHeight > 0)
    self.content:SetSize(width, max(1, y))
    local listHeight = contentTop + bodyHeight
    local docks, railBottom = 0, self.itemRailBottom
    if not keepRail then
        docks, railBottom = self:RenderDocks(collapsed and EMPTY or plan.items, config.itemSize, width, mode, side, listHeight, railLimit)
        self.itemRailBottom = railBottom
    end
    local top = mode == "above" and docks or 0
    local bottom = max(listHeight + (mode == "below" and docks or 0), contentTop + railBottom)
    if self.frame:GetHeight() ~= bottom then self.frame:SetHeight(bottom) end
    local changedBounds = self.moverWidth ~= anchorWidth or self.moverTop ~= top or self.moverBottom ~= bottom
    self.moverWidth, self.moverTop, self.moverBottom = anchorWidth, top, bottom
    if self.moveHighlight:IsShown() then PositionMoveHighlight(self) end
    self.range = max(0, y - bodyHeight)
    self.bar:SetMinMaxValues(0, self.range)
    local interruptedWheel = self.wheelTarget and (not config.smoothScroll or self.wheelTarget > self.range)
    if interruptedWheel then
        self:StopScrollAnimation()
    end
    local cancelledTooltipDelay = not config.smoothScroll and self.scrollTooltipAt ~= nil
    if cancelledTooltipDelay then CancelScrollTooltipDelay() end
    self:ScrollTo(self.scroll:GetVerticalScroll())
    self.rendering = false
    local actionsOwner = self.rowActionsOwner
    if actionsOwner and (not actionsOwner:IsVisible() or not actionsOwner:IsMouseOver() or not self.scroll:IsMouseOver()) then
        SetRowActionsOwner(nil)
    end
    if self.itemHoverAnchor and not self.itemHoverAnchor:IsVisible() then self:ClearItemHover(self.itemHoverAnchor) end
    self:SyncItems()
    local tooltipOwner = self.questTooltipOwner
    if tooltipOwner and not tooltipOwner:IsVisible() then
        EndTooltip(tooltipOwner)
    elseif tooltipOwner and (fresh or self.questTooltipActions ~= config.showQuestTooltipActions
        or self.questTooltipID ~= config.showQuestTooltipID)
        and IsTooltipOpen(tooltipOwner) then
        Tooltip(tooltipOwner)
    end
    if fresh then P.Items:RefreshTooltip() end
    if interruptedWheel or cancelledTooltipDelay then RestoreScrollFeedback() end
    local layout = YUI.Layout
    if changedBounds and layout and layout.editing and layout.RefreshOverlays then layout:RefreshOverlays() end
end

function View:RefreshClock(now)
    if not self.frame or not self.frame:IsVisible() or #self.timers == 0 then return false end
    local bottom, top = self.scroll:GetBottom(), self.scroll:GetTop()
    local active = false
    for _, row in ipairs(self.timers) do
        if row:IsVisible() then
            local remaining = ceil(row.expiresAt - now)
            local label, color = ClockLabel(row, remaining)
            SetClockLabel(row.clock, label, color)
            if remaining > 0 then
                if bottom and top and row:GetTop() and row:GetBottom() and row:GetTop() >= bottom and row:GetBottom() <= top then
                    active = true
                end
            end
        end
    end
    return active
end

function View:SetShown(shown)
    self.frame:SetShown(shown)
end

function View:GetFrame() return self.anchor end
function View:GetMoverBounds()
    local top, bottom = self.moverTop or 0, self.moverBottom or ANCHOR_HEIGHT
    return self.anchor:GetWidth(), top + bottom, 0, (ANCHOR_HEIGHT + top - bottom) / 2
end

function View:Stop()
    self:FinishPanelDrag(false)
    CancelScrollTooltipDelay()
    self:ClearItemHover()
    if self.frame then
        self.anchor:Hide()
        self.frame:Hide()
        self.progress:Hide()
        self.scroll:Hide()
        self.rail:Hide()
    end
    self.snapshot, self.config = nil, nil
    self.itemRailFrozen, self.itemRailBottom = nil, nil
    for _, button in ipairs(self.popupRows) do
        button.popup = nil
        button:Hide()
    end
    if self.scenarioBlock then
        self.scenarioBlock.scenario, self.scenarioBlock.displayObjectives = nil, nil
        self.scenarioBlock:Hide()
    end
    for _, row in ipairs(self.extraRows) do
        ReleaseExtraRow(row)
        row:Hide()
    end
    if self.questTooltipOwner then EndTooltip(self.questTooltipOwner) end
    if self.groupTooltipOwner then EndTooltip(self.groupTooltipOwner) end
    self.groupXP = nil
    for _, button in ipairs(self.groups) do button.xpGroup = nil end
    for i = #self.timers, 1, -1 do self.timers[i] = nil end
    for i = #self.slots, 1, -1 do self.slots[i] = nil end
    if self.slotPool then
        for _, slot in ipairs(self.slotPool) do
            slot.anchor, slot.questID, slot.item, slot.viewport = nil, nil, nil, nil
        end
    end
end
