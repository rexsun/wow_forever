local YUI = _G.YUI
local YChat = YUI and YUI.YChat
if not YChat or (YUI.IsForever or YUI.IsRetail) ~= true then return end

local Adapter = YChat.Adapter
local GUI2 = YUI.GUI2 or YUI.GUI
local System = YUI.API and YUI.API.System
local Ads = YChat.TradeAds
if not Adapter then return end

local CopyViewer = {}
YChat.CopyViewer = CopyViewer

local L = YUI.Locale and YUI.Locale:Get("YChat") or {}
local concat = table.concat
local floor = math.floor
local huge = math.huge
local format = string.format
local gsub = string.gsub
local pairs = pairs
local type = type
local buttonFrames = setmetatable({}, { __mode = "k" })
local scrollButtonFrames = setmetatable({}, { __mode = "k" })
local filterButtons = setmetatable({}, { __mode = "k" })
local buttonOwners = setmetatable({}, { __mode = "k" })
local exportLines = {}

CopyViewer.enabled = false
CopyViewer.popup = nil
CopyViewer.clearingPopup = false
CopyViewer.lastReason = "not-started"

local function T(key, fallback)
    local value = L[key]
    if value == nil or value == key then return fallback end
    return value
end

local function ClearExportBuffer()
    for index = #exportLines, 1, -1 do exportLines[index] = nil end
end

local function SanitizeMessage(text, red, green, blue)
    if type(text) ~= "string" or text:find("|K", 1, true) ~= nil then return nil end
    text = gsub(text, "|T.-|t", "")
    text = gsub(text, "|A.-|a", "")
    if red == nil and green == nil and blue == nil then return text end
    return format(
        "|cff%02x%02x%02x%s|r",
        floor((red * 255) + 0.5),
        floor((green * 255) + 0.5),
        floor((blue * 255) + 0.5),
        text
    )
end

function CopyViewer:PrepareExportText(text, red, green, blue)
    return SanitizeMessage(text, red, green, blue)
end

local function FailureText(reason)
    return format(
        T(
            "copy.unavailable",
            "当前聊天记录暂时无法安全读取（%s）。请稍后重试。"
        ),
        type(reason) == "string" and reason or "unknown"
    )
end

local function CopyScrollMouseDown(scroll)
    local popup = CopyViewer.popup
    if popup and popup.scroll == scroll then popup.edit:SetFocus() end
end

local CopyScrollVerticalChanged

local function SyncCopyViewport(scroll, width, height, force)
    local popup = CopyViewer.popup
    if not popup or popup.scroll ~= scroll then return false end
    if type(width) ~= "number" or width < 1 then width = scroll:GetWidth() or 1 end
    if type(height) ~= "number" or height < 1 then height = scroll:GetHeight() or 1 end
    if width < 1 then width = 1 end
    if height < 1 then height = 1 end
    if not force
        and popup.viewportWidth == width
        and popup.viewportHeight == height
    then
        return true
    end
    popup.viewportWidth = width
    popup.viewportHeight = height

    local edit = popup.edit
    edit:SetSize(width, height)
    if type(scroll.UpdateScrollChildRect) == "function" then
        pcall(scroll.UpdateScrollChildRect, scroll)
    end
    CopyScrollVerticalChanged(scroll, scroll:GetVerticalScroll() or 0)
    return true
end

local function CopyScrollSizeChanged(scroll, width, height)
    SyncCopyViewport(scroll, width, height)
end

CopyScrollVerticalChanged = function(scroll, offset)
    local popup = CopyViewer.popup
    if not popup or popup.scroll ~= scroll then return end
    local edit = popup.edit
    local editHeight = edit:GetHeight() or 0
    local viewportHeight = scroll:GetHeight() or 0
    offset = type(offset) == "number" and offset or 0
    edit:SetHitRectInsets(0, 0, offset, editHeight - offset - viewportHeight)
end

local function CopyTextChanged(_, userInput)
    if userInput then return end
    local popup = CopyViewer.popup
    if popup and popup.scroll.SetVerticalScroll then
        popup.scroll:SetVerticalScroll(0)
    end
end

local function HidePopup()
    if CopyViewer.clearingPopup then return end
    CopyViewer.clearingPopup = true
    local popup = CopyViewer.popup
    if not popup then
        ClearExportBuffer()
        CopyViewer.clearingPopup = false
        return
    end
    popup.edit:SetText("")
    popup.edit:ClearFocus()
    if popup:IsShown() then popup:Hide() end
    ClearExportBuffer()
    CopyViewer.clearingPopup = false
end

local function CloseClicked()
    HidePopup()
end

local function SelectAllClicked()
    local popup = CopyViewer.popup
    if not popup or not popup:IsShown() then return end
    popup.edit:SetFocus()
    popup.edit:HighlightText(0, -1)
end

local function EnsurePopup()
    if CopyViewer.popup then return true end
    if not (GUI2
        and type(GUI2.CreatePanel) == "function"
        and type(GUI2.CreateScrollFrame) == "function"
        and GUI2.Form
        and type(GUI2.Form.CreateButton) == "function"
        and type(_G.CreateFrame) == "function"
        and _G.UIParent)
    then
        return false, "copy-gui-unavailable"
    end

    local popup = GUI2:CreatePanel(_G.UIParent, {
        name = "YUI_YChatCopyViewer",
        width = 700,
        height = 430,
        surface = "color.surface.popup",
        border = "color.popup.border",
        shadow = true,
    })
    popup:SetPoint("CENTER")
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(9000)
    if popup.SetToplevel then popup:SetToplevel(true) end
    popup:EnableMouse(true)
    popup:SetClampedToScreen(true)
    popup:Hide()

    local title = GUI2:CreateText(
        popup,
        T("copy.title", "聊天记录"),
        "font.size.lg",
        "color.text.heading"
    )
    title:SetPoint("TOPLEFT", 18, -16)

    local close = GUI2.Form:CreateButton(popup, {
        text = T("common.close", "关闭"),
        width = 72,
        height = 26,
        onClick = CloseClicked,
    })
    close:SetPoint("TOPRIGHT", -16, -12)

    local selectAll = GUI2.Form:CreateButton(popup, {
        text = T("copy.select_all", "全选"),
        width = 72,
        height = 26,
        onClick = SelectAllClicked,
    })
    selectAll:SetPoint("RIGHT", close, "LEFT", -8, 0)

    local scroll = GUI2:CreateScrollFrame(popup, {
        name = "YUI_YChatCopyViewerScroll",
        child = false,
        mouseWheel = true,
    })
    scroll:SetPoint("TOPLEFT", 16, -52)
    scroll:SetPoint("BOTTOMRIGHT", -28, 16)
    if type(scroll.SetFrameLevel) == "function" then
        scroll:SetFrameLevel((popup:GetFrameLevel() or 1) + 2)
    end
    if type(scroll.HookScript) == "function" then
        scroll:HookScript("OnMouseDown", CopyScrollMouseDown)
        scroll:HookScript("OnSizeChanged", CopyScrollSizeChanged)
        scroll:HookScript("OnVerticalScroll", CopyScrollVerticalChanged)
    end

    local edit = _G.CreateFrame("EditBox", nil, popup)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    if type(edit.SetMaxLetters) == "function" then edit:SetMaxLetters(0) end
    edit:EnableMouse(true)
    edit:SetTextInsets(0, 0, 0, 0)
    edit:SetJustifyH("LEFT")
    if edit.SetJustifyV then edit:SetJustifyV("TOP") end
    local font = GUI2.GetFont and GUI2:GetFont("font.family.body")
        or _G.STANDARD_TEXT_FONT
    local size = GUI2.GetMetric and GUI2:GetMetric("font.size.md", 13) or 13
    edit:SetFont(font, size, "")
    if type(edit.SetFrameLevel) == "function" then
        edit:SetFrameLevel((scroll:GetFrameLevel() or popup:GetFrameLevel() or 1) + 1)
    end
    if GUI2.GetColor then edit:SetTextColor(GUI2:GetColor("color.text.primary")) end
    if type(edit.SetHighlightColor) == "function" and GUI2.GetColor then
        local red, green, blue = GUI2:GetColor("color.accent.primary")
        if type(red) == "number" and type(green) == "number" and type(blue) == "number" then
            edit:SetHighlightColor(red, green, blue, 0.42)
        end
    end
    edit:SetScript("OnEscapePressed", CloseClicked)
    edit:SetScript("OnTextChanged", CopyTextChanged)
    edit:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
    scroll:SetScrollChild(edit)

    popup.scroll = scroll
    popup.edit = edit
    popup.title = title
    popup.lineHeight = size + 2
    CopyViewer.popup = popup
    SyncCopyViewport(scroll, nil, nil, true)
    popup:SetScript("OnHide", HidePopup)
    return true
end

local function PresentText(titleText, text, reason)
    if YChat.TradeAdViewer then YChat.TradeAdViewer:Close() end
    local popupOK, popupReason = EnsurePopup()
    if not popupOK then return false, popupReason end
    local popup = CopyViewer.popup
    if popup.title and type(popup.title.SetText) == "function" then
        popup.title:SetText(titleText or T("copy.title", "聊天记录"))
    end
    local value = type(text) == "string" and text or ""
    popup:Show()
    if popup.Raise then popup:Raise() end
    -- Resolve the viewport before assigning multiline text. Retail grows the
    -- EditBox vertically from this minimum size; forcing SetSize afterwards
    -- collapses the scroll child and can leave a non-empty snapshot blank.
    SyncCopyViewport(popup.scroll, nil, nil, true)
    local textOK = pcall(popup.edit.SetText, popup.edit, value)
    if not textOK then
        pcall(popup.edit.SetText, popup.edit, FailureText("copy-text-write-failed"))
        return false, "copy-text-write-failed"
    end
    if type(popup.edit.GetText) == "function" then
        local readOK, written = pcall(popup.edit.GetText, popup.edit)
        if not readOK or type(written) ~= "string" or written ~= value then
            pcall(popup.edit.SetText, popup.edit, FailureText("copy-text-write-unconfirmed"))
            return false, "copy-text-write-unconfirmed"
        end
    end
    if popup.scroll.SetVerticalScroll then popup.scroll:SetVerticalScroll(0) end
    popup.edit:SetFocus()
    popup.edit:SetCursorPosition(0)
    popup.edit:HighlightText(0, -1)
    CopyViewer.lastReason = reason or "copy-open"
    return true
end

local function ResolveCopyTimestamp(frame, messageIndex, count, serverNow, monotonicNow, pattern)
    if type(serverNow) ~= "number" or serverNow < 0 or serverNow >= huge
        or type(monotonicNow) ~= "number" or monotonicNow < 0 or monotonicNow >= huge
    then
        return nil
    end
    local _, nativeTimestamp = Adapter:ReadHistoricalEntrySample(
        frame,
        count - messageIndex + 1
    )
    if type(nativeTimestamp) ~= "number"
        or nativeTimestamp < 0
        or nativeTimestamp > monotonicNow
        or nativeTimestamp >= huge
    then
        return nil
    end
    local epoch = floor(serverNow - (monotonicNow - nativeTimestamp) + 0.5)
    if epoch < 0 or epoch >= huge or not (System and System.FormatDate) then return nil end
    return System.FormatDate(pattern, epoch)
end

local function MessageTextOwnsTimestamp(timestamp)
    local layout = YChat.timestampLayoutAtLoad
    if type(layout) ~= "string" then
        layout = timestamp and timestamp.layout or "column"
    end
    local enabled = YChat.timestampEnabledAtLoad
    if type(enabled) ~= "boolean" then
        enabled = timestamp and timestamp.enabled == true
    end
    return enabled == true and layout == "nativeInline"
end

local function ExportFrame(frame)
    if not CopyViewer.enabled then return false, "copy-disabled" end
    local popupOK, popupReason = EnsurePopup()
    if not popupOK then return false, popupReason end
    local restriction = Adapter:GetRestrictionState()
    if restriction ~= "OPEN" and restriction ~= "PAUSED" then
        return PresentText(
            T("copy.title", "聊天记录"),
            FailureText("copy-restriction-not-open"),
            "copy-unavailable"
        )
    end
    if not Adapter:IsTrustedSupportedFrame(frame)
        or Adapter:CanCallProtected(frame) ~= true
    then
        return PresentText(
            T("copy.title", "聊天记录"),
            FailureText("copy-frame-unsafe"),
            "copy-unavailable"
        )
    end
    local count, countReason = Adapter:ReadNumMessages(frame)
    if count == nil then
        return PresentText(
            T("copy.title", "聊天记录"),
            FailureText(countReason),
            "copy-unavailable"
        )
    end

    ClearExportBuffer()
    local timestamp = type(YChat.GetTimestamp) == "function" and YChat:GetTimestamp() or nil
    local pattern = timestamp and timestamp.format == "hm" and "%H:%M" or "%H:%M:%S"
    local prependTimestamp = not MessageTextOwnsTimestamp(timestamp)
    local serverNow = prependTimestamp
        and System and System.GetServerTime and System.GetServerTime() or nil
    local monotonicNow = prependTimestamp
        and System and System.GetTime and System.GetTime() or nil
    local exported = 0
    local skipped = 0
    for index = 1, count do
        local text, red, green, blue = Adapter:ReadCopyMessageForExplicitExport(frame, index)
        if text == nil then
            if red == "copy-message-unsafe" then
                skipped = skipped + 1
            else
                ClearExportBuffer()
                return PresentText(
                    T("copy.title", "聊天记录"),
                    FailureText(red or "copy-message-read-failed"),
                    "copy-unavailable"
                )
            end
        else
            local safeText = SanitizeMessage(text, red, green, blue)
            if safeText == nil then
                skipped = skipped + 1
            else
                local timeText = prependTimestamp and ResolveCopyTimestamp(
                    frame,
                    index,
                    count,
                    serverNow,
                    monotonicNow,
                    pattern
                ) or nil
                exported = exported + 1
                exportLines[exported] = timeText
                    and (timeText .. " " .. safeText)
                    or safeText
            end
        end
    end
    if skipped > 0 then
        exported = exported + 1
        exportLines[exported] = format(
            T("copy.skipped_unsafe", "已跳过 %d 条无法安全导出的消息。"),
            skipped
        )
    end

    return PresentText(
        T("copy.title", "聊天记录"),
        concat(exportLines, "\n"),
        "copy-open"
    )
end

local function CopyButtonClicked(button)
    local frame = buttonOwners[button]
    if frame then ExportFrame(frame) end
end

local function ScrollBottomButtonClicked(button)
    local frame = buttonOwners[button]
    if frame then Adapter:ScrollChatFrameToBottom(frame) end
end

local RefreshButtonVisibility

local function RefreshOwner(button)
    local frame = buttonOwners[button]
    if frame then RefreshButtonVisibility(frame) end
end

-- 三个入口只显示本地化文案和统计数字，共用一个不接收鼠标的提示框。
local toolTip

local function ShowToolTip(button, heading, action, detail)
    if not toolTip then
        toolTip = GUI2:CreatePanel(_G.UIParent, {
            surface = "color.surface.popup", border = "color.border.strong",
            radius = 6, pixelOutline = true,
        })
        toolTip:EnableMouse(false)
        toolTip:SetFrameStrata("TOOLTIP")
        toolTip:SetClampedToScreen(true)
        toolTip.lines = {}
        for i = 1, 3 do
            local color = i == 1 and "color.text.primary" or "color.text.secondary"
            local line = GUI2:CreateText(toolTip, "", "font.size.md", color, "LEFT")
            line:SetWordWrap(false)
            toolTip.lines[i] = line
        end
    end
    local width, height = 0, 0
    for i = 1, 3 do
        local line = toolTip.lines[i]
        local text = select(i, heading, action, detail)
        if text then
            if i > 1 then height = height + (i == 2 and 7 or 4) end
            line:SetText(text)
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", toolTip, "TOPLEFT", 10, -7 - height)
            line:Show()
            width = math.max(width, line:GetStringWidth())
            height = height + line:GetStringHeight()
        else
            line:Hide()
        end
    end
    toolTip.owner = button
    toolTip:SetSize(math.ceil(width) + 20, math.ceil(height) + 14)
    toolTip:ClearAllPoints()
    toolTip:SetPoint("BOTTOMRIGHT", button.toolStrip, "TOPLEFT", -5, 4)
    toolTip:Show()
end

local function ShowFilterTip(button)
    local minutes = Ads:MinutesLeft()
    local heading = T("ads.filter", "广告过滤")
    if minutes > 0 then
        heading = heading .. "   " .. GUI2.Tooltip:ColorText(format(T("ads.remaining", "剩余 %d 分钟"), minutes), "action")
    else
        local recent, count = Ads:Recent()
        if count > 0 then
            heading = heading .. "   " .. GUI2.Tooltip:ColorText(format(T("ads.stats", "%d 条 · %d 人"), count, #recent), "secondary")
        end
    end
    local action = GUI2.Tooltip:FormatAction({ button = "LeftButton", text = T("ads.view", "查看近期广告") })
    local detail = GUI2.Tooltip:FormatAction({
        button = "RightButton",
        text = minutes > 0 and T("ads.resume", "恢复过滤") or T("ads.pause", "显示广告 10 分钟"),
    })
    ShowToolTip(button, heading, action, detail)
end

local function FilterClicked(button, mouseButton)
    if not CopyViewer.enabled or not Ads.enabled or Adapter:GetRestrictionState() ~= "OPEN"
        or not Adapter:IsTrustedSupportedFrame(buttonOwners[button]) then return end
    if mouseButton == "RightButton" then
        Ads:TogglePause()
        CopyViewer:RefreshAdButtons()
    elseif mouseButton == "LeftButton" then
        HidePopup()
        YChat.TradeAdViewer:Open()
    end
end

local function PaintTool(button)
    local color = button.paused and "color.state.warning"
        or button.hover and "color.accent.primary" or "color.text.primary"
    button.icon:SetVertexColor(GUI2:GetColor(color))
end

-- 底板和按钮同属聊天窗口，分别调整不透明度，保留窗口自身的淡出。
local function SetToolOpacity(button, active)
    local frame = buttonOwners[button]
    local alpha = active and 1 or 0.5
    button.toolStrip:SetAlpha(0.88 * alpha)
    buttonFrames[frame]:SetAlpha(alpha)
    scrollButtonFrames[frame]:SetAlpha(alpha)
    local filter = filterButtons[frame]
    if filter then filter:SetAlpha(alpha) end
end

local function ToolEntered(button)
    RefreshOwner(button)
    if not button:IsShown() then return end
    button.hover = true
    PaintTool(button)
    local highlight = button.toolStrip.highlight
    if not highlight.owner then SetToolOpacity(button, true) end
    highlight.owner = button
    highlight:ClearAllPoints()
    highlight:SetPoint("CENTER", button, "CENTER")
    highlight:Show()
    if button.tip then
        ShowToolTip(button, button.tip)
    else
        ShowFilterTip(button)
    end
end

local function HideToolTip(button)
    if toolTip and toolTip.owner == button then
        toolTip.owner = nil
        toolTip:Hide()
        toolTip:ClearAllPoints()
    end
end

local function ClearToolHover(button)
    if not button.hover then return end
    button.hover = nil
    PaintTool(button)
    local highlight = button.toolStrip.highlight
    if highlight.owner == button then
        highlight.owner = nil
        highlight:Hide()
        SetToolOpacity(button, false)
    end
    HideToolTip(button)
end

local function ToolLeft(button)
    ClearToolHover(button)
    RefreshOwner(button)
end

local function ToolClicked(button, mouseButton)
    if button.toolAction ~= FilterClicked or mouseButton ~= "RightButton" then HideToolTip(button) end
    button.toolAction(button, mouseButton)
end

-- 旧版独立插件先加载共享 Core 时，保留按钮和两种过滤状态。
local function ToolIcon(name)
    local icon = GUI2.GetUIIcon and GUI2:GetUIIcon(name)
    if icon then return icon end
    if name == "funnel" then name = "eye-off" end
    if name == "arrow-down-to-line" then name = "download" end
    return GUI2:GetSettingsIcon(name)
end

local function CreateTool(frame, strip, icon, tip, action)
    local button = GUI2:CreateButtonFrame(frame, {
        width = 24, height = 24, hidden = true, frameLevel = strip:GetFrameLevel() + 2,
        onClick = ToolClicked,
    })
    button.icon = GUI2:CreateIcon(button, { icon = ToolIcon(icon), size = 16, crop = false })
    button.icon:SetPoint("CENTER")
    button.toolStrip, button.tip, button.toolAction = strip, tip, action
    button.RefreshTheme = PaintTool
    PaintTool(button)
    GUI2:RegisterThemeObject(button)
    button:SetScript("OnEnter", ToolEntered)
    button:SetScript("OnLeave", ToolLeft)
    button:SetScript("OnHide", ClearToolHover)
    buttonOwners[button] = frame
    return button
end

local function RefreshFunnel(button)
    local paused = Ads:MinutesLeft() > 0
    if button.paused == paused then return end
    button.paused = paused
    GUI2:SetIconTexture(button.icon, ToolIcon(paused and "eye" or "funnel"))
    PaintTool(button)
end

-- 鼠标移到覆盖层时，聊天框可能先收到 OnLeave，随后移出边界却不再收到事件。
-- 只登记实际显示的底板。多窗共用一次唤醒，复查只负责收起，不重绘或唤醒其他窗口。
local visibleStrips = setmetatable({}, { __mode = "k" })
local hoverTimer, CheckToolHover

local function HideTools(frame)
    local button = buttonFrames[frame]
    if button then
        visibleStrips[button.toolStrip] = nil
        if hoverTimer and not next(visibleStrips) then
            Adapter:CancelOneShotTimer(hoverTimer)
            hoverTimer = nil
        end
        button.toolStrip:Hide()
        button:Hide()
    end
    if scrollButtonFrames[frame] then scrollButtonFrames[frame]:Hide() end
    if filterButtons[frame] then filterButtons[frame]:Hide() end
end

local function ScheduleHoverCheck()
    if not hoverTimer and next(visibleStrips) and Adapter.CreateOneShotTimer then
        hoverTimer = Adapter:CreateOneShotTimer(0.2, CheckToolHover)
    end
end

CheckToolHover = function()
    hoverTimer = nil
    for _, frame in pairs(visibleStrips) do
        if YChat.ElementFade and YChat.ElementFade:GetFrameVisibility(frame) == 0 then
            HideTools(frame)
        else
            RefreshButtonVisibility(frame, true)
        end
    end
    ScheduleHoverCheck()
end

local function ToolStripShown(strip)
    visibleStrips[strip] = strip:GetParent()
    ScheduleHoverCheck()
end

local function ToolStripHidden(strip)
    -- 父窗口隐藏时子控件自身仍可处于 shown 状态，避免切回标签时闪现旧工具条。
    local frame = visibleStrips[strip]
    if frame then HideTools(frame) end
end

local function EnsureButtons(frame)
    local button = buttonFrames[frame]
    if button then return button, scrollButtonFrames[frame] end
    if not (GUI2 and GUI2.CreateButtonFrame and GUI2.CreatePanel and GUI2.CreateIcon
        and (GUI2.GetUIIcon or GUI2.GetSettingsIcon)
        and Adapter:CanCallProtected(frame) == true)
    then
        return nil, nil, "copy-button-gui-unavailable"
    end

    -- 静态圆角和像素描边由 GUI2 同步，底板跟随首末按钮收展。
    local strip = GUI2:CreatePanel(frame, {
        surface = "color.surface.sunken", border = "color.border.strong", radius = 8, pixelOutline = true,
    })
    strip:Hide()
    strip:HookScript("OnShow", ToolStripShown)
    strip:HookScript("OnHide", ToolStripHidden)
    strip:EnableMouse(false)
    strip:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)
    local highlight = GUI2:CreatePanel(strip, {
        width = 20, height = 20, surface = "color.accent.primary", border = false, radius = 5,
    })
    highlight:EnableMouse(false)
    highlight:SetAlpha(0.18)
    highlight:Hide()
    strip.highlight = highlight

    button = CreateTool(frame, strip, "copy", T("copy.button", "复制"), CopyButtonClicked)
    button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -3)
    buttonFrames[frame] = button
    if Ads then
        local filter = CreateTool(frame, strip, "funnel", nil, FilterClicked)
        filter:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, 0)
        filter.paused = false
        filterButtons[frame] = filter
    end
    local scrollButton = CreateTool(frame, strip, "arrow-down-to-line", T("copy.scroll_bottom", "滚动到底部"), ScrollBottomButtonClicked)
    scrollButton:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, 0)
    scrollButtonFrames[frame] = scrollButton
    strip:SetPoint("TOPLEFT", button, "TOPLEFT", -1, 2)
    strip:SetPoint("BOTTOMRIGHT", scrollButton, "BOTTOMRIGHT", 1, -2)
    SetToolOpacity(button, false)
    return button, scrollButton
end

RefreshButtonVisibility = function(frame, checkOnly)
    local button = buttonFrames[frame]
    local scrollButton = scrollButtonFrames[frame]
    if not button or not scrollButton then return false, "copy-button-unavailable" end
    local restriction = Adapter:GetRestrictionState()
    local filter = filterButtons[frame]
    local showFilter = filter and Ads.enabled and restriction == "OPEN" or false
    if filter and scrollButton.hasFilter ~= showFilter then
        scrollButton:ClearAllPoints()
        scrollButton:SetPoint("TOPRIGHT", showFilter and filter or button, "BOTTOMRIGHT", 0, 0)
        scrollButton.hasFilter = showFilter
    end
    local visible = CopyViewer.enabled
        and (restriction == "OPEN" or restriction == "PAUSED")
        and Adapter:IsTrustedSupportedFrame(frame)
        and (Adapter:IsObjectMouseOver(frame) == true
            or Adapter:IsObjectMouseOver(button) == true
            or (showFilter and Adapter:IsObjectMouseOver(filter) == true)
            or Adapter:IsObjectMouseOver(scrollButton) == true)
    if not visible then
        HideTools(frame)
    elseif not checkOnly then
        button.toolStrip:Show()
        button:Show()
        scrollButton:Show()
        if showFilter then
            RefreshFunnel(filter)
            filter:Show()
        elseif filter then
            filter:Hide()
        end
    end
    return true
end

local function ReconcileFrame(frame)
    local button, _, reason = EnsureButtons(frame)
    if not button then return false, reason end
    local hooked, hookReason = Adapter:InstallCopyHoverHooks(
        frame,
        RefreshButtonVisibility,
        RefreshButtonVisibility
    )
    if not hooked then
        HideTools(frame)
        return false, hookReason
    end
    return RefreshButtonVisibility(frame)
end

local function ReconcileDiscovered(frame)
    ReconcileFrame(frame)
end

function CopyViewer:SetEnabled(enabled, reason)
    self.enabled = enabled == true
    if self.enabled then
        local popupOK, popupReason = EnsurePopup()
        if not popupOK then
            self.enabled = false
            self.lastReason = popupReason
            return false, popupReason
        end
    else
        HidePopup()
        if YChat.TradeAdViewer then YChat.TradeAdViewer:Close() end
    end
    Adapter:ForEachSupportedFrame(ReconcileDiscovered)
    for frame in pairs(buttonFrames) do
        if not self.enabled then
            HideTools(frame)
        else
            ReconcileFrame(frame)
        end
    end
    self.lastReason = reason or (self.enabled and "copy-enabled" or "copy-disabled")
    return true
end

function CopyViewer:OnFrameDiscovered(frame, valid)
    if valid ~= true then
        HideTools(frame)
        return true
    end
    return ReconcileFrame(frame)
end

function CopyViewer:OnWindowsChanged()
    if not self.enabled then return true end
    Adapter:ForEachSupportedFrame(ReconcileDiscovered)
    return true
end

function CopyViewer:RefreshAdButtons()
    if self.enabled then
        for frame, filter in pairs(filterButtons) do
            RefreshButtonVisibility(frame)
            if toolTip and toolTip.owner == filter and filter:IsShown() then ShowFilterTip(filter) end
        end
    end
end

function CopyViewer:OnAdFilterChanged()
    if YChat.TradeAdViewer then YChat.TradeAdViewer:Close() end
    self:RefreshAdButtons()
end

function CopyViewer:OnRestrictionStateChanged()
    local restriction = Adapter:GetRestrictionState()
    if restriction ~= "OPEN" and YChat.TradeAdViewer then YChat.TradeAdViewer:Close() end
    local controlsAllowed = restriction == "OPEN" or restriction == "PAUSED"
    if self.enabled and controlsAllowed then
        Adapter:ForEachSupportedFrame(ReconcileDiscovered)
    end
    for frame in pairs(buttonFrames) do
        if not self.enabled or not controlsAllowed then
            HideTools(frame)
        else
            RefreshButtonVisibility(frame)
        end
    end
    return true
end

function CopyViewer:RestoreAll()
    self.enabled = false
    HidePopup()
    if YChat.TradeAdViewer then YChat.TradeAdViewer:Close() end
    for frame in pairs(buttonFrames) do HideTools(frame) end
    return true
end

function CopyViewer:OpenTextSnapshot(titleText, text)
    if not self.enabled then return false, "copy-disabled" end
    ClearExportBuffer()
    return PresentText(titleText, text, "history-snapshot-open")
end

function CopyViewer:GetRuntimeGauges(target)
    target = target or {}
    target.activeTimers = (target.activeTimers or 0) + (hoverTimer and 1 or 0)
    target.copyPopupShown = self.popup and self.popup:IsShown() and 1 or 0
    target.copyBufferedLines = #exportLines
    return target
end
