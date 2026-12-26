local YUI = _G.YUI
local GUI = YUI and YUI.GUI2
if not GUI then return end

-- Shared shapes belong to the first loaded Core, including standalone products.
local cornerRoot
function GUI:GetCornerRoot()
    if not cornerRoot and YUI.Assets and YUI.Assets.Core then
        cornerRoot = YUI.Assets:Core("gui2\\corners\\")
    end
    return cornerRoot
end

function GUI:GetThemeCornerRadius(kind)
    if self.roundedEnabled ~= true then return 0 end
    return kind == "panel" and 6 or 4
end

local function CornerBits(value)
    if type(value) == "table" then
        if value.bits ~= nil then return CornerBits(value.bits) end
        if value.topLeft == nil and value.topRight == nil and value.bottomLeft == nil and value.bottomRight == nil then
            return 15
        end
        return (value.topLeft and 1 or 0) + (value.topRight and 2 or 0)
            + (value.bottomLeft and 4 or 0) + (value.bottomRight and 8 or 0)
    end
    if type(value) == "number" and value >= 0 and value <= 15 then return math.floor(value) end
    return 15
end

-- Keep only scalar preferences. nil inherits the theme, explicit zero opts out.
local function CornerOptions(radius, corners)
    if type(radius) == "table" then
        corners = radius
        radius = radius.radius
    elseif type(corners) == "table" and radius == nil then
        radius = corners.radius
    end
    if radius == false or radius == "square" or corners == false then radius = 0 end
    if type(radius) == "number" and radius == radius then
        radius = math.max(0, math.min(16, math.floor(radius)))
    else
        radius = nil
    end
    return radius, corners ~= nil and CornerBits(corners) or nil
end

function GUI:GetSegmentCorners(opts)
    local radius, bits = CornerOptions(opts.radius, opts.corners)
    bits = bits or 15
    local left = bits % 2 + 4 * (math.floor(bits / 4) % 2)
    return radius, left, bits - left
end

local function SetCornerRadius(frame, radius, corners)
    if frame.gui2Released then return false end
    frame.gui2ExplicitBarBinding = nil
    frame.gui2CornerRadius, frame.gui2CornerBits = CornerOptions(radius, corners)
    return frame.gui2CornerRefresh(frame, true)
end

function GUI:InitCorners(frame, opts, kind, refresh)
    if frame.gui2Released then return end
    frame.gui2CornerKind, frame.gui2CornerRefresh = kind, refresh
    frame.SetCornerRadius, frame.SetCorners = SetCornerRadius, SetCornerRadius
    frame.gui2CornerRadius, frame.gui2CornerBits = CornerOptions(opts and opts.radius, opts and opts.corners)
end

function GUI:ResolveCorners(frame)
    local radius, bits = frame.gui2CornerRadius, frame.gui2CornerBits
    if radius == nil then radius = self:GetThemeCornerRadius(frame.gui2CornerKind) end
    if bits == 0 then return 0, 15 end
    return radius, bits or 15
end

-- Projected bars already clip a stationary full-size material to the native
-- endpoint. Never mask the moving driver or read its value/texture geometry.
local function SliceMargin(radius)
    return radius <= 2 and 2 or radius <= 4 and 4 or radius <= 8 and 8
        or radius <= 12 and 12 or 16
end

local IsSecretValue = YUI.API and YUI.API.Security and YUI.API.Security.IsSecretValue or _G.issecretvalue

local function Accessible(region, releasing)
    if not region or (region.gui2Released and region ~= releasing) then return false end
    if region.CanBeAccessedInContext then
        local ok, allowed = pcall(region.CanBeAccessedInContext, region)
        return ok and not (IsSecretValue and IsSecretValue(allowed)) and allowed == true
    end
    if region.IsForbidden then
        local ok, forbidden = pcall(region.IsForbidden, region)
        return ok and not (IsSecretValue and IsSecretValue(forbidden)) and forbidden == false
    end
    return true
end

-- The anchor may be on another frame. Only the texture and mask must
-- belong to the original owner, including when removing an old binding.
local function OwnedBy(region, owner)
    if not owner or not Accessible(region) then return false end
    if not region.GetParent then
        -- Lightweight region adapters need not expose the native hierarchy.
        return region.parent == owner or (region.parent == nil and not owner.GetParent)
    end
    local ok, parent = pcall(region.GetParent, region)
    return ok and not (IsSecretValue and IsSecretValue(parent)) and parent == owner
end

-- Remember the exact requested scale on private artwork. Native readback
-- can round fractional pixels, and a new mask may already be at unit scale.
local function SetSliceScale(region, scale, shared)
    if region.gui2Released or type(scale) ~= "number" or (IsSecretValue and IsSecretValue(scale))
        or not (scale > 0 and scale < math.huge) then return false end
    local current = not shared and region.gui2CornerScale
    if current == scale then return true end
    if not current and region.GetScale then
        local ok, value = pcall(region.GetScale, region)
        if not ok or (IsSecretValue and IsSecretValue(value)) then return false end
        current = value
    end
    if current ~= scale then
        local ok, applied = pcall(region.SetScale, region, scale)
        if not ok or applied == false then return false end
    end
    region.gui2CornerScale = scale
    return true
end

local function Slice(region, root, radius, bits, inverse, wrap)
    -- Keep the same UI-unit tier on the material and the outline. A larger
    -- mask scaled down to the same nominal radius can leave the corners open.
    local margin = SliceMargin(radius)
    local scale = radius / margin
    if not SetSliceScale(region, scale) then return false end
    region:ClearTextureSlice()
    wrap = wrap or (inverse and "CLAMPTOWHITE" or "CLAMP")
    local path = root .. (inverse and "inverse-" or "mask-") .. margin .. "-" .. bits .. ".tga"
    if region:SetTexture(path, wrap, wrap, "LINEAR") == false then return false end
    region:SetTextureSliceMargins(margin, margin, margin, margin)
    region:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    return scale
end

local function CanSlice(region)
    return region and not region.gui2Released and region.SetScale and region.ClearTextureSlice and region.SetTexture
        and region.SetTextureSliceMargins and region.SetTextureSliceMode
end

-- Keep each corner at source density. Only the straight centre texel
-- stretches, so a one-pixel stroke stays opaque on small controls.
function GUI:ApplyControlSlice(region, layer, radius, pixel)
    local root = self:GetCornerRoot()
    if not (root and CanSlice(region) and Enum and Enum.UITextureSliceMode
        and Enum.UITextureSliceMode.Stretched and radius >= 2 and radius <= 16) then return false end
    local path = root .. "control-" .. layer .. "-" .. radius .. ".tga"
    region:ClearTextureSlice()
    if region:SetTexture(path, "CLAMP", "CLAMP", "LINEAR") == false then return false end
    -- Relief strips can also be reset to unit scale by the form renderer.
    if not SetSliceScale(region, pixel, layer ~= "ring") then return false end
    region:SetTextureSliceMargins(radius, radius, radius, radius)
    region:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    return true
end

-- Rounded-square icons use a 24/128 corner. The same proportion applies
-- to the original texture-backed shopping buttons and GUI2 icon slots.
local function IconRadius(side)
    return math.floor(side * (24 / 128) + .5)
end

function GUI:RefreshMenuIconStroke(slot)
    if slot.gui2Released then return false end
    local stroke = slot.gui2IconAppearanceBorder
    if not stroke or stroke.gui2Released then return false end
    if slot.gui2ThemeIcon and slot.gui2Shape == "roundedSquare" and slot.GetWidth and slot.GetHeight
        and slot.gui2IconBorderFamily == "rounded" and slot.gui2IconBorderThickness == 1 then
        local pixel = self:GetPixelSize(slot, 1, 1)
        local radius = IconRadius(math.min(slot:GetWidth(), slot:GetHeight()) / pixel)
        if stroke.gui2RingRadius == radius and stroke.gui2RingPixel == pixel then return true end
        if self:ApplyControlSlice(stroke, "ring", radius, pixel) then
            stroke.gui2RingRadius, stroke.gui2RingPixel = radius, pixel
            return true
        end
        stroke:SetTexture(self.IconAppearanceBorderTextures.rounded[1])
    end
    if stroke.gui2RingRadius then
        stroke:ClearTextureSlice()
        SetSliceScale(stroke, 1)
        stroke.gui2RingRadius, stroke.gui2RingPixel = nil, nil
    end
    return false
end

local function CanMask(target, owner)
    return OwnedBy(target, owner) and target.AddMaskTexture and target.RemoveMaskTexture
end

local function StillBound(binding)
    return binding and (binding.target or binding[1])
end

local function PrepareMask(binding, target, owner)
    if StillBound(binding) or not Accessible(owner) or not CanMask(target, owner) then return end
    local mask = binding.mask
    if not mask or binding.owner ~= owner then
        if not owner.CreateMaskTexture then return end
        local ok, created = pcall(owner.CreateMaskTexture, owner)
        if not ok or owner.gui2Released or not OwnedBy(created, owner) then return end
        mask = created
        binding.mask, binding.owner, binding.ready = mask, owner, nil
        GUI:ApplyTexturePixelPolicy(mask)
    end
    if not owner.gui2Released and OwnedBy(mask, owner) and CanSlice(mask) then return mask end
end

-- Keep only successful attachments. Layer and line arrays can change
-- between binding and teardown, so never infer users from the current UI.
local function BindTarget(binding, target, owner)
    local mask = binding.mask
    if binding.owner ~= owner or not Accessible(owner) or not CanMask(target, owner)
        or not OwnedBy(mask, owner) then return false end
    if binding.target == target then return true end
    for i = 1, #binding do
        if binding[i] == target then return true end
    end
    local ok, added = pcall(target.AddMaskTexture, target, mask)
    if not ok or added == false then return false end
    if binding.target then binding[#binding + 1] = target else binding.target = target end
    return true
end

local function RemoveTarget(binding, target, releasing)
    local owner, mask = binding.owner, binding.mask
    if not Accessible(owner, releasing) or not OwnedBy(target, owner) or not OwnedBy(mask, owner)
        or not target.RemoveMaskTexture then return false end
    local ok, removed = pcall(target.RemoveMaskTexture, target, mask)
    return ok and removed ~= false
end

local function Detach(binding, releasing)
    if not binding then return end
    if binding.clip then Detach(binding.clip, releasing) end
    for i = #binding, 1, -1 do
        if RemoveTarget(binding, binding[i], releasing) or releasing then
            binding[i] = binding[#binding]
            binding[#binding] = nil
        end
    end
    if binding.target and (RemoveTarget(binding, binding.target, releasing) or releasing) then
        binding.target = nil
    end
end

local function Attach(binding, target, owner, bounds, root, radius, bits, inverse, inset, wrap)
    if not bounds or bounds.gui2Released then return false end
    local mask = PrepareMask(binding, target, owner)
    local scale = mask and Slice(mask, root, radius, bits, inverse, wrap)
    if not scale then return false end
    mask:ClearAllPoints()
    -- SetPoint offsets are in the scaled mask's local units.
    local offset = inset / scale
    mask:SetPoint("TOPLEFT", bounds, "TOPLEFT", offset, -offset)
    mask:SetPoint("BOTTOMRIGHT", bounds, "BOTTOMRIGHT", -offset, offset)
    return BindTarget(binding, target, owner)
end

-- A clipped StatusBar can rasterize an extra row/column. Its fixed track
-- does not. Keep the calibrated colour under a translucent stroke, and
-- stop only the projected material at the four outer bounds. Slice the
-- white mask so its filter transition stays 1/8 pixel wide at any size.
local function ClipMaterial(state, owner, fill)
    local clip = state.clip
    if not clip then
        clip = {}
        state.clip = clip
    end
    local mask = PrepareMask(clip, fill, owner)
    if not mask or not SetSliceScale(mask, state.pixel / 8) then return false end
    if not clip.ready then
        if mask:SetTexture("Interface\\Buttons\\WHITE8x8",
            "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "LINEAR") == false then
            return false
        end
        mask:SetTextureSliceMargins(1, 1, 1, 1)
        mask:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
        mask:SetPoint("TOPLEFT", state.track, "TOPLEFT", .5, -.5)
        mask:SetPoint("BOTTOMRIGHT", state.track, "BOTTOMRIGHT", -.5, .5)
        clip.ready = true
    end
    return BindTarget(clip, fill, owner)
end

local function ShowEdges(edges, shown)
    edges.top:SetShown(shown)
    edges.bottom:SetShown(shown)
    edges.left:SetShown(shown)
    edges.right:SetShown(shown)
end

local function DetachMasks(state, releasing)
    if not state then return end
    state.active, state.strips = false, nil
    Detach(state.lines, releasing)
    Detach(state.clip, releasing)
    Detach(state.fill, releasing)
    Detach(state.back, releasing)
    Detach(state.hole, releasing)
    Detach(state.stripBinding, releasing)
    if state.tintMaterials then
        for i = 1, #state.tintMaterials do Detach(state.tints[state.tintMaterials[i]], releasing) end
        state.tintMaterials = nil
    end
    if state.resourceLayers then
        for _, binding in pairs(state.resourceLayers) do Detach(binding, releasing) end
    end
end

-- ReleaseWidgetTree marks the frame first, then visits its still-owned
-- regions. Never restore chrome, run layout or start a refresh here.
function GUI:ReleaseWidgetCorners(frame)
    if not frame then return end
    DetachMasks(frame.gui2StaticCorners, frame)
    DetachMasks(frame.gui2BarCorners, frame)
    for i = 1, frame.gui2RoundedCellCount or 0 do
        DetachMasks(frame.resourceCells[i].gui2BarCorners, frame)
    end
    DetachMasks(frame.gui2ButtonCorners, frame)
end

local function OwnsEdges(owner, edges)
    return edges and Accessible(owner) and OwnedBy(edges.top, owner) and OwnedBy(edges.bottom, owner)
        and OwnedBy(edges.left, owner) and OwnedBy(edges.right, owner)
end

local function Unbind(state, thickness)
    local strips = state.strips
    DetachMasks(state)
    if state.stroke and Accessible(state.overlay) and OwnedBy(state.stroke, state.overlay) then
        state.stroke:Hide()
    end
    if strips and OwnsEdges(state.overlay, state.edges) and Accessible(state.track) then
        GUI:LayoutPixelBorder(state.edges, state.track, thickness or state.thickness)
    end
end

-- Once the border consumes the entire radius, the opening is rectangular.
-- Reuse the four native edges. Only the horizontal strips own the corners.
local function SquareOpening(state, overlay, radius)
    local edges = state.edges
    if not CanMask(edges.bottom, overlay) then return false end
    local binding = state.stripBinding or {}
    state.stripBinding = binding
    local mask = PrepareMask(binding, edges.top, overlay)
    state.outer = mask
    if not mask or not Slice(mask, state.root, radius, state.bits, false) then return false end
    mask:ClearAllPoints()
    mask:SetAllPoints(state.bounds or overlay)
    if not BindTarget(binding, edges.top, overlay) or not BindTarget(binding, edges.bottom, overlay) then
        return false
    end
    state.strips = true
    return true
end

-- The normal chrome pass resets both vertical anchors on every restyle.
local function TrimSides(edges, overlay, border)
    edges.left:ClearAllPoints()
    edges.left:SetPoint("TOPLEFT", overlay, "TOPLEFT", 0, -border)
    edges.left:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", 0, border)
    edges.right:ClearAllPoints()
    edges.right:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", 0, -border)
    edges.right:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", 0, border)
end

-- Cropped icon art must sample one continuous mask, just like an IconSlot.
-- Only the independent rim is sliced. Reuse the binding for theme changes.
local function AttachIcon(binding, target, owner, bounds)
    local path = GUI:GetIconAppearanceMask("roundedSquare", "thin")
    local mask = path and PrepareMask(binding, target, owner)
    if not mask then return false end
    -- An explicit radius or a rectangular layout may have used this mask.
    if mask.gui2CornerScale then
        mask:ClearTextureSlice()
        if not SetSliceScale(mask, 1) then return false end
        mask.gui2CornerScale, binding.ready = nil, nil
    end
    if binding.ready ~= path then
        if mask:SetTexture(path, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") == false then return false end
        binding.ready = path
    end
    mask:ClearAllPoints()
    mask:SetAllPoints(bounds)
    return BindTarget(binding, target, owner)
end

-- Common fill and stroke. Only a projected bar has a second, moving material.
local function Bind(state, overlay, background, radius, border, projection, fill)
    local track = state.track
    local bits, root = state.bits, state.root
    -- If a previous user could not be detached, do not reslice either
    -- side of the binding. A later refresh can retry the removal.
    if StillBound(state.hole) or StillBound(state.back) or StillBound(state.fill)
        or StillBound(state.clip) or StillBound(state.stripBinding) or StillBound(state.lines) then return false end
    if not Accessible(overlay) or (state.stroke and not OwnedBy(state.stroke, overlay)) then return false end
    state.overlay = overlay
    -- Shrink the backing without cutting the straight edges out from under a
    -- translucent stroke. The sub-texel limit is checked by the coverage test.
    local inset = math.min(border / 2, radius / 2, .75) * state.alpha * state.alpha
    local wrap = "CLAMP"
    -- Keep half a source texel on either side of the transition even
    -- if the client samples the mask at the material's unit scale.
    local minimumInset = .5
    if not fill then
        -- The stationary button cannot overrun its bounds. Paint all the way
        -- under the stroke, with its exact slice margins, scale and anchors.
        inset = 0
    elseif state.alpha == 1 and border > 0 and 2 * minimumInset <= border + state.pixel / 2 then
        -- The projected fill can cover one more screen row than the stroke.
        -- CLAMP repeats that row. Fade to zero by the outer edge, including
        -- for a single physical pixel: inset >= (radius - inset) / (2 * margin).
        wrap = "CLAMPTOBLACKADDITIVE"
        if border >= 2 and radius > border then inset = math.floor(border / 2) end
        inset = math.max(inset, minimumInset)
    elseif state.alpha == 1 then
        -- The separate rectangular guard stops overrun at high zoom.
        -- Use the whole outer curve to avoid opening a gap inside it.
        inset = 0
    end
    if state.iconMask then
        if not AttachIcon(state.back, background, track, state.bounds) then return false end
    elseif (fill and not Attach(state.fill, fill, projection, track, root, radius - inset, bits, false, inset, wrap))
        or not Attach(state.back, background, track, state.bounds or track, root, radius - inset, bits, false, inset, wrap)
        or (fill and wrap == "CLAMP" and not ClipMaterial(state, projection, fill)) then
        return false
    end
    state.inset, state.wrap = inset, wrap
    if border == 0 then return true end
    if radius <= border then return SquareOpening(state, overlay, radius) end
    local stroke = state.stroke
    if not stroke then
        stroke = overlay:CreateTexture(nil, "OVERLAY", nil, 7)
        if not OwnedBy(stroke, overlay) then return false end
        GUI:ApplyTexturePixelPolicy(stroke)
        stroke:SetAllPoints(state.bounds or overlay)
        state.stroke = stroke
    end
    if state.pixelRadius and GUI:ApplyControlSlice(stroke, "ring", state.pixelRadius, state.pixel) then
        return true
    end
    if state.iconMask then
        -- Match the IconSlot fallback outside the 2–16 px ring range.
        if not CanSlice(stroke) then return false end
        stroke:ClearTextureSlice()
        return SetSliceScale(stroke, 1) and stroke:SetTexture(GUI.IconAppearanceBorderTextures.rounded[1]) ~= false
    end
    return CanSlice(stroke) and Slice(stroke, root, radius, bits, false)
        and Attach(state.hole, stroke, overlay, state.bounds or overlay, root, radius - border, bits, true, border)
end

local function RestoreBarEdges(frame, state, thickness)
    if not OwnsEdges(state.overlay, state.edges) then return end
    local config = frame.gui2ResourceDisplayConfig
    local separate = config and (config.mode == "cells" or config.mode == "dots")
    ShowEdges(state.edges, not separate and thickness > 0)
    if not frame.resourceBorderEdges and frame.collapseAdjacentBorder and GUI.RestoreProgressCornerEdges then
        GUI:RestoreProgressCornerEdges(frame)
    end
end

local function RejectBarLayer(frame, state)
    state.failedFill, state.failedTints = state.fill.target, frame.gui2AuraBarThresholdMaterials
    Unbind(state)
    RestoreBarEdges(frame, state, state.thickness)
    return false
end

-- A swing marker may be created after the first duration arrives, or move
-- all the way to an endpoint. All lines live on one fixed decoration layer.
function GUI:BindResourceCornerLines(frame)
    if frame.gui2Released then return end
    local state, lines = frame.gui2BarCorners, frame.resourceLines
    if not (state and state.active and lines and lines[1] and Accessible(state.track)) then return end
    local owner = frame.resourceDecorationOverlay
    local binding = state.lines
    if not binding then
        binding = {}
        state.lines = binding
    end
    if binding.target then
        local line = lines[#lines]
        if OwnedBy(line, owner) and not BindTarget(binding, line, owner) then return RejectBarLayer(frame, state) end
    elseif Attach(binding, lines[1], owner, state.track, state.root,
        state.radius - state.inset, state.bits, false, state.inset, state.wrap) then
        for i = 2, #lines do
            if not BindTarget(binding, lines[i], owner) then return RejectBarLayer(frame, state) end
        end
    else
        return RejectBarLayer(frame, state)
    end
end

local function BindBarLayer(state, binding, owner, fill)
    if not Attach(binding, fill, owner, state.track, state.root,
        state.radius - state.inset, state.bits, false, state.inset, state.wrap) then return false end
    if state.wrap ~= "CLAMP" then return true end
    binding.track, binding.pixel = state.track, state.pixel
    return ClipMaterial(binding, owner, fill)
end

-- Called only inside the native initializer. No reference to the texture,
-- mask or owner may survive on the public resource slot.
function GUI:BindResourceDurationCorners(frame, owner)
    if frame.gui2Released then return false end
    local state = frame.gui2BarCorners
    if not (state and state.active) then return true end
    if not Accessible(owner) or not owner.GetStatusBarTexture or not Accessible(state.track) then return false end
    local fill = owner:GetStatusBarTexture()
    if not (fill and owner.CreateMaskTexture) then return false end
    local binding = {}
    if not BindBarLayer(state, binding, owner, fill) then
        Detach(binding)
        return false
    end
    return true
end

-- Artwork, hover tints and relief lines on the same widget can all reference
-- the centre's mask. Do not resize or crop their source texture coordinates.
function GUI:AddCornerLayer(frame, texture)
    if not Accessible(frame) or not CanMask(texture, frame)
        or (self.RefreshThemedIconTexture and texture.RefreshTheme == self.RefreshThemedIconTexture)
        or texture == frame.Center or texture == frame.gui2CornerTexture then return end
    local layers = frame.gui2CornerLayers
    if not layers then
        layers = {}
        frame.gui2CornerLayers = layers
    end
    for i = 1, #layers do
        if layers[i] == texture then return end
    end
    layers[#layers + 1] = texture
    local state = frame.gui2StaticCorners
    if state and state.active then BindTarget(state.back, texture, frame) end
end

local function BindLayerMasks(state)
    local owner, binding = state.track, state.back
    if state.partial then
        local edges = state.edges
        if not BindTarget(binding, edges.top, owner) or not BindTarget(binding, edges.bottom, owner)
            or not BindTarget(binding, edges.left, owner) or not BindTarget(binding, edges.right, owner) then
            return false
        end
    end
    local layers = owner.gui2CornerLayers
    if layers then
        for i = 1, #layers do BindTarget(binding, layers[i], owner) end
    end
    return true
end

-- The existing 128px soft shadow surrounds a 96px square with an 18px
-- radius. Keep the 16px transparent padding outside the painted surface.
local function SetPanelShadow(state, shadow)
    if state.shadow and state.shadow ~= shadow then
        if Accessible(state.shadow) then
            if OwnedBy(state.shadowTexture, state.shadow) then state.shadowTexture:Hide() end
            state.shadow.gui2CornerShadowActive = nil
            state.shadow:SetBackdropBorderColor(GUI:GetColor("color.overlay.shadow"))
        end
        state.shadow = nil
    end
    if not Accessible(shadow) then return end
    local texture = state.shadowTexture
    if texture and not OwnedBy(texture, shadow) then return end
    if not texture then
        texture = shadow:CreateTexture(nil, "ARTWORK")
        if not OwnedBy(texture, shadow) then return end
        state.shadowTexture = texture
        GUI:ApplyTexturePixelPolicy(texture)
        if not CanSlice(texture)
            or texture:SetTexture(YUI.Assets:Core("gui2\\shapes\\shadow-roundedSquare.tga"), "CLAMP", "CLAMP", "LINEAR") == false then
            texture:Hide()
            state.shadowUnsupported = true
            return
        end
        texture:SetTextureSliceMargins(34, 34, 34, 34)
        texture:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    end
    if state.shadowUnsupported then return end
    if not state.shadow or state.shadowRadius ~= state.radius or state.shadowBounds ~= state.bounds then
        if not SetSliceScale(texture, state.radius / 18) then return end
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", state.bounds, "TOPLEFT", -16, 16)
        texture:SetPoint("BOTTOMRIGHT", state.bounds, "BOTTOMRIGHT", 16, -16)
        state.shadowRadius, state.shadowBounds = state.radius, state.bounds
    end
    state.shadow = shadow
    shadow.gui2CornerShadowActive = true
    shadow:SetBackdropBorderColor(0, 0, 0, 0)
    texture:SetVertexColor(GUI:GetColor("color.overlay.shadow"))
    texture:Show()
end

local function ActiveTooltipBorder(frame)
    if frame.gui2NativeBorderActive and frame.gui2NativeFrameBorderStyle == "tooltip" then
        return frame.gui2NativeFallbackBorderActive and frame.gui2NativeFallbackBorder or frame.gui2NativeBorder
    end
end

-- Align only the painted rectangle. The draggable frame and its saved
-- anchor stay untouched, including when the native tooltip skin returns.
local function ReleaseStaticCorners(state, partial)
    if not (state and (state.active or partial)) then return false end
    local frame = state.track
    if not Accessible(frame) then return false end
    SetPanelShadow(state, nil)
    Unbind(state)
    -- Only plain, zero-inset BackdropTemplate centres are eligible.
    local native = ActiveTooltipBorder(frame)
    if Accessible(native) then native:Show() end
    if not state.texture and not frame.gui2RoundedBackdrop and OwnedBy(state.bounds, frame) then
        state.bounds:ClearAllPoints()
        state.bounds:SetAllPoints(frame)
    end
    if (state.edges or (not state.texture and frame.gui2CornerFillOnly)) and OwnsEdges(frame, frame.gui2Borders) then
        GUI:RefreshBorderVisibility(frame)
    end
    if frame.gui2RefreshRelief then frame:gui2RefreshRelief() end
    return false
end

-- Mask the actual backdrop so SetBackdropColor, including alpha, continues
-- to work. The same centre is the snapped reference for both contours.
function GUI:ApplyStaticCorners(frame, radius, bits, restyled)
    if not Accessible(frame) then return false end
    local state = frame.gui2StaticCorners
    if state and state.track ~= frame then return false end
    local texture = frame.gui2CornerTexture
    local background, edges = texture or frame.Center, frame.gui2Borders
    if frame.gui2CornerFillOnly then edges = nil end
    if radius <= 0 or frame.gui2RoundedBackdrop or frame.gui2NativeDropdown
        or (frame.gui2NativeFrameBorder and frame.gui2NativeFrameBorderStyle ~= "tooltip")
        or (frame.gui2ButtonCorners and frame.gui2ButtonCorners.installed)
        or not (CanMask(background, frame)
            and frame.CreateMaskTexture and Enum and Enum.UITextureSliceMode and Enum.UITextureSliceMode.Stretched) then
        return ReleaseStaticCorners(state)
    end
    local root = self:GetCornerRoot()
    if not root then return ReleaseStaticCorners(state) end
    local bounds = texture or frame
    local width, height = bounds:GetWidth(), bounds:GetHeight()
    local pixel = self:GetPixelSize(frame, 1, 1)
    local short = math.floor(math.min(width, height) / pixel + .5) * pixel
    if texture and frame.gui2CornerFillOnly and frame.gui2CornerKind == "capsule" then
        -- 无边框细条可让两段圆弧在中间相接。保留小数半径，2.5 高的条也能得到圆头。
        radius = math.min(radius, width * .5, height * .5)
    else
        radius = math.min(radius, math.floor((short - 1) / 2))
    end
    local partial = edges and frame.gui2BorderSides ~= nil
    local thickness = edges and (edges.widthPixels or self:GetMetric(edges.widthKey, 1)) or 0
    local border = edges and not partial and self:GetPixelSize(frame, thickness, 1) or 0
    local pixelRadius
    local menuIcon
    if bits == 15 and border == pixel and frame.gui2CornerKind == "menuIcon"
        and frame.gui2CornerRadius == nil and math.abs(width - height) < pixel then
        menuIcon = true
    end
    if menuIcon or (bits == 15 and border == pixel and (frame.gui2PixelOutline or frame.gui2Relief == "hairline")) then
        local n = menuIcon and IconRadius(short / pixel) or math.floor(radius / pixel + .5)
        if n >= 2 and n <= 16 and 2 * n * pixel < short then
            pixelRadius = n
            if menuIcon then radius = n * pixel end
        end
    end
    if radius < 1 or 2 * border >= short then
        return ReleaseStaticCorners(state)
    end
    if not state then
        state = { track = frame, fill = {}, back = {}, hole = {}, alpha = 1 }
        frame.gui2StaticCorners = state
    end
    local rebind = not state.active or state.radius ~= radius or state.bits ~= bits
        or state.border ~= border or state.root ~= root or state.bounds ~= background or state.edges ~= edges
        or state.partial ~= partial or state.pixelRadius ~= pixelRadius or state.iconMask ~= menuIcon
    if (rebind or restyled) and ((edges and not OwnsEdges(frame, edges))
        or (state.stroke and not OwnedBy(state.stroke, frame))) then
        return ReleaseStaticCorners(state)
    end
    if rebind then
        Unbind(state, thickness)
        if state.stroke and state.bounds ~= background then
            state.stroke:ClearAllPoints()
            state.stroke:SetAllPoints(background)
        end
        state.radius, state.bits, state.root = radius, bits, root
        state.pixelRadius, state.iconMask = pixelRadius, menuIcon
        state.border, state.thickness, state.pixel = border, thickness, pixel
        state.edges, state.bounds = edges, background
        state.partial, state.texture = partial, texture
        -- Keep the mask and the one-pixel rim concentric at fractional UI scales.
        if not Bind(state, frame, background, pixelRadius and pixelRadius * pixel or radius, border)
            or not BindLayerMasks(state) then
            return ReleaseStaticCorners(state, true)
        end
        state.active = true
        if frame.gui2RefreshRelief then frame:gui2RefreshRelief() end
        if frame.gui2Released then return false end
        if edges then
            ShowEdges(edges, false)
            if state.strips then
                self:LayoutPixelBorder(edges, background, thickness, 0, 0, border)
                TrimSides(edges, background, border)
            elseif not partial then
                state.stroke:SetVertexColor(edges.colorR, edges.colorG, edges.colorB, edges.colorA)
            end
            self:RefreshBorderVisibility(frame)
        elseif not texture and frame.gui2CornerFillOnly then
            self:RefreshBorderVisibility(frame)
        end
    end
    if rebind or restyled then
        -- Only the tooltip trim created by GUI2 may be replaced. Native
        -- game tooltips, title bars and independent window skins are untouched.
        local native = ActiveTooltipBorder(frame)
        if Accessible(native) then native:Hide() end
        SetPanelShadow(state, frame.gui2Shadow or frame.gui2CornerShadow)
    end
    if texture then return true end
    local x, y = self:GetPixelOriginCorrection(frame)
    if rebind or restyled or state.x ~= x or state.y ~= y or state.width ~= width
        or state.height ~= height or state.pixel ~= pixel then
        state.x, state.y, state.width, state.height, state.pixel = x, y, width, height, pixel
        background:ClearAllPoints()
        background:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, y)
        self:SetPixelSnappedSize(background, width, height, 1, 1)
    end
    return true
end

local function LayoutButtonSurface(button)
    if not Accessible(button) then return false end
    local state = button.gui2ButtonCorners
    local background = state.bounds
    if not OwnedBy(background, button) or (state.stroke and not OwnedBy(state.stroke, button)) then
        Unbind(state)
        return false
    end
    local pixel = GUI:GetPixelSize(button, 1, 1)
    local x, y = GUI:GetPixelOriginCorrection(button)
    background:ClearAllPoints()
    background:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", x, y)
    GUI:SetPixelSnappedSize(background, button:GetWidth(), button:GetHeight(), 1, 1)
    if state.active and state.pixel == pixel then return true end
    Unbind(state)
    state.pixel = pixel
    if state.radius <= pixel or not Bind(state, button, background, state.radius, pixel) then
        Unbind(state)
        background:Hide()
        return false
    end
    state.active = true
    background:Show()
    state.stroke:Show()
    return true
end

-- Static four-corner surface with an opaque one-physical-pixel outline.
function GUI:CreateRoundedButtonSurface(button, root, radius)
    if not (Accessible(button) and button.CreateMaskTexture and root and radius and radius > 0
        and Enum and Enum.UITextureSliceMode and Enum.UITextureSliceMode.Stretched) then return end
    local state = button.gui2ButtonCorners
    if state and state.active then
        if OwnedBy(state.stroke, button) and OwnedBy(state.bounds, button) then return state.stroke, state.bounds end
        Unbind(state)
        return
    end
    if not state then
        local background = button:CreateTexture(nil, "BACKGROUND", nil, 1)
        if not OwnedBy(background, button) then return end
        self:ApplyTexturePixelPolicy(background)
        background:SetColorTexture(1, 1, 1, 1)
        state = {track=button, bounds=background, bits=15, alpha=1, fill={}, back={}, hole={}}
        button.gui2ButtonCorners = state
    end
    state.root, state.radius = root, radius
    if not LayoutButtonSurface(button) then return end
    ReleaseStaticCorners(button.gui2StaticCorners)
    if not state.installed then
        state.installed = true
        local previous = button.UpdateGUI2PixelLayout
        function button:UpdateGUI2PixelLayout()
            if self.gui2Released then return end
            if previous then previous(self) end
            LayoutButtonSurface(self)
        end
    end
    return state.stroke, state.bounds
end

function GUI:ReleaseAuraThresholdCorners(frame)
    local state = frame.gui2BarCorners
    if not (state and state.tints) then return end
    for _, binding in pairs(state.tints) do Detach(binding) end
    state.tintMaterials, state.failedFill, state.failedTints = nil, nil, nil
end

-- Direct stack tints are public, full-track StatusBars. Their owner can
-- change without affecting the geometry of the progress projection.
local function BindAuraThresholds(frame, state)
    local materials = frame.gui2AuraBarThresholdMaterials
    if materials == state.tintMaterials then return true end
    if state.tintMaterials then GUI:ReleaseAuraThresholdCorners(frame) end
    if not materials then return true end
    state.tintMaterials = materials
    if not state.tints or state.tintPool ~= frame.gui2DirectThresholdPool then
        state.tints, state.tintPool = {}, frame.gui2DirectThresholdPool
    end
    for i = 1, #materials do
        local owner = materials[i]
        local binding = state.tints[owner] or {}
        state.tints[owner] = binding
        if not Accessible(owner) or not owner.GetStatusBarTexture
            or not BindBarLayer(state, binding, owner, owner:GetStatusBarTexture()) then return false end
    end
    return true
end

function GUI:RefreshProjectedBarCorners(frame, restyled, previewColor)
    if not frame or frame.gui2Released then return false end
    local state = frame.gui2BarCorners
    if not (state and state.style) then return false end
    local style, track = state.style, frame.track
    local overlay = frame.resourceBorderOverlay or frame.nativeBorderOverlay
    local projection = frame.nativeVisibleStatusBar
    if not track or track.gui2Released or not projection or projection.gui2Released
        or not overlay or overlay.gui2Released then return false end
    if frame.gui2FilteredAuraBar and (not Accessible(track) or not Accessible(projection)
        or not Accessible(overlay)) then return false end
    local color = previewColor or style.borderColor
    local pixel = self:GetPixelSize(track, 1, 1)
    -- Reserve one physical pixel for the middle slice. Flooring in UI
    -- units would shrink a 9px track's 4px corners to 2.625px at 1440p/.7.
    local shortPixels = math.floor(math.min(frame.barWidth, frame.barHeight) / pixel + 0.5)
    local shortSide = shortPixels * pixel
    local cap = (shortPixels - 1) * 0.5 * pixel
    local radius = math.min(cap, state.request)
    local thickness = style.borderThickness or 0
    local border = thickness > 0 and color[4] > 0 and self:GetPixelSize(track, thickness, thickness) or 0
    local fill = projection:GetStatusBarTexture()
    -- A native projection supplies a separate, addon-owned background.
    -- Do not bind the original status bar's art or its timer texture.
    local background = frame.gui2ProjectedTrackTexture or track.Center
    local valid = radius >= 1 and border * 2 < shortSide and fill and not fill.gui2Released and fill.AddMaskTexture
        and fill.RemoveMaskTexture and background and not background.gui2Released
        and background.AddMaskTexture and background.RemoveMaskTexture
    if not valid and not restyled and not state.active and state.thickness == thickness then
        return false
    end
    -- Native samples may refresh the bridge every frame. Retry a rejected
    -- layer on a restyle or a new contour/material, not on each count.
    if state.failedFill then
        if not restyled and state.failedFill == fill and state.failedTints == frame.gui2AuraBarThresholdMaterials
            and state.radius == radius and state.border == border and state.pixel == pixel
            and state.alpha == color[4] and state.boundBits == state.bits and state.boundRoot == state.root
            and state.track == track and state.overlay == overlay then return false end
        state.failedFill, state.failedTints = nil, nil
    end
    if not valid or not state.active or state.radius ~= radius or state.border ~= border or state.pixel ~= pixel
        or state.alpha ~= color[4] or state.boundBits ~= state.bits or state.boundRoot ~= state.root
        or state.fill.owner ~= projection or state.fill.target ~= fill or state.back.target ~= background
        or state.track ~= track or state.overlay ~= overlay or state.edges ~= (frame.resourceBorderEdges or frame.nativeBorderEdges) then
        Unbind(state, thickness)
        if state.track ~= track or state.overlay ~= overlay then
            if state.clip then state.clip.ready = nil end
            if state.overlay ~= overlay then state.stroke = nil end
            state.track, state.overlay = track, overlay
        end
        state.edges = frame.resourceBorderEdges or frame.nativeBorderEdges
        if not OwnsEdges(overlay, state.edges) then return false end
        state.pixel = pixel
        state.radius, state.border, state.alpha, state.thickness = radius, border, color[4], thickness
        state.boundBits, state.boundRoot = state.bits, state.root
        if not valid or not Bind(state, overlay, background, radius, border, projection, fill) then
            Unbind(state)
            RestoreBarEdges(frame, state, thickness)
            return false
        end
        state.active = true
        if frame.resourceLines and self:BindResourceCornerLines(frame) == false then return false end
        state.revision = (state.revision or 0) + 1
    elseif not restyled and state.tintMaterials == frame.gui2AuraBarThresholdMaterials then
        return true
    elseif not OwnsEdges(overlay, state.edges) or (state.stroke and not OwnedBy(state.stroke, overlay)) then
        Unbind(state)
        return false
    end
    if not BindAuraThresholds(frame, state) then return RejectBarLayer(frame, state) end
    -- ApplyStatusBarChrome can restore the original edges on a cold restyle.
    ShowEdges(state.edges, state.strips == true)
    if state.strips then
        TrimSides(state.edges, overlay, border)
    elseif border > 0 then
        state.stroke:SetVertexColor(color[1], color[2], color[3], color[4])
        state.stroke:Show()
    end
    return true
end

-- Optional after ApplyStatusBarChrome. The caller owns a set of positive and
-- inverse contours indexed by the TL/TR/BL/BR bit mask (1, 2, 4, 8).
function GUI:SetProjectedBarCorners(frame, corners, style, root, restyled, preview)
    if not frame or frame.gui2Released or (frame.track and frame.track.gui2Released) then return false end
    if not frame.gui2CornerUpdating then
        frame.gui2ExplicitBarBinding = corners and true or nil
    end
    local state = frame.gui2BarCorners
    local overlay = frame.resourceBorderOverlay or frame.nativeBorderOverlay
    local edges = frame.resourceBorderEdges or frame.nativeBorderEdges
    if not corners or not root or not style or not style.borderColor
        or not (corners.radius and corners.radius >= 1 and corners.bits and corners.bits >= 1 and corners.bits <= 15)
        or not (frame.gui2ProjectedFill and frame.nativeVisibleStatusBar and overlay
            and frame.nativeVisibleStatusBar.GetStatusBarTexture
            and type(frame.barWidth) == "number" and type(frame.barHeight) == "number"
            and edges and frame.track and frame.track.CreateMaskTexture
            and frame.nativeVisibleStatusBar.CreateMaskTexture and overlay.CreateMaskTexture
            and Enum and Enum.UITextureSliceMode and Enum.UITextureSliceMode.Stretched) then
        if state and state.style then
            local thickness = (style or state.style).borderThickness or 0
            Unbind(state, thickness)
            RestoreBarEdges(frame, state, thickness)
            state.style, state.failedFill, state.failedTints = nil, nil, nil
        end
        return false
    end
    if not state then
        state = { track = frame.track, overlay = overlay, edges = edges, fill = {}, back = {}, hole = {} }
        frame.gui2BarCorners = state
    end
    state.style, state.root = style, root
    state.request, state.bits = math.min(16, math.floor(corners.radius)), math.floor(corners.bits)
    return self:RefreshProjectedBarCorners(frame, restyled ~= false, preview)
end

-- Points own their silhouette. Rectangles use either the common stationary
-- track or one stationary track per cell, including during native recharge.
function GUI:CanRoundResourceBar(config)
    if not config then return true end
    return not config.mode or config.mode == "bar" or config.mode == "divided" or config.mode == "cells"
end

-- Each StatusBar owns its texture. Anchor its mask to the fixed outline,
-- never to its moving fill or recharge gate. Only layout/style visits here.
local function ResourceLayer(state, owner)
    if not Accessible(owner) or not owner.GetStatusBarTexture then return false end
    local target = owner:GetStatusBarTexture()
    local layers = state.resourceLayers
    if not layers then
        layers = {}
        state.resourceLayers = layers
    end
    local binding = layers[owner]
    if not binding then
        binding = {}
        layers[owner] = binding
    end
    binding.used = true
    if target and binding.target == target and binding.revision == state.revision then return true end
    Detach(binding)
    if StillBound(binding) or StillBound(binding.clip) or not BindBarLayer(state, binding, owner, target) then
        return false
    end
    binding.revision = state.revision
    return true
end

local function ResourceLayers(frame, config, cell)
    local state = (cell or frame).gui2BarCorners
    local thresholds = config.thresholdColorEnabled and config.valueKind == "discrete" and config.thresholds
    local low = thresholds and thresholds.low and thresholds.low.enabled
    local high = config.chargedPointColor or config.hasChargedPoints or thresholds and thresholds.high and thresholds.high.enabled
    local recharge = config.rechargeProgress or config.independentCells
    if not cell and config.partialRecharge and not ResourceLayer(state, frame.resourcePartialBar) then return false end
    if low or high or recharge then
        -- Whole bars have fixed logical segments. Only those intersecting
        -- an end curve need masks, even when the radius spans several.
        local metrics = not cell and frame.gui2ResourceLogicalMetrics
        local count = metrics and metrics.count or 1
        local extent = state.radius / state.pixel + 1
        for i = 1, count do
            local segment = metrics and metrics.cells[i]
            if not segment or segment.offsetPixels < extent
                or segment.offsetPixels + segment.mainPixels > metrics.totalMainPixels - extent then
                local colors = cell or frame.resourceSecretOverlayCells[i]
                if low and (not ResourceLayer(state, colors.thresholdLow)
                    or not ResourceLayer(state, colors.thresholdReset)) then return false end
                if high and not ResourceLayer(state, colors.thresholdHigh) then return false end
                if recharge and not ResourceLayer(state, (cell or frame.resourceRechargeCells[i]).rechargeBar) then
                    return false
                end
            end
        end
    end
    if state.resourceLayers then
        for _, binding in pairs(state.resourceLayers) do
            if not binding.used and binding.target then Detach(binding) end
            binding.used = nil
        end
    end
    return true
end

local function ClearResourceCells(frame, keep)
    for i = keep + 1, frame.gui2RoundedCellCount or 0 do
        local cell = frame.resourceCells[i]
        local state = cell.gui2BarCorners
        if state and state.style then
            GUI:SetProjectedBarCorners(cell, nil, state.style)
            -- The point renderer has already painted its own rim.
            if frame.gui2ResourceDisplayConfig.mode == "dots" then ShowEdges(cell.borderEdges, false) end
        end
    end
    frame.gui2RoundedCellCount = keep > 0 and keep or nil
end

function GUI:ClearResourceCornerShape(frame)
    if frame.gui2RoundedCellCount then ClearResourceCells(frame, 0) end
    local state = frame.gui2BarCorners
    if state and state.style then self:SetProjectedBarCorners(frame, nil, state.style) end
end

local function RoundResourceCells(frame, config, params, style, root, restyled, preview)
    local count = frame.gui2ResourceActiveCellCount or 0
    ClearResourceCells(frame, count)
    for i = 1, count do
        local cell = frame.resourceCells[i]
        cell.track, cell.gui2ProjectedTrackTexture = cell.host, cell.background
        cell.gui2ProjectedFill = true
        cell.nativeVisibleStatusBar, cell.nativeBorderOverlay = cell.statusBar, cell.borderOverlay
        cell.nativeBorderEdges = cell.borderEdges
        cell.barWidth, cell.barHeight = cell.gui2ResourceShadowWidth, cell.gui2ResourceShadowHeight
        if not GUI:SetProjectedBarCorners(cell, params, style, root, restyled, preview)
            or not ResourceLayers(frame, config, cell) then
            ClearResourceCells(frame, 0)
            return false
        end
    end
    return count > 0
end

local function BarStyle(frame)
    local snapshot = frame.gui2CornerBarStyle
    if snapshot and snapshot.borderColor then return snapshot end
    local style = frame.gui2CornerFallbackStyle
    if not style then
        style = { borderColor = {} }
        frame.gui2CornerFallbackStyle = style
    end
    local color = style.borderColor
    local border = frame.track.gui2Borders
    if frame.resourceBorderEdges then
        local size = frame.gui2ResourceBorder
        style.borderThickness = tonumber(size) or GUI.GetIconBorderThickness and GUI:GetIconBorderThickness(size) or 1
        local c = frame.gui2ResourceBorderColor
        if type(c) == "table" then
            color[1], color[2], color[3], color[4] = c.r or c[1], c.g or c[2], c.b or c[3], c.a or c[4]
        elseif type(c) == "string" then
            color[1], color[2], color[3], color[4] = GUI:GetColor(c)
        else
            color[1], color[2], color[3], color[4] = 0, 0, 0, 1
        end
    else
        style.borderThickness = border and (border.widthPixels or GUI:GetMetric(border.widthKey, 1)) or 1
        if border and border.colorR ~= nil then
            color[1], color[2], color[3], color[4] = border.colorR, border.colorG, border.colorB, border.colorA
        else
            color[1], color[2], color[3], color[4] = GUI:GetColor(border and border.colorKey or "color.border.default")
        end
    end
    color[4] = color[4] or 1
    return style
end

local function RefreshShape(frame, restyled, preview)
    local radius, bits = GUI:ResolveCorners(frame)
    local root = radius > 0 and (frame.gui2CornerRoot or GUI:GetCornerRoot())
    local plain = frame.gui2Component == nil and not frame.gui2CornerExternal
    local config = frame.gui2ResourceDisplayConfig
    local cells = config and config.mode == "cells"
    if frame.gui2ResourceCornerMaterialChanged then frame.gui2ResourceCornerMaterialChanged = nil end
    if frame.gui2RoundedCellCount and not (root and cells) then ClearResourceCells(frame, 0) end
    if not root or cells or not GUI:CanRoundResourceBar(config) then
        if frame.gui2BarCorners and frame.gui2BarCorners.style then
            GUI:SetProjectedBarCorners(frame, nil, frame.gui2CornerBarStyle)
        end
        if plain and frame.gui2ProgressCornerBar and GUI.SetProgressCornerProjection then
            GUI:SetProgressCornerProjection(frame, false)
        end
        if not root or not cells then return false end
    end
    if plain and GUI.SetProgressCornerProjection then GUI:SetProgressCornerProjection(frame, true) end
    if not frame.gui2ProjectedFill or not frame.nativeVisibleStatusBar then return false end
    local params = frame.gui2CornerRequest
    if not params then
        params = {}
        frame.gui2CornerRequest = params
    end
    params.radius, params.bits = radius, bits
    local style = BarStyle(frame)
    if cells then return RoundResourceCells(frame, config, params, style, root, restyled, preview) end
    local active = GUI:SetProjectedBarCorners(frame, params, style, root, restyled, preview)
    if active and config and not ResourceLayers(frame, config) then
        GUI:SetProjectedBarCorners(frame, nil, style)
        return false
    end
    if not active and plain and GUI.SetProgressCornerProjection then GUI:SetProgressCornerProjection(frame, false) end
    return active
end

function GUI:RefreshBarCorners(frame, restyled, preview)
    if not frame or frame.gui2Released or frame.gui2CornerUpdating
        or (frame.track and frame.track.gui2Released) then return false end
    if frame.gui2CornerKind ~= "bar" or frame.gui2ExplicitBarBinding then
        return self:RefreshProjectedBarCorners(frame, restyled, preview)
    end
    frame.gui2CornerUpdating = true
    local active = RefreshShape(frame, restyled, preview)
    frame.gui2CornerUpdating = nil
    -- Colour-picker drags paint the public border only. The committed
    -- appearance will update sealed Aura masks with the final alpha.
    if preview then return active end
    if frame.gui2FilteredAuraDurationDisplay and frame.RefreshResourceDurationCorners then
        frame:RefreshResourceDurationCorners()
    end
    if frame.gui2FilteredAuraApplicationDisplay and frame.RefreshResourceApplicationCorners then
        frame:RefreshResourceApplicationCorners()
        return active and (frame.gui2RoundedCellCount ~= nil or frame.gui2BarCorners and frame.gui2BarCorners.active or false)
    end
    return active
end

local function RefreshBar(frame, restyled)
    return GUI:RefreshBarCorners(frame, restyled)
end

function GUI:InitBarCorners(frame, opts)
    self:InitCorners(frame, opts, "bar", RefreshBar)
    return self:RefreshBarCorners(frame, true)
end

-- Product-owned bars supply a compiled border and an effective preference.
-- nil inherits the theme. Passing false also disables inheritance for a
-- pooled slot or a bar with independently rendered layers.
function GUI:PrepareBarCornerStyle(frame, corners, style, root)
    if frame.gui2Released then return end
    frame.gui2CornerKind = "bar"
    frame.gui2ExplicitBarBinding = nil
    frame.gui2CornerRoot, frame.gui2CornerBarStyle = root, style
    frame.gui2CornerRadius, frame.gui2CornerBits = CornerOptions(corners)
end

function GUI:SetBarCornerStyle(frame, corners, style, root, restyled)
    if frame.gui2Released then return false end
    self:PrepareBarCornerStyle(frame, corners, style, root)
    if frame.gui2ResourceLayoutPending and frame.gui2ResourceLayoutBatchDepth then
        -- The last layout in the batch restores the native edges and
        -- applies this preference once with the final size and style.
        return false
    end
    return self:RefreshBarCorners(frame, restyled ~= false)
end

-- Native projections have no GUI2 widget of their own. Keep one theme
-- listener and weak references to the active, inheriting projections.
local projections
local function RefreshProjections()
    for frame in pairs(projections) do
        local track = frame.track
        if not frame.gui2Released and Accessible(track) then
            GUI:RefreshBarCorners(frame, true)
        end
    end
end

function GUI:SetExternalBarCorners(frame, corners, style, root, restyled)
    if frame.gui2Released then return false end
    if corners == nil and self.RegisterThemeObject then
        if not projections then
            projections = setmetatable({}, { __mode = "k" })
            self:RegisterThemeObject({ RefreshTheme = RefreshProjections })
        end
        projections[frame] = true
    elseif projections then
        projections[frame] = nil
    end
    frame.gui2CornerExternal = true
    return self:SetBarCornerStyle(frame, corners, style, root, restyled)
end
