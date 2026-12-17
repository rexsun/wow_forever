local _, YUI = ...
YUI = _G.YUI or YUI
if not YUI or not YUI.IsForever or not YUI.GUI2 then return end
local GUI, M = YUI.GUI2, YUI.LootRollModel
local L = YUI.Locale:Get("LootRoll")
local API = YUI.API.LootRoll
local Appearance = GUI.WindowAppearance
local ROW_HEIGHT, ROW_GAP, FOOTER_HEIGHT = 42, 2, 28
local ROW_STRIDE = ROW_HEIGHT + ROW_GAP
local QUEUE_ITEM_X, QUEUE_VOTE_INSET, ITEM_NAME_SIZE = ROW_HEIGHT + 5, 106, 14
local VOTE_BUTTON_WIDTH, VOTE_BUTTON_GAP = 24, 12
local QUEUE_ITEM_INSET = QUEUE_ITEM_X + QUEUE_VOTE_INSET
local MAX_VISIBLE, ROW_POOL_SIZE = 12, 24
local HISTORY_PAGE_SIZE, HISTORY_WIDTH = 10, 520
local HISTORY_ROW_HEIGHT, HISTORY_RESULT_LIMIT = 44, 5
local HISTORY_TABLE_TOP, HISTORY_ROW_PAD, HISTORY_GROUP_GAP = 70, 8, 10
local HISTORY_LIST_WIDTH, HISTORY_LIST_HEIGHT = HISTORY_WIDTH - 38, 2 + HISTORY_PAGE_SIZE * HISTORY_ROW_HEIGHT
local HISTORY_RESULTS_X = 214
local ROLL_PICK_WIDTH, ROLL_PICK_GAP, ROLL_NAME_GAP = 40, 4, 8
local ROLL_SCORE_MIN_WIDTH, ROLL_SCORE_MAX_WIDTH, ROLL_NAME_MIN_SCALE = 24, 42, 0.9
local HISTORY_HEIGHT = HISTORY_TABLE_TOP + 40 + HISTORY_LIST_HEIGHT
local QUEUE_TIMER_GAP = 5
local POPUP_MIN_WIDTH, POPUP_MAX_WIDTH, ROSTER_ROW_HEIGHT = 232, 376, 21
local SUMMARY_MAX_WIDTH, SUMMARY_ITEM_MIN_WIDTH, SUMMARY_ITEM_MAX_WIDTH = 468, 84, 116
local SUMMARY_FOOTER_HEIGHT, SUMMARY_HINT_LINE_HEIGHT, SUMMARY_SECTION_HEIGHT = 24, 16, 18
local RESULT_ICON_SIZE, SUMMARY_GAP = 32, 6
local RESULT_ITEM_X = 8 + RESULT_ICON_SIZE + 6
local ROSTER_ICON_SIZE, ROSTER_ICON_GAP, ROSTER_SCORE_WIDTH = 14, 4, 32
local COMPLETION_SECONDS = 10
local URGENCY_SECONDS, PULSE_SECONDS = 8, 3
local URGENCY_TINT, PULSE_TINT = 0.60, 0.20
local PULSE_DURATION, PULSE_DEADLINE_WINDOW = 0.8, 0.1
local TRACK_HEIGHT = 3
local TRACK_RED, TRACK_GREEN, TRACK_BLUE = 0.85, 0.66, 0.27
local TRACK_PIXEL_POLICY = { snapToPixelGrid = true }
local HISTORY_FILTER_ICON_CROP = { 0.08, 0.92, 0.08, 0.92 }
local V = { DEFAULT_HISTORY_FONT_SIZE = 14 }
YUI.LootRollView = V
local stateKeys = { [0] = "main", [1] = "off", [2] = "transmog", [3] = "greed", [4] = "waiting", [5] = "pass" }
local rollStates = Enum and Enum.EncounterLootDropRollState
if rollStates and rollStates.Disenchant then stateKeys[rollStates.Disenchant] = "disenchant" end
local choiceColors = { need = "color.text.rewardHeading", greed = "color.state.success",
    transmog = "color.state.success", disenchant = "color.state.success" }
GUI:RegisterTokenProvider("LootRoll", function(tokens)
    tokens["color.lootRoll.score.dim"] = GUI:CreateSolidPaint(0x8E / 255, 0x97 / 255, 0xA5 / 255, 1)
    tokens["color.lootRoll.score.low"] = GUI:CreateSolidPaint(0xBA / 255, 0xC4 / 255, 0xD0 / 255, 1)
    tokens["color.lootRoll.score.middle"] = GUI:CreateSolidPaint(0xE3 / 255, 0xE9 / 255, 0xF1 / 255, 1)
    tokens["color.lootRoll.score.high"] = GUI:CreateSolidPaint(0x91 / 255, 0xC8 / 255, 0xFF / 255, 1)
    tokens["color.lootRoll.score.top"] = GUI:CreateSolidPaint(0xFF / 255, 0xD0 / 255, 0x75 / 255, 1)
end)
function V.ChoicePresentation(state)
    local choice = (state == 0 or state == 1) and "need" or stateKeys[state]
    return choice, choiceColors[choice]
end
local function Text(region, value)
    value = value or ""
    if region:GetText() ~= value then region:SetText(value) end
end
local function Label(state) return L["choice." .. (stateKeys[state] or "waiting")] end
local function SetCustomColor(text, r, g, b)
    text.gui2ColorKey, text.gui2ColorFallback = nil, nil
    text:SetTextColor(r, g, b)
end
local function ColorPlayer(text, p)
    local color = p and RAID_CLASS_COLORS[p.playerClass]
    if color then SetCustomColor(text, color.r, color.g, color.b)
    else GUI:SetTextColorKey(text, "color.text.secondary") end
end
local function Font(parent, size, plain, wrap)
    local text = GUI:CreateText(parent, "", size)
    text:SetFont(GUI:GetFont("font.family.body"), size, plain and "" or "OUTLINE")
    text:SetShadowColor(0, 0, 0, plain and 0 or 1)
    text:SetShadowOffset(plain and 0 or 1, plain and 0 or -1)
    text:SetWordWrap(wrap == true)
    if not wrap then text:SetMaxLines(1) end
    return text
end
local function NaturalWidth(region)
    return math.ceil((region.GetUnboundedStringWidth or region.GetStringWidth)(region)) + 2
end
local function FitSingleLine(text, name, width, minimumScale)
    local nameChanged = text:GetText() ~= name
    if not nameChanged and text:GetWidth() == width and not text.lootFontChanged then return end
    text.lootFontChanged = nil
    if nameChanged then text:SetText(name) end
    text:SetWidth(width)
    local currentScale = text:GetTextScale()
    local fullWidth = text:GetUnboundedStringWidth() / currentScale
    text.lootNaturalWidth = math.ceil(fullWidth) + 2
    local scaleStep = 1 / (text.lootFontSize or ITEM_NAME_SIZE)
    local floor = math.max(minimumScale or 0, scaleStep)
    local scale = math.min(1, math.max(floor, (width - 2) / math.max(1, fullWidth)))
    if scale ~= currentScale then text:SetTextScale(scale) end
    while scale > floor and text:IsTruncated() do
        scale = math.max(floor, scale - scaleStep)
        text:SetTextScale(scale)
    end
end
local function FitResultMetadata(row)
    row.meta:SetWidth(math.max(1, math.min(NaturalWidth(row.meta), row.metaMaxWidth)))
end
local function TextHeight(region, minimum)
    region:SetHeight(0)
    local height = math.max(minimum or 0, math.ceil(region:GetStringHeight()) + 2)
    region:SetHeight(height)
    return height
end
local function FlowText(region, value, top, gap)
    Text(region, value)
    if value == "" then region:Hide(); return top end
    region:ClearAllPoints(); region:SetPoint("TOPLEFT", 10, -top)
    region:Show()
    return top + TextHeight(region) + (gap or 2)
end
local function RollScoreColor(score)
    if not score then return "color.text.secondary" end
    if score >= 90 then return "color.lootRoll.score.top" end
    if score >= 70 then return "color.lootRoll.score.high" end
    if score >= 40 then return "color.lootRoll.score.middle" end
    if score >= 11 then return "color.lootRoll.score.low" end
    return "color.lootRoll.score.dim"
end
local function FitRosterName(entry, width)
    local region = entry.name
    local name, mark = entry.playerLabel or "", entry.winnerMark or ""
    if entry.fittedLabel == name and entry.fittedMark == mark and region:GetWidth() == width and not region.lootFontChanged then return end
    entry.fittedLabel, entry.fittedMark = name, mark
    FitSingleLine(region, name .. mark, width, ROLL_NAME_MIN_SCALE)
    if mark == "" or not region:IsTruncated() then return end

    -- 保持绿勾随名字显示，只截短昵称，在 UTF-8 字符边界留下省略号。
    local ends = {}
    for nextByte in name:gmatch("[^\128-\191][\128-\191]*()") do ends[#ends + 1] = nextByte - 1 end
    local first, last = 1, #ends
    local fitted = "…" .. mark
    while first <= last do
        local middle = math.floor((first + last) / 2)
        local candidate = name:sub(1, ends[middle]) .. "…" .. mark
        Text(region, candidate)
        if region:IsTruncated() then last = middle - 1
        else fitted, first = candidate, middle + 1 end
    end
    Text(region, fitted)
end
local function LayoutResultRoster(row, x, width)
    local nameWidth = math.max(3, width - x - row.rosterNameX - HISTORY_ROW_PAD)
    local moved = row.rosterX ~= x or row.rosterLineHeight ~= row.lineHeight
    for index, entry in ipairs(row.roster) do
        if moved then
            entry.pick:ClearAllPoints()
            entry.pick:SetPoint("TOPLEFT", x, -HISTORY_ROW_PAD - (index - 1) * row.lineHeight)
        end
        if entry.name:GetWidth() ~= nameWidth then FitRosterName(entry, nameWidth) end
    end
    row.rosterX, row.rosterLineHeight = x, row.lineHeight
end
local function CreateResultRoster(row, x, width)
    row.roster, row.lineHeight = {}, 15
    row.scoreWidth = ROLL_SCORE_MAX_WIDTH
    row.rosterNameX = ROLL_PICK_WIDTH + ROLL_PICK_GAP + row.scoreWidth + ROLL_NAME_GAP
    for index = 1, HISTORY_RESULT_LIMIT do
        local entry = { pick = Font(row, 12, true), score = Font(row, 13, true), name = Font(row, 13, true) }
        entry.pick:SetHeight(row.lineHeight); entry.pick:SetWidth(ROLL_PICK_WIDTH); entry.pick:SetJustifyH("RIGHT")
        entry.score:SetHeight(row.lineHeight); entry.score:SetWidth(row.scoreWidth); entry.score:SetJustifyH("RIGHT")
        entry.score:SetPoint("TOPLEFT", entry.pick, "TOPRIGHT", ROLL_PICK_GAP, 0)
        entry.name:SetHeight(row.lineHeight); entry.name:SetJustifyH("LEFT")
        entry.name:SetPoint("TOPLEFT", entry.score, "TOPRIGHT", ROLL_NAME_GAP, 0)
        row.roster[index] = entry
    end
    LayoutResultRoster(row, x, width)
end
local function BindMotion(view, row)
    row.motionSpec = { owner = view, target = row, key = "loot-row-motion", from = 0, to = 1, easing = "out" }
    row.motionSpec.onUpdate = function(value)
        view:SetRowPose(row, row.fromX + (row.toX - row.fromX) * value,
            row.fromY + (row.toY - row.fromY) * value, row.fromAlpha + (row.toAlpha - row.fromAlpha) * value)
    end
    row.motionSpec.onFinished = function(handle, _, finished)
        if row.motion ~= handle then return end
        row.motion = nil
        if finished then
            view:SetRowPose(row, row.toX, row.toY, row.toAlpha)
            if row.phase == "leaving" then view:FreeRow(row) end
            view:RefreshQueueInput()
        end
    end
end
local function Surface(parent, width, height, kind)
    return GUI:CreateFrame(parent, { type = kind or "Frame", template = "BackdropTemplate", width = width, height = height,
        surface = "color.surface.panel", border = "color.border.default", mouse = true })
end
local function BringToFront(frame)
    local settings = _G.YUI_SettingsFrame
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetFrameLevel(math.max(200, settings and settings:GetFrameLevel() + 30 or 0))
    frame:Raise()
end
local function Remaining(record, now)
    if record.preview then return record.remaining or record.duration end
    return math.max(0, record.deadline - now)
end
local function SetUrgency(row, amount)
    if row.urgency == amount then return end
    local red, green, blue = GUI:GetColor("color.state.error")
    local urgent = amount > 0
    if (row.urgency > 0) ~= urgent then
        if urgent then
            GUI:SetTextColorKey(row.timerText, "color.state.error")
            row.track:SetStatusBarColor(red, green, blue)
        else
            GUI:SetTextColorKey(row.timerText, "color.text.secondary")
            row.track:SetStatusBarColor(TRACK_RED, TRACK_GREEN, TRACK_BLUE)
        end
    end
    row.urgency = amount
    local color = row.backgroundStart
    color.r, color.g, color.b = red * amount, green * amount, blue * amount
    row.background:SetGradient("HORIZONTAL", color, row.backgroundEnd)
end
local function TimerText(remaining)
    local seconds = math.ceil(remaining)
    if seconds == 0 then return "—" end
    if seconds >= 60 then return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60) end
    return seconds .. "s"
end
function V:FitQueueMetadata(row, record, meta)
    local font = row.meta
    local timer = row.timerText
    local duration = record.duration
    if duration ~= row.timerDuration or not row.timerWidth then
        local format = TimerText(duration):gsub("%d", "0")
        local width = self.timerWidths[format]
        if not width then
            width = timer:GetUnboundedStringWidthForText("—")
            for digit = 0, 9 do
                local number = tostring(digit)
                local sample = format:gsub("0", number)
                width = math.max(width, timer:GetUnboundedStringWidthForText(sample))
                if #format > 3 then
                    width = math.max(width, timer:GetUnboundedStringWidthForText(number .. number .. "s"))
                end
            end
            width = math.ceil(width) + 4
            self.timerWidths[format] = width
        end
        row.timerDuration, row.timerWidth = duration, width
        timer:SetWidth(width)
    end
    if row.metaWidthLimit == row.metaMaxWidth and row.metaTimerWidth == row.timerWidth
        and font:GetText() == meta and not font.lootFontChanged then return end
    row.metaWidthLimit, row.metaTimerWidth = row.metaMaxWidth, row.timerWidth
    font:SetTextScale(1)
    font.lootFontChanged = true
    local natural = math.ceil(font:GetUnboundedStringWidthForText(meta)) + 2
    local available = row.metaMaxWidth - row.timerWidth - QUEUE_TIMER_GAP
    FitSingleLine(font, meta, math.max(1, math.min(natural, available)))
end
local function CloseItemTooltip(row)
    if GameTooltip and (GameTooltip:IsOwned(row.icon) or GameTooltip:IsOwned(row.item)) then GameTooltip:Hide() end
end
local function CanUseQueue(view)
    local controller = view.controller
    return controller.active and controller.nativeTakeover == true and not view.editing and not controller.editPreview
end
local function CanInspectQueue(view)
    return not view.editing and (view.displayPreview or CanUseQueue(view))
end
local function CanInspectSummary(view)
    local controller = view.controller
    return not view.editing and (view.displayPreview or controller.active and not controller.gamepad and not controller.editPreview)
end
local function ClearPress(button)
    button.armed, button.armedAction, button.armedModifiers = nil, nil, nil
end
local function Modifiers()
    return (IsShiftKeyDown and IsShiftKeyDown() and 1 or 0)
        + (IsControlKeyDown and IsControlKeyDown() and 2 or 0)
        + (IsAltKeyDown and IsAltKeyDown() and 4 or 0)
        + (IsMetaKeyDown and IsMetaKeyDown() and 8 or 0)
end
local function BindRowClick(view, row, vote)
    local function Action(button)
        local record = row.record
        if not row.inputEnabled or not CanInspectQueue(view) or not record
            or not record.active or record.selfState ~= 4 then return end
        if not vote then return record.data.link end
        if not record.preview and CanUseQueue(view) and API.Allowed(record.data, button.choice) and not API.IsConfirming() then
            return button.choice
        end
    end
    local function OnMouseDown(button, mouse)
        if mouse ~= "LeftButton" then return end
        ClearPress(button)
        local action = Action(button)
        if action then button.armed, button.armedAction, button.armedModifiers = row.record, action, Modifiers() end
    end
    local function OnClick(button, mouse, down)
        if mouse ~= "LeftButton" or down then return end
        local record, action, modifiers = button.armed, button.armedAction, button.armedModifiers
        ClearPress(button)
        if not record or row.record ~= record or action ~= Action(button) or modifiers ~= Modifiers() then return end
        if vote then view.controller:Choose(record, action)
        else HandleModifiedItemClick(action) end
    end
    return OnMouseDown, OnClick
end
local function VoteAtlas(button, choice)
    for method, suffix in pairs({ SetNormalAtlas = "up", SetHighlightAtlas = "highlight", SetPushedAtlas = "down" }) do
        button[method](button, "lootroll-toast-icon-" .. choice .. "-" .. suffix)
    end
end
local function Result(record, compact)
    local drop, own = record.drop, Label(record.selfState)
    local unselected = record.selfState == 4 and (record.status == "complete" or record.rollID and not record.active)
    if unselected then own = L["choice.unselected"] end
    if record.selfRoll then own = own .. " " .. record.selfRoll end
    local ownLine = L["result.self"]:format(own)
    if record.selfState == 4 and record.request then
        local action = record.request == "need" and NEED or Label(record.request == "greed" and 3 or record.request == "transmog" and 2 or 5)
        local key = (M.Terminal(record) or record.choiceEndedAt) and "result.requestUnconfirmed" or "result.request"
        ownLine = L[key]:format(action or Label(0))
    end
    if record.status == "unavailable" then return L["status.unavailable"], ownLine, nil end
    if not drop then return L[record.ambiguous and "status.ambiguous" or "status.sync"], ownLine, nil end
    if drop.allPassed then return L["result.allPassed"], L["result.noWinner"], nil end
    local p = drop.winner or drop.currentLeader
    if not p then return L[(drop.rosterAllPassed or unselected) and "status.settling" or "result.waiting"], ownLine, nil end
    if compact and record.selfRoll and record.selfState == p.state then own = tostring(record.selfRoll) end
    local key = drop.winner and "result.won" or "result.leading"
    if compact then key = key .. "Compact" end
    local name = compact and ((drop.winner and "★ " or drop.isTied and "= " or "") .. (p.playerName or "—"))
        or L[drop.winner and "result.winner" or drop.isTied and "result.tied" or "result.leader"]:format(p.playerName or "—")
    if drop.winner and p.isSelf then return L["result.wonSelf"]:format(Label(p.state), p.roll or record.selfRoll or "—"), name, p end
    return L[key]:format(Label(p.state), p.roll or "—", own), name, p
end
V.Result = Result
local function HistoryPick(state, closed, size)
    local choice, color = V.ChoicePresentation(state)
    if not choice or choice == "waiting" then
        return L[closed and "choice.unconfirmed" or "choice.waiting"]
    end
    return choice == "disenchant" and Label(state)
        or ("|A:lootroll-toast-icon-%s-up:%d:%d|a"):format(choice, size, size), color
end
function V.New(controller, placement)
    local self = { controller = controller, rows = {}, rowPool = {}, rowByRecord = {}, desired = {}, exitingCount = 0,
        summaryRows = {}, historyRows = {}, people = {}, page = 1, offset = 0, builds = 1, writes = 0,
        batchRecords = {}, batchResults = setmetatable({}, { __mode = "k" }),
        batchModel = controller.model, batchGeneration = controller.model.generation,
        batchSerial = controller.model.serial, pulsed = setmetatable({}, { __mode = "k" }), pulseDeadlines = {} }
    local hud = GUI:CreateFrame(UIParent, { name = "YUILootRollHUD", width = controller.config.width, height = 290, strata = "DIALOG", clamped = true, mouse = false })
    self.hud = hud
    -- Layout 保存 UIParent 单位的位置和边界；缩放只作用于内部队列。
    local content = GUI:CreateFrame(hud, { width = controller.config.width, height = 290, mouse = false })
    self.content = content
    content:SetPoint("TOPLEFT", hud, "TOPLEFT", 0, 0)
    self.previewLabel = Font(content, 13)
    self.previewLabel:SetPoint("BOTTOMLEFT", content, "TOPLEFT", 0, 4)
    Text(self.previewLabel, L["preview.label"]); self.previewLabel:Hide()
    local anchor, offset = placement.anchor, placement.offset
    hud:SetPoint(anchor.point, UIParent, anchor.relativePoint, offset.x, offset.y)
    local footer = GUI:CreateFrame(content, { height = FOOTER_HEIGHT, mouse = true })
    self.footer, self.more = footer, Font(footer, 13)
    BindMotion(self, footer)
    self.more:SetPoint("LEFT", 0, 0)
    local settling = GUI:CreateFrame(footer, { type = "Button", width = 1, height = 22, mouse = true, mouseWheel = true })
    self.settling, self.settlingText = settling, Font(settling, 13)
    settling:SetPoint("RIGHT"); self.settlingText:SetPoint("RIGHT", -1, 0); self.settlingText:SetJustifyH("RIGHT")
    settling:RegisterForClicks("LeftButtonUp")
    settling:SetScript("OnMouseDown", function(_, mouse)
        if mouse == "LeftButton" then
            settling.armedModifiers = footer.inputEnabled and CanInspectSummary(self) and Modifiers() or nil
        end
    end)
    settling:SetScript("OnClick", function(_, mouse, down)
        if mouse ~= "LeftButton" or down then return end
        local modifiers = settling.armedModifiers
        settling.armedModifiers = nil
        if footer.inputEnabled and CanInspectSummary(self) and modifiers == Modifiers() then controller:OpenHistory() end
    end)
    local popup = Surface(UIParent, POPUP_MIN_WIDTH, 96)
    if GUI.InitStaticCorners then GUI:InitStaticCorners(popup, {}, "panel") end
    popup:SetFrameStrata("TOOLTIP"); popup:SetClampedToScreen(true); popup:EnableMouseWheel(true); popup:Hide()
    self.popup, self.popupTitle, self.popupInfo = popup, Font(popup, 14, nil, true), Font(popup, 12, nil, true)
    self.popupAction = Font(popup, 15, nil, true)
    GUI:SetTextColorKey(self.popupAction, "color.text.rewardHeading")
    self.popupAction:Hide()
    self.popupBackground = GUI:CreateTexture(popup, { layer = "BACKGROUND", subLevel = -1 })
    self.popupBackground:SetPoint("TOPLEFT", 1, -1); self.popupBackground:SetPoint("BOTTOMRIGHT", -1, 1)
    if GUI.AddCornerLayer then GUI:AddCornerLayer(popup, self.popupBackground) end
    self.popupSummaryHint = Font(popup, 12); self.popupSummaryHint:SetPoint("BOTTOMLEFT", 10, 8)
    self.popupSummaryHint:SetWidth(SUMMARY_MAX_WIDTH - 20); self.popupSummaryHint:SetJustifyH("LEFT")
    GUI:SetTextColorKey(self.popupSummaryHint, "color.text.secondary"); Text(self.popupSummaryHint, L["queue.open"]); self.popupSummaryHint:Hide()
    self.popupSummaryRange = Font(popup, 12); self.popupSummaryRange:SetPoint("BOTTOMLEFT", self.popupSummaryHint, "TOPLEFT", 0, 2)
    self.popupSummaryRange:SetJustifyH("LEFT"); GUI:SetTextColorKey(self.popupSummaryRange, "color.text.secondary"); self.popupSummaryRange:Hide()
    self.popupSummarySettling, self.popupSummarySettled = Font(popup, 12, true), Font(popup, 12, true)
    Text(self.popupSummarySettling, L["status.settling"]); self.popupSummarySettling:Hide()
    Text(self.popupSummarySettled, L["status.complete"]); self.popupSummarySettled:Hide()
    self.rosterNameMeasure, self.rosterPickMeasure = Font(popup, 14), Font(popup, 13, true)
    self.rosterNameMeasure:Hide(); self.rosterPickMeasure:Hide()
    self.rollScoreMeasure = Font(popup, 13, true); self.rollScoreMeasure:Hide()
    self.rosterText = { self.popupAction, self.popupTitle, self.popupInfo }
    for _, region in ipairs(self.rosterText) do
        region:SetJustifyH("LEFT"); region:SetJustifyV("TOP")
    end
    local function CancelClose() if self.closeTimer then self.closeTimer:Cancel(); self.closeTimer = nil end end
    local function Leave()
        CancelClose()
        if not self.popup:IsShown() then return end
        self.closeTimer = C_Timer.NewTimer(0.10, function() self.closeTimer = nil; self:CloseHover() end)
    end
    self.cancelClose, self.leave = CancelClose, Leave
    popup:SetScript("OnEnter", CancelClose); popup:SetScript("OnLeave", Leave)
    popup:SetScript("OnMouseWheel", function(_, delta) self:Wheel(delta) end)
    local function AttachHover(frame, row, kind)
        local canInspect = kind == "summary" and CanInspectSummary or CanInspectQueue
        local function HasInput() return row.inputEnabled and canInspect(self) end
        frame:EnableMouseWheel(true)
        frame:SetScript("OnEnter", function()
            if not HasInput() then return end
            local record = row.record
            if record and not record.preview and CanUseQueue(self) then controller:RefreshChoice(record) end
            if not HasInput() or row.record ~= record then return end
            self:Hover(record, kind, frame)
        end)
        frame:SetScript("OnLeave", function() if HasInput() then Leave() end end)
        frame:SetScript("OnMouseWheel", function(_, delta) if HasInput() then CancelClose(); self:Wheel(delta) end end)
    end
    local function CreateItem(parent, result, width, stripe)
        local row = stripe and GUI:CreateFrame(parent, { width = width, height = HISTORY_ROW_HEIGHT, mouse = true })
            or result and Surface(parent, width, 52, "Button")
            or GUI:CreateFrame(parent, { width = controller.config.width, height = ROW_HEIGHT, mouse = false })
        if result and not stripe and GUI.InitStaticCorners then GUI:InitStaticCorners(row, {}, "control") end
        local iconSize = result and RESULT_ICON_SIZE or ROW_HEIGHT
        if stripe then
            row.stripe = GUI:CreateTexture(row, { paint = stripe, layer = "BACKGROUND" })
            row.stripe:SetAllPoints()
        end
        local itemDown, itemClick
        if not result then itemDown, itemClick = BindRowClick(self, row, false) end
        row.icon = GUI:CreateIconSlot(row, { size = iconSize, variant = "bare", animate = false,
            shape = "roundedSquare", border = "contour", zoom = 0.08, materialTint = true, clicks = "LeftButtonUp",
            onClick = itemClick })
        row.icon:SetPoint("LEFT", result and 8 or 0, 0)
        if not result then
            row.background = GUI:CreateTexture(row, { texture = "Interface\\Buttons\\WHITE8X8", layer = "BACKGROUND" })
            row.background:SetBlendMode("BLEND")
            row.backgroundStart, row.backgroundEnd = CreateColor(0, 0, 0, 0.65), CreateColor(0, 0, 0, 0)
            row.urgency = 0
            row.background:SetGradient("HORIZONTAL", row.backgroundStart, row.backgroundEnd)
            row.background:SetPoint("LEFT", row.icon, "CENTER", 0, 0)
            row.background:SetPoint("RIGHT", row, "RIGHT", 0, 0)
            row.background:SetHeight(iconSize)
        end
        row.texture = row.icon.icon
        row.shadow = GUI:CreateShapeShadow(row.icon)
        GUI:ApplyShapeShadow(row.shadow, { enabled = true, shape = "roundedSquare" },
            { anchor = row.icon, width = iconSize, height = iconSize, allowLayout = true })
        if not stripe then
            row.voted = Font(row.icon, 12); row.voted:SetPoint("BOTTOM", 0, -1); row.voted:SetDrawLayer("OVERLAY", 7)
        end
        row.quantity = Font(row.icon, 12); row.quantity:SetPoint("TOPRIGHT", 0, 2)
        row.quantity:SetDrawLayer("OVERLAY", 7)
        row.binding = Font(row.icon, 10)
        if result then
            row.binding:SetPoint("CENTER", row.icon, "TOP", 0, -1)
        else
            row.binding:SetPoint("TOP", row.icon, "TOP", 0, -3)
            row.binding:SetWidth(iconSize)
            row.binding:SetJustifyH("CENTER")
        end
        row.binding:SetDrawLayer("OVERLAY", 7)
        GUI:SetTextColorKey(row.binding, "color.text.secondary")
        row.binding:Hide()
        local itemX = RESULT_ITEM_X
        row.metaMaxWidth = stripe and (HISTORY_RESULTS_X - itemX - HISTORY_ROW_PAD)
            or result and SUMMARY_ITEM_MAX_WIDTH or controller.config.width - QUEUE_ITEM_INSET
        row.item = GUI:CreateButtonFrame(row, { width = row.metaMaxWidth, height = result and 38 or 30, clicks = "LeftButtonUp" })
        if stripe then row.item:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, 0)
        elseif result then row.item:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, 0)
        else row.item:SetPoint("LEFT", row, "LEFT", QUEUE_ITEM_X, 0) end
        row.name = Font(row.item, stripe and V.DEFAULT_HISTORY_FONT_SIZE or ITEM_NAME_SIZE)
        row.meta = Font(row.item, 12)
        if not result then
            row.timerText = Font(row.item, 12); row.timerText:SetJustifyH("LEFT")
            row.timerText:SetPoint("LEFT", row.meta, "RIGHT", QUEUE_TIMER_GAP, 0)
            GUI:SetTextColorKey(row.timerText, "color.text.secondary")
        end
        row.name:SetPoint("TOPLEFT", 0, 0); row.name:SetWidth(row.metaMaxWidth); row.name:SetHeight(result and 20 or 16); row.name:SetJustifyH("LEFT")
        row.meta:SetPoint("BOTTOMLEFT", 0, 0); row.meta:SetWidth(row.metaMaxWidth); row.meta:SetHeight(result and 18 or 14); row.meta:SetJustifyH("LEFT")
        if result then
            if not stripe then
                row.icon:ClearAllPoints(); row.icon:SetPoint("TOPLEFT", HISTORY_ROW_PAD, -HISTORY_ROW_PAD)
                row.status = Font(row, 13, true)
                row.status:SetSize(SUMMARY_ITEM_MAX_WIDTH, 15); row.status:SetJustifyH("LEFT")
                CreateResultRoster(row, itemX + row.metaMaxWidth + SUMMARY_GAP, width)
            end
            -- 摘要没有二级交互，只有整个历史行可以悬停名单。
            row.icon:EnableMouse(false); row.item:EnableMouse(false)
        else
            row.icon:SetScript("OnMouseDown", itemDown)
            row.item:SetScript("OnMouseDown", itemDown)
            row.item:SetScript("OnClick", itemClick)
            local function EnterItem(owner)
                local record = row.record
                if not row.inputEnabled or not CanInspectQueue(self) or not record then return end
                self:CloseHover()
                API.ShowItemTooltip(owner, not record.preview and record.active and record.rollID or nil, record.data.link)
            end
            local function LeaveItem(owner)
                if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
            end
            row.icon:SetScript("OnEnter", EnterItem); row.icon:SetScript("OnLeave", LeaveItem)
            row.item:SetScript("OnEnter", EnterItem); row.item:SetScript("OnLeave", LeaveItem)
            row.buttons = {}
            local voteDown, voteClick = BindRowClick(self, row, true)
            for i = 1, 3 do
                local button = GUI:CreateButtonFrame(row, { width = VOTE_BUTTON_WIDTH, height = 26, clicks = "LeftButtonUp" })
                button:SetPoint("RIGHT", row, "RIGHT", -3 - (3 - i) * (VOTE_BUTTON_WIDTH + VOTE_BUTTON_GAP), -2)
                button.count = Font(button, 20); button.count:SetFont(DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT, 20, "OUTLINE")
                button.count:SetPoint("TOP", 0, 5)
                button:SetScript("OnMouseDown", voteDown)
                button:SetScript("OnClick", voteClick)
                AttachHover(button, row, i == 1 and "need" or i == 3 and "pass" or "middle")
                row.buttons[i] = button
            end
            row.track = CreateFrame("StatusBar", nil, row)
            row.track:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", QUEUE_ITEM_X, 0)
            row.track:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -1, 0)
            row.track:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            row.track:SetStatusBarColor(TRACK_RED, TRACK_GREEN, TRACK_BLUE)
            GUI:ApplyTexturePixelPolicy(row.track:GetStatusBarTexture(), TRACK_PIXEL_POLICY)
            local trackBackground = GUI:CreateTexture(row.track, { paint = "color.control.track", layer = "BACKGROUND" })
            trackBackground:SetAllPoints()
            GUI:ApplyTexturePixelPolicy(trackBackground, TRACK_PIXEL_POLICY)
        end
        return row
    end
    self.createItem = CreateItem
    for index = 1, ROW_POOL_SIZE do
        local row = CreateItem(content)
        row.phase = "free"; row:Hide(); self.rowPool[index] = row
        BindMotion(self, row)
        V.SetRowInput(self, row, false)
    end
    function hud.UpdateGUI2PixelLayout(frame)
        local height = math.max(GUI:GetPixelSize(content), GUI:SnapLayoutBoundary(content, TRACK_HEIGHT))
        for _, row in ipairs(self.rowPool) do row.track:SetHeight(height) end
    end
    table.insert(GUI.PixelObjects, hud)
    hud:UpdateGUI2PixelLayout()
    for index = 1, 8 do
        local line = GUI:CreateFrame(popup, { height = ROSTER_ROW_HEIGHT })
        line.name, line.pick, line.score = Font(line, 14), Font(line, 13, true), Font(line, 14, true)
        line.name:SetPoint("LEFT"); line.name:SetHeight(ROSTER_ROW_HEIGHT); line.name:SetJustifyH("LEFT")
        line.pick:SetPoint("RIGHT", -ROSTER_SCORE_WIDTH - 8, 0); line.pick:SetHeight(18); line.pick:SetJustifyH("LEFT")
        line.score:SetPoint("RIGHT"); line.score:SetWidth(ROSTER_SCORE_WIDTH); line.score:SetHeight(20); line.score:SetJustifyH("RIGHT")
        line.icon = GUI:CreateTexture(line, { width = ROSTER_ICON_SIZE, height = ROSTER_ICON_SIZE, layer = "ARTWORK" })
        line.icon:SetPoint("RIGHT", line.pick, "LEFT", -ROSTER_ICON_GAP, 0)
        self.people[index] = line
    end
    self.summaryRows[1] = CreateItem(popup, true, SUMMARY_MAX_WIDTH - 16)
    self.summaryRows[1]:EnableMouse(false)
    AttachHover(settling, footer, "summary")
    V.SetFooterInput(self, false)
    hud:Hide()
    return setmetatable(self, { __index = V })
end
function V:SetRowInput(row, enabled)
    if row.inputEnabled == enabled then return end
    row.inputEnabled = enabled
    if not enabled then
        if row.record and self.hoverRecord == row.record and not self.hoverHistory then self:CloseHover() end
        CloseItemTooltip(row)
        ClearPress(row.icon); ClearPress(row.item)
    end
    row.icon:EnableMouse(enabled)
    row.item:EnableMouse(enabled)
    for _, button in ipairs(row.buttons) do
        if not enabled then ClearPress(button) end
        button:EnableMouse(enabled); button:EnableMouseWheel(enabled)
    end
end
function V:SetFooterInput(enabled)
    if self.footer.inputEnabled == enabled then return end
    self.footer.inputEnabled = enabled
    if not enabled then self.settling.armedModifiers = nil end
    self.footer:EnableMouse(enabled)
    self.settling:EnableMouse(enabled); self.settling:EnableMouseWheel(enabled)
end
local function MotionOverlaps(direction, start, finish, other, height)
    if not other.motion or not other:IsShown() then return false end
    local from, target = direction * other.poseY, direction * other.toY
    return start < math.max(from, target) + height and finish > math.min(from, target)
end
function V:IsQueueSlotClear(row, height)
    if row.motion or row.poseAlpha ~= 1 then return false end
    local direction = self.growth == "up" and 1 or -1
    local start = direction * row.poseY
    local finish = start + height
    if MotionOverlaps(direction, start, finish, self.footer, FOOTER_HEIGHT) then return false end
    for _, other in ipairs(self.rowPool) do
        if MotionOverlaps(direction, start, finish, other, ROW_HEIGHT) then return false end
    end
    return true
end
function V:RefreshQueueInput()
    -- 输入区只在当前行就位且其他动画不会经过该位置时开放。
    local enabled = self.hud:IsShown() and CanInspectQueue(self)
    for _, row in ipairs(self.rows) do
        self:SetRowInput(row, enabled and row.phase == "active" and self:IsQueueSlotClear(row, ROW_HEIGHT) or false)
    end
    self:SetFooterInput(self.hud:IsShown() and CanInspectSummary(self) and self.footer:IsShown() and self.settling:IsShown()
        and self:IsQueueSlotClear(self.footer, FOOTER_HEIGHT) or false)
end
function V:SetRowPose(row, x, y, alpha)
    row.poseX, row.poseY, row.poseAlpha = x, y, alpha
    local point = self.growth == "up" and "BOTTOMLEFT" or "TOPLEFT"
    row:ClearAllPoints(); row:SetPoint(point, self.content, point, x, y); row:SetAlpha(alpha)
end
function V:FreeRow(row)
    if row.motion then local handle = row.motion; row.motion = nil; handle:Stop(false) end
    if self.pulseRow == row then self.pulseRow = nil end
    SetUrgency(row, 0)
    if row.phase == "leaving" then self.exitingCount = math.max(0, self.exitingCount - 1) end
    if self.rowByRecord[row.record] == row then self.rowByRecord[row.record] = nil end
    row.phase, row.record, row.toX, row.toY, row.toAlpha = "free", nil, nil, nil, nil
    row:Hide(); row:SetAlpha(1); self:SetRowInput(row, false)
    if self.exitingCount == 0 and #self.rows == 0 and #(self.tracked or {}) == 0 and not self.completeUntil then self.hud:Hide() end
end
function V:StopMotion(clear)
    if YUI.Animation and YUI.Animation.StopOwner then YUI.Animation:StopOwner(self, false) end
    self.pulseRow = nil
    for _, row in ipairs(self.rowPool) do
        self:SetRowInput(row, false)
        row.motion = nil
        if clear or row.phase == "leaving" then self:FreeRow(row)
        elseif row.phase == "active" and row.toY then self:SetRowPose(row, row.toX, row.toY, row.toAlpha) end
    end
    self:SetFooterInput(false)
    self.footer.motion = nil
    if self.footer.toY then self:SetRowPose(self.footer, 0, self.footer.toY, 1) end
    if clear then
        for index = #self.rows, 1, -1 do self.rows[index] = nil end
        for record in pairs(self.desired) do self.desired[record] = nil end
    end
end
function V:MoveRow(row, x, y, alpha, duration)
    if row.toX == x and row.toY == y and row.toAlpha == alpha and not self.suppressMotion and (duration > 0 or not row.motion) then return end
    if row.motion then local handle = row.motion; row.motion = nil; handle:Stop(false) end
    row.fromX, row.fromY, row.fromAlpha = row.poseX or x, row.poseY or y, row.poseAlpha or 1
    row.toX, row.toY, row.toAlpha = x, y, alpha
    local changed = row.fromX ~= x or row.fromY ~= y or row.fromAlpha ~= alpha
    if changed and duration > 0 and not self.suppressMotion and YUI.Animation and YUI.Animation.Tween then
        if row == self.footer then self:SetFooterInput(false) else self:SetRowInput(row, false) end
        row.motionSpec.duration = duration
        row.motion = YUI.Animation:Tween(row.motionSpec)
        if row.motion and row.motion:IsPlaying() then return end
        row.motion = nil
    end
    self:SetRowPose(row, x, y, alpha)
    if row.phase == "leaving" then self:FreeRow(row) end
end
function V:ReleaseRow(row)
    if row.phase ~= "active" then return end
    if self.pulseRow == row then
        self.pulseRow = nil
        SetUrgency(row, URGENCY_TINT)
    end
    if self.hoverAnchor == row then self:CloseHover() end
    if self.rowByRecord[row.record] == row then self.rowByRecord[row.record] = nil end
    row.phase = "leaving"; self.exitingCount = self.exitingCount + 1
    self:SetRowInput(row, false)
    self:MoveRow(row, 8, row.poseY or row.toY or 0, 0, 0.10)
end
function V:AcquireRow(record)
    local row = self.rowByRecord[record]
    if row then return row, false end
    for _, candidate in ipairs(self.rowPool) do
        if candidate.phase == "leaving" and candidate.record == record then
            candidate.phase = "active"; self.exitingCount = self.exitingCount - 1
            self.rowByRecord[record] = candidate
            return candidate, false
        end
    end
    for _, candidate in ipairs(self.rowPool) do if candidate.phase == "free" then row = candidate; break end end
    if not row then
        for _, candidate in ipairs(self.rowPool) do if candidate.phase == "leaving" then self:FreeRow(candidate); row = candidate; break end end
    end
    if not row then return nil end
    row.phase, row.record, row.toX, row.toY, row.toAlpha = "active", record, nil, nil, nil
    self.rowByRecord[record] = row
    return row, true
end
function V:GetAnimationCount()
    local count = self.footer.motion and self.footer.motion:IsPlaying() and 1 or 0
    for _, row in ipairs(self.rowPool) do if row.motion and row.motion:IsPlaying() then count = count + 1 end end
    return count
end
function V:SetEditing(editing)
    editing = editing == true
    if self.editing == editing then return end
    self.editing = editing
    self:StopMotion(false)
    self:CloseHover()
    self.hud:EnableMouse(false)
    if editing then
        for _, row in ipairs(self.historyRows) do CloseItemTooltip(row) end
    end
end
function V:GetMoverBounds()
    -- 包含图标外阴影与文字描边，不改变实际队列锚点。
    local padding = 12 * (self.queueScale or 1)
    return self.hud:GetWidth() + padding, self.hud:GetHeight() + padding, 0, 0
end
local function ResolveFont(font, fallback)
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    local path = media and media:Fetch("font", font, true)
    return type(path) == "string" and path ~= "" and path or fallback
end
function V:ApplyQueueAppearance()
    local config = self.controller.config
    local font, size, countSize, scale = config.font, config.fontSize or 14,
        config.countFontSize or 20, config.scale or 1
    local changed = false
    if self.queueScale ~= scale then
        self.queueScale, changed = scale, true
        self.content:SetScale(scale)
        self.hud:SetSize(self.content:GetWidth() * scale, self.content:GetHeight() * scale)
        self.hud:UpdateGUI2PixelLayout()
    end
    local fontChanged = self.queueFont ~= font
    local countFontChanged = self.queueCountFont ~= config.countFont
    local textChanged = fontChanged or self.queueFontSize ~= size
    local countChanged = countFontChanged or self.queueCountSize ~= countSize
    if not textChanged and not countChanged then return changed end
    self.queueFont, self.queueFontSize, self.queueCountSize = font, size, countSize
    self.queueCountFont = config.countFont
    if fontChanged then
        self.queueFontPath = ResolveFont(font, GUI:GetFont("font.family.body"))
    end
    if countFontChanged then
        self.queueCountPath = ResolveFont(config.countFont, DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT or GUI:GetFont("font.family.body"))
    end
    local path, countPath = self.queueFontPath, self.queueCountPath
    if textChanged then self.timerWidths = {} end
    for _, row in ipairs(self.rowPool) do
        if textChanged then
            row.name:SetFont(path, size, "OUTLINE")
            row.name.lootFontSize, row.name.lootFontChanged = size, true
            row.name:SetTextScale(1)
            row.name:SetHeight(size + 2)
            row.meta:SetFont(path, size - 2, "OUTLINE"); row.meta:SetHeight(size)
            row.timerText:SetFont(path, size - 2, "OUTLINE")
            row.meta.lootFontSize, row.meta.lootFontChanged = size - 2, true
            row.meta:SetTextScale(1)
            row.timerWidth = nil
            row.item:SetHeight(size * 2 + 2)
            row.quantity:SetFont(path, size - 2, "OUTLINE")
            row.voted:SetFont(path, size - 2, "OUTLINE")
            row.binding:SetFont(path, math.max(8, size - 4), "OUTLINE")
        end
        if countChanged then
            for _, button in ipairs(row.buttons) do button.count:SetFont(countPath, countSize, "OUTLINE") end
        end
    end
    if textChanged then
        self.previewLabel:SetFont(path, size - 1, "OUTLINE")
        self.more:SetFont(path, size - 1, "OUTLINE")
        self.settlingText:SetFont(path, size - 1, "OUTLINE")
    end
    return true
end
function V:Paint(row, r, result)
    if row.record and row.record ~= r then
        if self.hoverAnchor == row then self:CloseHover() end
        CloseItemTooltip(row)
    end
    row.record = r
    local d, details = r.data, r.details or {}
    row.icon:SetIcon(d.texture or details.texture or 134400)
    local name = d.name or details.name or L["item.loading"]
    FitSingleLine(row.name, name, row.metaMaxWidth, result and 1 or nil)
    local quality = d.quality or details.quality or 1
    local color = ITEM_QUALITY_COLORS[quality] or ITEM_QUALITY_COLORS[1]
    if color then
        SetCustomColor(row.name, color.r, color.g, color.b)
        if row.iconQuality ~= quality then
            row.iconQuality = quality
            row.icon:SetIconBorderColor(color)
            SetCustomColor(row.binding, color.r, color.g, color.b)
        end
    end
    local c
    if row.voted then
        if not M.Terminal(r) then c = M.Count(r) end
        if c then
            Text(row.voted, c.voted .. "/" .. c.total)
            GUI:SetTextColorKey(row.voted, c.voted < c.total and "color.state.success" or "color.text.rewardHeading")
        end
        row.voted:SetShown(c ~= nil)
    end
    Text(row.quantity, (d.quantity or 1) > 1 and ("×" .. d.quantity) or "")
    local meta = (details.type or "") .. (details.slot and details.slot ~= "" and " · " .. details.slot or "")
    if row.stamp then
        FitSingleLine(row.meta, meta, row.metaMaxWidth)
    elseif result then
        Text(row.meta, meta)
        FitResultMetadata(row)
    else
        self:FitQueueMetadata(row, r, meta)
    end
    local bindOnEquip = details.bindType == 2
    Text(row.binding, bindOnEquip and L["binding.equip"] or "")
    if row.binding:IsShown() ~= bindOnEquip then
        row.binding:SetShown(bindOnEquip)
        row.quantity:ClearAllPoints()
        if bindOnEquip and not result then
            row.quantity:SetPoint("TOPRIGHT", row.binding, "BOTTOMRIGHT", 0, -1)
        else
            row.quantity:SetPoint("TOPRIGHT", 0, bindOnEquip and -7 or 2)
        end
    end
    if details.equip == "usable" then SetCustomColor(row.meta, 0.12, 1, 0.18)
    elseif details.equip == "unusable" then SetCustomColor(row.meta, 1, 0.2, 0.2)
    else GUI:SetTextColorKey(row.meta, "color.text.secondary") end
    if row.stamp then
        self:PaintHistoryResult(row, r)
    elseif result then
        self:PaintSummaryResult(row, r)
    else
        if row.itemLink ~= d.link then
            row.itemLink = d.link
            ClearPress(row.icon); ClearPress(row.item)
        end
        for index, choice in ipairs({ "need", d.canTransmog and "transmog" or "greed", "pass" }) do
            local button = row.buttons[index]
            if button.choice ~= choice then
                ClearPress(button)
                button.choice = choice; VoteAtlas(button, choice)
            end
            local allowed = API.Allowed(d, choice)
            if not allowed then ClearPress(button) end
            button:SetAlpha(allowed and 1 or 0.35)
            if c then
                Text(button.count, tostring(c[choice]))
                GUI:SetTextColorKey(button.count, choiceColors[choice] or "color.text.rewardHeading")
            end
            button.count:SetShown(c ~= nil)
        end
        row.track:SetMinMaxValues(0, r.duration)
    end
    row:Show()
end
function V:ResetCompletion()
    local model = self.controller.model
    self.batchModel, self.batchGeneration, self.batchSerial = model, model.generation, model.serial
    self.completeUntil, self.completedResults = nil, nil
    for record in pairs(self.batchRecords) do self.batchRecords[record] = nil end
    for record in pairs(self.batchResults) do self.batchResults[record] = nil end
end
function V:UpdateCompletion(model, records)
    if self.batchModel ~= model or self.batchGeneration ~= model.generation then self:ResetCompletion() end

    local batch, results = self.batchRecords, self.batchResults
    for _, record in ipairs(records) do
        local terminal = M.Terminal(record)
        if not record.restored and not record.hydrated or record.active and record.rollID then
            -- 首次收到的实时历史可能已结算，且尚未关联到原生 Roll ID。
            if not terminal or (record.serial or 0) > self.batchSerial then batch[record] = true end
        end
    end
    self.batchSerial = model.serial

    local inFlight = false
    for record in pairs(batch) do
        local result = record.bound or (not record.active and record.rosterHistory) or record
        if M.Terminal(result) then
            batch[record] = nil
            results[result] = true
        else
            inFlight = true
        end
    end
    local ended = next(results)
    if inFlight or ended then
        self.completeUntil, self.completedResults = nil, nil
    end
    if not inFlight and ended then
        local completed, hasResult = {}, false
        for index = #records, 1, -1 do
            local record = records[index]
            if results[record] then
                completed[#completed + 1] = record
                hasResult = hasResult or record.status == "complete"
            end
        end
        if hasResult then
            self.completeUntil, self.completedResults = GetTime() + COMPLETION_SECONDS, completed
        end
        for record in pairs(results) do results[record] = nil end
    end
end
function V:CompletionSeconds(now)
    return self.completeUntil and math.min(COMPLETION_SECONDS, math.max(0, math.ceil(self.completeUntil - now - 0.000001))) or 0
end
function V:CompletionDelay(now)
    if self.completeUntil then return math.max(0.01, self.completeUntil - now - self:CompletionSeconds(now) + 1) end
end
function V:PaintFooterLabel(count, seconds)
    local label = count > 0 and L["queue.settling"]:format(count) or seconds > 0 and L["queue.complete"]:format(seconds) or ""
    if self.settlingText:GetText() ~= label then
        Text(self.settlingText, label)
        self.settling:SetWidth(NaturalWidth(self.settlingText) + 6)
    end
    GUI:SetTextColorKey(self.settlingText, count > 0 and "color.state.warning" or "color.text.primary")
    self.settling:SetShown(label ~= "")
end
function V:TickCompletion(now)
    if not self.completeUntil then return end
    local seconds = self:CompletionSeconds(now)
    if self.completedLabelSeconds ~= seconds then
        self.completedLabelSeconds = seconds
        self:PaintFooterLabel(0, seconds)
    end
    if seconds > 0 then return self:CompletionDelay(now) end

    self.completeUntil, self.completedResults = nil, nil
    if self.hoverKind == "summary" then self:CloseHover() end
    self.footer:Hide()
    self:SetFooterInput(false)
    if self.exitingCount == 0 then self.hud:Hide() end
end
function V:RenderQueue(model, records, preview, showPending)
    local controller, config = self.controller, self.controller.config
    local wasShown = self.hud:IsShown()
    local pending, tracked = showPending and M.Pending(model) or {}, {}
    for _, r in ipairs(records) do
        local awaitingChoice = r.rosterRoll and r.rosterRoll.active and r.selfState == 4
        if not r.active and not awaitingChoice and not r.restored and not r.hydrated and not M.Terminal(r) then
            tracked[#tracked + 1] = r
        end
    end
    self.tracked = tracked
    local capacity = math.max(3, math.min(MAX_VISIBLE, config.visibleItems or 6))
    if self.hoverKind == "summary" and self.capacity ~= capacity then self.offset = 0 end
    local geometryChanged = self.capacity and (self.appearanceChanged or self.capacity ~= capacity
        or self.growth ~= config.growth or self.layoutWidth ~= config.width)
    local leavingPreview = self.displayPreview and not preview
    if geometryChanged or leavingPreview then self:StopMotion(false) end
    self.suppressMotion = self.editing or geometryChanged or leavingPreview
    self.capacity, self.growth, self.layoutWidth, self.displayPreview = capacity, config.growth, config.width, preview
    local settingsPreview = preview and controller.settingsPreview == true
    self.previewLabel:SetShown(settingsPreview and not self.editing)
    local layerMode = self.editing and "edit" or settingsPreview and "preview" or "normal"
    if self.layerMode ~= layerMode then
        self.layerMode = layerMode
        if layerMode == "preview" then BringToFront(self.hud)
        else self.hud:SetFrameStrata(self.editing and "MEDIUM" or "DIALOG"); self.hud:SetFrameLevel(20) end
    end
    local up = config.growth == "up"
    local height = capacity * ROW_STRIDE - ROW_GAP + FOOTER_HEIGHT
    self.content:SetSize(config.width, height)
    self.hud:SetSize(config.width * self.queueScale, height * self.queueScale)
    for record in pairs(self.desired) do self.desired[record] = nil end
    local count, previousCount = math.min(#pending, capacity), #self.rows
    for index = 1, count do self.desired[pending[index]] = true end
    for _, row in ipairs(self.rowPool) do
        if row.phase == "active" and not self.desired[row.record] then self:ReleaseRow(row) end
    end
    local itemWidth = config.width - QUEUE_ITEM_INSET
    for index = 1, count do
        local row, fresh = self:AcquireRow(pending[index])
        local y = (up and 1 or -1) * (index - 1) * ROW_STRIDE
        if fresh then self:SetRowPose(row, self.suppressMotion and 0 or 8, y, self.suppressMotion and 1 or 0) end
        row:SetWidth(config.width)
        row.item:SetWidth(itemWidth); row.metaMaxWidth = itemWidth
        self:Paint(row, pending[index])
        self:MoveRow(row, 0, y, 1, fresh and 0.14 or 0.16)
        self.rows[index] = row
    end
    for index = count + 1, previousCount do self.rows[index] = nil end
    local contentHeight = math.max(0, count * ROW_STRIDE - ROW_GAP)
    local seconds = #pending == 0 and #tracked == 0 and self:CompletionSeconds(GetTime()) or 0
    local hasFooter = #pending > capacity or #tracked > 0 or seconds > 0
    self.footer:SetWidth(config.width)
    local footerY = (up and 1 or -1) * contentHeight
    if self.footer.poseY == nil then self:SetRowPose(self.footer, 0, footerY, 1) end
    self:MoveRow(self.footer, 0, footerY, 1, hasFooter and wasShown and 0.16 or 0)
    Text(self.more, #pending > capacity and L["queue.more"]:format(#pending - capacity) or "")
    self:PaintFooterLabel(#tracked, seconds)
    if seconds > 0 and self.completedLabelSeconds == 0 and self.hoverKind == "summary" then self.offset = 0 end
    self.completedLabelSeconds = seconds
    GUI:SetTextColorKey(self.more, "color.text.secondary")
    self.footer:SetShown(hasFooter)
    if self.hoverKind == "summary" and not self.settling:IsShown() then self:CloseHover() end
    self.hud:SetShown(#pending > 0 or hasFooter or self.exitingCount > 0)
    self:Tick()
    self:RefreshQueueInput()
end
function V:Render()
    local controller = self.controller
    self.appearanceChanged = self:ApplyQueueAppearance()
    local records
    if controller.active then
        records = M.List(controller.model)
        self:UpdateCompletion(controller.model, records)
    end
    local model, preview = controller:GetDisplayModel()
    if model ~= controller.model or not records then records = M.List(model) end
    self:SetEditing(controller.editPreview)
    if preview or self.editing or controller.active and not controller.gamepad then
        local showPending = preview or self.editing or controller.nativeTakeover
        if not showPending and (#self.rows > 0 or self.exitingCount > 0) then
            if self.hoverKind ~= "summary" and not self.hoverHistory then self:CloseHover() end
            self:StopMotion(true)
        end
        self:RenderQueue(model, records, preview, showPending)
    else
        if not self.hoverHistory then self:CloseHover() end
        self.hud:Hide()
        self.footer:Hide()
        self.tracked, self.displayPreview = nil, nil
        if #self.rows > 0 or self.exitingCount > 0 or self.footer.motion then self:StopMotion(true) end
        self:SetFooterInput(false)
    end
    self.writes = self.writes + 1
    if self.history and self.history:IsShown() and API.IsConfirming() then self:YieldToConfirmation() end
    if self.popup:IsShown() and not self.hoverHistory then self:RenderPopup() end
    if self.history and self.history:IsShown() then
        self:UpdateHistory(false, records, model, preview)
    end
end
function V:Hover(record, kind, anchor)
    if self.editing then return end
    local history = self.historyList and anchor:GetParent() == self.historyList or false
    if history and not anchor.hasHistoryDetails then self:CloseHover(); return end
    if record ~= self.hoverRecord or kind ~= self.hoverKind then self.offset = 0 end
    if kind ~= "summary" and not record then self:CloseHover(); return end
    self.cancelClose()
    self.hoverRecord, self.hoverKind = record, kind
    self.hoverHistory = history
    self.hoverAnchor = (kind == "summary" or self.hoverHistory) and anchor or anchor:GetParent()
    self:RenderPopup()
    if not self.hoverKind then return end
    self:PositionPopup(); self.popup:Show()
end
function V:PositionPopup()
    local anchor = self.hoverHistory and self.history or self.hud
    self.popup:ClearAllPoints()
    local right = anchor:GetRight() * anchor:GetEffectiveScale()
    local top = self.hoverAnchor and self.hoverAnchor:GetTop()
    local offset = top and anchor:GetTop() and (top * self.hoverAnchor:GetEffectiveScale() - anchor:GetTop() * anchor:GetEffectiveScale()) / self.popup:GetEffectiveScale() or 0
    if right + (self.popup:GetWidth() + 8) * self.popup:GetEffectiveScale() > GetScreenWidth() * UIParent:GetEffectiveScale() then self.popup:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -8, offset)
    else self.popup:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, offset) end
end
function V:Wheel(delta)
    if not self.hoverKind or delta == 0 then return end
    if self.hoverKind == "summary" then
        if delta < 0 and not self.summaryCanScrollDown or delta > 0 and self.offset == 0 then return end
        self.offset = self.offset + (delta < 0 and 1 or -1)
    elseif self.hoverHistory then
        local list = self.hoverAnchor.historyResult.detailPlayers
        local offset = math.max(0, math.min(#list - 8, self.offset - delta * 3))
        if offset == self.offset then return end
        self.offset = offset
    else
        self.offset = math.max(0, self.offset - delta * 3)
    end
    self:RenderPopup()
end
local function RosterName(player, compact)
    if compact and player.isSelf and (not player.playerName or player.playerName == "") then return L["history.you"] end
    return (player.isWinner and not compact and "★ " or "") .. (player.playerName or "—") .. (player.isSelf and L["roster.you"] or "")
end
local function RosterOrder(a, b)
    local aState, bState = a.state or 4, b.state or 4
    if aState ~= bState then return aState < bState end
    if a.roll ~= b.roll then return (a.roll or -1) > (b.roll or -1) end
    return (a.playerName or "") < (b.playerName or "")
end
local function HistoryWinner(player, winner)
    if not winner then return player.isWinner == true end
    if player == winner then return true end
    if player.playerGUID and winner.playerGUID then return player.playerGUID == winner.playerGUID end
    if player.isSelf and winner.isSelf then return true end
    return type(player.playerName) == "string" and player.playerName ~= "" and player.playerName == winner.playerName
        and (player.roll == winner.roll or player.roll == nil or winner.roll == nil)
        and (player.state == winner.state or player.state == nil or winner.state == nil)
end
local function IsHistoryResultWinner(player, winner)
    if winner then return player == winner end
    return player.isWinner == true
end
local function HistoryRanksBefore(a, b, winner)
    if a.roll ~= b.roll then return (a.roll or -math.huge) > (b.roll or -math.huge) end
    return IsHistoryResultWinner(a, winner) and not IsHistoryResultWinner(b, winner)
end
local function HistoryWinnerMark(player, result, iconSize)
    if result and not result.unavailable and IsHistoryResultWinner(player, result.winner) then
        return (" |A:AlliedRace-UnlockingFrame-Checkmark:%d:%d|a"):format(iconSize, iconSize)
    end
    return ""
end
local function HistoryRosterName(player, result, iconSize)
    return RosterName(player, result ~= nil) .. HistoryWinnerMark(player, result, iconSize)
end
local function RosterChoice(player, closed)
    return closed and player.state == 4 and L["choice.unconfirmed"] or Label(player.state)
end
function V:LayoutRoster(source, kind, list, closed, historyResult)
    if self.rosterWidth and self.rosterLayoutSource == source and self.rosterLayoutKind == kind
        and self.rosterLayoutClosed == closed then return self.rosterWidth end
    self.rosterLayoutSource, self.rosterLayoutKind, self.rosterLayoutClosed = source, kind, closed
    local nameWidth, pickWidth = 0, 0
    for _, player in ipairs(list) do
        Text(self.rosterNameMeasure, HistoryRosterName(player, historyResult, ROSTER_ICON_SIZE))
        Text(self.rosterPickMeasure, RosterChoice(player, closed))
        nameWidth = math.max(nameWidth, NaturalWidth(self.rosterNameMeasure))
        pickWidth = math.max(pickWidth, NaturalWidth(self.rosterPickMeasure))
    end
    local columns = 8 + ROSTER_ICON_SIZE + ROSTER_ICON_GAP + pickWidth + 8 + ROSTER_SCORE_WIDTH
    local width = math.max(POPUP_MIN_WIDTH, math.min(POPUP_MAX_WIDTH, nameWidth + columns + 32))
    self.rosterWidth = width
    local content = width - 20
    for _, region in ipairs(self.rosterText) do region:SetWidth(content) end
    for _, row in ipairs(self.people) do
        row:SetWidth(content)
        row.name:SetWidth(content - columns)
        row.pick:SetWidth(pickWidth)
    end
    return width
end
local HISTORY_COUNT_KEYS = { "need", "transmog", "greed", "disenchant", "pass", "waiting" }
local function HistoryDetails(result)
    if result.detailPlayers then return result.detailPlayers, result.detailSummary end
    local players, order, counts = {}, {}, {}
    for index, player in ipairs(result.players) do
        players[index], order[player] = player, index
    end
    if result.missingWinner then
        players[#players + 1] = result.winner
        order[result.winner] = #players
    end
    table.sort(players, function(a, b)
        if HistoryRanksBefore(a, b, result.winner) then return true end
        if HistoryRanksBefore(b, a, result.winner) then return false end
        return order[a] < order[b]
    end)
    for _, player in ipairs(players) do
        local choice = V.ChoicePresentation(player.state) or "waiting"
        counts[choice] = (counts[choice] or 0) + 1
    end
    local summary = {}
    for _, choice in ipairs(HISTORY_COUNT_KEYS) do
        if counts[choice] then
            local label = L[result.closed and choice == "waiting" and "choice.unconfirmed" or "choice." .. choice]
            summary[#summary + 1] = ("%s %d"):format(label, counts[choice])
        end
    end
    local info = table.concat(summary, " · ")
    if result.winner and not result.winnerInline and not result.unavailable then
        local recipient = RosterName(result.winner, true)
        if result.winner.roll then recipient = recipient .. " · " .. result.winner.roll end
        info = L["result.winner"]:format(recipient) .. "\n" .. info
    end
    if result.unavailable then info = L["status.unavailable"] .. "\n" .. info end
    result.detailPlayers, result.detailSummary = players, info
    return players, info
end
function V:GetResultStyle(refreshFallback)
    local config = self.controller.config
    local style = self.resultStyle
    local font, size = config.historyFont, config.historyFontSize
    local sameFont = style and style.font == font
    local fallback = sameFont and not refreshFallback and style.fallback or GUI:GetFont("font.family.body")
    local samePath = sameFont and style.fallback == fallback
    if samePath and style.size == size then return style end
    local path = samePath and style.path or ResolveFont(font, fallback)
    self.rollScoreMeasure:SetFont(path, size - 1, "")
    Text(self.rollScoreMeasure, "100")
    local scoreWidth = math.max(ROLL_SCORE_MIN_WIDTH, math.min(ROLL_SCORE_MAX_WIDTH, NaturalWidth(self.rollScoreMeasure) + 2))
    style = { font = font, fallback = fallback, path = path, size = size, detailSize = size - 2, scoreWidth = scoreWidth }
    self.resultStyle = style
    return style
end
local function ApplyResultFont(region, path, size, height, flags)
    region:SetFont(path, size, flags)
    region:SetHeight(height)
    region.lootFontSize, region.lootFontChanged = size, true
end
local function ApplyResultRowFonts(row, style)
    local path, size, detailSize = style.path, style.size, style.detailSize
    local nameHeight, detailHeight = size + 4, detailSize + 4
    local lineHeight = size + 1
    row.resultStyle, row.lineHeight, row.scoreWidth = style, lineHeight, style.scoreWidth
    row.rosterNameX = ROLL_PICK_WIDTH + ROLL_PICK_GAP + row.scoreWidth + ROLL_NAME_GAP
    ApplyResultFont(row.name, path, size, nameHeight, "OUTLINE")
    ApplyResultFont(row.meta, path, detailSize, detailHeight, "OUTLINE")
    ApplyResultFont(row.status, path, size - 1, size + 4, "")
    row.binding:SetFont(path, math.max(8, size - 4), "OUTLINE")
    row.quantity:SetFont(path, detailSize, "OUTLINE")
    row.item:SetHeight(nameHeight + detailHeight)
    for _, entry in ipairs(row.roster) do
        ApplyResultFont(entry.pick, path, detailSize, lineHeight, "")
        ApplyResultFont(entry.score, path, size - 1, lineHeight, "")
        ApplyResultFont(entry.name, path, size - 1, lineHeight, "")
        entry.score:SetWidth(row.scoreWidth)
    end
end
function V:RenderSummary()
    local tracked, settled, unavailable = self.tracked, nil, 0
    local pendingCount = tracked and #tracked or 0
    if self.completedResults then
        settled = {}
        for _, record in ipairs(self.completedResults) do
            if record.status == "complete" then settled[#settled + 1] = record
            else unavailable = unavailable + 1 end
        end
    elseif pendingCount > 0 and (self.displayPreview or next(self.batchResults)) then
        settled = {}
        local records = M.List(self.controller:GetDisplayModel())
        for index = #records, 1, -1 do
            local record = records[index]
            if record.status == "complete" and (self.displayPreview or self.batchResults[record]) then
                settled[#settled + 1] = record
            end
        end
    end
    local settledCount = settled and #settled or 0
    local total = pendingCount + settledCount
    if total == 0 then self:CloseHover(); return end
    if self.offset >= total then self.offset = 0 end

    local grouped = pendingCount > 0 and settledCount > 0
    if grouped then
        GUI:SetTextColorKey(self.popupSummarySettling, "color.state.warning")
        GUI:SetTextColorKey(self.popupSummarySettled, "color.state.success")
    end
    local note, noteHeight = nil, 0
    if unavailable > 0 then
        note = self.popupSummaryUnavailable
        if not note then
            note = Font(self.popup, 12)
            note:SetJustifyH("LEFT")
            self.popupSummaryUnavailable = note
        end
        Text(note, L["queue.resultsUnavailable"]:format(unavailable))
        GUI:SetTextColorKey(note, "color.state.warning")
        noteHeight = SUMMARY_HINT_LINE_HEIGHT
    end
    local baseFooterHeight = SUMMARY_FOOTER_HEIGHT + noteHeight
    local maxHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / self.popup:GetEffectiveScale() - 24
    local style = self:GetResultStyle()
    local top, itemWidth, resultWidth, count = 8, 0, 0, 0
    for i = 1, math.min(self.capacity, total - self.offset) do
        local row = self.summaryRows[i]
        if not row then
            row = self.createItem(self.popup, true, SUMMARY_MAX_WIDTH - 16)
            row:EnableMouse(false)
            self.summaryRows[i] = row
        end
        local index = self.offset + i
        local isPending = index <= pendingCount
        local heading = grouped and (i == 1 or index == pendingCount + 1)
            and (isPending and self.popupSummarySettling or self.popupSummarySettled)
        local rowTop = top + (heading and SUMMARY_SECTION_HEIGHT or 0)
        if row.resultStyle ~= style then ApplyResultRowFonts(row, style) end
        self:Paint(row, isPending and tracked[index] or settled[index - pendingCount], true)
        local nextTop = rowTop + row:GetHeight() + 2
        local hasMore = self.offset > 0 or index < total
        local footerHeight = baseFooterHeight + (hasMore and SUMMARY_HINT_LINE_HEIGHT or 0)
        if i > 1 and nextTop + footerHeight > maxHeight then
            row:Hide(); row.record = nil
            break
        end
        if heading then
            heading:ClearAllPoints(); heading:SetPoint("TOPLEFT", 10, -top); heading:Show()
        end
        itemWidth = math.max(itemWidth, row.name.lootNaturalWidth or 0, NaturalWidth(row.meta))
        if row.summaryStatus and row.summaryHasPlayers then itemWidth = math.max(itemWidth, row.status.lootNaturalWidth or 0) end
        if row.summaryHasPlayers then
            for _, entry in ipairs(row.roster) do
                if entry.name:IsShown() then
                    resultWidth = math.max(resultWidth, row.rosterNameX + (entry.name.lootNaturalWidth or 0))
                end
            end
        elseif row.summaryStatus then
            resultWidth = math.max(resultWidth, row.status.lootNaturalWidth or 0)
        end
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 8, -rowTop)
        top, count = nextTop, i
    end

    local last = self.offset + count
    self.summaryCanScrollDown = last < total
    local showRange = self.offset > 0 or self.summaryCanScrollDown
    if showRange then Text(self.popupSummaryRange, L["roster.scroll"]:format(self.offset + 1, last, total)) end
    local hintWidth = math.max(NaturalWidth(self.popupSummaryHint), showRange and NaturalWidth(self.popupSummaryRange) or 0)
    if note then hintWidth = math.max(hintWidth, NaturalWidth(note)) end
    local nonTextWidth = 16 + RESULT_ITEM_X + SUMMARY_GAP + 8
    local itemBudget = math.max(SUMMARY_ITEM_MIN_WIDTH, SUMMARY_MAX_WIDTH - nonTextWidth - resultWidth)
    local nameWidth = math.min(itemWidth, SUMMARY_ITEM_MAX_WIDTH, itemBudget)
    local width = math.min(SUMMARY_MAX_WIDTH, math.max(POPUP_MIN_WIDTH, hintWidth + 20,
        nonTextWidth + nameWidth + resultWidth))
    local resultX = RESULT_ITEM_X + nameWidth + SUMMARY_GAP
    for i = 1, count do
        local row = self.summaryRows[i]
        row:SetWidth(width - 16)
        row.metaMaxWidth = nameWidth
        row.item:SetWidth(nameWidth)
        FitSingleLine(row.name, row.name:GetText(), nameWidth, 1)
        FitResultMetadata(row)
        LayoutResultRoster(row, resultX, width - 16)
        if row.summaryStatus then
            local statusAnchor = row.summaryHasPlayers and row.item or resultX
            if row.statusAnchor ~= statusAnchor then
                row.statusAnchor = statusAnchor
                row.status:ClearAllPoints()
                if row.summaryHasPlayers then row.status:SetPoint("TOPLEFT", row.item, "BOTTOMLEFT", 0, -2)
                else row.status:SetPoint("TOPLEFT", resultX, -HISTORY_ROW_PAD) end
            end
            FitSingleLine(row.status, row.summaryStatus, row.summaryHasPlayers and nameWidth or width - 24 - resultX)
        end
    end
    self.popupSummaryHint:SetWidth(width - 20); self.popupSummaryHint:Show()
    self.popupSummaryRange:SetWidth(width - 20); self.popupSummaryRange:SetShown(showRange)
    if note then
        note:ClearAllPoints()
        note:SetPoint("BOTTOMLEFT", showRange and self.popupSummaryRange or self.popupSummaryHint, "TOPLEFT", 0, 2)
        note:SetWidth(width - 20); note:Show()
    end
    local height = top + baseFooterHeight + (showRange and SUMMARY_HINT_LINE_HEIGHT or 0)
    local resized = width ~= self.popup:GetWidth() or height ~= self.popup:GetHeight()
    self.popup:SetSize(width, height)
    if resized and self.popup:IsShown() then self:PositionPopup() end
end
function V:RenderPopup()
    local kind, record = self.hoverKind, self.hoverRecord
    if kind == "middle" then
        kind = record and record.data.canTransmog and "transmog" or "greed"
        if kind ~= self.hoverAction then self.offset = 0 end
    end
    self.hoverAction = kind
    local red, green, blue = GUI:GetColor("color.surface.panel")
    self.popupBackground:SetColorTexture(red, green, blue, 1)
    for _, row in ipairs(self.people) do row:Hide() end
    for _, row in ipairs(self.summaryRows) do row:Hide() end
    self.popupSummaryHint:Hide()
    self.popupSummaryRange:Hide()
    self.popupSummarySettling:Hide()
    self.popupSummarySettled:Hide()
    if self.popupSummaryUnavailable then self.popupSummaryUnavailable:Hide() end
    self.popupAction:Hide()
    if kind == "summary" then
        self.popupTitle:Hide(); self.popupInfo:Hide()
        self:RenderSummary()
        return
    end
    if not record then self:CloseHover(); return end
    local action = kind ~= "all"
    self.popupTitle:Show(); self.popupInfo:Show()
    Text(self.popupTitle, (record.data.name or (record.details or {}).name or L["item.loading"]) .. ((record.data.quantity or 1) > 1 and (" ×" .. record.data.quantity) or ""))
    local color = ITEM_QUALITY_COLORS[record.data.quality or (record.details or {}).quality or 1]
    if color then SetCustomColor(self.popupTitle, color.r, color.g, color.b) end
    local list, historyInfo
    local drop = M.DisplayDrop(record)
    local historyResult = self.hoverHistory and self.hoverAnchor.historyResult
    local closed = M.Terminal(record) or record.choiceEndedAt ~= nil
    if historyResult then
        if not self.hoverAnchor.hasHistoryDetails then self:CloseHover(); return end
        list, historyInfo = HistoryDetails(historyResult)
    else
        list = {}
        for _, p in ipairs(drop and drop.rollInfos or {}) do
            if kind == "all" or kind == "need" and (p.state == 0 or p.state == 1) or stateKeys[p.state] == kind then
                list[#list + 1] = p
            end
        end
        table.sort(list, RosterOrder)
    end
    local width = self:LayoutRoster(historyResult and list or drop, kind, list, closed, historyResult)
    self.offset = math.min(self.offset, math.max(0, #list - 8))
    local reason = action and not API.Allowed(record.data, kind) and (API.Reason(record.data, kind) or L["choice.unavailable"])
    local info = reason or (not drop and L[record.ambiguous and "status.ambiguous" or "status.sync"] or L["roster.count"]:format(#list))
    local top = 8
    if action then
        local label = L["choice." .. kind]
        GUI:SetTextColorKey(self.popupAction, choiceColors[kind] or "color.text.rewardHeading")
        top = FlowText(self.popupAction, drop and L["roster.actionCount"]:format(label, #list) or label, top)
        info = reason or (not drop and info or "")
    end
    top = FlowText(self.popupTitle, self.popupTitle:GetText(), top)
    if historyInfo then info = historyInfo end
    if #list > 8 then
        info = info .. (info ~= "" and "\n" or "") .. L["roster.scroll"]:format(self.offset + 1, math.min(self.offset + 8, #list), #list)
    end
    GUI:SetTextColorKey(self.popupInfo, reason and "color.state.error" or "color.text.secondary")
    top = FlowText(self.popupInfo, info, top, 4)
    for i = 1, 8 do
        local p, row = list[self.offset + i], self.people[i]
        if p then
            Text(row.name, HistoryRosterName(p, historyResult, ROSTER_ICON_SIZE))
            row:ClearAllPoints(); row:SetPoint("TOPLEFT", 10, -top)
            top = top + row:GetHeight()
            ColorPlayer(row.name, p); Text(row.pick, RosterChoice(p, closed))
            FitSingleLine(row.score, p.roll and tostring(p.roll) or "—", ROSTER_SCORE_WIDTH)
            local choice, choiceColor = V.ChoicePresentation(p.state)
            GUI:SetTextColorKey(row.pick, choiceColor or "color.text.secondary")
            GUI:SetTextColorKey(row.score, RollScoreColor(p.roll))
            choice = choice ~= "waiting" and choice ~= "disenchant" and choice
            row.icon:SetShown(not not choice)
            if choice then row.icon:SetAtlas("lootroll-toast-icon-" .. choice .. "-up") end
            row:Show()
        end
    end
    local resized = width ~= self.popup:GetWidth()
    self.popup:SetSize(width, top + 8)
    if resized and self.popup:IsShown() then self:PositionPopup() end
end
local HISTORY_CLASS_FILTER = {
    [2] = "equipment", [4] = "equipment",
    [9] = "recipe",
    [3] = "material", [5] = "material", [7] = "material",
}
local function HistoryFilterValue(record, key)
    local details = record.details or {}
    if key == "class" then return HISTORY_CLASS_FILTER[details.classID or record.data.classID] or "other" end
    return record.data.quality or details.quality
end
local function HistoryFilterOptions(key)
    local entries = { { value = "all", text = L["history.filter.all"], selectionText = L["history.filter." .. key] } }
    if key == "class" then
        entries[1].icon = "Interface\\Icons\\INV_Misc_Bag_08"
        for _, spec in ipairs({
            { "equipment", "INV_Sword_04" },
            { "recipe", "INV_Misc_Note_01" },
            { "material", "INV_Misc_Gem_01" },
            { "other", "INV_Misc_QuestionMark" },
        }) do
            entries[#entries + 1] = { value = spec[1], text = L["history.filter." .. spec[1]], icon = "Interface\\Icons\\" .. spec[2] }
        end
        for _, entry in ipairs(entries) do
            entry.texCoord, entry.iconSize = HISTORY_FILTER_ICON_CROP, 20
        end
        return entries
    end
    for quality = 0, 5 do
        local label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or L["history.filter.qualityID"]:format(quality)
        local color = ITEM_QUALITY_COLORS[quality]
        if color then
            label = ("|cff%02x%02x%02x%s|r"):format(math.floor(color.r * 255 + 0.5),
                math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5), label)
        end
        entries[#entries + 1] = { value = quality, text = label }
    end
    return entries
end
function V:TurnHistoryPage(direction, fromWheel)
    local page = math.max(1, math.min(self.historyPages, self.page + direction))
    if page == self.page then return end
    self.page = page
    self:CloseHover()
    self.historyScroll:SetVerticalScroll(0)
    self:UpdateHistory(false)
    if fromWheel and direction < 0 then
        local scroll = self.historyScroll
        scroll:SetVerticalScroll(math.max(0, self.historyContentHeight - scroll:GetHeight()))
    end
end
function V:ApplyHistoryRowFonts()
    local style = self:GetResultStyle(true)
    local detailHeight = style.detailSize + 4
    self.historyStyleRevision = (self.historyStyleRevision or 0) + 1
    if self.hoverHistory then self.rosterWidth = nil end
    for _, row in ipairs(self.historyRows) do
        ApplyResultRowFonts(row, style)
        ApplyResultFont(row.stamp, style.path, style.detailSize, detailHeight, "")
        ApplyResultFont(row.source, style.path, style.detailSize, detailHeight, "")
        GUI:SetTextColorKey(row.status, "color.text.muted")
        LayoutResultRoster(row, HISTORY_RESULTS_X, HISTORY_LIST_WIDTH)
    end
    for _, header in ipairs(self.historyHeaders) do
        ApplyResultFont(header.title, style.path, style.size - 1, style.size + 4, "OUTLINE")
        GUI:SetTextColorKey(header.title, "color.text.rewardHeading")
    end
end
local function RankHistoryPlayers(players, winner)
    local top = {}
    local own
    for _, player in ipairs(players) do
        if player.isSelf then own = player end
        local index = math.min(#top + 1, HISTORY_RESULT_LIMIT + 1)
        while index > 1 and HistoryRanksBefore(player, top[index - 1], winner) do
            if index <= HISTORY_RESULT_LIMIT then top[index] = top[index - 1] end
            index = index - 1
        end
        if index <= HISTORY_RESULT_LIMIT then top[index] = player end
    end
    if own and #players > HISTORY_RESULT_LIMIT then
        for _, player in ipairs(top) do if player == own then return top end end
        top[HISTORY_RESULT_LIMIT] = own
    end
    return top
end

local function HistoryPlayer(player, own, ownState, ownRoll, winner)
    if player and player.isSelf == own and player.roll ~= nil then return player end
    local state, roll = player and player.state, player and player.roll
    if own and roll == nil then
        if ownState and (ownState ~= 4 or not state) then state = ownState end
        roll = ownRoll
    end
    if winner then state, roll = state or winner.state, roll or winner.roll end
    if player and player.isSelf == own and state == player.state and roll == player.roll then return player end
    return {
        isSelf = own, isWinner = player and player.isWinner,
        playerName = player and player.playerName, playerClass = player and player.playerClass,
        playerGUID = player and player.playerGUID,
        state = state, roll = roll,
    }
end
local function BuildHistoryResult(record, drop, closed)
    local players, selfSeen, matchedWinner = {}, false, nil
    local winner = drop and drop.winner
    local native = drop and drop.rollInfos
    local leader
    if not native or #native == 0 then
        leader = drop and not winner and drop.currentLeader or nil
        local fallback = winner or leader
        native = fallback and { fallback } or nil
    end
    for _, raw in ipairs(native or {}) do
        local won = winner and HistoryWinner(raw, winner)
        local own = raw.isSelf or won and winner.isSelf
        local player = raw
        if own or won and raw.roll == nil and winner.roll ~= nil then
            player = HistoryPlayer(raw, own, record.selfState, record.selfRoll, won and winner)
        end
        players[#players + 1] = player
        selfSeen = selfSeen or own
        if won and not matchedWinner then matchedWinner = player end
        if raw == leader then leader = player end
    end
    local missingWinner = winner and not matchedWinner
    if not selfSeen and missingWinner and winner.isSelf then
        matchedWinner = HistoryPlayer(winner, true, record.selfState, record.selfRoll)
        players[#players + 1], missingWinner = matchedWinner, false
    elseif not selfSeen and (record.selfRoll ~= nil or record.selfState and record.selfState ~= 4) then
        players[#players + 1] = HistoryPlayer(nil, true, record.selfState, record.selfRoll)
    end
    local top = RankHistoryPlayers(players, matchedWinner or winner)
    local winnerInline = false
    for _, player in ipairs(top) do
        if player == matchedWinner then winnerInline = true; break end
    end
    return { record = record, drop = drop, selfState = record.selfState, selfRoll = record.selfRoll, closed = closed,
        players = players, top = top, winner = matchedWinner or winner, leader = leader,
        missingWinner = missingWinner, winnerInline = winnerInline, unavailable = record.status == "unavailable" }
end
local function ResultForRow(row, record)
    local drop = M.DisplayDrop(record)
    local closed = M.Terminal(record) or record.choiceEndedAt ~= nil
    local result = row.historyResult
    local unavailable = record.status == "unavailable"
    if not result or result.record ~= record or result.drop ~= drop or result.selfState ~= record.selfState
        or result.selfRoll ~= record.selfRoll or result.closed ~= closed or result.unavailable ~= unavailable then
        result = BuildHistoryResult(record, drop, closed)
        row.historyResult = result
    end
    return result
end
local function PaintResultRoster(row, result)
    local iconSize = row.resultStyle and row.resultStyle.detailSize or 12
    for index, entry in ipairs(row.roster) do
        local player = result.top[index]
        if player then
            local pick, color = HistoryPick(player.state, result.closed, iconSize)
            local name = RosterName(player, true)
            if player == result.leader then name = L[result.drop.isTied and "result.tied" or "result.leader"]:format(name) end
            local score = player.roll and tostring(player.roll) or ""
            FitSingleLine(entry.pick, pick, ROLL_PICK_WIDTH)
            FitSingleLine(entry.score, score, row.scoreWidth)
            entry.playerLabel, entry.winnerMark = name, HistoryWinnerMark(player, result, iconSize)
            FitRosterName(entry, entry.name:GetWidth())
            ColorPlayer(entry.name, player)
            GUI:SetTextColorKey(entry.pick, color or "color.text.muted")
            GUI:SetTextColorKey(entry.score, RollScoreColor(player.roll))
        end
        entry.pick:SetShown(not not player); entry.score:SetShown(not not player); entry.name:SetShown(not not player)
    end
end
function V:PaintSummaryResult(row, record)
    local result = ResultForRow(row, record)
    PaintResultRoster(row, result)
    local count, status = #result.top
    if count == 0 or result.drop and result.drop.allPassed then
        status = Result(record, true)
    elseif result.winner and not result.winnerInline then
        status = L["result.winner"]:format(RosterName(result.winner, true))
    end
    row.summaryStatus, row.summaryHasPlayers = status, count > 0
    row.status:SetShown(status ~= nil)
    if status then
        FitSingleLine(row.status, status, row.status:GetWidth())
        GUI:SetTextColorKey(row.status, "color.text.secondary")
    end
    local height = 2 * HISTORY_ROW_PAD + math.max(row.item:GetHeight() + (status and count > 0 and row.status:GetHeight() + 2 or 0),
        count * row.lineHeight)
    if row:GetHeight() ~= height then row:SetHeight(height) end
end
function V:PaintHistoryResult(row, record)
    local result = ResultForRow(row, record)
    local count, unavailable = #result.top, result.unavailable
    row.hasMorePlayers = #result.players > HISTORY_RESULT_LIMIT
    row.hasHistoryDetails = row.hasMorePlayers or (result.missingWinner and not unavailable)
    if not row.hasHistoryDetails and self.hoverHistory and self.hoverAnchor == row then self:CloseHover() end
    PaintResultRoster(row, result)
    local leftHeight = row.item:GetHeight() + 4 + row.stamp:GetHeight()
        + (row.source:IsShown() and row.source:GetHeight() or 0)
    local statusAfter = unavailable and (row.source:IsShown() and row.source or row.stamp) or nil
    if row.statusAfter ~= statusAfter then
        row.statusAfter = statusAfter
        row.status:ClearAllPoints()
        if statusAfter then row.status:SetPoint("TOPLEFT", statusAfter, "BOTTOMLEFT", 0, 0)
        else row.status:SetPoint("TOPLEFT", HISTORY_RESULTS_X, -HISTORY_ROW_PAD) end
    end
    row.status:SetShown(unavailable or count == 0)
    if unavailable then
        FitSingleLine(row.status, L["status.unavailable"], row.metaMaxWidth)
        leftHeight = leftHeight + row.status:GetHeight()
    elseif count == 0 then
        local status = Result(record, true)
        FitSingleLine(row.status, status, HISTORY_LIST_WIDTH - HISTORY_RESULTS_X - HISTORY_ROW_PAD)
    end
    local height = 2 * HISTORY_ROW_PAD + math.max(leftHeight, math.max(count, 1) * row.lineHeight)
    if row:GetHeight() ~= height then row:SetHeight(height) end
end
function V:OpenHistory()
    if API.IsConfirming() then self:YieldToConfirmation(); return false end
    local appearanceOptions
    if not self.history then
        local history = GUI:CreateFrame(UIParent, { name = "YUILootRollHistory", template = "BackdropTemplate", width = HISTORY_WIDTH, height = HISTORY_HEIGHT,
            mouse = true, toplevel = true, movable = true, clamped = true })
        history:Hide()
        history:SetPoint("CENTER")
        if GUI.EnableEscapeClose then GUI:EnableEscapeClose(history)
        elseif UISpecialFrames then table.insert(UISpecialFrames, "YUILootRollHistory") end
        self.history = history
        self.historyTitle = Font(history, 16); self.historyTitle:SetPoint("TOP", 0, -10)
        local close = GUI:CreateCloseButton(history, function() history:Hide() end)
        close:SetPoint("TOPRIGHT", -9, -8)
        local drag = GUI:CreateFrame(history, { width = HISTORY_WIDTH - 48, height = 28, mouse = true })
        drag:SetPoint("TOPLEFT", 4, -2); drag:RegisterForDrag("LeftButton")
        drag:SetScript("OnDragStart", function() history:StartMoving() end)
        drag:SetScript("OnDragStop", function() history:StopMovingOrSizing() end)
        history:SetScript("OnMouseDown", function() history:Raise() end)
        history:SetScript("OnHide", function()
            self:CloseHover()
            self.historyIndex = nil
            history:StopMovingOrSizing()
            for _, row in ipairs(self.historyRows) do CloseItemTooltip(row) end
            local anchor = GUI.DropdownFrame and GUI.DropdownFrame.anchor
            if anchor and (anchor == self.historyFilters.class or anchor == self.historyFilters.quality) then GUI:CloseDropdown(false) end
        end)
        local function Filter(key, width, x)
            local control = GUI.Form:CreateDropdown(history, { width = width, height = 25, value = "all",
                options = HistoryFilterOptions(key),
                set = function()
                    self.page = 1; self:CloseHover()
                    self.historyScroll:SetVerticalScroll(0)
                    self:UpdateHistory(false)
                end })
            control:SetPoint("TOPLEFT", x, -36)
            return control
        end
        self.historyFilters = { class = Filter("class", 178, 8), quality = Filter("quality", 138, 194) }
        local clear = GUI.Form:CreateButton(history, { width = 142, height = 25, text = L["history.clear"],
            onClick = function() self.controller:ConfirmClearHistory() end })
        clear:SetPoint("TOPRIGHT", -8, -36)
        self.historyEmpty = Font(history, 13, nil, true); self.historyEmpty:SetPoint("CENTER", 0, 0)
        self.historyEmpty:SetWidth(HISTORY_WIDTH - 36); self.historyEmpty:SetHeight(54)
        self.historyHeaders = {}
        local tableFrame = Surface(history, HISTORY_WIDTH - 16, HISTORY_LIST_HEIGHT)
        self.historyTable = tableFrame
        tableFrame:SetPoint("TOPLEFT", 8, -HISTORY_TABLE_TOP)
        local scroll = GUI:CreateScrollFrame(tableFrame, { width = HISTORY_LIST_WIDTH, height = HISTORY_LIST_HEIGHT - 2 })
        self.historyScroll, self.historyList = scroll, scroll.child
        scroll:SetPoint("TOPLEFT", 1, -1)
        scroll:HookScript("OnVerticalScroll", function()
            if self.hoverHistory then self:CloseHover() end
        end)
        local function HistoryWheel(_, delta)
            if delta == 0 then return end
            local range = scroll:GetVerticalScrollRange()
            local current = scroll:GetVerticalScroll()
            local nextOffset = math.max(0, math.min(range, current - delta * 60))
            if current ~= nextOffset then
                scroll:SetVerticalScroll(nextOffset)
            else
                self:TurnHistoryPage(delta > 0 and -1 or 1, true)
            end
        end
        local function EnableHistoryWheel(frame)
            frame:EnableMouseWheel(true)
            frame:SetScript("OnMouseWheel", HistoryWheel)
        end
        EnableHistoryWheel(history); EnableHistoryWheel(scroll); EnableHistoryWheel(self.historyList)
        for i = 1, HISTORY_PAGE_SIZE do
            local stripe = i % 2 == 1 and "color.surface.panel" or "color.surface.raised"
            local header = GUI:CreateFrame(self.historyList, { template = "BackdropTemplate", width = HISTORY_LIST_WIDTH,
                surface = "color.surface.raised", border = "color.border.accent", mouse = false })
            header.title = Font(header, 13)
            header.title:SetPoint("LEFT", HISTORY_ROW_PAD, 0)
            header.title:SetWidth(HISTORY_LIST_WIDTH - 2 * HISTORY_ROW_PAD); header.title:SetJustifyH("LEFT")
            self.historyHeaders[i] = header
            local row = self.createItem(self.historyList, true, HISTORY_LIST_WIDTH, stripe)
            row.icon:ClearAllPoints(); row.icon:SetPoint("TOPLEFT", HISTORY_ROW_PAD, -HISTORY_ROW_PAD)
            row.stamp, row.source = Font(row, 12, true), Font(row, 12, true)
            row.stamp:SetPoint("TOPLEFT", row.item, "BOTTOMLEFT", 0, -4)
            row.source:SetPoint("TOPLEFT", row.stamp, "BOTTOMLEFT", 0, 0)
            row.stamp:SetWidth(row.metaMaxWidth); row.stamp:SetJustifyH("LEFT")
            row.source:SetWidth(row.metaMaxWidth); row.source:SetJustifyH("LEFT")
            row.status = Font(row, 13, true)
            row.status:SetPoint("TOPLEFT", HISTORY_RESULTS_X, -HISTORY_ROW_PAD)
            row.status:SetWidth(HISTORY_LIST_WIDTH - HISTORY_RESULTS_X - HISTORY_ROW_PAD)
            row.status:SetJustifyH("LEFT")
            CreateResultRoster(row, HISTORY_RESULTS_X, HISTORY_LIST_WIDTH)
            row.icon:EnableMouse(true)
            row.icon:SetScript("OnEnter", function(icon)
                if self.editing or not row.record then return end
                self:CloseHover()
                API.ShowItemTooltip(icon, nil, row.record.data.link)
            end)
            row.icon:SetScript("OnLeave", function() CloseItemTooltip(row) end)
            EnableHistoryWheel(row)
            EnableHistoryWheel(row.icon)
            row:SetScript("OnEnter", function() self:Hover(row.record, "all", row) end)
            row:SetScript("OnLeave", self.leave)
            self.historyRows[i] = row
        end
        self.historyButtons = {}
        self.historyPage = Font(history, 14)
        self.historyPage:SetSize(64, 26); self.historyPage:SetJustifyH("CENTER")
        self.historyPage:SetPoint("BOTTOM", 0, 7)
        for i, direction in ipairs({ -1, 1 }) do
            local button = GUI.Form:CreateButton(history, { width = 88, height = 26, text = L[direction < 0 and "history.previous" or "history.next"],
                onClick = function() self:TurnHistoryPage(direction) end })
            if direction < 0 then button:SetPoint("RIGHT", self.historyPage, "LEFT", -10, 0)
            else button:SetPoint("LEFT", self.historyPage, "RIGHT", 10, 0) end
            self.historyButtons[i] = button
        end
        appearanceOptions = { heading = self.historyTitle, role = "loot-history", shellHeaderHeight = 32,
            onRefresh = function(_, context)
                if not history:IsShown() then return end
                Appearance:ApplyFont(self.historyPage, context); Appearance:ApplyFont(self.historyEmpty, context)
                Appearance:ApplyFont(clear.text, context)
                for _, button in ipairs(self.historyButtons) do Appearance:ApplyFont(button.text, context) end
                self:ApplyHistoryRowFonts()
                self:RenderHistory()
            end }
    end
    for _, filter in pairs(self.historyFilters) do filter:SetValue("all", true) end
    self.page = 1; self:CloseHover(); self.historyScroll:SetVerticalScroll(0)
    local styleRevision = self.historyStyleRevision
    self.history:Show()
    if appearanceOptions then Appearance:Register(self.history, appearanceOptions)
    elseif self.historyStyleRevision == styleRevision then Appearance:Refresh(self.history) end
    BringToFront(self.history)
    return true
end
function V:RenderHistory()
    self:UpdateHistory(true)
end

local function IndexHistory(list, class, quality)
    local groups, byVisit = {}, {}
    for index = #list, 1, -1 do
        local record = list[index]
        if (class == "all" or HistoryFilterValue(record, "class") == class)
            and (quality == "all" or HistoryFilterValue(record, "quality") == quality) then
            local visit = M.InstanceVisit(record)
            local group = visit and byVisit[visit.key] or nil
            local previous = groups[#groups]
            if not visit and previous and not previous.visit then group = previous end
            if not group then
                group = { visit = visit }
                groups[#groups + 1] = group
                if visit then byVisit[visit.key] = group end
            end
            group[#group + 1] = record
        end
    end
    local entries, entryGroups = {}, {}
    for _, group in ipairs(groups) do
        local visit = group.visit
        group.title = visit and (visit.name .. " · " .. date("%m-%d %H:%M:%S", visit.entered))
            or L["history.ungrouped"]
        for _, record in ipairs(group) do
            local index = #entries + 1
            entries[index], entryGroups[index] = record, group
        end
    end
    return entries, entryGroups
end
local function ShowHistoryFrame(frame, shown)
    if frame:IsShown() ~= shown then frame:SetShown(shown) end
end
local function MoveHistoryFrame(frame, top)
    if frame.historyTop == top then return false end
    frame.historyTop = top
    frame:ClearAllPoints(); frame:SetPoint("TOPLEFT", 0, -top)
    return true
end
function V:PaintHistoryRow(row, record, today, force)
    local timestamp = record.firstSeenAt
    local sameRecord = row.record == record
    local restyle = row.historyStyleRevision ~= self.historyStyleRevision
    if force or restyle or not sameRecord or row.historyTimestamp ~= timestamp then
        row.historyTimestamp = timestamp
        row.historyDate = date("%Y-%m-%d", timestamp)
        FitSingleLine(row.stamp, date("%m-%d %H:%M:%S", timestamp), row.metaMaxWidth)
    end
    local recordedToday = row.historyDate == today
    if restyle or row.historyRecordedToday ~= recordedToday then
        row.historyRecordedToday = recordedToday
        GUI:SetTextColorKey(row.stamp, recordedToday and "color.text.secondary" or "color.text.muted")
    end
    local sourceChanged = row.historySource ~= record.source
    if force or restyle or not sameRecord or sourceChanged then
        row.historySource = record.source
        local source = API.SourceName(record.source)
        ShowHistoryFrame(row.source, source ~= nil)
        GUI:SetTextColorKey(row.source, "color.text.muted")
        FitSingleLine(row.source, source or "", row.metaMaxWidth)
    end
    local result = row.historyResult
    if not force and not restyle and not sourceChanged and sameRecord and result
        and row.historyData == record.data and row.historyItemDetails == record.details and row.historyStatus == record.status
        and row.historyAmbiguous == record.ambiguous and row.historyActive == record.active and row.historyRequest == record.request
        and result.drop == M.DisplayDrop(record) and result.selfState == record.selfState and result.selfRoll == record.selfRoll
        and result.closed == (M.Terminal(record) or record.choiceEndedAt ~= nil) then return false end
    row.historyData, row.historyItemDetails, row.historyStatus = record.data, record.details, record.status
    row.historyAmbiguous, row.historyActive = record.ambiguous, record.active
    row.historyRequest = record.request
    row.historyStyleRevision = self.historyStyleRevision
    if force then row.historyResult = nil end
    self:Paint(row, record, true)
    return true
end
function V:UpdateHistory(force, records, model, preview)
    if not model then model, preview = self.controller:GetDisplayModel() end
    local class, quality = self.historyFilters.class:GetValue(), self.historyFilters.quality:GetValue()
    local revision = model.historyRevision or model.revision
    local index = self.historyIndex
    if force or not index or index.model ~= model or index.revision ~= revision or index.class ~= class or index.quality ~= quality then
        local entries, groups = IndexHistory(records or M.List(model), class, quality)
        index = { model = model, revision = revision, class = class, quality = quality, entries = entries, groups = groups }
        self.historyIndex = index
    end
    local entries, entryGroups = index.entries, index.groups
    local pages = math.max(1, math.ceil(#entries / HISTORY_PAGE_SIZE))
    local page = math.min(self.page, pages)
    if page ~= self.page then self.historyScroll:SetVerticalScroll(0) end
    self.page = page
    Text(self.historyTitle, L[preview and "history.previewTitle" or "history.title"])
    if #entries == 0 then
        Text(self.historyEmpty, L[(class ~= "all" or quality ~= "all") and "history.noMatches" or "history.empty"])
    end
    ShowHistoryFrame(self.historyEmpty, #entries == 0)
    if self.historyDrawnPage ~= page or self.historyPages ~= pages then
        self.historyDrawnPage, self.historyPages = page, pages
        Text(self.historyPage, L["history.page"]:format(page, pages))
        self.historyButtons[1]:SetDisabled(page == 1)
        self.historyButtons[2]:SetDisabled(page == pages)
    end
    local top, previousGroup = 0, nil
    local today = date("%Y-%m-%d", GetServerTime())
    local refreshPopup, movePopup
    for i, row in ipairs(self.historyRows) do
        local entry = (page - 1) * HISTORY_PAGE_SIZE + i
        local header = self.historyHeaders[i]
        local record = entries[entry]
        if record then
            local group = entryGroups[entry]
            if group ~= previousGroup then
                if previousGroup then top = top + HISTORY_GROUP_GAP end
                FitSingleLine(header.title, group.title, header.title:GetWidth())
                local height = header.title:GetHeight() + HISTORY_ROW_PAD
                if header:GetHeight() ~= height then header:SetHeight(height) end
                MoveHistoryFrame(header, top)
                top = top + height
                previousGroup = group
                ShowHistoryFrame(header, true)
            else ShowHistoryFrame(header, false) end
            local changed = self:PaintHistoryRow(row, record, today, force)
            local moved = MoveHistoryFrame(row, top)
            if self.hoverHistory and self.hoverAnchor == row then refreshPopup, movePopup = changed, moved end
            top = top + row:GetHeight()
        else
            ShowHistoryFrame(header, false)
            if row.record then
                if self.hoverHistory and self.hoverAnchor == row then self:CloseHover() end
                CloseItemTooltip(row)
                row.record, row.historyResult, row.hasMorePlayers, row.hasHistoryDetails = nil, nil, nil, nil
            end
            ShowHistoryFrame(row, false)
        end
    end
    if self.historyContentHeight ~= top then
        self.historyContentHeight = top
        GUI:FitScrollContent(self.historyScroll, top)
        self.historyScroll:EnableMouseWheel(true)
    end
    ShowHistoryFrame(self.historyTable, #entries > 0)
    local scale = math.min(1, (UIParent:GetHeight() - 24) / HISTORY_HEIGHT, (UIParent:GetWidth() - 24) / HISTORY_WIDTH)
    local scaleChanged = self.historyScale ~= scale
    if scaleChanged then self.historyScale = scale; self.history:SetScale(scale) end
    if self.hoverHistory and self.popup:IsShown() then
        if refreshPopup then self:RenderPopup() end
        if self.hoverHistory and (movePopup or scaleChanged) then self:PositionPopup() end
    end
end
local function ClaimPulse(view, record, now)
    view.pulsed[record] = true
    local simultaneous = false
    for deadline in pairs(view.pulseDeadlines) do
        if now >= deadline + PULSE_DEADLINE_WINDOW then
            view.pulseDeadlines[deadline] = nil
        elseif math.abs(record.deadline - deadline) <= PULSE_DEADLINE_WINDOW then
            simultaneous = true
        end
    end
    if simultaneous then return false end
    view.pulseDeadlines[record.deadline] = true
    return true
end
function V:Tick()
    if #self.rows == 0 then return end
    local now = GetTime()
    local canPulse = not self.editing and not self.displayPreview
    local pulse, earliest, shortest = 0, nil, math.huge
    if self.pulseRow then
        local progress = (now - self.pulseStarted) / self.pulseDuration
        if progress < 1 then
            local envelope = 4 * progress * (1 - progress)
            pulse = PULSE_TINT * envelope * envelope
        else
            self.pulseRow = nil
        end
    end
    for _, row in ipairs(self.rows) do
        local r = row.record
        if r and r.active then
            local value = Remaining(r, now)
            row.track:SetValue(value)
            Text(row.timerText, TimerText(value))
            if r.selfState == 4 and value < URGENCY_SECONDS then
                local progress = math.min(1, (URGENCY_SECONDS - value) / (URGENCY_SECONDS - PULSE_SECONDS))
                local tint = URGENCY_TINT * progress * progress * (3 - 2 * progress)
                SetUrgency(row, tint + (row == self.pulseRow and pulse or 0))
                -- 先比较真实剩余时间，已提示的最早条目仍占这个位置，避免同批逐行补闪。
                if canPulse and not r.preview and value > 0 and value <= PULSE_SECONDS and value < shortest then
                    earliest, shortest = row, value
                end
            else
                SetUrgency(row, 0)
            end
        end
    end
    if earliest and not self.pulseRow and not self.pulsed[earliest.record] and ClaimPulse(self, earliest.record, now) then
        self.pulseRow, self.pulseStarted, self.pulseDuration = earliest, now, math.min(shortest, PULSE_DURATION)
    end
end
function V:CloseHover()
    if self.hoverKind == "summary" then
        self.summaryCanScrollDown = nil
        for _, row in ipairs(self.summaryRows) do row.record, row.historyResult = nil, nil end
    end
    self.cancelClose(); self.popup:Hide()
    self.hoverRecord, self.hoverKind, self.hoverAction, self.hoverHistory, self.hoverAnchor = nil, nil, nil, nil, nil
    self.rosterLayoutSource, self.rosterWidth = nil, nil
end
function V:YieldToConfirmation(record)
    self:CloseHover()
    local row = self.rowByRecord[record]
    if row then CloseItemTooltip(row) end
    -- The native StaticPopup is DIALOG; our foreground history can cover it.
    if self.history and self.history:IsShown() then self.history:Hide() end
end
function V:Hide()
    self:ResetCompletion()
    self:PaintFooterLabel(0, 0)
    self.footer:Hide()
    self:SetEditing(false)
    self:StopMotion(true)
    self:CloseHover(); self.hud:Hide(); if self.history then self.history:Hide() end
end
