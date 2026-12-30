local addonName, ns = ...
ns = _G.YUI or ns

if not ns or not ns.IsForever then return end
local GUI2 = ns.GUI2
local Appearance = GUI2 and GUI2.WindowAppearance
if not Appearance then return end

local Controls = {}
ns.AuctionHelperControls = Controls
local unpack = unpack or table.unpack

-- 原生窗口只提供 source，沿用拍卖行的暖色描边和金色文字。
local native = {
    background = { .12, .10, .07, 1 }, border = { .48, .40, .24, 1 },
    accent = { 1, .82, 0, 1 }, text = { .86, .76, .57, 1 },
}

local function Palette(skin)
    if skin.source == "native" then return native end
    local r, g, b = Appearance:GetAccentColor(skin)
    return {
        background = skin.background or { GUI2:GetColor("color.control.bg") },
        border = skin.border or { GUI2:GetColor("color.border.default") },
        accent = r and { r, g, b, 1 } or { GUI2:GetColor("color.text.accent") },
    }
end

-- 只有 Form 按钮处理输入、文字和提示，原生模板仅绘制三段式按钮底图。
function Controls:Button(parent, options, skinProvider)
    local button = GUI2.Form:CreateButton(parent, options)
    local refresh, disable = button.RefreshTheme, button.SetDisabled
    local visual, isNative
    local function SyncNative(self)
        if not isNative then return end
        self:SetBackdropColor(0, 0, 0, 0)
        local enabled = not self.gui2Disabled
        local pressed = enabled and self.gui2State == "pressed"
        local hover = enabled and (pressed or self.gui2State == "hover")
        visual:SetEnabled(enabled)
        if enabled then visual:SetButtonState(pressed and "PUSHED" or "NORMAL") end
        -- 两个客户端的原生模板均由这三个脚本更新左右端和中间纹理。
        local paint = visual:GetScript(not enabled and "OnDisable" or pressed and "OnMouseDown" or "OnMouseUp")
        if paint then paint(visual) end
        if hover then visual:LockHighlight() else visual:UnlockHighlight() end
        if enabled then
            self.text.gui2ColorKey = nil
            if hover then self.text:SetTextColor(1, 1, 1)
            else self.text:SetTextColor(unpack(native.accent)) end
        end
    end
    function button:RefreshTheme()
        refresh(self)
        SyncNative(self)
    end
    function button:SetDisabled(disabled, force)
        local changed = self.gui2Disabled ~= (not not disabled)
        disable(self, disabled, force)
        if changed or force then SyncNative(self) end
    end
    function button:RefreshSkin()
        local skin = skinProvider()
        local palette = Palette(skin)
        isNative = palette == native
        if isNative then
            self:SetFrameLevel(math.max(self:GetFrameLevel(), parent:GetFrameLevel() + 2))
            if not visual then
                visual = GUI2:CreateButtonFrame(self, { template = "UIPanelButtonTemplate" })
                visual:EnableMouse(false)
                visual:SetAllPoints(self)
            end
            visual:SetFrameLevel(self:GetFrameLevel() - 1)
        end
        if visual then visual:SetShown(isNative) end
        GUI2:SetBorderShown(self, not isNative and not self.gui2Borderless)
        self.gui2SurfaceToken, self.gui2BorderToken = palette.background, palette.border
        self.gui2TextColorKey = self.gui2Tone == "accent" and palette.accent or nil
        self.gui2HoverBorderToken, self.gui2PressedBorderToken = palette.accent, palette.accent
        self.gui2HoverTextColorKey, self.gui2PressedTextColorKey = palette.accent, palette.accent
        Appearance:ApplyFont(self.text, skin)
        self:RefreshTheme()
    end
    for _, event in ipairs({ "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp" }) do
        button:HookScript(event, SyncNative)
    end
    button:RefreshSkin()
    return button
end

-- 无限服和人物属性面板共用同一张皮革图集。只引用材质，不要求加载人物面板。
local slices = {
    leather = { .5, .5, 255, 511 },
    amber = { 260, 136, 248, 40 }, blue = { 260, 48, 248, 40 },
    stripe = { 260, 180, 248, 32 }, hover = { 260, 216, 248, 32 },
    selected = { 260, 252, 144, 72 }, normal = { 260, 328, 144, 72 }, focus = { 260, 404, 144, 72 },
    rim = { 410, 252, 96, 96 }, rule = { 410, 354, 96, 12 }, divider = { 410, 370, 6, 72 },
    tail = { 260, 480, 248, 30 },
}
local ink = {
    gold = { 1, .85, .41 }, cream = { 1, .94, .79 }, white = { 1, 1, 1 },
    gain = { .32, 1, .26 }, muted = { .86, .78, .65 }, copper = { 1, .75, .48 },
}
local sheet
local function Slice(parent, key, layer, subLevel)
    if not sheet then
        -- 共享 Core 可能先由别的单体加载。使用当前提供购物助手的包，不改人物面板的注册。
        ns.Assets:RegisterComponentRoot("AuctionHelperSheet",
            "Interface\\AddOns\\" .. addonName .. "\\Components\\CharacterStatsPanel\\Media")
        sheet = ns.Assets:Component("AuctionHelperSheet", "character-sheet-forever.png")
    end
    local tex = GUI2:CreateTexture(parent, {
        layer = layer or "BACKGROUND", subLevel = subLevel, texture = sheet,
    })
    local x, y, w, h = unpack(slices[key])
    local left, right = x / 512, (x + w) / 512
    tex:SetTexCoord(left, right, y / 512, (y + h) / 512)
    return tex
end

local function Surround(tex, anchor, x, top, bottom)
    tex:SetPoint("TOPLEFT", anchor, "TOPLEFT", -x, top)
    tex:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", x, -bottom)
end

local function Lettering(label, color)
    local font, size, flags = label:GetFont()
    if flags ~= "OUTLINE" then label:SetFont(font, size, "OUTLINE") end
    label.gui2ColorKey = nil
    label:SetTextColor(unpack(color))
    label:SetShadowColor(0, 0, 0, .96)
    label:SetShadowOffset(1, -1)
end

local Canvas = {}
Canvas.__index = Canvas

local function PaintSlice(tex, key, palette)
    local warm = palette == native
    if key == "leather" then tex:SetShown(warm); return end
    tex:SetDesaturated(not warm)
    if warm then
        tex:SetVertexColor(1, 1, 1, 1)
    elseif key == "rim" or key == "divider" then
        tex:SetVertexColor(1, 1, 1, .62)
    else
        local c = palette.accent
        tex:SetVertexColor(c[1], c[2], c[3], key == "hover" and 1 or .7)
    end
end

function Canvas:Slice(parent, key, layer, subLevel)
    local tex = Slice(parent, key, layer, subLevel)
    self.regions[tex] = key
    PaintSlice(tex, key, self.palette)
    return tex
end

function Canvas:Rim(parent, anchor, inset)
    local rim = self:Slice(parent, "rim", "OVERLAY", 1)
    Surround(rim, anchor, inset, inset, inset)
    return rim
end

function Canvas:Label(text, role, refresh)
    if self.labels[text] == role and not refresh then return text end
    if not self.labels[text] then text.auctionColorKey = text.gui2ColorKey or "color.text.primary" end
    self.labels[text] = role
    if self.palette == native then
        Lettering(text, ink[role])
    else
        text.gui2ColorKey = text.auctionColorKey
        text:SetTextColor(GUI2:GetColor(text.auctionColorKey))
    end
    return text
end

function Canvas:RefreshSkin()
    local palette = Palette(self.skin())
    if self.palette ~= palette then
        self.palette = palette
        for tex, key in pairs(self.regions) do PaintSlice(tex, key, palette) end
    end
    -- 窗口管理器先还原字体，再应用原生标题轮廓。
    for text, role in pairs(self.labels) do self:Label(text, role, true) end
end

function Controls:Canvas(parent, skinProvider)
    local canvas = setmetatable({ skin = skinProvider, palette = Palette(skinProvider()), regions = {}, labels = {} }, Canvas)
    local leather = canvas:Slice(parent, "leather", "BACKGROUND", -6)
    -- 无肖像原生窗左侧边框比右侧宽，皮革只铺到两边内沿。
    leather:SetPoint("TOPLEFT", parent, "TOPLEFT", 11, -25)
    leather:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -6, 5)
    return canvas
end

-- 分隔线放在页签底图外侧，以免被更高层的子按钮遮住。
function Controls:Tabs(parent, options, skinProvider)
    local opts = {}
    for key, value in pairs(options) do opts[key] = value end
    local indicator, selected, hover = {}, {}, {}
    opts.indicatorColor, opts.selectedColor, opts.hoverColor = indicator, selected, hover
    opts.equalWidth, opts.gap = true, opts.gap or 2
    opts.indicatorOverhang = opts.indicatorOverhang or 0
    opts.lineOffsetY = opts.lineOffsetY or 0
    opts.labelOffsetY = opts.labelOffsetY or (opts.secondary and 1 or 0)
    opts.height = opts.height or 26
    local palette
    local function Colors(skin)
        palette = Palette(skin)
        local warm = palette == native
        local active = warm and ink.gold or palette.accent
        for i = 1, 3 do
            indicator[i], selected[i] = active[i], active[i]
            hover[i] = warm and ink.cream[i] or palette.accent[i]
        end
        indicator[4], selected[4], hover[4] = warm and not opts.secondary and 0 or 1, 1, 1
    end
    local skin = skinProvider()
    Colors(skin)
    local tabs = GUI2.Form:CreateUnderlineTabs(parent, opts)
    tabs.rail = GUI2:CreateTexture(tabs, { layer = "ARTWORK" })
    tabs.rail:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, -1)
    tabs.rail:SetPoint("TOPRIGHT", tabs, "BOTTOMRIGHT", 0, -1)
    tabs.rail:SetHeight(1)
    local function Paint(button)
        local chosen, over = button.gui2Selected, button.gui2Hovered
        local warm = palette == native
        button.face:SetShown((opts.secondary and chosen) or (not opts.secondary and not chosen))
        if button.active then button.active:SetShown(chosen) end
        button.glow:SetShown(over == true)
        if warm then
            button.text.gui2ColorKey = nil
            button.text:SetTextColor(unpack(over and ink.white or chosen and ink.gold or native.text))
        end
    end
    local function PaintAll()
        for _, button in ipairs(tabs.buttons) do Paint(button) end
    end
    for _, button in ipairs(tabs.buttons) do
        if opts.secondary then
            button.face = Slice(button, "stripe", "BACKGROUND")
            button.face:SetAllPoints()
            button.glow = Slice(button, "hover", "BACKGROUND", 1)
            button.glow:SetAllPoints()
        else
            button.face = Slice(button, "normal", "BACKGROUND")
            button.active = Slice(button, "selected", "BACKGROUND")
            button.glow = Slice(button, "focus", "BORDER")
            Surround(button.face, button, 3, 1, 1)
            Surround(button.active, button, 3, 3, 1)
            Surround(button.glow, button, 3, 3, 1)
        end
        button:HookScript("OnEnter", Paint)
        button:HookScript("OnLeave", Paint)
    end
    local setValue, refresh = tabs.SetValue, tabs.RefreshTheme
    function tabs:SetValue(...)
        local changed = setValue(self, ...)
        if changed then PaintAll() end
        return changed
    end
    function tabs:RefreshTheme()
        refresh(self)
        PaintAll()
    end
    local function ApplySkin(self, context)
        local warm = palette == native
        if warm then self.rail:SetColorTexture(.68, .49, .25, opts.secondary and .65 or 1)
        else self.rail:SetColorTexture(unpack(palette.border)) end
        for _, button in ipairs(self.buttons) do
            PaintSlice(button.face, "normal", palette)
            if button.active then PaintSlice(button.active, "selected", palette) end
            PaintSlice(button.glow, "hover", palette)
            local label = button.text
            Appearance:ApplyFont(label, context)
            if warm then Lettering(label, native.text) end
            local room = button:GetWidth() - 2 * (opts.itemPaddingX or 3)
            local width = label:GetStringWidth()
            if width > room and room > 0 then
                local font, size, flags = label:GetFont()
                label:SetFont(font, math.max(1, math.floor(size * room / width)), flags)
            end
        end
        self:RefreshTheme()
        self:Relayout()
        PaintAll()
    end
    function tabs:RefreshSkin()
        local context = skinProvider()
        Colors(context)
        ApplySkin(self, context)
    end
    ApplySkin(tabs, skin)
    return tabs
end

-- 保留原字段的值、菜单和焦点处理。GUI2 刷新基础状态后再叠加窗口配色。
function Controls:Field(field, skinProvider)
    local bg = field.bg or field.gui2Bg
    local arrow = field.arrow
    local refresh, palette, hovered = field.RefreshTheme
    local chevron = arrow and arrow.gui2Component == "DropdownIndicator" and C_Texture
        and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("uitools-icon-chevron-down")
    if chevron then
        arrow:SetSize(13, 13)
        arrow:SetAtlas("uitools-icon-chevron-down")
        -- GUI2 的常规下拉标记是纯色方块，字段刷新时只改图集颜色。
        function arrow:SetColorKey(key)
            if key == "color.text.disabled" then self:SetVertexColor(GUI2:GetColor(key))
            else self:SetVertexColor(unpack(palette.accent)) end
        end
    end
    local function PaintArrow()
        if not arrow then return end
        if field.gui2Disabled then GUI2:SetDropdownGlyphColor(arrow, "color.text.disabled")
        elseif chevron then arrow:SetColorKey("color.accent.primary")
        elseif arrow.SetColorTexture then arrow:SetColorTexture(unpack(palette.accent)) end
    end
    local function Paint()
        if field.gui2Disabled then hovered = false; return end
        if bg then
            local focus = field.HasFocus and field:HasFocus()
            bg:SetBackdropColor(unpack(palette.background))
            GUI2:SetBorderColor(bg, (hovered or focus) and palette.accent or palette.border)
        end
        PaintArrow()
    end
    function field:RefreshTheme(...)
        refresh(self, ...)
        Paint()
    end
    function field:RefreshSkin()
        local skin = skinProvider()
        palette = Palette(skin)
        if self.SetMenuAppearance then self:SetMenuAppearance(palette == native and "native" or nil) end
        Appearance:ApplyFont(self.SetMenuAppearance and self.text or self, skin)
        if self.placeholder then Appearance:ApplyFont(self.placeholder, skin) end
        self:RefreshTheme()
    end
    field:HookScript("OnEnter", function() hovered = true; Paint() end)
    field:HookScript("OnLeave", function() hovered = false; Paint() end)
    if field.HasFocus then
        field:HookScript("OnEditFocusGained", Paint)
        field:HookScript("OnEditFocusLost", Paint)
    end
    -- GUI2 还会单独刷新底板和菜单标记，顺序可能晚于字段本身。
    if bg and bg.RefreshTheme then
        local refreshPanel = bg.RefreshTheme
        function bg:RefreshTheme(...)
            refreshPanel(self, ...)
            Paint()
        end
    end
    if arrow and arrow.gui2Component == "DropdownIndicator" then
        arrow.RefreshTheme = PaintArrow
    end
    field:RefreshSkin()
    return field
end
