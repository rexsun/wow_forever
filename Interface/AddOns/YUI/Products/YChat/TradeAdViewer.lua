local YUI = _G.YUI
local YChat = YUI and YUI.YChat
if not YChat or not YChat.TradeAds then return end

local GUI2, Adapter, Ads = YUI.GUI2, YChat.Adapter, YChat.TradeAds
local System, Social = YUI.API.System, YUI.API.Social
local L = YUI.Locale:Get("YChat")
local Viewer = {}
YChat.TradeAdViewer = Viewer

local popup, rows = nil, {}
local snapshot, previews = {}, {}
local PANEL_WIDTH, LEFT, SCROLL_RIGHT, INSET = 700, 16, 28, 4
local WIDTH = PANEL_WIDTH - LEFT - SCROLL_RIGHT
local BUTTON_WIDTH, BUTTON_HEIGHT, GAP = 76, 26, 8
local HEADER_TOP, SEARCH_WIDTH, REFRESH_WIDTH = 12, 192, 52

local function ClearRow(row)
    row.sender, row.nameKey, row.text, row.textKey = nil, nil, nil, nil
    row.clock:SetText("")
    row.title:SetText("")
    row.body:SetText("")
    row:Hide()
end

local function StartDrag()
    if popup.dragging or not popup:IsShown() or Adapter:GetRestrictionState() ~= "OPEN" then return end
    popup:StartMoving()
    popup.dragging = true
end

local function StopDrag()
    if not popup.dragging then return end
    popup.dragging = nil
    popup:StopMovingOrSizing()
    popup:SetUserPlaced(false)
end

local function OnHide()
    Ads:WatchRecent(nil)
    for sender in pairs(snapshot) do snapshot[sender] = nil end
    for offer in pairs(previews) do previews[offer] = nil end
    StopDrag()
    popup.search:ClearFocus()
    popup.search:SetValue("", true)
    popup.count, popup.query = 0, nil
    for i = 1, #rows do ClearRow(rows[i]) end
end

local function Close()
    if popup then popup:Hide() end
end
Viewer.Close = Close

local function OpenSettings(_, mouseButton)
    if mouseButton == "LeftButton" and YChat:OpenAdSettings() then Close() end
end

local function Contact(button, mouseButton)
    local row = button:GetParent()
    if mouseButton ~= "LeftButton" or not Ads.enabled or not row.sender or not popup:IsShown() or not row:IsShown()
        or Adapter:RefreshRestrictionState() ~= "OPEN" then return end
    if button == row.whisper then
        if Social.SendTell(row.sender) then Close() end
    elseif button == row.invite and Social.IsSelfOrGroupMember(row.sender) == false then
        Social.InviteUnit(row.sender)
    end
end

local function CreateAction(parent, label, click, icon)
    return GUI2.Form:CreateButton(parent, {
        text = label, width = BUTTON_WIDTH, height = BUTTON_HEIGHT, onClick = click,
        tone = icon and "accent" or "neutral", contentAlign = "center",
        icon = icon and GUI2:GetSettingsIcon(icon), iconSize = 14, iconCrop = false,
    })
end

local function CreateActions(parent, right, top, leftLabel, leftClick, rightLabel, rightClick)
    local toolbar = parent == popup
    local second = CreateAction(parent, rightLabel, rightClick, toolbar and "x" or nil)
    second:SetPoint("TOPRIGHT", -right, -top)
    local first = CreateAction(parent, leftLabel, leftClick, toolbar and "settings" or nil)
    first:SetPoint("RIGHT", second, "LEFT", -GAP, 0)
    return first, second
end

local function CreateRow()
    local row = GUI2:CreateFrame(popup.scroll.child, { width = WIDTH, height = 1 })
    row.clock = GUI2:CreateText(row, "", "font.size.sm", "color.text.muted", "LEFT")
    row.clock:SetPoint("LEFT", row, "TOPLEFT", INSET, -BUTTON_HEIGHT / 2)
    row.clock:SetWidth(38)
    row.whisper, row.invite = CreateActions(row, INSET, 0, L["ads.whisper"], Contact, L["ads.invite"], Contact)
    row.title = GUI2:CreateText(row, "", "font.size.md", "color.text.primary", "LEFT")
    row.title:SetPoint("LEFT", row.clock, "RIGHT", 6, 0)
    row.title:SetPoint("RIGHT", row.whisper, "LEFT", -12, 0)
    row.title:SetWordWrap(false)
    row.body = GUI2:CreateText(row, "", "font.size.md", "color.text.primary", "LEFT")
    row.body:SetPoint("TOPLEFT", INSET, -BUTTON_HEIGHT - 6)
    row.body:SetWidth(WIDTH - INSET * 2)
    row.body:SetSpacing(2)
    row.body:SetWordWrap(true)
    row.body:SetNonSpaceWrap(true)
    local rule = GUI2:CreateTexture(row, "color.border.subtle", WIDTH - INSET * 2, 1)
    rule:SetPoint("BOTTOMLEFT", INSET, 6)
    return row
end

-- 后台复用最多 50 个广告槽。按槽缓存可见文字，快照仅保存当时的字符串。
local function Preview(offer)
    local item = previews[offer]
    if not item then
        item = {}
        previews[offer] = item
    end
    if item.sender ~= offer.sender then
        item.sender, item.nameKey = offer.sender, offer.sender:lower()
    end
    if item.source ~= offer.text then
        local text = YChat.CopyViewer:PrepareExportText(offer.text) or ""
        text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        text = text:gsub("^%s*{[rR][tT][1-8]}", ""):gsub("{[rR][tT][1-8]}", " · ")
        item.text = text:gsub("  +", " "):gsub("^%s+", ""):gsub("|", "||")
        item.source, item.textKey = offer.text, item.text:lower()
    end
    return item
end

local function SetRefreshCount(count)
    if popup.updates == count then return end
    popup.updates = count
    popup.refresh:SetText(count > 0 and tostring(count) or "")
    popup.refresh:SetSelected(count > 0)
end

-- 同一玩家以最新可见正文为准。改回原文、改为不匹配或已被淘汰时撤销提示。
local function UpdateNotice()
    local offers = Ads:Recent()
    local query, count = popup.query, 0
    popup.hasChanges = false
    for i = 1, #offers do
        local item = Preview(offers[i])
        if snapshot[item.sender] ~= item.text then
            popup.hasChanges = true
            if query == "" or item.textKey:find(query, 1, true) or item.nameKey:find(query, 1, true) then
                count = count + 1
            end
        end
    end
    SetRefreshCount(count)
end

-- 只匹配打开时的可见文字。按原文定位高亮，输入内容不参与格式化和链接解析。
local function FilterRows(_, value)
    if not popup:IsShown() then return end
    local query = value:match("^%s*(.-)%s*$"):lower():gsub("|", "||")
    popup.clear:SetShown(value ~= "")
    if popup.query == query then return end
    popup.query = query
    local visible, height = 0, 0
    for i = 1, popup.count do
        local row = rows[i]
        local first, last
        if query ~= "" then first, last = row.textKey:find(query, 1, true) end
        if query == "" or first or row.nameKey:find(query, 1, true) then
            if not row.size or row.matchStart ~= first or row.matchEnd ~= last then
                local text = row.text
                if first then
                    text = text:sub(1, first - 1) .. GUI2.Tooltip:ColorText(text:sub(first, last), "heading")
                        .. text:sub(last + 1)
                end
                row.body:SetText(text)
                row.matchStart, row.matchEnd = first, last
            end
            if row.offset ~= height then
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, -height)
                row.offset = height
            end
            if not row:IsShown() then row:Show() end
            if not row.size then
                row.size = math.ceil(row.body:GetStringHeight()) + BUTTON_HEIGHT + 24
                row:SetHeight(row.size)
            end
            visible, height = visible + 1, height + row.size
        elseif row:IsShown() then
            row:Hide()
        end
    end
    popup.hint:SetText(query == "" and L["ads.hint"] or string.format(L["ads.matches"], visible, popup.count))
    popup.empty:SetText(popup.count == 0 and L["ads.empty"] or L["ads.no_matches"])
    popup.empty:SetShown(visible == 0)
    popup.scroll:SetShown(visible > 0)
    popup.scroll.child:SetHeight(math.max(height, 1))
    popup.scroll:SetVerticalScroll(0)
    if popup.hasChanges then UpdateNotice() end
end

local function ClearSearch()
    popup.search:SetValue("")
    popup.search:SetFocus()
end

local function Refresh(_, mouseButton)
    if mouseButton == "LeftButton" and popup:IsShown() and Adapter:RefreshRestrictionState() == "OPEN" then
        Viewer:Open()
    end
end

local function CreatePopup()
    popup = GUI2:CreatePanel(_G.UIParent, {
        name = "YUI_YChatTradeAds", width = PANEL_WIDTH, height = 430,
        surface = "color.surface.popup", border = "color.popup.border", shadow = true,
    })
    popup:SetPoint("CENTER")
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(9000)
    popup:SetToplevel(true)
    popup:EnableMouse(true)
    popup:SetMovable(true)
    popup:SetClampedToScreen(true)
    popup:Hide()
    popup:SetScript("OnHide", OnHide)
    GUI2:EnableEscapeClose(popup, Close)
    local title = GUI2:CreateText(popup, L["ads.title"], "font.size.lg", "color.text.heading")
    title:SetPoint("LEFT", popup, "TOPLEFT", LEFT + INSET, -HEADER_TOP - BUTTON_HEIGHT / 2)
    local settings = CreateActions(popup, SCROLL_RIGHT + INSET, HEADER_TOP,
        YUI.Locale:Get("Core")["common.settings"], OpenSettings, L["common.close"], Close)
    local search = GUI2.Form:CreateEditBox(popup, {
        width = SEARCH_WIDTH, height = BUTTON_HEIGHT, autoFocus = false, onChange = FilterRows,
        placeholder = L["ads.search"], searchPlaceholder = true,
    })
    popup.search = search
    search:SetPoint("RIGHT", settings, "LEFT", -12, 0)
    search:SetTextInsets(8, 26, 0, 0)
    search:SetMaxLetters(64)
    search:SetScript("OnEscapePressed", Close)
    search:SetScript("OnEnterPressed", function(edit) edit:ClearFocus() end)
    popup.clear = GUI2.Form:CreateButton(search, {
        width = 20, height = 20, border = false, tone = "neutral", onClick = ClearSearch,
        icon = GUI2:GetSettingsIcon("x"), iconSize = 12, iconCrop = false,
    })
    popup.clear:SetPoint("RIGHT", -3, 0)
    popup.clear:Hide()
    popup.refresh = GUI2.Form:CreateButton(popup, {
        width = REFRESH_WIDTH, height = BUTTON_HEIGHT, onClick = Refresh,
        icon = GUI2:GetSettingsIcon("refresh-cw"), iconSize = 14, iconCrop = false,
        tone = "neutral", selectedTextColorKey = "color.accent.primary", contentAlign = "center",
        fontSizeKey = "font.size.md", iconGap = 4,
    })
    local countLabel = popup.refresh:GetFontString()
    countLabel:SetHeight(BUTTON_HEIGHT)
    countLabel:SetJustifyV("MIDDLE")
    popup.refresh.gui2TextColorKey = "color.text.muted"
    popup.refresh:SetPoint("RIGHT", search, "LEFT", -GAP, 0)
    popup.hint = GUI2:CreateText(popup, "", "font.size.sm", "color.text.muted", "LEFT")
    popup.hint:SetPoint("LEFT", title, "RIGHT", 12, 0)
    popup.hint:SetPoint("RIGHT", popup.refresh, "LEFT", -GAP, 0)
    popup.hint:SetWordWrap(false)
    local header = GUI2:CreateFrame(popup, {
        mouse = true, drag = "LeftButton", onDragStart = StartDrag, onDragStop = StopDrag,
    })
    header:SetPoint("TOPLEFT")
    header:SetPoint("BOTTOMRIGHT", popup.refresh, "BOTTOMLEFT", -GAP, -HEADER_TOP)
    local divider = GUI2:CreateTexture(popup, "color.border.default", WIDTH - INSET * 2, 1)
    divider:SetPoint("TOPLEFT", LEFT + INSET, -50)
    popup.empty = GUI2:CreateText(popup, L["ads.empty"], "font.size.md", "color.text.muted")
    popup.empty:SetPoint("CENTER")
    popup.scroll = GUI2:CreateScrollFrame(popup, {
        name = "YUI_YChatTradeAdsScroll", childWidth = WIDTH, mouseWheel = true,
    })
    popup.scroll:SetPoint("TOPLEFT", LEFT, -60)
    popup.scroll:SetPoint("BOTTOMRIGHT", -SCROLL_RIGHT, 16)
end

function Viewer:Open()
    if not Ads.enabled or Adapter:GetRestrictionState() ~= "OPEN" then return end
    if not popup then CreatePopup() end
    local offers = Ads:Recent()
    for sender in pairs(snapshot) do snapshot[sender] = nil end
    popup.count, popup.query, popup.hasChanges = #offers, nil, false
    SetRefreshCount(0)
    popup.scroll:SetShown(#offers > 0)
    popup:Show()
    popup:Raise()
    -- 仅打开和手动刷新时替换列表，操作对象不随新消息变化。
    for i = 1, #offers do
        local offer = offers[i]
        local item = Preview(offer)
        snapshot[item.sender] = item.text
        local row = rows[i] or CreateRow()
        rows[i] = row
        row.sender, row.nameKey, row.size = item.sender, item.nameKey, nil
        row.text, row.textKey = item.text, item.textKey
        row.clock:SetText(System.FormatDate("%H:%M", offer.time) or "")
        local class = Adapter:ResolvePlayerClassTokenByGUID(offer.guid)
        local name = class and Adapter:WrapNameWithClassColor(offer.sender, class) or offer.sender
        row.title:SetText(name)
    end
    for i = #offers + 1, #rows do ClearRow(rows[i]) end
    FilterRows(popup.search, popup.search:GetText())
    Ads:WatchRecent(UpdateNotice)
end
