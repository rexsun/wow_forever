local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local GUI = YUI and YUI.GUI2
if not (YUI and YUI.IsForever and HUD and GUI and GUI.CreateFrame and GUI.CreateText)
    or HUD.RaidView then return end

local kinds = { "alert", "aura", "ring", "cast", "timeline" }
local capacity = { alert = 4, aura = 8, ring = 1, cast = 1, timeline = 4 }
-- Profession projections use FULLSCREEN. DIALOG is below that entire strata,
-- regardless of their frame levels. Only editable raid tiles use the upper layer.
local function DesignerStrata(ghost) return ghost and "DIALOG" or "FULLSCREEN_DIALOG" end
local function Layer()
    local layer = { tiles = {}, rows = {} }
    for _, kind in ipairs(kinds) do layer.rows[kind] = {} end
    return layer
end
local live, preview, sample = Layer(), Layer(), Layer()
-- 通用施法只占实战施法组的空槽。行中只保留公开的显示时限，不保留技能数据。
local genericCast = {}
-- 一条大字和最多三条小字。目标名仅交给原生文字控件，不读回、不测宽。
local Alerts = { limit = capacity.alert - 1, duration = .16 }
local timelineInsets = { left = 3, right = 4, gap = 2 }
local timelineMinFont = 8
local axisQueuedTextAlpha = .72
-- 预警不进减益队列。受限的「是否点我」只写给这一格，不能影响其他图标的排列。
local targetIcon = { kind = "aura" }
local Unit = YUI.API and YUI.API.Unit
local View = { tanks = {}, native = {}, observers = {}, nativeCount = 0, ticks = 0 }
HUD.RaidView = View
-- Resolve the runtime at dispatch time. The standalone view fixture also
-- runs without RaidContext. Allocate wrappers once, never on a clock tick.
local function Faulted()
    return HUD.IsRaidFaulted and HUD:IsRaidFaulted()
end
local function Guarded(fn, adapterProtected)
    return function(...)
        if View.stopped or Faulted() then return end
        local ok, result
        if HUD.GuardRaidCall then
            ok, result = HUD:GuardRaidCall(fn, ...)
        elseif adapterProtected then
            -- The standalone Unit adapter catches initializer errors and
            -- needs the error signal to retire an invalid binding.
            return fn(...)
        else
            ok, result = pcall(fn, ...)
            if not ok then View:Stop() end
        end
        if ok then return result end
    end
end
local min, max, ceil, floor = math.min, math.max, math.ceil, math.floor
local function Now() return HUD.RaidAPI and HUD.RaidAPI.Now() or GetTime() end
local function T(key) return HUD:T("raid.view." .. key) end
local function NumberText(seconds, tenths)
    return tenths and string.format("%.1f", seconds) or tostring(ceil(seconds))
end
local function RGB(hex)
    return tonumber(hex:sub(2, 3), 16) / 255, tonumber(hex:sub(4, 5), 16) / 255,
        tonumber(hex:sub(6, 7), 16) / 255
end

-- Only these ordinary outer frames participate in hit testing and placement.
-- Neither native aura buttons nor profession monitor groups are layout inputs.
local SELECTION_PIXELS, OUTLINE_GAP = 4, 3
local function Place(tile, cfg)
    local frame = tile.frame
    local screen = _G.UIParent
    local scale = cfg.size / 100
    frame:SetScale(scale)
    frame:ClearAllPoints()
    local bridge = HUD.LayoutBridge
    local anchor, point
    if bridge and bridge.GetRaidAnchor then
        -- 临时预警只借用位置。受限的透明度即使为零也不能改变布局锚点大小。
        if tile == targetIcon then anchor = bridge:GetRaidAnchor(tile.kind, cfg)
        else anchor, point = bridge:GetRaidAnchor(tile.kind, cfg, frame) end
    end
    if anchor then
        point = point or "CENTER"
        frame:SetPoint(point, anchor, point, 0, 0)
    else
        frame:SetPoint("CENTER", screen, "TOPLEFT",
            screen:GetWidth() * cfg.x / (100 * scale), -screen:GetHeight() * cfg.y / (100 * scale))
    end
    if tile.kind == "timeline" then tile.barPoint = point or "CENTER" end
    -- GUI2 draws inward. Reserve the selected stroke outside the mover
    -- even on hover, without moving icons, labels or drag hit bounds.
    local outline = tile.outline
    if outline then
        local pixels = SELECTION_PIXELS + OUTLINE_GAP
        local pad = GUI.GetPixelSize and GUI:GetPixelSize(frame, pixels, pixels) or pixels / scale
        if tile.outset ~= pad or tile.outlineExtra ~= tile.extraHeight then
            tile.outset, tile.outlineExtra = pad, tile.extraHeight
            outline:ClearAllPoints()
            outline:SetPoint("TOPLEFT", frame, "TOPLEFT", -pad, pad)
            outline:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", pad, -pad - (tile.extraHeight or 0))
            if outline.UpdateGUI2PixelScale then outline:UpdateGUI2PixelScale() end
        end
    end
end
local function Select(frame, button)
    if button == "LeftButton" and View.interactive and HUD.DesignerUI and HUD.DesignerUI.SelectRaidComponent then
        HUD.DesignerUI:SelectRaidComponent(frame.raidKind)
    end
end
local function DragStart(frame)
    if View.interactive then
        View.drag = frame
        frame:StartMoving()
    end
end
local function DragStop(frame)
    if View.drag ~= frame then return end
    View.drag = nil
    frame:StopMovingOrSizing()
    if not View.interactive or not (HUD.DesignerUI and HUD.DesignerUI.MoveRaidComponent) then return end
    local screen = _G.UIParent
    local cx, cy = frame:GetCenter()
    if not cx then return end
    local ratio = frame:GetEffectiveScale() / screen:GetEffectiveScale()
    local w, h = screen:GetWidth(), screen:GetHeight()
    local x = (cx * ratio - screen:GetLeft()) * 100 / w
    local y = (screen:GetTop() - cy * ratio) * 100 / h
    if not (_G.IsAltKeyDown and _G.IsAltKeyDown()) then
        if math.abs(x - 50) < .6 then x = 50 end
        if math.abs(y - 50) < .9 then y = 50 end
    end
    local hw = min(50, frame:GetWidth() * ratio * 50 / w)
    local hh = min(50, frame:GetHeight() * ratio * 50 / h)
    x = floor(max(hw, min(100 - hw, x)) * 10 + .5) / 10
    y = floor(max(hh, min(100 - hh, y)) * 10 + .5) / 10
    HUD.DesignerUI:MoveRaidComponent(frame.raidKind, x, y)
end

-- 只在标题样式改变时尝试矢量字形。普通字库若不能启用，保留原字体并平滑调整字高。
local function PopFont(label, pop)
    local modes = _G.Enum and _G.Enum.FontStringScaleAnimationMode
    local vertex = false
    if pop and modes and modes.Vertex and label.SetScaleAnimationMode and label.GetFont then
        local path, height, flags = label:GetFont()
        if path and height then
            flags = flags or ""
            if not flags:find("SLUG", 1, true) then
                local requested = flags == "" and "SLUG" or flags .. ",SLUG"
                local ok, applied = pcall(label.SetFont, label, path, height, requested)
                if ok and applied then flags = select(3, label:GetFont()) end
            end
            vertex = flags and flags:find("SLUG", 1, true) ~= nil
        end
    end
    if modes and modes.FontSize and label.SetScaleAnimationMode then
        label:SetScaleAnimationMode(vertex and modes.Vertex or modes.FontSize)
    end
    if label.SetSmoothScaling then label:SetSmoothScaling(pop and not vertex or false) end
    -- 普通描边已经是最细档，减轻叠在右下边缘的黑影，保留原字形和描边。
    if vertex and label.raidTextStyle.outline == "outlineShadow" then
        label:SetShadowOffset(0, 0)
        label:SetShadowColor(0, 0, 0, .4)
    end
end
local function Style(label, outline, size, spec, cap, pop)
    if not label then return end
    local style = label.raidTextStyle
    outline = outline or "outlineShadow"
    size = spec and spec.size or size or label.raidBaseSize
    if cap then size = min(size, cap) end
    local font = spec and spec.font or "default"
    local limit = spec and spec.size and 48 or nil
    if style.outline == outline and style.size == size and style.font == font and style.maxSize == limit
        and style.pop == pop then return end
    local resetPop = style.pop
    style.outline, style.size, style.font, style.maxSize = outline, size, font, limit
    if GUI.ApplyFontAppearance then GUI:ApplyFontAppearance(label, style) end
    style.pop = pop
    if pop or resetPop then PopFont(label, pop) end
end
local function Label(parent, size, align)
    local label = GUI:CreateText(parent, "", size, nil, align or "CENTER")
    label:SetWordWrap(false)
    label.raidBaseSize, label.raidTextStyle = size, {}
    Style(label)
    return label
end
local function Texture(parent, layer)
    return parent:CreateTexture(nil, layer or "ARTWORK")
end
local function Icon(parent, size)
    local icon = Texture(parent)
    icon:SetSize(size, size)
    icon:SetTexCoord(.07, .93, .07, .93)
    return icon
end
local function Box(parent, w, h)
    return GUI:CreateFrame(parent, { width = w, height = h, mouse = false })
end
-- 公开槽位与原生初始化都只按已确认的类别选色。未知类型沿用组色。
local dispelColors = {
    Poison = { .31, .91, .32 }, Disease = { .85, .56, .23 }, Magic = { .22, .67, 1 },
    Curse = { .76, .40, 1 }, Bleed = { 1, .25, .23 },
}
View.dispelColors = dispelColors
local function AuraTint(cfg, dispel, recipe)
    local color = cfg.colorByType ~= false and dispelColors[dispel]
    if color then return color[1], color[2], color[3] end
    if cfg.colorByType == false and recipe and recipe.border ~= "none" then
        if GUI.IsIconBorderMaterial and GUI:IsIconBorderMaterial(recipe.border) then return 1, 1, 1 end
        local c = recipe.borderColor
        return c[1], c[2], c[3], c[4]
    end
    return RGB(cfg.color or "#ffd773")
end
local function TextSize(cfg, part, fallback)
    local spec = cfg.texts and cfg.texts[part]
    return spec and spec.size or fallback
end
local function AuraSize(cfg, rows)
    local size = cfg.iconSize or 45
    local detail = cfg.detail
    if rows and not detail then
        for i = 1, min(#rows, capacity.aura) do
            if rows[i].tank then detail = true; break end
        end
    end
    return size, size + (detail and TextSize(cfg, "detail", 13) + 8 or 0), cfg.columns or 4, cfg.iconGap or 10, cfg.rowGap or 4, detail
end

-- 仅在排版时量文字。标题和图标各自居中，间距是最小留白，长名字不能压到相邻格。
local function TextWidth(label, value)
    if not label.GetUnboundedStringWidthForText then return 0 end
    return ceil(label:GetUnboundedStringWidthForText(value)) + 4
end

-- 原生按钮只在初始化时使用素材，不向 GUI2 注册受限对象。
local function SkinIcon(slot, cfg, size, visible)
    local recipe = cfg.skin and HUD.RaidIconRecipe and HUD:RaidIconRecipe(cfg.skin)
    local shape = recipe and recipe.shape or cfg.shape or "roundedSquare"
    local border = recipe and recipe.border or (slot.edge and (cfg.bold and "medium" or "thin") or "none")
    local icon, cd = slot.icon, slot.cooldown
    local w, h = size, size
    if recipe and GUI.GetIconAppearanceSize then w, h = GUI:GetIconAppearanceSize(size, shape) end
    if slot.shape == shape and slot.recipe == recipe and slot.border == border
        and slot.joinedIcon == slot.useRailCorners
        and slot.iconWidth == w and slot.iconHeight == h and slot.iconVisible == visible then return end
    local host = slot.iconHost or slot.frame
    if slot.iconHost then
        host:SetSize(w, h)
        host:SetShown(visible)
    end
    icon:SetSize(w, h)
    slot.shape, slot.recipe, slot.border = shape, recipe, border
    slot.joinedIcon = slot.useRailCorners
    slot.iconWidth, slot.iconHeight, slot.iconVisible = w, h, visible
    if GUI.ApplyIconTexCoord then
        slot.coords = slot.coords or {}
        GUI:ApplyIconTexCoord(icon, recipe and recipe.zoom or .07, w / h, slot.coords)
    end
    if visible and recipe and recipe.shadow and GUI.CreateShapeShadow then
        slot.shadow = slot.shadow or GUI:CreateShapeShadow(host)
        GUI:ApplyShapeShadow(slot.shadow, {enabled=true, shape=shape, color=recipe.shadowColor},
            {anchor=icon, width=w, height=h})
    elseif slot.shadow then GUI:HideShapeShadow(slot.shadow) end
    local maskBorder = recipe and border or "none"
    local asset = not slot.useRailCorners and GUI.GetIconAppearanceMask and GUI:GetIconAppearanceMask(shape, maskBorder)
    if asset and host.CreateMaskTexture then
        if not slot.mask then
            slot.mask = host:CreateMaskTexture()
            slot.mask:SetAllPoints(icon)
        end
        slot.mask:SetTexture(asset, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        if not slot.masked then icon:AddMaskTexture(slot.mask); slot.masked = true end
    elseif slot.masked then
        icon:RemoveMaskTexture(slot.mask)
        slot.masked = nil
    end
    if cd and cd.SetSwipeTexture and GUI.GetIconCooldownTexture then
        cd:SetSwipeTexture(GUI:GetIconCooldownTexture(shape, maskBorder))
        if cd.SetUseCircularEdge then cd:SetUseCircularEdge(shape == "circle") end
    end
end

local function IconBorder(slot, r, g, b, alpha)
    local shape, host, border = slot.shape, slot.edge or slot.iconHost or slot.frame, slot.border
    if border == "none" or not slot.iconVisible then
        if slot.rim then slot.rim:Hide() end
        if slot.lines then for _, line in ipairs(slot.lines) do line:Hide() end end
        return
    end
    local n = GUI.GetIconBorderThickness and GUI:GetIconBorderThickness(border) or (border == "medium" and 2 or 1)
    local family = GUI.GetIconBorderFamily and GUI:GetIconBorderFamily(shape, border)
    local textures = family and GUI.IconAppearanceBorderTextures[family]
    if textures and textures[n] then
        if not slot.rim then
            slot.rim = Texture(host, "OVERLAY")
            slot.rim:SetAllPoints(slot.icon)
        end
        slot.rim:SetTexture(textures[n])
        slot.rim:SetVertexColor(r, g, b, alpha or 1)
        slot.rim:Show()
        if slot.lines then for _, line in ipairs(slot.lines) do line:Hide() end end
    else
        if slot.rim then slot.rim:Hide() end
        if not slot.lines then
            slot.lines = {}
            for i, side in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
                local line = Texture(host, "OVERLAY")
                line:SetPoint(side, slot.icon, side)
                slot.lines[i] = line
            end
        end
        for i, line in ipairs(slot.lines) do
            line:SetSize(i <= 2 and slot.iconWidth or n, i <= 2 and n or slot.iconHeight)
            line:SetColorTexture(1, 1, 1, 1)
            line:SetVertexColor(r, g, b, alpha or 1)
            line:Show()
        end
    end
end

local function StopGlow(slot)
    if slot.glowing then
        slot.glow:SetGlowShown(false)
        slot.glowing = nil
    end
end
local function Glow(slot, cfg, r, g, b)
    local look = cfg.glowAppearance
    local style = look and look.style or cfg.glow
    if not GUI.CreateGlow or not style or style == "none" or slot.noGlow then
        StopGlow(slot)
        return
    end
    local shape = slot.icon and slot.shape or "circle"
    if slot.bar and not slot.icon:IsShown() then shape = "square" end
    if not slot.glow then
        local target = Box(slot.iconHost or slot.frame, 1, 1)
        slot.glowTarget = target
        slot.glow = GUI:CreateGlow(target, {hidden=true})
    end
    local glow, target = slot.glow, slot.glowTarget
    local anchor = slot.icon and slot.icon:IsShown() and slot.icon or slot.bar or slot.ring or slot.frame
    local moved = slot.glowAnchor ~= anchor
    if moved then
        target:ClearAllPoints()
        target:SetAllPoints(anchor)
        slot.glowAnchor = anchor
    end
    local linked = slot.edge ~= nil and cfg.linkGlow ~= false
    if moved or style ~= slot.glowStyle or shape ~= slot.glowShape or slot.glowLook ~= look or linked ~= slot.glowLinked then
        if moved or style ~= slot.glowStyle or shape ~= slot.glowShape then StopGlow(slot) end
        local params = slot.glowParams or {}
        slot.glowParams = params
        for key in pairs(params) do params[key] = nil end
        if look then
            for key, value in pairs(look) do params[key] = value end
        elseif HUD.NormalizeRaidGlowAppearance then
            -- 从新版外观退回旧方案时清掉上一组的速度、粗细、偏移和透明度。
            local legacy = HUD:NormalizeRaidGlowAppearance({ style=style, alpha=1, speed=.65, length=18, falloff=.18 })
            for key, value in pairs(legacy) do params[key] = value end
            params.color = nil
        end
        params.style = style
        params.shape = style == "proc" and shape ~= "circle" and "square" or shape
        params.targetShape = shape
        params.roundedPixel = true
        if linked then params.color = nil end
        glow:SetGlowParams(params)
        slot.glowLinked = linked
        slot.glowStyle, slot.glowShape, slot.glowLook = style, shape, look
        slot.glowR, slot.glowG, slot.glowB = nil, nil, nil
    end
    if (linked or not (look and look.color)) and (r ~= slot.glowR or g ~= slot.glowG or b ~= slot.glowB) then
        glow:SetGlowColor(r, g, b, look and look.color and look.color[4] or 1)
        slot.glowR, slot.glowG, slot.glowB = r, g, b
    end
    if not slot.glowing then glow:SetGlowShown(true); slot.glowing = true end
end
local function BuildSlot(parent, kind)
    local slot = {}
    if kind == "alert" then
        local f = Box(parent, 300, 40)
        -- 图标、遮罩、边框和发光共用局部坐标，不缩放整行。
        slot.iconHost = Box(f, 37, 37)
        slot.frame, slot.icon, slot.title = f, Icon(slot.iconHost, 37), Label(f, 32)
        slot.icon:SetPoint("CENTER", slot.iconHost, "CENTER")
    elseif kind == "aura" then
        local f = Box(parent, 64, 66)
        slot.frame, slot.icon, slot.detail = f, Icon(f, 45), Label(f, 13)
        slot.icon:SetPoint("TOP")
        slot.detail:SetPoint("TOP", slot.icon, "BOTTOM", 0, -4)
        slot.cooldown = GUI:CreateFrame(f, { type = "Cooldown", template = "CooldownFrameTemplate", mouse = false })
        slot.cooldown:SetAllPoints(slot.icon)
        slot.cooldown:SetDrawEdge(false)
        slot.cooldown:SetHideCountdownNumbers(true)
        local overlay = Box(f, 45, 45)
        overlay:SetAllPoints(slot.icon)
        slot.edge = overlay
        overlay:SetFrameLevel(slot.cooldown:GetFrameLevel() + 1)
        slot.timer, slot.count = Label(overlay, 17, "RIGHT"), Label(overlay, 13, "LEFT")
        slot.timer:SetPoint("BOTTOMRIGHT", 0, 0)
        slot.count:SetPoint("TOPLEFT", 1, -1)
    elseif kind == "ring" then
        local f = Box(parent, 127, 127)
        slot.frame = f
        local app = GUI.Application
        if app and app.CreateDurationRing then
            slot.ring = app:CreateDurationRing(f, { diameter = 120, ringThickness = 8,
                trackColor = { 0, 0, 0, .255 },
                cooldownText = { enabled = false }, countSink = true })
            slot.ring:SetPoint("CENTER")
            slot.ring:EnableMouse(false)
            local ring = slot.ring
            if ring.cooldown then ring.cooldown:EnableMouse(false) end
            if ring.durationRingProgress and ring.durationRingProgress ~= ring.cooldown then
                ring.durationRingProgress:EnableMouse(false)
            end
            if ring.durationRingProgresses then
                for _, track in ipairs(ring.durationRingProgresses) do
                    if track ~= ring.durationRingProgress and track ~= ring.cooldown then track:EnableMouse(false) end
                end
            end
        end
        local overlay = Box(f, 106, 106)
        overlay:SetPoint("CENTER")
        overlay:SetFrameLevel(f:GetFrameLevel() + 12)
        slot.timer, slot.detail = Label(overlay, 32), Label(overlay, 14)
        slot.timer:SetPoint("CENTER", 0, 7)
        slot.detail:SetPoint("TOP", slot.timer, "BOTTOM", 0, -1)
    else
        local cast = kind == "cast"
        local height, width = cast and 25 or 24, cast and 234 or 184
        local f = Box(parent, width + height + 4, height)
        slot.frame, slot.icon = f, Icon(f, height)
        slot.icon:SetPoint("LEFT")
        local bar = Box(f, width, height)
        slot.bar = bar
        bar:SetPoint("RIGHT")
        local bg = Texture(bar, "BACKGROUND")
        slot.background = bg
        bg:SetAllPoints()
        bg:SetColorTexture(.06, .09, .12, .9)
        GUI:CreateBorder(bar, .08, .1, .12, 1)
        -- The client owns the moving edge. The plain texture is also used
        -- for paused design frames and clients without a duration binding.
        local carrier = bar
        local api = _G.C_DurationUtil
        if GUI.BindCastTimer and api and api.CreateDuration then
            local ok, duration = pcall(api.CreateDuration)
            if ok and duration and duration.SetTimeFromStart then
                local driver = GUI:CreateFrame(bar, {type="StatusBar", mouse=false, hidden=true})
                driver:SetPoint("TOPLEFT", 1, -1)
                driver:SetPoint("BOTTOMRIGHT", -1, 1)
                driver:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
                driver:SetMinMaxValues(0, 1)
                slot.driver, slot.duration = driver, duration
                carrier = Box(bar, width, height)
                carrier:SetAllPoints(bar)
                carrier:SetFrameLevel(driver:GetFrameLevel() + 1)
            end
        end
        slot.fill = Texture(bar)
        slot.fill:SetPoint("TOPLEFT", 1, -1)
        slot.fill:SetPoint("BOTTOMLEFT", 1, 1)
        slot.barWidth = width - 2
        if not cast then slot.rangeHost = carrier end
        slot.title, slot.timer = Label(carrier, 14, "LEFT"), Label(carrier, 13, "RIGHT")
        slot.timer:SetPoint("RIGHT", cast and -6 or -timelineInsets.right, 0)
        slot.timer:SetWidth(cast and 55 or 42)
        slot.title:SetPoint("LEFT", cast and 7 or timelineInsets.left, 0)
        slot.title:SetPoint("RIGHT", slot.timer, "LEFT", cast and -3 or -timelineInsets.gap, 0)
    end
    return slot
end

local SyncClock, SyncAxisVisibility, Render, SyncNative, DrawNative, ReportRoutes
local function Highlight(tile)
    local selected = View.selected == tile.kind
    local outline = tile.outline
    local visible = View.interactive and (selected or tile.over) or false
    outline:SetShown(visible)
    if visible and outline.gui2Borders then
        local pixels = selected and SELECTION_PIXELS or 1
        if outline.gui2Borders.widthPixels ~= pixels then
            outline.gui2Borders.widthPixels = pixels
            if outline.UpdateGUI2PixelScale then outline:UpdateGUI2PixelScale() end
        end
    end
    if visible then outline:SetFrameLevel(tile.frame:GetFrameLevel() + 16) end
end
local function EndBar(slot)
    if not slot.boundAt then return end
    slot.boundAt, slot.boundSpan, slot.checkFillAt = nil, nil, nil
    slot.driver:Hide()
    if slot.duration.Reset then slot.duration:Reset() end
    slot.driver:SetMinMaxValues(0, 1)
    slot.driver:SetValue(0)
end
local function StopAxisMotion(slot)
    if slot.inMotion then slot.motion:Stop(); slot.inMotion = nil end
    if slot.settleAt then
        if slot.settle then slot.settle:Stop() end
        slot.settleAt = nil
    end
end
local ALERT_PEAK, ICON_PEAK = 1.10, 1.06
local POP_RISE, POP_FALL = .14, .22
local function ScaleStep(group, order, from, to, seconds, smoothing)
    local anim = group:CreateAnimation("Scale")
    anim:SetOrder(order)
    anim:SetScaleFrom(from, from)
    anim:SetScaleTo(to, to)
    anim:SetDuration(seconds)
    anim:SetSmoothing(smoothing)
    anim:SetOrigin("CENTER", 0, 0)
end
-- 普通提醒各自回弹，点名的两侧图标与文字共用行中心。
local function NewEntrance(slot, mode, kind)
    local alertPop = mode == "pop" and kind == "alert"
    local target = alertPop and not slot.pointIcon and slot.title or slot.frame
    local group = target:CreateAnimationGroup()
    if alertPop then
        ScaleStep(group, 1, 1, ALERT_PEAK, POP_RISE, "IN_OUT")
        ScaleStep(group, 2, ALERT_PEAK, 1, POP_FALL, "IN_OUT")
    elseif mode == "pop" then
        ScaleStep(group, 1, 1.08, 1, .24, "OUT")
    else
        local anim = group:CreateAnimation("Alpha")
        anim:SetFromAlpha(.5)
        anim:SetToAlpha(1)
        anim:SetDuration(.18)
        anim:SetSmoothing("OUT")
    end
    return group
end
local function PlayIconPop(slot)
    local host, group = slot.iconHost, slot.iconPop
    if not group then
        group = host:CreateAnimationGroup()
        slot.iconPop = group
        ScaleStep(group, 1, 1, ICON_PEAK, POP_RISE, "IN_OUT")
        ScaleStep(group, 2, ICON_PEAK, 1, POP_FALL, "IN_OUT")
        local outward, back = group:CreateAnimation("Translation"), group:CreateAnimation("Translation")
        outward:SetOrder(1)
        outward:SetDuration(POP_RISE)
        outward:SetSmoothing("IN_OUT")
        back:SetOrder(2)
        back:SetDuration(POP_FALL)
        back:SetSmoothing("IN_OUT")
        slot.outward, slot.back = outward, back
    end
    -- 小样和实战缩放不同。仅在入场时换算屏幕像素，往返位移互相抵消。
    local shift = GUI.GetPixelSize and GUI:GetPixelSize(host, 3) or 3
    if shift ~= slot.iconShift then
        slot.outward:SetOffset(-shift, 0)
        slot.back:SetOffset(shift, 0)
        slot.iconShift = shift
    end
    group:Play()
    slot.iconPlaying = true
end
local function StopEntrance(slot)
    if slot.iconPlaying then
        pcall(slot.iconPop.Stop, slot.iconPop)
        slot.iconPlaying = nil
    end
    if slot.enterGroup then
        pcall(slot.enterGroup.Stop, slot.enterGroup)
        slot.enterGroup = nil
    end
    slot.enterRow = nil
end
local function PlayEntrance(slot, mode, kind)
    local key = mode == "pop" and (slot.pointIcon and "pointPopGroup" or "popGroup") or "fadeGroup"
    local group = slot[key]
    if group == nil then
        local ok, created = pcall(NewEntrance, slot, mode, kind)
        group = ok and created or false
        slot[key] = group
    end
    if not group then return end
    if not pcall(group.Play, group) then
        pcall(group.Stop, group)
        slot[key] = false
        return
    end
    slot.enterGroup = group
    if mode == "pop" and slot.iconHost and slot.iconVisible and slot.iconPop ~= false
        and not pcall(PlayIconPop, slot) then
        if slot.iconPop then pcall(slot.iconPop.Stop, slot.iconPop) end
        slot.iconPop = false
    end
end
local function Reveal(slot, row, mode, kind)
    if slot.enterRow == row and row.entered == mode then return end
    -- 同一槽的计时校准或叠层更新，让已经开始的入场播完，换槽则沿用已播标记。
    if mode and row.entered == mode and slot.enterRow and slot.enterRow.key == row.key
        and slot.enterRow.entered == mode then
        slot.enterRow = row
        return
    end
    StopEntrance(slot)
    if not mode or mode == "none" or row.entered == mode then return end
    row.entered, slot.enterRow = mode, row
    PlayEntrance(slot, mode, kind)
end
function Alerts.Reset(slot)
    if slot.shiftAt then slot.shiftGroup:Stop() end
    slot.shiftAt, slot.alertY, slot.alertRow = nil, nil, nil
end
-- 时间轴只投影已有进度。装饰与文字共用槽，移动端点跟随原生材质或暂停用的填充。
local Rail = {}
do
    local materials = { line = "YUI Light Line.tga", orbit = "YUI Star Trail.tga", ribbon = "YUI Classic Line.tga" }
    local function LayerTexture(host, order)
        local tex = host:CreateTexture(nil, "ARTWORK", nil, order)
        if GUI.ApplyTexturePixelPolicy then GUI:ApplyTexturePixelPolicy(tex) end
        return tex
    end
    local function Gradient(tex, direction, r, g, b, a, x, y, z, w)
        if tex.SetGradient and _G.CreateColor then
            tex:SetTexture("Interface\\Buttons\\WHITE8x8")
            tex:SetGradient(direction, _G.CreateColor(r, g, b, a), _G.CreateColor(x, y, z, w))
        else
            tex:SetColorTexture(r, g, b, a)
        end
    end
    -- 圆角直接裁同一宿主上的各层，不读取原生进度、纹理尺寸或坐标。
    local function Clip(host, bounds, radius, bits, ...)
        if bounds.radius == radius and bounds.bits == bits then return end
        local mask = bounds.railMask
        if radius <= 0 then
            if bounds.radius then
                for i = 1, select("#", ...) do
                    local layer = select(i, ...)
                    layer:RemoveMaskTexture(mask)
                end
                bounds.radius = nil
            end
            return
        end
        -- 短填充的有效半径随宽度变化，只在圆角方向变化时重新绑定切片。
        if not mask or bounds.bits ~= bits then
            local root = GUI.GetCornerRoot and GUI:GetCornerRoot()
            if not (root and host.CreateMaskTexture and _G.Enum and Enum.UITextureSliceMode) then return end
            if not mask then
                mask = host:CreateMaskTexture()
                bounds.railMask = mask
                if GUI.ApplyTexturePixelPolicy then GUI:ApplyTexturePixelPolicy(mask) end
                mask:SetAllPoints(bounds)
            end
            if mask:SetTexture(root .. "mask-4-" .. bits .. ".tga", "CLAMP", "CLAMP", "LINEAR") == false then return end
            mask:SetTextureSliceMargins(4, 4, 4, 4)
            mask:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
        end
        mask:SetScale(radius / 4)
        if not bounds.radius then
            for i = 1, select("#", ...) do
                local layer = select(i, ...)
                layer:AddMaskTexture(mask)
            end
        end
        bounds.radius, bounds.bits = radius, bits
    end
    function Rail.Icon(slot, tile, cfg)
        -- 默认圆角图标在零间距时与横条共享直边。明确指定的皮肤仍完整交给图标系统。
        local use = (slot.vertical or slot.styled) and not cfg.skin and (cfg.shape or "roundedSquare") == "roundedSquare"
            and GUI.GetCornerRoot and GUI:GetCornerRoot() and slot.frame.CreateMaskTexture and _G.Enum and Enum.UITextureSliceMode
        local radius = use and min(cfg.barRadius or 6, floor(tile.rowHeight / 2)) or 0
        local bits = slot.styled and tile.iconGap == 0 and 5 or 15
        Clip(slot.frame, slot.icon, radius, bits, slot.icon)
        slot.useRailCorners = use and (radius == 0 or slot.icon.radius ~= nil) or nil
        if slot.warning then Rail.WarningStyle(slot, tile, cfg) end
    end
    function Rail.WarningStyle(slot, tile, cfg)
        local w = slot.warning
        local curve = min(cfg.barRadius or 6, floor(tile.rowHeight / 2))
        Clip(w.pulse, w.pulse, curve, 15, w.leftLight, w.rightLight, w.topLight, w.bottomLight)
        if slot.bar and (tile.iconGap > 0 or slot.offsetIcon) and not w.iconRim then
            w.iconRim = Texture(w.frame, "OVERLAY")
            w.iconRim:SetAllPoints(slot.icon)
        end
    end
    local function Plate(slot, ready)
        local plate = slot.plate
        if slot.timelineCfg.axisTextBackground == false then
            if plate then plate:Hide() end
            return
        end
        if not plate then
            plate = Texture(slot.frame, "BACKGROUND")
            slot.plate = plate
            plate:SetAlpha(slot.queued and axisQueuedTextAlpha or 1)
        end
        plate:Show()
        local left = slot.captionLeft
        if plate.left ~= left then
            plate:ClearAllPoints()
            if left then
                plate:SetPoint("TOPRIGHT", slot.icon, "TOPLEFT", 4, -3)
                plate:SetPoint("BOTTOMLEFT", slot.frame, "BOTTOMLEFT", 0, 3)
            else
                plate:SetPoint("TOPLEFT", slot.icon, "TOPRIGHT", -4, -3)
                plate:SetPoint("BOTTOMRIGHT", slot.frame, "BOTTOMRIGHT", 0, 3)
            end
        elseif plate.color == slot.alertColor and plate.ready == ready then return end
        plate.left, plate.color, plate.ready = left, slot.alertColor, ready
        local r,g,b = .04,.05,.10
        if ready then
            local x,y,z = RGB(slot.alertColor)
            r,g,b = r+.22*x,g+.18*y,b+.13*z
        end
        Gradient(plate,"HORIZONTAL",r,g,b,left and 0 or .82,r,g,b,left and .82 or 0)
    end
    local function NewArt(slot)
        local host = slot.rangeHost
        local a = { track = LayerTexture(host,-7), fill = LayerTexture(host,-4),
            grain = LayerTexture(host,-3), gloss = LayerTexture(host,-2), tip = LayerTexture(host,-1),
            edge = LayerTexture(host,1), core = LayerTexture(host,2) }
        slot.art = a
        a.track:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 1, 1)
        a.track:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -1, 1)
        a.grain:SetAllPoints(a.fill)
        a.gloss:SetAllPoints(a.fill)
        a.tip:SetPoint("TOPRIGHT", a.fill, "TOPRIGHT")
        a.tip:SetPoint("BOTTOMRIGHT", a.fill, "BOTTOMRIGHT")
        a.edge:SetPoint("CENTER", a.fill, "RIGHT")
        a.core:SetPoint("CENTER", a.edge, "CENTER")
        a.edge:SetColorTexture(1, 1, 1, 1)
        if slot.timer then
            a.badge = LayerTexture(host,3)
            a.badge:SetAllPoints(slot.timer)
            Clip(host, a.badge, 4, 15, a.badge)
            a.badge:Hide()
        end
        Gradient(a.gloss, "VERTICAL", .03,.01,.12,.28, 1,1,1,.21)
        Gradient(a.tip, "HORIZONTAL", 1,1,1,0, 1,1,1,.94)
        return a
    end
    function Rail.Edge(slot)
        local a = slot.art
        local anchor = slot.boundAt and slot.driver:GetStatusBarTexture() or slot.fill
        if a.anchor == anchor then return end
        a.anchor = anchor
        a.fill:ClearAllPoints()
        a.fill:SetPoint("TOPLEFT", a.track, "TOPLEFT")
        a.fill:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT")
    end
    local function Point(tex, width, height, diamond)
        tex:SetSize(width, height)
        if tex.SetVertexOffset then
            local d = diamond and width * .5 or 0
            tex:SetVertexOffset(1, d, 0)
            tex:SetVertexOffset(2, 0, d)
            tex:SetVertexOffset(3, 0, -d)
            tex:SetVertexOffset(4, -d, 0)
        end
    end
    local function PaintArt(slot, ready)
        local a = slot.art
        local palette = HUD:RaidBarPalette(slot.timelineCfg)
        local from, to = palette.from, palette.to
        if ready then from, to = slot.alertColor, slot.alertColor end
        if a.from == from and a.to == to and a.ready == ready then return end
        a.from, a.to, a.ready = from, to, ready
        local r,g,b = RGB(from)
        local x,y,z = RGB(to)
        if ready then
            r,g,b = r*.59,g*.37,b*.22
            x,y,z = .35+.65*x,.35+.65*y,.35+.65*z
        end
        Gradient(a.fill, "HORIZONTAL", r,g,b,1, x,y,z,1)
        a.core:SetColorTexture(x,y,z,1)
    end
    function Rail.Style(slot, tile, cfg)
        local active = cfg.barStyle == "full" or cfg.barStyle == "split"
        local host, a = slot.rangeHost, slot.art
        if not active and not slot.styled then return end
        if active ~= slot.styled then
            slot.styled = active
            slot.bandReady = nil
            if GUI.SetBorderShown then GUI:SetBorderShown(slot.bar, not active) end
            if a then
                a.track:SetShown(active)
                a.fill:SetShown(active)
                a.gloss:SetShown(active)
                a.badge:Hide()
            end
        end
        if not active then
            slot.background:SetColorTexture(.06, .09, .12, .9)
            a.bg = nil
            Clip(slot.bar, slot.background, 0, 0, slot.background)
            slot.timer:ClearAllPoints()
            slot.timer:SetPoint("RIGHT", -timelineInsets.right, 0)
            slot.timer:SetJustifyH("RIGHT")
            slot.title:ClearAllPoints()
            slot.title:SetPoint("LEFT", timelineInsets.left, 0)
            slot.title:SetPoint("RIGHT", slot.timer, "LEFT", -timelineInsets.gap, 0)
            a.grain:Hide()
            a.tip:Hide()
            a.edge:Hide()
            a.core:Hide()
            return
        end
        Rail.ApplyArt(slot, tile, cfg)
        a = slot.art
        a.timerWidth, a.badgeWidth = tile.timerWidth, tile.badgeWidth
        slot.title:ClearAllPoints()
        slot.title:SetPoint("LEFT", host, "LEFT", timelineInsets.left, a.lift)
        slot.title:SetPoint("RIGHT", slot.timer, "LEFT", -timelineInsets.gap, 0)
    end
    -- 只画条身，倒计时来源、文字和示警时机由各模块负责。
    function Rail.ApplyArt(slot, tile, cfg)
        local host, a = slot.rangeHost, slot.art or NewArt(slot)
        local split, finish = cfg.barStyle == "split", cfg.barFinish or "line"
        local height = split and (cfg.stripHeight or 7) or tile.rowHeight - 2
        local radius = min(cfg.barRadius or 6, floor(tile.rowHeight / 2))
        local bits = tile.iconGap == 0 and 10 or 15
        local cap = min(radius, height * .5)
        a.track:SetHeight(height)
        Clip(slot.bar, slot.background, radius, bits, slot.background)
        Clip(host, a.track, cap, bits, a.track)
        Clip(host, a.fill, cap, bits, a.fill, a.grain, a.gloss, a.tip)
        local palette = HUD:RaidBarPalette(cfg)
        if a.bg ~= palette.bg then
            local r,g,b = RGB(palette.bg)
            slot.background:SetColorTexture(.34*r,.34*g,.34*b,.94)
            Gradient(a.track, "VERTICAL", .64*r,.64*g,.64*b,.98, .36*r,.36*g,.36*b,.98)
            a.bg = palette.bg
        end
        if a.finish ~= finish then
            a.finish = finish
            local path = YUI.Assets and YUI.Assets.Bundle and YUI.Assets:Bundle("sharedmedia-statusbars", materials[finish])
            a.material = path and a.grain:SetTexture(path) ~= false
        end
        local shine = palette.shine * .01
        a.grain:SetShown(a.material and shine > 0 or false)
        a.grain:SetAlpha(.46 * shine)
        a.gloss:SetAlpha(shine)
        a.tip:SetShown(shine > 0)
        a.tip:SetAlpha(shine)
        a.tip:SetWidth(a.fill.radius and (split and 12 or 19) or 1)
        a.edge:SetShown(split)
        a.core:SetShown(split and finish ~= "ribbon")
        if split then
            local size = min(16, height + 6)
            Point(a.edge, finish == "ribbon" and 2 or size, size, finish ~= "ribbon")
            Point(a.core, size - 3, size - 3, true)
        end
        a.lift = split and floor((height + 2) / 2) or 0
    end
    function Rail.Band(slot, band, width)
        local track = slot.styled and slot.art.track
        if not slot.bandPlaced or slot.bandTrack ~= track then
            slot.bandPlaced = true
            slot.bandTrack = track
            band:ClearAllPoints()
            local anchor, offset = track or slot.rangeHost, track and 0 or 1
            band:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -offset, -offset)
            band:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -offset, offset)
            if band.SetDrawLayer then band:SetDrawLayer("ARTWORK", track and -6 or 0) end
        end
        Clip(slot.rangeHost, band, track and min(track.radius or 0, width) or 0, 10, band)
    end

    local function WarningGlowBounds(w, left, right, width)
        local pulse = w.pulse
        w.topLight:SetPoint("TOPLEFT", pulse, "TOPLEFT", left, 0)
        w.topLight:SetPoint("TOPRIGHT", pulse, "TOPRIGHT", right, 0)
        w.bottomLight:SetPoint("BOTTOMLEFT", pulse, "BOTTOMLEFT", left, 0)
        w.bottomLight:SetPoint("BOTTOMRIGHT", pulse, "BOTTOMRIGHT", right, 0)
        w.leftLight:SetPoint("TOPLEFT", pulse, "TOPLEFT", left, 0)
        w.leftLight:SetPoint("BOTTOMLEFT", pulse, "BOTTOMLEFT", left, 0)
        w.rightLight:SetPoint("TOPRIGHT", pulse, "TOPRIGHT", right, 0)
        w.rightLight:SetPoint("BOTTOMRIGHT", pulse, "BOTTOMRIGHT", right, 0)
        w.leftLight:SetWidth(width)
        w.rightLight:SetWidth(width)
    end
    function Rail.PrepareWarning(slot)
        local frame = Box(slot.frame, 1, 1)
        local pulse = Box(frame, 1, 1)
        pulse:SetAllPoints(frame)
        local w = { frame=frame, pulse=pulse, rim=LayerTexture(frame,0), light=LayerTexture(pulse,0) }
        -- 四侧向行内渐隐，零行距时也不把光晕画到相邻技能上。
        w.leftLight, w.rightLight = LayerTexture(pulse,-1), LayerTexture(pulse,-1)
        w.topLight, w.bottomLight = LayerTexture(pulse,-1), LayerTexture(pulse,-1)
        w.topLight:SetHeight(4)
        w.bottomLight:SetHeight(4)
        WarningGlowBounds(w, 0, 0, 34)
        slot.warning = w
        frame:Hide()
        w.rim:SetAllPoints(frame)
        w.light:SetAllPoints(frame)
        if slot.rangeHost then frame:SetFrameLevel(slot.rangeHost:GetFrameLevel() + 1) end
        if pulse.CreateAnimationGroup then
            local group = pulse:CreateAnimationGroup()
            if group.SetLooping then
                group:SetLooping("BOUNCE")
                local fade = group:CreateAnimation("Alpha")
                fade:SetFromAlpha(1)
                fade:SetToAlpha(.02)
                fade:SetSmoothing("IN_OUT")
                w.group, w.fade = group, fade
            end
        end
    end
    function Rail.Stop(slot)
        local w = slot.warning
        if not w or not w.active then return end
        if w.running then w.group:Stop(); w.running = nil end
        w.active = nil
        w.frame:Hide()
    end
    local function WarningRing(texture, host, radius, vertical, fallbackAlpha)
        local rounded = GUI.ApplyControlSlice and GUI:ApplyControlSlice(texture, "ring", radius, 1)
        if vertical then
            -- 没有圆角描边素材时，用细边框保留警示轮廓。
            texture:SetShown(not not rounded)
            if not rounded then GUI:CreateBorder(host, 1, 1, 1, 1) end
            if host.gui2Borders then GUI:SetBorderShown(host, not rounded) end
        elseif not rounded then
            texture:SetColorTexture(1, 1, 1, fallbackAlpha)
        end
    end
    local function Warn(slot)
        local w = slot.warning
        local cfg, anchor = slot.timelineCfg, slot.frame
        local radius = max(2, min(cfg.barRadius or 6, floor(slot.iconSize / 2)))
        local r,g,b = RGB(slot.alertColor)
        if w.radius ~= radius then
            w.radius = radius
            if slot.vertical then w.color = nil end
            WarningRing(w.rim, w.frame, radius, slot.vertical, .13)
            WarningRing(w.light, w.pulse, radius, slot.vertical, .16)
        end
        if w.color ~= slot.alertColor then
            w.color = slot.alertColor
            w.rim:SetVertexColor(r,g,b,.96)
            w.light:SetVertexColor(.66+.34*r,.66+.34*g,.66+.34*b,1)
            if slot.vertical and w.frame.gui2Borders then GUI:SetBorderColor(w.frame, r, g, b, .96) end
            if slot.vertical and w.pulse.gui2Borders then GUI:SetBorderColor(w.pulse, .66+.34*r, .66+.34*g, .66+.34*b, 1) end
            Gradient(w.leftLight,"HORIZONTAL",r,g,b,.48,r,g,b,0)
            Gradient(w.rightLight,"HORIZONTAL",r,g,b,0,r,g,b,.48)
            Gradient(w.topLight,"VERTICAL",r,g,b,0,r,g,b,.52)
            Gradient(w.bottomLight,"VERTICAL",r,g,b,.52,r,g,b,0)
        end
        -- 竖轴描边包住整行，渐变从图标边缘向文字区展开。
        local pad = slot.vertical and slot.captionWidth > 0 and min(0, slot.captionWidth + 6 - slot.columnWidth) or 0
        if slot.vertical then
            local glowWidth = min(34, slot.columnWidth + 8 + pad)
            if w.glowWidth ~= glowWidth or w.glowIconSize ~= slot.iconSize or w.left ~= slot.captionLeft then
                local inset = slot.iconSize
                WarningGlowBounds(w, slot.captionLeft and 0 or inset, slot.captionLeft and -inset or 0, glowWidth)
                w.glowWidth, w.glowIconSize = glowWidth, inset
            end
        end
        local apart = slot.bar and ((cfg.iconGap or 4) > 0 or slot.offsetIcon == true)
        if apart then anchor = slot.bar end
        if w.pad ~= pad or w.left ~= slot.captionLeft or w.anchor ~= anchor then
            w.pad, w.left, w.anchor = pad, slot.captionLeft, anchor
            w.frame:ClearAllPoints()
            w.frame:SetPoint("TOPLEFT", anchor, "TOPLEFT", w.left and -pad or 0, 0)
            w.frame:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", w.left and 0 or pad, 0)
        end
        if w.iconRim then
            w.iconRim:SetShown(apart)
            if apart then
                if w.iconRadius ~= radius and GUI.ApplyControlSlice then
                    GUI:ApplyControlSlice(w.iconRim, "ring", radius, 1)
                    w.iconRadius = radius
                end
                w.iconRim:SetVertexColor(r,g,b,1)
            end
        end
        local period = cfg.alertPeriod or 14
        local animate = w.group and not slot.noGlow and (cfg.alertMode or "pulse") == "pulse"
        if w.running and (not animate or period ~= w.running) then w.group:Stop(); w.running = nil end
        w.active = true
        w.frame:Show()
        w.pulse:SetShown(cfg.alertMode ~= "edge")
        if animate and not w.running then
            w.fade:SetDuration(period * .05)
            w.group:Play()
            w.running = period
        end
    end
    -- 两个模块共用绘制函数，槽位、遮罩、配色和动画实例都留在各自的行上。
    HUD.TimerBarArt = {
        Apply = Rail.ApplyArt, Paint = PaintArt, Clip = Clip,
        PrepareWarning = Rail.PrepareWarning, WarningStyle = Rail.WarningStyle, Warn = Warn, Stop = Rail.Stop,
    }
    function Rail.Ready(slot, ready, warning)
        if warning and slot.warning and View.surface:IsVisible() then
            Warn(slot)
        else
            Rail.Stop(slot)
        end
        if slot.vertical then
            local cfg = slot.timelineCfg
            if cfg then
                Plate(slot, ready)
                Style(slot.timer, cfg.outline, ready and floor(slot.iconSize * .78) or slot.timerSize,
                    cfg.texts and cfg.texts.timer)
            end
            if ready and not slot.timer.raidCustomColor then
                local r,g,b = RGB(slot.alertColor)
                slot.timer:SetTextColor(.5+.5*r,.5+.5*g,.5+.5*b)
            end
            return "!"
        end
        if not slot.styled then
            local waitWidth = ready and slot.classicWaitWidth
            slot.timer:SetWidth(waitWidth or slot.classicTimerWidth)
            return ready and (waitWidth and T("anytime") or "!")
        end
        PaintArt(slot, ready)
        local a = slot.art
        local badge = ready and slot.badgeX
        local timer = slot.timer
        timer:ClearAllPoints()
        timer:SetJustifyH(badge and "CENTER" or "RIGHT")
        timer:SetWidth(badge and a.badgeWidth or a.timerWidth)
        if badge then
            timer:SetPoint("LEFT", slot.rangeHost, "LEFT", badge, a.lift)
            local r,g,b = RGB(slot.alertColor)
            a.badge:SetColorTexture(.19+.81*r,.19+.81*g,.19+.81*b,1)
            if not timer.raidCustomColor then
                if .2126*r + .7152*g + .0722*b > .36 then timer:SetTextColor(.12,.06,.02)
                else timer:SetTextColor(1,1,1) end
            end
        else
            timer:SetPoint("RIGHT", slot.rangeHost, "RIGHT", -timelineInsets.right, a.lift)
        end
        a.badge:SetShown(badge and true or false)
        return badge and slot.badgeText or ""
    end
end


local function StopSlot(slot)
    if slot.barKey then
        Alerts.Reset(slot)
        slot.barKey, slot.barWave, slot.barY = nil, nil, nil
    end
    if slot.warning then Rail.Stop(slot) end
    slot.timelineCfg = nil
    StopEntrance(slot)
    if slot.alertRow then
        Alerts.Reset(slot)
        slot.frame:Hide()
    end
    slot.alertEnd = nil
    if slot.genericCast then
        slot.genericCast = nil
        -- 任一原生写入失败也要继续解绑计时和发光。
        pcall(slot.title.SetText, slot.title, "")
        pcall(slot.icon.SetTexture, slot.icon, nil)
    end
    StopGlow(slot)
    EndBar(slot)
    slot.stalledAt = nil
    if slot.vertical then StopAxisMotion(slot) end
    slot.axisKey, slot.axisEnd, slot.axisRow, slot.urgency, slot.axisDue = nil, nil, nil, nil, nil
    if slot.hasCooldown then
        if slot.ring then slot.ring:ClearDuration() else slot.cooldown:Clear() end
        slot.hasCooldown = nil
    end
end
local function RemoveAlert(row)
    local rows = live.rows.alert
    for i = #rows, 1, -1 do
        if rows[i] == row then table.remove(rows, i); return end
    end
end
-- 姓名和雪球各有自己的原生透明度层。只在显示时借用，离场时立即清空。
function Alerts.FindTarget(tile, item)
    if not (tile and tile.targets and item) then return end
    for _, slot in ipairs(tile.targets) do
        if slot.item and slot.uid == item.uid then return slot end
    end
end
local function ClearGaze(slot)
    RemoveAlert(slot)
    StopEntrance(slot)
    Alerts.Reset(slot)
    slot.entered, slot.item, slot.at, slot.uid, slot.key = nil, nil, nil, nil, nil
    slot.mode, slot.mine, slot.large, slot.arrival = nil, nil, nil, nil
    slot.frame:Hide()
    slot.gaze:Hide()
    slot.gaze:SetAlpha(1)
    pcall(slot.gaze.SetText, slot.gaze, "")
    if slot.gazeMine then
        slot.gazeMine:Hide()
        slot.gazeMine:SetAlpha(1)
        pcall(slot.gazeMine.SetText, slot.gazeMine, "")
    end
end
function Alerts.Acquire(tile, now)
    local pool = tile.targets
    if not pool then pool = {}; tile.targets = pool end
    for _, slot in ipairs(pool) do
        if slot.item and slot.at <= now then ClearGaze(slot) end
        if not slot.item then return slot end
    end
    -- 多留一个临时槽，成功写入新点名后再依据优先级决定是否替换旧行。
    if #pool > Alerts.limit then return end
    local frame = Box(tile.frame, 1, 1)
    local slot = { frame=frame, gaze=Label(frame, 20), span=3, smallText=true }
    slot.gaze:Hide()
    frame:Hide()
    pool[#pool+1] = slot
    return slot
end
function Alerts.ClearTargets(tile)
    for _, slot in ipairs(tile.targets) do
        if slot.item then ClearGaze(slot) end
    end
end
local function ClearSnow(tile)
    local snow = tile.snow
    if not (snow and snow.active) then return end
    RemoveAlert(snow.active)
    Alerts.Reset(snow)
    snow.frame:Hide()
    snow.active = nil
    snow.large.frame:Hide()
    snow.small.frame:Hide()
    snow.large.frame:SetAlpha(1)
    snow.small.frame:SetAlpha(1)
    StopSlot(snow.large)
    StopSlot(snow.small)
end
local function HideTile(tile)
    if not tile then return end
    -- 原生内容无法重放，隐藏时连同通用行一起丢弃。
    if tile == live.tiles.cast and live.rows.cast[1] == genericCast then live.rows.cast[1] = nil end
    if tile.targets then Alerts.ClearTargets(tile) end
    tile.hasTarget = nil
    if tile.snow then ClearSnow(tile) end
    tile.alertAt, tile.countdown, tile.entering = nil, nil, nil
    for _, slot in ipairs(tile.slots) do StopSlot(slot) end
    tile.over = nil
    tile.frame:Hide()
end
local function Tile(layer, kind)
    if not View.surface then
        View.surface = GUI:CreateFrame(_G.UIParent, { allPoints = true, mouse = false })
        View.surface:SetScript("OnHide", Guarded(function() SyncAxisVisibility(false) end))
        View.surface:SetScript("OnShow", Guarded(function() SyncAxisVisibility(true) end))
    end
    if not View.surface:IsShown() then View.surface:Show() end
    local tile = layer.tiles[kind]
    if tile then return tile end
    local design = layer == preview
    local f
    if layer == sample then
        f = GUI:CreateFrame(sample.parent, { mouse = false, hidden = true })
    else
        f = GUI:CreateFrame(View.surface, { mouse = false, hidden = true,
            strata = design and DesignerStrata(View.ghost) or "HIGH", level = design and 286 or 18 })
        f:SetClampedToScreen(true)
    end
    tile = { frame = f, slots = {}, kind = kind }
    layer.tiles[kind] = tile
    if design then
        f.raidKind = kind
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnMouseDown", Guarded(Select))
        f:SetScript("OnDragStart", Guarded(DragStart))
        f:SetScript("OnDragStop", Guarded(DragStop))
        tile.outline = GUI:CreateFrame(f, { mouse = false })
        GUI:CreateBorder(tile.outline, "color.state.warning")
        tile.caption = Label(f, 13, "LEFT")
        tile.caption:SetPoint("BOTTOMLEFT", tile.outline, "TOPLEFT", 2, 3)
        tile.caption:SetText(T(kind))
        tile.caption:SetTextColor(.42, .89, .96)
        tile.empty = Label(f, 14)
        tile.empty:SetPoint("CENTER")
        tile.empty:Hide()
        f:SetScript("OnEnter", Guarded(function() tile.over = true; Highlight(tile) end))
        f:SetScript("OnLeave", Guarded(function() tile.over = nil; Highlight(tile) end))
    end
    return tile
end

local AXIS_SECONDS = 30
local AXIS_GRACE = .5
-- 右端色带的左边界是倒数归零点，右边界是收条时刻。只在绑定变化时布局，
-- 保留原材质与原生填充，用整高分界线标出警戒起点。
local function RangeBand(slot, row)
    local band = slot.band
    if not row.closesAt then
        if band and slot.bandWidth then
            band:Hide()
            slot.bandLine:Hide()
            slot.bandWidth = nil
        end
        return
    end
    local width = min(slot.barWidth, max(1, floor(slot.barWidth * (row.closesAt - row.opensAt) / row.span + .5)))
    if not band then
        band = Texture(slot.rangeHost)
        slot.band = band
        local line = Texture(slot.rangeHost)
        line:SetPoint("TOPLEFT", band, "TOPLEFT")
        line:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT")
        line:SetWidth(1)
        line:SetColorTexture(1, .86, .53, .92)
        slot.bandLine = line
    end
    Rail.Band(slot, band, width)
    if width == slot.bandWidth then return end
    slot.bandWidth = width
    band:SetWidth(width)
    band:Show()
    slot.bandLine:Show()
end
local function Progress(slot, row, frozen, clock)
    if slot.rangeHost then RangeBand(slot, row) end
    local driver = slot.driver
    if not driver then return end
    local span, finish = row.span, row.closesAt or row.at
    if not frozen and finish and span and span > 0 and slot.stalledAt ~= finish then
        if slot.boundAt == finish and (slot.boundSpan == span or row.timeline and not row.startedAt) then return end
        slot.stalledAt = nil
        local duration = slot.duration
        if pcall(duration.SetTimeFromStart, duration, finish - span, span, 1)
            and GUI:BindCastTimer(driver, duration, false) then
            slot.boundAt, slot.boundSpan = finish, span
            if row.timeline and driver.GetValue then slot.checkFillAt = clock + .25 end
            slot.fill:Hide()
            driver:Show()
            return
        end
        if not slot.boundAt and duration.Reset then duration:Reset() end
    end
    EndBar(slot)
    slot.fill:Show()
end

local function SetClockPaused(slot, cd, paused)
    local tracks = slot.ring and slot.ring.durationRingProgresses
    local method = paused and "Pause" or "Resume"
    if tracks and #tracks > 0 then
        for _, track in ipairs(tracks) do
            if track[method] then track[method](track) end
        end
    elseif cd and cd[method] then cd[method](cd) end
end
local function Duration(slot, row, clock, frozen)
    if slot.fill then return Progress(slot, row, frozen, clock) end
    if not (slot.cooldown or slot.ring) then return end
    local cd = slot.cooldown or slot.ring.durationRingProgress
    SetClockPaused(slot, cd, false)
    slot.hasCooldown = true
    if row.instance and cd and cd.SetCooldownFromDurationObject and Unit and Unit.GetAuraDurationObject then
        local duration = Unit.GetAuraDurationObject("player", row.instance)
        if duration and pcall(cd.SetCooldownFromDurationObject, cd, duration) then return end
    end
    if row.at and row.span and row.span > 0 then
        local start = (frozen and Now() - clock or 0) + row.at - row.span
        if slot.ring then slot.ring:SetDurationFromTimes(start, row.span, 1)
        else cd:SetCooldown(start, row.span) end
        if frozen then SetClockPaused(slot, cd, true) end
    else
        if slot.ring then slot.ring:ClearDuration() else cd:Clear() end
        slot.hasCooldown = nil
    end
end
-- 仅在跨过阈值时切换。已有的发光样式和指定数字颜色优先。
local nearGlow = { glowAppearance = { style = "soft", alpha = .55 } }
local function AxisUrgency(slot, left, cueLead)
    -- 提前变红的行不延长发光。第 3 档只变色，避免多技能同时亮起。
    local red = left and left <= 3 + (cueLead or 0)
    local level = left and left <= 5 and (red and 2 or 1) or red and 3 or 0
    if slot.urgency == level then return end
    slot.urgency = level
    if slot.autoGlow then
        if level == 1 or level == 2 then Glow(slot, nearGlow, 1, .71, .28) else StopGlow(slot) end
    end
    if not slot.timer.raidCustomColor then
        if level >= 2 then slot.timer:SetTextColor(1, .27, .22)
        else slot.timer:SetTextColor(1, 1, 1) end
    end
end
-- 只有实战排版成功的时间轴行才带有 receiptSlot。沿用已有数字刷新，
-- 不读取文字、受限值或增加计时器。间隔是两次写数字的间隔，不能当作卡顿归因。
local function AxisClockReceipt(row,state,ms)
    local ctx = HUD.RaidContext
    local c = ctx and ctx.capture
    local axis = c and c.axis and (c.axis[row.key] or row.receiptAxis)
    if axis and ctx.RecordDisplay then
        ctx:RecordDisplay(c,axis.index,5,state,axis.id,row.receiptSlot,ms)
    end
end
local function PaintTime(slot, kind, row, clock)
    if not slot.timer then return end
    local due = row.countdownAt or row.opensAt or row.at
    local left = due and max(0, due - clock)
    local ready = (row.opensAt or row.holdUntil) and left == 0
    -- 有缓冲区按原起点警示。普通倒数最后三秒只点亮警示，继续显示数字。
    local inWindow = row.countdownAt and clock >= row.opensAt or ready
    local warning = inWindow or kind == "timeline" and not (row.opensAt or row.holdUntil) and left and left <= 3
    if slot.vertical then
        local lead = row.countdownAt and max(0, row.opensAt - clock) or left
        AxisUrgency(slot, not ready and lead or nil, row.cueLead)
    end
    if kind == "ring" and row.item.impactDelay and left and left <= row.item.impactDelay + 1e-7 and not slot.impact then
        slot.impact = true
        slot.detail:SetText(T("squallImpact"))
    end
    local decimal = left and (left <= 9 or kind == "timeline" and not slot.vertical)
    -- Subtract only floating-point noise at an exact display boundary.
    local value = left and ceil(left * (decimal and 10 or 1) - 1e-7)
    if slot.value ~= value or slot.decimal ~= decimal or slot.ready ~= ready or slot.warningOn ~= warning then
        if kind == "timeline" and (slot.ready ~= ready or slot.warningOn ~= warning or slot.value == false) then
            slot.waitText = Rail.Ready(slot, ready, warning)
        end
        slot.warningOn = warning
        slot.value, slot.decimal, slot.ready = value, decimal, ready
        local text = row.currentOnly and "!" or ready and slot.waitText
            or value and NumberText(decimal and value / 10 or value, decimal) or ""
        if row.opensAt and slot.band and slot.bandReady ~= inWindow then
            slot.bandReady = inWindow
            if slot.styled then
                local r,g,b = RGB(slot.alertColor)
                slot.band:SetColorTexture(r,g,b,inWindow and .53 or .32)
                slot.bandLine:SetColorTexture(.45+.55*r,.45+.55*g,.45+.55*b,.94)
            else
                slot.band:SetColorTexture(1, .68, .20, inWindow and .36 or .18)
                slot.bandLine:SetColorTexture(1, .86, .53, .92)
            end
        end
        if kind == "cast" and value then text = string.format(T("seconds"), text) end
        slot.timer:SetText(text)
        if row.receiptSlot then
            local gap = clock-row.receiptAt
            if not row.receiptReady and gap > (decimal and row.receiptDecimal and .45 or 1.5) then AxisClockReceipt(row,17,gap*1000) end
            row.receiptReady = ready
            row.receiptAt,row.receiptDecimal = clock,decimal
        end
    end
    -- 只在绑定后借用一次数字刷新。原生条若没有起步，改用公开倒计时绘制本轮。
    if slot.checkFillAt and clock >= slot.checkFillAt then
        slot.checkFillAt = nil
        local ok, current = pcall(slot.driver.GetValue, slot.driver)
        if not ok or (_G.issecretvalue and _G.issecretvalue(current)) or type(current) ~= "number" or current <= 0 then
            slot.stalledAt = slot.boundAt
            if row.receiptSlot then AxisClockReceipt(row,16) end
            EndBar(slot)
            slot.fill:Show()
            if slot.styled then Rail.Edge(slot) end
        end
    end
    if slot.fill and not slot.boundAt then
        local remaining = row.closesAt and max(0, row.closesAt - clock) or left
        local fraction = remaining and row.span and 1 - min(1, remaining / row.span) or 0
        local width = max(.01, floor(slot.barWidth * fraction + .5))
        if width ~= slot.width then slot.width = width; slot.fill:SetWidth(width) end
    end
end
local function TintText(label, spec, r, g, b)
    if not label then return end
    local color = spec and spec.color
    if color then label:SetTextColor(RGB(color))
    elseif r then label:SetTextColor(r, g, b)
    elseif label.raidCustomColor then label:SetTextColor(1, 1, 1) end
    label.raidCustomColor = color
end
local function Accent(slot, kind, cfg, index)
    local r, g, b = RGB(cfg.color)
    -- Preserve the default urgency palette. A custom accent must also be
    -- visible when an encounter has just one forecast.
    if kind == "timeline" and cfg.color == "#67ddec" then
        if index == 1 then r, g, b = .97, .72, .39
        elseif index > 2 then r, g, b = .71, .59, .90 end
    end
    if slot.edge then
        local alpha
        r, g, b, alpha = AuraTint(cfg, slot.dispel, slot.recipe)
        IconBorder(slot, r, g, b, alpha)
    elseif slot.recipe and not (GUI.IsIconBorderMaterial and GUI:IsIconBorderMaterial(slot.border)) then
        local c = slot.recipe.borderColor
        IconBorder(slot, c[1], c[2], c[3], c[4])
    elseif slot.icon and (slot.recipe or slot.rim or slot.lines) then
        IconBorder(slot, 1, 1, 1)
    end
    if slot.vertical then
        local style = cfg.glowAppearance and cfg.glowAppearance.style or cfg.glow
        slot.autoGlow = not style or style == "none"
        slot.urgency = nil
    end
    if not slot.autoGlow then Glow(slot, cfg, r, g, b) end
    if slot.fill then
        -- 首领时间轴的透明度已由组件控制。原生计时和暂停预览使用同一填充色。
        local alpha = slot.styled and 0 or kind == "timeline" and 1 or (cfg.bold and .82 or .56)
        if slot.material then slot.fill:SetVertexColor(r, g, b, alpha)
        else slot.fill:SetColorTexture(r, g, b, alpha) end
        if slot.driver then slot.driver:SetStatusBarColor(r, g, b, alpha) end
    end
    if slot.ring then
        local tint = slot.tint or {}
        slot.tint = tint
        local alpha = cfg.color == "#ff3333" and .765 or 1
        tint[1], tint[2], tint[3], tint[4] = r, g, b, cfg.bold and alpha or alpha * .77
        if slot.ring.PreviewDurationFillColor then slot.ring:PreviewDurationFillColor(tint)
        else slot.ring:SetDurationFillColor(tint) end
    end
    local texts = cfg.texts
    if slot.enrage then
        TintText(slot.title, nil, 1, .2, .2)
    elseif kind == "timeline" then
        TintText(slot.title, texts and texts.title, 1, 1, 1)
    else
        TintText(slot.title, texts and texts.title, kind == "alert" and r or nil, g, b)
    end
    if slot.styled and cfg.color == "#67ddec" then
        r, g, b = 1, index == 1 and .84 or 1, index == 1 and .56 or 1
    end
    TintText(slot.timer, texts and texts.timer, kind == "timeline" and not slot.vertical and r or nil, g, b)
    TintText(slot.detail, texts and texts.detail)
    TintText(slot.count, texts and texts.count)
end
local typeColors = {
    aoe = "ff756c", tankBuster = "ffb657", tankSwap = "ffb657", interrupt = "ffdb66",
    Poison = "73df59", Disease = "e7a856", Curse = "c48dff", Magic = "63bcff", Bleed = "ff756c",
}
local function BarHeight(cfg, height)
    return max(height, TextSize(cfg, "title", 0) + 4, TextSize(cfg, "timer", 0) + 4)
end
function Rail.Height(cfg)
    if cfg.barStyle == "split" then
        return max(TextSize(cfg, "title", 14), TextSize(cfg, "timer", 13)) + 10 + (cfg.stripHeight or 7)
    end
    return BarHeight(cfg, cfg.rowHeight or 24)
end

-- 轴的位置只由布局决定。编辑器、全局移动框与实战共用同一套尺寸。
-- 小样按本张卡片的技能总数留位，不看这一帧有多少技能入轴、排队或到期。
function Rail.AxisSize(cfg, sampleCount)
    local size, width = cfg.axisSize or 32, cfg.axisWidth or 148
    local step = BarHeight(cfg, size) + (cfg.rowGap or 6)
    local lanes = sampleCount and min(sampleCount, capacity.timeline) or capacity.timeline
    local length = max(sampleCount and 86 or cfg.axisLength or 240, (lanes - 1) * step)
    local head = step * (sampleCount and min(2, sampleCount) or 2) + 8
    return size, width, step, length, head
end

-- 全局编辑只量占位范围，不创建演示技能、订阅战斗事件或启动倒计时。
function View:GetLayoutPreviewSize(kind, cfg)
    local w, h
    if kind == "aura" then
        local size, height, cols, gap = AuraSize(cfg)
        w, h = cols * (size + gap) - gap, height
    elseif kind == "ring" then
        w, h = cfg.diameter + 7, cfg.diameter + 7
    elseif kind == "cast" then
        h = BarHeight(cfg, cfg.rowHeight)
        w = cfg.barWidth + (cfg.detail and h + cfg.iconGap or 0)
    elseif kind == "timeline" then
        if cfg.mode == "axis" then
            local size, width, _, length, head = Rail.AxisSize(cfg)
            w, h = width + size + 8, length + size + head
        else
            local line = Rail.Height(cfg)
            w, h = cfg.barWidth + line + cfg.iconGap, capacity.timeline * (line + cfg.rowGap) - cfg.rowGap
        end
    else
        local font = TextSize(cfg, "title", cfg.bold and 32 or 28)
        w, h = cfg.iconSize + font * 6, max(font + 8, cfg.iconSize + 2)
    end
    return (w + 4) * cfg.size / 100, (h + 4) * cfg.size / 100
end

local function ConfigureComponent(slot, kind, cfg, small)
    if kind == "aura" then
        local w, h = AuraSize(cfg)
        local size = cfg.iconSize or 45
        slot.iconSize = size
        slot.frame:SetSize(w, h)
    elseif kind == "alert" then
        local title = slot.title.raidTextStyle.size
        local size = cfg.iconSize or 37
        if small then size = min(size, title + 4) end
        slot.iconSize = size
        slot.frame:SetHeight(max(title + 8, size + 2))
    elseif kind == "cast" then
        local h, w = BarHeight(cfg, cfg.rowHeight or 25), cfg.barWidth or 234
        local timerWidth = max(55, TextSize(cfg, "timer", 0) * 5)
        slot.timer:SetWidth(timerWidth)
        w = max(w, timerWidth + 16 + TextSize(cfg, "title", 14) * 5)
        slot.frame:SetSize(w + (cfg.detail and h + (cfg.iconGap or 4) or 0), h)
        slot.iconSize = h
        slot.bar:SetSize(w, h)
        slot.barWidth, slot.width = w - 2, nil
    elseif kind == "ring" then
        local size, thickness = cfg.diameter or 120, cfg.thickness or 8
        local offset = cfg.detail and TextSize(cfg, "detail", 14) / 2 or 0
        if size ~= slot.diameter or thickness ~= slot.thickness or slot.timerOffset ~= offset then
            slot.diameter, slot.thickness, slot.timerOffset = size, thickness, offset
            slot.frame:SetSize(size + 7, size + 7)
            if slot.ring and slot.ring.SetDurationRingSize then
                slot.ring:SetDurationRingSize(size, "none", thickness, size)
            end
            slot.timer:ClearAllPoints()
            slot.timer:SetPoint("CENTER", slot.frame, "CENTER", 0, offset)
        end
    end
end
local function SmallSize(cfg, plainTarget)
    local size = min(20, max(8, floor(TextSize(cfg, "title", cfg.bold and 32 or 28) * .8)))
    -- 同为小字，普通点名略小，突出本人时保留完整小字号。
    return plainTarget and max(8, floor(size * 5 / 6 + .5)) or size
end
-- 提前预报共用现有时钟，普通文字只在到期时唤醒。
local function AlertTime(slot, clock)
    if not slot.alertEnd then return end
    local tenths = ceil((slot.alertEnd - clock) * 10 - 1e-7)
    if slot.tenths == tenths then return end
    slot.tenths = tenths
    slot.digits:SetText(tenths > 0 and NumberText(tenths / 10, true) or "")
end

function Alerts.PointIconID(icon)
    if not (_G.issecretvalue and _G.issecretvalue(icon)) and type(icon) == "number" and icon > 0 then return icon end
end

function Alerts.LayoutPointIcons(slot, icon, font)
    local left, right = slot.pointLeft, slot.pointRight
    if not icon then
        left:Hide()
        right:Hide()
        slot.pointIcon, slot.pointFont, slot.pointWidth = nil, nil, nil
        return 0
    end
    if slot.pointIcon == icon and slot.pointFont == font then return slot.pointWidth end
    local size = floor(font * .9 + .5)
    if not left then
        left, right = Icon(slot.frame, size), Icon(slot.frame, size)
        slot.pointLeft, slot.pointRight = left, right
    end
    local gap, lift = max(4, floor(font * .24 + .5)), max(1, floor(font * .08 + .5))
    left:ClearAllPoints()
    right:ClearAllPoints()
    left:SetPoint("RIGHT", slot.title, "LEFT", -gap, lift)
    right:SetPoint("LEFT", slot.title, "RIGHT", gap, lift)
    left:SetSize(size, size)
    right:SetSize(size, size)
    left:SetTexture(icon)
    right:SetTexture(icon)
    left:Show()
    right:Show()
    slot.pointIcon, slot.pointFont, slot.pointWidth = icon, font, 2 * (size + gap)
    return slot.pointWidth
end

local function AlertLine(slot, row, cfg, clock)
    local title, icon = slot.title, slot.iconHost
    local font = title.raidTextStyle.size
    local extra = 0
    slot.alertEnd = row.countdown and row.at or nil
    local pointIcon = row.targetMode and Alerts.PointIconID(row.icon) or nil
    local pointWidth = (pointIcon or slot.pointIcon) and Alerts.LayoutPointIcons(slot, pointIcon, font) or 0
    -- 只量公开的示例或本人提示。受限姓名另由原生文字控件显示。
    if row.targetMode then
        if slot.digits then slot.digits:Hide() end
        title:ClearAllPoints()
        title:SetPoint("CENTER", slot.frame, "CENTER")
        slot.frame:SetSize(max(150, title:GetStringWidth() + pointWidth + 8), font + 8)
        return
    end
    -- 图文独立锚定。即使图标位移不可用，两侧也要留够放大空间。
    local width = title:GetStringWidth()
    local reserve = cfg.entrance == "pop" and ceil(width * (ALERT_PEAK - 1) / 2) + 4 or 0
    local gap = max(10, reserve + ceil(slot.iconWidth * (ICON_PEAK - 1) / 2))
    local digitGap = max(8, reserve)
    if slot.alertEnd then
        if not slot.digits then
            slot.digits = Label(slot.frame, font, "LEFT")
        end
        local digits, spec = slot.digits, cfg.texts and cfg.texts.title
        Style(digits, cfg.outline, font, spec, font)
        TintText(digits, spec, RGB(cfg.color))
        -- 固定数字列，跨过整秒时不移动标题或图标。
        local digitWidth = TextWidth(digits, row.span >= 10 and "88.8" or "8.8")
        if digitWidth == 0 then digitWidth = ceil(font * (row.span >= 10 and 2.6 or 2)) end
        digits:SetWidth(digitWidth)
        extra = digitWidth + digitGap
        digits:Show()
        AlertTime(slot, clock)
    elseif slot.digits then slot.digits:Hide() end
    -- 字形的视觉中心比行框略高。图标相对字形补偿，整行仍以原锚点居中。
    local lift = floor(font * .11 + .5)
    local left = slot.iconWidth + gap
    local x, y = (left - extra) / 2, -floor(lift / 2)
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", slot.frame, "CENTER", x - width / 2 - gap, y + lift)
    title:ClearAllPoints()
    title:SetPoint("CENTER", slot.frame, "CENTER", x, y)
    if slot.alertEnd then
        slot.digits:ClearAllPoints()
        slot.digits:SetPoint("LEFT", slot.frame, "CENTER", x + width / 2 + digitGap, y)
    end
    slot.frame:SetWidth(max(150, width + left + extra + 18))
end
local function SoulRing(item)
    return item.boss == 3346 and item.key == "soul" and item.source == "aura"
end
local function RingInstruction(item)
    if item.boss == 3343 and (item.key == "windPrep" or item.key == "wind")
        or item.boss == 3341 and item.key == "starfall" then
        return item.cue or item.text or T(item.key)
    end
end
-- 口令跟随同一个倒计时，独立于技能名开关，不占用大字提醒槽。
local function BindSoulHint(slot, cfg, show)
    if not show then
        if slot.soulHint then slot.soulHint:Hide() end
        return
    end
    if not slot.soulHint then
        slot.soulHint = Label(slot.frame, 28)
        slot.soulHint:SetPoint("TOP", slot.frame, "BOTTOM", 0, -3)
        slot.soulHint:SetText(T("dropSoul"))
    end
    Style(slot.soulHint, cfg.outline, cfg.bold and 28 or 24)
    TintText(slot.soulHint, nil, RGB(cfg.color))
    slot.soulHint:Show()
end
-- 受限姓名及设置页标题使用原生行高，格式串只包含公开内容。
function Alerts.TargetCaption(icon, text)
    if not Alerts.PointIconID(icon) then return text end
    local texture = ("|T%d:0:0:0:1|t"):format(icon)
    return texture .. " " .. text .. " " .. texture
end
local function Bind(slot, kind, row, cfg, index, clock, frozen, compact)
    local texts = cfg.texts
    local small = row.smallText or compact
    Style(slot.title, cfg.outline, kind == "alert" and (cfg.bold and 32 or 28) or nil,
        texts and texts.title, kind == "timeline" and row.titleCap or small and SmallSize(cfg, row.targetMode == "all"),
        kind == "alert" and cfg.entrance == "pop" or nil)
    ConfigureComponent(slot, kind, cfg, small)
    if slot.icon then
        if row ~= genericCast then slot.icon:SetTexture(row.icon or 134400) end
        local show = not row.targetMode and (kind ~= "cast" or cfg.detail)
        slot.icon:SetShown(show)
        SkinIcon(slot, cfg, slot.iconSize, show)
    end
    slot.dispel, slot.noGlow, slot.enrage = row.dispel or row.item and row.item.dispel, frozen or row.targetMode ~= nil, row.enrage
    Accent(slot, kind, cfg, index)
    local fontSize = slot.vertical and slot.timerSize
        or kind == "ring" and min(40, max(16, floor((slot.diameter - 2 * slot.thickness) * .35)))
        or kind == "aura" and min(22, max(11, floor((cfg.iconSize or 45) * .39)))
    Style(slot.timer, cfg.outline, fontSize or nil, texts and texts.timer,
        kind == "timeline" and not slot.vertical and slot.timerFontCap or nil)
    Style(slot.count, cfg.outline, nil, texts and texts.count)
    Style(slot.detail, cfg.outline, nil, texts and texts.detail)
    if slot.title and row ~= genericCast then
        local title = kind == "alert" and row.text or row.name
        if kind == "timeline" then title = row.displayTitle end
        slot.title:SetText(title)
        if slot.genericCast then slot.genericCast = nil end
        if kind == "alert" then AlertLine(slot, row, cfg, clock) end
    end
    if slot.detail then
        local caption = row.name
        if kind == "ring" then
            slot.impact = nil
            BindSoulHint(slot, cfg, row.soulHint)
            if not row.provisional then caption = RingInstruction(row.item) or caption end
        end
        slot.detail:SetText(caption)
        slot.detail:SetShown((cfg.detail or row.tank == true) and not small)
    end
    if slot.count then slot.count:SetText(row.count and row.count > 1 and row.count or "") end
    slot.value, slot.decimal = false, false
    Duration(slot, row, clock, frozen)
    if slot.styled then Rail.Edge(slot) end
    PaintTime(slot, kind, row, clock)
end

local function AlertPoint(frame)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER")
end
-- 雪球两种原生透明度共用一行。已有正式大字时，两个分支都按下行尺寸排版。
local function BindSnow(tile, row, cfg, clock, stacked)
    local snow = tile.snow
    if not snow then
        local parent = Box(tile.frame, 1, 1)
        snow = {frame=parent, large=BuildSlot(parent, "alert"), small=BuildSlot(parent, "alert")}
        tile.snow = snow
        snow.large.frame:Hide()
    end
    snow.active = row
    -- 两层都不启动发光，避免为透明的一层保留动画。确认后沿用玩家选择的字号。
    Bind(snow.large, "alert", row, cfg, 1, clock, true, stacked)
    Bind(snow.small, "alert", row.snowHint, cfg, 1, clock, true)
    AlertPoint(snow.large.frame)
    AlertPoint(snow.small.frame)
    snow.small.frame:Show()
    return max(snow.large.frame:GetWidth(), snow.small.frame:GetWidth()),
        max(snow.large.frame:GetHeight(), snow.small.frame:GetHeight())
end

local function Visible(layer, team)
    if layer == sample then return sample.parent and sample.parent:IsVisible() end
    if layer == preview then return View.edit or View.ghost end
    return View.ctx and View.ctx.boss and (not View.ctx.dead or team and View.ctx.watchRaid)
        and not (View.edit or View.ghost)
end

-- 状态只在施法开始、公开判定变化和撤销时提交。受限判定不读回、不比较。
local function TargetReceipt(kind, state, seconds)
    local ctx = HUD.RaidContext
    if ctx and ctx.capture and ctx.RecordTargetIcon then
        pcall(ctx.RecordTargetIcon, ctx, targetIcon.item.targetOwner or targetIcon.item, kind, state, seconds)
        View:HostFeedback(targetIcon.item.targetOwner or targetIcon.item,7,0,targetIcon.frame,kind == 9 and 6 or nil)
    end
end
local function ClearTargetIcon(completedAt, reason)
    if not targetIcon.item then return end
    TargetReceipt(9, reason or (completedAt and 5 or 6))
    if completedAt and targetIcon.item.kind == "aura" and not (targetIcon.item.targetOwner and targetIcon.state == 3) then
        -- 自然到期、正常停条和成功都可能领先光环一帧。仅免去重复入场，不延长显示。
        targetIcon.finished, targetIcon.handoff = targetIcon.item, completedAt + .15
    end
    targetIcon.item, targetIcon.at, targetIcon.unit, targetIcon.bar, targetIcon.token = nil, nil, nil, nil, nil
    targetIcon.state = nil
    View.targetIcon = nil
    targetIcon.frame:Hide()
end

local function PlaceTargetIcon()
    local cfg, tile = live.config.layout.aura, live.tiles.aura
    local f = targetIcon.frame
    local lane = targetIcon.item.targetOwner and View.native.hyjalExternal or View.native.external
    if targetIcon.item.targetOwner and not (lane and lane.shown) then lane = View.native.shared end
    if live.rows.aura[1] and tile and tile.frame:IsShown() then
        f:SetScale(cfg.size / 100)
        f:ClearAllPoints()
        f:SetPoint("RIGHT", tile.frame, "LEFT", -(cfg.iconGap or 10), 0)
    elseif (targetIcon.item.personal or targetIcon.item.targetOwner) and lane and lane.shown then
        -- 已有的同类减益可能占着首格。只锚定普通父框，不查询原生按钮。
        f:SetScale(cfg.size / 100)
        f:ClearAllPoints()
        f:SetPoint("TOPRIGHT", lane.parent, "TOPLEFT", -(cfg.iconGap or 10), 0)
    else
        Place(targetIcon, cfg)
    end
end
local function Moving(kind)
    return View.animate and (not View.solo or View.selected == kind)
end
local function Editing(kind)
    return View.interactive and View.selected == kind
end
-- 竖轴和条形各自复用槽位。图标、数字、名称随同一框体移动，避免锚到
-- 进度条像素边缘。倒放从位移处走回锚点，到期后也不会弹回起点。
local function AxisSlot(parent)
    -- 位移由承载框统一负责，图标、文字和发光共用同一坐标系。
    local carrier = Box(parent, 1, 1)
    local f = Box(carrier, 1, 1)
    f:SetPoint("CENTER")
    local icon = Icon(f, 32)
    if GUI.ApplyTexturePixelPolicy then GUI:ApplyTexturePixelPolicy(icon) end
    local slot = { frame = f, carrier = carrier, vertical = true, icon = icon, timer = Label(f, 15), title = Label(f, 14) }
    slot.timer:SetPoint("CENTER", icon, "CENTER")
    if carrier.CreateAnimationGroup then
        slot.motion = carrier:CreateAnimationGroup()
        slot.move = slot.motion:CreateAnimation("Translation")
        slot.move:SetSmoothing("NONE")
    end
    return slot
end

-- 按机制保留动画宿主。近端到期、换序或排队项入轴不应重绑其他图标。
local function MatchAxisSlots(tile, rows, count)
    local slots = tile.slots
    for i = 1, count do
        if not slots[i] then slots[i] = AxisSlot(tile.frame) end
        if slots[i].axisKey ~= rows[i].key then
            for j = 1, #slots do
                if slots[j].axisKey == rows[i].key then
                    slots[i], slots[j] = slots[j], slots[i]
                    break
                end
            end
        end
    end
end
function Rail.FitName(measure, prefix, name, space)
    local fitted, width
    for nextByte in name:gmatch("[\1-\127\194-\244][\128-\191]*()") do
        local candidate = name:sub(1, nextByte - 1) .. "…"
        local measured = TextWidth(measure, prefix .. candidate)
        if measured > space then break end
        fitted, width = candidate, measured
    end
    return fitted, width
end

function Rail.CompactTitle(measure, cfg, text, width, space, minSize)
    local spec = cfg.texts and cfg.texts.title
    local size = measure.raidTextStyle.size
    local cap = max(minSize, min(size - 1, floor(size * (space - 4) / (width - 4))))
    Style(measure, cfg.outline, nil, spec, cap)
    local fitted = TextWidth(measure, text)
    while fitted > space and cap > minSize do
        cap = cap - 1
        Style(measure, cfg.outline, nil, spec, cap)
        fitted = TextWidth(measure, text)
    end
    Style(measure, cfg.outline, nil, spec)
    if fitted <= space then return fitted, cap end
end

local function ShortTimelineName(name)
    return select(2, name:gsub("[\1-\127\194-\244]", "")) <= 4
end

-- 先量裸文字，最后再加颜色指令。四字短名优先完整显示。
local function TimelineTitle(row, cfg, measure, space)
    local meta, title = row.item or row, row.name
    row.enrage = meta.category == "enrage"
    if row.enrage then
        title = T("enrage")
        return title, TextWidth(measure, title)
    end
    if row.possible then title = string.format(T("possible"), title) end
    local name = title
    local wave = cfg.showWave ~= false and row.occurrence
    if wave then title = name .. " (" .. wave .. ")" end
    local category = cfg.showType ~= false and meta.category ~= "timeline" and meta.categoryName
    local prefix = category and category .. " " or ""
    local width = TextWidth(measure, prefix .. title)
    if space and width > space and wave then
        title = name
        width = TextWidth(measure, prefix .. title)
    end
    local cap
    if space and width > space and ShortTimelineName(row.name) then
        local fitted
        if category then
            fitted, cap = Rail.CompactTitle(measure, cfg, prefix .. name, width, space,
                max(timelineMinFont, floor(measure.raidTextStyle.size * .85)))
            if not fitted then
                category, prefix = nil, ""
                width = TextWidth(measure, name)
            end
        end
        if not fitted and width > space then
            fitted, cap = Rail.CompactTitle(measure, cfg, name, width, space, timelineMinFont)
        end
        title, width = name, fitted or width
    elseif space and width > space then
        local fitted, fittedWidth = Rail.FitName(measure, prefix, name, space)
        if fitted then
            title, width = fitted, fittedWidth
        elseif category then
            -- 连类型和技能名的第一个字也放不下时，留出完整的名称列。
            category = nil
            width = TextWidth(measure, name)
            if width > space then
                fitted, fittedWidth = Rail.FitName(measure, "", name, space)
                if fitted then title, width = fitted, fittedWidth end
            end
        end
    end
    if category then
        local color = typeColors[meta.dispel] or typeColors[meta.category] or "82dcf7"
        title = "|cff" .. color .. category .. "|r " .. title
    end
    return title, width, cap
end
-- 按技能及波次保留已有的原生进度。先补足空槽，再交换，避免插队占用仍在场的槽。
function Rail.MatchBars(tile, rows, count)
    local slots = tile.slots
    for i = #slots + 1, count do slots[i] = BuildSlot(tile.frame, "timeline") end
    for i = 1, count do
        local row = rows[i]
        for j = 1, #slots do
            local slot = slots[j]
            if slot.barKey == row.key and slot.barWave == row.occurrence then
                slots[i], slots[j] = slot, slots[i]
                break
            end
        end
    end
    for i = 1, count do
        local slot, row = slots[i], rows[i]
        if slot.barKey ~= row.key or slot.barWave ~= row.occurrence then
            if slot.barKey then StopSlot(slot) end
            slot.barKey, slot.barWave = row.key, row.occurrence
        end
    end
end
local function PrepareTimeline(tile, cfg, rows, count, inline, clock, incremental)
    local vertical = cfg.mode == "axis" and count > 0
    if (tile.vertical == true) ~= vertical then
        for _, slot in ipairs(tile.slots) do
            StopSlot(slot)
            slot.frame:Hide()
        end
        tile.slots, tile.spareSlots = tile.spareSlots or {}, tile.slots
    end
    tile.vertical = vertical
    tile.enterAt, tile.axisCount = nil, nil
    if not vertical and tile.divider then tile.divider:Hide() end
    if vertical then
        local active = 0
        while active < count do
            local row = rows[active + 1]
            local left = (row.opensAt or row.at or clock) - clock
            if left > AXIS_SECONDS + AXIS_GRACE then break end
            -- 新波次只超出几百毫秒时直接停在轴顶。已排队的同一波仍按原时刻入轴。
            if left > AXIS_SECONDS then
                local waiting = false
                for _, slot in ipairs(tile.slots) do
                    if slot.queued and slot.axisKey == row.key and slot.wave == row.occurrence
                        and slot.axisDue and slot.axisDue > clock then waiting = true; break end
                end
                if waiting then break end
            end
            active = active + 1
        end
        -- 主轴只给未来 30 秒。第五个近端事件等待空位，不能冒充远期项。
        local nextRow = rows[active + 1]
        local nextAt = nextRow and (nextRow.opensAt or nextRow.at)
        if nextAt and nextAt > clock + AXIS_SECONDS then
            tile.enterAt = nextAt - AXIS_SECONDS
            count = min(#rows, active + 2)
        else
            count = active
        end
        tile.activeCount, tile.axisCount = active, count
        MatchAxisSlots(tile, rows, count)
    end
    if not tile.measure then tile.measure = Label(tile.frame, 14); tile.measure:Hide() end
    local styled = not vertical and (cfg.barStyle == "full" or cfg.barStyle == "split")
    local width = cfg.barWidth or 184
    local padding = timelineInsets.left + timelineInsets.right + timelineInsets.gap
    if not vertical then
        local texts = cfg.texts
        Style(tile.measure, cfg.outline, nil, texts and texts.title, timelineMinFont)
        local titleReserve = 34 - padding
        local wide, ranged = false, false
        for i = 1, count do
            local row = rows[i]
            if (row.countdownAt or row.opensAt or row.at or clock) - clock > 99.9 then wide = true end
            if row.opensAt or row.holdUntil then ranged = true end
            if ShortTimelineName(row.name) then
                local name = row.possible and string.format(T("possible"), row.name) or row.name
                titleReserve = max(titleReserve, TextWidth(tile.measure, name))
            end
        end
        -- 给完整短名保留实际字宽，倒数只在剩余空间不足时缩小。
        local timerSpec = texts and texts.timer
        Style(tile.measure, cfg.outline, 13, timerSpec)
        local size = tile.measure.raidTextStyle.size
        local digits = wide and "888.8" or "88.8"
        local limit = max(timelineMinFont, width - padding - titleReserve)
        local measured = TextWidth(tile.measure, digits)
        tile.timerFontCap = nil
        if measured > limit then
            size = max(timelineMinFont, floor(size * (limit - 4) / (measured - 4)))
            Style(tile.measure, cfg.outline, 13, timerSpec, size)
            measured = TextWidth(tile.measure, digits)
            while measured > limit and size > timelineMinFont do
                size = size - 1
                Style(tile.measure, cfg.outline, 13, timerSpec, size)
                measured = TextWidth(tile.measure, digits)
            end
            tile.timerFontCap = size
        end
        tile.timerWidth = min(width - padding, measured > 0 and measured or size * 2.7)
        if styled then
            tile.badgeText = "! " .. T("anytime")
            tile.badgeWidth = max(size * 5, TextWidth(tile.measure, tile.badgeText)) + 10
        elseif ranged then
            local waiting = TextWidth(tile.measure, T("anytime"))
            tile.classicWaitWidth = max(tile.timerWidth, waiting > 0 and waiting or size * 4.5)
        end
    end
    Style(tile.measure, cfg.outline, nil, cfg.texts and cfg.texts.title)
    -- 横条宽度由设置决定，倒数单独留位，数字刷新不重新量字。
    tile.titlePadding = padding
    local space = not vertical and width - tile.timerWidth - padding
    for i = 1, count do
        local row = rows[i]
        local slot = vertical and tile.slots[i]
        if not (incremental and slot and slot.axisRow == row and row.measured) then
            row.displayTitle, row.measured, row.titleCap = TimelineTitle(row, cfg, tile.measure, space)
        end
    end
    local gap = cfg.rowGap or 6
    if tile.rail then tile.rail:SetShown(vertical) end
    if not vertical then
        Rail.MatchBars(tile, rows, count)
        tile.barWidth = width
        tile.rowHeight, tile.iconGap = Rail.Height(cfg), cfg.iconGap or 4
        tile.step = tile.rowHeight + gap
        if not styled and tile.textureKey ~= cfg.fillTexture and GUI.CompileStatusBarStyle then
            tile.material = GUI:CompileStatusBarStyle(cfg, tile.material)
            tile.textureKey = cfg.fillTexture
        end
        return count
    end
    local size, width, step, length, head = Rail.AxisSize(cfg, inline and #rows)
    tile.step, tile.rowHeight, tile.nameWidth = step, size, width
    tile.length, tile.head = length, head
    tile.left = cfg.axisSide == "left"
    if inline then
        -- 小样左右居中，只借用文字侧的空白，避免长标题让整张卡片重新缩放。
        local w, h = width + size + 12, length + size + head + 4
        tile.axisScale = max(.05, min(cfg.size / 100, (sample.width-8) / w, (sample.height-4) / h))
        tile.nameLimit = width + max(0, ((sample.width-8) / tile.axisScale - w) * .5)
    end
    if not tile.rail then
        tile.rail = Texture(tile.frame, "BACKGROUND")
        tile.rail:SetColorTexture(.74, .84, .94, .75)
        tile.divider = Texture(tile.frame, "BACKGROUND")
        tile.divider:SetColorTexture(.74, .84, .94, .42)
    end
    local rail = tile.rail
    local x, y = size / 2 + (tile.left and width + 8 or 0), -size / 2 - tile.head
    if tile.railX ~= x or tile.railY ~= y or tile.railWidth ~= width
        or tile.railLength ~= length or tile.railGap ~= gap then
        rail:ClearAllPoints()
        rail:SetPoint("TOP", tile.frame, "TOPLEFT", x, y)
        rail:SetSize(1, tile.length)
        tile.divider:ClearAllPoints()
        tile.divider:SetPoint("TOPLEFT", tile.frame, "TOPLEFT", 0, -tile.head + (gap + 8) / 2)
        tile.divider:SetSize(width + size + 8, 1)
        tile.railX, tile.railY, tile.railWidth = x, y, width
        tile.railLength, tile.railGap = length, gap
    end
    tile.divider:SetShown(count > tile.activeCount)
    return count
end
local function ConfigureRow(tile, slot, cfg, row)
    local height, width = tile.rowHeight, tile.barWidth
    slot.iconSize = height
    slot.timelineCfg = cfg
    if not slot.warning then Rail.PrepareWarning(slot) end
    local color = cfg.alertColor or "#ffac3e"
    if slot.alertColor ~= color then slot.alertColor, slot.bandReady = color, nil end
    if slot.vertical then
        -- 行按图标侧锚在轴上，长技能名仅向外延伸，不能反推整个分组的宽度。
        local width = max(tile.nameWidth, row.measured)
        if tile.nameLimit then width = min(width, tile.nameLimit) end
        slot.captionWidth, slot.columnWidth, slot.captionLeft = row.measured, width, tile.left
        local side, other = tile.left and "RIGHT" or "LEFT", tile.left and "LEFT" or "RIGHT"
        slot.frame:SetSize(width + height + 8, height)
        slot.carrier:SetSize(width + height + 8, height)
        slot.icon:ClearAllPoints()
        slot.icon:SetPoint(side, slot.frame, side)
        slot.title:ClearAllPoints()
        slot.title:SetPoint(side, slot.icon, other, tile.left and -8 or 8, 0)
        slot.title:SetJustifyH(side)
        slot.title:SetWidth(width)
        slot.timerSize = min(cfg.bold and 19 or 16, floor(height * .49))
        Rail.Icon(slot, tile, cfg)
        return
    end
    slot.frame:SetSize(width + height + tile.iconGap, height)
    slot.bar:SetSize(width, height)
    slot.timer:SetWidth(tile.timerWidth)
    slot.timerFontCap = tile.timerFontCap
    slot.barWidth, slot.width = width - 2, nil
    Rail.Style(slot, tile, cfg)
    Rail.Icon(slot, tile, cfg)
    if slot.styled then
        slot.badgeX, slot.badgeText = nil, tile.badgeText
        if width >= 208 and row.measured > 0 and (row.opensAt or row.holdUntil) then
            local limit = width - 7
            if cfg.barStyle == "full" and row.closesAt then
                limit = limit - slot.barWidth * (row.closesAt - row.opensAt) / row.span
            end
            if row.measured + 14 + tile.badgeWidth <= limit then
                slot.badgeX = cfg.barStyle == "full" and row.measured + 14 or limit - tile.badgeWidth
            end
        end
        return
    end
    slot.classicTimerWidth = tile.timerWidth
    slot.classicWaitWidth = (row.opensAt or row.holdUntil) and row.measured + tile.classicWaitWidth + tile.titlePadding <= width
        and tile.classicWaitWidth or nil
    local mat = tile.material
    if mat and slot.material ~= mat.texture then
        slot.material = mat.texture
        slot.fill:SetTexture(mat.texture)
        slot.fill:SetTexCoord(mat.textureU0, mat.textureU1, mat.textureV0, mat.textureV1)
        if slot.driver then
            slot.driver:SetStatusBarTexture(mat.texture)
            slot.driver:GetStatusBarTexture():SetTexCoord(mat.textureU0, mat.textureU1, mat.textureV0, mat.textureV1)
        end
    end
end

local function AxisPosition(slot, clock)
    local y = slot.base or 0
    if slot.axisEnd then y = y + max(0, slot.axisEnd - clock) * slot.speed end
    if slot.settleAt and clock < slot.settleAt then
        y = y + slot.shift * (slot.settleAt - clock) / slot.settleDuration
    end
    return y
end

-- 过渡的起点也要避让，不能先占住邻居仍在使用的位置。
-- 同向且不先结束的相邻位移可以一起保留，其余只用空余间距。复用槽位，不分配逐帧表。
local function LimitAxisShifts(slots, count, step)
    for i = count - 1, 1, -1 do
        local s, upper = slots[i], slots[i+1]
        if s.offset > 0 then
            local shared = upper.transition >= s.transition and max(0, upper.offset) or 0
            s.offset = min(s.offset, max(0, upper.goal - s.goal - step + shared))
        end
    end
    for i = 2, count do
        local s, lower = slots[i], slots[i-1]
        if s.offset < 0 then
            local shared = lower.transition >= s.transition and lower.offset or max(0, lower.offset)
            s.offset = max(s.offset, min(0, lower.goal + step - s.goal + shared))
        end
    end
end

-- 同一承载框倒放一组连续位移。先走完校正量和这段时间的正常行程，
-- 再匀速走到锚点，避免子框短动画结束时打断仍在移动的整行。
local function PlayAxisMotion(slot, clock)
    local remaining = slot.axisEnd and slot.axisEnd - clock or 0
    local distance = slot.goal - slot.base
    local delta, duration = slot.offset, slot.transition
    if math.abs(delta) > .0001 and duration > 0 then
        slot.shift, slot.settleDuration, slot.settleAt = delta, duration, clock + duration
        if slot.move.SetOrder and remaining <= duration then
            -- 队列内重排、停在轴顶或即将到期时，只需一段。
            distance, remaining = distance + delta, duration
        else
            if not slot.settle then
                -- 不支持分段位移的宿主保留原来的独立短过渡。
                local host = slot.move.SetOrder and slot.carrier or slot.frame
                slot.settle = host:CreateAnimationGroup()
                slot.nudge = slot.settle:CreateAnimation("Translation")
                slot.nudge:SetSmoothing("NONE")
                if slot.move.SetOrder then
                    slot.glide = slot.settle:CreateAnimation("Translation")
                    slot.glide:SetSmoothing("NONE")
                    slot.glide:SetOrder(1)
                    slot.nudge:SetOrder(2)
                end
            end
            if slot.glide then
                local travel = slot.speed * duration
                slot.glide:SetOffset(0, distance - travel)
                slot.glide:SetDuration(remaining - duration)
                delta, remaining = delta + travel, 0
            end
            slot.nudge:SetOffset(0, delta)
            slot.nudge:SetDuration(duration)
            slot.settle:Play(true)
        end
    end
    if remaining > 0 then
        slot.move:SetOffset(0, distance)
        slot.move:SetDuration(remaining)
        slot.motion:Play(true)
        slot.inMotion = true
    end
end

local function PositionAxis(tile, rows, count, clock, frozen)
    local length, step = tile.length, tile.step
    local speed = length / AXIS_SECONDS
    local previous, floorY, blocked = -step, 0, false
    local dirty, reserved = false, false
    tile.pendingSlide = nil
    for i = 1, count do
        local slot, row = tile.slots[i], rows[i]
        local queued = i > tile.activeCount
        local due = row.opensAt or row.at
        local y, waiting, rest = nil, false, 0
        if queued then
            y = length + 8 + (i - tile.activeCount) * step
        else
            local desired = due and max(0, due - clock) * speed or 0
            local limit = length - (tile.activeCount - i) * step
            y = max(desired, previous + step)
            waiting = blocked or y > limit + .001
            y = min(y, limit)
            -- 相贴的图标同一时刻停止，等首项过期再补位。低帧率下也不穿过前一行。
            -- 浮动项到达底部后还会停留。后面的整列都要预留位置，直到下一次重排。
            if i > 1 then
                reserved = reserved or rows[i-1].closesAt or rows[i-1].holdUntil
                if reserved or y - previous <= step + speed * .2 then rest = floorY + step end
            end
            previous, floorY, blocked = y, rest, waiting
            if not frozen and due and (waiting or not slot.motion) and y > rest then tile.pendingSlide = true end
        end
        local slide = not (frozen or queued or waiting) and slot.motion and y > rest + .001
        local finish = slide and clock + (y - rest) / speed or nil
        local base = slide and rest or y
        local same = slot.axisKey == row.key and slot.wave == row.occurrence
            and not (slot.axisDue and slot.axisDue <= clock and due and due > slot.axisDue)
        local reanchor = slot.base ~= base or slot.left ~= tile.left or slot.size ~= tile.rowHeight
        local changed = not same or reanchor or slot.speed ~= speed
            or math.abs((slot.axisEnd or 0) - (finish or 0)) > .0001
        slot.goal, slot.nextBase, slot.nextEnd = y, base, finish
        slot.reanchor, slot.changed = reanchor, changed or frozen and slot.settleAt
        slot.axisDue = due
        local delta, duration = 0, 0
        if slot.changed then
            dirty = true
            if same and not frozen and slot.motion then
                delta = AxisPosition(slot, clock) - y
                duration = min(.22, (finish or due or clock) - clock)
                if math.abs(delta) <= .5 or math.abs(delta) > step + 8 + speed * .5 or duration <= .01 then delta = 0 end
            end
        elseif slot.settleAt and slot.settleAt > clock then
            duration = slot.settleAt - clock
            delta = slot.shift * duration / slot.settleDuration
        end
        slot.offset, slot.originalOffset, slot.transition = delta, delta, duration
    end
    if not dirty then return end
    LimitAxisShifts(tile.slots, count, step)
    for i = 1, count do
        local slot, row = tile.slots[i], rows[i]
        local queued = i > tile.activeCount
        local base, finish = slot.nextBase, slot.nextEnd
        if slot.changed or math.abs(slot.originalOffset - slot.offset) > .0001 then
            StopAxisMotion(slot)
            if slot.reanchor then
                slot.carrier:ClearAllPoints()
                slot.carrier:SetPoint(tile.left and "RIGHT" or "LEFT", tile.rail, "BOTTOM",
                    (tile.left and .5 or -.5) * tile.rowHeight, base)
                slot.base, slot.left, slot.size = base, tile.left, tile.rowHeight
            end
            slot.axisKey, slot.wave, slot.axisEnd, slot.speed = row.key, row.occurrence, finish, speed
            PlayAxisMotion(slot, clock)
        end
        if slot.queued ~= queued then
            slot.queued = queued
            local alpha = queued and axisQueuedTextAlpha or 1
            slot.title:SetAlpha(alpha)
            slot.timer:SetAlpha(alpha)
            if slot.plate then slot.plate:SetAlpha(alpha) end
        end
    end
end
-- 优先级只决定满行时保留谁，已经显示的行始终按到达顺序排，不随剩余秒数交换。
function Alerts.Pick(tile, rows)
    local picked = tile.picked
    if not picked then picked = {}; tile.picked, tile.serial = picked, 0 end
    local large, count = nil, 0
    for _, row in ipairs(rows) do
        if row.smallText or row.snowHint then
            if not row.arrival then
                tile.serial = tile.serial + 1
                row.arrival = tile.serial
            end
            local index = count + 1
            while index > 1 do
                local other = picked[index-1]
                if other.priority > row.priority
                    or other.priority == row.priority and other.arrival < row.arrival then break end
                if index <= Alerts.limit then picked[index] = other end
                index = index - 1
            end
            if index <= Alerts.limit then
                picked[index] = row
                count = min(Alerts.limit, count + 1)
            end
        elseif not large then large = row end
    end
    for i = 2, count do
        local row, index = picked[i], i
        while index > 1 and picked[index-1].arrival > row.arrival do
            picked[index] = picked[index-1]
            index = index - 1
        end
        picked[index] = row
    end
    if large then table.insert(picked, 1, large) end
    return picked, large
end

function Alerts.BindTarget(slot, cfg, stacked)
    local spec = cfg.texts and cfg.texts.title
    local big = slot.large and not stacked
    local base = cfg.bold and 32 or 28
    local pop = cfg.entrance == "pop" or nil
    local label, mine = slot.gaze, slot.mine and slot.gazeMine
    Style(label, cfg.outline, base, spec, not big and SmallSize(cfg, true), pop)
    TintText(label, spec, RGB(cfg.color))
    local size = label.raidTextStyle.size
    if mine then
        Style(mine, cfg.outline, base, spec, not big and SmallSize(cfg), pop)
        TintText(mine, spec, RGB(cfg.color))
        size = max(size, mine.raidTextStyle.size)
    end
    local w, h = 24 * size, size + 8
    slot.frame:SetSize(w, h)
    label:SetSize(w, h)
    AlertPoint(label)
    label:Show()
    if mine then
        mine:SetSize(w, h)
        AlertPoint(mine)
        mine:Show()
    end
end

-- 反向播放，从原屏幕位置平移到新锚点。连续撤行时沿用尚未走完的位移。
function Alerts.Shift(slot, delta, clock)
    if not slot.shiftGroup then
        local group = slot.frame:CreateAnimationGroup()
        local move = group:CreateAnimation("Translation")
        move:SetDuration(Alerts.duration)
        move:SetSmoothing("IN_OUT")
        slot.shiftGroup, slot.slide = group, move
    end
    slot.slide:SetOffset(0, delta)
    slot.shiftGroup:Play(true)
    slot.shiftAt, slot.shiftDelta = clock, delta
end
function Alerts.ShiftOrigin(slot, old, clock)
    if slot.shiftAt then
        local t = max(0, 1 - (clock - slot.shiftAt) / Alerts.duration)
        old = old + slot.shiftDelta * t * t * (3 - 2 * t)
        slot.shiftGroup:Stop()
        slot.shiftAt = nil
    end
    return old
end
function Alerts.Position(slot, parent, y, clock, animate)
    if slot.alertY == y and animate then return end
    local old = Alerts.ShiftOrigin(slot, slot.alertY, clock)
    slot.alertY = y
    slot.frame:ClearAllPoints()
    slot.frame:SetPoint("CENTER", parent, "CENTER", 0, y)
    if animate and old and math.abs(old - y) > .01 and not slot.noShift
        and not pcall(Alerts.Shift, slot, old - y, clock) then
        slot.noShift = true
    end
end

-- 最终行位立即生效。按锚点补偿整组增减的高度，只播放视觉偏移，不延长旧行寿命。
function Rail.Reflow(tile, count, cfg, clock, animate)
    local slots, step, point = tile.slots, tile.step, tile.barPoint or "CENTER"
    local origin = point:find("TOP",1,true) and 0 or point:find("BOTTOM",1,true) and 1 or .5
    local top = (count - 1) * step * origin
    animate = animate and cfg.smoothBars ~= false and tile.lastStep == step and tile.lastPoint == point
    tile.lastStep, tile.lastPoint = step, point
    local moved = false
    for i = 1, count do
        local slot = slots[i]
        slot.goalY = top - (i - 1) * step
        if slot.barY ~= slot.goalY then moved = true end
    end
    if not moved and animate then return end
    for i = 1, count do
        local slot = slots[i]
        local old = Alerts.ShiftOrigin(slot, slot.barY, clock)
        slot.deltaY = animate and old and max(-step, min(step, old - slot.goalY)) or 0
    end
    -- 插入行随队列一起移动。两侧同时靠拢时，各自最多借半个行距，避免遮住相邻的倒数。
    local gap = (step - tile.rowHeight) * .5
    for i = count - 1, 1, -1 do
        local slot, nextRow = slots[i], slots[i+1]
        if not slot.barY then slot.deltaY = max(0, nextRow.deltaY) end
        if slot.deltaY < 0 then slot.deltaY = max(slot.deltaY, min(0, nextRow.deltaY - gap)) end
    end
    for i = 1, count do
        local slot, prev = slots[i], slots[i-1]
        if prev then
            if not slot.barY and prev.deltaY < 0 then slot.deltaY = prev.deltaY end
            if slot.deltaY > 0 then slot.deltaY = min(slot.deltaY, max(0, prev.deltaY + gap)) end
        end
        slot.barY = slot.goalY
        if math.abs(slot.deltaY) > .01 and not slot.noShift
            and not pcall(Alerts.Shift, slot, slot.deltaY, clock) then
            slot.noShift = true
        end
    end
end

-- 先留住仍在显示的槽，再给新机制分配空槽。原生姓名和雪球不可排队重放。
function Alerts.Reserve(tile, picked)
    local snow = tile.snow
    for _, row in ipairs(picked) do
        if row.gaze or row.snowHint then
            row.selected = true
        else
            for _, slot in ipairs(tile.slots) do
                if slot.alertRow and slot.alertRow.key == row.key then
                    slot.alertRow, slot.keep = row, true
                    break
                end
            end
        end
    end
    for _, slot in ipairs(tile.slots) do
        if slot.alertRow and not slot.keep then
            StopSlot(slot)
        end
        slot.keep = nil
    end
    tile.hasTarget = nil
    if tile.targets then
        for _, slot in ipairs(tile.targets) do
            if slot.item and not slot.selected then ClearGaze(slot) end
            if slot.selected then tile.hasTarget = true end
            slot.selected = nil
        end
    end
    if snow and snow.active and not snow.active.selected then ClearSnow(tile) end
end
function Alerts.Regular(tile, row)
    local free
    for _, slot in ipairs(tile.slots) do
        if slot.alertRow == row then return slot end
        if not slot.alertRow then free = free or slot end
    end
    if free then return free end
    local slot = BuildSlot(tile.frame, "alert")
    tile.slots[#tile.slots+1] = slot
    return slot
end
local function LayoutAlerts(tile, rows, cfg, clock, frozen)
    local picked, large = Alerts.Pick(tile, rows)
    Alerts.Reserve(tile, picked)
    tile.alertAt, tile.countdown = nil, nil
    local w, h, anchorH = 0, 0, 0
    local lines = tile.lines
    if not lines then lines = {}; tile.lines = lines end
    for i, row in ipairs(picked) do
        local slot
        if row.snowHint then
            local sw, sh = BindSnow(tile, row, cfg, clock, large ~= nil or i > 1)
            slot = tile.snow
            slot.frame:SetSize(sw, sh)
            row.selected = nil
        elseif row.gaze then
            slot = row
            Alerts.BindTarget(slot, cfg, large ~= nil or i > 1)
        else
            slot = Alerts.Regular(tile, row)
            Bind(slot, "alert", row, cfg, i, clock, frozen)
        end
        slot.alertRow, lines[i] = row, slot
        local height = slot.frame:GetHeight()
        if i > 1 then h = h + (large and i == 2 and 6 or 4) end
        slot.lineCenter = h + height / 2
        w, h = max(w, slot.frame:GetWidth()), h + height
        if i == 1 or large and i == 2 then anchorH = h end
        if row.at then tile.alertAt = min(tile.alertAt or row.at, row.at) end
        if row.countdown then tile.countdown = true end
    end
    for i = #lines, #picked + 1, -1 do lines[i] = nil end
    local animate = not frozen and cfg.entrance ~= "none" and tile.frame:IsVisible()
    for i = 1, #picked do
        local slot = lines[i]
        Alerts.Position(slot, tile.frame, anchorH / 2 - slot.lineCenter, clock, animate)
        slot.frame:Show()
        picked[i] = nil
    end
    -- 附加行向下延伸，保持布局锚点和首行不动。
    tile.extraHeight = h - anchorH
    return w, anchorH
end
function Alerts.Reveal(tile, mode)
    for _, slot in ipairs(tile.lines) do
        local row = slot.alertRow
        if row.snowHint then
            Reveal(slot.large, row, mode, "alert")
            Reveal(slot.small, row.snowHint, mode, "alert")
        else
            Reveal(slot, row, mode, "alert")
        end
    end
end
-- 仅在排版、真实显隐或清场后检查自有框体。预览行、跳字和位移不写反馈。
-- IsShown 反映本层，IsVisible 还受上层影响。都不能证明玩家看见或无遮挡。
local function ReadLiveAxis(ctx,c,why)
    local tile = live.tiles.timeline
    local cfg = live.config and live.config.layout.timeline
    local f = tile and tile.frame
    local shown = f and f:IsShown()
    local visible = shown and f:IsVisible()
    local count,queued = 0,0
    if shown then
        for i,slot in ipairs(tile.slots) do
            if slot.frame:IsShown() then
                count = count+1
                if tile.vertical and i > tile.activeCount then queued = queued+1 end
            end
        end
    end
    local mode = shown and (tile.vertical and 2 or 1) or cfg and (cfg.mode == "axis" and 2 or 1) or c.frameMode
    if not mode then return end
    c.frameMode = mode
    if why ~= 13 and why ~= 14 then
        if ctx.pull and ctx.pull.dead and not ctx.pull.watchRaid then why = 8
        elseif View.edit or View.ghost then why = 9
        elseif not cfg or not cfg.show then why = 7
        elseif shown and not visible then why = 10
        elseif shown and cfg.opacity == 0 then why = 16
        elseif shown and count > 0 then why = 0
        elseif not why and live.rows.timeline[1] then why = 15
        elseif not why then why = c.frameReason == 2 and 2 or 1 end
    end
    ctx:RecordAxisFrame(c,mode,shown and 1 or 0,visible and 1 or 0,count,queued,why)
end
local function LiveAxis(why,closed)
    local ctx = HUD.RaidContext
    local c = closed or ctx and ctx.capture
    if c and ctx.RecordAxisFrame and c.run and c.run.frames and not pcall(ReadLiveAxis,ctx,c,why) then
        c.run.frames.failed = 1
    end
end
-- 只在实战排版和显隐变化时读取自己的框体。状态索引仅保留在本场内存，
-- 不保存行键、配置文字、框体、单位或原生子项。计时轴按实际机制行关联。
do
    local components = {alert=1,aura=2,ring=3,cast=4,timeline=5}
    function View:Refused(item,kind,state)
        local ctx = HUD.RaidContext
        local c = ctx and ctx.capture
        if c and ctx.RecordDisplay and item and components[kind] then
            ctx:RecordDisplay(c,c.indices[item],components[kind],state,item.id,0)
        end
    end
    local function stateOf(frame,cfg)
        if not frame or not frame:IsShown() then return 2 end
        if not frame:IsVisible() then return 3 end
        if cfg and cfg.opacity == 0 then return 4 end
        return 1
    end
    local function update(ctx,c,list,key,index,kind,id,slot,state)
        local prev = list[key]
        if prev and prev.state == state and prev.slot == slot and prev.index == index and prev.id == id then
            return prev
        end
        ctx:RecordDisplay(c,index,kind,state,id,slot)
        prev = prev or {}
        prev.state,prev.slot,prev.index,prev.id = state,slot,index,id
        list[key] = prev
        return prev
    end
    local function host(ctx,c,item,kind,slot,frame,state)
        local index = c.indices[item]
        if not index then return end
        local hosts = c.hosts
        if not hosts then hosts = {}; c.hosts = hosts end
        local key = (kind*65+index)*3+slot
        if state == 6 then
            if hosts[key] then
                ctx:RecordDisplay(c,index,kind,state,item.id,slot)
                hosts[key] = nil
            end
            return
        end
        local cfg = live.config and live.config.layout.aura
        local prev = hosts[key]
        -- 同一原生栏会被多个光环反复报告。可见性变化由 surface 的回调单独回读。
        if prev and prev.host == frame and prev.opacity == (cfg and cfg.opacity)
            and (state and prev.state == state or not state and prev.state == 1) then return end
        prev = update(ctx,c,hosts,key,index,kind,item.id,slot,state or stateOf(frame,cfg))
        prev.kind,prev.host,prev.opacity = kind,frame,cfg and cfg.opacity
    end
    function View:HostFeedback(item,kind,slot,frame,state)
        local ctx = HUD.RaidContext
        local c = ctx and ctx.capture
        if c and ctx.RecordDisplay and c.run.displays and not pcall(host,ctx,c,item,kind,slot,frame,state) then
            c.run.displays.failed = 1
        end
    end
    local function read(ctx,c,group,clock,why)
        local tile,rows = live.tiles[group],live.rows[group]
        local kind = components[group]
        local list = c.painted and c.painted[kind]
        if not list and not rows[1] then return end
        if not list then
            c.painted = c.painted or {}
            list = {}
            c.painted[kind] = list
        end
        local cfg = live.config and live.config.layout[group]
        local override = ctx.pull and ctx.pull.dead and not ctx.pull.watchRaid and 8 or (View.edit or View.ghost) and 9
            or (not cfg or not cfg.show) and 7 or why == 12 and 12
        local closing = why == 13 or why == 14
        c.paintPass = (c.paintPass or 0)+1
        local pass = c.paintPass
        if not closing then
            local slots = tile and (kind == 1 and tile.lines or tile.slots)
            local count = rows[1] and slots and (kind == 1 and #slots or tile.axisCount or min(#rows,capacity[group])) or 0
            for i=1,count do
                local slot = slots[i]
                local row = rows[i]
                if kind == 1 then row = slot.alertRow end
                local axis = row and row.timeline and c.axis and c.axis[row.key]
                if not axis and row and row.timeline and (row.closesAt or row.holdUntil) and ctx.pull then
                    -- 预计到期后，仍在显示的浮动项归属本次战斗的时间轴，不能重开排期。
                    local index = c.indices[ctx.pull.items.timeline]
                    if index then
                        row.receiptAxis = row.receiptAxis or {index=index, id=row.id}
                        axis = row.receiptAxis
                    end
                end
                local item = row and row.item
                local index = axis and axis.index or item and c.indices[item]
                if index then
                    local key = row.key or item
                    local state = override or stateOf(slot.frame,cfg)
                    if state == 1 and tile.vertical and i > tile.activeCount then state = 15 end
                    local id = axis and axis.id or item and item.id or 0
                    local prior = list[key]
                    if axis and state == 1 and prior and prior.state == 1 and prior.at
                        and row.occurrence and prior.wave == row.occurrence then
                        local delta = (row.at-prior.at)*1000
                        if delta >= 250 or delta <= -250 then
                            ctx:RecordDisplay(c,index,5,delta > 0 and 18 or 19,id,i,math.abs(delta))
                        end
                    end
                    local prev = update(ctx,c,list,key,index,kind,id,i,state)
                    prev.pass,prev.at,prev.wave = pass,row.at,row.occurrence
                    if axis then
                        if row.closesAt or row.holdUntil then row.receiptAxis = axis end
                        row.receiptSlot = state == 1 and i or nil
                        row.receiptAt,row.receiptDecimal = clock,slot.decimal
                    end
                end
            end
            -- 没有可用槽的普通提醒与光环不能按成功显示处理。
            if kind ~= 5 then
                for _,row in ipairs(rows) do
                    local index = row.item and c.indices[row.item]
                    local key = row.key or row.item
                    if index and (not list[key] or list[key].pass ~= pass) then
                        local prev = update(ctx,c,list,key,index,kind,row.item.id,0,override or 10)
                        prev.pass,prev.at = pass,row.at
                    end
                end
            end
        end
        for key,prev in pairs(list) do
            if prev.pass ~= pass then
                local state = closing and why or override or prev.at and prev.at <= clock and 5 or 6
                ctx:RecordDisplay(c,prev.index,kind,state,prev.id,prev.slot)
                list[key] = nil
            end
        end
    end
    function View:DisplayFeedback(group,clock,why,closed)
        local ctx = HUD.RaidContext
        local c = closed or ctx and ctx.capture
        if not (c and ctx.RecordDisplay and c.run.displays) then return end
        if group then
            if not pcall(read,ctx,c,group,clock,why) then c.run.displays.failed = 1 end
            return
        end
        for _,name in ipairs(kinds) do self:DisplayFeedback(name,clock,why,c) end
        if c.hosts then
            for key,prev in pairs(c.hosts) do
                if why then
                    ctx:RecordDisplay(c,prev.index,prev.kind,why,prev.id,prev.slot)
                    c.hosts[key] = nil
                elseif prev.host then
                    local ok,state = pcall(stateOf,prev.host,live.config and live.config.layout.aura)
                    if ok then update(ctx,c,c.hosts,key,prev.index,prev.kind,prev.id,prev.slot,state)
                    else c.run.displays.failed = 1 end
                end
            end
        end
    end
end
function View:CloseAxisFeedback(c,failed)
    LiveAxis(failed and 14 or 13,c)
    self:DisplayFeedback(nil,nil,failed and 14 or 13,c)
end

-- 隐藏整个界面时原生位移会被中断。重新显示按绝对截止时间定位，
-- 不沿用隐藏前的动画进度。设置页小样由自己的宿主 OnHide 回收。
SyncAxisVisibility = function(visible)
    local now = Now()
    if not visible then ClearTargetIcon() end
    if not visible and live.rows.cast[1] == genericCast then HideTile(live.tiles.cast) end
    local alert = live.tiles.alert
    if not visible and alert and (alert.hasTarget or alert.snow and alert.snow.active) then
        HideTile(alert)
    elseif visible and Visible(live) and live.rows.alert[1] then
        Render(live, "alert", now)
    end
    local layer = (View.edit or View.ghost) and preview or live
    local tile = layer.tiles.timeline
    if tile and (tile.vertical or tile.slots[1] and tile.slots[1].barKey)
        and tile.frame:IsShown() and (layer == live or Moving("timeline")) then
        if visible then
            Render(layer, "timeline", now)
        elseif tile.vertical then
            for _, slot in ipairs(tile.slots) do StopSlot(slot) end
        else
            for _, slot in ipairs(tile.slots) do
                Rail.Stop(slot)
                Alerts.Reset(slot)
                slot.barY = nil
            end
        end
    end
    if layer == live and tile and tile.frame:IsShown() then LiveAxis() end
    if layer == live then View:DisplayFeedback(nil,now) end
    SyncClock(now)
end
Render = function(layer, kind, clock, incremental, axisReason)
    local rows, tile = layer.rows[kind], layer.tiles[kind]
    if layer == live and (kind == "aura" or kind == "ring" and View.ctx and View.ctx.boss == 3346) then
        -- 副坦行变动、自然到期和计时调度失败也会改变原生栏的占位。倒数跳字不进入这里。
        local broad = SyncNative()
        DrawNative(broad, false)
        local ctx = HUD.RaidContext
        -- 公开行自然到期后可能没有新的 UNIT_AURA，仍要记录本次复位的外框。
        if (kind == "ring" or axisReason == 2) and ctx and ctx.capture and ctx.RecordAuraRoute then
            pcall(ReportRoutes, ctx, broad, clock)
        end
    end
    if layer == live and kind == "alert" then
        for i = #rows, 1, -1 do
            if rows[i].at and rows[i].at <= clock then table.remove(rows, i) end
        end
    end
    local design, inline = layer == preview, layer == sample
    local cfg = inline and sample.cfg or layer.config and layer.config.layout[kind]
    if design and preview.tempKind == kind then cfg = preview.temp end
    local empty = design and rows[1] and rows[1].placeholder
    local editing = design and (View.anchoring or Editing(kind))
    if not (Visible(layer,true) and cfg and (cfg.show or inline or editing or empty and View.full) and rows[1]) then
        HideTile(tile)
        if layer == live and kind == "aura" and targetIcon.item then PlaceTargetIcon() end
        if layer == live and kind == "timeline" then LiveAxis(axisReason) end
        if layer == live then View:DisplayFeedback(kind,clock,axisReason) end
        return
    end
    tile = Tile(layer, kind)
    local frozen = design and not Moving(kind)
    if frozen then clock = preview.staticAt or clock end
    if empty and View.ghost then HideTile(tile); return end
    local alerts = kind == "alert" and not empty
    local count = (empty or alerts) and 0 or min(capacity[kind], #rows)
    local f = tile.frame
    local cellW, cellH, maxCols, gapX, gapY
    if kind == "aura" then
        local detail
        cellW, cellH, maxCols, gapX, gapY, detail = AuraSize(cfg, rows)
        if detail and count > 0 then
            if not tile.measure then tile.measure = Label(f, 13); tile.measure:Hide() end
            Style(tile.measure, cfg.outline, nil, cfg.texts and cfg.texts.detail)
            for i = 1, count do
                if cfg.detail or rows[i].tank then cellW = max(cellW, TextWidth(tile.measure, rows[i].name)) end
            end
        end
    end
    if tile.empty then
        tile.empty:SetShown(empty == true)
        if empty then tile.empty:SetText(rows[1].name) end
    end
    if empty then tile.alertAt, tile.countdown, tile.extraHeight = nil, nil, nil end
    if kind == "timeline" then
        incremental = incremental and tile.vertical and f:IsShown()
        count = PrepareTimeline(tile, cfg, rows, count, inline, clock, incremental)
    end
    for i = 1, count do
        local slot = tile.slots[i] or BuildSlot(f, kind)
        tile.slots[i] = slot
        local row = rows[i]
        if incremental and tile.vertical and slot.axisRow == row and slot.axisWidth == tile.nameWidth then
            PaintTime(slot, kind, row, clock)
        else
            if kind == "timeline" then ConfigureRow(tile, slot, cfg, row) end
            Bind(slot, kind, row, cfg, i, clock, frozen)
            if tile.vertical then slot.axisRow, slot.axisWidth = row, tile.nameWidth end
        end
        if not tile.vertical then slot.frame:ClearAllPoints() end
        if kind == "aura" then
            local col = (i - 1) % maxCols
            local line = floor((i - 1) / maxCols)
            local columns = min(maxCols, count - maxCols * line)
            slot.frame:SetPoint("TOP", f, "TOP", (col - (columns - 1) / 2) * (cellW + gapX), -line * (cellH + gapY))
        elseif kind == "timeline" then
            if not tile.vertical then slot.frame:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(i - 1) * tile.step) end
        else slot.frame:SetPoint("CENTER") end
        slot.frame:Show()
    end
    for i = count + 1, alerts and 0 or #tile.slots do
        StopSlot(tile.slots[i])
        tile.slots[i].frame:Hide()
    end
    local first = tile.slots[1] and tile.slots[1].frame
    local w, h = first and first:GetWidth() or 160, first and first:GetHeight() or 42
    if alerts then
        w, h = LayoutAlerts(tile, rows, cfg, clock, frozen)
    elseif empty then w, h = max(160, tile.empty:GetStringWidth() + 12), 42
    elseif kind == "ring" and rows[1].soulHint then
        -- 为小样缩放和拖动边界留出文字高度，保持圆心在原锚点。
        local hint = tile.slots[1].soulHint
        w = max(w, hint:GetStringWidth() + 4)
        h = h + 2 * (hint.raidTextStyle.size + 10)
    elseif tile.vertical then
        w = tile.nameWidth + tile.rowHeight + 8
        h = tile.length + tile.rowHeight + tile.head
    elseif kind == "timeline" then h = (count - 1) * tile.step + tile.rowHeight
    elseif kind == "aura" then
        w, h = min(maxCols, count) * (cellW + gapX) - gapX, ceil(count / maxCols) * (cellH + gapY) - gapY
    end
    if not (incremental and tile.vertical and f:GetWidth() == w + 4 and f:GetHeight() == h + 4) then
        f:SetSize(w + 4, h + 4)
        if inline then
            -- 小样画布会裁切子控件，按放大峰值留足空间。实战和设计器的锚点不变。
            local fitW, fitH = w + 4, h + 4
            if kind == "alert" and cfg.entrance == "pop" then
                if rows[1].targetMode then fitW = fitW * ALERT_PEAK end
                fitH = fitH * ALERT_PEAK
            end
            f:SetScale(tile.vertical and tile.axisScale or max(.05, min(cfg.size / 100, (sample.width-8) / fitW, (sample.height-4) / fitH)))
            f:ClearAllPoints()
            f:SetPoint("CENTER", sample.parent, "CENTER")
        elseif View.drag ~= f then Place(tile, cfg) end
    end
    f:SetAlpha(cfg.opacity / 100)
    if design then
        f:SetFrameStrata(View.anchoring and "MEDIUM" or DesignerStrata(View.ghost))
        local input = View.interactive == true
        if input and not tile.passConfigured and f.SetPassThroughButtons then
            local security = YUI.API and YUI.API.Security
            if security and security.InCombatLockdown and security.InCombatLockdown() then
                input = false
            else
                f:SetPassThroughButtons("RightButton", "MiddleButton", "Button4", "Button5")
                tile.passConfigured = true
            end
        end
        f:EnableMouse(input)
        if f.SetMouseClickEnabled then f:SetMouseClickEnabled(input) end
        if f.SetMouseMotionEnabled then f:SetMouseMotionEnabled(input) end
        tile.caption:SetShown(input)
        f:SetFrameLevel(View.selected == kind and 294 or 286)
        Highlight(tile)
    end
    f:Show()
    if layer == live and kind == "aura" and targetIcon.item then PlaceTargetIcon() end
    local mode = not frozen and cfg.entrance ~= "none" and cfg.entrance
    if mode or tile.entering then
        tile.entering = mode
        if alerts then
            Alerts.Reveal(tile, mode)
        else
            for i = 1, count do Reveal(tile.slots[i], rows[i], mode, kind) end
        end
    end
    if tile.vertical then PositionAxis(tile, rows, count, clock, frozen or not f:IsVisible())
    elseif kind == "timeline" and count > 0 then
        Rail.Reflow(tile, count, cfg, clock, not frozen and not inline and not View.drag and f:IsVisible())
    end
    if layer == live and kind == "timeline" then LiveAxis() end
    if layer == live then View:DisplayFeedback(kind,clock,axisReason) end
end

local function Earlier(a, b)
    if a.priority ~= b.priority then return a.priority > b.priority end
    local left, right = a.opensAt or a.at or math.huge, b.opensAt or b.at or math.huge
    if left ~= right then return left < right end
    if a.at ~= b.at then return (a.at or math.huge) < (b.at or math.huge) end
    return a.key < b.key
end
local function Find(rows, key)
    for i = 1, #rows do
        if rows[i].key == key then return i, rows[i] end
    end
end
local function Clear(layer, keepFrames)
    for _, kind in ipairs(kinds) do
        local rows = layer.rows[kind]
        for i = #rows, 1, -1 do rows[i] = nil end
        if not keepFrames then HideTile(layer.tiles[kind]) end
    end
end
-- Keep samples on screen for the whole edit. Loop each clock independently
-- so a short cast never disappears while the ring is still counting down.
-- 预览只读目录，用开场、指定波次和交替间隔演示，绝不调用实战预测器。
-- 直接按播放位置取下一波，暂停、切页和低帧率均无需逐次补播。
local function NextExample(row, now)
    local spec = row.example
    local elapsed = now - row.origin
    local first, wave = row.first, 1
    local due = first
    if elapsed >= first + (spec.firstLate or 0) then
        if spec.times and #spec.times > 1 then
            local span = spec.times[#spec.times]
            local offset = elapsed % span
            while wave < #spec.times and spec.times[wave] <= offset do wave = wave + 1 end
            due = elapsed - offset + spec.times[wave]
            row.span = spec.times[wave] - (spec.times[wave - 1] or 0)
        elseif spec.intervals then
            local span = 0
            for _, gap in ipairs(spec.intervals) do span = span + gap end
            local cycles = floor((elapsed - first) / span)
            due, wave = first + cycles * span, 1 + cycles * #spec.intervals
            for _, gap in ipairs(spec.intervals) do
                if due > elapsed then break end
                due, wave = due + gap, wave + 1
                row.span = gap
            end
        else
            local period = spec.period or spec.observedPeriod
            if period then
                wave = max(2, floor((elapsed - first - (spec.repeatLate or 0)) / period) + 2)
                due = first + (wave - 1) * period
                row.span = period
            else
                -- 单次事件随样片重播，不凭空递增施法次数。
                due = first + (floor((elapsed - first) / row.loop) + 1) * row.loop
                row.span = row.loop
            end
        end
    else
        row.span = first
    end
    row.at = row.origin + due
    if spec.firstLate or spec.repeatLate then
        row.opensAt, row.closesAt = HUD.RaidCatalog:ForecastRange(spec, row.at, wave == 1)
        if row.closesAt then row.span = row.span + (row.closesAt - row.at) end
    end
    row.occurrence = spec.id and wave or nil
    row.window = wave > 1 and spec.window or wave == 1 and spec.firstWindow or nil
    row.possible = spec.earlyLead and wave % 3 == 0 or nil
    row.measured = nil
end
local function AdvanceSample(row, now)
    if row.example and (row.closesAt or row.at) <= now then row.entered = nil; NextExample(row, now); return true end
    if row.at and row.period and row.at <= now then
        row.entered = nil
        local cycles = floor((now - row.at) / row.period) + 1
        row.at = row.at + cycles * row.period
        if row.timeline then row.span = row.period end
        if row.occurrence then
            row.occurrence = row.occurrence + cycles
            -- 仅预览按完整三拳循环。实战波次会重置或跳拳，只认时间轴传来的标记。
            if row.item.id == 1322304 then row.possible = row.occurrence % 3 == 0 end
        end
        return true
    end
end
local function UpdateLayer(layer, clock)
    for _, kind in ipairs(kinds) do
        local rows, tile = layer.rows[kind], layer.tiles[kind]
        local changed = false
        local moving = layer ~= preview or Moving(kind)
        if moving then
            for i = #rows, 1, -1 do
                local deadline = rows[i].holdUntil or rows[i].closesAt or rows[i].at
                if deadline and deadline <= clock then
                    if not AdvanceSample(rows[i], clock) then
                        local ctx = HUD.RaidContext
                        if layer == live and kind == "aura" and ctx and ctx.capture and ctx.RecordIcon then
                            ctx:RecordIcon(rows[i].item,false,nil,clock)
                        end
                        table.remove(rows, i)
                    end
                    changed = true
                end
            end
        end
        if changed then
            if kind == "timeline" and layer ~= live then table.sort(rows, Earlier) end
            Render(layer, kind, clock, nil, 2)
        elseif moving and tile and tile.frame:IsShown() and rows[1] and not rows[1].placeholder then
            if kind == "alert" then
                if tile.countdown then
                    for i = 1, #tile.slots do AlertTime(tile.slots[i], clock) end
                end
            elseif tile.vertical and tile.enterAt and tile.enterAt <= clock then
                Render(layer, kind, clock, true)
            else
                local count = tile.axisCount or min(#rows, capacity[kind])
                if tile.vertical and tile.pendingSlide then PositionAxis(tile, rows, count, clock) end
                for i = 1, count do
                    PaintTime(tile.slots[i], kind, rows[i], clock)
                end
            end
        end
    end
end
local BuildPreview
-- 一个 owner/key 负责数字和到期切换。连续走条由客户端驱动。
local CLOCK_INTERVAL, CLOCK_KEY = .10, "raid-view-clock"
local function LayerWake(layer, now, deadline)
    if not Visible(layer,true) then return deadline end
    for _, kind in ipairs(kinds) do
        local tile, rows = layer.tiles[kind], layer.rows[kind]
        if tile and tile.frame:IsShown() and (layer ~= preview or Moving(kind)) then
            if kind == "alert" then
                if tile.alertAt then deadline = min(deadline or tile.alertAt, tile.alertAt) end
                if tile.countdown then
                    deadline = min(deadline or math.huge, View.clockAt or math.huge, now + CLOCK_INTERVAL)
                end
            else
                for i = 1, min(#rows, capacity[kind]) do
                    if rows[i].at then
                        -- Frequent incoming events must not postpone an already armed sample.
                        return min(deadline or math.huge, View.clockAt or math.huge, now + CLOCK_INTERVAL)
                    end
                end
            end
        end
    end
    return deadline
end
local function NextWake(now)
    if not View.surface or not View.surface:IsVisible() then return end
    local due = View.animate and View.full and View.previewEnd or targetIcon.at
    due = LayerWake(View.animate and preview or live, now, due)
    if sample.parent then due = LayerWake(sample, now, due) end
    return due
end
local function ClockFired(_, _, now)
    if not View.clockAt then return end
    View.clockAt = nil
    View.ticks = View.ticks + 1
    if targetIcon.at and targetIcon.at <= now then ClearTargetIcon(targetIcon.at) end
    if View.animate then
        if View.full and now >= View.previewEnd then BuildPreview(now)
        else UpdateLayer(preview, now) end
    elseif Visible(live,true) then UpdateLayer(live, now) end
    if Visible(sample) then UpdateLayer(sample, now) end
    SyncClock(now)
end
local DispatchClock = Guarded(ClockFired)
SyncClock = function(now, optionalTile, optionalAlert)
    if View.stopped or Faulted() then return end
    now = now or Now()
    local due = NextWake(now)
    if due == View.clockAt then return end
    local monitor = YUI.Monitor
    if not due then
        monitor:CancelTask(View, CLOCK_KEY)
        View.clockAt = nil
    elseif monitor and monitor.ScheduleTask and monitor.CancelTask
        and monitor:ScheduleTask(View, CLOCK_KEY, due, DispatchClock) then
        View.clockAt = due
    elseif optionalAlert == targetIcon then
        ClearTargetIcon()
    elseif optionalAlert then
        -- 小字申请提前唤醒失败，只撤回本行，保留大字和已排定的任务。
        RemoveAlert(optionalAlert)
        Render(live, "alert", now)
    elseif optionalTile then
        HideTile(optionalTile)
    else
        -- Missing scheduler / exhausted task budget: a frozen live alert must
        -- never survive its deadline. Native aura bindings remain independent.
        if View.clockAt and monitor and monitor.CancelTask then monitor:CancelTask(View, CLOCK_KEY) end
        View.clockAt = nil
        ClearTargetIcon()
        if sample.parent then
            Clear(sample)
            sample.parent, sample.item, sample.cfg = nil, nil, nil
        end
        if View.animate then
            View.animate = false
            BuildPreview(now)
        else
            for _, kind in ipairs(kinds) do
                local rows = live.rows[kind]
                for i = #rows, 1, -1 do
                    if rows[i].at then table.remove(rows, i) end
                end
                Render(live, kind, now, nil, 12)
            end
        end
    end
end

local function AlertCue(item, override)
    if override and override ~= item.voice then return override end
    if item.cue and item.cue ~= "" then return item.cue end
    if item.boss == 3342 and (item.key == "crystal" or item.key == "crystalPrep")
        or item.boss == 3347 and item.key == "roarPrep" or item.uid == "249.1084.fireball" then
        return T(item.key)
    end
    -- 音效的语音栏只描述声音类别。改成大字显示时仍须说明所中的机制。
    local clips = YUI.Sound and YUI.Sound.RaidClips
    if clips and clips[item.uid] == "tone" then return item.name end
    if item.voice and item.voice ~= "" then return item.voice end
    return item.action or item.name
end
local function SmallAlert(item, visual)
    if visual and visual.smallText ~= nil then return visual.smallText end
    return item.smallText == true
end
-- 小样、演示和已确认的本人提示共用公开角色信息。只在生成文字时读取。
local function PlayerTarget(item, spell, mode)
    local unit = YUI.API and YUI.API.Unit
    local name = unit and unit.GetCharacterName and unit.GetCharacterName("player")
    if not name and mode ~= "all" then return T("castMine"):format(spell) end
    local color = name and unit.GetUnitClassColor and unit.GetUnitClassColor("player")
    if color then name = color:WrapTextInColorCode(name) end
    name = name or T("samplePlayer")
    local text = item.id == 1308207 and T("gazeTarget"):format(name) or T("castTarget"):format(spell, name)
    return mode == "all" and text or T("castMine"):format(text)
end
local function TankName(item, index, reversed)
    local second = index == 2
    if reversed then second = not second end
    return T(second and "tankExact2" or "tankExact"):format(item.name)
end
local function CandidateText(item)
    local key = "raid.view.candidate." .. item.key
    local text = HUD:T(key)
    if text and text ~= key and text ~= "" then return text end
    -- 候选未确认。缺少专用文案时保留不确定性，不借用确认口令或显示词条编号。
    local name = item.name
    if type(name) ~= "string" or name == "" or name:sub(1, 5) == "raid." then
        return HUD:T("raid.view.alert", "?")
    end
    return HUD:T("raid.view.possible", "? %s"):format(name)
end
local function Record(kind, item, key, at, span, opts, visual)
    local provisional = opts and opts.provisional
    local moveHint = kind == "alert" and opts and opts.moveHint == true
    local small = kind == "alert" and (moveHint or SmallAlert(item, visual))
    local countdown = kind == "alert" and item.source == "timer" and not provisional
        and (visual and visual.lead or item.lead or 0) > 0
    local text, hint
    if provisional and not moveHint then hint = CandidateText(item) end
    if kind == "alert" then
        -- 守卫只报在场状态，实战和预览都不借用坦克口令。
        if moveHint then
            text = T("moveHint")
        elseif hint then
            text = hint
        elseif item.key == "guard" then
            text = T("guardAppears")
        elseif item.key == "totems" then
            text = AlertCue(item)
        else
            text = AlertCue(item, opts and opts.text)
        end
    end
    -- 本人和副坦可同时中同一个减益。与原生精确槽一样，关闭技能名也保留副坦标识。
    local tank = kind == "aura" and item.source == "otherTank"
    local targetMode
    if kind == "alert" and item.castTarget and item.personal and not provisional
        and visual and visual.targetMode and visual.targetMode ~= "off" then
        targetMode = visual.targetMode
        text = PlayerTarget(item, item.name, targetMode)
    end
    return { item = item, uid = tank and key or item.uid, key = key, targetMode = targetMode,
        name = tank and TankName(item, opts and opts.tankSlot, opts and opts.token and View.tankReversed) or hint or item.name,
        tank = tank,
        provisional = provisional, text = text, smallText = small, moveHint = moveHint, countdown = countdown,
        soulHint = kind == "ring" and not provisional and SoulRing(item),
        icon = opts and opts.icon or item.icon, at = at, span = span,
        priority = small and not (item.personal and item.castTarget and not provisional) and -2
            or provisional and -1 or item.personal and 2 or item.source == "aura" and 1 or 0 }
end
local function Put(kind, item, key, at, span, opts, visual, count, instance, dispel, batchAura, selfSource)
    local rows = live.rows[kind]
    local entered, arrival
    if kind == "aura" and item.source == "aura" and item.targetIcon then
        -- 同一帧交给真实光环。原生分类栏独立显示，不读取子按钮判定命中。
        if targetIcon.item == item then
            if targetIcon.at + .15 >= Now() and not (item.targetOwner and targetIcon.state == 3) then
                entered = live.config.layout.aura.entrance
            end
            ClearTargetIcon(nil, 7)
        elseif targetIcon.finished == item and Now() <= targetIcon.handoff then
            entered = live.config.layout.aura.entrance
        end
        if targetIcon.finished == item then targetIcon.finished, targetIcon.handoff = nil, nil end
    end
    -- 正式提醒直接接管，不把通用行放入排序或等待队列。
    if rows[1] == genericCast then rows[1] = nil end
    if kind == "alert" then
        -- 正式提醒只接管同一机制的目标提示，其他机制仍可占用另一行。
        local tile = live.tiles.alert
        local target = Alerts.FindTarget(tile, item)
        if target then
            if target.at > Now() then entered, arrival = target.entered, target.arrival end
            ClearGaze(target)
        end
        local snow = tile and tile.snow
        if snow and snow.active and snow.active.uid == item.uid then
            if snow.active.at > Now() then entered, arrival = snow.active.entered, snow.active.arrival end
            ClearSnow(tile)
        end
    end
    local index, prev = Find(rows, key)
    if opts and opts.provisional and prev and not prev.provisional and (not prev.at or prev.at > Now()) then return end
    -- 副坦的 key 已区分两个槽，opts 是常驻槽状态，重复通知不重排。
    if prev and prev.at == at and prev.count == count and prev.instance == instance
        and prev.dispel == dispel and prev.selfSource == selfSource and not prev.provisional
        and (prev.tank and prev.item == item or prev.uid == item.uid
            and (not opts and not prev.moveHint or opts and opts.moveHint and prev.moveHint)) then return end
    local row = Record(kind, item, key, at, span, opts, visual)
    if row.tank then
        row.tankSlot = opts and opts.tankSlot or 1
        row.tankUnit = View.ctx.otherTanks[row.tankSlot]
    end
    -- 同一光环刷新、叠层或点名转为本人确认时不重播。
    if prev and prev.uid == row.uid and prev.entered and prev.instance == instance
        and (prev.at == at or kind == "aura" and (not prev.at or prev.at > Now())) then
        entered = prev.entered
    end
    row.entered = entered
    if kind == "alert" then
        row.arrival = arrival or prev and prev.uid == row.uid and prev.arrival or nil
    end
    row.count, row.instance, row.dispel = count, instance, dispel
    row.selfSource = selfSource
    rows[index or #rows + 1] = row
    if batchAura then return true end
    table.sort(rows, Earlier)
    local now = Now()
    Render(live, kind, now)
    SyncClock(now, nil, row.smallText and row)
end
-- Share the generic target slot, but never share an exact spell filter.
-- The engine controls the slot's visibility and binds its icon/name. The initializer
-- never keeps regions or registers callbacks on restricted descendants.
local practice = { slots = {}, bindings = {} }
local function InitTargetBuff(button)
    button:SetAllPoints()
    local icon = Icon(button, 42)
    icon:SetPoint("RIGHT", button, "CENTER", -34, -55)
    local text = button:CreateFontString(nil, "OVERLAY")
    text:SetPoint("LEFT", button, "CENTER", -24, -55)
    text:SetFont(GUI:GetFont("font.family.body"), 26, "OUTLINE")
    text:SetTextColor(1, .47, .12)
    return {icon=icon, spellName=text}
end
local function ShowPractice()
    local slot = practice.bindings[practice.target]
    local cfg = live.config and live.config.layout.alert
    if not (cfg and cfg.show) or View.edit or View.ghost or View.stopped then slot = nil end
    if practice.active ~= slot then
        if practice.active then practice.active.frame:Hide() end
        practice.active = slot
    end
    if not slot then return end
    Place(slot, cfg)
    slot.frame:SetAlpha((cfg.opacity or 100)/100)
    slot.frame:Show()
    Unit.RefreshFilteredAuraDisplay(slot.handle)
end
local function PreparePractice(item, epoch)
    if not (item and Unit and Unit.CreateFilteredAuraDisplay and Unit.RefreshFilteredAuraDisplay) then return end
    local exact = Unit.IsAuraNeverSecret and Unit.IsAuraNeverSecret(item.id)
    local key = exact and item.id or 0
    local slot = practice.slots[key]
    if slot and slot.handle then return slot end
    if slot and slot.attempt == epoch then return end
    local security = YUI.API.Security
    if (security and security.InCombatLockdown and security.InCombatLockdown())
        or (Unit.IsAuraRestricted and Unit.IsAuraRestricted()) then return end
    if not slot then
        slot = {kind="alert"}
        practice.slots[key] = slot
    end
    slot.attempt = epoch
    if not slot.frame then
        slot.frame = GUI:CreateFrame(_G.UIParent, {width=260,height=46,mouse=false,
            hidden=true,strata="HIGH",level=18})
    end
    -- Hostile helpful auras only support ID matching for never-secret
    -- spells. Otherwise display a real target buff, never a hardcoded name.
    local spec = {unit="target", filter="HELPFUL", ownerRefreshesTarget=true,
        initializeFrame=InitTargetBuff}
    if exact then spec.spellID=item.id else spec.showTargetBuff=true end
    slot.handle = Unit.CreateFilteredAuraDisplay(slot.frame, spec)
    if not slot.handle then return end
    slot.mode = exact and 1 or 2
    return slot
end
function View:GetPracticeMode(id)
    local slot = practice.bindings[id]
    return slot and slot.mode or 0
end
function View:SetPracticeTarget(enabled, id)
    practice.target = enabled and id or nil
    ShowPractice()
end
local function GenericCastEnabled()
    local cfg = live.config and live.config.layout.cast
    local settings = HUD.RaidSettings
    return live.allowGenericCast and cfg and cfg.show and settings and settings.IsEnabled and settings:IsEnabled()
end
function View:ShowGenericCast(spellID, duration)
    local rows = live.rows.cast
    local paint = HUD.RaidAPI and HUD.RaidAPI.PaintCast
    if self.stopped or Faulted() or not paint or not Visible(live) then return false end
    if rows[1] and rows[1] ~= genericCast then return false end
    if not (type(duration) == "number" and duration > 0 and duration < math.huge) then return false end
    if not GenericCastEnabled() or not _G.UIParent:IsVisible() then return false end

    local tile = Tile(live, "cast")
    local slot = tile.slots[1] or BuildSlot(tile.frame, "cast")
    tile.slots[1], slot.genericCast = slot, true
    -- 只转交原值，后续重排和计时均不回读标题、图标或文字宽度。
    local ok, painted = pcall(paint, spellID, slot.title, slot.icon)
    if not ok or painted ~= true then
        HideTile(tile)
        SyncClock(nil, tile)
        return false
    end
    local now = Now()
    if rows[1] ~= genericCast or genericCast.at ~= now + duration or genericCast.span ~= duration then
        if rows[1] ~= genericCast or genericCast.at <= now then genericCast.entered = nil end
        genericCast.at, genericCast.span = now + duration, duration
        rows[1] = genericCast
        Render(live, "cast", now)
        SyncClock(now, tile)
    end
    return rows[1] == genericCast and tile.frame:IsVisible() == true
end
local function RoleVisual(ctx, item)
    local visual = HUD.RaidSettings:Visual(item, false)
    local who = visual.roles or item.who
    if not who or who == "ALL" or ctx.role and ctx.role ~= "UNKNOWN"
        and who:find(ctx.role, 1, true) then return visual end
end

-- 只用真实施法目标驱动透明度。屏幕上是否可见不回流到 Lua、采集或语音。
local function PaintTargetIcon(slot)
    local mine = _G.PlayerIsSpellTarget(slot.unit)
    local hidden = _G.issecretvalue and _G.issecretvalue(mine)
    if not hidden and type(mine) ~= "boolean" then return false end
    slot.frame:SetAlphaFromBoolean(mine, slot.opacity, 0)
    if hidden then return 1 end
    return mine and 2 or 3
end
function View:HideTargetIcon(completed, reason)
    if not targetIcon.item then return end
    ClearTargetIcon(completed and Now(), reason)
    SyncClock()
end
function View:CancelTargetHandoff(item)
    local prior = targetIcon.finished
    if prior and (prior == item or prior.targetOwner == item) then targetIcon.finished, targetIcon.handoff = nil, nil end
end
function View:RefreshTargetIcon()
    if not targetIcon.item then return end
    local ok, painted = pcall(PaintTargetIcon, targetIcon)
    if not ok or not painted then return self:HideTargetIcon(nil, 4) end
    if targetIcon.state ~= painted then
        targetIcon.state = painted
        TargetReceipt(8, painted)
    end
end
function View:ShowTargetIcon(item, unit, bar, token, now, finish, retry)
    if self.stopped or Faulted() or not Visible(live) or not item.targetIcon or item.boss ~= self.ctx.boss
        or not _G.PlayerIsSpellTarget or not _G.UIParent:IsVisible() or finish <= now + .05 then return end
    local cfg = live.config and live.config.layout.aura
    if not (cfg and cfg.show and HUD.RaidSettings:IsEnabled()) then return end
    local owner = item.targetOwner or item
    local visual = RoleVisual(self.ctx, owner)
    if not (visual and visual.on and visual.view == owner.kind and live.config.layout[owner.kind].show) then return end
    -- 公开减益先到，标记同条已经接管，驱散后不能回退到预警。
    if item.kind == "aura" and Find(live.rows.aura, item.uid) then return true end
    local slot = targetIcon
    if slot.item == item and slot.at > now and (bar and bar == slot.bar or token and token == slot.token
        or not bar and not token or unit ~= slot.unit and not (bar and slot.bar or token and slot.token)) then
        if bar and bar == slot.bar and unit:match("^boss[1-5]$") and not slot.unit:match("^boss[1-5]$") then
            slot.unit, slot.token = unit, token
            return self:RefreshTargetIcon()
        end
        if retry and unit == slot.unit then self:RefreshTargetIcon() end
        return
    end
    if not slot.frame then
        Tile(live, "aura")
        -- 真实原生按钮在上层。首格即使受限也能直接接管，预警没有计时和层数。
        slot.frame = GUI:CreateFrame(self.surface, { mouse=false, hidden=true, strata="HIGH", level=12 })
        slot.edge = slot.frame
        slot.icon = Icon(slot.frame, cfg.iconSize or 45)
        slot.icon:SetPoint("TOP")
    end
    slot.finished, slot.handoff = nil, nil
    slot.item, slot.unit, slot.at, slot.bar, slot.token = item, unit, finish, bar, token
    slot.opacity = cfg.opacity / 100
    local ok, painted = pcall(PaintTargetIcon, slot)
    if not ok or not painted then return self:HideTargetIcon(nil, 4) end
    slot.state = painted
    self.targetIcon = slot
    local w,h = AuraSize(cfg)
    -- 公开栏外框上下各留两点；原生按钮从容器左上角直接开始。
    local nativeTop = self.native.external and self.native.external.shown or self.native.shared and self.native.shared.shown
    slot.frame:SetSize(w, nativeTop and h or h + 4)
    slot.icon:SetTexture(item.icon)
    SkinIcon(slot, cfg, w, true)
    IconBorder(slot, 1, .72, .12)
    PlaceTargetIcon()
    slot.frame:Show()
    TargetReceipt(7, painted, finish - now)
    SyncClock(now, nil, slot)
end
local function AlertVisual(ctx, item)
    local settings = HUD.RaidSettings
    local cfg = live.config and live.config.layout.alert
    if not (settings and settings.IsEnabled and settings:IsEnabled() and cfg and cfg.show) then return end
    local visual = RoleVisual(ctx, item)
    if visual and visual.on then return visual end
end
local function Attunement(item)
    return item.boss == 3484 and item.id == 1304518
end
function View:Show(item, kind, seconds, opts)
    if not (self.ctx and item and (not self.ctx.dead or self.ctx.watchRaid and item.raidWide)
        and self.ctx.boss == item.boss) then
        return self:Refused(item,kind,self.ctx and self.ctx.dead and 8 or 10)
    end
    if opts and opts.provisional and SoulRing(item) then return self:Refused(item,kind,10) end
    if opts and opts.snowHint then return self:ShowSnowballTarget(item, nil, seconds) end
    local visual
    if opts and opts.veilImpact then
        if item.uid ~= "3052.3490.veil" or not Visible(live) or not AlertVisual(self.ctx, item) then
            return self:Refused(item,"alert",Visible(live) and 7 or 9)
        end
        kind, opts.text = "alert", T("veilImpact")
    elseif opts and opts.moveHint then
        -- 成功后的小字沿用调谐的开关和职责，位置只取机制提醒组。
        if not Attunement(item) or not Visible(live) or not AlertVisual(self.ctx, item) then
            return self:Refused(item,"alert",Visible(live) and 7 or 9)
        end
        kind = "alert"
    else
        visual = HUD.RaidSettings and HUD.RaidSettings:Visual(item, false)
        if not (visual and visual.on) then return self:Refused(item,kind,7) end
        if visual.view ~= item.kind then kind = visual.view end
    end
    if not (capacity[kind] and live.config and live.config.layout[kind].show) then return self:Refused(item,kind,7) end
    if item.source == "otherTank" and kind == "aura" then
        -- 两名坦克可同时持有同号、甚至同一实例序号的减益。
        local index = opts and opts.tankSlot or 1
        local token = self.ctx.otherTanks and self.ctx.otherTanks[index]
        if item ~= self.tankItem or not token or index ~= 1 and index ~= 2 or opts and opts.token and opts.token ~= token then
            return self:Refused(item,kind,10)
        end
        if self.tanks[index] then self:SetTankFallback(nil, nil, index) end
        local key = index == 2 and self.tankKey2 or item.uid
        local at = type(seconds) == "number" and seconds > 0 and Now() + seconds or nil
        return Put(kind, item, key, at, seconds, opts, visual, opts and opts.count)
    end
    if type(seconds) ~= "number" or seconds <= 0 then return self:Refused(item,kind,10) end
    if item.testTargetAura then self:SetPracticeTarget(false) end
    Put(kind, item, opts and opts.key or item.uid, Now() + seconds, seconds, opts, visual)
end
function View:Hide(kind, uid)
    local rows = live.rows[kind]
    if not rows then return end
    local changed = false
    for i = #rows, 1, -1 do
        if not uid or rows[i].uid == uid or rows[i].key == uid then
            table.remove(rows, i)
            changed = true
        end
    end
    if changed then Render(live, kind, Now(), nil, 3); SyncClock() end
end
local function TimelineWindow(value)
    if type(value) ~= "number" or _G.issecretvalue and _G.issecretvalue(value) then return end
    if value >= 0 and value < math.huge then return value end
end
local function SameForecast(row, candidate, now)
    return candidate and candidate.uid == row.key and candidate.at == row.at and candidate.holdUntil == row.holdUntil
        and (candidate.holdUntil or candidate.closesAt or candidate.at) > now
        and candidate.opensAt == row.opensAt and candidate.closesAt == row.closesAt
        and candidate.countdownAt == row.countdownAt and candidate.currentOnly == row.currentOnly
        and candidate.startedAt == row.startedAt and candidate.cueLead == row.cueLead
        and candidate.name == row.name and candidate.occurrence == row.occurrence
        and TimelineWindow(candidate.window) == row.window and candidate.icon == row.icon
        and candidate.categoryName == row.categoryName and candidate.category == row.category
        and candidate.dispel == row.dispel and (candidate.possible == true) == row.possible
        and (candidate.estimated == true) == row.estimated
end
local function AxisForecast(tile, candidate, now)
    if not (tile and tile.vertical) then return end
    for _, slot in ipairs(tile.slots) do
        local row = slot.axisRow
        if row and row.timeline and SameForecast(row, candidate, now) then return row end
    end
end
function View:SetTimeline(input, planned)
    if self.stopped or Faulted() then return end
    local rows = live.rows.timeline
    local now = Now()
    -- Runtime may republish unchanged deadlines after an unrelated roster or
    -- native event. Preserve the bound bars and their running clocks.
    local canShow = self.ctx and (not self.ctx.dead or self.ctx.watchRaid) and self.ctx.boss
        and live.config and live.config.layout.timeline.show
    -- 界面时钟可能已经移除了到期行。先同步记录，避免相同行快速返回吞掉结束时刻。
    local ctx = HUD.RaidContext
    local why
    if ctx and ctx.capture and ctx.RecordAxis then
        local disabled = not canShow and (self.ctx and self.ctx.dead and 8 or 7) or nil
        why = ctx:RecordAxis(canShow and (planned or input), now, disabled)
    end
    if canShow and input then
        local index, same = 0, true
        for _, row in ipairs(rows) do
            if row.timeline then
                index = index + 1
                if not SameForecast(row, input[index], now) then same = false; break end
            end
        end
        if same and index == #input then
            if index == 0 and ctx and ctx.capture and not ctx.capture.frameState then LiveAxis(why) end
            return
        end
    end
    local prior
    for i = #rows, 1, -1 do
        local old = rows[i]
        if old.timeline then
            if canShow and old.entered and (old.holdUntil or old.closesAt or old.at) > now then
                prior = prior or {}
                prior[old.key] = old
            end
            table.remove(rows, i)
        end
    end
    if canShow then
        for _, r in ipairs(input or {}) do
            local finish = r.closesAt or r.at
            if r.uid and r.at and (r.holdUntil or finish) > now then
                local old = prior and prior[r.uid]
                rows[#rows + 1] = AxisForecast(live.tiles.timeline, r, now) or {
                    entered = old and old.occurrence == r.occurrence and old.entered or nil,
                    key = r.uid, uid = r.uid, id = r.id, name = r.name, icon = r.icon,
                    occurrence = r.occurrence, window = TimelineWindow(r.window), possible = r.possible == true,
                    categoryName = r.categoryName, category = r.category, dispel = r.dispel,
                    at = r.at, startedAt = r.startedAt, span = finish - min(now, r.startedAt or now),
                    opensAt = r.opensAt, closesAt = r.closesAt, cueLead = r.cueLead, holdUntil = r.holdUntil,
                    countdownAt = r.countdownAt, currentOnly = r.currentOnly,
                    timeline = true, estimated = r.estimated == true, priority = 0 }
            end
        end
        table.sort(rows, Earlier)
    end
    Render(live, "timeline", now, true, why)
    SyncClock(now)
end

function Alerts.TargetIcon(item, id)
    if not item.targetSpans then return item.icon end
    if (_G.issecretvalue and _G.issecretvalue(id)) or not id or not item.targetSpans[id] then return end
    local spell = YUI.API and YUI.API.Spell
    if spell and spell.GetTexture then
        local ok, icon = pcall(spell.GetTexture, id)
        if ok then return icon end
    end
end

-- 预览模拟当前角色被点名，不查询当前施法目标或团队成员。
function View:PreviewTarget(item, visual, decorate)
    if not (item and item.castTarget and visual) or visual.targetMode == "off" then return end
    local spell, id = item.name
    if item.targetSpans then
        for key in pairs(item.targetSpans) do if not id or key < id then id = key end end
        local api = HUD.RaidAPI
        spell = api and api.SpellName and api.SpellName(id)
        if not spell then
            local boss = HUD.RaidCatalog:GetBoss(item.boss)
            for _, timer in ipairs(boss and boss.timers or {}) do
                if timer.id == id then spell = timer.name; break end
            end
        end
        -- 少数点名没有独立计时条，客户端尚未给出法术名时仍可比较显示效果。
        if not spell then spell = T("targetSample") end
    end
    local text, icon = PlayerTarget(item, spell, visual.targetMode), Alerts.TargetIcon(item, id)
    if decorate then return Alerts.TargetCaption(icon, text) end
    return text, icon
end
local function DemoRow(kind, item, left, now, layer, opts, visual)
    local rows = (layer or preview).rows[kind]
    local span = kind == "cast" and 3 or kind == "timeline" and left or max(8, left + 1)
    -- 实战剩余时间已包含重砸，只有预览需要把引导和后摇相加。
    if kind == "ring" and item.impactDelay and item.duration then
        span = item.duration + item.impactDelay
        left = span
    elseif kind == "ring" and item.kind == "ring" and (SoulRing(item) or RingInstruction(item)) then
        local duration = item.source == "timer" and item.lead or item.duration
        if duration and duration > 0 then left, span = duration, duration end
    end
    if kind == "alert" then
        visual = visual or HUD.RaidSettings:Visual(item, true)
        local lead = visual and visual.lead or item.lead
        if item.source == "timer" and lead and lead > 0 then left, span = lead, lead end
    end
    local row = Record(kind, item, item.uid, now + left, span, opts, visual)
    if kind == "alert" and item.castTarget and not row.targetMode then
        local example, icon = View:PreviewTarget(item, visual)
        if example then
            row.text, row.targetMode, row.icon = example, visual.targetMode or "emphasize", icon
            row.smallText = visual.view ~= "alert" or SmallAlert(item, visual)
        end
    end
    if kind == "timeline" then
        row.timeline = true
        if item.id then row.occurrence = 1 end
        row.window = TimelineWindow(item.window)
    end
    rows[#rows + 1] = row
    return row
end
local function PreviewExtraTimer(item)
    local key = item.boss == 3491 and "slam" or item.boss == 3488 and "enrage"
    if not key or item.key == key then return end
    local extra = HUD.RaidCatalog:Get("3052." .. item.boss .. "." .. key)
    return extra and HUD.RaidSettings:Visual(extra, true).on
end
local function TimelineExamples(boss, item, now, layer)
    local shown, loop = 0, 0
    local extra = boss.boss == 3491 and "slam" or boss.boss == 3488 and "enrage"
    local solo = extra and item.key == extra
    local include = PreviewExtraTimer(item)
    for _, timer in ipairs(boss.timers) do
        -- 单项小样只演示自身。总时间轴按草稿开关决定是否加入它。
        local separate = extra and timer.key == extra
        if separate and (solo or include) or not separate and not solo then
            local mechanism
            for _, candidate in ipairs(boss.items) do
                if candidate.key == timer.itemKey then mechanism = candidate; break end
            end
            local first = timer.times and timer.times[1] or timer.first
            if timer.requiresAnchor and timer.anchorIDs then
                for _, anchor in ipairs(boss.timers) do
                    if anchor.id == timer.anchorIDs[1] and anchor.first then
                        first = anchor.first + (timer.anchorDelay or first)
                        break
                    end
                end
            end
            local row = DemoRow("timeline", { uid = timer.key, id = timer.id, name = timer.name or (mechanism and mechanism.name) or item.name,
                categoryName = timer.categoryName, category = timer.category, dispel = timer.dispel, window = timer.window,
                icon = timer.icon or (mechanism and mechanism.icon) or item.icon }, first or 5.6 + shown * 6.5, now, layer)
            if first and first > 0 then
                row.example, row.first, row.origin, row.estimated = timer, first, now, true
                row.window = timer.firstWindow
                loop = max(loop, first)
            end
            shown = shown + 1
        end
    end
    local rows = (layer or preview).rows.timeline
    for _, row in ipairs(rows) do row.loop = loop end
    table.sort(rows, Earlier)
end
local function LoopSamples(rows, kind, elapsed, now)
    for _, row in ipairs(rows) do
        if row.at then
            row.period = kind == "timeline" and #rows * 6.5 or kind == "alert" and not row.countdown and 3 or row.span
            row.at = row.at - elapsed
            if row.example then row.origin = now - elapsed end
            if row.example and (row.example.firstLate or row.example.repeatLate) then
                NextExample(row, now)
            else
                AdvanceSample(row, now)
            end
            -- 尚未播放的静态布局以半条展示材质。暂停后保留真正的进度。
            if row.timeline and elapsed == 0 and rows == preview.rows.timeline and not Moving(kind) then
                row.span = ((row.closesAt or row.at) - now) * 2
            end
        end
    end
    if kind == "timeline" then table.sort(rows, Earlier) end
end

-- The inspector owns a single, mouse-transparent miniature. It shares
-- rendering and deadlines with the canvas but cannot emit combat events.
function View:ClearMechanismPreview(parent)
    if not sample.parent or parent and parent ~= sample.parent then return end
    Clear(sample)
    sample.parent, sample.item, sample.cfg, sample.kind = nil, nil, nil, nil
    SyncClock()
end
local HideSample = Guarded(function(parent) View:ClearMechanismPreview(parent) end)
function View:PreviewMechanism(parent, item, vis, cfg)
    if Faulted() then return false end
    local kind = vis and vis.view
    if not (parent and parent:IsVisible() and item and capacity[kind]) then
        self:ClearMechanismPreview(parent)
        return false
    end
    self.stopped = nil
    cfg = cfg or HUD.RaidSettings:Read(true).layout[kind]
    local width, height = parent:GetWidth(), parent:GetHeight()
    local includeExtra = kind == "timeline" and PreviewExtraTimer(item)
    local same = sample.parent == parent and sample.item == item and sample.kind == kind and sample.includeExtra == includeExtra
        and sample.targetMode == vis.targetMode
        and (kind ~= "alert" or sample.smallText == vis.smallText and sample.lead == vis.lead)
    if same and sample.cfg == cfg and sample.width == width and sample.height == height then return true end
    local now = Now()
    if not same then
        Clear(sample)
        if sample.host ~= parent then
            if parent.HookScript then parent:HookScript("OnHide", HideSample) end
            for _, tile in pairs(sample.tiles) do tile.frame:SetParent(parent) end
            sample.host = parent
        end
        sample.parent, sample.item, sample.kind, sample.includeExtra = parent, item, kind, includeExtra
        sample.smallText, sample.lead, sample.targetMode = vis.smallText, vis.lead, vis.targetMode
        local boss = HUD.RaidCatalog:GetBoss(item.boss)
        if kind == "timeline" and boss and boss.timers and boss.timers[1] then
            TimelineExamples(boss, item, now, sample)
        else
            DemoRow(kind, item, kind == "cast" and 2.3 or kind == "alert" and 3 or 5.6, now, sample, nil, vis)
        end
        LoopSamples(sample.rows[kind], kind, 0, now)
    end
    sample.cfg, sample.width, sample.height = cfg, width, height
    Render(sample, kind, now)
    SyncClock(now)
    return true
end

-- 组预览用本首领已开启的其他机制补充小字，单项卡片仍只预览自身。
local function AlertExamples(item, byKind, left, now)
    local large, small = byKind.largeAlert, byKind.smallAlert
    if SmallAlert(item, HUD.RaidSettings:Visual(item, true)) then small = item else large = item end
    DemoRow("alert", large or { uid="largeSample", name=T("alert"), voice=T("largeSample") }, left, now)
    if not small and byKind.attunement and byKind.attunement ~= large then
        DemoRow("alert", byKind.attunement, left, now, preview, {moveHint=true})
    else
        DemoRow("alert", small or { uid="smallSample", name=T("smallSample"), smallText=true }, left, now)
    end
    for _, other in ipairs(byKind) do
        if #preview.rows.alert >= capacity.alert then break end
        if other ~= small and other ~= large then DemoRow("alert", other, left, now) end
    end
end
BuildPreview = function(now)
    preview.staticAt = now
    local catalog = HUD.RaidCatalog
    local boss = catalog and catalog:GetBoss(View.demoBoss)
    if not (boss and preview.config) then Clear(preview); View.animate = false; return end
    Clear(preview, true)
    local enabled, byKind = {}, {}
    local focus = View.focus and catalog:Get(View.focus)
    local focusView
    for _, item in ipairs(boss.items) do
        local visual = HUD.RaidSettings:Visual(item, true)
        if item == focus then focusView = visual end
        if visual.on and Attunement(item) then byKind.attunement = item end
        if visual.on and (not View.full or preview.config.layout[visual.view].show) then
            byKind[visual.view] = byKind[visual.view] or item
            if visual.view == "alert" then
                local key = SmallAlert(item, visual) and "smallAlert" or "largeAlert"
                byKind[key] = byKind[key] or item
                if key == "smallAlert" then byKind[#byKind+1] = item end
            end
            if item.kind ~= "timeline" then enabled[#enabled + 1] = item end
        end
    end
    local fallback = enabled[1]
    if View.full then
        local sample = focusView and focus
        if not sample and #enabled > 0 then
            View.sampleIndex = (View.sampleIndex or 0) % #enabled + 1
            sample = enabled[View.sampleIndex]
        end
        local vis = sample and HUD.RaidSettings:Visual(sample, true)
        local kind = vis and vis.view or "alert"
        local shown = vis and vis.on and preview.config.layout[kind].show
        if shown and kind == "timeline" and boss.timers and boss.timers[1] then
            TimelineExamples(boss, sample, now)
        elseif shown and kind == "alert" and focus and sample.castTarget then
            DemoRow("alert", sample, 5.6, now, preview, nil, vis)
        elseif shown and kind == "alert" then AlertExamples(sample, byKind, 5.6, now)
        elseif shown then DemoRow(kind, sample, kind == "cast" and 2.3 or 5.6, now)
        else
            preview.rows[kind][1] = { placeholder = true, name = T(sample and "disabled" or "empty") }
        end
        if kind ~= "timeline" and byKind.timeline and boss.timers and preview.config.layout.timeline.show then
            TimelineExamples(boss, byKind.timeline, now)
        end
        View.previewEnd = shown and kind == "ring" and preview.rows.ring[1].at or now + (kind == "cast" and 2.3 or 5.6)
        if shown and kind ~= "alert" and focus and sample.castTarget and vis.targetMode ~= "off"
            and preview.config.layout.alert.show then
            DemoRow("alert", sample, View.previewEnd - now, now, preview, nil, vis)
        elseif shown and kind ~= "alert" and byKind.alert and not (focus and sample.castTarget) then
            AlertExamples(byKind.alert, byKind, View.previewEnd - now, now)
        end
        if preview.rows.timeline[1] and not preview.rows.timeline[1].placeholder then
            LoopSamples(preview.rows.timeline, "timeline", View.playStart and max(0, now - View.playStart) or 0, now)
        end
        for _, k in ipairs(kinds) do Render(preview, k, now) end
        if not shown and (focusView or not fallback) and not preview.rows.timeline[1] then
            View.animate = false
        end
        return
    end
    local visibleClock = false
    local elapsed = View.playStart and max(0, now - View.playStart) or View.pausedElapsed or 0
    for _, kind in ipairs(kinds) do
        local preferred = byKind[kind]
        if kind == "alert" and not preferred then
            for _, candidate in ipairs(enabled) do
                if candidate.key == "mycosis" or candidate.key == "fixate" then
                    preferred = candidate
                    break
                end
            end
        end
        local item = focusView and focusView.view == kind and focus or preferred
        local disabled = focusView and focusView.view == kind and not focusView.on
        -- The selected group is a layout sample, including when the user
        -- has muted every mechanic. Full-screen playback still obeys switches.
        if View.anchoring or View.solo and Editing(kind) then
            disabled = false
            if not item then
                for _, candidate in ipairs(boss.items) do
                    if HUD.RaidSettings:Visual(candidate, true).view == kind then item = candidate; break end
                end
                item = item or fallback or boss.items[1]
            end
        end
        item = item or fallback
        if disabled or not item then
            preview.rows[kind][1] = { placeholder = true, name = T(disabled and "disabled" or "empty") }
        elseif kind == "alert" then AlertExamples(item, byKind, 3, now)
        else DemoRow(kind, item, kind == "cast" and 2.3 or 5.6, now) end
        if item and not disabled and kind == "timeline" then
            -- Use the boss' own timer names and icons. The sample offsets live only in the editor.
            local rows = preview.rows.timeline
            if (byKind.timeline or View.anchoring or View.solo and Editing(kind)) and boss.timers and boss.timers[1] then
                rows[1] = nil
                TimelineExamples(boss, item, now)
            else
                for _, other in ipairs(enabled) do
                    if other ~= item and #rows < 3 then DemoRow(kind, other, 5.6 + #rows*6.5, now) end
                end
            end
        elseif item and not disabled and kind == "aura" then
            for _, other in ipairs(enabled) do
                if other ~= item and HUD.RaidSettings:Visual(other, true).view == "aura" then
                    DemoRow(kind, other, 8.6, now)
                    break
                end
            end
        end
        if not View.solo or View.selected == kind then
            LoopSamples(preview.rows[kind], kind, elapsed, now)
            visibleClock = visibleClock or item and not disabled and (preview.config.layout[kind].show or Editing(kind))
        end
        Render(preview, kind, now)
    end
    if not visibleClock then View.animate = false end
end

local eventOptions = { unit = "player", moduleId = HUD.PRODUCT_ID, traceName = "YHUD.RaidView.Aura" }
local function SnowEnabled(ctx, item)
    local visual = AlertVisual(ctx, item)
    return visual and visual.view == "alert"
end
local function ApplySnowTarget(snow, unit)
    -- 首领可能仍选中坦克。接口缺失时保留普通提示，绝不用当前选中者代替。
    local mine = _G.PlayerIsSpellTarget(unit)
    snow.large.frame:SetAlphaFromBoolean(mine, 1, 0)
    snow.small.frame:SetAlphaFromBoolean(mine, 0, 1)
end
-- 目标提示不排队，也不能覆盖已经确认的本人提醒（包括使用自定义 key 的提醒）。
local function TargetConflict(uid, now)
    for _, row in ipairs(live.rows.alert) do
        if (not row.at or row.at > now) and row.uid == uid then
            return row
        end
    end
end
-- true 只表示接管了视觉提醒。本人判定留在原生透明度里，不作为语音或逻辑依据。
function View:ShowSnowballTarget(item, unit, seconds)
    local ctx, api = self.ctx, HUD.RaidAPI
    if self.stopped or Faulted() or not Visible(live) or ctx.map ~= 3052 or ctx.boss ~= 3491
        or not item or item.boss ~= ctx.boss or item.key ~= "snowball" or not SnowEnabled(ctx, item)
        or not _G.UIParent:IsVisible() then return false end
    if type(seconds) ~= "number" or not (seconds > 0 and seconds < math.huge) then return false end
    local rows, now = live.rows.alert, Now()
    local row = TargetConflict(item.uid, now)
    if row and not row.snowHint then return false end
    if not row then
        row = Record("alert", item, item.uid, now + seconds, seconds, nil, HUD.RaidSettings:Visual(item, false))
        row.priority = -2
        row.snowHint = { item=item, icon=item.icon, name=item.name, text=T("snowHint"), smallText=true }
        rows[#rows + 1] = row
        Render(live, "alert", now)
        SyncClock(now, nil, row)
        local tile = live.tiles.alert
        if not (tile and tile.snow and tile.snow.active == row) then
            -- 满行时没有执行目标判定，不能留下等待补位的普通提示。
            RemoveAlert(row)
            return false
        end
    end
    -- 同次的普通提示不撤销已交给原生层的目标。目标变化只更新两层透明度。
    self:RefreshSnowballTarget(api and api.Public and api.Public(unit))
    return true
end
function View:RefreshSnowballTarget(unit)
    local snow = live.tiles.alert and live.tiles.alert.snow
    if snow and snow.active and type(unit) == "string" and unit ~= "" then
        if _G.PlayerIsSpellTarget and pcall(ApplySnowTarget, snow, unit) then
            snow.large.frame:Show()
        else
            snow.large.frame:Hide()
            snow.small.frame:SetAlpha(1)
        end
    end
end
local function GazeEnabled(ctx, item)
    local visual = AlertVisual(ctx, item)
    local group = visual and live.config.layout[visual.view or item.kind]
    if group and group.show and visual.targetMode ~= "off" then
        return visual.targetMode or "emphasize", visual.view == "alert" and not SmallAlert(item, visual)
    end
end
-- 受限姓名、职业、技能名只在当前绘制调用中传给原生接口。不读回文本或宽度。
local function ColorTarget(unit, name)
    local color = _G.C_ClassColor.GetClassColor(_G.UnitSpellTargetClass(unit))
    if color then return color:WrapTextInColorCode(name) end
end
local function PaintGaze(tile, item, mode, unit, name, rawID, rawSpell)
    local secret = _G.issecretvalue
    if not secret(name) and (type(name) ~= "string" or name == "") then return false end
    local spell = item.name
    if secret(rawSpell) then
        spell = rawSpell
    elseif secret(rawID) then
        -- 身份被隐藏时由游戏给出真实名称，不能将候选技能的名称硬套给目标。
        spell = _G.C_Spell.GetSpellName(rawID)
        if not secret(spell) and (type(spell) ~= "string" or spell == "") then return false end
    elseif item.targetSpans then
        if not rawID or not item.targetSpans[rawID] then return false end
        spell = HUD.RaidAPI.SpellName(rawID)
        if not spell then return false end
    end
    local label = tile.gaze
    if _G.UnitSpellTargetClass and _G.C_ClassColor and _G.C_ClassColor.GetClassColor then
        local ok, colored = pcall(ColorTarget, unit, name)
        if ok and (secret(colored) or type(colored) == "string" and colored ~= "") then name = colored end
    end
    local gaze = item.id == 1308207
    local format = T(gaze and "gazeTarget" or "castTarget")
    local icon = Alerts.TargetIcon(item, rawID)
    if mode ~= "self" then
        local caption = Alerts.TargetCaption(icon, format)
        if gaze then label:SetFormattedText(caption, name)
        else label:SetFormattedText(caption, spell, name) end
    end
    if mode == "all" then return true end
    if _G.PlayerIsSpellTarget and label.SetAlphaFromBoolean then
        local ok, mine = pcall(_G.PlayerIsSpellTarget, unit)
        if ok and (secret(mine) or type(mine) == "boolean") then
            if not tile.gazeMine then
                tile.gazeMine = Label(tile.frame, 20)
                tile.gazeMine:Hide()
            end
            -- 只组合公开格式串。受限姓名和技能名直接交给原生文字控件。
            local caption = Alerts.TargetCaption(icon, T("castMine"):format(format))
            if gaze then tile.gazeMine:SetFormattedText(caption, name)
            else tile.gazeMine:SetFormattedText(caption, spell, name) end
            tile.gazeMine:SetAlphaFromBoolean(mine, 1, 0)
            label:SetAlphaFromBoolean(mine, 0, 1)
            tile.mine = true
            return true
        end
    end
    return mode ~= "self"
end
function View:ShowCastTarget(item, unit, seconds, name, rawID, rawSpell, personal)
    local ctx, api = self.ctx, HUD.RaidAPI
    if self.stopped or Faulted() or not Visible(live) or not item or item.boss ~= ctx.boss
        or not item.castTarget or not _G.UIParent:IsVisible()
        or not (api and api.Public and api.Hostile and _G.issecretvalue)
        or not (seconds and seconds > .05 and seconds < math.huge) then return false end
    local mode, large = GazeEnabled(ctx, item)
    if not mode then return false end
    unit = api.Public(unit)
    if type(unit) ~= "string" or unit == "" or not api.Hostile(unit) then return false end
    local now = Now()
    if TargetConflict(item.uid, now) then return false end
    local tile = Tile(live, "alert")
    local gazeTarget = Alerts.Acquire(tile, now)
    if not gazeTarget then return false end
    local ok, painted = pcall(PaintGaze, gazeTarget, item, mode, unit, name, rawID, rawSpell)
    if not ok or not painted then ClearGaze(gazeTarget); return false end
    gazeTarget.item, gazeTarget.at, gazeTarget.mode = item, now + seconds, mode
    gazeTarget.large = large
    gazeTarget.priority = personal and 2 or -2
    gazeTarget.uid, gazeTarget.key = item.uid, item.uid
    live.rows.alert[#live.rows.alert + 1] = gazeTarget
    Render(live, "alert", now)
    SyncClock(now, nil, gazeTarget)
    return gazeTarget.item ~= nil
end
-- 同条转目标只改原行，公开的本人判定可更新优先级，保留入场动画和到期时间。
function View:RefreshCastTarget(item, unit, name, id, spell, personal)
    local gazeTarget = Alerts.FindTarget(live.tiles.alert, item)
    if not gazeTarget then return false end
    local mine = gazeTarget.mine
    gazeTarget.mine = nil
    local ok, painted = pcall(PaintGaze, gazeTarget, item, gazeTarget.mode, unit, name, id, spell)
    if not ok or not painted or mine and not gazeTarget.mine then return false end
    if personal ~= nil then gazeTarget.priority = personal and 2 or -2 end
    if not mine and gazeTarget.mine then Render(live, "alert", Now()) end
    return true
end
function View:HideCastTarget(item)
    local target = Alerts.FindTarget(live.tiles.alert, item)
    if target then
        ClearGaze(target)
        Render(live, "alert", Now())
        SyncClock()
    end
end
function View:ShowGazeTarget(item, unit)
    local ctx, api = self.ctx, HUD.RaidAPI
    if not ctx or ctx.map ~= 3052 or ctx.boss ~= 3489 or not item or item.key ~= "fixate"
        or not (api and api.SpellTargetName and GazeEnabled(ctx, item)) or not Visible(live)
        or not _G.UIParent:IsVisible() or TargetConflict(item.uid, Now()) then return false end
    unit = api.Public(unit)
    if type(unit) ~= "string" or not api.Hostile(unit) then return false end
    return self:ShowCastTarget(item, unit, 3, api.SpellTargetName(unit))
end
local function AuraVisual(ctx, item)
    if ctx.dead or item.source ~= "aura" or item.unit and item.unit ~= "player" then return end
    local visual = RoleVisual(ctx, item.targetOwner or item)
    -- 改到其他组件的提醒由机制层负责。点名交接和夺魂圆环仍可使用本人图标。
    if visual and (visual.view == "aura" or item.targetOwner or visual.view == "ring" and SoulRing(item)) then
        return visual
    end
end
local function TankAuraEnabled(ctx, item)
    if ctx.dead or ctx.role ~= "T" or not (ctx.otherTanks and ctx.otherTanks[1]) or not live.config.layout.aura.show then return false end
    local choice = RoleVisual(ctx, item)
    return choice and choice.on and choice.view == "aura"
end
-- 开读与命中同号的单体法术沿用点名所属项目的开关。只扩展本人图标，不加入机制或计时目录。
local iconLists = {}
local function AuraItems(encounter)
    local owner
    for _, item in ipairs(encounter.items) do
        if item.targetDebuffs then owner = item; break end
    end
    if not owner then return encounter.items end
    local cached = iconLists[owner]
    if cached and cached.source == encounter.items then return cached end
    local items, complete = { source = encounter.items }, true
    for i, item in ipairs(encounter.items) do items[i] = item end
    local spell = YUI.API and YUI.API.Spell
    for id in pairs(owner.targetDebuffs) do
        local api = HUD.RaidAPI
        local name = api and api.SpellName and api.SpellName(id)
        local icon = name and spell and spell.GetTexture and api.Number(spell.GetTexture(id))
        if name and icon and icon > 0 and owner.targetSpans[id] then
            items[#items+1] = { id=id, ids={id}, uid=owner.uid .. ":" .. id, kind="aura", source="aura",
                map=owner.map, boss=owner.boss, name=name, icon=icon, targetOwner=owner, targetIcon=true,
                dispel=owner.boss == 3341 and "Magic" or nil }
        else complete = false end
    end
    if complete then iconLists[owner] = items end
    return items
end
function View:TargetDebuff(owner, id)
    for _, obs in ipairs(self.observers) do
        if obs.item.targetOwner == owner and obs.item.id == id then return obs.item end
    end
end
-- 在首领、职责或方案变化时判断整体资格，受限施法无法按单个技能匹配开关。
local function HasCastVisual(ctx, encounter)
    if not encounter or encounter.map ~= ctx.map then return false end
    for _, item in ipairs(encounter.items) do
        if item.source == "cast" or item.castIDs and item.source ~= "unavailable" then
            local visual = RoleVisual(ctx, item)
            if visual and visual.on and (visual.view or item.kind) == "cast" then return true end
        end
    end
    return false
end
-- 根须、奥术绽放、瘴气和虫群都有外来来源样本，不能要求有首领或职责标记。
-- 仅用于本人受限减益。副坦按各自的目录设置，古树的自身和外来效果单独处理。
local hyjalLanes = {
    [3337]=true, [3339]=true, [3340]=true, [3341]=true, [3343]=true,
    [3345]=true, [3346]=true, [3347]=true, [3348]=true, [3349]=true,
}
-- 每场只保这一项的兜底资格。同场的其他减益及同名地面效果不继承优先级。
local externalPriority = { [3337]=1250381, [3339]=1313330, [3345]=1298627, [3347]=1289133 }
local function HyjalExternal(ctx)
    return ctx and (hyjalLanes[ctx.boss] or ctx.boss == 3344 and View.native.all ~= nil)
end
local function NativeKey(item, ids, encounter)
    if item.stacks or item.helpful then return end
    if encounter and encounter.practice then
        if encounter.probe == "external" then return "external", "external" end
        if encounter.probe == "role" then return "shared", "encounter" end
    end
    local exact = Unit and Unit.IsAuraNeverSecret
    if exact then
        for i = 1, #ids do
            if not Unit.IsAuraNeverSecret(ids[i]) then exact = false; break end
        end
    end
    if exact then return item.uid, "exact" end
    -- 自身来源与外来来源互斥。可选的梦境只占一格，不挤占吐息和荆棘。
    if item.personalDebuff then return "personal", "personal" end
    if item.mixedDebuffs then return "all", "all" end
    if item.externalDebuff then return "hyjalExternal", "external" end
    if item.id == 1258971 or item.dispelType == "Disease" then return "disease", "dispel" end
    if item.isBossAura == true then return "boss", "boss" end
    -- 独立预热两种不可变筛选条件，同一副本跨首领时不改原生容器。
    if encounter and hyjalLanes[encounter.boss] then return "hyjalExternal", "external" end
    if encounter and encounter.externalDebuffs then return "external", "external" end
    return "shared", "encounter"
end
local function NativeInitializer(entry, item)
    -- The native button and its regions must never enter GUI2's theme/owner
    -- registries. Bind once while Blizzard permits initialization.
    local label = entry.label
    local formatter = GUI.GetDurationTextFormatter and GUI:GetDurationTextFormatter(10)
    local function Font(region, size, cfg, part)
        local spec = cfg.texts and cfg.texts[part]
        size = spec and spec.size or size
        if GUI.ApplyFontAppearance then
            GUI:ApplyFontAppearance(region, { size = size, maxSize = 48, font = spec and spec.font or "default",
                outline = cfg and cfg.outline or "outlineShadow" })
        else
            region:SetFont(GUI:GetFont("font.family.body"), size, "OUTLINE")
        end
        if spec and spec.color then region:SetTextColor(RGB(spec.color)) end
    end
    local function Initialize(button)
        -- Older Core silently skipped a binding if the setter was absent.
        if type(button.SetIcon) ~= "function" or type(button.SetDurationCooldown) ~= "function"
            or type(button.SetApplicationCount) ~= "function" or type(button.SetDurationText) ~= "function" then
            error("player-harmful-bind-failed")
        end
        local cfg = entry.appearance
        local _, h = AuraSize(cfg)
        local w = entry.cellWidth
        local size = cfg.iconSize or 45
        button:SetSize(w, h)
        local icon = Icon(button, size)
        icon:SetPoint("TOP")
        local cd = _G.CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
        cd:SetAllPoints(icon)
        cd:SetDrawEdge(false)
        cd:SetHideCountdownNumbers(true)
        cd:EnableMouse(false)
        local overlay = _G.CreateFrame("Frame", nil, button)
        overlay:SetAllPoints(icon)
        overlay:EnableMouse(false)
        overlay:SetFrameLevel(cd:GetFrameLevel() + 1)
        local slot = { frame = button, edge = overlay, icon = icon, iconSize = size, cooldown = cd }
        SkinIcon(slot, cfg, size, true)
        IconBorder(slot, AuraTint(cfg, entry.dispel, slot.recipe))
        if slot.border ~= "none" and cfg.colorByType ~= false and HUD.RaidAPI and HUD.RaidAPI.BindDispelBorder then
            HUD.RaidAPI.BindDispelBorder(button, slot.rim, slot.lines, dispelColors, { RGB(cfg.color or "#ffd773") })
        end
        local timer = overlay:CreateFontString(nil, "OVERLAY")
        Font(timer, min(22, max(11, floor(size * .39))), cfg, "timer")
        timer:SetPoint("BOTTOMRIGHT", -1, 1)
        local count = overlay:CreateFontString(nil, "OVERLAY")
        Font(count, 13, cfg, "count")
        count:SetPoint("TOPLEFT", 1, -1)
        if entry.tank or cfg.detail and entry.mode == "exact" then
            local caption = button:CreateFontString(nil, "OVERLAY")
            Font(caption, 13, cfg, "detail")
            caption:SetWordWrap(false)
            caption:SetText(label)
            caption:SetPoint("TOP", icon, "BOTTOM", 0, -3)
        end
        return { icon = icon, durationCooldown = cd, applicationCount = count,
            durationText = formatter and { target = timer, options = { textFormatter = formatter } } or timer }
    end
    -- 海山的独立格和备用栏由适配层隔离绑定异常，保留仍能工作的其他栏。
    if entry.tank or entry.key == "all" or entry.key ~= "shared" and HyjalExternal(item) then return Initialize end
    local guarded = Guarded(Initialize, true)
    if entry.key ~= "shared" then return guarded end
    -- 共享栏跨场复用，按实际初始化时的场次判断，不能固化成首次预热的首领。
    return function(button)
        local ctx = View.ctx
        if HyjalExternal(ctx) or ctx and ctx.map == 2981 and not ctx.boss then return Initialize(button) end
        return guarded(button)
    end
end
-- The flags belong to the adapter handle. Never inspect the native button
-- pool, even when a legacy Core reports a late failure without a callback.
local function HealthyHandle(entry)
    local handle = entry and entry.handle
    if not handle or not (handle.bindingFailed or handle.initializerFailureCode) then return handle end
    entry.parent:Hide()
    Unit.ReleaseFilteredAuraDisplay(handle)
    entry.handle, entry.spec.parked = nil, nil
    entry.reason, entry.shown = "player-harmful-bind-failed", false
    if entry.tank then entry.failed = true end
    View.prewarmPending = true
    View.nativeCount = View.nativeCount - 1
end
local function ParkEntry(entry)
    entry.parent:Hide()
    entry.shown, entry.attempt = false, nil
    if HealthyHandle(entry) then
        Unit.ReleaseFilteredAuraDisplay(entry.handle)
        entry.spec.parked = entry.handle
        entry.handle = nil
        View.nativeCount = View.nativeCount - 1
    end
end
local function PrepareNative(key, mode, item, ids, token, tankSlot)
    if not key then return end
    local entry = View.native[key]
    if entry and token and entry.handle and entry.handle.unit ~= token then ParkEntry(entry) end
    if entry and (HealthyHandle(entry) or entry.attempt == View.prewarmPass) then return end
    if not entry then
        local parent = GUI:CreateFrame(_G.UIParent, { width = 1, height = 1, mouse = false,
            hidden = true, strata = "HIGH", level = 18 })
        local look = live.config.layout.aura
        local label = mode == "exact" and item.name or nil
        if token then
            -- Always identify the other tank, even with optional captions off.
            label = mode == "exact" and T(tankSlot == 2 and "tankExact2" or "tankExact"):format(item.name)
                or T(tankSlot == 2 and "tankRole2" or "tankRole")
            if not look.detail then
                local copy = {}
                for k, v in pairs(look) do copy[k] = v end
                copy.detail, look = true, copy
            end
        end
        local w, h, cols, gapX, gapY = AuraSize(look)
        -- 副坦外来栏需容纳同时存在的第四项（如撕裂）。仍限预热时配置的一行，不扩充职责栏。
        if token then cols = min(mode == "external" and 4 or 3, cols) end
        if look.detail and label then
            if not View.nativeMeasure then
                View.nativeMeasure = Label(_G.UIParent, 13)
                View.nativeMeasure:Hide()
            end
            Style(View.nativeMeasure, look.outline, nil, look.texts and look.texts.detail)
            w = max(w, TextWidth(View.nativeMeasure, label))
        end
        entry = { parent = parent, key = key, mode = mode, label = label, tank = tankSlot, appearance = look, cellWidth = w,
            dispel = mode == "exact" and item.dispel or mode == "dispel" and "Disease" or nil }
        local anchors = _G.AnchorUtil
        entry.spec = { mode = mode, spellIDs = mode == "exact" and ids or nil,
            excludeSpellIDs = not token and mode ~= "exact" and View.excludeSpellIDs or nil,
            dispelTypes = mode == "dispel" and { Disease = true } or nil,
            maxFrameCount = (mode == "exact" or mode == "personal") and 1 or token and cols
                or (key == "hyjalExternal" or key == "all") and 6 or 3,
            groupLayout = { layoutIndex = 1, elementWidth = w, elementHeight = h,
                elementSpacing = gapX, lineSpacing = gapY, groupSpacing = 0, groupLineSpacing = 0 },
            layout = { axis = anchors and anchors.FlowLayoutAxis and anchors.FlowLayoutAxis.Horizontal, anchorPoint = "TOPLEFT",
                horizontalGrowth = anchors and anchors.FlowDirection and anchors.FlowDirection.Right,
                verticalGrowth = anchors and anchors.FlowDirection and anchors.FlowDirection.Down,
                maximumLineSize = cols * (w + gapX) - gapX },
            initializeFrame = NativeInitializer(entry, item) }
        entry.spec.onBindingFailed = Guarded(function(handle)
            if entry.handle == handle then
                local recover = entry.shown and not entry.tank and HyjalExternal(View.ctx)
                HealthyHandle(entry)
                if entry.activeSlot and View.tanks[entry.activeSlot] == entry then View:TankBindingFailed(entry) end
                if recover then View:RecoverExternal() end
            end
        end)
        View.native[key] = entry
    end
    entry.attempt = View.prewarmPass
    if token then
        local ok, handle, reason = pcall(Unit.CreateRaidHarmfulGroup, entry.parent, entry.spec, token)
        entry.handle, entry.reason = ok and handle or nil, ok and reason or nil
        entry.failed = not entry.handle
    else
        entry.handle, entry.reason = Unit.CreatePlayerHarmfulGroup(entry.parent, entry.spec)
    end
    -- The native provider can call initializeFrame synchronously, before
    -- the adapter has returned its handle to Stop.
    if View.stopped then
        local handle = entry.handle
        entry.handle, entry.spec.parked = nil, nil
        if handle then pcall(Unit.ReleaseFilteredAuraDisplay, handle) end
        return
    end
    if entry.handle then
        local container = entry.handle.container
        if entry.handle ~= entry.spec.parked and container and container.SetEditModePreviewEnabled then
            -- Keep live aura data during edit mode. The native container
            -- owns its event registrations, including the provider switch.
            container:SetEditModePreviewEnabled(false)
        end
        entry.spec.parked = nil
        View.nativeCount = View.nativeCount + 1
    else
        View.prewarmPending = true
    end
end
local function ParkNative()
    for _, entry in pairs(View.native) do ParkEntry(entry) end
    View.nativeCount = 0
end
local function Prewarm(ctx, raid)
    if not (Unit and Unit.CreatePlayerHarmfulGroup and Unit.ReleaseFilteredAuraDisplay) then
        View.prewarmPending = nil
        return
    end
    local security = YUI.API and YUI.API.Security
    if (security and security.InCombatLockdown and security.InCombatLockdown())
        or (Unit and Unit.IsAuraRestricted and Unit.IsAuraRestricted()) then return end
    if not ctx.boss then View.prewarmPending = nil end
    View.prewarmPass = (View.prewarmPass or 0) + 1
    if not View.excludeSpellIDs then
        local excluded = {}
        for _, zone in ipairs(HUD.RaidCatalog.raids) do
            for _, encounter in ipairs(zone.bosses) do
                for _, item in ipairs(AuraItems(encounter)) do
                    if item.source == "aura" and not item.helpful and (not item.unit or item.unit == "player") then
                        for _, id in ipairs(item.ids or { item.id }) do
                            if Unit.IsAuraNeverSecret and Unit.IsAuraNeverSecret(id) then excluded[id] = true end
                        end
                    end
                end
            end
        end
        View.excludeSpellIDs = excluded
    end
    for _, boss in ipairs(raid.bosses) do
        if not ctx.boss or boss.boss == ctx.boss then
            for _, item in ipairs(AuraItems(boss)) do
                local visual = AuraVisual(ctx, item)
                if item.source == "otherTank" and Unit.CreateRaidHarmfulGroup then
                    if TankAuraEnabled(ctx, item) then
                        local exact = NativeKey(item, item.ids) == item.uid
                        local mode = boss.externalDebuffs and "external" or "role"
                        local key = boss.externalDebuffs and "tankExternal" or "tankRole"
                        for i = 1, min(2, #ctx.otherTanks) do
                            local token = ctx.otherTanks[i]
                            if not HUD.RaidAPI.IsOtherTank(token) then
                                View.prewarmPending = true
                            else
                                if exact then
                                    PrepareNative(i == 1 and item.uid or item.uid .. ":2", "exact", item, item.ids, token, i)
                                    if View.stopped then return end
                                end
                                PrepareNative(i == 1 and key or key .. ":2", mode, item, item.ids, token, i)
                                if View.stopped then return end
                            end
                        end
                    end
                end
                if visual then
                    if visual.on and live.config.layout[visual.view].show and live.config.layout.aura.show then
                        local ids = item.ids or { item.id }
                        local key, mode = NativeKey(item, ids, boss)
                        PrepareNative(key, mode, item, ids)
                        if View.stopped then return end
                        if mode == "exact" and externalPriority[boss.boss] == item.id then
                            PrepareNative("hyjalExternal", "external", item, ids)
                            if View.stopped then return end
                            key = "hyjalExternal"
                        end
                        if key == "hyjalExternal" or key == "all" then
                            PrepareNative("shared", "encounter", item, ids)
                            if View.stopped then return end
                        end
                    end
                end
            end
        end
    end
end

function View:RetryPrewarm()
    local ctx = self.ctx
    if not self.prewarmPending or not ctx or ctx.boss or ctx.dead or not live.config then return end
    local raid = HUD.RaidCatalog:GetRaid(ctx.map)
    if raid then Prewarm(ctx, raid) end
end

-- Only public tri-state results cross RaidAPI. Never inspect native child
-- visibility, count, icon, duration or any UNIT_AURA update payload.
local function ExcludesItem(handle, item)
    local excluded = handle and handle.excludedSpellIDs
    if not excluded then return false end
    if not item.ids then return excluded[item.id] end
    for _, id in ipairs(item.ids) do
        if not excluded[id] then return false end
    end
    return true
end
local function NeedsNative(obs)
    if obs.kind == "ring" and SoulRing(obs.item) then
        -- 夺魂仅由机制层读取。可查不代表本次可读，无精确圆环时保留原生筛选。
        if View.soulAbsent and obs.nativeKey ~= obs.item.uid then return false end
        local ring = live.rows.ring[1]
        return not (ring and ring.soulHint)
    end
    return obs.unknown
end
SyncNative = function()
    local shared, disease, boss, external, priority, mixed = false, false, false, nil, false, false
    local preferred, preferredExact
    for _, obs in ipairs(View.observers) do
        if obs.nativeKey and NeedsNative(obs) then
            shared = shared or obs.nativeKey == "shared"
            mixed = mixed or obs.nativeKey == "all"
            if externalPriority[obs.item.boss] == obs.item.id then
                preferred = obs.item
                preferredExact = obs.nativeKey == preferred.uid and HealthyHandle(View.native[obs.nativeKey])
            elseif obs.nativeKey == "hyjalExternal" then
                external = obs.nativeKey
                local id = obs.item.id
                -- 刺穿护甲能和锯齿钩刺重叠。任一仍需外来栏时，另一项公开不能让整栏消失。
                priority = priority or id == 1315237 or id == 1269603 or id == 1327369
                    or id == 1272973 or id == 1271351 or id == 1271352 or id == 1287976 or id == 1288908 or SoulRing(obs.item)
            elseif obs.nativeKey == "external" then external = obs.nativeKey end
            disease = disease or obs.nativeKey == "disease"
            boss = boss or obs.nativeKey == "boss"
        end
    end
    -- 主栏只开一类。可选的自身来源格单独判定，与外来来源栏互斥。
    -- 古树的感染、留痕来自自身，吐息来自外部。仅感染受限时仍用疾病筛选。
    local broad = mixed and "all" or shared and "shared" or external
        or preferred and not preferredExact and "hyjalExternal" or disease and boss and "shared"
        or disease and "disease" or boss and "boss"
    View.blockedLane, View.blockedWhy = nil, nil
    local category = broad and View.native[broad]
    local handle = HealthyHandle(category)
    -- 战斗中只切换已预热的父框。备用栏可能筛掉未标为首领或职责的效果。
    if not handle and (broad == "hyjalExternal" or broad == "all") then
        broad, category = "shared", View.native.shared
        handle = HealthyHandle(category)
    end
    if not handle then
        if broad then
            View.blockedLane = broad
            View.blockedWhy = category and category.reason == "player-harmful-bind-failed" and "failed"
                or View.prewarmPending and "pending" or "unbound"
        end
        return
    end
    -- 精确格不受分类栏满格影响。只有确认排除后才并排，否则普通分类栏退让。
    -- 精确格不可用时才优先保栏，宁可混入其他图标也不撤下仍受限的关键项。
    if preferred then
        if ExcludesItem(handle, preferred) then
            if not external then return end
        elseif preferredExact then
            View.blockedLane, View.blockedWhy = broad, "duplicate"
            return
        else return broad end
    end
    if priority then return broad end
    -- 只按仍在显示的本人减益避重。观测快照可能早于倒计时到期，副坦与本人也可能同号。
    for _, row in ipairs(live.rows.aura) do
        local item = row.item
        if item.source == "aura" and not item.helpful and not ExcludesItem(handle, item)
            and not (category.mode == "external" and row.selfSource == true)
            and not (broad == "disease" and row.dispel and row.dispel ~= "Disease") then
            -- 无法确认公开项是否同属该栏时保留已知图标。只记录外层避重原因。
            View.blockedLane, View.blockedWhy = broad, "duplicate"
            return
        end
    end
    return broad
end
local function PositionNative(entry, index, total, cfg, exactWidth)
    local frame = entry.parent
    -- The flow container grows down and right from its top-left. Reserve a
    -- separate line below any independently confirmed public icons.
    local _, h, cols, gapX, gapY = AuraSize(entry.appearance)
    local w = entry.cellWidth
    local _, publicH, publicCols, _, publicGap = AuraSize(cfg, live.rows.aura)
    local publicLines = ceil(min(8, #live.rows.aura) / publicCols)
    local dx = -w / 2
    local dy = publicLines > 0 and -(publicLines * (publicH + publicGap) + publicGap) / 2 or h / 2
    if entry.tank then
        -- The public icons are centered and player native slots grow down.
        -- Reserve one line above them without querying any native geometry.
        local width = entry.spec.maxFrameCount * (w + gapX) - gapX
        dx = total == 2 and (index == 1 and -width - gapX / 2 or gapX / 2) or -width / 2
        dy = (max(1, publicLines) * (publicH + publicGap) + publicGap) / 2 + h
    elseif entry.mode == "exact" or entry.mode == "personal" then
        local line = floor((index - 1) / cols)
        local n = min(cols, total - line * cols)
        dx = dx + ((index - 1) % cols - (n - 1) / 2) * (exactWidth + gapX)
        dy = dy - line * (h + gapY)
    elseif total > 0 then dy = dy - ceil(total / cols) * (h + gapY) end
    local scale = cfg.size / 100
    local bridge = HUD.LayoutBridge
    local anchor = bridge and bridge.GetRaidAnchor and bridge:GetRaidAnchor("aura", cfg)
    if not anchor then
        dx = _G.UIParent:GetWidth() * cfg.x / (scale * 100) + dx
        dy = -_G.UIParent:GetHeight() * cfg.y / (scale * 100) + dy
    end
    -- 名单重发也会强制刷新。比较实际落点，保留缩放、换行和锚点切换。
    if entry.shown and entry.anchor == anchor and entry.dx == dx and entry.dy == dy
        and entry.scale == scale and entry.opacity == cfg.opacity then return end
    entry.anchor, entry.dx, entry.dy, entry.scale, entry.opacity = anchor, dx, dy, scale, cfg.opacity
    frame:SetScale(scale)
    frame:ClearAllPoints()
    if anchor then
        frame:SetPoint("CENTER", anchor, "CENTER", dx, dy)
    else
        frame:SetPoint("CENTER", _G.UIParent, "TOPLEFT", dx, dy)
    end
    frame:SetAlpha(cfg.opacity / 100)
end
local function DrawTank(force)
    local tanks = View.tanks
    if not (tanks[1] or tanks[2]) then return end
    local cfg = live.config and live.config.layout.aura
    local active = cfg and cfg.show and Visible(live) and not View.ctx.dead
    local total = tanks[1] and tanks[2] and 2 or 1
    for i = 1, 2 do
        local entry = tanks[i]
        if entry then
            local show = active and HealthyHandle(entry) ~= nil or false
            if show and (force or not entry.shown or entry.publicCount ~= #live.rows.aura or entry.total ~= total) then
                PositionNative(entry, entry.tank, total, cfg, 0)
                entry.publicCount, entry.total = #live.rows.aura, total
            end
            if entry.shown ~= show then
                entry.shown = show
                entry.parent:SetShown(show)
                if tanks[i] ~= entry then return end
                if entry.item then View:HostFeedback(entry.item,6,i,entry.parent) end
            end
        end
    end
end

local function TankSlot(item, token, index)
    local native = View.native
    local exact = native[index == 2 and View.tankKey2 or item.uid]
    local external = View.tankExternal
    local broad = external and "tankExternal" or "tankRole"
    local category = native[index == 2 and broad .. ":2" or broad]
    local handle = exact and exact.tank and HealthyHandle(exact)
    if handle and handle.unit == token then return exact end
    -- 战中名单序号可能双向移动。只复用绑定在该单位的预热槽，优先精确筛选。
    local alternate = native[index == 2 and item.uid or View.tankKey2]
    handle = alternate and alternate.tank and HealthyHandle(alternate)
    if handle and handle.unit == token then return alternate end
    handle = HealthyHandle(category)
    if handle and handle.unit == token then return category end
    alternate = native[index == 2 and broad or broad .. ":2"]
    handle = HealthyHandle(alternate)
    if handle and handle.unit == token then return alternate end
    return nil, (exact and exact.failed or category and category.failed) and 256 or 16
end

function View:TankMode(item, token)
    local units = self.ctx and self.ctx.otherTanks
    if not token or not units or not item or item ~= self.tankItem then return 0 end
    local index = units[1] == token and 1 or units[2] == token and 2
    local entry = index and TankSlot(item, token, index)
    return entry and (entry.mode == "exact" and 4 or 8) or 0
end

-- 只看预热绑定和外层显隐，不用受限按钮的数量、层数或位置推断命中。
function View:SetTankFallback(item, token, index)
    if (item and item ~= self.tankItem) or (token and not item) then return 16 end
    if not index and not token then
        for i = 1, 2 do
            if self.tanks[i] then self:SetTankFallback(nil, nil, i) end
        end
        return 16
    end
    local ctx, nextEntry, reason = self.ctx
    local units = ctx and ctx.otherTanks
    index = index or (units and units[2] == token and 2 or 1)
    -- 迟到的旧名单或错误槽位不能撤掉正在显示的另一人。
    if (index ~= 1 and index ~= 2) or (token and (not units or units[index] ~= token)) then return 16 end
    local old = self.tanks[index]
    if token and not ctx.dead and ctx.role == "T" and ctx.boss == item.boss and live.config and live.config.layout.aura.show then
        if old and old.item == item and old.handle and old.handle.unit == token and HealthyHandle(old) then
            nextEntry = old
        else
            nextEntry, reason = TankSlot(item, token, index)
        end
    end
    if old ~= nextEntry then
        if old then
            if old.shown then old.shown = false; old.parent:Hide() end
            if old.item then self:HostFeedback(old.item,6,index,nil,6) end
            old.item, old.activeSlot = nil, nil
        end
        self.tanks[index] = nextEntry
        if nextEntry then nextEntry.item, nextEntry.activeSlot = item, index end
        if nextEntry and live.rows.aura[1] then self:Hide("aura", index == 2 and self.tankKey2 or item.uid) end
        DrawTank(false)
        -- SetShown 可同步触发精确格失效并改走分类栏，返回回调后的最终路径。
        if nextEntry and not self.tanks[index] then reason = 256 end
        nextEntry = self.tanks[index]
    end
    if not nextEntry then
        if item and token then self:HostFeedback(item,6,index,nil,11) end
        return reason or 16
    end
    if not nextEntry.shown then return 128 end
    return nextEntry.mode == "exact" and 4 or 8
end

function View:TankBindingFailed(entry)
    local ctx, item, index = HUD.RaidContext, entry.item, entry.activeSlot
    local token = entry.mode == "exact" and self.ctx and self.ctx.otherTanks[index]
    local route = self:SetTankFallback(item, token or nil, index)
    if route == 16 then route = 256 end
    local obs = ctx and ctx.pull and ctx.pull.swapObserver
    if obs and obs.item == item and obs.slots[index] then obs.slots[index].route = route end
    if ctx and ctx.capture and ctx.RecordTankRoute and item then
        ctx:RecordTankRoute(item, 256, index)
        if route ~= 256 then ctx:RecordTankRoute(item, route, index) end
    end
end

DrawNative = function(broad, force)
    DrawTank(force)
    local cfg = live.config and live.config.layout.aura
    local active = cfg and cfg.show and Visible(live) and not View.ctx.dead
    local category = broad and View.native[broad].handle
    local exactCount, exactWidth = 0, 0
    for _, obs in ipairs(View.observers) do
        local entry = obs.nativeKey and View.native[obs.nativeKey]
        local fallback = NeedsNative(obs)
        if fallback and entry and entry.mode == "personal" then
            entry.overlap = broad and View.native[broad].mode ~= "external" or false
            for _, row in ipairs(live.rows.aura) do
                if row.item.source == "aura" and row.selfSource ~= false and not ExcludesItem(entry.handle, row.item) then
                    entry.overlap = true
                    break
                end
            end
        end
        if fallback and entry and (entry.mode == "exact" and (not broad or ExcludesItem(category, obs.item))
            or entry.mode == "personal" and not entry.overlap) and HealthyHandle(entry) then
            exactCount = exactCount + 1
            exactWidth = max(exactWidth, entry.cellWidth)
            entry.index = exactCount
        end
    end
    for key, entry in pairs(View.native) do
        if not entry.tank then
            local show = active and HealthyHandle(entry) and (broad == key or entry.index ~= nil) or false
            if show then
                if force or not entry.shown or entry.lastIndex ~= entry.index or entry.total ~= exactCount
                    or entry.publicCount ~= #live.rows.aura or entry.exactWidth ~= exactWidth then
                    PositionNative(entry, entry.index or 1, exactCount, cfg, exactWidth)
                    entry.exactWidth = exactWidth
                end
                entry.lastIndex, entry.total, entry.publicCount = entry.index, exactCount, #live.rows.aura
            end
            if entry.shown ~= show then
                entry.shown = show
                entry.parent:SetShown(show)
                if targetIcon.item and (key == "external" and targetIcon.item.personal
                    or (key == "hyjalExternal" or key == "shared") and targetIcon.item.targetOwner) then PlaceTargetIcon() end
            end
            -- 显示父框可能同步触发初始化失败，回调已切到备用栏，不能再套用旧决定。
            if View.stopped or show and not entry.handle and HyjalExternal(View.ctx) then return end
            entry.index = nil
        end
    end
end

-- Record the public decision and the outer host only. Never inspect
-- restricted children to infer which effect the client displayed.
ReportRoutes = function(ctx, broad, now)
    local category = broad and View.native[broad]
    -- SetShown 内同步失败时，恢复回调已上报最终路径，旧栏不能再覆盖它。
    if category and not category.handle and HyjalExternal(View.ctx) then return end
    for _, obs in ipairs(View.observers) do
        if obs.kind == "aura" or obs.kind == "ring" and SoulRing(obs.item) then
            local flag = 1024
            if NeedsNative(obs) then
                local entry = obs.nativeKey and View.native[obs.nativeKey]
                if entry and entry.mode == "exact" and entry.shown then flag = 128
                elseif obs.nativeKey == "personal" then flag = entry and entry.shown and 256 or 512
                elseif obs.nativeKey and category and category.shown and not ExcludesItem(category.handle, obs.item) then flag = 256
                else flag = 512 end
            elseif obs.kind == "ring" and not View.soulAbsent or obs.present and (not obs.ends or obs.ends > now) then flag = 64 end
            local mode, reason
            if flag == 256 then mode = obs.nativeKey == "personal" and "shared" or category.mode == "external" and "external" or broad
            elseif flag == 512 then
                local entry = obs.nativeKey and View.native[obs.nativeKey]
                mode = obs.nativeKey == "personal" and "shared"
                    or entry and entry.mode == "exact" and HyjalExternal(View.ctx) and "exact"
                    or broad or View.blockedLane or entry and entry.mode
                if mode == "hyjalExternal" then mode = "external" end
                if mode == "encounter" then mode = "shared" end
                if mode == "dispel" then mode = "disease" end
                reason = entry and entry.reason == "player-harmful-bind-failed" and "failed"
                    or entry and entry.overlap and "duplicate"
                    or obs.nativeKey ~= "personal" and View.blockedWhy or not Visible(live) and "hidden" or "unbound"
            end
            ctx:RecordAuraRoute(obs.item, flag, mode, reason)
            if ctx.RecordDisplay then
                local entry = category
                if flag == 128 or obs.nativeKey == "personal" then entry = View.native[obs.nativeKey] end
                if flag == 128 or flag == 256 then
                    View:HostFeedback(obs.item,6,0,entry and entry.parent)
                elseif flag == 512 then
                    View:HostFeedback(obs.item,6,0,nil,reason == "hidden" and 2 or 11)
                elseif ctx.capture.hosts then View:HostFeedback(obs.item,6,0,nil,6) end
            end
        end
    end
end
function View:RecoverExternal()
    if not HyjalExternal(self.ctx) or not Visible(live) then return end
    -- 同步回调可能打断布局。备用栏的筛选条件不同，丢弃上一轮还没消费的位置。
    for _, entry in pairs(self.native) do
        if not entry.tank and entry.index then entry.index = nil end
    end
    local broad = SyncNative()
    DrawNative(broad, false)
    local ctx = HUD.RaidContext
    if ctx and ctx.capture and ctx.RecordAuraRoute then pcall(ReportRoutes, ctx, broad, Now()) end
end
-- 圆环由机制层独占读取。公开未命中时不为夺魂额外开启外来栏。
function View:SetSoulPresence(present)
    local absent = present == false
    if (self.soulAbsent == true) == absent then return end
    self.soulAbsent = absent
    -- 新命中将随圆环入场一起重排。
    if not present then self:RecoverExternal() end
end
-- Only an active, exact player read can supply mechanics. Native containers
-- (including shared dispel categories) never provide a presence verdict.
local playerSources = {}
local function ClearPlayerSources()
    for id in pairs(playerSources) do playerSources[id] = nil end
end
function View:PlayerAuraSource(snapshot, id, ids)
    if not self.watching or self.ctx ~= snapshot or self.stopped then return end
    local obs = playerSources[id]
    if not obs then return end
    -- 多编号光环命中第一项就会停止查找。只有整组优先级一致才能共用这次查询。
    if not ids then
        if #obs.ids == 1 then return obs end
        return
    end
    if #obs.ids ~= #ids then return end
    for i = 2, #ids do
        if obs.ids[i] ~= ids[i] then return end
    end
    return obs
end

local function ReadAuras(force)
    local now = Now()
    local ctx = HUD.RaidContext
    local capture = ctx and ctx.capture and not ctx.unknown and ctx
    for _, obs in ipairs(View.observers) do
        local present, ends, stacks, instance, dispel, reason, duration, selfSource
        if obs.readable and obs.kind == "aura" and HUD.RaidAPI and HUD.RaidAPI.Aura then
            present, ends, stacks, instance, dispel, reason, duration, selfSource = HUD.RaidAPI.Aura("player", obs.ids, capture and capture.CaptureAura or nil)
        elseif capture and ctx.pull and ctx.pull.deep and ctx.pull.deep.collect and obs.kind == "aura" then
            -- The native route skipped the Lua read. Record an unknown, never an absence.
            capture.CaptureAura("player", obs.item.id, -1)
        end
        obs.unknown = not obs.readable or obs.kind == "aura" and present == nil
        obs.present = present == true and (not obs.item.stacks or stacks and stacks >= obs.item.stacks)
        obs.ends, obs.count, obs.instance, obs.dispel = ends and ends > 0 and ends or nil, stacks, instance, dispel
        obs.selfSource = selfSource
        if ctx and ctx.pull and ctx.pull.gainSpells and obs.kind == "aura" and obs.readable then
            ctx:ObserveGain(ctx.pull, obs.item.id, present, force)
        end
    end
    -- 同一次快照先收齐变动，再排一次。两项公开减益交替时不能让共享栏短暂接管。
    local rows, changed = live.rows.aura, false
    for _, obs in ipairs(View.observers) do
        if obs.kind == "aura" then
            if obs.present and (not obs.ends or obs.ends > now) then
                if Put("aura", obs.item, obs.item.uid, obs.ends, nil, nil, nil, obs.count, obs.instance, obs.dispel, true, obs.selfSource) then
                    if capture and ctx.RecordIcon then ctx:RecordIcon(obs.item,true,obs.ends,now) end
                    changed = true
                end
            else
                local index = Find(rows, obs.item.uid)
                if index then
                    if capture and ctx.RecordIcon then ctx:RecordIcon(obs.item,false,nil,now) end
                    table.remove(rows, index)
                    changed = true
                end
            end
        end
    end
    if changed then table.sort(rows, Earlier) end
    local broad
    if changed and not force then
        Render(live, "aura", now)
        SyncClock(now)
        if capture then broad = SyncNative() end
    else
        -- SetContext 和关闭设计器会统一渲染实战行；无公开行变化也可能切换原生资格。
        broad = SyncNative()
        DrawNative(broad, force)
    end
    if capture and capture.RecordAuraRoute then pcall(ReportRoutes, capture, broad, now) end
    -- SetContext and editor refreshes are not gameplay events. The initial
    -- snapshot is consumed once when the pull attaches its mechanics.
    if not force and ctx and ctx.pull and ctx.pull.sharedAuraID then
        local obs = View:PlayerAuraSource(ctx.snapshot, ctx.pull.sharedAuraID)
        if obs then ctx:ObservePlayerAura(ctx.pull, obs) end
    end
end
local AuraEvent = Guarded(function()
    if View.watching then ReadAuras(false) end
end)
local viewport = {}
local function Resize()
    if not viewport.active then return end
    if practice.target then ShowPractice() end
    for _, layer in ipairs({live, preview}) do
        for kind, tile in pairs(layer.tiles) do
            if layer.config and tile.frame:IsShown() and View.drag ~= tile.frame then
                Place(tile, layer.config.layout[kind])
            end
        end
    end
    DrawNative(SyncNative(), true)
    if targetIcon.item then PlaceTargetIcon() end
end
local DispatchResize = Guarded(Resize)
local function WatchViewport()
    local on = View.ctx ~= nil or View.edit or View.ghost or false
    if not YUI.Event or viewport.active == on then return end
    if on then
        YUI.Event:On("DISPLAY_SIZE_CHANGED", DispatchResize, viewport)
        YUI.Event:On("UI_SCALE_CHANGED", DispatchResize, viewport)
    elseif viewport.active then YUI.Event:OffOwner(viewport) end
    viewport.active = on
end
local function Watch(on)
    if not YUI.Event or View.watching == on then return end
    if on then YUI.Event:On("UNIT_AURA", AuraEvent, View, eventOptions)
    else YUI.Event:OffOwner(View) end
    View.watching = on
end
function View:Reset()
    if self.stopped or Faulted() then return end
    self.soulAbsent = nil
    live.allowGenericCast = nil
    ClearTargetIcon()
    targetIcon.finished, targetIcon.handoff = nil, nil
    self:SetTankFallback()
    self.tankItem, self.tankKey2, self.tankReversed = nil, nil, nil
    for id in pairs(practice.bindings) do practice.bindings[id] = nil end
    self:SetPracticeTarget(false)
    Watch(false)
    ClearPlayerSources()
    for i = #self.observers, 1, -1 do self.observers[i] = nil end
    Clear(live)
    LiveAxis(11)
    self:DisplayFeedback(nil,Now(),self.ctx and self.ctx.dead and 8 or 6)
    DrawNative(nil, false)
    SyncClock()
end
function View:SetContext(ctx)
    if Faulted() or self.stopped and not ctx then return end
    self.stopped = nil
    local old = self.ctx
    if not ctx or not old or ctx.epoch ~= old.epoch or ctx.map ~= old.map or ctx.boss ~= old.boss
        or ctx.dead and (not old.dead or not ctx.watchRaid) then self:Reset() end
    if not ctx or old and old.map ~= ctx.map then ParkNative() end
    for i = 1, 2 do
        local entry = self.tanks[i]
        if entry and (not ctx or ctx.role ~= "T" or not ctx.otherTanks
            or not entry.handle or entry.handle.unit ~= ctx.otherTanks[i]) then self:SetTankFallback(nil, nil, i) end
    end
    self.ctx = ctx
    ClearPlayerSources()
    WatchViewport()
    local settings, catalog = HUD.RaidSettings, HUD.RaidCatalog
    local previous = live.config
    live.config = ctx and settings and settings:Read(false)
    -- 清场只隐藏外层，已完成的全本预热可跨场复用。换坦、换方案或绑定失败须重试。
    if not ctx then
        self.prewarmPending = nil
    elseif not old or old.map ~= ctx.map or old.role ~= ctx.role or previous ~= live.config
        or (old.otherTanks and old.otherTanks[1]) ~= (ctx.otherTanks and ctx.otherTanks[1])
        or (old.otherTanks and old.otherTanks[2]) ~= (ctx.otherTanks and ctx.otherTanks[2])
        or not ctx.boss and not old.boss then
        self.prewarmPending = true
    end
    if not (live.config and catalog and not ctx.dead) then return end
    if catalog.Ensure then catalog:Ensure() end
    local raid = catalog:GetRaid(ctx.map)
    if not raid then return end
    if ctx.boss or self.prewarmPending then Prewarm(ctx, raid) end
    if self.stopped then return end
    local encounter = ctx.boss and catalog:GetBoss(ctx.boss)
    self.tankExternal = encounter and encounter.externalDebuffs
    live.allowGenericCast = HasCastVisual(ctx, encounter)
    if live.rows.cast[1] == genericCast and not GenericCastEnabled() then
        self:Hide("cast")
    end
    if not encounter then return end
    if targetIcon.item then
        local owner = targetIcon.item.targetOwner or targetIcon.item
        local visual = RoleVisual(ctx, owner)
        if previous ~= live.config or not visual or not visual.on or visual.view ~= owner.kind
            or not live.config.layout[visual.view].show or not live.config.layout.aura.show then ClearTargetIcon() end
    end
    local targets = live.tiles.alert and live.tiles.alert.targets
    if targets then
        for _, slot in ipairs(targets) do
            if slot.item then
                local mode, large = GazeEnabled(ctx, slot.item)
                if mode ~= slot.mode then ClearGaze(slot) else slot.large = large end
            end
        end
    end
    if encounter.practice then
        for _, item in ipairs(encounter.items) do
            if item.testTargetAura then
                local visual = settings:Visual(item, false)
                practice.bindings[item.id] = nil
                if visual.on and live.config.layout.alert.show then
                    local ok, slot = pcall(PreparePractice, item, ctx.epoch)
                    if ok then practice.bindings[item.id] = slot end
                end
            end
        end
        ShowPractice()
    end
    for _, kind in ipairs(kinds) do
        local rows = live.rows[kind]
        for i = #rows, 1, -1 do
            local item = rows[i].item
            if item then
                local visual = settings:Visual(item.targetOwner or item, false)
                local role = visual.roles or item.who
                if not visual.on or not live.config.layout[kind].show or rows[i].snowHint and not SnowEnabled(ctx, item) or
                    rows[i].tank and (visual.view ~= "aura" or ctx.role ~= "T" or not ctx.otherTanks
                        or rows[i].tankUnit ~= ctx.otherTanks[rows[i].tankSlot]) or
                    rows[i].soulHint and visual.view ~= "ring" or
                    rows[i].moveHint and not AlertVisual(ctx, item) or
                    role and role ~= "ALL" and (not ctx.role or not role:find(ctx.role, 1, true)) then
                    table.remove(rows, i)
                end
            end
        end
    end
    for _, obs in ipairs(self.observers) do obs.keep = false end
    local watch, tankItem = false, nil
    for _, item in ipairs(AuraItems(encounter)) do
        if item.source == "otherTank" and TankAuraEnabled(ctx, item) then tankItem = item end
        local visual = AuraVisual(ctx, item)
        if visual then
            if visual.on and live.config.layout[visual.view].show and (not item.targetOwner or live.config.layout.aura.show) then
                local obs
                for _, current in ipairs(self.observers) do
                    if current.item == item then obs = current; break end
                end
                if not obs then
                    obs = { item = item, ids = item.ids or { item.id } }
                    self.observers[#self.observers + 1] = obs
                end
                if obs.kind == "aura" and visual.view ~= "aura" and not item.targetOwner then self:Hide("aura", item.uid) end
                obs.keep, obs.kind = true, item.targetOwner and "aura" or visual.view
                obs.nativeKey = NativeKey(item, obs.ids, encounter)
                local nativeTest = encounter.practice and (encounter.probe == "external" or encounter.probe == "role")
                obs.readable = not nativeTest and (not Unit or not Unit.CanReadPlayerRaidAura or Unit.CanReadPlayerRaidAura(obs.ids))
                if obs.readable and obs.kind == "aura" then
                    watch = true
                    if not item.stacks then playerSources[obs.ids[1]] = obs end
                end
            end
        end
    end
    -- 两个副坦槽共用本场换坦项。本人同号光环或已关闭的旧项目不能接管预热槽。
    if self.tankItem ~= tankItem then
        self:SetTankFallback()
        self.tankItem = tankItem
        self.tankKey2 = tankItem and tankItem.uid .. ":2"
    end
    -- 战中原生标题不能改。公开行沿用预热时的副坦编号，撤销仍按当前名单槽位。
    local tanks = ctx.otherTanks
    local first = tankItem and TankSlot(tankItem, tanks[1], 1)
    local second = tankItem and not first and tanks[2] and TankSlot(tankItem, tanks[2], 2)
    local reversed = first and first.tank == 2 or second and second.tank == 1 or false
    if self.tankReversed ~= reversed then
        self.tankReversed = reversed
        for _, row in ipairs(live.rows.aura) do
            if row.tank then row.name = TankName(row.item, row.tankSlot, reversed) end
        end
    end
    for i = #self.observers, 1, -1 do
        local obs = self.observers[i]
        if not obs.keep then self:Hide("aura", obs.item.uid); table.remove(self.observers, i) end
    end
    Watch(watch)
    ReadAuras(true)
    for _, kind in ipairs(kinds) do Render(live, kind, Now()) end
    SyncClock()
end

-- Drag samples never enter the profile or the saved designer draft. Reuse
-- one row for the whole gesture and repaint only the affected component.
local transient = {}
function View:PreviewLayout(kind, field, value)
    if not Editing(kind) or not preview.config or not capacity[kind] then return false end
    local row = preview.config.layout[kind]
    local geometry = HUD.RaidAppearanceRange and HUD:RaidAppearanceRange(kind, field)
        or kind == "timeline" and HUD.RaidTimelineRange and HUD:RaidTimelineRange(field)
    local glow = field == "glowAppearance"
    local art = kind == "timeline" and (field == "barPalettes" or field == "alertColor")
    if not row or not (geometry or art or glow or field == "texts" or field == "size" or field == "opacity" or field == "x" or field == "y" or field == "color") then
        return false
    end
    if value == nil then
        if preview.tempKind ~= kind then return true end
        preview.tempKind, preview.temp = nil, nil
    else
        if glow then
            value = HUD:NormalizeRaidGlowAppearance(value)
            if not value then return false end
        elseif field == "texts" then
            value = HUD:NormalizeRaidTexts(kind, value)
            if not value then return false end
        elseif field == "barPalettes" then
            if not HUD:IsRaidBarPalettes(value) then return false end
        elseif type(value) ~= type(row[field]) or (field == "color" or field == "alertColor") and not value:match("^#%x%x%x%x%x%x$") then return false end
        if preview.tempKind == kind and transient[field] == value then return true end
        for k in pairs(transient) do transient[k] = nil end
        for k, v in pairs(row) do transient[k] = v end
        if field == "x" or field == "y" then transient.placement = nil end
        transient[field] = value
        if glow then transient.glow = value.style end
        preview.tempKind, preview.temp = kind, transient
    end
    local tile, cfg = preview.tiles[kind], preview.temp or row
    if not (tile and tile.frame:IsShown()) then return true end
    if geometry or art or field == "texts" or kind == "timeline" and (glow or field == "color") then
        Render(preview, kind, Now())
    elseif field == "color" or glow then
        for i, slot in ipairs(tile.slots) do
            if slot.frame:IsShown() then Accent(slot, kind, cfg, i) end
        end
    elseif field == "opacity" then tile.frame:SetAlpha(cfg.opacity / 100)
    elseif tile.frame ~= self.drag then Place(tile, cfg)
    end
    return true
end

function View:GetDesignerFrame(kind)
    local tile = preview.tiles[kind]
    return tile and tile.frame
end

-- 布局编辑器暂停时也让用户看到一次刚选中的效果，不启动倒计时。
function View:PreviewEntrance(kind)
    if not self.interactive or not Editing(kind) or Moving(kind) or not preview.config then return end
    local tile, cfg = preview.tiles[kind], preview.config.layout[kind]
    if not (tile and cfg and tile.frame:IsVisible()) then return end
    tile.entering = cfg.entrance ~= "none" and cfg.entrance
    for _, slot in ipairs(tile.slots) do
        if slot.frame:IsVisible() then
            StopEntrance(slot)
            if tile.entering then PlayEntrance(slot, tile.entering, kind) end
        end
    end
end
function View:SetDesigner(active, ghost, bossID, selectedKind, animate, uid, solo)
    if Faulted() or self.stopped and not (active or ghost) then return end
    self.stopped = nil
    local now = Now()
    local wasDesign = self.edit or self.ghost
    if self.drag and (not active or bossID ~= self.demoBoss) then
        self.drag:StopMovingOrSizing()
        self.drag = nil
    end
    local wasEditing = self.edit
    self.edit, self.ghost = active == true, ghost == true and active ~= true
    if self.edit or self.ghost then ClearTargetIcon() end
    if practice.target then ShowPractice() end
    -- Only the YUI movers accept input while the five samples are on loan.
    self.anchoring = self.edit and HUD.LayoutBridge and HUD.LayoutBridge.raidLayout ~= nil
    if self.anchoring then selectedKind, animate, uid, solo = nil, false, nil, false end
    preview.tempKind, preview.temp = nil, nil
    WatchViewport()
    local full = self.edit and HUD.DesignerUI and HUD.DesignerUI.raidFullPreview == true
    solo = self.edit and not full and solo == true and selectedKind ~= nil
    if not wasEditing or not self.edit or self.full ~= full or bossID ~= self.demoBoss
        or uid ~= self.focus or solo ~= self.solo or solo and selectedKind ~= self.selected then
        self.sampleIndex, self.playStart, self.pausedElapsed = nil, nil, nil
    end
    self.full, self.interactive = full, self.edit and not full and not self.anchoring
    self.solo = solo
    self.selected, self.demoBoss, self.focus = selectedKind, bossID, uid
    self.animate = self.edit and animate == true
    if self.animate then
        self.playStart = self.playStart or now - (self.pausedElapsed or 0)
        self.pausedElapsed = nil
    elseif self.playStart then
        self.pausedElapsed = now - self.playStart
        self.playStart = nil
    end
    if self.edit or self.ghost then
        local catalog, settings = HUD.RaidCatalog, HUD.RaidSettings
        if catalog and catalog.Ensure then catalog:Ensure() end
        local first = catalog and catalog.raids and catalog.raids[1]
        self.demoBoss = bossID or first and first.bosses[1] and first.bosses[1].boss
        preview.config = settings and settings:Read(true)
        for _, tile in pairs(live.tiles) do HideTile(tile) end
        LiveAxis(9)
        self:DisplayFeedback(nil,now,9)
        DrawNative(nil, false)
        BuildPreview(now)
    else
        Clear(preview)
        preview.config = nil
        if wasDesign and self.ctx then
            UpdateLayer(live, Now())
            ReadAuras(true)
            for _, kind in ipairs(kinds) do Render(live, kind, Now()) end
        end
    end
    SyncClock(now)
end
-- Stop may run inside the failing callback. Do not re-enter the runtime
-- guard, read the clock, render rows or ask the scheduler for another tick.
local function StopLayer(layer)
    Clear(layer, true)
    for _, tile in pairs(layer.tiles) do
        tile.over = nil
        pcall(tile.frame.Hide, tile.frame)
        if tile.targets then pcall(Alerts.ClearTargets, tile) end
        if tile.snow then pcall(ClearSnow, tile) end
        for _, slot in ipairs(tile.slots) do
            if not pcall(StopSlot, slot) then
                -- A broken glow/clock must not strand a different driver.
                if slot.warning then pcall(Rail.Stop, slot) end
                pcall(EndBar, slot)
                if slot.motion then pcall(slot.motion.Stop, slot.motion) end
                if slot.settle then pcall(slot.settle.Stop, slot.settle) end
                slot.settleAt, slot.axisKey, slot.axisEnd, slot.axisRow = nil, nil, nil, nil
                slot.inMotion = nil
            end
        end
    end
    layer.config = nil
end
function View:Stop()
    if self.stopped then return end
    self.stopped, self.ctx, self.prewarmPending = true, nil, nil
    ClearTargetIcon()
    targetIcon.finished, targetIcon.handoff = nil, nil
    live.allowGenericCast = nil
    for id in pairs(practice.bindings) do practice.bindings[id] = nil end
    if practice.active then pcall(practice.active.frame.Hide, practice.active.frame) end
    practice.active, practice.target = nil, nil
    self.watching, viewport.active = false, false
    ClearPlayerSources()
    self.edit, self.ghost, self.interactive, self.animate = false, false, false, false
    self.full, self.solo, self.anchoring = false, false, false
    self.selected, self.demoBoss, self.focus, self.sampleIndex = nil, nil, nil, nil
    self.playStart, self.pausedElapsed, self.previewEnd = nil, nil, nil
    preview.tempKind, preview.temp = nil, nil
    sample.parent, sample.item, sample.cfg, sample.kind = nil, nil, nil, nil
    if self.clockAt then
        self.clockAt = nil
        if YUI.Monitor then pcall(YUI.Monitor.CancelTask, YUI.Monitor, self, CLOCK_KEY) end
    end
    if YUI.Event then
        pcall(YUI.Event.OffOwner, YUI.Event, self)
        pcall(YUI.Event.OffOwner, YUI.Event, viewport)
    end
    if self.drag then
        pcall(self.drag.StopMovingOrSizing, self.drag)
        self.drag = nil
    end
    if self.surface then pcall(self.surface.Hide, self.surface) end
    for i = #self.observers, 1, -1 do self.observers[i] = nil end
    StopLayer(live)
    StopLayer(preview)
    StopLayer(sample)
    self.tanks[1], self.tanks[2], self.tankExternal, self.tankItem = nil, nil, nil, nil
    self.tankKey2, self.tankReversed = nil, nil
    for _, entry in pairs(self.native) do
        local handle = entry.handle
        entry.item, entry.activeSlot = nil, nil
        entry.handle, entry.shown, entry.attempt, entry.index = nil, false, nil, nil
        pcall(entry.parent.Hide, entry.parent)
        if handle then
            local failed = handle.bindingFailed or handle.initializerFailureCode
            local ok = pcall(Unit.ReleaseFilteredAuraDisplay, handle)
            if ok and not failed and handle.released then
                entry.spec.parked = handle
            else
                entry.spec.parked = nil
            end
        end
    end
    self.nativeCount = 0
end
