local ADDON, ns = ...
local YUI = _G.YUI or ns
local A = YUI and YUI.RaidBuffAssistant
if not A then return end

local G, L = YUI.GUI2, A.L
local Core = YUI.Locale:Get("Core")
local language = YUI.Locale:Current()
local compact = language == "zhCN" or language == "zhTW"
local floor, ceil, max, min, format = math.floor, math.ceil, math.max, math.min, string.format
local WIDTH, HEAD, HEIGHT = 376, 82, 383
local LEFT, RIGHT, FOOT, ROW = 12, WIDTH - 12, HEIGHT - 54, 338
local PRIMARY, MUTED, ACCENT = "color.text.primary", "color.text.secondary", "color.text.accent"
local RED, GOLD, MINT, URGENT = "ff9985", "ffd178", "64e0ca", "ffab5a"
local MISSING_EDGE, AMBER = "color.state.danger", { 1, 0.76, 0.32, 1 }
local strip, header, body, list, tip
local page, hovering, tipOwner, menuOwner, menuItems, clockWanted
local onStripEnter, clearTip

local function colored(hex, text)
    return "|cff" .. hex .. text .. "|r"
end

local colors = {}
local function classColor(class)
    if not class then return "ffffff" end
    if not colors[class] then
        local api = YUI.API and YUI.API.Unit
        local color = api and api.GetClassColor(class)
        colors[class] = color and color:GenerateHexColor():sub(-6) or "ffffff"
    end
    return colors[class]
end

local function name(id)
    local m = A.byId[id]
    return m and colored(classColor(m.class), m.name) or L["view.vacant"]
end

local function names(ids, limit)
    local count, text = #ids, ""
    for i = 1, min(count, limit) do
        text = text .. (i > 1 and L["view.sep"] or "") .. name(ids[i])
    end
    return count > limit and (text .. " +" .. (count - limit)) or text
end

local function place(o, parent, x, y, w, h)
    if o.rbX ~= x or o.rbY ~= y then
        o:ClearAllPoints()
        o:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        o.rbX, o.rbY = x, y
    end
    if o.rbW ~= w or o.rbH ~= h then
        o:SetSize(w, h)
        o.rbW, o.rbH = w, h
    end
end

local function setText(fs, value)
    if fs.rbText ~= value then
        fs:SetText(value)
        fs.rbText = value
    end
end

local function font(fs)
    fs:SetFont(G:GetFont("font.family.body"), fs.rbSize, fs.rbFlags or "")
    local hex = fs.rbColor
    if #hex == 6 then
        fs:SetTextColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255,
            tonumber(hex:sub(5, 6), 16) / 255, 1)
    else
        fs:SetTextColor(G:GetColor(hex))
    end
end

local function label(fs, value, color, size, align, flags)
    color, size, align = color or PRIMARY, size or 13, align or "LEFT"
    if fs.rbColor ~= color or fs.rbSize ~= size or fs.rbFlags ~= flags then
        fs.rbColor, fs.rbSize, fs.rbFlags, fs.RefreshTheme = color, size, flags, font
        font(fs)
    end
    if fs.rbAlign ~= align then
        fs:SetJustifyH(align)
        fs.rbAlign = align
    end
    setText(fs, value)
end

-- 菜单只持有本次选择的回调。GUI2 复用的菜单行不捕获草稿和成员。
local function closeMenu()
    local open = menuOwner and G.DropdownFrame and G.DropdownFrame.anchor == menuOwner
    menuItems, menuOwner = nil, nil
    if open then G:CloseDropdown(false) end
    return open
end

local function selectMenu(index)
    local item = menuItems and menuItems[index]
    menuItems, menuOwner = nil, nil
    if item and not item.disabled and item.action then item.action() end
end

-- 表格只点亮当前格的行、列标题，悬停不触发整表重绘。
local function markAxes(b, visible)
    if b.rbRow and b.rbRow.rbStyle == "axis" then b.rbRow.bg:SetShown(visible) end
    if b.rbColumn and b.rbColumn.rbStyle == "axis" then b.rbColumn.bg:SetShown(visible) end
end

local function leave(b)
    if hovering ~= b then return end
    hovering = nil
    markAxes(b, false)
    if b.rbTip then G.Tooltip:Hide(b) end
    if b.rbLeave then b.rbLeave(b) end
end

local function enter(b)
    if hovering then leave(hovering) end
    hovering = b
    markAxes(b, true)
    if b.rbTip then G.Tooltip:Show(b, { title = b.rbTip, singleLine = true }) end
    if b.rbEnter then b.rbEnter(b) end
end

local function click(b, mouse)
    if b.rbClick and (mouse == "LeftButton" or b.rbEnter == onStripEnter) then
        b.rbClick(b, mouse)
    end
end

local function release(o)
    if o.rbButton then
        if menuOwner == o then closeMenu() end
        leave(o)
        o.rbClick, o.rbTip, o.rbEnter, o.rbLeave = nil, nil, nil, nil
        o.arg, o.ids, o.kind = nil, nil, nil
        o.rbRow, o.rbColumn = nil, nil
    end
    o:Hide()
end

-- 每块画布只保留各类型的最大同时可见数量，成员姓名和历史页不会成为池键。
-- 独立的非交互前景层让空按钮也能叠加文字、图标和倒计时。
local UI = {}
UI.__index = UI

local function canvas(frame, w, h)
    local front = G:CreateFrame(frame, { allPoints = true, mouse = false, level = frame:GetFrameLevel() + 3 })
    return setmetatable({ frame = frame, front = front, w = w, h = h, timers = {},
        text = {}, icon = {}, buffs = {}, button = {}, fill = {} }, UI)
end

function UI:Begin()
    self.nt, self.ni, self.nb, self.nf, self.nc = 0, 0, 0, 0, 0
    self.ns = 0
end

local function trim(pool, count)
    for i = pool.shown or 0, count + 1, -1 do release(pool[i]) end
    pool.shown = count
end

function UI:Finish()
    trim(self.text, self.nt)
    trim(self.icon, self.ni)
    trim(self.buffs, self.ns)
    trim(self.button, self.nb)
    trim(self.fill, self.nf)
    for i = #self.timers, self.nc + 1, -1 do self.timers[i] = nil end
end

local function hide(ui)
    if not ui or not ui.frame:IsShown() then return end
    ui:Begin()
    ui:Finish()
    ui.frame:Hide()
end

local function acquire(pool, i, id, parent, make)
    local o = pool[i]
    if not o then
        o = make(parent)
        pool[i] = o
    elseif i > pool.shown then
        o:Show()
    elseif o.rbButton and o.rbID ~= id then
        if menuOwner == o then closeMenu() end
        leave(o)
    end
    o.rbID = id
    return o
end

local function makeText(parent)
    local fs = G:CreateText(parent, "", 13)
    fs:SetWordWrap(false)
    return fs
end

function UI:Text(id, x, y, w, h, value, color, size, align, wrap, flags)
    self.nt = self.nt + 1
    local fs = acquire(self.text, self.nt, id, self.front, makeText)
    place(fs, self.front, x, y, w, h)
    local multi = wrap == true
    if fs.rbWrap ~= multi then
        fs.rbWrap = multi
        fs:SetWordWrap(multi)
        fs:SetNonSpaceWrap(multi)
        fs:SetJustifyV(multi and "TOP" or "MIDDLE")
    end
    label(fs, value or "", color, size, align, flags)
    return fs
end

local function makeIcon(parent)
    return G:CreateTexture(parent, nil, "ARTWORK")
end

-- 槽位自己处理主题切换和形状遮罩，计时文字刷新不会解析皮肤或重绑材质。
local function buffSlot(parent, texture, size, edge, pool, index)
    pool, index = pool or parent, index or "rbSlot"
    local slot, skin = pool[index], A.stripSkin
    local border = edge and "medium" or skin.border
    -- 形状描边会随图标一起缩放，直角边框则按屏幕像素绘制。
    if (edge == MISSING_EDGE or edge == AMBER) and G:GetIconAppearancePreset(skin.shape).mask then
        border = "thick"
    end
    local color = edge or skin.borderColor or "color.border.default"
    if slot and slot.rbTexture == texture and slot.rbSkin == skin and slot.rbSize == size
        and slot.rbEdge == color and slot.rbBorder == border and slot:IsShown() then return slot end
    if not slot then
        slot = G:CreateIconSlot(parent, { variant = "bare", size = size, icon = texture,
            shape = skin.shape, zoom = skin.zoom, border = border, animate = false })
        if pool == parent then slot:SetPoint("CENTER") end
        pool[index] = slot
    else
        if slot.rbTexture ~= texture then slot:SetIcon(texture) end
        if slot.rbSkin ~= skin or slot.rbSize ~= size or slot.rbBorder ~= border then
            slot:SetIconAppearance({ shape = skin.shape, zoom = skin.zoom, size = size, border = border })
        end
        if not slot:IsShown() then slot:Show() end
    end
    if slot.rbEdge ~= color then
        slot:SetIconBorderColor(color)
        slot.rbEdge = color
    end
    slot.rbTexture, slot.rbSkin, slot.rbSize, slot.rbBorder = texture, skin, size, border
    return slot
end

-- 图标槽与刷新、锁等工具图形分池。扁平皮肤沿用行内的中心点，不挤占文字。
function UI:Icon(id, x, y, size, texture, full)
    if not full then
        self.ns = self.ns + 1
        local slot = buffSlot(self.front, texture, size, nil, self.buffs, self.ns)
        local cx, cy = x + size / 2, y + size / 2
        if slot.rbX ~= cx or slot.rbY ~= cy then
            slot:ClearAllPoints()
            slot:SetPoint("CENTER", self.front, "TOPLEFT", cx, -cy)
            slot.rbX, slot.rbY = cx, cy
        end
        slot.rbID = id
        return slot
    end
    self.ni = self.ni + 1
    local icon = acquire(self.icon, self.ni, id, self.front, makeIcon)
    place(icon, self.front, x, y, size, size)
    if icon.rbTexture ~= texture then
        icon:SetTexture(texture)
        icon.rbTexture = texture
    end
    if not icon.rbFull then
        icon:SetTexCoord(0, 1, 0, 1)
        icon.rbFull = true
    end
    return icon
end

local function makeFill(parent)
    return G:CreateTexture(parent, nil, "BACKGROUND")
end

function UI:Fill(x, y, w, h, paint)
    self.nf = self.nf + 1
    local t = acquire(self.fill, self.nf, self.nf, self.frame, makeFill)
    place(t, self.frame, x, y, w, h)
    if t.rbPaint ~= paint then
        t.rbPaint = paint
        G:SetTexturePaintKey(t, paint)
    end
end

local function makeButton(parent)
    local b = G:CreateButtonFrame(parent, { clicks = "AnyUp", onClick = click })
    b.rbButton = true
    b.bg = makeFill(b)
    b.bg:SetAllPoints()
    b.glow = G:CreateTexture(b, nil, "HIGHLIGHT")
    b.glow:SetAllPoints()
    b.glow:SetColorTexture(1, 1, 1, 0.10)
    b.caption = makeText(b)
    b.caption:SetPoint("TOPLEFT", 2, 0)
    b.caption:SetPoint("BOTTOMRIGHT", -2, 0)
    b:SetScript("OnEnter", enter)
    b:SetScript("OnLeave", leave)
    return b
end

local paints = { primary = "color.accent.fill", secondary = "color.surface.raised",
    select = "color.surface.raised", active = "color.accent.soft", axis = "color.accent.soft" }

-- 选择器用 GUI2 的原生标记，字体不需要包含箭头。池中的同一个按钮也可能变回普通按钮。
local function selectStyle(b, enabled)
    if enabled and not b.rbMarker then
        b.rbMarker = G:CreateDropdownArrowGlyph(b)
        b.rbMarker:SetPoint("RIGHT", -7, 0)
    end
    if b.rbMarker then b.rbMarker:SetShown(enabled) end
    b.caption:ClearAllPoints()
    b.caption:SetPoint("TOPLEFT", enabled and 6 or 2, 0)
    b.caption:SetPoint("BOTTOMRIGHT", enabled and -17 or -2, 0)
end

function UI:Button(id, x, y, w, h, text, callback, style, tooltip, onEnter, onLeave)
    self.nb = self.nb + 1
    local b = acquire(self.button, self.nb, id, self.frame, makeButton)
    place(b, self.frame, x, y, w, h)
    if hovering == b and b.rbTip ~= tooltip then
        if tooltip then G.Tooltip:Show(b, { title = tooltip, singleLine = true }) else G.Tooltip:Hide(b) end
    end
    b.rbClick, b.rbTip, b.rbEnter, b.rbLeave = callback, tooltip, onEnter, onLeave
    b.arg, b.ids, b.kind = nil, nil, nil
    b.rbRow, b.rbColumn = nil, nil
    style = style or "flat"
    local styleChanged = b.rbStyle ~= style
    if styleChanged then
        if style == "select" or b.rbStyle == "select" then selectStyle(b, style == "select") end
        b.rbStyle = style
        local paint = paints[style]
        b.bg:SetShown(paint ~= nil and style ~= "axis")
        if paint then G:SetTexturePaintKey(b.bg, paint) end
    end
    local enabled = not not callback
    if b.rbEnabled ~= enabled or styleChanged then
        b.rbEnabled = enabled
        b:SetAlpha(enabled and 1 or 0.48)
        b.glow:SetShown(enabled and style ~= "buff")
    end
    local color = style == "primary" and "color.accent.text" or style == "active" and ACCENT or PRIMARY
    label(b.caption, text or "", color, h >= 30 and 13 or 12, "CENTER")
    return b
end

function UI:Menu(button, items)
    local same = menuOwner == button
    if closeMenu() and same then return end
    if #items == 0 then return end
    local options = {}
    for i, item in ipairs(items) do
        options[i] = { value = i, text = item.text, checked = item.checked, disabled = item.disabled }
    end
    menuOwner, menuItems = button, items
    G:OpenDropdown(button, options, selectMenu, nil, max(216, button:GetWidth()))
end

local function countdown(fs, deadline, now)
    local t = max(0, ceil(deadline - now))
    local value = format("%d:%02d", floor(t / 60), t % 60)
    label(fs, value, t < 60 and URGENT or GOLD, 12, "RIGHT")
end

function UI:Timer(id, x, y, w, h, memberID, key)
    local m = A.byId[memberID]
    local deadline = m and m.auras[key]
    if not deadline or deadline == 0 then return end
    self.nt = self.nt + 1
    local fs = acquire(self.text, self.nt, id, self.front, makeText)
    place(fs, self.front, x, y, w, h)
    if fs.rbWrap then
        fs:SetWordWrap(false)
        fs:SetJustifyV("MIDDLE")
        fs.rbWrap = false
    end
    -- 常驻条收起时没有逐秒时钟。首次悬停或展开用当前秒，避免先显示旧扫描时间。
    if self.nc == 0 then self.drawTime = max(A.now, GetTime()) end
    self.nc = self.nc + 1
    self.timers[self.nc], fs.deadline = fs, deadline
    countdown(fs, deadline, self.drawTime)
end

local function requestClock()
    local wanted = (list and list.nc and list.nc > 0) or (tip and tip.nc and tip.nc > 0) or false
    if wanted ~= clockWanted then
        clockWanted = wanted
        A:RequestClock(wanted)
    end
end

local function tick(ui)
    if not ui then return end
    for i = 1, #ui.timers do
        local fs = ui.timers[i]
        countdown(fs, fs.deadline, A.now)
    end
end

function A:UpdateClock()
    if not clockWanted then return end
    tick(list)
    tick(tip)
end

local selected, lastGlow = {}, {}
local function glow(ids)
    local n = ids and #ids or 0
    local changed = n ~= #lastGlow
    for i = 1, n do
        if lastGlow[i] ~= ids[i] then changed = true end
        lastGlow[i] = ids[i]
    end
    if not changed then return end
    for i = #lastGlow, n + 1, -1 do lastGlow[i] = nil end
    A:Hover(n > 0 and lastGlow or nil)
end

local function rowEnter(b)
    if b.ids then
        glow(b.ids)
    elseif b.arg then
        selected[1] = b.arg
        glow(selected)
    end
end

local function highlight()
    if tipOwner then
        local state = A.state[tipOwner.arg]
        glow(state and state.missing)
    elseif hovering and hovering.rbEnter == rowEnter then
        rowEnter(hovering)
    elseif page and page.view == "person" then
        selected[1] = page.arg
        glow(selected)
    else
        glow(page and page.glow)
    end
end

local function leaveBlessings()
    if A.BViewReset then A:BViewReset() end
end

local function navigate(nextPage)
    if hovering then leave(hovering) end
    closeMenu()
    glow(nil)
    if page and page.bless and not (nextPage and nextPage.bless) then leaveBlessings() end
    if page and list and list.scroll:IsShown() then page.offset = list.scroll:GetVerticalScroll() end
    page = nextPage
    if page then page.restore = true end
    A:Refresh()
end

local function tab(b)
    navigate({ view = b.arg, tab = b.arg })
end

local function close()
    navigate(nil)
end

local function back()
    if not page then return end
    if page.back or page.bless or page.view == page.tab then
        navigate(page.back)
    else
        navigate({ view = page.tab, tab = page.tab })
    end
end

local function escape(panel)
    if not closeMenu() then
        if tipOwner then
            clearTip()
        elseif not (page and page.view == "bless" and A.BViewBack and A:BViewBack()) then
            back()
        end
    end
    if panel:IsShown() then panel:EnableKeyboard(true) end
end

function A:OpenBlessings()
    if page and page.view == "bless" then return end
    if page and page.bless then return back() end
    navigate({ view = "bless", tab = "bless", bless = true, back = page })
end

local function blessings()
    if page and page.view == "bless" then back() else A:OpenBlessings() end
end

local function visit(b)
    local view = b.kind
    local associated = view == "mineDetail" and "mine" or "team"
    navigate({ view = view, tab = associated, arg = b.arg, back = page })
end

local function isPublish(kind)
    return kind == "regular" or kind == "bless"
end

local function canSend(kind)
    return A.edit or kind == "me" or kind == "renewMe"
end

function A:OpenReview(kind, arg)
    if not canSend(kind) or (page and page.view == "review") then return end
    local channel = self:ReviewChannel()
    if not channel then return self:Notify(L.noChannel) end
    local text, signature = self:Message(kind, arg)
    if not text or text == "" then return end
    navigate({ view = "review", kind = kind, arg = arg, text = text, channel = channel, me = self.me, preview = self.preview,
        signature = signature, canWhisper = signature and #self:ReminderOwners(kind, arg) > 0,
        bless = page and page.bless, back = page })
end

local function review(b)
    A:OpenReview(b.kind, b.arg)
end

local function stale(p)
    if not canSend(p.kind) or p.preview ~= A.preview or p.me ~= A.me or A.incomplete
        or p.channel ~= A:ReviewChannel() then return true end
    local text, signature = A:Message(p.kind, p.arg, p.recipient)
    return p.text ~= text or p.signature ~= signature, text, signature
end

-- 有人刚补过 Buff 时可原地更新名单，不改变发送对象，也不会自动发送。
local function updateReview()
    local p = page
    if not p or p.view ~= "review" then return end
    local outdated, text, signature = stale(p)
    if outdated and text and text ~= "" then
        p.text, p.signature, p.restore, p.offset = text, signature, true, 0
        p.canWhisper = signature and #A:ReminderOwners(p.kind, p.arg) > 0
    end
    A:Refresh()
end

local function confirm()
    local p = page
    if not p or p.view ~= "review" then return end
    if stale(p) then A:Notify(L["view.stale"]); A:Refresh(); return end
    page = p.back
    if page then page.restore = true end
    if isPublish(p.kind) then
        if A:Publish(p.kind, p.channel) then return end -- 成功发布已同步刷新计划和界面。
    else
        A:Shout(p.kind, p.arg, p.text, p.signature, p.recipient, p.channel)
    end
    A:Refresh()
end

local function ownerText(state)
    return #state.owners > 0 and names(state.owners, 3) or L["view.vacant"]
end

local function isDetail(key)
    return page and page.view == "detail" and page.arg == key
end

local function stripClick(b, mouse)
    if mouse == "RightButton" then
        if A.buffs[b.arg].blessing then A:OpenBlessings() end
    elseif mouse == "LeftButton" then
        if isDetail(b.arg) then close() else navigate({ view = "detail", tab = "team", arg = b.arg }) end
    end
end

local function panelFrame(w, h, tooltip)
    local f = G:CreatePanel(UIParent, { width = w, height = h, surface = "color.surface.window",
        border = "color.border.strong", shadow = true })
    f:Hide()
    f:SetFrameStrata(tooltip and "TOOLTIP" or "DIALOG")
    f:EnableMouse(not tooltip)
    f:SetClampedToScreen(true)
    return f
end

local function anchorAt(f, point, other, relative, x, y)
    if f.rbPoint == point and f.rbOther == other and f.rbRelative == relative and f.rbDX == x and f.rbDY == y then
        return
    end
    f:ClearAllPoints()
    f:SetPoint(point, other, relative, x, y)
    f.rbPoint, f.rbOther, f.rbRelative, f.rbDX, f.rbDY = point, other, relative, x, y
end

local function groupText(m)
    return format(L["view.group"], m.group)
end

local function tipLines(key, ids, y, soon, columns)
    if #ids > 0 or (not soon and #A.state[key].unknown == 0) then
        local title = soon and format(L["view.expires"], #ids, A.cfg.threshold)
            or (#ids > 0 and format(L["view.missing"], #ids) or L["view.clear"])
        local left = 12
        if not soon and #ids > 0 then
            local warning = tip:Icon("missingWarning", left, y + 4, 14, G:GetSettingsIcon("alert-triangle"), true)
            if not warning.rbWarning then
                warning:SetVertexColor(1, 0.60, 0.52)
                warning.rbWarning = true
            end
            left = left + 19
        end
        tip:Text("heading", left, y, tip.w - left - 12, 22, title, soon and GOLD or (#ids > 0 and RED or MINT), 12)
        y = y + 22
    end
    local width = floor((tip.w - 16) / columns)
    for i, id in ipairs(ids) do
        local m = A.byId[id]
        local x = 12 + ((i - 1) % columns) * width
        local top = y + floor((i - 1) / columns) * 18
        tip:Text("group", x, top, 36, 18, groupText(m), MUTED, 11)
        tip:Text("member", x + 36, top, width - (soon and 90 or 44), 18,
            name(id) .. (id == A.me and L["view.self"] or ""), nil, 12)
        if soon then tip:Timer("time", x + width - 52, top, 42, 18, id, key) end
    end
    return y + ceil(#ids / columns) * 18
end

local function drawTip()
    local b = tipOwner
    local key = b.arg
    local state, buff = A.state[key], A.buffs[key]
    local columns = #state.missing + #state.soon > 22 and 2 or 1
    local multiple = #state.owners > 1
    local w = columns == 2 and 480 or multiple and 348 or 286
    if not tip then tip = canvas(panelFrame(w, 1, true), w, 1) end
    tip.w = w
    tip:Begin()
    tip:Icon("tipBuff", 12, 7, 24, buff.icon)
    tip:Text("title", 43, 7, 82, 24, buff.name, nil, 15)
    local owner = format(L["view.owner"], ownerText(state))
    local line = multiple and 57 or 37
    if multiple then tip:Text("owner", 12, 32, w - 24, 21, owner, MUTED, 12)
    else tip:Text("owner", 126, 7, w - 138, 24, owner, MUTED, 12, "RIGHT") end
    tip:Fill(12, line, w - 24, G.mult or 1, "color.border.default")
    local y = tipLines(key, state.missing, line + 4, false, columns)
    y = tipLines(key, state.soon, y, true, columns)
    if #state.unknown > 0 then
        tip:Text("pending", 12, y, w - 24, 20, format(L["view.unknown"], #state.unknown), MUTED, 12)
        y = y + 20
    end
    tip:Fill(12, y + 3, w - 24, G.mult or 1, "color.border.default")
    local action = isDetail(key) and L["view.leftHide"] or L["view.leftShow"]
    if buff.blessing then action = action .. colored(GOLD, A.edit and L["view.rightEdit"] or L["view.rightView"]) end
    tip:Text("hint", 12, y + 6, w - 24, 20, action, MUTED, 11)
    tip:Finish()
    local h = y + 32
    local f = tip.frame
    if tip.lastWidth ~= w or tip.h ~= h then f:SetSize(w, h); tip.lastWidth, tip.h = w, h end
    local bottom = b:GetBottom()
    local below = not bottom or bottom * b:GetEffectiveScale() >= (h + 8) * f:GetEffectiveScale()
    anchorAt(f, below and "TOP" or "BOTTOM", b, below and "BOTTOM" or "TOP", 0, below and -7 or 7)
    if not f:IsShown() then f:Show() end
end

onStripEnter = function(b)
    tipOwner = b
    drawTip()
    highlight()
    requestClock()
end

clearTip = function()
    if not tipOwner then return end
    tipOwner = nil
    hide(tip)
    highlight()
    requestClock()
end

local function settings()
    A:Settings()
end

local function openTeam()
    navigate({ view = "team", tab = "team" })
end

-- 常驻条的前景层不接收鼠标。每个角标复用两张圆角纹理，和白字一起由画布回收。
local function countLayer(key, x, y, w, h, rim)
    strip.nf = strip.nf + 1
    local layer = acquire(strip.fill, strip.nf, key, strip.front, rim and makeFill or makeIcon)
    if not layer.rbCountLayer then
        layer:SetTexture(G:GetIconAppearanceMask("roundedSquare", "none"))
        if rim then layer:SetVertexColor(0.13, 0.02, 0.02)
        else layer:SetVertexColor(0.61, 0.025, 0.035) end
        layer.rbCountLayer = true
    end
    place(layer, strip.front, x, y, w, h)
end

local function drawMissingCount(key, x, w, h, count, size)
    local pixel = G.mult or 1
    local width = min(w - 2, count >= 10 and ceil(size * 1.2) + 2 or size + 3)
    local height = min(h - 2, size + 2)
    local left, top = x + w - width - 1, h - height - 1
    countLayer(key, left, top, width, height, true)
    countLayer(key, left + pixel, top + pixel, width - 2 * pixel, height - 2 * pixel, false)
    -- 正文字体的数字偏上，留出顶部空间，使数字在红底上居中。
    strip:Text(key, left, top + 1, width, height - 1, tostring(count), "ffffff", size, "CENTER")
end

-- GUI2 切换主题时会更新槽位形状，但不会重算业务指定的描边档位。
local function refreshStripTheme(ui)
    if not ui.frame:IsShown() or A.stripSkin.shape ~= "theme" then return end
    for i = 1, ui.button.shown or 0 do
        local b = ui.button[i]
        local slot = b.rbSlot
        if b.rbStyle == "buff" and slot and (slot.rbEdge == MISSING_EDGE or slot.rbEdge == AMBER) then
            buffSlot(b, slot.rbTexture, slot.rbSize, slot.rbEdge)
        end
    end
end

local layoutKeys = {}
local function drawStrip(refreshLayout)
    if not strip then
        strip = canvas(G:CreateFrame(A.anchor, { allPoints = true }), 0, 0)
        strip.RefreshTheme = refreshStripTheme
        G:RegisterThemeObject(strip)
    end
    strip:Begin()
    local cfg, x, bless = A.cfg, 0, false
    local w, h = G:GetIconAppearanceSize(cfg.iconSize, A.stripSkin.shape)
    -- 小图标按比例缩小角标，保留数字大小设置的调节空间。扁平皮肤另按实际高度限制。
    local countSize = max(9, min(cfg.countSize, floor(cfg.countSize * w / 40 + 0.5), floor(h / 2)))
    local me = A.byId[A.me]
    local mine = 0
    local keys = A.visibleKeys
    if A.editLayout then
        -- YMOVE 按检查配置预留完整宽度，不能拿当前职业阵容推算，也不能改动真实统计。
        wipe(layoutKeys)
        for _, key in ipairs(A.keys) do
            if A.enabled[key] then layoutKeys[#layoutKeys + 1] = key end
        end
        keys = layoutKeys
    end
    for i, key in ipairs(keys) do
        local s, buff = A.state[key], A.buffs[key]
        if i > 1 then x = x + cfg.iconGap + ((buff.blessing and not bless) and cfg.blessingGap or 0) end
        bless = buff.blessing
        if A.editLayout then
            -- 使用无交互的图标槽，扁平皮肤也按真实中心点摆放，鼠标留给移动框。
            strip:Icon(key, x + (w - cfg.iconSize) / 2, (h - cfg.iconSize) / 2, cfg.iconSize, buff.icon)
        else
            local missing = me and A:Condition(me, key) == "missing"
            if missing then mine = mine + 1 end
            local b = strip:Button(key, x, 0, w, h, "", stripClick, "buff", nil, onStripEnter, clearTip)
            b.arg = key
            -- 自己缺少时红边优先，其他成员的临期倒计时仍保留在提示中。
            local edge = missing and MISSING_EDGE or #s.soon > 0 and AMBER
                or isDetail(key) and "color.accent.primary" or nil
            local slot = buffSlot(b, buff.icon, cfg.iconSize, edge)
            local count = #s.missing
            local dim = count > 0
            if slot.rbDimmed ~= dim then
                local light = dim and 0.62 or 1
                slot.icon:SetDesaturation(dim and 0.32 or 0)
                slot.icon:SetVertexColor(light, light, light)
                slot.rbDimmed = dim
            end
            if dim then
                drawMissingCount(key, x, w, h, count, countSize)
            end
        end
        x = x + w
    end
    if x == 0 and not A.editLayout and #A.unavailableKeys > 0 then
        -- 没有可检查的增益时，仍能从一个紧凑入口查看缺少的职业。
        x = w
        local b = strip:Button("roster", 0, 0, w, h, "", openTeam, "secondary", L.noProvider)
        if b.rbSlot then b.rbSlot:Hide() end
        local size = floor(min(w, h) * 0.72)
        strip:Icon("roster", (w - size) / 2, (h - size) / 2, size, G:GetUIIcon("list-checks"), true)
    elseif x == 0 then
        x, h = 146, 28
        local b = strip:Button("settings", 0, 0, x, h, L["view.settings"], settings, "secondary")
        if b.rbSlot and b.rbSlot:IsShown() then b.rbSlot:Hide() end
    end
    strip:Finish()
    if refreshLayout or strip.w ~= x or strip.h ~= h then
        strip.w, strip.h = x, h
        A:Fit(x, h)
    end
    if not strip.frame:IsShown() then strip.frame:Show() end
    return mine
end

local function ensurePanel()
    if header then return end
    local f = panelFrame(WIDTH, HEIGHT + HEAD)
    G:EnableEscapeClose(f, escape)
    header = canvas(f, WIDTH, HEAD)
    local content = G:CreateFrame(f, { width = WIDTH, height = HEIGHT })
    content:SetPoint("TOPLEFT", 0, -HEAD)
    body = canvas(content, WIDTH, HEIGHT)
end

local function positionPanel()
    local host = A:PanelHost()
    local f = header.frame
    if f.rbPreview ~= A.preview then
        f.rbPreview = A.preview
        f:SetFrameStrata(A.preview and "FULLSCREEN_DIALOG" or "DIALOG")
    end
    if body.lastHeight ~= body.contentHeight then
        body.lastHeight = body.contentHeight
        f:SetSize(WIDTH, HEAD + body.contentHeight)
        body.frame:SetSize(WIDTH, body.contentHeight)
    end
    local scale = host:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local left = (host:GetLeft() or 0) * scale
    local right = UIParent:GetWidth() - (host:GetRight() or 0) * scale
    local flip = right < WIDTH + 12 and left > right
    local anchor = flip and "RIGHT" or "LEFT"
    local relative = flip and "LEFT" or "RIGHT"
    local align = host ~= A.anchor and "TOP" or "BOTTOM"
    local dy = align == "BOTTOM" and HEIGHT - body.contentHeight or 0
    anchorAt(f, align .. anchor, host, align .. relative, flip and -12 or 12, dy)
    if not f:IsShown() then f:Show() end
end

function A:RefreshStrip(refreshLayout)
    if not self.showing then return end
    drawStrip(refreshLayout)
    if page then positionPanel() end
    if tipOwner then drawTip() end
end

local function startList(y, height)
    height = height or FOOT - y - 4
    if not list then
        local frame = G:CreateScrollFrame(body.frame, { width = ROW, height = height,
            childWidth = ROW, childHeight = 1, mouseWheel = true })
        list = canvas(frame.child, ROW, height)
        list.scroll = frame
    end
    place(list.scroll, body.frame, LEFT, y, ROW, height)
    if not list.scroll:IsShown() then list.scroll:Show() end
    list.h = height
    list:Begin()
end

local function endList(y)
    list:Finish()
    local h = max(y, 1)
    if list.contentH ~= h or list.viewport ~= list.h then
        G:FitScrollContent(list.scroll, h)
        list.contentH, list.viewport = h, list.h
    end
    if page.restore then
        list.scroll:SetVerticalScroll(min(page.offset or 0, max(0, h - list.h)))
        page.restore = nil
    end
end

local function hideList()
    if list and list.scroll:IsShown() then
        list:Begin()
        list:Finish()
        list.scroll:Hide()
    end
end

local function check()
    A:Check()
end

-- 点击预览名单和使用标题下拉框共用导航，查看普通增益时换人不会跳进祝福分工。
function A:SelectPreviewMember(id)
    if not A.preview or not A.byId[id] or A.me == id then return end
    local keep = page and page.view == "bless"
    if hovering then leave(hovering) end
    closeMenu()
    glow(nil)
    if page and page.bless then leaveBlessings() end
    local home = A.byId[id].officer and "team" or "mine"
    page = keep and { view = "bless", tab = "bless", bless = true } or { view = home, tab = home, restore = true }
    A:SwitchView(id)
end

local function switchMenu(b)
    if not A.preview then return end
    local choices = {}
    for i, m in ipairs(A.members) do
        local id = m.id
        choices[i] = { text = (m.officer and "★ " or "") .. groupText(m) .. "  " .. name(id) .. "  " .. A:ClassName(m.class),
            checked = id == A.me, action = function() A:SelectPreviewMember(id) end }
    end
    header:Menu(b, choices)
end

local function headerIcon(id, x, image, action, title)
    header:Button(id, x, 6, 28, 30, "", action, "flat", title)
    header:Icon(id, x + 6, 13, 16, G:GetSettingsIcon(image), true)
end

local function navButton(id, x, w, text)
    local active = page.tab == id
    local b = header:Button(id, x, 43, w, 36, text, id == "bless" and blessings or tab,
        active and "active" or "flat")
    b.arg = id
    if active then header:Fill(x, 79, w, 2, "color.accent.primary") end
end

local function drawHeader(mine)
    local reviewPage, bless = page.view == "review", page.view == "bless"
    header:Begin()
    header:Fill(1, 1, WIDTH - 2, HEAD - 1, "color.surface.header")
    header:Fill(1, HEAD - 1, WIDTH - 2, G.mult or 1, "color.border.default")
    header:Icon("title", 11, 12, 18, G:GetUIIcon("list-checks"), true)
    local titleWidth = compact and 102 or 139
    header:Text("title", 34, 5, titleWidth, 32, L["view.title"], nil, compact and 15 or 13)
    header:Text("size", 35 + titleWidth, 5, compact and 40 or 24, 32, format(L["view.size"], #A.members), MUTED, 12)
    if A.preview and not reviewPage then
        local x = compact and 180 or 201
        header:Button("identity", x, 8, 275 - x, 26, name(A.me), switchMenu,
            "select", L["view.switch"])
    end
    if bless then
        local prev = page.back
        local title = not prev and L["view.strip"] or prev.view == "review" and L["view.review"]
            or prev.view ~= prev.tab and L["view.details"] or L["view." .. prev.tab]
        header:Button("return", 277, 7, 62, 28, "< " .. Core["common.back"], back, "flat", title)
    elseif not reviewPage then
        headerIcon("check", 282, "refresh-cw", check, L["view.check"])
        headerIcon("settings", 312, "settings", settings, L["view.settings"])
    end
    headerIcon("close", 342, "x", close, L["view.close"])
    if reviewPage then
        header:Button("back", 8, 45, 74, 31, "< " .. Core["common.back"], back, "flat")
        header:Text("review", 90, 43, 196, 36, isPublish(page.kind) and L["view.publish"] or L["view.review"],
            nil, 15, "CENTER")
        if A.preview then header:Text("sim", 287, 43, 77, 36, L["view.sim"], GOLD, 12, "RIGHT") end
    else
        navButton("team", 9, 77, L["view.team"])
        navButton("mine", 86, 82, L["view.mine"] .. (mine > 0 and colored(RED, " " .. mine) or ""))
        navButton("assign", 168, 85, L["view.assign"])
        local changed = A.edit and not A:EqualPlan(A.live, A.draft, "bless")
        local labelText = L["view.bless"] .. (changed and colored(GOLD, " *") or "")
        navButton("bless", 253, 114, "")
        header:Icon("blessBuff", 264, 53, 16, A.buffs.kings.icon)
        header:Text("blessLabel", 285, 43, 80, 36, labelText, page.tab == "bless" and ACCENT or PRIMARY, 13)
    end
    header:Finish()
end

local function footer(top)
    top = top or FOOT
    body.contentHeight = top + 54
    body:Fill(1, top, WIDTH - 2, 53, "color.surface.header")
    body:Fill(1, top, WIDTH - 2, G.mult or 1, "color.border.default")
end

local function action(id, right, text, callback, secondary)
    return body:Button(id, right and RIGHT - 167 or LEFT, body.contentHeight - 44, 167, 33, text, callback,
        secondary and "secondary" or "primary")
end

local function shout(kind, arg, title, enabled, left, secondary)
    local b = action(kind, not left, title, enabled and review or nil, secondary)
    b.kind, b.arg = kind, arg
end

local function footNote(text)
    body:Text("note", LEFT, body.contentHeight - 48, 177, 41, text, MUTED, 12)
end

local function seeMine()
    local b = action("goMine", true, L["view.seeMine"], tab, true)
    b.arg = "mine"
end

local function backButton()
    body:Button("back", LEFT, 2, 91, 27, "< " .. (page.back and Core["common.back"] or L["view.team"]),
        back, "flat")
end

local function row(i, y, h, view, arg, ids, hint)
    list:Fill(0, y, ROW, G.mult or 1, "color.border.subtle")
    local b = list:Button(i, 0, y, ROW, h, "", visit, "flat", hint, rowEnter, highlight)
    b.kind, b.arg, b.ids = view, arg, ids
    list:Text("next", ROW - 13, y, 13, h, ">", MUTED, 12, "RIGHT")
end

-- 只在候选名字、宽度或字体改变时测量。名字整体进退，保留职业色和剩余人数。
local function summaryNames(ids, x, y, width, height)
    local full = names(ids, 3)
    local cached = list.text[list.nt + 1]
    local face = G:GetFont("font.family.body")
    if cached and cached.rbNames == full and cached.rbNameWidth == width and cached.rbNameFont == face then
        list:Text("summary", x, y, width, height, cached.rbFitted, MUTED, 12)
        return
    end
    local fs = list:Text("summary", x, y, width, height, full, MUTED, 12)
    local measure = fs.GetUnboundedStringWidth or fs.GetStringWidth
    for count = min(3, #ids) - 1, 0, -1 do
        if (measure(fs) or 0) <= width - 2 then break end
        setText(fs, count > 0 and names(ids, count) or L["view.leftShow"])
    end
    fs.rbNames, fs.rbFitted, fs.rbNameWidth, fs.rbNameFont = full, fs.rbText, width, face
end

local function overview(i, y, h, key, state, own)
    local missing, soon, unknown = state.missing, state.soon, state.unknown
    local shown = #missing > 0 and missing or soon
    local buff = A.buffs[key]
    row(i, y, h, own and "mineDetail" or "detail", key, shown)
    list:Icon("buff", 1, y + floor((h - 28) / 2), 28, buff.icon)
    local x = compact and 78 or 106
    list:Text("title", 36, y, x - 39, h, buff.name, nil, 13)
    if #shown > 0 then
        summaryNames(shown, x, y, (#soon > 0 and 208 or 248) - x, h)
    else
        local summary = #unknown > 0 and format(L["view.unknown"], #unknown)
            or format(L["view.covered"], state.targets, state.targets)
        list:Text("summary", x, y, 280 - x, h, summary, MUTED, 12)
    end
    local both = #missing > 0 and #soon > 0
    if #missing > 0 then
        list:Text("missing", 254, y, 67, both and h / 2 or h,
            format(own and L["view.need"] or L["view.lost"], #missing), RED, 12, "RIGHT")
    end
    if #soon > 0 then
        local top, height = y + (both and h / 2 or 0), both and h / 2 or h
        list:Text("soon", 210, top, 67, height, format(L["view.soon"], #soon), GOLD, 12, "RIGHT")
        list:Timer("time", 280, top, 41, height, soon[1], key)
    elseif #missing == 0 then
        list:Text("ok", 280, y, 41, h, #unknown == 0 and L["view.ok"] or "?",
            #unknown == 0 and MINT or MUTED, 12, "RIGHT")
    end
end

local function counts(m)
    local missing, soon, unknown = 0, 0, false
    for _, key in ipairs(A.visibleKeys) do
        local state = A:Condition(m, key)
        if state == "missing" then missing = missing + 1
        elseif state == "soon" then soon = soon + 1
        elseif state == "unknown" then unknown = true end
    end
    return missing, soon, unknown
end

local function memberCell(m, groupIndex, rowIndex, i, missing, soon, unknown)
    local x = (groupIndex % 4) * 85
    local y = floor(groupIndex / 4) * 264
    if rowIndex == 1 then
        list:Fill(x, y, 82, 24, "color.surface.header")
        list:Text("group", x, y, 82, 24, groupText(m), MUTED, 12, "CENTER")
    end
    y = y + 25 + (rowIndex - 1) * 46
    local b = list:Button(i, x, y, 82, 45, "", visit, "flat", m.id, rowEnter, highlight)
    b.arg, b.kind = m.id, "person"
    -- 每个格子只记最近一次的名字和字体，不因增益刷新反复测宽。完整跨服名仍可悬停查看。
    local text, face = name(m.id), G:GetFont("font.family.body")
    local last = list.text[list.nt + 1]
    local size = last and last.rbGridName == text and last.rbGridFont == face and last.rbGridSize
    local fs = list:Text("member", x + 2, y + 1, 78, 21, text, nil, size or 12, "CENTER")
    if not size then
        local measure = fs.GetUnboundedStringWidth or fs.GetStringWidth
        local width = measure(fs) or 0
        size = width <= 76 and 12 or max(10, floor(12 * 76 / width))
        if size < 12 then label(fs, text, nil, size, "CENTER") end
        fs.rbGridName, fs.rbGridFont, fs.rbGridSize = text, face, size
    end
    local state = missing > 0 and colored(RED, format(L["view.lost"], missing)) or ""
    if soon > 0 then state = state .. colored(GOLD, " " .. format(L["view.soon"], soon)) end
    if state == "" then state = unknown and L["view.pending"] or L["view.ok"] end
    list:Text("status", x, y + 22, 82, 20, state, unknown and MUTED or MINT, 11, "CENTER")
    return y + 45
end

local function toggleGrid()
    page.grid = not page.grid
    page.restore, page.offset = true, 0
    A:Refresh()
end

local groupCount, groupIndex = {}, {}
local function team()
    local available, gaps = #A.visibleKeys, #A.unavailableKeys
    if available + gaps == 0 then
        hideList()
        body:Text("empty", LEFT, 100, RIGHT - LEFT, 50, L["view.none"], MUTED, 13, "CENTER")
        return
    end
    local grid = available > 0 and page.grid
    local missing, soon, pending, first, y = 0, 0, 0, nil, 0
    startList(43)
    if grid then
        -- 跳过空队伍，保留真实队号。即使只有第八队也从首列开始。
        wipe(groupCount)
        for _, m in ipairs(A.members) do groupCount[m.group] = 0 end
        local col = 0
        for g = 1, 8 do
            if groupCount[g] then groupIndex[g], col = col, col + 1 end
        end
    end
    for i, m in ipairs(A.members) do
        local n, s, u = counts(m)
        if n > 0 then missing = missing + 1 end
        if s > 0 then soon = soon + 1 end
        if u then pending, first = pending + 1, first or m end
        if grid then
            groupCount[m.group] = groupCount[m.group] + 1
            y = max(y, memberCell(m, groupIndex[m.group] or 0, groupCount[m.group], i, n, s, u))
        end
    end
    local status = missing > 0 and format(L["view.people"], missing)
        or A.incomplete and L["supply.incomplete"] or gaps > 0 and format(L.noProviderCount, gaps)
        or pending > 0 and format(L["view.unknown"], pending) or L["view.allSet"]
    local caution = A.incomplete or gaps > 0 or pending > 0
    body:Text("status", LEFT, 4, 134, 36, status, missing > 0 and RED or caution and GOLD or MINT, 13)
    if soon > 0 then body:Text("soon", 148, 4, 98, 36, format(L["view.upcoming"], soon), GOLD, 12) end
    if available > 0 then
        body:Button("grid", RIGHT - 110, 6, 110, 31, grid and L["view.byBuff"] or L["view.byMember"], toggleGrid, "secondary")
    end
    if not grid then
        local h = min(53, floor(list.h / (available + gaps)))
        for i, key in ipairs(A.visibleKeys) do
            overview(i, y, h, key, A.state[key])
            y = y + h
        end
        for _, key in ipairs(A.unavailableKeys) do
            local buff, state = A.buffs[key], A.state[key]
            list:Fill(0, y, ROW, G.mult or 1, "color.border.subtle")
            list:Icon("gapIcon", 1, y + floor((h - 24) / 2), 24, buff.icon)
            list:Text("gapName", 36, y, 96, h, buff.name, MUTED, 13)
            list:Text("gapReason", 132, y, ROW - 138, h,
                format(L["supply." .. state.supply], A:ClassName(buff.class)), GOLD, 12, "RIGHT")
            y = y + h
        end
    end
    endList(y)
    if available == 0 then
        footNote(L["view.noReminder"])
        return
    elseif first then
        local single = pending == 1
        local b = body:Button("pending", LEFT, FOOT + 11, 167, 31, format(L["view.unknown"], pending),
            visit, "secondary", single and first.id or L["view.pendingHint"], single and rowEnter, single and highlight)
        b.arg, b.kind = single and first.id or nil, single and "person" or "unseen"
    else
        footNote(format(L["view.checked"], #A.members))
    end
    if A.edit then shout("all", nil, L["view.report"], missing > 0) else seeMine() end
end

local function unknownReason(m)
    if not m.online then return L["view.offline"] end
    if m.dead then return L["view.dead"] end
    if m.readReason then return L["view.read." .. m.readReason] end
    for _, key in ipairs(A.visibleKeys) do
        if m.auras[key] == false then return L["view.read.restricted"] end
    end
    return L["view.unreadable"]
end

-- 和团队页使用同一套检查范围。按人列出，避免一名队员因多个增益读不到而重复出现。
local function unseen()
    backButton()
    startList(38)
    local total, y = 0, 0
    for _, m in ipairs(A.members) do
        local _, _, pending = counts(m)
        if pending then
            total = total + 1
            row(total, y, 36, "person", m.id, nil, m.id)
            list:Text("group", 2, y, 37, 36, groupText(m), MUTED, 12)
            list:Text("member", 42, y, 164, 36, name(m.id), nil, 13)
            list:Text("reason", 211, y, 108, 36, unknownReason(m), MUTED, 12, "RIGHT")
            y = y + 36
        end
    end
    body:Text("pendingCount", 110, 2, RIGHT - 110, 27, format(L["view.unknown"], total), MUTED, 13, "RIGHT")
    if total == 0 then
        list:Text("checked", 0, 0, ROW, 60, format(L["view.checked"], #A.members), MINT, 13, "CENTER")
        y = 60
    end
    endList(y)
    footNote(L["view.excluded"])
    action("recheck", true, L["view.check"], check, true)
end

local function scope(key)
    if A.buffs[key].blessing then return L["view.byPaladin"] end
    return (key == "int" or key == "spirit") and L["view.mana"] or L["view.raid"]
end

-- 个人任务只看已发布的责任人，过滤后保持原来的临期顺序。
local tasks = {}
local function filterMine(dst, src, key)
    local n = 0
    for _, id in ipairs(src) do
        if A:Owner(A.live, A.byId[id], key) == A.me then
            n = n + 1
            dst[n] = id
        end
    end
    for i = #dst, n + 1, -1 do dst[i] = nil end
end

local function task(key)
    local s = A.state[key]
    for _, id in ipairs(s.owners) do
        if id == A.me then
            if not A.buffs[key].blessing then return s end
            local t = tasks[key]
            if not t then
                t = { missing = {}, soon = {}, unknown = {} }
                tasks[key] = t
            end
            t.targets = 0
            for _, m in ipairs(A.members) do
                if A:Owner(A.live, m, key) == A.me then t.targets = t.targets + 1 end
            end
            filterMine(t.missing, s.missing, key)
            filterMine(t.soon, s.soon, key)
            filterMine(t.unknown, s.unknown, key)
            return t
        end
    end
end

-- 就位摘要不接管鼠标，不切换已打开的页面。仅在就位检查的短暂展示期读取已汇总的数据。
local readyPanel
local readyLines, teamLost, teamSoon, myLost, mySoon, jobLost, jobSoon = {}, {}, {}, {}, {}, {}, {}
function A:HideReady()
    hide(readyPanel)
    self.readyUntil = nil
end

local function readyLine(lines, labelText, missing, soon)
    if #missing == 0 and #soon == 0 then return end
    local text = colored(MINT, labelText)
    if #missing > 0 then text = text .. "  " .. colored(RED, L.readyMissing .. " " .. table.concat(missing, L.sep)) end
    if #soon > 0 then
        text = text .. (#missing > 0 and "  ·  " or "  ") .. colored(GOLD, L.readySoon .. " " .. table.concat(soon, L.sep))
    end
    lines[#lines + 1] = text
end

function A:DrawReady()
    local me = self.byId[self.me]
    if not me or self.incomplete then return self:HideReady() end
    wipe(teamLost); wipe(teamSoon); wipe(myLost); wipe(mySoon)
    wipe(jobLost); wipe(jobSoon); wipe(readyLines)
    for _, key in ipairs(self.visibleKeys) do
        local s, buff = self.state[key], self.buffs[key].name
        if self.edit then
            if #s.missing > 0 then teamLost[#teamLost + 1] = buff .. "×" .. #s.missing end
            if #s.soon > 0 then teamSoon[#teamSoon + 1] = buff .. "×" .. #s.soon end
        end
        local status = self:Condition(me, key)
        if status == "missing" then myLost[#myLost + 1] = buff
        elseif status == "soon" then mySoon[#mySoon + 1] = buff end
        local own = task(key)
        if own then
            if #own.missing > 0 then jobLost[#jobLost + 1] = buff .. "×" .. #own.missing end
            if #own.soon > 0 then jobSoon[#jobSoon + 1] = buff .. "×" .. #own.soon end
        end
    end
    readyLine(readyLines, L["view.team"], teamLost, teamSoon)
    readyLine(readyLines, L["view.mine"], myLost, mySoon)
    readyLine(readyLines, L["view.responsible"], jobLost, jobSoon)
    if #readyLines == 0 then return self:HideReady() end
    local w = compact and 322 or 358
    if not readyPanel then
        readyPanel = canvas(panelFrame(w, 1, false), w, 1)
        readyPanel.frame:EnableMouse(false)
    end
    local ui, anchor = readyPanel, self.anchor
    local summary = table.concat(readyLines, "\n")
    if ui.frame:IsShown() and ui.summary == summary then return end
    ui.summary = summary
    ui:Begin()
    ui:Fill(1, 1, w - 2, 26, "color.surface.header")
    ui:Icon("readyIcon", 10, 6, 15, G:GetUIIcon("list-checks"), true)
    ui:Text("readyTitle", 31, 1, w - 155, 25, L["view.readyTitle"], PRIMARY, 12)
    ui:Text("readyLocal", w - 122, 1, 112, 25, L["view.sim"], MUTED, 11, "RIGHT")
    local fs = ui:Text("readySummary", 10, 34, w - 20, 0, summary, PRIMARY, 13, "LEFT", true)
    ui:Finish()
    local h = ceil(fs:GetStringHeight()) + 42
    local f = ui.frame
    if ui.h ~= h then ui.h = h; f:SetSize(w, h) end
    local bottom = anchor:GetBottom()
    local below = not bottom or bottom * anchor:GetEffectiveScale() >= (h + 8) * f:GetEffectiveScale()
    if f.rbPreview ~= self.preview then
        f.rbPreview = self.preview
        f:SetFrameStrata(self.preview and "FULLSCREEN_DIALOG" or "DIALOG")
    end
    anchorAt(f, below and "TOP" or "BOTTOM", anchor, below and "BOTTOM" or "TOP", 0, below and -6 or 6)
    if not f:IsShown() then f:Show() end
end

local function simulate(b)
    if A.preview then A:Simulate(b.arg, b.kind == "soon") end
end

local function detailRows(key, ids, y, kind, mine)
    if #ids == 0 then return y end
    local soon, missing = kind == "soon", kind == "missing"
    local title = soon and format(L["view.expires"], #ids, A.cfg.threshold)
        or format(missing and L["view.missing"] or L["view.unknown"], #ids)
    local color = soon and GOLD or missing and RED or MUTED
    list:Fill(0, y, ROW, 27, "color.surface.header")
    list:Text("section", 5, y, 210, 27, title, color, 12)
    if A.preview and (soon or missing) then
        local caption = soon and L["view.simRenew"] or L["view.simFill"]
        if mine and #ids < #A.state[key][kind] then caption = format(L["view.whole"], caption) end
        local b = list:Button(kind, ROW - 125, y, 125, 27, caption, simulate, "flat")
        b.arg, b.kind = key, kind
    end
    y = y + 27
    for i, id in ipairs(ids) do
        local m = A.byId[id]
        row(i, y, 34, "person", id, nil, id)
        list:Text("group", 2, y, 37, 34, groupText(m), MUTED, 12)
        list:Text("member", 40, y, 119, 34, name(id) .. (id == A.me and L["view.self"] or ""), nil, 13)
        local info = not mine and A.buffs[key].blessing and name(A:Owner(A.live, m, key)) or A:ClassName(m.class)
        list:Text("info", 161, y, (soon or missing) and 96 or 74, 34, info, MUTED, 12)
        if soon then
            list:Timer("time", 264, y, 57, 34, id, key)
        elseif missing then
            list:Text("status", 259, y, 62, 34, L["view.absent"], color, 12, "RIGHT")
        else
            list:Text("status", 237, y, 84, 34, unknownReason(m), color, 12, "RIGHT")
        end
        y = y + 34
    end
    return y
end

local function detail()
    local key, mine = page.arg, page.view == "mineDetail"
    local buff, state = A.buffs[key], mine and task(key) or A.state[key]
    local n, soon = #state.missing, #state.soon
    local eligible = state.targets - #state.unknown
    page.glow = state.missing
    backButton()
    body:Icon("buff", LEFT, 34, 38, buff.icon)
    body:Text("title", 60, 29, 141, 24, buff.name, nil, 16)
    body:Text("scope", 206, 29, 158, 24, mine and L["view.responsible"] or scope(key), MUTED, 12, "RIGHT")
    body:Text("label", 60, 53, 305, 21, buff.label, MUTED, 12)
    body:Text("owner", LEFT, 77, 209, 27, format(L["view.owner"], mine and name(A.me) or ownerText(state)), MUTED, 12)
    local coverage = eligible > 0 and format(L["view.covered"], eligible - n, eligible) or L["view.noData"]
    body:Text("covered", 223, 77, 141, 27, coverage, eligible == 0 and MUTED or n > 0 and PRIMARY or MINT, 12, "RIGHT")
    startList(107)
    local y = detailRows(key, state.missing, 0, "missing", mine)
    y = detailRows(key, state.soon, y, "soon", mine)
    y = detailRows(key, state.unknown, y, "unknown", mine)
    if y == 0 then list:Text("clear", 0, 0, ROW, 75, L["view.noSoon"], MINT, 13, "CENTER") end
    endList(y)
    if not A.edit then
        footNote(L["view.valid"])
        seeMine()
    else
        if soon > 0 then
            local caption = L["view.renew"]
            if mine and soon < #A.state[key].soon then caption = format(L["view.whole"], caption) end
            shout("renew", key, caption, true, n > 0, n > 0)
        else
            footNote(n > 0 and L["view.onlyLost"] or L["view.noReminder"])
        end
        if n > 0 then
            local caption = format(L["view.remind"], buff.name)
            if mine and n < #A.state[key].missing then caption = format(L["view.whole"], caption) end
            shout("one", key, caption, true)
        end
    end
end

local lost, expiring, good = {}, {}, {}
local function classify(m)
    wipe(lost)
    wipe(expiring)
    wipe(good)
    local unknown = false
    for _, key in ipairs(A.visibleKeys) do
        local state = A:Condition(m, key)
        if state == "missing" then
            lost[#lost + 1] = key
        elseif state == "soon" then
            local i = #expiring + 1
            while i > 1 and m.auras[expiring[i - 1]] > m.auras[key] do
                expiring[i] = expiring[i - 1]
                i = i - 1
            end
            expiring[i] = key
        elseif state == "ok" then
            good[#good + 1] = A.buffs[key].name
        elseif state == "unknown" then unknown = true end
    end
    return unknown
end

local function personalRows(m, keys, y, soon)
    if soon and #keys > 0 then
        list:Text("expires", 1, y, ROW, 27, format(L["view.expiringItems"], #keys, A.cfg.threshold), GOLD, 12)
        y = y + 27
    end
    for _, key in ipairs(keys) do
        local buff = A.buffs[key]
        local state = A.state[key]
        row(key, y, 42, "detail", key, soon and state.soon or state.missing)
        list:Icon("buff", 2, y + 7, 28, buff.icon)
        local ownerX = compact and 80 or 110
        list:Text("title", 39, y, ownerX - 42, 42, buff.name, nil, 13)
        list:Text("owner", ownerX, y, 251 - ownerX, 42, format(L["view.owner"], name(A:Owner(A.live, m, key))), MUTED, 12)
        if soon then
            list:Timer("time", 263, y, 58, 42, m.id, key)
        else
            list:Text("status", 253, y, 68, 42, L["view.absent"], RED, 12, "RIGHT")
        end
        y = y + 42
    end
    return y
end

local function myTasks(y)
    list:Fill(0, y, ROW, 29, "color.surface.header")
    list:Text("tasks", 6, y, ROW - 12, 29, L["view.responsible"], ACCENT, 13)
    y = y + 29
    local any = false
    for _, key in ipairs(A.visibleKeys) do
        local state = task(key)
        if state then
            overview("task" .. key, y, 45, key, state, true)
            y, any = y + 45, true
        end
    end
    if not any then
        list:Text("empty", 0, y, ROW, 54, L["view.noTasks"], MUTED, 13, "CENTER")
        y = y + 54
    end
    return y
end

local function person()
    local mine = page.view == "mine"
    local m = A.byId[mine and A.me or page.arg]
    local top = mine and 0 or 28
    if not mine then backButton() end
    local spec = A:SpecName(m)
    local details = groupText(m) .. " · " .. (spec ~= "" and spec or A:ClassName(m.class))
    body:Text("name", LEFT, top, 183, 46, name(m.id) .. (m.id == A.me and L["view.self"] or ""), nil, 16)
    body:Text("info", 197, top, 167, 46, details, MUTED, 12, "RIGHT")
    startList(top + 46)
    local unknown = classify(m)
    local y = 0
    if unknown then
        list:Text("unknown", 0, 16, ROW, 60, L["view.unseen"], MUTED, 13, "CENTER", true)
        y = 76
    else
        y = personalRows(m, lost, y, false)
        y = personalRows(m, expiring, y, true)
        if #good > 0 or y == 0 then
            local text = #good > 0 and format(L["view.have"], table.concat(good, L["view.sep"])) or L["view.none"]
            local fs = list:Text("covered", 1, y + 10, ROW - 2, 90, text, MINT, 12, "LEFT", true)
            y = y + ceil(fs:GetStringHeight()) + 22
        end
    end
    if mine then y = myTasks(y) end
    endList(y)
    if unknown then
        footNote(unknownReason(m))
        action("recheck", true, L["view.check"], check, true)
        return
    end
    if mine and #expiring > 0 then
        shout("renewMe", nil, L["view.askRenew"], true, true, #lost > 0)
    else
        footNote(#lost > 0 and format(L["view.items"], #lost) or #expiring > 0
            and format(L["view.soon"], #expiring) or L["view.noReminder"])
    end
    if mine then
        if #lost > 0 then shout("me", nil, L["view.ask"], true) end
    elseif A.edit then
        shout("who", m.id, L["view.reportOne"], #lost > 0)
    else
        action("return", true, Core["common.back"], back, true)
    end
end

local function setProvider(key, id)
    if not A.edit or not A.enabled[key] or (id and not A:CanCast(A.byId[id], key)) then return end
    A.draft.regular[key], A.draft.pins[key] = id, id and true or nil
    A:Refresh()
    A:Notify(id and format(L["view.pinned"], name(id)) or L["view.cleared"])
end

local function providerMenu(b)
    if not A.edit then return end
    local key = b.arg
    local current = A.draft.regular[key]
    local items = { { text = L["view.vacant"], checked = not current, action = function() setProvider(key) end } }
    for _, m in ipairs(A.members) do
        if A:CanCast(m, key) then
            local id = m.id
            items[#items + 1] = { text = groupText(m) .. "  " .. name(id), checked = id == current,
                action = function() setProvider(key, id) end }
        end
    end
    body:Menu(b, items)
end

local function pin(b)
    local key = b.arg
    if not A.edit or not A.draft.regular[key] then return end
    local pins = A.draft.pins
    pins[key] = not pins[key] or nil
    A:Refresh()
end

local function auto()
    if not A.edit then return end
    local new = A:BuildPlan(A.draft, true)
    A.draft.regular, A.draft.pins = new.regular, new.pins
    A:Refresh()
    A:Notify(L["view.autoDone"])
end

local function assign()
    local plan = A.edit and A.draft or A.live
    local count, open = 0, 0
    local changed = A.edit and not A:EqualPlan(A.live, A.draft, "regular")
    body:Text("status", LEFT, 4, 186, 35, changed and L["view.draft"] or L["view.current"], nil, 14)
    for _, key in ipairs(A.visibleKeys) do
        local buff = A.buffs[key]
        if not buff.blessing then
            local id, locked = plan.regular[key], plan.pins[key]
            local y = 44 + count * 54
            body:Fill(LEFT, y, RIGHT - LEFT, G.mult or 1, "color.border.subtle")
            body:Icon(key, LEFT, y + 13, 28, buff.icon)
            local scopeX, pickerX = compact and 94 or 122, compact and 170 or 200
            body:Text("buff", 49, y, scopeX - 51, 54, buff.name, nil, 13)
            body:Text("scope", scopeX, y, pickerX - scopeX - 2, 54, scope(key), MUTED, 12)
            local owner = id and name(id) or colored(GOLD, L["view.vacant"])
            if A.edit then
                local member = id and A.byId[id]
                local b = body:Button(key, pickerX, y + 11, 328 - pickerX, 32, owner, providerMenu, "select",
                    member and member.short ~= member.name and not A.preview and id or nil)
                b.arg = key
                local lock = body:Button("pin" .. key, 333, y + 11, 31, 32, "", id and pin or nil,
                    locked and "active" or "flat", locked and L["view.unlock"] or L["view.lock"])
                lock.arg = key
                body:Icon("pin", 340, y + 19, 16, G:GetSettingsIcon(locked and "lock" or "unlock"), true)
            else
                body:Text("owner", pickerX, y, RIGHT - pickerX, 54, owner, nil, 13, "RIGHT")
            end
            if not id then open = open + 1 end
            count = count + 1
        end
    end
    footer(min(FOOT, 50 + max(count, 2) * 54))
    if count == 0 then
        body:Text("empty", LEFT, 100, RIGHT - LEFT, 50, L["view.noRegular"], MUTED, 13, "CENTER")
    else
        body:Text("gaps", 199, 4, 165, 35, open > 0 and format(L["view.gaps"], open) or L["view.assigned"],
            open > 0 and GOLD or MINT, 12, "RIGHT")
    end
    if A.edit then
        action("auto", false, L["view.auto"], count > 0 and auto or nil, true)
        shout("regular", nil, L["view.publishRegular"], count > open)
    else
        footNote(L["view.officers"])
        seeMine()
    end
end

local function channelName(p)
    return L["view." .. p.channel] or L.groupChannel
end

local function recipientMenu(button)
    local source, items = page, {}
    local function add(id)
        items[#items + 1] = { text = id and format(L.whisper, name(id)) or channelName(source),
            checked = source.recipient == id, action = function()
                if page ~= source or stale(source) then return end
                local text, signature = A:Message(source.kind, source.arg, id)
                if text == "" then return end
                source.recipient, source.text, source.signature = id, text, signature
                source.restore, source.offset = true, 0
                A:Refresh()
            end }
    end
    add(nil)
    for _, id in ipairs(A:ReminderOwners(page.kind, page.arg)) do add(id) end
    body:Menu(button, items)
end

local function drawReview()
    local kind, recipient = page.kind, page.recipient
    local outdated, latest = stale(page)
    local publish = isPublish(kind)
    local renew = kind == "renew" or kind == "renewMe"
    local hint = outdated and L["view.stale"] or publish and (A.preview and L["view.simPublish"] or L["view.livePublish"])
        or recipient and L.whisperHint or (renew and L["view.renewHint"] or L["view.missingHint"])
    local channel = recipient and format(L.whisper, name(recipient)) or channelName(page)
    body:Text("to", LEFT, 6, 70, 30, L["view.to"], MUTED, 12)
    if page.canWhisper then
        body:Button("recipient", 86, 6, RIGHT - 86, 30, channel, not outdated and recipientMenu or nil, "select")
    else
        body:Text("channel", 86, 6, RIGHT - 86, 30, channel, PRIMARY, 13, "RIGHT")
    end
    -- 短喊话只占实际需要的高度。长分工保留滚动，发送按钮始终可见。
    startList(52, page.messageHeight or 36)
    local fs = list:Text("message", 9, 5, ROW - 16, 0, page.text, outdated and MUTED or PRIMARY, 14, "LEFT", true)
    local height = ceil(fs:GetStringHeight()) + 12
    page.messageHeight = min(185, max(36, height))
    if list.h ~= page.messageHeight then
        list.h = page.messageHeight
        place(list.scroll, body.frame, LEFT, 52, ROW, list.h)
    end
    endList(height)
    body:Fill(LEFT - 2, 44, RIGHT - LEFT + 4, list.h + 16, "color.surface.sunken")
    local update = outdated and latest and latest ~= "" and not publish
    local top = list.h + 66
    if update then body:Button("updateReview", RIGHT - 110, top + 6, 110, 28,
        L["view.updatePreview"], updateReview, "secondary") end
    body:Text("notice", LEFT, top, RIGHT - LEFT - (update and 119 or 0), 46, hint,
        outdated and RED or MUTED, 12, "LEFT", true)
    footer(top + 50)
    local caption
    if A.preview then
        caption = publish and L["view.testPublish"] or recipient and L["view.testWhisper"] or L["view.testSend"]
    else
        caption = publish and L["view.confirmPublish"] or recipient and L["view.confirmWhisper"] or L["view.confirmSend"]
    end
    action("cancel", false, Core["common.cancel"], back, true)
    action("confirm", true, caption, not outdated and confirm or nil)
end

local function checkPage()
    if not page then return end
    local view, arg = page.view, page.arg
    if (view == "detail" or view == "mineDetail") and
        (not A.state[arg] or A.state[arg].targets == 0 or (view == "mineDetail" and not task(arg))) then
        page = { view = page.tab, tab = page.tab, restore = true }
    elseif (view == "person" and not A.byId[arg]) or (view == "mine" and not A.byId[A.me]) then
        page = { view = "team", tab = "team", restore = true }
    end
end

local function hidePanel()
    hideList()
    hide(body)
    hide(header)
end

function A:Render(aurasOnly)
    if not self.anchor or not (self.active or self.preview) then return self:HideView() end
    checkPage()
    local mine = drawStrip()
    -- 分工表仅依赖名单和方案。补齐或到期只改变常驻条、个人缺口及悬停提示。
    if aurasOnly and page and (page.view == "bless" or page.view == "assign") then
        if header.mine ~= mine then
            drawHeader(mine)
            header.mine = mine
        end
    elseif page then
        ensurePanel()
        drawHeader(mine)
        header.mine = mine
        if not body.frame:IsShown() then body.frame:Show() end
        body:Begin()
        body.contentHeight = HEIGHT
        local view = page.view
        if view == "bless" then
            hideList()
            self:DrawBlessings(body)
        elseif view == "assign" then
            hideList()
            assign()
        elseif view == "review" then
            drawReview()
        else
            footer()
            if view == "team" then team()
            elseif view == "unseen" then unseen()
            elseif view == "person" or view == "mine" then person()
            else detail() end
        end
        body:Finish()
        positionPanel()
    else
        hidePanel()
    end
    if tipOwner then drawTip() end
    highlight()
    requestClock()
end

function A:HideView()
    self:HideReady()
    closeMenu()
    if hovering then leave(hovering) end
    if page and page.bless then leaveBlessings() end
    page = nil
    clearTip()
    hidePanel()
    hide(strip)
    wipe(tasks)
    wipe(selected)
    glow(nil)
    requestClock()
end
