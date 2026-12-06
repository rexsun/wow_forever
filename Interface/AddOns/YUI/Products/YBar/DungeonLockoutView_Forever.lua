local YUI = _G.YUI
if not YUI.IsForever then return end

local YBar, GUI = YUI.YBar, YUI.GUI2
local Info, Model = YBar.InfoModule, YBar.DungeonLockoutModel
local Module = YBar:GetModule("DungeonLockout")
local L, LC = YUI.Locale:Get("YBar"), YUI.Locale:Get("Core")
local System, Security = YUI.API.System, YUI.API.Security
local ROWS, ROW_HEIGHT = 7, 25
local RECORD_FONT = "font.size.md"
local WIDTH, INSET = 388, 14
local CONTENT_WIDTH = WIDTH - INSET * 2
local TRANSPARENT_WINDOW_ALPHA, TRANSPARENT_SUMMARY_ALPHA = 0.30, 0.22
local COLUMNS = {
    { key = "dungeon", x = 0, width = 110, field = "name" },
    { key = "event_time", x = 116, width = 42, field = "at" },
    { key = "ready", x = 166, width = 64, field = "ready" },
    { key = "reason", x = 238, width = CONTENT_WIDTH - 238, field = "reason" },
}
local REASON_COLORS = {
    entry = "color.state.success",
    reset = "color.text.rewardHeading",
    reset_success = "color.interaction.text",
    confirmed = "color.state.info",
    manual = "color.badge.pink",
    review = "color.state.warning",
    denial = "color.state.error",
    exit = "color.text.muted",
    ghost = "color.text.muted",
    reentry = "color.text.muted",
}
local FRAME_NAME = "YUIDungeonLockoutDetails"
local CONFIRMATION_WIDTH, CONFIRMATION_TIMEOUT = 290, 60
local CONFIRMATION_PROGRESS_WIDTH = CONFIRMATION_WIDTH - 2

local function Text(parent, text, x, y, width, token, font, align)
    local label = GUI:CreateText(parent, text, font or "font.size.sm", token or "color.text.primary", align or "LEFT")
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetWordWrap(false)
    return label
end

local function Button(parent, text, width, click, tone)
    return GUI.Form:CreateButton(parent, { text = text, width = width, height = 24,
        tone = tone or "default", onClick = click })
end

local function Shown(frame, value)
    frame:SetShown(not not value)
end

local function PaintDetailsBackdrop(panel)
    local r, g, b, a = GUI:GetColor(panel.gui2Surface)
    panel:SetBackdropColor(r, g, b, a * (panel.lockoutBackdropOpacity or 1))
end

local function TrackDetailsBackdrop(panel)
    local refresh = panel.RefreshTheme
    function panel:RefreshTheme()
        refresh(self)
        if self.lockoutBackdropOpacity then PaintDetailsBackdrop(self) end
    end
end

local function RefreshDetailsChrome(popup)
    local show = not popup.transparent or popup.dragging == true or popup:IsMouseOver()
    popup.chrome:SetShown(show)
    popup.header:SetShown(show)
    popup.footer:SetShown(show)
end

local function StyleDetailsText(text, transparent)
    local font, size, flags = text:GetFont()
    if not font or not size then return end
    if transparent then
        local x, y = text:GetShadowOffset()
        local r, g, b, a = text:GetShadowColor()
        text.lockoutNormalFont = {
            flags = flags or "", r = r, g = g, b = b, a = a, x = x, y = y,
        }
        text:SetFont(font, size, "OUTLINE")
        text:SetShadowColor(0, 0, 0, 1)
        text:SetShadowOffset(1, -1)
    elseif text.lockoutNormalFont then
        local original = text.lockoutNormalFont
        text:SetFont(font, size, original.flags)
        text:SetShadowColor(original.r, original.g, original.b, original.a)
        text:SetShadowOffset(original.x, original.y)
        text.lockoutNormalFont = nil
    end
end

function Module:ApplyDetailsAppearance()
    local popup = self.details
    if not popup then return end
    local transparent = Info.DB(self).transparentDetails == true
    if (popup.transparent == true) == transparent then return end
    popup.transparent = transparent
    popup.chrome.lockoutBackdropOpacity = transparent and TRANSPARENT_WINDOW_ALPHA or nil
    popup.summaryCard.lockoutBackdropOpacity = transparent and TRANSPARENT_SUMMARY_ALPHA or nil
    popup.transparentButton:SetSelected(transparent)
    PaintDetailsBackdrop(popup.chrome)
    PaintDetailsBackdrop(popup.summaryCard)
    for _, text in ipairs(popup.detailTexts) do StyleDetailsText(text, transparent) end
    if not transparent and popup.hoverTimer then
        popup.hoverTimer:Cancel()
        popup.hoverTimer = nil
    end
    RefreshDetailsChrome(popup)
end

function Module:SetDetailsTransparent(enabled)
    Info.DB(self).transparentDetails = enabled == true
    self:ApplyDetailsAppearance()
end

local function SaveDetailsConfig(module, key, value)
    local bridge = YBar.LayoutDesigner
    local session = bridge and (bridge.session or bridge.settingsSession)
    local function Save() Info.DB(module)[key] = value end
    if session and module.instanceContext then return session:Edit(Save, module.instanceContext.id) end
    Save()
    return true
end

function Module:CloseDetails()
    if self.details then self.details:Hide() end
end

function Module:ConfirmClearHistory(button)
    local settings = YUI.Settings
    if not (settings and settings.ShowConfirmPopup) then return end
    self:CloseVisitConfirmation()
    settings:ShowConfirmPopup(L["lockout.clear.warning"], function() self:ClearHistory(true) end, {
        titleText = L["lockout.clear.action"], acceptText = L["lockout.clear.accept"], acceptTone = "danger",
        owner = self, ownerFrame = button, dismissWithOwner = true, frameStrata = "TOOLTIP",
    })
end

function Module:CloseClearHistoryConfirmation()
    local settings = YUI.Settings
    if settings and settings.HideConfirmPopup then settings:HideConfirmPopup(self) end
end

local function AnchorSavedPosition(popup, x, y)
    local margin = 6
    local maxX = math.max(margin, UIParent:GetWidth() - popup:GetWidth() - margin)
    local maxY = math.max(margin, UIParent:GetHeight() - popup:GetHeight() - margin)
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", UIParent, "TOPLEFT", math.max(margin, math.min(x, maxX)),
        -math.max(margin, math.min(y, maxY)))
end

local function AnchorToBarItem(popup, frame)
    popup:ClearAllPoints()
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local left = frame:GetLeft()
    local _, centerY = frame:GetCenter()
    local side = left and left * scale + popup:GetWidth() > UIParent:GetWidth() and "RIGHT" or "LEFT"
    if (centerY or 0) * scale > UIParent:GetHeight() / 2 then
        popup:SetPoint("TOP" .. side, frame, "BOTTOM" .. side, 0, -6)
    else
        popup:SetPoint("BOTTOM" .. side, frame, "TOP" .. side, 0, 6)
    end
end

function Module:CloseVisitConfirmation(visit)
    local suspended = self.suspendedConfirmation
    if suspended and (not visit or suspended.visit == visit) then self.suspendedConfirmation = nil end
    local popup = self.confirmation
    if popup and (not visit or popup.visit == visit) then popup:Hide() end
end

function Module:SuspendVisitConfirmation()
    local popup = self.confirmation
    if not popup or not popup.visit then return end
    self.suspendedConfirmation = { visit = popup.visit, previousVisit = self.visit, deadline = popup.deadline }
    popup:Hide()
end

function Module:EnsureVisitConfirmation()
    if self.confirmation then return self.confirmation end
    local popup = GUI:CreatePanel(UIParent, { width = CONFIRMATION_WIDTH, height = 94,
        surface = "color.surface.popup", border = "color.popup.border", shadow = true })
    self.confirmation = popup
    -- The pinned experience details also use the tooltip strata.
    popup:SetFrameStrata("TOOLTIP")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup:Hide()
    popup:SetScript("OnHide", function()
        popup.visit, popup.deadline = nil, nil
        self:CancelTimer("confirmationTimer")
        if popup.progressAnimation then
            popup.progressAnimation:Stop()
            popup.progressAnimation = nil
        end
        if GameTooltip and GameTooltip:GetOwner() == popup.close then YUI.HideGameTooltip() end
    end)
    local badgeSize = 30
    local badge = GUI:CreateFrame(popup, { width = badgeSize, height = badgeSize })
    badge:SetPoint("TOPLEFT", INSET + 1, -14)
    GUI:SetIconCircleBackdrop(badge, badgeSize, true)
    local dungeonIcon = GUI:CreateIcon(badge, { atlas = "dungeon", size = 28 })
    dungeonIcon:SetPoint("CENTER")
    local textX = INSET + 42
    local textWidth = CONFIRMATION_WIDTH - textX - 38
    Text(popup, L["lockout.confirm_visit.question"], textX, -12, textWidth, "color.text.primary", "font.size.lg")
    popup.dungeonName = Text(popup, "", textX, -32, textWidth, "color.text.secondary", "font.size.md")
    popup.close = GUI:CreateBareMicroIconButton(popup, {
        size = 24, iconName = "x", microIconSize = 12, colorKey = "color.text.secondary", tooltip = L["lockout.close"],
        onClick = function() self:CloseVisitConfirmation() end,
    })
    popup.close:SetPoint("TOPRIGHT", -10, -8)
    popup.confirm = Button(popup, L["lockout.confirm"], 108, function()
        if popup.visit then self:Confirm(popup.visit) end
    end)
    GUI.Form:StyleDialogPrimary(popup.confirm)
    popup.confirm:SetHeight(27)
    popup.confirm:SetPoint("BOTTOMRIGHT", -INSET, 11)
    popup.same = Button(popup, L["lockout.confirm_visit.same"], 119, function()
        local visit = popup.visit
        if not visit then return end
        self:CloseVisitConfirmation(visit)
        self:KeepPreviousVisit(visit)
    end)
    popup.same.gui2SurfaceToken = "color.surface.popup"
    popup.same.gui2BorderToken = "color.surface.popup"
    popup.same.gui2TextColorKey = "color.text.secondary"
    popup.same:RefreshTheme()
    popup.same:SetHeight(27)
    popup.same:SetPoint("RIGHT", popup.confirm, "LEFT", -6, 0)
    if YUI.Animation and YUI.Animation.Tween then
        local track = GUI:CreateTexture(popup, {
            paint = "color.control.hover", layer = "ARTWORK", width = CONFIRMATION_PROGRESS_WIDTH, height = 3,
        })
        track:SetPoint("BOTTOMLEFT", 1, 1)
        popup.progress = GUI:CreateTexture(popup, {
            paint = "color.accent.primary", layer = "OVERLAY", width = CONFIRMATION_PROGRESS_WIDTH, height = 3,
        })
        popup.progress:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT")
    end
    return popup
end

function Module:ShowVisitConfirmation(visit, deadline)
    local frame = self.frame
    if not frame or not frame:IsVisible() or frame:GetAlpha() <= 0 or Info.DB(self).confirmVisits == false then return end
    local confirm = YUI.Settings and YUI.Settings.ConfirmFrame
    if confirm and confirm.confirmOwner == self and confirm:IsShown() then return end
    local now = System.GetTime() or time()
    local remaining = deadline and deadline - now or CONFIRMATION_TIMEOUT
    if remaining <= 0 then return end
    local popup = self:EnsureVisitConfirmation()
    if popup.visit == visit then return end
    self:CloseVisitConfirmation()
    popup.visit, popup.deadline = visit, deadline or now + CONFIRMATION_TIMEOUT
    popup.dungeonName:SetText(visit.name)
    self:OnLeave()
    AnchorToBarItem(popup, frame)
    popup:Show()
    popup:Raise()
    local progress = popup.progress
    if progress then
        local width = CONFIRMATION_PROGRESS_WIDTH * remaining / CONFIRMATION_TIMEOUT
        progress:SetWidth(math.max(0.01, math.ceil(width)))
        popup.progressAnimation = YUI.Animation:Tween({
            owner = popup, target = progress, key = "lockout-confirmation-progress",
            from = width, to = 0, duration = remaining, easing = "linear",
            onUpdate = function(width)
                width = math.max(0.01, math.ceil(width))
                if progress:GetWidth() ~= width then progress:SetWidth(width) end
            end,
        })
    end
    local timer
    timer = C_Timer.NewTimer(remaining, function()
        if self.confirmationTimer ~= timer then return end
        self.confirmationTimer = nil
        self:CloseVisitConfirmation(visit)
    end)
    self.confirmationTimer = timer
end

function Module:FinishDetailsDrag(save)
    local popup = self.details
    if not popup.dragging then return end
    popup.dragging = nil
    popup:StopMovingOrSizing()
    popup:SetUserPlaced(false)
    if not save then return end
    local left, top = Security.SafeNumber(popup:GetLeft()), Security.SafeNumber(popup:GetTop())
    local rootLeft, rootTop = UIParent:GetLeft(), UIParent:GetTop()
    if left and top and rootLeft and rootTop then
        local scale = popup:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local x, y = left * scale - rootLeft, rootTop - top * scale
        if SaveDetailsConfig(self, "detailsPosition", { x = x, y = y }) then AnchorSavedPosition(popup, x, y) end
    end
    RefreshDetailsChrome(popup)
end

function Module:EnsureDetails()
    if self.details then return self.details end
    local popup = GUI:CreateFrame(UIParent, { name = FRAME_NAME, width = WIDTH, height = 300 })
    self.details = popup
    popup.detailTexts = {}
    local function TrackText(text)
        if text then popup.detailTexts[#popup.detailTexts + 1] = text end
        return text
    end
    local function DetailText(...)
        return TrackText(Text(...))
    end
    popup:SetFrameStrata("DIALOG")
    popup:SetClampedToScreen(true)
    popup:SetMovable(true)
    popup:EnableMouse(true)
    popup:Hide()
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = FRAME_NAME end
    popup:SetScript("OnHide", function()
        if popup.hoverTimer then
            popup.hoverTimer:Cancel()
            popup.hoverTimer = nil
        end
        self:FinishDetailsDrag(false)
        for _, row in ipairs(popup.rows) do row.record = nil end
        YUI.Event:OffOwner(popup)
    end)
    popup:SetScript("OnShow", function()
        RefreshDetailsChrome(popup)
        popup:UpdateAnnounce()
        YUI.Event:On("GROUP_ROSTER_UPDATE", "UpdateAnnounce", popup)
    end)

    local chrome = GUI:CreatePanel(popup, {
        surface = "color.surface.popup", border = "color.popup.border", shadow = true,
    })
    chrome:SetAllPoints(popup)
    chrome:SetFrameLevel(math.max(0, popup:GetFrameLevel() - 1))
    chrome:EnableMouse(false)
    popup.chrome = chrome
    TrackDetailsBackdrop(chrome)
    local header = GUI:CreateFrame(popup, { height = 38, mouse = true })
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if popup.dragging then return end
        popup:StartMoving()
        popup.dragging = true
        RefreshDetailsChrome(popup)
    end)
    header:SetScript("OnDragStop", function() self:FinishDetailsDrag(true) end)
    popup.header = header
    DetailText(header, L["ybar.module.dungeon_lockout"], INSET, -9, WIDTH - 140, "color.text.primary", "font.size.lg")
    popup.close = GUI.Form:CreateIconButton(header, {
        size = 24, icon = GUI:GetSettingsIcon("x"), tooltip = L["lockout.close"],
        onClick = function() self:CloseDetails() end,
    })
    popup.close:SetPoint("TOPRIGHT", -10, -7)
    popup.transparentButton = Button(header, L["lockout.transparent"], 75, function()
        if SaveDetailsConfig(self, "transparentDetails", not popup.transparent) then self:ApplyDetailsAppearance() end
    end)
    popup.transparentButton:SetPoint("RIGHT", popup.close, "LEFT", -7, 0)
    TrackText(popup.transparentButton.text)

    local summary = GUI:CreatePanel(popup, { width = CONTENT_WIDTH, height = 57,
        surface = "color.surface.raised", border = "color.border.subtle" })
    popup.summaryCard = summary
    TrackDetailsBackdrop(summary)
    summary:SetPoint("TOPLEFT", INSET, -42)
    local statusX = 156
    local statusWidth = CONTENT_WIDTH - statusX - 11
    DetailText(summary, L["lockout.details.used"], 11, -8, 132, "color.text.secondary")
    popup.usage = TrackText(GUI:CreateText(summary, "", "font.size.title", "color.text.primary", "LEFT"))
    popup.usage:SetPoint("TOPLEFT", 11, -25)
    local estimateHint = TrackText(GUI:CreateText(summary, L["lockout.details.estimate_hint"], "font.size.sm",
        "color.state.warning", "LEFT"))
    estimateHint:SetPoint("LEFT", popup.usage, "RIGHT", 8, 0)
    popup.status = DetailText(summary, "", statusX, -10, statusWidth, "color.text.primary", "font.size.md", "RIGHT")
    popup.estimate = DetailText(summary, "", statusX, -32, statusWidth, "color.text.secondary", nil, "RIGHT")
    local retry = GUI:CreateFrame(summary, { width = statusWidth, height = 24 })
    retry:SetPoint("TOPRIGHT", -11, -29)
    popup.retry = retry
    popup.retryTime = TrackText(GUI:CreateText(retry, "", "font.size.title", "color.text.rewardHeading"))
    local prefix, suffix = L["lockout.details.ready"]:match("^(.-)%s*%%s%s*(.*)$")
    if suffix and suffix ~= "" then
        local label = TrackText(GUI:CreateText(retry, suffix, "font.size.sm", "color.text.secondary"))
        label:SetPoint("RIGHT")
        popup.retryTime:SetPoint("RIGHT", label, "LEFT", -4, 0)
    else
        popup.retryTime:SetPoint("RIGHT")
    end
    if prefix and prefix ~= "" then
        local label = TrackText(GUI:CreateText(retry, prefix, "font.size.sm", "color.text.secondary"))
        label:SetPoint("RIGHT", popup.retryTime, "LEFT", -4, 0)
    end

    popup.tabs = GUI.Form:CreateUnderlineTabs(popup, {
        width = CONTENT_WIDTH, height = 28, itemPaddingX = 9, gap = 9,
        items = {
            { value = "current", text = L["lockout.current"] },
            { value = "history", text = L["lockout.history"] },
        },
        value = "current",
        onChange = function(_, value)
            popup.history, popup.page = value == "history", 1
            self:RefreshDetails(System.GetServerTime() or time())
        end,
    })
    for _, tab in ipairs(popup.tabs.buttons) do TrackText(tab.text) end
    popup.tabs:SetPoint("TOPLEFT", INSET, -106)
    local tabRule = GUI:CreateDivider(popup, { width = CONTENT_WIDTH, height = 1 })
    tabRule:SetPoint("TOPLEFT", INSET, -136)

    popup.empty = DetailText(popup, "", INSET, -154, CONTENT_WIDTH, "color.text.secondary", nil, "CENTER")
    popup.headers = {}
    for index, column in ipairs(COLUMNS) do
        popup.headers[index] = DetailText(popup, L["lockout.column." .. column.key], INSET + column.x, -143,
            column.width, "color.text.secondary", RECORD_FONT)
    end
    popup.rows = {}
    local reasonColumn = COLUMNS[4]
    for index = 1, ROWS do
        local row = GUI:CreateFrame(popup, { width = CONTENT_WIDTH, height = ROW_HEIGHT })
        row:SetPoint("TOPLEFT", INSET, -163 - (index - 1) * ROW_HEIGHT)
        for _, column in ipairs(COLUMNS) do
            row[column.field] = DetailText(row, "", column.x, -5, column.width, nil, RECORD_FONT)
        end
        row.confirm = Button(row, L["lockout.confirm"], reasonColumn.width, function() self:Confirm(row.record) end, "accent")
        TrackText(row.confirm.text)
        row.confirm:SetPoint("TOPLEFT", reasonColumn.x, 1)
        popup.rows[index] = row
    end

    local footer = GUI:CreateFrame(popup, { height = 46 })
    footer:SetPoint("BOTTOMLEFT")
    footer:SetPoint("BOTTOMRIGHT")
    popup.footer = footer
    local rule = GUI:CreateDivider(footer, { width = CONTENT_WIDTH, height = 1 })
    rule:SetPoint("TOPLEFT", INSET, 0)
    popup.add = Button(footer, L["lockout.add"], 100, function() self:ManualAdd() end, "accent")
    popup.add:SetPoint("BOTTOMLEFT", INSET, 11)
    popup.undo = Button(footer, L["lockout.undo"], 120, function() self:Undo() end)
    popup.undo:SetPoint("LEFT", popup.add, "RIGHT", 6, 0)
    local announce = Button(footer, L["lockout.announce"], 100, function() self:Announce() end)
    announce:SetPoint("BOTTOMRIGHT", -INSET, 11)
    popup.announce = announce
    popup.UpdateAnnounce = function() announce:SetDisabled(not self:CanAnnounce()) end
    TrackText(popup.add.text)
    TrackText(popup.undo.text)
    TrackText(announce.text)

    local pages = function(offset)
        popup.page = popup.page + offset
        self:RefreshDetails(System.GetServerTime() or time())
    end
    popup.next = Button(popup, "›", 27, function() pages(1) end)
    popup.next:SetPoint("TOPRIGHT", -INSET, -107)
    popup.pageText = TrackText(GUI:CreateText(popup, "", "font.size.sm", "color.text.secondary", "CENTER"))
    popup.pageText:SetWidth(55)
    popup.pageText:SetPoint("RIGHT", popup.next, "LEFT", -6, 0)
    popup.previous = Button(popup, "‹", 27, function() pages(-1) end)
    popup.previous:SetPoint("RIGHT", popup.pageText, "LEFT", -6, 0)
    TrackText(popup.next.text)
    TrackText(popup.previous.text)

    local function UpdateHover()
        popup.hoverTimer = nil
        if popup:IsShown() then RefreshDetailsChrome(popup) end
    end
    local function QueueHover()
        if popup.transparent and popup:IsShown() and not popup.hoverTimer then
            popup.hoverTimer = C_Timer.NewTimer(0, UpdateHover)
        end
    end
    local function TrackHover(widget)
        widget:HookScript("OnEnter", QueueHover)
        widget:HookScript("OnLeave", QueueHover)
    end
    for _, widget in ipairs({ popup, header, popup.close, popup.transparentButton, popup.add,
        popup.undo, announce, popup.previous, popup.next }) do TrackHover(widget) end
    for _, tab in ipairs(popup.tabs.buttons) do TrackHover(tab) end
    for _, row in ipairs(popup.rows) do TrackHover(row.confirm) end
    return popup
end

function Module:RefreshDetails(now)
    local popup = self.details
    local used = self.used or 0
    local text = L["lockout.details.available"]:format(math.max(0, Model.Limit - used))
    local tone = used == 0 and "color.state.success" or "color.state.warning"
    if self.state == "denied" or self.state == "unknown" then
        text, tone = L["lockout.notice.denial"], "color.state.error"
    elseif self.state == "full" then
        text, tone = L["lockout.notice.full"], "color.badge.orange"
    elseif self.state == "retry" then
        text = L["lockout.notice.recovered"]
    elseif self.recounting then
        text, tone = L["lockout.recounting"], "color.text.secondary"
    end
    popup.usage:SetText(("%d/%d"):format(used, Model.Limit))
    popup.status:SetText(text)
    GUI:SetTextColorKey(popup.usage, tone)
    GUI:SetTextColorKey(popup.status, tone)
    Shown(popup.retry, self.deadline ~= nil)
    popup.retryTime:SetText(self.deadline and date("%H:%M", self.deadline) or "")
    popup.estimate:SetText(self.state == "unknown" and L["lockout.bar.unknown"] or "")
    popup.add:SetDisabled(not self.character or used >= Model.Limit)
    popup.undo:SetDisabled(used == 0)

    local records, count = self.store.records, 0
    local first = (popup.page - 1) * ROWS + 1
    for index = #records, 1, -1 do
        local record = records[index]
        local active = Model.IsActive(record, now)
        local pending = Model.CanConfirm(record, now)
        if not record.void and (popup.history or active or pending) then
            count = count + 1
            local row = popup.rows[count - first + 1]
            if row then
                row.record = record
                row.name:SetText(record.name or "—")
                row.at:SetText(date("%H:%M", record.at))
                row.ready:SetText(active and date("%H:%M", record.base + Model.Window) or "—")
                local reason = record.reason or record.source
                row.reason:SetText(L["lockout.reason." .. reason])
                GUI:SetTextColorKey(row.reason, REASON_COLORS[reason] or "color.text.secondary")
                Shown(row.confirm, pending)
                Shown(row.reason, not pending)
                row:Show()
            end
        end
    end
    if first > count and popup.page > 1 then
        popup.page = math.max(1, math.ceil(count / ROWS))
        self:RefreshDetails(now)
        return
    end
    for index = math.max(1, count - first + 2), ROWS do
        local row = popup.rows[index]
        row.record = nil
        row:Hide()
    end
    popup.empty:SetText(L[popup.history and "lockout.empty" or "lockout.empty_current"])
    Shown(popup.empty, count == 0)
    for _, header in ipairs(popup.headers) do Shown(header, count > 0) end
    local pages = math.max(1, math.ceil(count / ROWS))
    local paged = pages > 1
    Shown(popup.previous, paged)
    Shown(popup.pageText, paged)
    Shown(popup.next, paged)
    popup.previous:SetDisabled(popup.page == 1)
    popup.next:SetDisabled(popup.page >= pages)
    if paged then popup.pageText:SetText(("%d/%d"):format(popup.page, pages)) end
    popup:SetHeight(count == 0 and 219 or 218 + math.min(ROWS, count - first + 1) * ROW_HEIGHT)
end

function Module:OnClick(frame, button)
    if button ~= "LeftButton" or not self.active then return end
    local popup = self:EnsureDetails()
    if popup:IsShown() then self:CloseDetails(); return end
    self:CloseVisitConfirmation()
    self:OnLeave()
    self:ApplyDetailsAppearance()
    popup.history, popup.page = false, 1
    popup.tabs:SetValue("current", true)
    self:RefreshDetails(System.GetServerTime() or time())
    local position = Info.DB(self).detailsPosition
    local x = type(position) == "table" and Security.SafeNumber(position.x)
    local y = type(position) == "table" and Security.SafeNumber(position.y)
    if x and y and x == x and y == y then
        AnchorSavedPosition(popup, x, y)
    else
        AnchorToBarItem(popup, frame)
    end
    popup:Show()
end

function Module:OnEnter(frame)
    if not self.active or (self.details and self.details:IsShown()) then return end
    self.hovered = true
    local anchor = YUI.F:GetTooltipAnchor(frame)
    GameTooltip:SetOwner(frame, anchor, 0, anchor == "ANCHOR_BOTTOM" and -20 or 20)
    GameTooltip:ClearLines()
    GameTooltip:AddLine(L["ybar.module.dungeon_lockout"], 1, 0.82, 0)
    GameTooltip:AddLine(" ")
    local label, value
    if self.deadline then
        label = L["lockout.column.ready"]
        value = date("%H:%M", self.deadline)
    elseif self.state == "unknown" or self.state == "retry" then
        label, value = L["lockout.tooltip.status"], L["lockout.bar." .. self.state]
    elseif self.recounting then
        label = L["lockout.details.used"]
        value = ("%d/%d"):format(self.used or 0, Model.Limit)
    else
        label = L["lockout.tooltip.remaining"]
        value = L["lockout.tooltip.uses"]:format(Model.Limit - math.min(self.used or 0, Model.Limit))
    end
    GameTooltip:AddDoubleLine(label, value, 1, 1, 1, 1, 0.82, 0)
    local warningRed, warningGreen, warningBlue = GUI:GetColor("color.state.warning")
    GameTooltip:AddLine(L[self.recounting and "lockout.tooltip.recounting" or "lockout.tooltip.estimate_warning"],
        warningRed, warningGreen, warningBlue, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(("|cffffffff%s: |r|cffffd100%s|r"):format(LC["common.left_click"], L["lockout.details"]))
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(("|cff808080%s: %s|r"):format(LC["common.alt_left_click"], LC["common.open_settings"]))
    GameTooltip:Show()
end

function Module:OnLeave()
    self.hovered = nil
    if GameTooltip and GameTooltip:GetOwner() == self.frame then YUI.HideGameTooltip() end
end

local noticeColors = {
    denial = "color.state.error",
    full = "color.badge.orange",
    recovered = "color.state.success",
}

local function ColorNoticeText(text, color)
    local r, g, b = GUI:GetColor(color)
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255 + 0.5),
        math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), text)
end

function Module:ClearNotices()
    local output = self.noticeOutput
    self.noticeOutput = nil
    if output and output.ClearOwner then output:ClearOwner(self) end
end

function Module:Notify(reason, now)
    local color = noticeColors[reason]
    if not color or not self.active or not self.frame:IsVisible() then return end
    local db = Info.DB(self)
    if db[reason] == false then return end
    local output = YUI.InfoOutput
    if output and output.Push then
        local text = ColorNoticeText(L["lockout.notice." .. reason], color)
        local detail
        if reason ~= "recovered" and self.deadline and self.deadline > now then
            local timeText = ColorNoticeText(date("%H:%M", self.deadline), "color.text.rewardHeading")
            detail = L["lockout.details.ready"]:format(timeText)
        elseif reason == "denial" then
            detail = L["lockout.notice.recovery_unknown"]
        end
        if detail then text = L["lockout.notice.with_detail"]:format(text, detail) end
        if output:Push(self, text, { priority = reason == "denial" and "important" or "normal" }) then
            self.noticeOutput = output
        end
    end
    if reason == "denial" and db.sound ~= false and SOUNDKIT and SOUNDKIT.RAID_WARNING and PlaySound then
        PlaySound(SOUNDKIT.RAID_WARNING)
    end
end
