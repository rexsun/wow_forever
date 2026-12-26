local _, addonTable = ...
local YUI = _G.YUI or addonTable
if not YUI or not (YUI.IsForever or YUI.IsRetail) or not YUI.GUI2 then return end

local GUI, Assets = YUI.GUI2, YUI.Assets
local L = YUI.Locale:Get("ExperienceBar")
local Styles = {}
YUI.ExperienceBarStyles = Styles

-- Only the tintable fill belongs to the shared library. Tick spacing and the
-- leading edge are relative to the actual rail, never to the texture's UVs.
-- Material, XP tint (left/right), rail (bottom/top), divisions.
local designs = {
    wind   = { "Wind Shear",   { .415, .28, .82, 1 }, { .525, .67, 1, 1 }, { .255, .25, .32, 1 }, { .30, .29, .37, 1 }, 5 },
    line   = { "Light Line",   { .485, .165, .83, 1 }, { .895, .66, 1, 1 }, { .21, .18, .27, 1 }, { .30, .26, .36, 1 }, 0 },
    orbit  = { "Star Trail",   { .795, .43, .54, 1 }, { 1, .895, .595, 1 }, { .33, .29, .36, 1 }, { .34, .30, .38, 1 }, 4 },
    ribbon = { "Classic Line", { .596, .475, .925, 1 }, { .953, .914, 1, 1 }, { .318, .294, .384, 1 }, nil, 0 },
}
local layouts = { classic = true, equal = true, level = true, sym = true, straight = true }
local nextColor = { .92, .87, .79, 1 }
-- 高光末段占比、端点颜色，以及上下两段覆色的分界和色值。
local finishes = {
    wind   = { span = .15, tip = { .69, .81, 1, 1 }, split = .43, light = { .87, .92, 1, .20 }, shade = { .22, .13, .52, .26 } },
    line   = { span = .16, tip = { .95, .80, 1, 1 }, split = .45, light = { .98, .90, 1, .27 }, shade = { .26, .06, .51, .17 } },
    orbit  = { span = .10, tip = { 1, .93, .75, 1 }, split = .54, light = { 1, .98, .8, .12 }, shade = { .57, .25, .20, .23 } },
    ribbon = { span = .13, tip = { .984, .976, 1, 1 } },
}
local shadowClear = { .03, .02, .07, 0 }
local shadowTop, shadowBottom = { .03, .02, .07, .15 }, { .03, .02, .07, .38 }
local white = "Interface\\Buttons\\WHITE8X8"
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

function Styles.ValidStyle(key) return designs[key] ~= nil end
function Styles.ValidLayout(key) return layouts[key] ~= nil end
function Styles.ProgressColor(key) return designs[key] and designs[key][3] end

function Styles.LevelText(level, format, layout)
    if not level then return "—" end
    if format == "lv" then return "Lv." .. level end
    if format == "suffix" or (format == "auto" and layout == "equal") then
        return string.format(L["level.short"], level)
    end
    if format == "auto" and layout == "plain" then return string.format(L["level"], level) end
    return tostring(level)
end

local function Asset(file)
    return Assets:Component("ExperienceBar", file .. ".tga")
end

local function Texture(parent, layer, order)
    local t = GUI:CreateTexture(parent, { layer = layer, subLevel = order })
    GUI:ApplyTexturePixelPolicy(t)
    return t
end

local function Place(region, point, relative, anchor, x, y)
    region:ClearAllPoints()
    region:SetPoint(point, relative, anchor, x, y)
end

local function ForecastIcon(parent, name, fallback)
    local icon = Texture(parent, "OVERLAY", 4)
    if GUI.GetUIIcon and GUI.SetIconTexture then
        GUI:SetIconTexture(icon, GUI:GetUIIcon(name, 16), fallback)
    else
        icon:SetTexture(fallback)
    end
    return icon
end

function Styles.CreateForecast(v, parent)
    v.clock = ForecastIcon(parent, "timer", Asset("Clock"))
    v.critter = Texture(parent, "OVERLAY", 4)
    v.critter:SetTexture(Asset("Critter"), nil, nil, "LINEAR")
    v.kills = GUI:CreateText(parent, "", 14)
end

function Styles.ConfigureForecast(v, size, styleText, color)
    styleText(v.eta, size, color)
    styleText(v.kills, size, color)
    v.iconSize = floor(size * 1.12 / v.pixel + .5) * v.pixel
    v.iconGap = max(2, floor(size * .18 + .5))
    v.pairGap = max(6, floor(size * .55 + .5))
    v.dirty = true
end

local function Create(parent)
    local root = GUI:CreateFrame(parent, { mouse = false })
    local v = { root = root, ticks = {} }
    v.rail = Texture(root, "BACKGROUND", 0)
    v.shadow = Texture(root, "BACKGROUND", -1)
    v.shadow:Hide()
    if v.shadow.SetTextureSliceMargins and v.shadow.SetTextureSliceMode and v.shadow.SetScale
        and Enum and Enum.UITextureSliceMode and Enum.UITextureSliceMode.Stretched
        and v.shadow:SetTexture(Asset("RailShadow"), "CLAMP", "CLAMP", "LINEAR") ~= false then
        -- 64 × 64，外留 18，圆角 12，中心 4 × 4 可拉伸。
        v.shadow:SetTextureSliceMargins(30, 30, 30, 30)
        v.shadow:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
        v.hasShadow = true
    end
    v.upperShadow = Texture(root, "BACKGROUND", -1)
    v.lowerShadow = Texture(root, "BACKGROUND", -1)
    v.upperShadow:SetTexture(white)
    v.lowerShadow:SetTexture(white)
    v.leftEdge = Texture(root, "BACKGROUND", 0)
    v.leftEdge:SetPoint("RIGHT", v.rail, "LEFT")
    v.rightEdge = Texture(root, "BACKGROUND", 0)
    v.rightEdge:SetPoint("LEFT", v.rail, "RIGHT")
    v.base = Texture(root, "BACKGROUND", 1)
    v.xp = Texture(root, "ARTWORK", 0)
    v.base:SetAllPoints(v.xp)
    v.tip = Texture(root, "ARTWORK", 1)
    v.tip:SetTexture(white)
    v.tip:SetPoint("RIGHT", v.xp, "RIGHT")
    v.sheen = Texture(root, "ARTWORK", 2)
    v.sheen:SetTexture(white)
    v.sheen:SetPoint("TOPLEFT", v.xp, "TOPLEFT")
    v.sheen:SetPoint("TOPRIGHT", v.xp, "TOPRIGHT")
    v.shade = Texture(root, "ARTWORK", 2)
    v.shade:SetTexture(white)
    v.shade:SetPoint("BOTTOMLEFT", v.xp, "BOTTOMLEFT")
    v.shade:SetPoint("BOTTOMRIGHT", v.xp, "BOTTOMRIGHT")
    v.quest = Texture(root, "BACKGROUND", 2)
    v.questFinish = Texture(root, "BACKGROUND", 3)
    v.rest = Texture(root, "ARTWORK", 0)
    v.restFinish = Texture(root, "ARTWORK", 1)
    local relief = Asset("Forecast")
    for _, band in ipairs({ v.quest, v.rest }) do
        local finish = band == v.quest and v.questFinish or v.restFinish
        band:SetTexture(white)
        finish:SetTexture(relief, "CLAMP", "CLAMP", "LINEAR")
        finish:SetAllPoints(band)
    end
    v.restEdge = Texture(root, "ARTWORK", 2)
    v.restEdge:SetPoint("LEFT", v.rest, "RIGHT")
    v.axis = Texture(root, "ARTWORK", 3)
    for i = 1, 4 do
        local tick = Texture(root, "ARTWORK", 5)
        v.ticks[i] = tick
        if i < 4 then
            tick.rim = Texture(root, "ARTWORK", 4)
            tick.rim:SetPoint("CENTER", tick, "CENTER")
        end
    end
    v.markerRim = Texture(root, "ARTWORK", 6)
    v.marker = Texture(root, "OVERLAY", 0)
    v.markerRim:SetPoint("CENTER", v.marker, "CENTER")
    v.glow = Texture(root, "OVERLAY", 1)
    v.flash = Texture(root, "OVERLAY", 2)
    v.accent = Texture(root, "OVERLAY", 3)
    v.pin = Texture(root, "OVERLAY", 4)
    v.bloom = Asset("Bloom")
    v.flash:SetTexture(v.bloom, "CLAMP", "CLAMP", "LINEAR")
    v.flash:SetAllPoints(v.glow)
    v.flash:Hide()
    v.axis:SetColorTexture(1, .91, .68, .28)
    v.axis:SetPoint("LEFT", v.rail, "LEFT")
    v.axis:SetPoint("RIGHT", v.rail, "RIGHT")
    v.level = GUI:CreateText(root, "", 20)
    v.nextLevel = GUI:CreateText(root, "", 20)
    v.percent = GUI:CreateText(root, "", 14)
    v.eta = GUI:CreateText(root, "", 14)
    Styles.CreateForecast(v, root)
    Styles.view = v
    return v
end

local function Stop(v)
    if YUI.Animation then YUI.Animation:StopOwner(v, false) end
    v.flash:Hide()
    v.lastFraction = nil
end

-- 固定遮罩仍负责条身外轮廓。第二层只裁预测段的右端，左侧多留两个
-- 九宫格边距，短段也不会挤压切片。到达槽尾或徽章接缝时让出整个圆角。
function Styles.ForecastEnd(band, width, atEdge)
    local span = atEdge and 0 or width
    band.endSpan = span
    local radius = band.endRadius
    if not radius then return end
    local mask = band.endMask
    local extend = span < 1 and 4 or 0
    local scale = (extend > 0 and radius or min(radius, span)) / 4
    if mask.endScale ~= scale then
        mask:SetScale(scale)
        mask.endScale = scale
    end
    if mask.extend ~= extend then
        mask:ClearAllPoints()
        mask:SetPoint("TOPLEFT", band, "TOPLEFT", -8, 0)
        mask:SetPoint("BOTTOMRIGHT", band, "BOTTOMRIGHT", extend, 0)
        mask.extend = extend
    end
end

function Styles.ForecastCorners(band, finish, radius)
    local mask = band.endMask
    if radius <= 0 then
        if band.endRadius then
            band:RemoveMaskTexture(mask)
            if finish then finish:RemoveMaskTexture(mask) end
            band.endRadius = nil
        end
        return
    end
    if band.endRadius == radius then return end
    if not mask or not mask.ready then
        local root = GUI.GetCornerRoot and GUI:GetCornerRoot()
        if not root then return end
        if not mask then
            mask = band:GetParent():CreateMaskTexture()
            GUI:ApplyTexturePixelPolicy(mask)
            band.endMask = mask
        end
        if mask:SetTexture(root .. "mask-4-10.tga", "CLAMP", "CLAMP", "LINEAR") == false then return end
        mask:SetTextureSliceMargins(4, 4, 4, 4)
        mask:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
        mask.ready = true
    end
    local attach = not band.endRadius
    band.endRadius = radius
    Styles.ForecastEnd(band, band.endSpan or 0)
    if attach then
        band:AddMaskTexture(mask)
        if finish then finish:AddMaskTexture(mask) end
    end
end

-- 共用固定轨道的圆角，只裁条身，不裁星点、光晕或回绕的任务线。
local function RailCorners(v, height)
    if v.cornerHeight == height or not (GUI.InitTextureCorners and GUI.AddCornerLayer) then return end
    if not v.cornersReady then
        GUI:InitTextureCorners(v.root, v.rail, { radius = 0, border = false, ignoreTheme = true }, "capsule")
        if not v.root.SetCornerRadius then return end
        GUI:AddCornerLayer(v.root, v.base)
        GUI:AddCornerLayer(v.root, v.xp)
        GUI:AddCornerLayer(v.root, v.sheen)
        GUI:AddCornerLayer(v.root, v.shade)
        GUI:AddCornerLayer(v.root, v.tip)
        GUI:AddCornerLayer(v.root, v.quest)
        GUI:AddCornerLayer(v.root, v.questFinish)
        GUI:AddCornerLayer(v.root, v.rest)
        GUI:AddCornerLayer(v.root, v.restFinish)
        GUI:AddCornerLayer(v.root, v.axis)
        v.cornersReady = true
    end
    local rounded = v.root:SetCornerRadius(height and 3 or 0)
    local radius = rounded and min(3, height * .5) or 0
    Styles.ForecastCorners(v.quest, v.questFinish, radius)
    Styles.ForecastCorners(v.rest, v.restFinish, radius)
    v.cornerHeight = height
end

function Styles.Hide()
    local v = Styles.view
    if v and v.root:IsShown() then
        Stop(v)
        RailCorners(v, nil)
        v.root:Hide()
    end
end

local function Offset(t, delta, bottom)
    if not t.SetVertexOffset then return end
    bottom = bottom or -delta
    t:SetVertexOffset(1, delta, 0)
    t:SetVertexOffset(2, bottom, 0)
    t:SetVertexOffset(3, delta, 0)
    t:SetVertexOffset(4, bottom, 0)
end

-- Wind 是横向覆盖率表，四列 Alpha 为 0/255/255/0。线性采样给每侧留出
-- 半个笔画的过渡，顶点只控制倾角，不再把硬边斜线压缩到两三个屏幕像素。
local function Stroke(t, wind, r, g, b, a)
    if wind then t:SetTexture(Asset("Wind"), "CLAMP", "CLAMP", "LINEAR")
    else t:SetTexture(white) end
    t:SetVertexColor(r, g, b, a)
end

-- 只取覆盖率表中最外侧的一段渐变，在斜切外沿增加一个物理像素的过渡。
local function Feather(t, v, left)
    t:SetTexture(Asset("Wind"), "CLAMP", "CLAMP", "LINEAR")
    t:SetTexCoord(left and .125 or .375, left and .375 or .125, 0, 1)
    t:SetSize(v.pixel, v.height)
    Offset(t, v.drift)
end

-- 用实心菱形挡住星轨中线。切回其他条身时 Offset 会同时清除 Y 方向的偏移。
local function SizeDiamond(t, size)
    t:SetSize(size, size)
    local half = size * .5
    t:SetVertexOffset(1, half, 0)
    t:SetVertexOffset(2, 0, half)
    t:SetVertexOffset(3, 0, -half)
    t:SetVertexOffset(4, -half, 0)
end

local function Diamond(t, size, r, g, b)
    t:SetColorTexture(r, g, b, 1)
    SizeDiamond(t, size)
end

local function PulseStar(scale, _, _, handle)
    local tick = handle.target
    SizeDiamond(tick, tick.size * scale)
end

local function ResetStar(handle)
    local tick = handle.target
    SizeDiamond(tick, tick.size)
end

-- 复用同一层：未到达的星点用暗边，经过后换成暖光。只在跨越刻度时换材质。
local function OrbitRim(v, tick, lit, gaining)
    if tick.lit == lit then return end
    local rim = tick.rim
    if lit then
        Offset(rim, 0)
        rim:SetTexture(v.bloom, "CLAMP", "CLAMP", "LINEAR")
        rim:SetSize(tick.size + 11, tick.size + 11)
        rim:SetVertexColor(.93, .57, .42, .68)
        -- 只在实战跨过刻度、进度头已让开时播放，预览和重排不触发。
        if gaining and tick.lit == false and YUI.Animation and YUI.Animation.Tween then
            YUI.Animation:Tween({
                owner = v, target = tick, key = "xpStar", from = 1.6, to = 1,
                duration = .365, easing = "sineOut", onUpdate = PulseStar, onStop = ResetStar,
            })
        end
    else
        rim:SetVertexColor(1, 1, 1, 1)
        Diamond(rim, tick.size + 2 * v.pixel, .075, .07, .09)
    end
    tick.lit = lit
end

local function WithAlpha(color, alpha)
    return { color[1], color[2], color[3], alpha }
end

local function Shadow(v, paint)
    local h, drift, pixel = v.height, v.drift, v.pixel
    local rounded = drift == 0 and v.hasShadow == true
    v.shadow:SetShown(rounded)
    v.upperShadow:SetShown(not rounded)
    v.lowerShadow:SetShown(not rounded)
    if rounded then
        -- 九宫格边角跟轨道共用半径。偏移使用阴影自身的坐标，投影只在轨道外可见。
        local line = v.name == "line"
        local drop = line and 6 or 4
        v.shadow:SetScale(min(3, h * .5) / 12)
        Place(v.shadow, "TOPLEFT", v.rail, "TOPLEFT", -18, 18 - drop)
        v.shadow:SetPoint("BOTTOMRIGHT", v.rail, "BOTTOMRIGHT", 18, -18 - drop)
        v.shadow:SetVertexColor(.03, .02, .065, line and .72 or .46)
        return
    end
    -- 风切的薄阴影跟随斜面，旧客户端也可回退到上下沿。
    local inset = drift == 0 and min(3, h * .5) * .5 or 0
    Place(v.upperShadow, "BOTTOMLEFT", v.rail, "TOPLEFT", drift + inset, 0)
    v.upperShadow:SetPoint("BOTTOMRIGHT", v.rail, "TOPRIGHT", drift - inset, 0)
    v.upperShadow:SetHeight(pixel)
    paint(v.upperShadow, shadowTop, shadowClear, 0, 1, true)
    Place(v.lowerShadow, "TOPLEFT", v.rail, "BOTTOMLEFT", inset - drift, 0)
    v.lowerShadow:SetPoint("TOPRIGHT", v.rail, "BOTTOMRIGHT", -inset - drift, 0)
    v.lowerShadow:SetHeight(2 * pixel)
    paint(v.lowerShadow, shadowClear, shadowBottom, 0, 1, true)
end

local function FinishRail(v, paint)
    local h, drift = v.height, v.drift
    local surface = finishes[v.name]
    Shadow(v, paint)
    v.tipSpan = surface.span
    paint(v.tip, WithAlpha(surface.tip, 0), surface.tip, 0, 1, false)
    if not surface.split then return end
    local seam = drift * (1 - 2 * surface.split)
    v.sheen:SetHeight(h * surface.split)
    v.shade:SetHeight(h * (1 - surface.split))
    Offset(v.sheen, drift, seam)
    Offset(v.shade, seam, -drift)
    paint(v.sheen, WithAlpha(surface.light, 0), surface.light, 0, 1, true)
    paint(v.shade, surface.shade, WithAlpha(surface.shade, 0), 0, 1, true)
end

local function ForecastSurface(band, finish, paint, first, last, vertical, gradient)
    paint(band, first, last, 0, 1, vertical)
    -- 自选渐变只取中间列的上下明暗。半透明配色直接保留原混合结果。
    finish:SetTexCoord(gradient and .42 or 0, gradient and .44 or 1, 0, 1)
    finish.opaque = first[4] == 1 and last[4] == 1
end

local function ConfigureRail(v, db, paint)
    local name = db.barStyle
    local skin = designs[name]
    local wind, orbit, line = name == "wind", name == "orbit", name == "line"
    local pixel, h = v.pixel, v.height
    local material = Assets:Bundle("sharedmedia-statusbars", "YUI " .. skin[1] .. ".tga")
    v.rail:SetTexture(orbit and material or white)
    -- 空轨只取纵向明暗，避免它也跟着经验从左向右变亮。
    if orbit then v.rail:SetTexCoord(.70, .71, 0, 1)
    else v.rail:SetTexCoord(0, 1, 0, 1) end
    paint(v.rail, skin[4], skin[5] or skin[4], 0, 1, true)
    -- 灰度只贡献少量纹理，明暗由上下覆色控制。透明度直接写入渐变两端，
    -- 避免着色后的整张灰度图再把底色乘暗一次。
    v.base:SetTexture(white)
    paint(v.base, skin[2], skin[3], 0, 1, false)
    v.xp:SetTexture(material)
    -- 一线材质最后 3/32 为暗边。粗条只采样到能留一个屏幕像素的位置。
    local bottom = name == "ribbon" and min(1, (29 / 32) * h / max(h * .5, h - pixel)) or 1
    v.xp:SetTexCoord(0, 1, 0, bottom)
    local opacity = name == "ribbon" and 1 or .06
    paint(v.xp, WithAlpha(skin[2], opacity), WithAlpha(skin[3], opacity), 0, 1, false)
    ForecastSurface(v.rest, v.restFinish, paint, db.restedColor,
        db.restedGradient and db.restedEndColor or db.restedColor, db.restedVertical, db.restedGradient)
    ForecastSurface(v.quest, v.questFinish, paint, db.questColor,
        db.questGradient and db.questEndColor or db.questColor, db.questVertical, db.questGradient)
    local drift = wind and min(4, h * .225) or 0
    v.drift, v.slope = drift, drift / h
    FinishRail(v, paint)
    Offset(v.rail, drift)
    Offset(v.base, drift)
    Offset(v.xp, drift)
    Offset(v.tip, drift)
    Offset(v.rest, drift)
    Offset(v.quest, drift)
    Offset(v.restFinish, drift)
    Offset(v.questFinish, drift)
    v.leftEdge:SetShown(wind)
    v.rightEdge:SetShown(wind)
    v.restEdge:Hide()
    if wind then
        Feather(v.leftEdge, v, true)
        Feather(v.rightEdge, v, false)
        Feather(v.restEdge, v, false)
        v.rightEdge:SetVertexColor(unpack(skin[4]))
        paint(v.restEdge, db.restedColor, db.restedGradient and db.restedEndColor or db.restedColor, 1, 1, db.restedVertical)
    end
    v.axis:SetShown(orbit)
    v.axis:SetHeight(pixel)
    v.divisions = skin[6]
    for i, tick in ipairs(v.ticks) do
        tick:SetShown(i < v.divisions)
        if tick.rim then tick.rim:Hide() end
        if i < v.divisions then
            if wind then
                Stroke(tick, true, .075, .066, .12, .84)
                tick:SetSize(2 * max(2 * pixel, 2.5), h)
                Offset(tick, drift)
            else
                tick.size, tick.lit = i == 2 and 8 or 6, nil
                Diamond(tick, tick.size, 1, 1, 1)
                tick:SetVertexColor(1, 1, 1, 1)
            end
        end
    end
    Offset(v.pin, 0)
    Offset(v.accent, 0)
    -- 粗条适度放大菱形，不把光晕沿高度拉成长条。
    local scale = 1 + min(.35, max(0, h - 8) / 48)
    v.diamondSize = (orbit and 14 or line and 8.5 or 0) * scale
    v.tickClearance = orbit and (v.diamondSize * .5 + 5) or 7
    local glowX = 0
    v.glow:SetTexture(name == "ribbon" and Asset("Spark") or v.bloom, "CLAMP", "CLAMP", "LINEAR")
    v.pin:SetVertexColor(1, orbit and .87 or 1, orbit and .61 or 1)
    v.accent:SetVertexColor(1, 1, 1)
    if wind then
        local span = 2 * max(2.1, 1.5 * pixel)
        local skew = v.slope * (h + 5)
        Stroke(v.pin, true, 1, 1, 1, 1)
        v.pin:SetSize(span, h + 5)
        Offset(v.pin, skew)
        Stroke(v.accent, true, .79, .74, 1, 1)
        v.accent:SetSize(span, h + 5)
        Offset(v.accent, skew)
        glowX = -max(4, span * .9) * .5
        Place(v.accent, "CENTER", v.pin, "CENTER", glowX * 2, 0)
        v.glow:SetSize(22, min(32, h + 14))
        v.glow:SetVertexColor(.66, .73, 1, .50)
    elseif orbit then
        v.pin:SetTexture(Asset("Diamond"), "CLAMP", "CLAMP", "LINEAR")
        v.pin:SetSize(v.diamondSize, v.diamondSize)
        Diamond(v.accent, 11 * scale, .16, .09, .13)
        Place(v.accent, "CENTER", v.pin, "CENTER", 0, 0)
        v.glow:SetSize(31 * scale, 31 * scale)
        v.glow:SetVertexColor(1, .70, .42, .70)
    elseif line then
        -- 原稿为旋转 45 度的 6 单位方形，白边沿法线保留一个物理像素。
        local size = v.diamondSize
        Diamond(v.accent, size, 1, 1, 1)
        Diamond(v.pin, max(3, size - 2.828 * pixel), .91, .82, 1)
        Place(v.accent, "CENTER", v.pin, "CENTER", 0, 0)
        v.glow:SetSize(24 * scale, 24 * scale)
        v.glow:SetVertexColor(.86, .67, 1, .88)
    else
        v.pin:SetColorTexture(.984, .976, 1, 1)
        v.pin:SetSize(max(pixel, 1.5), max(h + 2, 9))
        v.glow:SetSize(17, min(34, h + 14))
        v.glow:SetVertexColor(.85, .79, 1, .52)
    end
    v.accent:SetShown(name ~= "ribbon")
    Place(v.glow, "CENTER", v.pin, "CENTER", glowX, 0)
    local color = db.questColor
    Stroke(v.marker, wind, color[1], color[2], color[3], color[4])
    Stroke(v.markerRim, wind, .12, .06, .03, color[4] * .65)
    v.markerHeight = nil
end

function Styles.Apply(parent, db, styleText, paint, readOffset)
    local v = Styles.view or Create(parent)
    Stop(v)
    local mode = db.textLayout
    local levelSize, barSize, etaSize = db.levelSize, db.barSize, db.barSize
    v.showLevel, v.showNextLevel, v.levelFormat = db.showLevel, db.showNextLevel, db.levelFormat
    v.mode, v.name = mode, db.barStyle
    v.pixel = GUI:GetPixelSize(parent, 1, 1)
    local offsets = db.textOffsets[mode]
    v.levelX, v.levelY = readOffset(offsets and offsets.levelTextOffsetX), readOffset(offsets and offsets.levelTextOffsetY)
    v.percentX, v.percentY = readOffset(offsets and offsets.barTextOffsetX), readOffset(offsets and offsets.barTextOffsetY)
    v.etaX, v.etaY = readOffset(offsets and offsets.etaTextOffsetX), readOffset(offsets and offsets.etaTextOffsetY)
    v.levelSize, v.barSize, v.etaSize = levelSize, barSize, etaSize
    v.inkEdge = db.textStyle == "none" and 0 or v.pixel
    -- The original fine line has 2.5 visible units in a four-unit slot.
    v.height = db.styleHeight - (v.name == "ribbon" and 1.5 or 0)
    v.textHeight = max(barSize, mode == "equal" and v.showLevel and levelSize or 0) + 2 * v.inkEdge
    ConfigureRail(v, db, paint)
    local tip = v.name == "wind" and v.height + 5 or max(9, v.diamondSize)
    v.rowGap = max(4, (tip - v.height) / 2 + 2 * v.pixel)
    local singleRow = mode == "classic" or mode == "straight"
    local used = singleRow and max(db.styleHeight, v.textHeight) or v.height + v.rowGap + v.textHeight
    if mode == "level" then used = max(used, levelSize * .75 + 2 * v.inkEdge) end
    v.rowOffset = (used - v.height) * .5
    v.width, v.fullHeight = db.width, max(30, used, levelSize + 2)
    v.root:SetSize(v.width, v.fullHeight)
    Place(v.root, "CENTER", parent, "CENTER", 0, 0)
    styleText(v.level, levelSize, db.levelColor)
    styleText(v.nextLevel, levelSize, nextColor)
    styleText(v.percent, barSize, db.barColor)
    Styles.ConfigureForecast(v, etaSize, styleText, db.barColor)
    v.dirty = true
    v.root:Show()
    return v.fullHeight
end

local function Measure(region, text)
    local show = text ~= ""
    if region:GetText() ~= text then region:SetText(text) end
    region:SetShown(show)
    if region.SetTextScale then region:SetTextScale(1) end
    if not show then return 0 end
    return math.ceil(region.GetUnboundedStringWidth and region:GetUnboundedStringWidth() or region:GetStringWidth())
end

local function Fit(region, width, available)
    if width <= available or not region.SetTextScale then return width end
    region:SetTextScale(available / width)
    return available
end

-- 对齐同行数字的下沿。等级后缀“级”略有下探，不能据此抬高整段数字。
local function DigitBottom(v, region, size)
    local scale = region.GetTextScale and region:GetTextScale() or 1
    return floor(size * scale * .32 / v.pixel + .5) * v.pixel + v.inkEdge
end

local function MeasureForecast(v, estimate, kills)
    local time, count = Measure(v.eta, estimate), Measure(v.kills, kills)
    local lead = v.iconSize + v.iconGap
    v.clock:SetShown(time > 0)
    v.critter:SetShown(count > 0)
    v.forecastScale = 1
    v.timeWidth = time > 0 and time + lead or 0
    if time > 0 and count > 0 then v.timeWidth = v.timeWidth + v.pairGap end
    return v.timeWidth + (count > 0 and count + lead or 0)
end

local function FitForecast(v, width, available)
    if width == 0 or width <= available then return width end
    v.forecastScale = max(1, available) / width
    if v.eta.SetTextScale then
        v.eta:SetTextScale(v.forecastScale)
        v.kills:SetTextScale(v.forecastScale)
    end
    return width * v.forecastScale
end

local function PlaceForecast(v, parent, anchor, x, y)
    local scale = v.forecastScale
    local size, gap = v.iconSize * scale, v.iconGap * scale
    -- 数字字面中心略高于字框中心，图标抬到最近的物理像素。
    local lift = floor(size * .06 / v.pixel + .5) * v.pixel
    Place(v.eta, "RIGHT", parent, anchor, x, y)
    Place(v.kills, "RIGHT", parent, anchor, x - v.timeWidth * scale, y)
    v.clock:SetSize(size, size)
    v.critter:SetSize(size, size)
    Place(v.clock, "RIGHT", v.eta, "LEFT", -gap, lift)
    Place(v.critter, "RIGHT", v.kills, "LEFT", -gap, lift)
end

function Styles.RenderOriginalText(v, percent, estimate, kills, level)
    if not v.dirty and v.percentText == percent and v.estimate == estimate and v.killText == kills and v.lastLevel == level then return end
    v.lastLevel = level
    local title = v.showLevel and Styles.LevelText(level, v.levelFormat, v.layout) or ""
    local inside = Measure(v.badgeLevel, v.layout ~= "plain" and title or "")
    Fit(v.badgeLevel, inside, v.badgeWidth)
    local outside = Measure(v.plainLevel, v.layout == "plain" and title or "")
    v.percentText, v.estimate, v.killText, v.dirty = percent, estimate, kills, false
    local a = Measure(v.percent, percent)
    local b = MeasureForecast(v, estimate, kills)
    local x = v.x
    if v.centered then
        Fit(v.percent, a, v.available)
        x = x + FitForecast(v, b, v.available) / 2
    elseif outside > 0 then
        local gap = a > 0 and 8 or 0
        local scale = min(1, (v.available - gap) / (a + b + outside))
        outside = Fit(v.plainLevel, outside, outside * scale)
        Fit(v.percent, a, a * scale)
        FitForecast(v, b, b * scale)
        Place(v.percent, "LEFT", v.anchor, "LEFT", v.percentX + outside + gap, v.percentY)
    elseif a + b > v.available then
        local scale = v.available / (a + b)
        Fit(v.percent, a, a * scale)
        FitForecast(v, b, b * scale)
    end
    PlaceForecast(v, v.anchor, "RIGHT", x, v.y)
end

-- Reserve the text columns before placing the rail. A long rested amount or
-- estimate may compress a label, but cannot crowd the next label off the bar.
local function Arrange(v, level, nextLevel, percent, estimate, kills)
    local mode, w, gap = v.mode, v.width, 6
    local a = Measure(v.level, level)
    local b = Measure(v.nextLevel, nextLevel)
    local c = Measure(v.percent, percent)
    local d = MeasureForecast(v, estimate, kills)
    local left, right, y = 0, w, 0
    local levelY, rateY, etaY, rateX = 0, 0, 0, 0
    local etaX = w
    if mode == "classic" or mode == "straight" then
        left = a > 0 and a + gap or 0
        local space = w - left - 62 - 2 * gap
        if c + d > space then
            local scale = space / (c + d)
            c = Fit(v.percent, c, c * scale)
            d = FitForecast(v, d, d * scale)
        end
        if d > 0 then right = right - d - gap end
        if c > 0 then
            if mode == "classic" then
                rateX = right - c
                right = rateX - gap
            else
                rateX = left
                left = left + c + gap
            end
        end
    else
        local hasRow = c + d > 0 or (mode == "equal" and a > 0)
        y = hasRow and (mode == "sym" and 1 or -1) * v.rowOffset or 0
        if mode == "equal" then
            -- 左右两组共用整条轨道。只有实际放不下时才等比压缩。
            local afterLevel = a > 0 and c > 0 and 9 or 0
            local budget = w - afterLevel - (d > 0 and 2 * gap or 0)
            if a + c + d > budget then
                local scale = budget / (a + c + d)
                a = Fit(v.level, a, a * scale)
                Fit(v.percent, c, c * scale)
                FitForecast(v, d, d * scale)
            end
            rateX = a + afterLevel
        else
            if mode == "sym" and a + b > w - 80 then
                local scale = (w - 80) / (a + b)
                a = Fit(v.level, a, a * scale)
                b = Fit(v.nextLevel, b, b * scale)
            end
            left = a > 0 and a + gap or 0
            if b > 0 then right = w - b - gap end
            rateX, etaX = left, right
            local budget = right - left - gap
            if c + d > budget then
                local scale = budget / (c + d)
                FitForecast(v, d, d * scale)
                Fit(v.percent, c, c * scale)
            end
        end
        local bottom = y - v.height * .5
        local row = mode == "sym" and bottom - v.rowGap - v.textHeight or bottom + v.height + v.rowGap
        rateY = row + DigitBottom(v, v.percent, v.barSize)
        etaY = row + DigitBottom(v, v.eta, v.etaSize)
        if mode == "level" or mode == "equal" then
            levelY = (mode == "level" and bottom or row) + DigitBottom(v, v.level, v.levelSize)
        end
    end
    Place(v.level, "LEFT", v.root, "LEFT", v.levelX, levelY + v.levelY)
    Place(v.nextLevel, "RIGHT", v.root, "RIGHT", v.levelX, levelY + v.levelY)
    Place(v.percent, "LEFT", v.root, "LEFT", rateX + v.percentX, rateY + v.percentY)
    PlaceForecast(v, v.root, "LEFT", etaX + v.etaX, etaY + v.etaY)
    local width = max(1, right - left - 2 * v.drift)
    Place(v.rail, "LEFT", v.root, "LEFT", left + v.drift, y)
    v.rail:SetSize(width, v.height)
    RailCorners(v, v.name ~= "wind" and v.height or nil)
    v.railWidth = width
    for i = 1, v.divisions - 1 do
        Place(v.ticks[i], "CENTER", v.rail, "LEFT", width * i / v.divisions, 0)
    end
end

local function Band(t, v, from, to, finish)
    local visible = to > from
    if visible then
        Place(t, "LEFT", v.rail, "LEFT", from, 0)
        t:SetSize(to - from, v.height)
        if finish then Styles.ForecastEnd(t, to - from, to >= v.railWidth) end
    end
    t:SetShown(visible)
    if finish then finish:SetShown(visible and finish.opaque) end
end

local function Progress(v, fraction, predicted, reserve, marker, questEnd, simulate)
    local width = v.railWidth
    local orbit = v.name == "orbit"
    local at = fraction > 0 and min(width, max(v.pixel, width * fraction)) or 0
    Band(v.xp, v, 0, at)
    local shaded = at > 0 and v.name ~= "ribbon"
    v.base:SetShown(shaded)
    v.sheen:SetShown(shaded)
    v.shade:SetShown(shaded)
    v.tip:SetShown(at > 0)
    if at > 0 then v.tip:SetSize(at * v.tipSpan, v.height) end
    Band(v.quest, v, at, min(width, (fraction + predicted) * width), v.questFinish)
    Band(v.rest, v, at, min(width, (fraction + reserve) * width), v.restFinish)
    if v.name == "wind" then
        local skin = designs.wind
        v.leftEdge:SetVertexColor(unpack(at > 0 and skin[2] or skin[4]))
        v.restEdge:SetShown((fraction + reserve) * width > at)
        v.rightEdge:SetShown(fraction + reserve < 1)
    end
    local pinned = fraction > 0 and fraction < 1
    v.marker:SetShown(marker)
    local finish = questEnd * width
    v.markerRim:SetShown(marker)
    if marker then
        local half = max(1, v.pixel)
        local height = v.height + 4 + (orbit and 1 or 0)
        if v.markerHeight ~= height then
            local span = v.name == "wind" and 4 or 2
            v.marker:SetSize(span * half, height)
            v.markerRim:SetSize(span * (half + v.pixel), height + 2 * v.pixel)
            Offset(v.marker, v.slope * height)
            Offset(v.markerRim, v.slope * (height + 2 * v.pixel))
            v.markerHeight = height
        end
        Place(v.marker, "CENTER", v.rail, "LEFT", max(half, min(width - half, finish)), 0)
    end
    local gaining = not simulate and v.lastFraction and fraction > v.lastFraction
    Place(v.pin, "CENTER", v.rail, "LEFT", at, 0)
    v.pin:SetShown(pinned)
    v.accent:SetShown(pinned and v.name ~= "ribbon")
    v.glow:SetShown(pinned)
    for i = 1, v.divisions - 1 do
        local x, tick = width * i / v.divisions, v.ticks[i]
        local clear = (not pinned or abs(x - at) >= v.tickClearance)
            and (not marker or abs(x - finish) >= (orbit and 8 or 5))
        if orbit and tick.lit and (not clear or x >= at) and tick:IsShown() and YUI.Animation then
            YUI.Animation:StopTarget(tick, "xpStar", false)
        end
        tick:SetShown(clear)
        if orbit then
            tick.rim:SetShown(clear)
            if clear then OrbitRim(v, tick, x < at, gaining) end
            if x < at then tick:SetVertexColor(1, .87, .65)
            elseif x < (fraction + reserve) * width then tick:SetVertexColor(.4, .78, 1)
            elseif x < (fraction + predicted) * width then tick:SetVertexColor(1, .71, .33)
            else tick:SetVertexColor(.54, .51, .58) end
        end
    end
    if not pinned and v.flash:IsShown() and YUI.Animation then
        YUI.Animation:StopTarget(v.flash, "xp", false)
        v.flash:Hide()
    elseif gaining and pinned and YUI.Animation then
        v.flash:Show()
        YUI.Animation:FadeOut(v.flash, { owner = v, key = "xp", from = .85, duration = .32 })
    end
    v.lastFraction = not simulate and fraction or nil
end

function Styles.Render(level, atMax, percent, estimate, fraction, predicted, reserve, marker, questEnd, simulate, kills)
    local v = Styles.view
    kills = kills or ""
    if not v.root:IsShown() then v.root:Show(); v.dirty = true end
    local dirty = v.dirty or v.lastLevel ~= level or v.atMax ~= atMax
        or v.percentText ~= percent or v.estimate ~= estimate or v.killText ~= kills
    if dirty then
        local current = v.showLevel and Styles.LevelText(level, v.levelFormat, v.mode) or ""
        local nextLevel = v.mode == "sym" and v.showNextLevel and level and not atMax
            and Styles.LevelText(level + 1, v.levelFormat, v.mode) or ""
        Arrange(v, current, nextLevel, percent, estimate, kills)
        v.killText = kills
        v.lastLevel, v.atMax, v.percentText, v.estimate = level, atMax, percent, estimate
        v.dirty = false
    end
    if dirty or v.fraction ~= fraction or v.predicted ~= predicted or v.reserve ~= reserve
        or v.markerShown ~= marker or v.questEnd ~= questEnd or v.simulate ~= simulate then
        Progress(v, fraction, predicted, reserve, marker, questEnd, simulate)
        v.fraction, v.predicted, v.reserve = fraction, predicted, reserve
        v.markerShown, v.questEnd, v.simulate = marker, questEnd, simulate
    end
end
