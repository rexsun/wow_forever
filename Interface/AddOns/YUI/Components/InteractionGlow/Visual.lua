local ADDON_NAME, addonTable = ...
local YUI = _G.YUI or addonTable
local Glow = YUI and YUI.InteractionGlow
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not Glow or (bootstrap and bootstrap.productEnabled == false) then return end

local GUI = YUI.GUI2
local Assets = YUI.Assets
local Security = YUI.API.Security
local Visual = {}
Visual.__index = Visual
local animationViews = setmetatable({}, { __mode = "v" })

function Glow.GetAnimationView(source)
    return animationViews[source]
end

-- All offsets are UI units relative to the center positioned by the caller.
local function AddTexture(style, file, width, height, x, y, alpha, whiteMix)
    local texture = GUI:CreateTexture(style.frame, {
        texture = Assets:Component("InteractionGlow", file .. ".tga"),
        width = width,
        height = height,
    })
    GUI:ApplyTexturePixelPolicy(texture)
    texture:SetPoint("CENTER", style.frame, "CENTER", x, y)
    texture:SetBlendMode("ADD")
    texture:SetAlpha(alpha)
    style.textures[#style.textures + 1] = { texture = texture, whiteMix = whiteMix or 0 }
    return texture
end

-- Visible position and size changes at a turn use the pulse renderer below.
-- Native repeats must return to the same visible pose or reset while transparent.
local function AddLoop(style, texture, looping, offset)
    local group = texture:CreateAnimationGroup()
    group:SetLooping(looping)
    style.groups[#style.groups + 1] = { group = group, offset = offset or 0, looping = looping }
    return group
end

-- Tracks with different start times share one native timeline. In particular,
-- translation offsets add together so a return segment cancels the outward one.
local function AddSegment(group, kind, start, duration, smoothing)
    local animation = group:CreateAnimation(kind)
    animation:SetOrder(1)
    animation:SetDuration(duration)
    animation:SetStartDelay(start)
    animation:SetSmoothing(smoothing or "IN_OUT")
    return animation
end

local function Fade(group, start, duration, from, to)
    local animation = AddSegment(group, "Alpha", start, duration)
    animation:SetFromAlpha(from)
    animation:SetToAlpha(to)
    return animation
end

local function Move(group, start, duration, x, y, smoothing)
    AddSegment(group, "Translation", start, duration, smoothing):SetOffset(x, y)
end

local function Scale(group, start, duration, fromX, fromY, toX, toY, origin, smoothing)
    local animation = AddSegment(group, "Scale", start, duration, smoothing)
    animation:SetScaleFrom(fromX, fromY)
    animation:SetScaleTo(toX, toY)
    animation:SetOrigin(origin or "CENTER", 0, 0)
end

local activePulses, pulseDriver = {}, nil

local function Ease(phase)
    phase = math.max(0, math.min(1, phase))
    return phase * phase * (3 - 2 * phase)
end

local function BouncePhase(elapsed, halfPeriod)
    return Ease(1 - math.abs(elapsed / halfPeriod % 2 - 1))
end

local function PulsePose(pulse, elapsed)
    local eased = BouncePhase(elapsed, pulse.period / 2)
    return 1 + (pulse.scaleX - 1) * eased, 1 + (pulse.scaleY - 1) * eased,
        pulse.alpha + (pulse.peakAlpha - pulse.alpha) * eased
end

local function DrawScale(texture, peakX, peakY, scaleX, scaleY, alpha)
    -- Sample the transparent border on a fixed quad. Each pose is absolute;
    -- there is no native scale track to carry a transform across a turn.
    local insetX = (1 - peakX / scaleX) / 2
    local insetY = (1 - peakY / scaleY) / 2
    texture:SetTexCoord(insetX, 1 - insetX, insetY, 1 - insetY)
    texture:SetAlpha(alpha)
end

local function RenderScalePulse(pulse)
    local scaleX, scaleY, alpha = PulsePose(pulse, pulse.elapsed)
    DrawScale(pulse.texture, pulse.scaleX, pulse.scaleY, scaleX, scaleY, alpha)
end

local function UpdatePulses(_, elapsed)
    for pulse in pairs(activePulses) do
        pulse.elapsed = (pulse.elapsed + elapsed) % pulse.period
        pulse.render(pulse)
    end
end

local function StartPulse(pulse)
    if not pulse or pulse.comparing or activePulses[pulse] then return end
    if not pulseDriver then pulseDriver = CreateFrame("Frame") end
    if not next(activePulses) then pulseDriver:SetScript("OnUpdate", UpdatePulses) end
    activePulses[pulse] = true
end

local function StopPulse(pulse)
    if not pulse or not activePulses[pulse] then return end
    activePulses[pulse] = nil
    if not next(activePulses) then pulseDriver:SetScript("OnUpdate", nil) end
end

local function AddScalePulse(style, file, pulse)
    pulse.texture = AddTexture(style, file, pulse.width * pulse.scaleX, pulse.height * pulse.scaleY,
        0, pulse.y or 0, pulse.alpha, pulse.whiteMix)
    pulse.elapsed = 0
    pulse.render = RenderScalePulse
    style.pulse = pulse
    pulse.render(pulse)
end

local function AddSlidingTexture(style, file, width, height, x, y, dx, dy, alpha, whiteMix, flipX, flipY)
    local texture = AddTexture(style, file, width + math.abs(dx), height + math.abs(dy),
        x + dx / 2, y + dy / 2, alpha, whiteMix)
    -- The fixed quad covers both endpoints. Sample beyond the artwork's
    -- transparent edges to move the image without moving the anchor.
    local du, dv = -dx / width, dy / height
    local left, right = -math.max(0, du), 1 - math.min(0, du)
    local top, bottom = -math.max(0, dv), 1 - math.min(0, dv)
    if flipX then left, right, du = 1 - left, 1 - right, -du end
    if flipY then top, bottom, dv = 1 - top, 1 - bottom, -dv end
    return { texture = texture, left = left, right = right, top = top, bottom = bottom, du = du, dv = dv }
end

local function DrawSlide(layer, phase)
    local u, v = layer.du * phase, layer.dv * phase
    layer.texture:SetTexCoord(layer.left + u, layer.right + u, layer.top + v, layer.bottom + v)
end

local function Flip(texture, horizontal, vertical)
    local left, right = 0, 1
    local top, bottom = 0, 1
    if horizontal then left, right = right, left end
    if vertical then top, bottom = bottom, top end
    texture:SetTexCoord(left, right, top, bottom)
end

local function RotateMask(texture, radians)
    -- Square masks have a transparent border. Rotate their UVs without the
    -- automatic fit-to-box shrink applied by Texture:SetRotation.
    local c, s = math.cos(radians) / 2, math.sin(radians) / 2
    texture:SetTexCoord(
        0.5 - c + s, 0.5 - s - c,
        0.5 - c - s, 0.5 - s + c,
        0.5 + c + s, 0.5 + s - c,
        0.5 + c - s, 0.5 + s + c
    )
end

local function RenderReticle(pulse)
    local phase = BouncePhase(pulse.elapsed, pulse.period / 2)
    local alpha = 0.84 + 0.16 * phase
    for _, corner in ipairs(pulse.corners) do
        DrawSlide(corner, phase)
        corner.texture:SetAlpha(alpha)
    end
end

local function BuildReticle(style)
    -- Compensate for recentering the corner texture to fit its outer halo.
    local originShift = 6.5
    local corners = {}
    for sideX = -1, 1, 2 do
        for sideY = -1, 1, 2 do
            corners[#corners + 1] = AddSlidingTexture(style, "reticle-corner", 38, 38,
                sideX * (47 - originShift), sideY * (42 - originShift), -sideX * 3.4, -sideY * 2.7,
                0.84, 0.13, sideX > 0, sideY < 0)
        end
    end
    style.pulse = { elapsed = 0, period = 2.42, render = RenderReticle, corners = corners }
    RenderReticle(style.pulse)
end

local function BuildClear(style)
    AddScalePulse(style, "ring", { width = 102, height = 102, period = 2.22,
        scaleX = 1.22, scaleY = 1.22, alpha = 0.73, peakAlpha = 1, whiteMix = 0.11 })
end

local function BuildPillar(style)
    local period, landingY = 3.40, 11
    local darkMargin = 0.08
    local visibleDuration = period - 2 * darkMargin
    local fadeIn = visibleDuration * 0.44
    local column = AddTexture(style, "pillar", 110, 300, 0, landingY + 140, 0.92, 0.14)
    Fade(AddLoop(style, column, "BOUNCE"), 0, period / 2, 0.92, 1)

    AddScalePulse(style, "pillar-landing", { width = 135, height = 92, y = landingY, period = period,
        scaleX = 1.10, scaleY = 1.08, alpha = 0.84, peakAlpha = 1, whiteMix = 0.26 })

    for side = -1, 1, 2 do
        local height = side < 0 and 61 or 49
        local wisp = AddTexture(style, "pillar-wisp", 16, height, side * 7.5, landingY + height / 2, 0)
        Flip(wisp, side > 0, false)
        local phase = side < 0 and 0.13 or 0.61
        local group = AddLoop(style, wisp, "REPEAT", phase * period)
        Move(group, 0, period, side * 4.3, 218, "NONE")
        -- Leave both sides of the position reset dark.
        Fade(group, darkMargin, fadeIn, 0, 0.62)
        Fade(group, darkMargin + fadeIn, visibleDuration - fadeIn, 0.62, 0)
    end
end

local STARS = {
    { x =  -5, y =   9, size = 70, phase = 0.06, period = 2.74, peak = 1.00, decay = 0.62 },
    { x = -34, y =  19, size = 41, phase = 1.49, period = 3.21, peak = 0.91, decay = 0.46 },
    { x =  33, y =  29, size = 56, phase = 0.32, period = 3.68, peak = 0.99, decay = 0.59 },
    { x =  36, y =  -5, size = 34, phase = 2.38, period = 2.92, peak = 0.87, decay = 0.38 },
    { x = -19, y = -26, size = 60, phase = 0.28, period = 3.50, peak = 0.99, decay = 0.60 },
    { x = -41, y =  -8, size = 35, phase = 1.83, period = 3.19, peak = 0.88, decay = 0.44 },
    { x =  18, y = -27, size = 50, phase = 1.70, period = 3.85, peak = 0.96, decay = 0.54 },
    { x =   4, y =  38, size = 43, phase = 1.60, period = 3.02, peak = 0.93, decay = 0.56 },
    { x = -16, y =  36, size = 32, phase = 0.82, period = 3.82, peak = 0.84, decay = 0.42 },
    { x =  40, y = -21, size = 37, phase = 2.46, period = 3.32, peak = 0.90, decay = 0.50 },
    { x = -32, y = -33, size = 33, phase = 1.31, period = 3.61, peak = 0.89, decay = 0.47 },
    { x =  17, y =   6, size = 42, phase = 0.41, period = 2.86, peak = 0.94, decay = 0.52 },
}

local function BuildStarlight(style)
    AddTexture(style, "starlight-haze", 108, 104, 0, 3, 0.24)
    local attack = 0.11
    for _, star in ipairs(STARS) do
        local texture = AddTexture(style, "starlight-star", star.size, star.size, star.x, star.y, 0, 0.39)
        -- Independent loop lengths let nearby flashes overlap and then separate.
        local group = AddLoop(style, texture, "REPEAT", star.period - star.phase)
        Fade(group, 0, attack, 0, star.peak)
        -- Finish the burst before the dark interval so each flash fully disappears.
        local fadeOut = Fade(group, 0, star.decay, star.peak, 0)
        fadeOut:SetOrder(2)
        fadeOut:SetEndDelay(star.period - attack - star.decay)
    end
end

local function RenderPin(pulse)
    local phase = BouncePhase(pulse.elapsed, pulse.period / 2)
    pulse.tail:SetHeight(pulse.tailLength + pulse.rise * phase)
    DrawSlide(pulse.head, phase)
end

local function BuildPin(style)
    local tipY, tailLength, rise = 8, 23, 17
    -- The opaque tail reaches the texture's bottom edge, which is also the scale origin.
    local tail = AddTexture(style, "pin-tail", 15, tailLength, 0, 0, 0.88, 0.14)
    tail:ClearAllPoints()
    tail:SetPoint("BOTTOM", style.frame, "CENTER", 0, tipY)
    local head = AddSlidingTexture(style, "pin-diamond", 39, 39, 0, tipY + tailLength + 13, 0, rise, 0.93, 0.18)
    style.pulse = { elapsed = 0, period = 3.40, render = RenderPin, tail = tail, head = head,
        tailLength = tailLength, rise = rise }
    RenderPin(style.pulse)
end

local function BuildEcho(style)
    AddTexture(style, "ring", 102, 102, 0, 0, 0.85, 0.12)
    local wave = AddTexture(style, "ring", 107, 107, 0, 0, 0, 0.08)
    local period = 2.53
    local travel = period * 0.84
    local peak = travel * 0.44
    local group = AddLoop(style, wave, "REPEAT", period * 0.28)
    Scale(group, 0, travel, 1, 1, 1.52, 1.52, nil, "NONE")
    Fade(group, 0, peak, 0, 0.72)
    Fade(group, peak, travel - peak, 0.72, 0):SetEndDelay(period - travel)
end

local function BuildJade(style)
    AddTexture(style, "ring", 102, 102, 0, 0, 0.41)
    local period = 2.86
    local liftTime = period * 0.22
    for index = 0, 5 do
        local angle = (index / 6 + 0.083) * 2 * math.pi
        local x, y = math.cos(angle), -math.sin(angle)
        local segment = AddTexture(style, "jade-segment", 50, 50, x * 46.5, y * 46.5, 0.66, 0.08)
        RotateMask(segment, -angle - math.pi / 2)
        local group = AddLoop(style, segment, "REPEAT", ((0.22 - index / 6) % 1) * period)
        Move(group, 0, liftTime, x * 4.8, y * 4.8)
        Move(group, liftTime, liftTime, -x * 4.8, -y * 4.8)
        Fade(group, 0, liftTime, 0.66, 1)
        Fade(group, liftTime, liftTime, 1, 0.66):SetEndDelay(period - liftTime * 2)
    end
end

local function BuildCloud(style)
    AddTexture(style, "ring", 110, 110, 0, 0, 0.94, 0.08)
    local motif = AddTexture(style, "cloud-motifs", 133, 133, 0, 0, 0.92, 0.10)
    local rotation = AddSegment(AddLoop(style, motif, "REPEAT"), "Rotation", 0, 6.80, "NONE")
    rotation:SetDegrees(360)
    rotation:SetOrigin("CENTER", 0, 0)
end

local function BuildTwinArcs(style)
    AddScalePulse(style, "twin-arcs", { width = 134, height = 134, period = 2.43,
        scaleX = 1.104, scaleY = 1.065, alpha = 0.88, peakAlpha = 0.96, whiteMix = 0.12 })
end

local function RenderScope(pulse)
    local cycle = pulse.elapsed / pulse.period
    local closing = Ease(cycle / 0.43) - Ease((cycle - 0.81) / 0.19)
    local alpha = 0.70 + 0.30 * closing
    DrawSlide(pulse.outer, BouncePhase(pulse.elapsed + pulse.period / 4, pulse.period / 2))
    for _, cursor in ipairs(pulse.cursors) do
        DrawSlide(cursor, closing)
        cursor.texture:SetAlpha(alpha)
    end
    local zoom = Ease((cycle - 0.36) / 0.13) - Ease((cycle - 0.49) / 0.13)
    local scale = 1 + 0.34 * zoom
    DrawScale(pulse.mark, 1.34, 1.34, scale, scale, 0.41 + 0.50 * closing)
end

local function BuildScope(style)
    local outer = AddSlidingTexture(style, "scope-frame", 143, 143, 0, -2.5, 0, 5, 0.88, 0.12)
    AddTexture(style, "scope-ticks", 112, 112, 0, 0, 0.69, 0.05)

    local cursors = {}
    for side = -1, 1, 2 do
        cursors[#cursors + 1] = AddSlidingTexture(style, "scope-cursor", 30, 40, side * 30, 0, -side * 11, 0,
            0.70, 0.19, side < 0)
    end

    local mark = AddTexture(style, "scope-mark", 18 * 1.34, 18 * 1.34, 0, 0, 0.41, 0.22)
    style.pulse = { elapsed = 0, period = 4.20, render = RenderScope, outer = outer, cursors = cursors, mark = mark }
    RenderScope(style.pulse)
end

local BUILDERS = {
    reticle = BuildReticle,
    clear = BuildClear,
    pillar = BuildPillar,
    starlight = BuildStarlight,
    pin = BuildPin,
    echo = BuildEcho,
    jade = BuildJade,
    cloud = BuildCloud,
    ["twin-arcs"] = BuildTwinArcs,
    scope = BuildScope,
}

-- Match the bright outlines rather than the transparent bounds of each texture.
local STYLE_SCALE = { clear = 1.06, echo = 1.06, jade = 0.90, cloud = 0.92, ["twin-arcs"] = 0.86, scope = 0.82 }
local WORLD_LABEL_Y, PIN_LABEL_Y = 72, 88
local WORLD_ICON_SIZE, WORLD_LABEL_GAP, WORLD_TEXT_WIDTH = 18, 8, 164
local WORLD_ICON_TEXT_X, WORLD_ICON_TEXT_Y = -1, 1

-- The painted part of each native cursor occupies only part of its 32x32 texture.
local function WorldCursorIcon(fileID, left, right, top, bottom)
    local unitsPerPixel = WORLD_ICON_SIZE / 32
    return {
        fileID = fileID,
        leftPadding = left * unitsPerPixel,
        rightPadding = (32 - right) * unitsPerPixel,
        centerY = ((top + bottom) / 2 - 16) * unitsPerPixel,
    }
end

local gear = WorldCursorIcon(4675635, 5, 28, 5, 28)
local WORLD_ICONS = {
    ore = WorldCursorIcon(4675640, 5, 29, 2, 31),
    herb = WorldCursorIcon(4675631, 2, 32, 1, 31),
    quest = gear,
    chest = gear,
    bobber = WorldCursorIcon(4675629, 3, 28, 2, 30),
    book = { fileID = 133741, leftPadding = 0, rightPadding = 0, centerY = 0, crop = 0.08 },
}

local function PlaceWorldLabel(self)
    local label = self.worldLabel
    if not label then return end
    local y = self.current and self.current.id == "pin" and PIN_LABEL_Y or WORLD_LABEL_Y
    label:ClearAllPoints()
    label:SetPoint("CENTER", self.frame, "CENTER", 0, y)
end

local function SetTint(style, r, g, b)
    if style.r == r and style.g == g and style.b == b then return end
    style.r, style.g, style.b = r, g, b
    for _, layer in ipairs(style.textures) do
        local base = 1 - layer.whiteMix
        layer.texture:SetVertexColor(base * r + layer.whiteMix, base * g + layer.whiteMix, base * b + layer.whiteMix)
    end
end

local function StartGroups(style, paused)
    if not paused then StartPulse(style.pulse) end
    for _, entry in ipairs(style.groups) do
        local group = entry.group
        if group:IsPaused() then
            if not paused then group:Play() end
        elseif not group:IsPlaying() then
            group:Play(false, entry.offset)
            entry.starts = (entry.starts or 0) + 1
            if paused then group:Pause() end
        end
    end
end

local function StopGroups(style)
    local pulse = style.pulse
    if pulse then
        StopPulse(pulse)
        pulse.elapsed = 0
        pulse.render(pulse)
    end
    for _, entry in ipairs(style.groups) do
        entry.group:Stop()
        entry.stops = (entry.stops or 0) + 1
    end
end

function Visual:BeginTwinArcsComparison()
    local style = self.current
    if self.comparisonStyle or not style or style.id ~= "twin-arcs" or not self.frame:IsVisible() then return false end
    local pulse = style.pulse
    StopPulse(pulse)
    pulse.comparing = true
    pulse.texture:SetTexCoord(0, 1, 0, 1)
    self.comparisonStyle = style
    return true
end

function Visual:SampleTwinArcsComparison(seconds)
    local style = self.comparisonStyle
    if not style or style ~= self.current then return false end
    local pulse = style.pulse
    local scaleX, scaleY, alpha = PulsePose(pulse, seconds)
    pulse.texture:SetSize(pulse.width * scaleX, pulse.height * scaleY)
    pulse.texture:SetAlpha(alpha)
    return true
end

function Visual:EndTwinArcsComparison(resume)
    local style = self.comparisonStyle
    if not style then return end
    self.comparisonStyle = nil
    local pulse = style.pulse
    pulse.comparing = nil
    pulse.texture:SetSize(pulse.width * pulse.scaleX, pulse.height * pulse.scaleY)
    pulse.render(pulse)
    if resume and self.current == style and self.frame:IsVisible() then StartGroups(style, self.paused) end
end

function Visual:SyncPlayerMask()
    local style = self.protectCharacter and self.frame:IsVisible() and self.current or nil
    if style and self.playerMask == nil then
        local ok, mask = pcall(Glow.CreatePlayerMask, self.frame)
        self.playerMask = ok and mask or false
    end
    if self.playerMask then self.playerMask:SetStyle(style) end
end

function Visual:SetProtectCharacter(value)
    if self.protectCharacter == value then return end
    self.protectCharacter = value
    self:SyncPlayerMask()
end

function Visual:SetStyle(styleId, r, g, b)
    local build = BUILDERS[styleId]
    if not build then return false end
    local style = self.styles[styleId]
    if style and self.current == style then
        SetTint(style, r, g, b)
        return true
    end

    if not style then
        style = {
            id = styleId,
            frame = GUI:CreateFrame(self.frame, { allPoints = true, mouse = false, hidden = true }),
            textures = {},
            groups = {},
        }
        local scale = STYLE_SCALE[styleId]
        if scale then style.frame:SetScale(scale) end
        build(style)
        self.styles[styleId] = style
    end
    SetTint(style, r, g, b)

    local visible = self.frame:IsVisible()
    if self.current then
        if self.comparisonStyle then self:EndTwinArcsComparison(false) end
        if visible then StopGroups(self.current) end
        self.current.frame:Hide()
    end
    self.current = style
    PlaceWorldLabel(self)
    if self.protectCharacter then self:SyncPlayerMask() end
    style.frame:Show()
    if visible then StartGroups(style, self.paused) end
    return true
end

function Visual:Play()
    if not self.current then return end
    if not self.frame:IsShown() then
        self.paused = false
        self.frame:Show()
    elseif self.paused then
        self.paused = false
        if self.frame:IsVisible() then StartGroups(self.current, false) end
    end
end

function Visual:Pause()
    if not self.current or not self.frame:IsShown() or self.paused then return end
    self.paused = true
    if self.frame:IsVisible() then
        StopPulse(self.current.pulse)
        for _, entry in ipairs(self.current.groups) do
            entry.group:Pause()
        end
    end
end

function Visual:Stop()
    self.paused = false
    self.frame:Hide()
end

function Visual:SetAlpha(alpha, smooth)
    if self.alpha == alpha then return end
    local previous = self.alpha
    self.alpha = alpha
    if smooth and self.frame:IsVisible() then
        if not self.alphaGroup then
            local group = self.frame:CreateAnimationGroup()
            group:SetToFinalAlpha(true)
            self.alphaGroup = group
            self.alphaAnimation = Fade(group, 0, 0.12, previous, alpha)
        end
        self.alphaGroup:Stop()
        self.alphaAnimation:SetFromAlpha(previous)
        self.alphaAnimation:SetToAlpha(alpha)
        self.alphaGroup:Play()
        return
    end
    if self.alphaGroup then self.alphaGroup:Stop() end
    self.frame:SetAlpha(alpha)
end

local function SetWorldLabelIcon(label, artwork, hasName)
    local icon = label.icon
    icon:SetShown(artwork ~= nil)
    if not artwork then return end

    local crop = artwork.crop or 0
    icon:SetTexture(artwork.fileID)
    icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
    icon:ClearAllPoints()
    if hasName then
        local y = artwork.centerY + WORLD_ICON_TEXT_Y
        icon:SetPoint("RIGHT", label.name, "LEFT", WORLD_ICON_TEXT_X - WORLD_LABEL_GAP + artwork.rightPadding, y)
    else
        icon:SetPoint("CENTER", label, "CENTER", (artwork.rightPadding - artwork.leftPadding) / 2, artwork.centerY)
    end
end

local function MeasureLabelWidth(fontString, name)
    local ok, width
    if fontString.GetUnboundedStringWidthForText then
        ok, width = pcall(fontString.GetUnboundedStringWidthForText, fontString, name)
    elseif fontString.GetUnboundedStringWidth then
        ok, width = pcall(fontString.GetUnboundedStringWidth, fontString)
    end
    if ok then return Security.SafeNumber(width) end
end

function Visual:SetWorldLabel(name, kind)
    local label = self.worldLabel
    if not label then
        label = GUI:CreateFrame(self.frame, { width = 1, height = WORLD_ICON_SIZE, mouse = false, hidden = true })
        label:SetIgnoreParentAlpha(true)
        label.icon = GUI:CreateTexture(label, { width = WORLD_ICON_SIZE, height = WORLD_ICON_SIZE, layer = "OVERLAY" })
        label.name = GUI:CreateText(label, "", "font.size.md", "color.text.primary", "CENTER")
        label.name:SetPoint("CENTER", label, "CENTER")
        local fontSize = GUI:GetMetric("font.size.md", 13)
        label.name:SetHeight(math.max(WORLD_ICON_SIZE, fontSize + 4))
        label.name:SetJustifyV("MIDDLE")
        GUI:ApplyFontAppearance(label.name, { size = fontSize, outline = "outlineShadow" })
        label.name:SetWordWrap(false)
        self.worldLabel = label
    end
    local level = Security.SafeNumber(self.frame:GetFrameLevel())
    if level then label:SetFrameLevel(level + 2) end

    local artwork = WORLD_ICONS[kind]
    local hasName = name ~= nil
    if hasName then
        label.name:SetText(name)
        local width = MeasureLabelWidth(label.name, name)
        label.name:SetWidth(width and width > WORLD_TEXT_WIDTH and WORLD_TEXT_WIDTH or 0)
    end
    label.name:SetShown(hasName)
    SetWorldLabelIcon(label, artwork, hasName)
    PlaceWorldLabel(self)
    label:SetShown(artwork ~= nil or hasName)
end

function Glow.CreateVisual(parent, source)
    local frame = GUI:CreateFrame(parent, { width = 1, height = 1, mouse = false, hidden = true })
    local visual = setmetatable({ frame = frame, styles = {}, alpha = 1 }, Visual)
    if source then animationViews[source] = visual end
    frame:SetScript("OnShow", function()
        if visual.protectCharacter then visual:SyncPlayerMask() end
        if visual.current then StartGroups(visual.current, visual.paused) end
    end)
    -- A preview's ancestor can be hidden without a call to Stop.
    frame:SetScript("OnHide", function()
        if visual.comparisonStyle then visual:EndTwinArcsComparison(false) end
        if visual.playerMask then visual.playerMask:SetStyle(nil) end
        if visual.alphaGroup then
            visual.alphaGroup:Stop()
            frame:SetAlpha(visual.alpha)
        end
        if visual.current then StopGroups(visual.current) end
    end)
    return visual
end
