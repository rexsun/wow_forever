local YUI = _G.YUI
local GUI2 = YUI and YUI.GUI2
if not (GUI2 and GUI2.Form) then return end

local Picker = {}
GUI2.ColorPicker = Picker
local LIMIT, UNDO_LIMIT = 10, 30
local floor, min, max = math.floor, math.min, math.max
local unpack = unpack or table.unpack

local function T(key)
    return YUI.Locale:Get("Core")[key]
end

local function Clamp(value, upper)
    value = tonumber(value) or 0
    if value ~= value then value = 0 end
    return max(0, min(upper or 1, value))
end

local function Copy(c)
    return { c[1], c[2], c[3], c[4] }
end

local function Color(r, g, b, a)
    return { Clamp(r), Clamp(g), Clamp(b), a == nil and 1 or Clamp(a) }
end

local function Byte(value)
    return floor(Clamp(value) * 255 + 0.5)
end

local function Hex(c)
    return string.format("%02X%02X%02X", Byte(c[1]), Byte(c[2]), Byte(c[3]))
end

local function Same(a, b, hasAlpha)
    return Byte(a[1]) == Byte(b[1]) and Byte(a[2]) == Byte(b[2]) and Byte(a[3]) == Byte(b[3])
        and (hasAlpha == false or floor(a[4] * 100 + 0.5) == floor(b[4] * 100 + 0.5))
end

local function RGBToHSV(r, g, b, previousHue)
    local hi, lo = max(r, g, b), min(r, g, b)
    local delta, h = hi - lo, previousHue or 0
    if delta > 0 then
        if hi == r then h = ((g - b) / delta) % 6
        elseif hi == g then h = (b - r) / delta + 2
        else h = (r - g) / delta + 4 end
        h = h / 6
    end
    return h, hi == 0 and 0 or delta / hi, hi
end

local function HSVToRGB(h, s, v)
    h = (h % 1) * 6
    local segment, f = floor(h), h % 1
    local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    if segment == 0 then return v, t, p end
    if segment == 1 then return q, v, p end
    if segment == 2 then return p, v, t end
    if segment == 3 then return p, q, v end
    if segment == 4 then return t, p, v end
    return v, p, q
end

local function ParseHex(text, a)
    text = tostring(text or ""):match("^%s*#?(%x%x%x%x%x%x)%s*$")
    if not text then return nil end
    return Color(tonumber(text:sub(1, 2), 16) / 255,
        tonumber(text:sub(3, 4), 16) / 255, tonumber(text:sub(5, 6), 16) / 255, a)
end

local function Valid(c)
    if type(c) ~= "table" then return false end
    for i = 1, 4 do
        if type(c[i]) ~= "number" or c[i] ~= c[i] or c[i] < 0 or c[i] > 1 then return false end
    end
    return true
end

-- This account-level library belongs to the loaded core, never to a profile.
function Picker:GetLibrary()
    local global = YUI.DB and YUI.DB:GetGlobal(YUI.CoreMode == "suite" and "suite" or YUI.ProductId)
    if not global then return nil end
    if type(global.colorPicker) ~= "table" then global.colorPicker = {} end
    local library = global.colorPicker
    if library ~= self.library then
        for _, field in ipairs({ "favorites", "recent", "removed" }) do
            local source, clean = library[field], {}
            if type(source) == "table" then
                local limit = field == "removed" and UNDO_LIMIT or LIMIT
                for _, c in ipairs(source) do
                    if Valid(c) and #clean < limit then
                        local copy = Copy(c)
                        if field == "removed" then copy.index = max(1, floor(Clamp(c.index or 1, LIMIT))) end
                        clean[#clean + 1] = copy
                    end
                end
            end
            library[field] = clean
        end
        self.library = library
    end
    return library
end

function Picker:AddFavorite(c)
    local db = self:GetLibrary()
    if not db then return false end
    for _, old in ipairs(db.favorites) do if Same(old, c, self.hasAlpha) then return false end end
    if #db.favorites >= LIMIT then return false end
    db.favorites[#db.favorites + 1] = Copy(c)
    return true
end

function Picker:RemoveFavorite(index)
    local db = self:GetLibrary()
    if not db or not db.favorites[index] then return false end
    local c = table.remove(db.favorites, index)
    c.index = index
    db.removed[#db.removed + 1] = c
    if #db.removed > UNDO_LIMIT then table.remove(db.removed, 1) end
    return true
end

function Picker:UndoRemove()
    local db = self:GetLibrary()
    local c = db and db.removed[#db.removed]
    if not c then return false end
    for _, old in ipairs(db.favorites) do
        if Same(old, c, true) then table.remove(db.removed); return true end
    end
    if #db.favorites >= LIMIT then return false, "full" end
    table.remove(db.removed)
    table.insert(db.favorites, min(c.index or (#db.favorites + 1), #db.favorites + 1), Copy(c))
    return true
end

function Picker:RecordRecent(c)
    local db = self:GetLibrary()
    if not db then return end
    for i = #db.recent, 1, -1 do
        if Same(db.recent[i], c, true) then table.remove(db.recent, i) end
    end
    table.insert(db.recent, 1, Copy(c))
    if #db.recent > LIMIT then table.remove(db.recent) end
end

function Picker:IsShown()
    return self.owner ~= nil
end

-- Keep the originating controls alive while their live setters update the view.
-- At most one rebuild per settings container; no polling timer is needed.
function Picker:DeferRefresh(container, refresh)
    if not container then return false end
    local parent = self.owner or self.closingOwner
    while parent do
        if parent == container then
            self.deferredRefresh = self.deferredRefresh or {}
            self.deferredRefresh[container] = refresh
            return true
        end
        parent = parent.GetParent and parent:GetParent()
    end
    return false
end

function Picker:SetSample(r, g, b, a, keepHSV, forcePreview)
    if not self.owner then return end
    r, g, b = Clamp(r), Clamp(g), Clamp(b)
    a = self.hasAlpha and Clamp(a == nil and self.value[4] or a) or 1
    local c = self.value
    if self.mode and self.mode ~= "custom" then
        r, g, b = c[1], c[2], c[3]
        if self.mode == "state" then a = c[4] end
    end
    local changed = forcePreview or c[1] ~= r or c[2] ~= g or c[3] ~= b or c[4] ~= a or self.emittedMode ~= self.mode
    c[1], c[2], c[3], c[4] = r, g, b, a
    if not keepHSV then self.h, self.s, self.v = RGBToHSV(r, g, b, self.h) end
    if self.frame then self:Refresh() end
    self.emittedMode = self.mode
    if changed and self.preview then self.preview(r, g, b, a, self.mode) end
end

function Picker:SetMode(mode)
    if not self.owner or not self.modes or self.mode == mode then return false end
    local allowed = false
    for _, option in ipairs(self.modes) do if option.value == mode then allowed = true end end
    if not allowed or not self:FlushInputs() then return false end
    self.mode, self.drag = mode, nil
    self.frame:SetScript("OnUpdate", nil)
    if mode ~= "custom" then
        local color = self.resolveColor and self.resolveColor(mode)
        if not color and mode == "class" then color = { GUI2:GetColor("color.class.primary") } end
        if mode == "state" then self.stateColorKnown = color ~= nil end
        if color then
            self.value[1], self.value[2], self.value[3] = color[1], color[2], color[3]
            if mode == "state" then self.value[4] = self.hasAlpha and (color[4] or 1) or 1 end
        end
    end
    self:SetSample(unpack(self.value))
    return true
end

function Picker:Close(action)
    if not self.owner then return false end
    if action == "confirm" and self.frame and not self:FlushInputs() then return false end
    local callback = action == "confirm" and self.commit
        or action ~= "abandon" and self.cancel or nil
    local owner, c = self.owner, self.value
    local onClose = self.onClose
    self.closingOwner = owner
    self.owner, self.preview, self.commit, self.cancel = nil, nil, nil, nil
    self.onClose = nil
    self.drag = nil
    if self.frame then
        self.frame:SetScript("OnUpdate", nil)
        self.frame:StopMovingOrSizing()
        self.frame:Hide()
    end
    if action == "confirm" and (not self.mode or self.mode == "custom") then self:RecordRecent(c) end
    if action == "abandon" then owner.gui2ColorPreviewActive = false end
    if callback then callback() end
    if onClose then onClose(action) end
    self.modes, self.mode, self.emittedMode, self.resolveColor, self.originalMode = nil, nil, nil, nil, nil
    self.stateLabel, self.stateDynamic = nil, nil
    local deferred = self.deferredRefresh
    self.deferredRefresh, self.closingOwner = nil, nil
    if action ~= "abandon" and deferred then
        for container, refresh in pairs(deferred) do
            if container:IsVisible() then refresh() end
        end
    end
    return true
end

local function Texture(parent, layer)
    return GUI2:CreateTexture(parent, { layer = layer or "ARTWORK" })
end

local function Gradient(texture, direction, r1, g1, b1, a1, r2, g2, b2, a2)
    texture:SetColorTexture(1, 1, 1, 1)
    texture:SetGradient(direction, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
end

local quadrants = {
    {"TOPLEFT", "CENTER", 0}, {"TOP", "RIGHT", 1/6},
    {"LEFT", "BOTTOM", 1/2}, {"CENTER", "BOTTOMRIGHT", 2/3},
}

local function SymbolShown(mark)
    return mark[1]:IsShown()
end

-- Use the fill's own mask and draw under its rim. A full red backing would
-- tint the other three corners wherever the mask has fractional coverage.
function GUI2:SetDynamicColorSwatch(parent, region, shown)
    local mark = parent.gui2DynamicColorSwatch
    if not mark then
        if not shown then return end
        mark = { IsShown = SymbolShown, shown = true }
        parent.gui2DynamicColorSwatch = mark
        for i, quadrant in ipairs(quadrants) do
            local texture = Texture(parent)
            texture:SetPoint("TOPLEFT", region, quadrant[1], 0, 0)
            texture:SetPoint("BOTTOMRIGHT", region, quadrant[2], 0, 0)
            texture:SetColorTexture(HSVToRGB(quadrant[3], 0.8, 1))
            if self.AddCornerLayer then self:AddCornerLayer(parent, texture) end
            mark[i] = texture
        end
    end
    if mark.shown == shown then return end
    mark.shown = shown
    for i = 1, #mark do mark[i]:SetShown(shown) end
end

local function Label(parent, text, x, y)
    local label = GUI2:CreateText(parent, text, "font.size.sm", "color.text.secondary")
    label:SetPoint("TOPLEFT", x, -y)
    return label
end

local function Hint(frame, key)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(T(key), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Checker(parent, width, height, bounds)
    local cells = {}
    bounds = bounds or parent
    -- A fixed, bounded grid; created once and reused with the popup.
    for y = 0, math.ceil(height / 8) - 1 do
        for x = 0, math.ceil(width / 8) - 1 do
            local t = Texture(parent, "BACKGROUND")
            t:SetPoint("TOPLEFT", bounds, "TOPLEFT", x * 8, -y * 8)
            -- Only the last column/row absorbs the fractional pixel correction.
            local x2, y2 = (x + 1) * 8, (y + 1) * 8
            local right, bottom = x2 >= width, y2 >= height
            local corner = bottom and (right and "BOTTOMRIGHT" or "BOTTOMLEFT")
                or (right and "TOPRIGHT" or "TOPLEFT")
            t:SetPoint("BOTTOMRIGHT", bounds, corner, right and 0 or x2, bottom and 0 or -y2)
            GUI2:SetTexturePaintKey(t, (x + y) % 2 == 0 and "color.control.bg" or "color.border.default")
            cells[#cells + 1] = t
        end
    end
    return cells
end

local function SetCheckerShown(sample, shown)
    if sample.checkerShown == shown then return end
    sample.checkerShown = shown
    for _, cell in ipairs(sample.checker) do cell:SetShown(shown) end
end

-- Texture-backed corners keep the source anchors. Snap the shared reference
-- for the mask, checker and one-pixel rim without changing mouse hit bounds.
local function LayoutSwatch(sample)
    local t = sample.texture
    if GUI2:ResolveCorners(sample) <= 0 then
        if sample.snapX then
            t:ClearAllPoints()
            t:SetAllPoints(sample)
            sample.snapX = nil
        end
        return
    end
    local x, y = GUI2:GetPixelOriginCorrection(sample)
    local scale = GUI2:GetPixelLayoutScale(sample)
    local w, h = sample:GetWidth(), sample:GetHeight()
    local right = x + GUI2:SnapLayoutBoundary(sample, w, scale) - w
    local top = y + GUI2:SnapLayoutBoundary(sample, h, scale) - h
    if sample.snapX == x and sample.snapY == y and sample.snapRight == right and sample.snapTop == top then return end
    sample.snapX, sample.snapY, sample.snapRight, sample.snapTop = x, y, right, top
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", sample, "TOPLEFT", x, top)
    t:SetPoint("BOTTOMRIGHT", sample, "BOTTOMRIGHT", right, y)
end

local function Swatch(parent, width, height)
    parent.texture = Texture(parent)
    parent.texture:SetAllPoints()
    parent.checker = Checker(parent, width, height, parent.texture)
    parent.checkerShown = true
    if GUI2.InitTextureCorners then
        parent.gui2PixelOutline = true
        GUI2:InitTextureCorners(parent, parent.texture, nil, "control")
        if GUI2.AddCornerLayer then
            for _, cell in ipairs(parent.checker) do GUI2:AddCornerLayer(parent, cell) end
        end
        if parent.gui2CornerTexture then
            parent.UpdateGUI2PixelLayout = LayoutSwatch
            if not parent.gui2Borders then parent.RefreshTheme = LayoutSwatch end
            LayoutSwatch(parent)
        end
    end
end

local function FinishMove(frame)
    frame:StopMovingOrSizing()
    if not (frame.current.gui2StaticCorners and frame.current.gui2StaticCorners.active) then return end
    LayoutSwatch(frame.original)
    LayoutSwatch(frame.current)
    for _, row in pairs(frame.rows) do
        for _, b in ipairs(row) do if b:IsShown() then LayoutSwatch(b) end end
    end
end

local function Button(parent, text, x, y, width, callback, tone)
    local b = GUI2.Form:CreateButton(parent, { text = text, width = width, height = 26, tone = tone or "default", onClick = callback })
    b:SetPoint("TOPLEFT", x, -y)
    return b
end

function Picker:ApplyInput(input)
    if not self.owner or self.refreshing or not input.dirty then return true end
    if self.mode == "state" or self.mode == "class" and input.channel ~= 4 then input.dirty = nil; return true end
    local c
    if input.channel == "hex" then
        c = ParseHex(input:GetText(), self.value[4])
    else
        local n = tonumber(input:GetText())
        local upper = input.channel == 4 and 100 or 255
        if n and n == n and n >= 0 and n <= upper then
            c = Copy(self.value)
            c[input.channel] = n / upper
        end
    end
    if not c then
        GUI2:SetBorderColor(input.gui2Bg, "color.border.accent")
        self:SetMessage(T("color.picker.invalid"))
        return false
    end
    input.dirty = nil
    self:SetMessage("")
    self:SetSample(unpack(c))
    return true
end

function Picker:FlushInputs()
    for _, input in ipairs(self.frame.inputs) do
        if not self:ApplyInput(input) then input:SetFocus(); return false end
    end
    return true
end

function Picker:SampleCursor()
    local target = self.drag
    if not target or not self.owner then return end
    local x, y = GetCursorPosition()
    local scale = target:GetEffectiveScale()
    x = Clamp((x / scale - target:GetLeft()) / target:GetWidth())
    y = Clamp((y / scale - target:GetBottom()) / target:GetHeight())
    if target.channel == "sv" then self.s, self.v = x, y
    elseif target.channel == "hue" then self.h = min(1 - y, 0.999999)
    else
        self:SetSample(self.value[1], self.value[2], self.value[3], x, true)
        return
    end
    local r, g, b = HSVToRGB(self.h, self.s, self.v)
    self:SetSample(r, g, b, self.value[4], true)
end

function Picker:GetFrame()
    if self.frame then return self.frame end
    local frame = GUI2:CreatePanel(UIParent, { width = 360, height = 370,
        surface = "color.surface.popup", border = "color.popup.border", hidden = true })
    self.frame = frame
    frame:SetFrameStrata("TOOLTIP")
    frame:SetFrameLevel(9800)
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    local title = GUI2:CreateButtonFrame(frame, { width = 315, height = 34 })
    title:SetPoint("TOPLEFT", 0, 0)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnDragStart", function() frame:StartMoving() end)
    title:SetScript("OnDragStop", function() FinishMove(frame) end)
    frame.title = GUI2:CreateText(title, T("color.picker.title"), "font.size.md", "color.text.accent")
    frame.title:SetPoint("TOPLEFT", 14, -10)
    frame.close = GUI2:CreateCloseButton(frame, function() self:Close("cancel") end)
    frame.close:SetPoint("TOPRIGHT", -8, -8)
    GUI2:EnableEscapeClose(frame, function() self:Close("cancel") end)
    frame:SetScript("OnHide", function()
        self:Close("cancel")
        GameTooltip:Hide()
    end)

    local function Pad(channel, x, y, width, height)
        local pad = GUI2:CreateButtonFrame(frame, { width = width, height = height })
        pad.channel = channel
        pad:SetPoint("TOPLEFT", x, -y)
        pad:SetScript("OnMouseDown", function(_, button)
            if self.mode == "state" or self.mode == "class" and channel ~= "alpha" then return end
            if button ~= "LeftButton" or not self:FlushInputs() then return end
            for _, input in ipairs(frame.inputs) do input:ClearFocus() end
            self.drag = pad
            self:SampleCursor()
            frame:SetScript("OnUpdate", function()
                if not self.owner or not IsMouseButtonDown("LeftButton") then
                    self.drag = nil
                    frame:SetScript("OnUpdate", nil)
                    return
                end
                self:SampleCursor()
            end)
        end)
        pad:SetScript("OnMouseUp", function()
            self.drag = nil
            frame:SetScript("OnUpdate", nil)
        end)
        return pad
    end

    frame.sv = Pad("sv", 14, 38, 180, 132)
    frame.hue = Pad("hue", 202, 38, 14, 132)
    frame.alpha = Pad("alpha", 14, 232, 332, 12)
    Checker(frame.alpha, 332, 12)
    frame.alpha.texture = Texture(frame.alpha)
    frame.alpha.texture:SetAllPoints()
    Hint(frame.alpha, "color.picker.alpha_hint")
    frame.sv.texture = Texture(frame.sv, "BACKGROUND")
    frame.sv.texture:SetAllPoints()
    local white = Texture(frame.sv)
    white:SetAllPoints()
    Gradient(white, "HORIZONTAL", 1, 1, 1, 1, 1, 1, 1, 0)
    local black = Texture(frame.sv, "OVERLAY")
    black:SetAllPoints()
    Gradient(black, "VERTICAL", 0, 0, 0, 1, 0, 0, 0, 0)
    for i = 0, 5 do
        local strip = Texture(frame.hue)
        strip:SetPoint("TOPLEFT", 0, -i * 22)
        strip:SetSize(14, 22)
        local r1, g1, b1 = HSVToRGB((i + 1) / 6, 1, 1)
        local r2, g2, b2 = HSVToRGB(i / 6, 1, 1)
        Gradient(strip, "VERTICAL", r1, g1, b1, 1, r2, g2, b2, 1)
    end
    for _, pad in ipairs({ frame.sv, frame.hue, frame.alpha }) do
        local marker = GUI2:CreateButtonFrame(pad, { width = pad == frame.sv and 9 or pad == frame.hue and 22 or 5,
            height = pad == frame.sv and 9 or pad == frame.hue and 4 or 18 })
        GUI2:CreateBorder(marker, "color.text.primary")
        marker:SetFrameLevel(pad:GetFrameLevel() + 3)
        marker:EnableMouse(false)
        pad.marker = marker
    end

    frame.originalLabel = Label(frame, T("color.picker.original"), 228, 38)
    frame.newLabel = Label(frame, T("color.picker.new"), 290, 38)
    for index, x in ipairs({ 228, 290 }) do
        local sample = GUI2:CreateButtonFrame(frame, { width = 56, height = 34 })
        sample:SetPoint("TOPLEFT", x, -58)
        Swatch(sample, 56, 34)
        sample.unknown = GUI2:CreateText(sample, "?", "font.size.md", "color.text.secondary")
        sample.unknown:SetPoint("CENTER")
        if index == 1 then
            frame.original = sample
            sample:SetScript("OnClick", function() self:ChooseColor(self.original, self.originalMode) end)
            Hint(sample, "color.picker.restore_original")
        else frame.current = sample end
    end
    frame.inputs, frame.channels, frame.channelLabels = {}, {}, {}
    local function Input(channel, label, x, y, width)
        local labelFrame = Label(frame, label, x, y)
        local edit = GUI2.Form:CreateEditBox(frame, { width = width, height = 27 })
        edit.channel = channel
        edit:SetPoint("TOPLEFT", x, -y - 18)
        edit:SetJustifyH("CENTER")
        edit:SetMaxLetters(channel == "hex" and 7 or 5)
        edit:HookScript("OnTextChanged", function(_, userInput)
            if userInput and not self.refreshing then edit.dirty = true end
        end)
        edit:HookScript("OnEditFocusLost", function() self:ApplyInput(edit) end)
        edit:SetScript("OnEnterPressed", function()
            if self:ApplyInput(edit) then edit:ClearFocus() end
        end)
        edit:SetScript("OnEscapePressed", function() self:Close("cancel") end)
        frame.inputs[#frame.inputs + 1] = edit
        return edit, labelFrame
    end
    frame.hex, frame.hexLabel = Input("hex", "HEX", 228, 110, 118)
    for i, text in ipairs({ "R", "G", "B", "A (%)" }) do
        frame.channels[i], frame.channelLabels[i] = Input(i, text, 14 + (i - 1) * 85, 182, 77)
    end
    Hint(frame.channels[4], "color.picker.alpha_hint")
    frame.favoriteLabel = Label(frame, T("color.picker.favorites"), 14, 250)
    frame.recentLabel = Label(frame, T("color.picker.recent"), 14, 300)
    frame.undo = GUI2:CreateButtonFrame(frame, { width = 110, height = 20 })
    frame.undo.text = GUI2:CreateText(frame.undo, T("color.picker.undo"), "font.size.sm", "color.text.accent")
    frame.undo.text:SetPoint("RIGHT", 0, 0)
    frame.undo:SetScript("OnEnter", function() GUI2:SetTextColorKey(frame.undo.text, "color.text.primary") end)
    frame.undo:SetScript("OnLeave", function() GUI2:SetTextColorKey(frame.undo.text, "color.text.accent") end)
    frame.undo:SetScript("OnClick", function()
        local _, reason = self:UndoRemove()
        self:SetMessage(reason == "full" and T("color.picker.full") or "")
        self:RefreshLibrary()
    end)
    frame.rows = { favorites = {}, recent = {} }
    for name, row in pairs(frame.rows) do
        for i = 1, LIMIT do
            local b = GUI2:CreateButtonFrame(frame, { width = 26, height = 24 })
            GUI2:CreateBorder(b, "color.border.default")
            b:SetPoint("TOPLEFT", 14 + (i - 1) * 34, name == "favorites" and -264 or -314)
            Swatch(b, 26, 24)
            b.selection = GUI2:CreateText(b, "+", "font.size.lg", "color.text.primary")
            b.selection:SetPoint("CENTER")
            b:SetScript("OnClick", function(_, mouseButton)
                if b.add then
                    if not self.mode or self.mode == "custom" then self:AddFavorite(self.value) end
                elseif name == "favorites" and mouseButton == "RightButton" then self:RemoveFavorite(b.index)
                elseif b.color then self:ChooseColor(b.color) end
                self:RefreshLibrary()
            end)
            b:SetScript("OnEnter", function()
                GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
                if b.add then GameTooltip:SetText(T(self.mode and self.mode ~= "custom" and "color.picker.fixed_only" or "color.picker.add"))
                elseif b.color then
                    GameTooltip:SetText("#" .. Hex(b.color))
                    if self.hasAlpha then GameTooltip:AddLine("A: " .. floor(b.color[4] * 100 + 0.5) .. "%") end
                    if name == "favorites" then GameTooltip:AddLine(T("color.picker.remove_hint")) end
                end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row[i] = b
        end
    end
    frame.message = Label(frame, "", 14, 350)
    frame.message:SetWidth(332)
    frame.message:SetWordWrap(false)
    frame.reset = GUI2.Form:CreateTextLink(frame, {
        text = T("color.picker.default"), width = 116, height = 26,
        colorKey = "color.text.secondary", hoverColorKey = "color.text.primary",
        onClick = function() if self.default then self:ChooseColor(self.default) end end,
    })
    frame.reset.text:ClearAllPoints()
    frame.reset.text:SetPoint("LEFT", 0, 0)
    frame.reset.underline:Hide()
    frame.cancel = Button(frame, T("common.cancel"), 198, 350, 68, function() self:Close("cancel") end)
    frame.confirm = Button(frame, T("common.confirm"), 274, 350, 72, function()
        if self:FlushInputs() then self:Close("confirm") end
    end, "accent")
    GUI2.Form:StyleDialogPrimary(frame.confirm)
    frame.confirm:SetHeight(26)
    return frame
end

function Picker:LayoutFooter()
    local frame = self.frame
    local db = self:GetLibrary()
    local hasRecent = db and #db.recent > 0
    frame.recentLabel:SetShown(hasRecent)
    local y = 348 - (self.hasAlpha and -12 or 24) - (hasRecent and 0 or 50) + (self.modes and 36 or 0)
    frame.message:ClearAllPoints()
    frame.message:SetPoint("TOPLEFT", 14, -y)
    local hasMessage = frame.message:GetText() ~= ""
    frame.message:SetShown(hasMessage)
    if hasMessage then y = y + 20 end
    for _, spec in ipairs({ {frame.reset,14}, {frame.cancel,198}, {frame.confirm,274} }) do
        spec[1]:ClearAllPoints(); spec[1]:SetPoint("TOPLEFT", spec[2], -y)
    end
    frame:SetHeight(y + 38)
end

function Picker:SetMessage(text)
    self.frame.message:SetText(text)
    self:LayoutFooter()
end

function Picker:RefreshLibrary()
    local frame, db = self.frame, self:GetLibrary()
    if not frame or not db then return end
    for name, row in pairs(frame.rows) do
        local data, visible = db[name], 0
        local seen = {}
        for index, c in ipairs(data) do
            local key = Hex(c)
            if self.hasAlpha or not seen[key] then
                seen[key] = true
                visible = visible + 1
                local b = row[visible]
                b.add, b.color, b.index = false, c, index
                b.texture:SetColorTexture(c[1], c[2], c[3], self.hasAlpha and c[4] or 1)
                b.texture:Show()
                b.selection:SetText("")
                SetCheckerShown(b, self.hasAlpha and c[4] < 1)
                b:SetAlpha(1)
                b:Enable()
                b:Show()
            end
        end
        if name == "favorites" and #data < LIMIT then
            visible = visible + 1
            local b = row[visible]
            b.add, b.color = true, nil
            b.texture:Hide()
            SetCheckerShown(b, false)
            b.selection:SetText("+")
            b.addDisabled = nil
            b:Show()
        end
        for i = visible + 1, LIMIT do
            row[i].add, row[i].color, row[i].index = nil, nil, nil
            row[i]:Hide()
        end
    end
    frame.undo:SetShown(#db.removed > 0)
    self:RefreshSelection()
    self:LayoutFooter()
end

function Picker:RefreshSelection()
    local add, already
    for name, row in pairs(self.frame.rows) do
        for _, button in ipairs(row) do
            if button:IsShown() then
                local selected = button.color and Same(button.color, self.value, self.hasAlpha)
                if selected and name == "favorites" then already = true end
                if button.add then add = button end
                local key = selected and "color.text.primary" or "color.border.default"
                if not button.gui2Borders or button.gui2Borders.colorKey ~= key then
                    GUI2:SetBorderColor(button, key)
                end
            end
        end
    end
    if add then
        local disabled = already or (self.mode and self.mode ~= "custom") or false
        if add.addDisabled ~= disabled then
            add.addDisabled = disabled
            if disabled then add:Disable() else add:Enable() end
            add:SetAlpha(disabled and 0.35 or 1)
        end
    end
end

function Picker:ChooseColor(c, mode)
    for _, input in ipairs(self.frame.inputs) do input.dirty = nil end
    local changed = self.value[1] ~= c[1] or self.value[2] ~= c[2] or self.value[3] ~= c[3]
        or self.value[4] ~= c[4] or self.mode ~= (self.modes and (mode or "custom") or nil)
    if self.modes then self.mode = mode or "custom" end
    if self.mode == "state" then self.stateColorKnown = self.originalColorKnown end
    self:SetMessage("")
    -- Explicit samples may restore a dynamic mode as well as its opening RGBA.
    if self.mode and self.mode ~= "custom" then self.value[1], self.value[2], self.value[3], self.value[4] = unpack(c) end
    self:SetSample(c[1], c[2], c[3], c[4], false, changed)
end

local function Enable(control, enabled)
    if control.SetDisabled then control:SetDisabled(not enabled)
    elseif enabled then control:Enable() else control:Disable() end
    control:SetAlpha(enabled and 1 or 0.35)
end
local function PaintSample(sample, color, unknown, dynamic)
    sample.texture:SetColorTexture(unpack(color))
    sample.texture:SetShown(not unknown)
    SetCheckerShown(sample, (unknown and not dynamic) or (not unknown and color[4] < 1))
    sample.unknown:SetShown(unknown and not dynamic)
    GUI2:SetDynamicColorSwatch(sample, sample.texture, unknown and dynamic)
end

function Picker:Refresh()
    local frame, c = self.frame, self.value
    self.refreshing = true
    local r, g, b = HSVToRGB(self.h, 1, 1)
    frame.sv.texture:SetColorTexture(r, g, b, 1)
    frame.sv.marker:ClearAllPoints()
    frame.sv.marker:SetPoint("CENTER", frame.sv, "BOTTOMLEFT", self.s * frame.sv:GetWidth(), self.v * frame.sv:GetHeight())
    frame.hue.marker:ClearAllPoints()
    frame.hue.marker:SetPoint("CENTER", frame.hue, "TOP", 0, -self.h * frame.hue:GetHeight())
    frame.alpha.marker:ClearAllPoints()
    frame.alpha.marker:SetPoint("CENTER", frame.alpha, "LEFT", c[4] * frame.alpha:GetWidth(), 0)
    Gradient(frame.alpha.texture, "HORIZONTAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], 1)
    PaintSample(frame.original, self.original, self.originalMode == "state" and not self.originalColorKnown, self.stateDynamic)
    frame.original.unknown:SetText(self.stateLabel or "?")
    local unknown = self.mode == "state" and not self.stateColorKnown
    PaintSample(frame.current, c, unknown, self.stateDynamic)
    frame.current.unknown:SetText(self.stateLabel or "?")
    if not frame.hex.dirty then frame.hex:SetText(unknown and "—" or "#" .. Hex(c)) end
    for i, edit in ipairs(frame.channels) do
        if not edit.dirty then edit:SetText(unknown and "—" or i == 4 and floor(c[4] * 100 + 0.5) or Byte(c[i])) end
    end
    if frame.modeButtons then
        for _, button in ipairs(frame.modeButtons) do
            local selected = button.mode == self.mode
            GUI2:SetBorderColor(button, selected and "color.border.accent" or "color.border.default")
        end
    end
    local fixed = not self.mode or self.mode == "custom"
    for _, control in ipairs({frame.sv, frame.hue, frame.hex, frame.channels[1], frame.channels[2], frame.channels[3]}) do Enable(control, fixed) end
    Enable(frame.alpha, self.mode ~= "state"); Enable(frame.channels[4], self.mode ~= "state")
    self:RefreshSelection()
    self.refreshing = false
end

function Picker:Open(owner, options)
    self:Close("cancel")
    local frame = self:GetFrame()
    self.owner, self.hasAlpha = owner, options.hasAlpha ~= false
    self.modes, self.mode, self.resolveColor = options.modes, options.modes and (options.mode or "custom"), options.resolveColor
    self.stateLabel = options.stateLabel
    self.stateDynamic = options.stateDynamic == true
    self.originalMode, self.emittedMode = self.mode, self.mode
    self.value = Color(options.r, options.g, options.b, self.hasAlpha and options.a or 1)
    local resolved = self.modes and self.resolveColor and self.resolveColor(self.mode)
    if self.mode == "class" and not resolved then resolved = { GUI2:GetColor("color.class.primary") } end
    if resolved then
        self.value[1],self.value[2],self.value[3] = resolved[1],resolved[2],resolved[3]
        if self.mode == "state" then self.value[4] = self.hasAlpha and (resolved[4] or 1) or 1 end
    end
    self.stateColorKnown = resolved ~= nil
    self.originalColorKnown = self.stateColorKnown
    self.original = Copy(self.value)
    self.default = options.default
    self.preview, self.commit, self.cancel = options.preview, options.commit, options.cancel
    self.onClose = options.onClose
    self.h, self.s, self.v = RGBToHSV(self.value[1], self.value[2], self.value[3])
    local modeOffset = self.modes and 36 or 0
    if self.modes then
        frame.modeButtons = frame.modeButtons or {}
        local width = (332 - (#self.modes - 1) * 4) / #self.modes
        for i, option in ipairs(self.modes) do
            local button = frame.modeButtons[i]
            if not button then
                button = Button(frame, "", 14, 38, width, function() self:SetMode(frame.modeButtons[i].mode) end)
                frame.modeButtons[i] = button
            end
            button.mode = option.value; button:SetText(option.text); button:SetWidth(width)
            button:ClearAllPoints(); button:SetPoint("TOPLEFT", 14 + (i - 1) * (width + 4), -38); button:Show()
        end
    end
    for i, button in ipairs(frame.modeButtons or {}) do button:SetShown(self.modes ~= nil and i <= #self.modes) end
    for _, position in ipairs({{frame.sv,14,38},{frame.hue,202,38},{frame.alpha,14,232},
        {frame.originalLabel,228,38},{frame.newLabel,290,38},{frame.original,228,58},{frame.current,290,58},
        {frame.hexLabel,228,110},{frame.hex,228,128}}) do
        position[1]:ClearAllPoints(); position[1]:SetPoint("TOPLEFT",position[2],-position[3]-modeOffset)
    end
    frame.alpha:SetShown(self.hasAlpha)
    frame.channels[4]:SetShown(self.hasAlpha)
    frame.channelLabels[4]:SetShown(self.hasAlpha)
    local count = self.hasAlpha and 4 or 3
    local width = (332 - (count - 1) * 8) / count
    for i = 1, count do
        local edit, label = frame.channels[i], frame.channelLabels[i]
        edit:ClearAllPoints(); label:ClearAllPoints()
        edit:SetWidth(width)
        label:SetPoint("TOPLEFT", 14 + (i - 1) * (width + 8), -182 - modeOffset)
        edit:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -5)
    end
    local offset = (self.hasAlpha and -12 or 24) - modeOffset
    frame.favoriteLabel:ClearAllPoints(); frame.favoriteLabel:SetPoint("TOPLEFT", 14, -250 + offset)
    frame.recentLabel:ClearAllPoints(); frame.recentLabel:SetPoint("TOPLEFT", 14, -300 + offset)
    frame.undo:ClearAllPoints(); frame.undo:SetPoint("TOPRIGHT", -14, -246 + offset)
    for name, row in pairs(frame.rows) do
        for i, button in ipairs(row) do
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", 14 + (i - 1) * 34, (name == "favorites" and -264 or -314) + offset)
        end
    end
    frame.reset:SetShown(self.default ~= nil)
    frame.message:SetText("")
    for _, input in ipairs(frame.inputs) do input.dirty = nil; input:ClearFocus() end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -6)
    self:RefreshLibrary()
    self:Refresh()
    frame:Show()
    frame:Raise()
end

-- Pure conversions are also used by the focused Lua regression harness.
Picker.Model = { Color = Color, Hex = Hex, ParseHex = ParseHex, RGBToHSV = RGBToHSV, HSVToRGB = HSVToRGB }
