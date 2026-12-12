local YUI = _G.YUI
if not YUI then return end
YUI.Dev = YUI.Dev or {}
local Dev = YUI.Dev
local Lab = { values = {}, controls = {} }
Dev.RoundedPreview = Lab

local WIDTH, HEIGHT, CARD_WIDTH, ROW_HEIGHT = 1120, 780, 380, 180
local MAX_RADIUS = 16
local CAP_PADDING = 2
local WHITE = "Interface\\Buttons\\WHITE8x8"
local MEDIA = "\\Dev\\Media\\RoundedPreview\\"
local PICTURE = "test-grid.tga"
local SPECS = {
    { "radius", 0, MAX_RADIUS, 1, 12 },
    { "width", 24, 220, 1, 160 },
    { "height", 8, 96, 1, 36 },
    { "border", 0, 8, 1, 2 },
    { "scale", 0.5, 1.5, 0.05, 1 },
    { "progress", 0, 100, 1, 65 },
    { "opacity", 0, 1, 0.05, 1 },
}
-- Fixed luminance is intentional: both sampling backgrounds stay comparable
-- when the surrounding GUI theme changes.
local BACKGROUNDS = { { "dark", 0.06, 0.95 }, { "light", 0.88, 0.08 } }
local KINDS = { "solid", "texture", "bar" }

local function L(key) return YUI.Locale:Get("Core")["dev.rounded." .. key] end
local function Print(key)
    if YUI.Print then YUI:Print(L(key)) else print(L(key)) end
end
local function InCombat() return InCombatLockdown and InCombatLockdown() end
local function Clamp(value, low, high) return math.max(low, math.min(high, value)) end
local function AssetPath(file) return YUI.Assets:GetAddonRoot() .. MEDIA .. file end
local function MaskPath(radius, inverse)
    return AssetPath((inverse and "inverse-" or "mask-") .. radius .. ".tga")
end
local function CloseColorPreview()
    local picker = YUI.GUI2 and YUI.GUI2.ColorPicker
    if Lab.colorControl and picker and picker.owner == Lab.colorControl then picker:Close("cancel") end
end

-- This renderer is private to six static lab samples. No production shape,
-- icon appearance, cooldown or effect registration is changed.
local function SetShape(texture, radius, inverse, visible)
    local sourceRadius = radius > 0 and math.min(MAX_RADIUS, math.ceil(radius)) or 0
    -- Region scale preserves fractional radii when a physical-pixel stroke
    -- resolves to a fractional UI size; anchors still follow the target rect.
    texture:SetScale(sourceRadius > 0 and radius / sourceRadius or 1)
    -- Visible art must retain its white RGB at the texture boundary. Only
    -- alpha masks use transparent-black overflow; filtering it into visible
    -- art also darkens RGB before the normal alpha blend is applied.
    local wrap = inverse and "CLAMPTOWHITE" or (visible and "CLAMP" or "CLAMPTOBLACKADDITIVE")
    texture:SetTexture(MaskPath(sourceRadius, inverse), wrap, wrap, "LINEAR")
    texture:SetTextureSliceMargins(sourceRadius, sourceRadius, sourceRadius, sourceRadius)
    texture:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
end

local function ConfigurePicture(sample, width, height, radius, opacity, pixelSize)
    local split = Clamp(math.floor(height * 0.5 / pixelSize + 0.5) * pixelSize, pixelSize, height - pixelSize)
    for index, piece in ipairs(sample.picture) do
        -- Both textures retain the full image and identical world geometry.
        -- Only native clip rectangles partition their visible pixels; mask
        -- projection never has to compensate for a half-height art UV.
        piece.clip:ClearAllPoints()
        piece.clip:SetPoint("TOPLEFT", sample.body, "TOPLEFT", 0, index == 1 and 0 or -split)
        piece.clip:SetSize(width, index == 1 and split or height - split)
        piece.texture:SetAllPoints(sample.body)
        piece.texture:SetVertexColor(1, 1, 1, opacity)
        if sample.pictureRadius ~= radius then
            for _, corner in ipairs(piece.corners) do
                local mask = corner.mask
                if sample.pictureRadius and sample.pictureRadius > 0 then piece.texture:RemoveMaskTexture(mask) end
                if radius > 0 then
                    local sourceRadius = math.ceil(radius)
                    local path = AssetPath("corner-" .. corner.direction .. "-" .. sourceRadius .. ".tga")
                    mask:SetTexture(path, "CLAMPTOWHITE", "CLAMPTOWHITE", "LINEAR")
                    mask:ClearTextureSlice()
                    mask:SetTexCoord(0, 1, 0, 1)
                    local padding = CAP_PADDING * radius / sourceRadius
                    mask:SetSize(radius + padding, radius + padding)
                    mask:ClearAllPoints()
                    mask:SetPoint(corner.point, sample.body, corner.point, corner.dx * padding, corner.dy * padding)
                    piece.texture:AddMaskTexture(mask)
                end
            end
        end
    end
    sample.pictureRadius = radius
end

local function UpdateMask(sample, key, target, mask, radius, inverse, secondary)
    if sample[key] == radius then return end
    if sample[key] ~= nil then
        target:RemoveMaskTexture(mask)
        if secondary then secondary:RemoveMaskTexture(mask) end
    end
    SetShape(mask, radius, inverse)
    target:AddMaskTexture(mask)
    if secondary then secondary:AddMaskTexture(mask) end
    sample[key] = radius
end

local function RemoveBodyMask(sample)
    if sample.bodyRadius == nil then return end
    sample.background:RemoveMaskTexture(sample.bodyMask)
    if not sample.picture then sample.fill:RemoveMaskTexture(sample.bodyMask) end
    sample.bodyRadius = nil
end

function Lab:ResolveGeometry(pixelSize)
    local values = self.values
    local width, height = values.width, values.height
    if self.pixelBorder and pixelSize then
        width = math.max(pixelSize, math.floor(width / pixelSize + 0.5) * pixelSize)
        height = math.max(pixelSize, math.floor(height / pixelSize + 0.5) * pixelSize)
    end
    -- The sliced source is 2r+1 texels wide. Keep a centre texel even at
    -- capsule-like radii, including inside a thick border on a thin bar.
    local cap = math.max(0, math.floor((math.min(width, height) - 1) / 2))
    local border = math.min(values.border * (self.pixelBorder and (pixelSize or 1) or 1), cap)
    local radius = math.min(MAX_RADIUS, values.radius, cap)
    local innerWidth, innerHeight = width - 2 * border, height - 2 * border
    local innerCap = math.max(0, (math.min(innerWidth, innerHeight) - 1) / 2)
    return width, height, radius, border, math.min(math.max(0, radius - border), innerCap)
end

local function ConfigureSample(sample, values, width, height, radius, border, innerRadius, color, pixelSize, nativeMasks)
    sample.root:SetSize(width, height)
    sample.root:SetScale(values.scale)
    sample.inner:ClearAllPoints()
    sample.inner:SetSize(width - 2 * border, height - 2 * border)
    sample.inner:SetPoint("TOPLEFT", sample.root, "TOPLEFT", border, -border)
    -- The reference composites the rectangular content and stroke first, then
    -- covers the outside once with this card's known opaque colour. It is a
    -- matte reference, not a reusable transparent-container implementation.
    sample.body:ClearAllPoints()
    sample.body:SetSize(width, height)
    sample.body:SetPoint("TOPLEFT", sample.root, "TOPLEFT", 0, 0)
    if not nativeMasks then RemoveBodyMask(sample) end
    if sample.picture then
        if nativeMasks then UpdateMask(sample, "bodyRadius", sample.background, sample.bodyMask, radius, false) end
        ConfigurePicture(sample, width, height, nativeMasks and radius or 0, values.opacity, pixelSize)
    elseif nativeMasks then
        UpdateMask(sample, "bodyRadius", sample.fill, sample.bodyMask, radius, false, sample.background)
    end
    local edgeShape = nativeMasks and radius or -1
    if sample.outerRadius ~= edgeShape then
        if sample.holeRadius ~= nil then
            sample.edge:RemoveMaskTexture(sample.hole)
            sample.holeRadius = nil
        end
        if nativeMasks then
            SetShape(sample.edge, radius, false, true)
        else
            sample.edge:SetScale(1)
            sample.edge:SetTexture(WHITE, "CLAMP", "CLAMP", "LINEAR")
            sample.edge:ClearTextureSlice()
            sample.edge:SetTexCoord(0, 1, 0, 1)
        end
        sample.outerRadius = edgeShape
    end
    UpdateMask(sample, "holeRadius", sample.edge, sample.hole, innerRadius, true)
    sample.edge:SetVertexColor(color[1], color[2], color[3], color[4])
    sample.edge:SetShown(border > 0)
    if sample.matteRadius ~= radius then
        SetShape(sample.matte, radius, true, true)
        sample.matteRadius = radius
    end
    sample.matte:SetShown(not nativeMasks and radius > 0)
    sample.background:SetColorTexture(0.35, 0.35, 0.35, sample.bar and 0.35 or 0)
    if sample.bar then
        sample.bar:SetValue(values.progress)
        sample.bar:SetStatusBarColor(0.14, 0.76, 0.93, values.opacity)
    elseif not sample.picture then
        sample.fill:SetVertexColor(0.14, 0.76, 0.93, values.opacity)
    end
    sample.radius, sample.border = radius, border
end

function Lab:Refresh()
    if not self.frame or not self.supported then return end
    local width, height, radius, border
    for _, sample in ipairs(self.samples) do
        sample.root:SetScale(self.values.scale)
        local pixelSize = YUI.GUI2:GetPixelSize(sample.root, 1, 1)
        local innerRadius
        width, height, radius, border, innerRadius = self:ResolveGeometry(pixelSize)
        sample.root:ClearAllPoints()
        sample.root:SetPoint("CENTER", sample.holder, "CENTER", 0, -14)
        ConfigureSample(sample, self.values, width, height, radius, border, innerRadius, self.borderColor, pixelSize, self.nativeMasks)
        if self.pixelBorder and YUI.GUI2.GetPixelOriginCorrection then
            local dx, dy = YUI.GUI2:GetPixelOriginCorrection(sample.root)
            sample.root:ClearAllPoints()
            sample.root:SetPoint("CENTER", sample.holder, "CENTER", dx, -14 + dy)
        end
    end
    local uiScale = UIParent:GetEffectiveScale()
    local effective = self.samples[1].root:GetEffectiveScale()
    local pixelSize = YUI.GUI2:GetPixelSize(self.samples[1].root, 1, 1)
    local text = string.format(L("status"), self.values.radius, radius, border, border / pixelSize, uiScale, effective)
    text = text .. " · " .. L(self.nativeMasks and "nativeMode" or "referenceMode")
    if radius < self.values.radius then text = text .. " · " .. L("limited") end
    self.status:SetText(text)
end

function Lab:SetParameter(key, value)
    for _, spec in ipairs(SPECS) do
        if key == spec[1] and type(value) == "number" and value == value then
            value = Clamp(value, spec[2], spec[3])
            value = spec[2] + math.floor((value - spec[2]) / spec[4] + 0.5) * spec[4]
            value = Clamp(value, spec[2], spec[3])
            if self.values[key] == value then return end
            self.values[key] = value
            self:Refresh()
            return
        end
    end
end

function Lab:Reset()
    for _, spec in ipairs(SPECS) do self.values[spec[1]] = spec[5] end
    self.borderColor = { 1, 0.46, 0.08, 1 }
    self.pixelBorder = false
    self.nativeMasks = false
    for key, control in pairs(self.controls) do control:SetValue(self.values[key], true) end
    if self.colorControl then self.colorControl:SetValue(self.borderColor, true) end
    if self.pixelControl then self.pixelControl:SetChecked(false, true) end
    if self.nativeControl then self.nativeControl:SetChecked(false, true) end
    self:Refresh()
end

function Lab:SetOpaqueBaseline()
    self:SetParameter("opacity", 1)
    local color = self.borderColor
    self.borderColor = { color[1], color[2], color[3], 1 }
    self.controls.opacity:SetValue(1, true)
    self.colorControl:SetValue(self.borderColor, true)
    self:Refresh()
end

local function SetPicture(texture)
    texture:SetTexture(AssetPath(PICTURE), "CLAMP", "CLAMP", "LINEAR")
    texture:ClearTextureSlice()
    texture:SetTexCoord(0, 1, 0, 1)
end

function Lab:Fit()
    if not self.frame then return end
    self.frame:SetScale(math.min(1, (UIParent:GetWidth() - 32) / WIDTH,
        (UIParent:GetHeight() - 32) / HEIGHT))
    self:Refresh()
end

function Lab:Close()
    if YUI.Event then YUI.Event:OffOwner(self) end
    CloseColorPreview()
    if self.frame then self.frame:Hide() end
end

local function CreateSample(parent, kind, row, foreground, backdropColor)
    local gui = YUI.GUI2
    local holder = gui:CreateFrame(parent, { width = CARD_WIDTH, height = ROW_HEIGHT, mouse = false })
    holder:SetPoint("TOPLEFT", 0, -(row - 1) * ROW_HEIGHT)
    local caption = gui:CreateText(holder, L(kind), "font.size.md", "color.text.primary")
    caption:SetPoint("TOPLEFT", 14, -12)
    caption.gui2ColorKey = nil
    caption:SetShadowColor(0, 0, 0, 0)
    caption:SetShadowOffset(0, 0)
    caption:SetTextColor(foreground, foreground, foreground, 1)
    local root = gui:CreateFrame(holder, { width = 160, height = 36, mouse = false })
    root:SetPoint("CENTER", holder, "CENTER", 0, -14)
    local inner = gui:CreateFrame(root, { mouse = false })
    local body = gui:CreateFrame(root, { width = 160, height = 36, mouse = false })
    body:SetFrameLevel(root:GetFrameLevel() + 1)
    local background = body:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(body)
    local sample = { root = root, holder = holder, inner = inner, body = body, background = background, kind = kind, caption = caption }
    if kind == "bar" then
        local bar = CreateFrame("StatusBar", nil, body)
        bar:SetAllPoints(body)
        bar:SetFrameLevel(body:GetFrameLevel() + 1)
        bar:SetMinMaxValues(0, 100)
        bar:SetStatusBarTexture(WHITE)
        sample.bar, sample.fill = bar, bar:GetStatusBarTexture()
    elseif kind == "texture" then
        -- Each native clipping region owns a complete-UV image and only two
        -- unsliced masks. Directional files keep every mask UV forward-facing.
        sample.picture = {}
        for index = 1, 2 do
            local clip = gui:CreateFrame(body, { mouse = false })
            clip:SetClipsChildren(true)
            local texture = clip:CreateTexture(nil, "ARTWORK")
            SetPicture(texture)
            gui:ApplyTexturePixelPolicy(texture)
            local top = index == 1
            local piece = { texture = texture, clip = clip, corners = {} }
            for side = 1, 2 do
                local right = side == 2
                local mask = body:CreateMaskTexture()
                gui:ApplyTexturePixelPolicy(mask)
                piece.corners[side] = { mask = mask,
                    point = (top and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT"),
                    dx = right and 1 or -1, dy = top and 1 or -1,
                    direction = (top and "t" or "b") .. (right and "r" or "l") }
            end
            sample.picture[index] = piece
        end
        sample.fill = sample.picture[1].texture
    else
        sample.fill = body:CreateTexture(nil, "ARTWORK")
        sample.fill:SetTexture(WHITE)
        sample.fill:SetAllPoints(body)
    end
    sample.edgeOverlay = gui:CreateFrame(root, { allPoints = root, mouse = false })
    sample.edgeOverlay:SetFrameLevel(body:GetFrameLevel() + 3)
    sample.edge = sample.edgeOverlay:CreateTexture(nil, "OVERLAY")
    sample.edge:SetAllPoints(root)
    sample.bodyMask = root:CreateMaskTexture()
    sample.bodyMask:SetAllPoints(body)
    sample.hole = root:CreateMaskTexture()
    sample.hole:SetAllPoints(inner)
    sample.matteOverlay = gui:CreateFrame(root, { allPoints = root, mouse = false })
    sample.matteOverlay:SetFrameLevel(body:GetFrameLevel() + 5)
    sample.matte = sample.matteOverlay:CreateTexture(nil, "OVERLAY")
    sample.matte:SetAllPoints(root)
    sample.matte:SetBlendMode("BLEND")
    sample.matte:SetVertexColor(backdropColor, backdropColor, backdropColor, 1)
    for _, texture in ipairs({ background, sample.fill, sample.edge, sample.bodyMask, sample.hole }) do
        gui:ApplyTexturePixelPolicy(texture)
    end
    gui:ApplyTexturePixelPolicy(sample.matte)
    sample.supported = sample.edge.SetTextureSliceMargins and sample.bodyMask.SetTextureSliceMargins
        and sample.bodyMask.SetScale and sample.fill.AddMaskTexture and sample.fill.RemoveMaskTexture
    return sample
end

function Lab:Create()
    if self.frame then return self.frame end
    local gui = YUI.GUI2
    local frame = gui:CreatePanel(UIParent, { name = "YUI_DevRoundedPreview", width = WIDTH, height = HEIGHT,
        surface = "color.control.bg", border = "color.border.strong" })
    frame:Hide()
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnHide", function()
        if YUI.Event then YUI.Event:OffOwner(Lab) end
        CloseColorPreview()
    end)
    self.frame, self.samples, self.supported = frame, {}, true
    if UISpecialFrames then table.insert(UISpecialFrames, "YUI_DevRoundedPreview") end
    local title = gui:CreateText(frame, L("title"), "font.size.title", "color.text.heading")
    title:SetPoint("TOPLEFT", 20, -18)
    local note = gui:CreateText(frame, L("note"), "font.size.sm", "color.text.secondary")
    note:SetPoint("TOPLEFT", 20, -56)
    note:SetWidth(WIDTH - 70)
    local close = gui.Form:CreateButton(frame, { width = 70, height = 26, text = L("close"), tone = "neutral",
        animate = false, motion = false, onClick = function() Lab:Close() end })
    close:SetPoint("TOPRIGHT", -14, -14)
    self.closeControl = close
    for index, spec in ipairs(SPECS) do
        local key = spec[1]
        local control = gui.Form:CreateSlider(frame, { width = 260, label = L(key == "border" and "borderWidth" or key),
            min = spec[2], max = spec[3], step = spec[4], default = self.values[key],
            value = self.values[key], precision = spec[4] < 1 and 2 or 0, animate = false, motion = false,
            onChange = function(_, value) Lab:SetParameter(key, value) end })
        control:SetPoint("TOPLEFT", 20, -110 - (index - 1) * 58)
        -- The experiment must display the committed step, including text input
        -- that normalizes back to the already selected value.
        control.inputBox:HookScript("OnEnterPressed", function(input)
            input:SetText(string.format(spec[4] < 1 and "%.2f" or "%.0f", control:GetValue()))
        end)
        self.controls[key] = control
    end
    self.colorControl = gui.Form:CreateColorPicker(frame, { width = 260, label = L("borderColor"),
        default = self.borderColor, hasAlpha = true, animate = false, motion = false,
        onChange = function(_, color)
            Lab.borderColor = { color[1] or color.r, color[2] or color.g, color[3] or color.b, color[4] or color.a or 1 }
            Lab:Refresh()
        end })
    self.colorControl:SetPoint("TOPLEFT", 20, -528)
    self.pixelControl = gui.Form:CreateCheckbox(frame, { width = 260, height = 26, text = L("pixelBorder"),
        default = false, animate = false, motion = false,
        onChange = function(_, checked) Lab.pixelBorder = checked == true; Lab:Refresh() end })
    self.pixelControl:SetPoint("TOPLEFT", 20, -568)
    self.nativeControl = gui.Form:CreateCheckbox(frame, { width = 260, height = 26, text = L("nativeCompare"),
        default = false, animate = false, motion = false,
        onChange = function(_, checked) Lab.nativeMasks = checked == true; Lab:Refresh() end })
    self.nativeControl:SetPoint("TOPLEFT", 20, -596)
    local reset = gui.Form:CreateButton(frame, { width = 124, height = 28, text = L("reset"),
        animate = false, motion = false, onClick = function() Lab:Reset() end })
    reset:SetPoint("TOPLEFT", 20, -632)
    local opaque = gui.Form:CreateButton(frame, { width = 124, height = 28, text = L("opaque"),
        animate = false, motion = false, onClick = function() Lab:SetOpaqueBaseline() end })
    opaque:SetPoint("TOPLEFT", 156, -632)
    self.opaqueControl = opaque
    local source = gui:CreateFrame(frame, { width = 96, height = 48, mouse = false })
    source:SetPoint("TOPLEFT", 20, -676)
    self.sourceTexture = source:CreateTexture(nil, "ARTWORK")
    SetPicture(self.sourceTexture)
    self.sourceTexture:SetAllPoints(source)
    gui:ApplyTexturePixelPolicy(self.sourceTexture)
    local sourceLabel = gui:CreateText(frame, L("source"), "font.size.sm", "color.text.secondary")
    sourceLabel:SetPoint("LEFT", source, "RIGHT", 12, 0)
    sourceLabel:SetWidth(140)
    for column, definition in ipairs(BACKGROUNDS) do
        local x = 310 + (column - 1) * (CARD_WIDTH + 16)
        local label = gui:CreateText(frame, L(definition[1]), "font.size.md", "color.text.heading")
        label:SetPoint("TOPLEFT", x, -110)
        local card = gui:CreateFrame(frame, { width = CARD_WIDTH, height = 550, mouse = false })
        card:SetPoint("TOPLEFT", x, -146)
        local backdrop = card:CreateTexture(nil, "BACKGROUND")
        backdrop:SetAllPoints(card)
        backdrop:SetColorTexture(definition[2], definition[2], definition[2], 1)
        for row, kind in ipairs(KINDS) do
            local sample = CreateSample(card, kind, row, definition[3], definition[2])
            self.samples[#self.samples + 1] = sample
            if not sample.supported then self.supported = false end
        end
    end
    self.status = gui:CreateText(frame, "", "font.size.md", "color.text.primary")
    self.status:SetPoint("BOTTOMLEFT", 20, 16)
    self.status:SetWidth(WIDTH - 40)
    self.status:SetJustifyH("LEFT")
    return frame
end

local function CloseForCombat() Lab:Close() end
local function RefitForDisplay() Lab:Fit() end

function Lab:Open()
    if InCombat() then Print("combat"); return end
    local gui = YUI.GUI2
    if not (gui and gui.Form and gui.Form.CreateSlider and gui.Form.CreateColorPicker
        and YUI.Assets and YUI.Assets.GetAddonRoot and YUI.Event) then Print("notLoaded"); return end
    if not (Enum and Enum.UITextureSliceMode and Enum.UITextureSliceMode.Stretched) then Print("unsupported"); return end
    if not self.values.radius then self:Reset() end
    local frame = self:Create()
    if not self.supported then Print("unsupported"); return end
    self:Fit()
    frame:Show()
    YUI.Event:OffOwner(self)
    YUI.Event:On("PLAYER_REGEN_DISABLED", CloseForCombat, self)
    YUI.Event:On("UI_SCALE_CHANGED", RefitForDisplay, self)
    YUI.Event:On("DISPLAY_SIZE_CHANGED", RefitForDisplay, self)
end

function Lab:OpenCheckCase()
    self:Open()
    if not (self.frame and self.frame:IsShown()) then return end
    CloseColorPreview()
    local values = { radius = 8, width = 162, height = 45, border = 1,
        scale = 1.5, progress = 54, opacity = 1 }
    for key, value in pairs(values) do
        self.values[key] = value
        self.controls[key]:SetValue(value, true)
    end
    self.borderColor = { 0, 0, 0, 1 }
    self.colorControl:SetValue(self.borderColor, true)
    self.pixelBorder, self.nativeMasks = false, false
    self.pixelControl:SetChecked(false, true)
    self.nativeControl:SetChecked(false, true)
    self:Refresh()
end

function Dev:HandleRoundedPreview(args)
    local text = tostring(args or ""):match("^%s*(.-)%s*$"):lower()
    local command, action = text:match("^(%S+)%s*(.-)$")
    if command ~= "rounded" then return false end
    if action == "off" then Lab:Close()
    elseif action == "reset" then
        if InCombat() then Print("combat"); return true end
        Lab:Reset(); Lab:Open()
    elseif action == "check" then Lab:OpenCheckCase()
    elseif action == "" or action == "on" then Lab:Open()
    else Print("usage") end
    return true
end
