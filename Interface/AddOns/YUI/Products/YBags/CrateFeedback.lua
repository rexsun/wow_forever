local _, YUI = ...
YUI = _G.YUI or YUI
local B = YUI and YUI.YBags
if not B or not YUI.IsForever then return end

local GUI, Animation = YUI.GUI2, YUI.Animation
local Sound, SafeNumber = YUI.API.Sound, YUI.API.Security.SafeNumber
local F = {}
F.__index = F
B.CrateFeedback = F

-- 无限服 1.60.1.71619 SoundKitEntry：放下小木件、放下大木件、容器闭合。
local containerClose = 863
local seals = { 1217, 1216, containerClose }
local coinSmall, chestGold = 120, 44332
local milestones = { [5] = 2, [10] = 3, [20] = 4 }
local bursts = {
    { duration = .76, stars = 4, radius = 39 },
    { duration = .92, stars = 6, radius = 44 },
    { duration = 1.04, stars = 9, radius = 49 },
    { duration = 1.20, stars = 12, radius = 54 },
    { duration = 1.42, stars = 16, radius = 60 },
}
local sin, cos, pi = math.sin, math.cos, math.pi
local function Clamp(v) return math.min(1, math.max(0, v)) end

local function PlaySealSound(self, rank)
    local played, id
    if rank == 1 then
        local kit = seals[self.nextSeal]
        self.nextSeal = self.nextSeal % #seals + 1
        played, id = Sound.PlayKit(kit, "SFX")
        if not played and kit ~= containerClose then played, id = Sound.PlayKit(containerClose, "SFX") end
    else
        local library, final = YUI.Sound, rank == 5
        if library and library.Resolve then
            local kind, path = library:Resolve(final and "system:sfx-coin-jackpot" or "system:sfx-coin-lucky")
            if kind == "file" and path then played, id = Sound.PlayFile(path, "SFX") end
        end
        if not played then played, id = Sound.PlayKit(final and chestGold or coinSmall, "SFX") end
    end
    if played then self.sound = id end
end

-- 只在起播时取一次屏幕位置。所有动效都锚在自己的图层上，队列格复用也不会带走金芒。
local function Center(frame)
    if not frame or not frame:IsVisible() then return end
    local x, y = frame:GetCenter()
    x, y = SafeNumber(x), SafeNumber(y)
    local scale = SafeNumber(frame:GetEffectiveScale())
    if x and y and scale and scale > 0 then return x * scale, y * scale, scale end
end

local function Sprite(layer, atlas, col, row, size)
    local tex = layer:CreateTexture(nil, "ARTWORK")
    tex:SetTexture(atlas)
    tex:SetTexCoord(col * .5, col * .5 + .5, row * .5, row * .5 + .5)
    tex:SetBlendMode("ADD")
    tex:SetSize(size, size)
    tex:SetPoint("CENTER")
    return tex
end

-- 遮罩只跟随动效副本，切回方形时解除，下一次换肤仍可复用。
local function StyleIcon(fx, tex, zoom, path)
    GUI:ApplyIconTexCoord(tex, zoom, fx.aspect, tex)
    if tex.crateMaskPath == path then return end
    local mask = tex.crateMask
    if tex.crateMaskPath then tex:RemoveMaskTexture(mask) end
    tex.crateMaskPath = nil
    if path then
        if not mask then
            mask = fx.layer:CreateMaskTexture()
            mask:SetAllPoints(tex)
            tex.crateMask = mask
        end
        if mask:SetTexture(path, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") ~= false then
            tex:AddMaskTexture(mask)
            tex.crateMaskPath = path
        end
    end
end

local function Build(parent, key)
    local layer = GUI:CreateFrame(parent, { mouse = false, hidden = true, width = 64, height = 64 })
    local atlas = YUI.Assets:Component("ProfessionAssistant", "ResultEffects.tga")
    local fx = { layer = layer, box = GUI:CreateIcon(layer, { layer = "BACKGROUND" }), glow = Sprite(layer, atlas, 0, 0, 98),
        ring = Sprite(layer, atlas, 1, 0, 82) }
    if key == "packing" then
        fx.material = GUI:CreateIcon(layer, { layer = "OVERLAY" })
        fx.fill = layer:CreateTexture(nil, "ARTWORK")
        fx.spark = Sprite(layer, atlas, 0, 1, 17)
    else
        fx.echo = Sprite(layer, atlas, 1, 0, 94)
        fx.plus = GUI:CreateText(layer, "+1", 21, "color.state.warning", "CENTER")
        fx.stars = {}
        for i = 1, bursts[5].stars do
            local angle = i * 2.39996
            fx.stars[i] = { tex = Sprite(layer, atlas, 0, 1, 11 + i % 3 * 4),
                x = cos(angle), y = sin(angle) }
        end
    end
    return fx
end

local function StopAnimation(fx)
    if fx and fx.handle then fx.handle:Stop() end
end

local function Finished(handle)
    local fx = handle.owner[handle.key]
    fx.layer:Hide()
    fx.handle = nil
    local done = fx.onFinished
    fx.onFinished = nil
    if done then done() end
end

local function Play(self, key, duration, draw)
    local fx = self[key]
    fx.layer:Show()
    fx.handle = Animation:Tween({ target = fx.layer, owner = self, key = key,
        from = 0, to = duration, duration = duration, easing = "linear",
        onUpdate = draw, onFinished = Finished })
    if fx.handle.noop then Finished(fx.handle) end
end

local function Prepare(self, key, source, options)
    local motion = GUI:GetMotionStrength()
    if motion == "off" or options.animation == false then
        StopAnimation(self.sealing)
        return
    end
    local x, y, scale = Center(source)
    local px, py, parentScale = Center(self.parent)
    if not x or not px then return end
    local fx = self[key] or Build(self.parent, key)
    self[key] = fx
    local layer = fx.layer
    local level = self.parent:GetFrameLevel() + 12
    if layer:GetFrameLevel() ~= level then layer:SetFrameLevel(level) end
    layer:SetScale(scale / parentScale)
    layer:SetPoint("CENTER", self.parent, "CENTER", (x - px) / scale, (y - py) / scale)
    fx.quiet, fx.power = motion == "low", motion == "high" and 1.25 or 1
    if not fx.quiet then
        local style = B.Appearance and B.Appearance.iconRecipe
        local shape, zoom = style and style.shape or "square", style and style.zoom or .03
        local path = GUI:GetIconAppearanceMask(shape, "none")
        fx.aspect = GUI:GetIconAppearancePreset(shape).aspect or 1
        StyleIcon(fx, fx.box, zoom, path)
        if fx.material then
            StyleIcon(fx, fx.material, zoom, path)
            fx.fill:SetPoint("LEFT", layer, "CENTER", -27, -27 / fx.aspect)
        end
    end
    local icon = SafeNumber(options.icon)
    fx.hasBox = not fx.quiet and icon and icon > 0
    if fx.hasBox then fx.box:SetTexture(icon) end
    fx.box:Hide()
    local r, g, b = GUI:GetColor("color.state.warning")
    fx.glow:SetVertexColor(r, g, b)
    fx.ring:SetVertexColor(r, g, b)
    fx.ring:SetShown(not fx.quiet)
    return fx, x, y, scale
end

-- 轻压、回弹，然后让图标副本消隐。宿主图标的透明度、缩放及安全属性均不动。
local function Impact(fx, u, size, shake)
    if not fx.hasBox then return end
    if u <= 0 or u >= 1 then
        if fx.box:IsShown() then fx.box:Hide() end
        return
    end
    local wave = sin(3 * pi * u) * (1 - u) * fx.power
    fx.box:SetPoint("CENTER", shake and 2.4 * wave or 0, -4 * wave)
    fx.box:SetSize(size + 5 * wave, (size - 6 * wave) / fx.aspect)
    fx.box:SetAlpha(Clamp(u * 12) * Clamp((1 - u) * 4))
    if not fx.box:IsShown() then fx.box:Show() end
end

local function DrawPacking(t, _, progress, handle)
    local fx = handle.owner.packing
    fx.layer:SetAlpha(Clamp(t / .10) * Clamp((2 - t) / .18))
    if fx.quiet then
        fx.glow:SetAlpha(.28 * sin(pi * progress))
        return
    end
    local u = Clamp((t - .06) / .60)
    if fx.flying and u < 1 then
        local arc = 4 * u * (1 - u)
        local left = 1 - u * u * (3 - 2 * u)
        local size = 48 - 37 * u
        fx.material:SetPoint("CENTER", fx.dx * left, fx.dy * left + 24 * arc * fx.power)
        fx.material:SetSize(size, size / fx.aspect)
        fx.material:SetAlpha(Clamp(u * 6) * Clamp((1 - u) * 5))
    elseif fx.flying then
        fx.material:Hide()
        fx.flying = false
    end
    Impact(fx, (t - .58) / .42, 60, false)
    fx.glow:SetAlpha(.16 + .32 * Clamp(1 - math.abs(t - .66) / .34))
    fx.ring:SetRotation(-2 * pi * progress)
    fx.fill:SetSize(1 + 53 * progress, 2)
    fx.spark:SetPoint("CENTER", -26 + 53 * progress, -27 / fx.aspect)
end

local function DrawSeal(t, _, progress, handle)
    local fx = handle.owner.sealing
    local style = fx.style
    fx.layer:SetAlpha(Clamp(t / .07) * Clamp((1 - progress) / .32))
    if fx.quiet then
        fx.glow:SetAlpha(.35 * sin(pi * progress))
        return
    end
    Impact(fx, t / .32, 56, true)
    local rise = 1 - (1 - progress)^3
    fx.plus:SetPoint("CENTER", 0, 6 + 30 * rise)
    fx.glow:SetAlpha(.74 * (1 - progress)^2)
    local size = 55 + style.radius * rise
    fx.ring:SetSize(size, size)
    fx.ring:SetAlpha(1 - progress)
    fx.ring:SetRotation(t * 2)
    if fx.double then
        local echo = Clamp((progress - .20) / .8)
        fx.echo:SetAlpha(.65 * sin(pi * echo))
        fx.echo:SetRotation(-t * 3)
    end
    for i = 1, style.stars do
        local star = fx.stars[i]
        local u = Clamp((progress - .04 - (i % 4) * .04 - (i > 8 and .13 or 0)) / .68)
        if u > 0 and u < 1 then
            local d = 14 + (style.radius - 14 - i % 3 * 3) * (1 - (1 - u)^3) * fx.power
            star.tex:SetPoint("CENTER", star.x * d, star.y * d - 8 * u * u)
            star.tex:SetAlpha(sin(pi * u))
            if not star.tex:IsShown() then star.tex:Show() end
        elseif star.tex:IsShown() then star.tex:Hide() end
    end
end

function F.New(parent)
    local self = setmetatable({ parent = parent, nextSeal = 1 }, F)
    parent:HookScript("OnHide", function() self:Stop() end)
    return self
end

function F:Stop()
    StopAnimation(self.packing)
    StopAnimation(self.sealing)
    if self.sound then Sound.Stop(self.sound); self.sound = nil end
end

-- 约两秒的光效只是装填过程。下一次点击可与上一箱的结算、短音重叠。
function F:Begin(boxFrame, materialFrame, options)
    -- 连续按键时提前结束满页动画，避免上一批的 +1 飘到新一批上。
    if self.sealing and self.sealing.onFinished then StopAnimation(self.sealing) end
    StopAnimation(self.packing)
    options = options or {}
    local fx, x, y, scale = Prepare(self, "packing", boxFrame, options)
    if not fx then return end
    local mx, my = Center(materialFrame)
    local icon = SafeNumber(options.matIcon)
    fx.flying = not fx.quiet and mx and icon and icon > 0
    if fx.flying then
        fx.dx, fx.dy = (mx - x) / scale, (my - y) / scale
        fx.material:SetTexture(icon)
    end
    fx.material:SetShown(fx.flying == true)
    fx.fill:SetShown(not fx.quiet)
    fx.spark:SetShown(not fx.quiet)
    fx.fill:SetColorTexture(GUI:GetColor("color.state.warning"))
    fx.spark:SetVertexColor(GUI:GetColor("color.state.warning"))
    fx.ring:SetAlpha(.46)
    Play(self, "packing", 2, DrawPacking)
end

-- 只有调用方确认本箱成功后才进入这里。收工覆盖阶段音，每次只播一声。
function F:Seal(sourceSlot, doneCount, isFinal, options, onFinished)
    self:Stop()
    if not self.parent:IsVisible() then
        if onFinished then onFinished() end
        return
    end
    options = options or {}
    local rank = isFinal and 5 or milestones[doneCount] or 1
    if options.sound ~= false then
        PlaySealSound(self, rank)
    end
    local fx = Prepare(self, "sealing", sourceSlot, options)
    if not fx then
        if onFinished then onFinished() end
        return
    end
    fx.onFinished = onFinished
    fx.style = bursts[rank]
    fx.double = not fx.quiet and rank >= 3
    fx.echo:SetShown(fx.double)
    local r, g, b = GUI:GetColor("color.state.warning")
    fx.echo:SetVertexColor(r, g, b)
    fx.plus:SetPoint("CENTER", 0, 8)
    for i, star in ipairs(fx.stars) do
        star.tex:Hide()
        if i <= fx.style.stars then star.tex:SetVertexColor(r, .5 + g * .5, b) end
    end
    Play(self, "sealing", fx.style.duration, DrawSeal)
end
