local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local GUI = YUI and YUI.GUI2
if not (YUI and YUI.IsForever and HUD and GUI and GUI.CreateFrame and GUI.CreateText)
    or HUD.RaidView then return end

local kinds = { "alert", "aura", "ring", "cast", "timeline" }
local capacity = { alert = 2, aura = 8, ring = 1, cast = 1, timeline = 4 }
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
-- 凝视占用小字行。目标名只写入专用文本，不进入行数据和测宽流程。
local gazeTarget = { span = 3, smallText = true, priority = -2 }
local Animation = YUI.Animation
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
    if bridge and bridge.GetRaidAnchor then anchor, point = bridge:GetRaidAnchor(tile.kind, cfg, frame) end
    if anchor then
        point = point or "CENTER"
        frame:SetPoint(point, anchor, point, 0, 0)
    else
        frame:SetPoint("CENTER", screen, "TOPLEFT",
            screen:GetWidth() * cfg.x / (100 * scale), -screen:GetHeight() * cfg.y / (100 * scale))
    end
    -- GUI2 draws inward. Reserve the selected stroke outside the mover
    -- even on hover, without moving icons, labels or drag hit bounds.
    local outline = tile.outline
    if outline then
        local pixels = SELECTION_PIXELS + OUTLINE_GAP
        local pad = GUI.GetPixelSize and GUI:GetPixelSize(frame, pixels, pixels) or pixels / scale
        if tile.outset ~= pad then
            tile.outset = pad
            outline:ClearAllPoints()
            outline:SetPoint("TOPLEFT", frame, "TOPLEFT", -pad, pad)
            outline:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", pad, -pad)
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

-- Use the same font resolver, outline flags and shadow treatment as class
-- monitors. Keep style state on ordinary labels, never on native aura regions.
local function Style(label, outline, size, spec, cap)
    if not label then return end
    local style = label.raidTextStyle
    outline = outline or "outlineShadow"
    size = spec and spec.size or size or label.raidBaseSize
    if cap then size = min(size, cap) end
    local font = spec and spec.font or "default"
    local limit = spec and spec.size and 48 or nil
    if style.outline == outline and style.size == size and style.font == font and style.maxSize == limit then return end
    style.outline, style.size, style.font, style.maxSize = outline, size, font, limit
    if GUI.ApplyFontAppearance then GUI:ApplyFontAppearance(label, style) end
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
        and slot.iconWidth == w and slot.iconHeight == h and slot.iconVisible == visible then return end
    icon:SetSize(w, h)
    slot.shape, slot.recipe, slot.border = shape, recipe, border
    slot.iconWidth, slot.iconHeight, slot.iconVisible = w, h, visible
    if GUI.ApplyIconTexCoord then
        slot.coords = slot.coords or {}
        GUI:ApplyIconTexCoord(icon, recipe and recipe.zoom or .07, w / h, slot.coords)
    end
    if visible and recipe and recipe.shadow and GUI.CreateShapeShadow then
        slot.shadow = slot.shadow or GUI:CreateShapeShadow(slot.frame)
        GUI:ApplyShapeShadow(slot.shadow, {enabled=true, shape=shape, color=recipe.shadowColor},
            {anchor=icon, width=w, height=h})
    elseif slot.shadow then GUI:HideShapeShadow(slot.shadow) end
    local maskBorder = recipe and border or "none"
    local asset = GUI.GetIconAppearanceMask and GUI:GetIconAppearanceMask(shape, maskBorder)
    if asset and slot.frame.CreateMaskTexture then
        if not slot.mask then
            slot.mask = slot.frame:CreateMaskTexture()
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
    local shape, host, border = slot.shape, slot.edge or slot.frame, slot.border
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
        local target = Box(slot.frame, 1, 1)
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
        slot.frame, slot.icon, slot.title = f, Icon(f, 37), Label(f, 32)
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
        slot.title, slot.timer = Label(carrier, 14, "LEFT"), Label(carrier, 13, "RIGHT")
        slot.timer:SetPoint("RIGHT", -6, 0)
        slot.timer:SetWidth(cast and 55 or 42)
        slot.title:SetPoint("LEFT", 7, 0)
        slot.title:SetPoint("RIGHT", slot.timer, "LEFT", -3, 0)
    end
    return slot
end

local SyncClock, SyncAxisVisibility, Render, SyncNative, DrawNative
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
local function StopSlot(slot)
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
    if slot.fading and Animation and Animation.StopTarget then
        Animation:StopTarget(slot.frame, "yhud-raid-sample", false)
        slot.frame:SetAlpha(1)
        slot.fading = nil
    end
    slot.revealAt = nil
end
local function RemoveAlert(row)
    local rows = live.rows.alert
    for i = #rows, 1, -1 do
        if rows[i] == row then table.remove(rows, i); return end
    end
end
local function ClearGaze(tile)
    RemoveAlert(gazeTarget)
    gazeTarget.item, gazeTarget.at, gazeTarget.uid, gazeTarget.key = nil, nil, nil, nil
    tile.gaze:Hide()
    pcall(tile.gaze.SetText, tile.gaze, "")
end
local function ClearSnow(tile)
    local snow = tile.snow
    if not (snow and snow.active) then return end
    RemoveAlert(snow.active)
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
    if tile.gaze and gazeTarget.item then ClearGaze(tile) end
    if tile.snow then ClearSnow(tile) end
    tile.alertAt, tile.countdown = nil, nil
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
local function Progress(slot, row, frozen, clock)
    local driver = slot.driver
    if not driver then return end
    local span = row.span
    if not frozen and row.at and span and span > 0 and slot.stalledAt ~= row.at then
        if slot.boundAt == row.at and (slot.boundSpan == span or row.timeline and not row.startedAt) then return end
        slot.stalledAt = nil
        local duration = slot.duration
        if pcall(duration.SetTimeFromStart, duration, row.at - span, span, 1)
            and GUI:BindCastTimer(driver, duration, false) then
            slot.boundAt, slot.boundSpan = row.at, span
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
local function AxisUrgency(slot, left)
    local level = left and left <= 3 and 2 or left and left <= 5 and 1 or 0
    if slot.urgency == level then return end
    slot.urgency = level
    if slot.autoGlow then
        if level > 0 then Glow(slot, nearGlow, 1, .71, .28) else StopGlow(slot) end
    end
    if not slot.timer.raidCustomColor then
        if level == 2 then slot.timer:SetTextColor(1, .27, .22)
        else slot.timer:SetTextColor(1, 1, 1) end
    end
end
local function PaintTime(slot, kind, row, clock)
    if not slot.timer then return end
    local left = row.at and max(0, row.at - clock)
    if slot.vertical then AxisUrgency(slot, left) end
    if kind == "ring" and row.item.impactDelay and left and left <= row.item.impactDelay + 1e-7 and not slot.impact then
        slot.impact = true
        slot.detail:SetText(T("squallImpact"))
    end
    local decimal = left and (left <= 9 or kind == "timeline" and not slot.vertical)
    -- Subtract only floating-point noise at an exact display boundary.
    local value = left and ceil(left * (decimal and 10 or 1) - 1e-7)
    if slot.value ~= value or slot.decimal ~= decimal then
        slot.value, slot.decimal = value, decimal
        local text = value and NumberText(decimal and value / 10 or value, decimal) or ""
        if kind == "cast" and value then text = string.format(T("seconds"), text) end
        slot.timer:SetText(text)
    end
    -- 只在绑定后借用一次数字刷新。原生条若没有起步，改用公开倒计时绘制本轮。
    if slot.checkFillAt and clock >= slot.checkFillAt then
        slot.checkFillAt = nil
        local ok, current = pcall(slot.driver.GetValue, slot.driver)
        if not ok or (_G.issecretvalue and _G.issecretvalue(current)) or type(current) ~= "number" or current <= 0 then
            slot.stalledAt = slot.boundAt
            EndBar(slot)
            slot.fill:Show()
        end
    end
    if slot.fill and not slot.boundAt then
        local fraction = left and row.span and 1 - min(1, left / row.span) or 0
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
        local alpha = cfg.bold and .82 or .56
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
local function SmallSize(cfg)
    return min(22, max(8, floor(TextSize(cfg, "title", cfg.bold and 32 or 28) * .8)))
end
-- 提前预报共用现有时钟，普通文字只在到期时唤醒。
local function AlertTime(slot, clock)
    if not slot.alertEnd then return end
    local tenths = ceil((slot.alertEnd - clock) * 10 - 1e-7)
    if slot.tenths == tenths then return end
    slot.tenths = tenths
    slot.digits:SetText(tenths > 0 and NumberText(tenths / 10, true) or "")
end
local function AlertLine(slot, row, cfg, clock)
    local title, icon, size = slot.title, slot.icon, slot.iconSize
    local font = title.raidTextStyle.size
    local extra = 0
    slot.alertEnd = row.countdown and row.at or nil
    if slot.alertEnd then
        if not slot.digits then
            slot.digits = Label(slot.frame, font, "LEFT")
            slot.digits:SetPoint("LEFT", title, "RIGHT", 8, 0)
        end
        local digits, spec = slot.digits, cfg.texts and cfg.texts.title
        Style(digits, cfg.outline, font, spec, font)
        TintText(digits, spec, RGB(cfg.color))
        -- 固定数字列，跨过整秒时不移动标题或图标。
        local width = TextWidth(digits, row.span >= 10 and "88.8" or "8.8")
        if width == 0 then width = ceil(font * (row.span >= 10 and 2.6 or 2)) end
        digits:SetWidth(width)
        extra = width + 8
        digits:Show()
        AlertTime(slot, clock)
    elseif slot.digits then slot.digits:Hide() end
    -- 字形的视觉中心比行框略高。图标相对字形补偿，整行仍以原锚点居中。
    local lift = floor(font * .11 + .5)
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", title, "LEFT", -10, lift)
    title:ClearAllPoints()
    title:SetPoint("CENTER", slot.frame, "CENTER", (size + 10 - extra) / 2, -floor(lift / 2))
    slot.frame:SetWidth(max(150, title:GetStringWidth() + size + 28 + extra))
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
local function Bind(slot, kind, row, cfg, index, clock, frozen, compact)
    local texts = cfg.texts
    local small = row.smallText or compact
    Style(slot.title, cfg.outline, kind == "alert" and (cfg.bold and 32 or 28) or nil,
        texts and texts.title, small and SmallSize(cfg))
    ConfigureComponent(slot, kind, cfg, small)
    if slot.icon then
        if row ~= genericCast then slot.icon:SetTexture(row.icon or 134400) end
        slot.icon:SetShown(kind ~= "cast" or cfg.detail)
        SkinIcon(slot, cfg, slot.iconSize, kind ~= "cast" or cfg.detail)
    end
    slot.dispel, slot.noGlow, slot.enrage = row.dispel or row.item and row.item.dispel, frozen, row.enrage
    Accent(slot, kind, cfg, index)
    local fontSize = slot.vertical and slot.timerSize
        or kind == "ring" and min(40, max(16, floor((slot.diameter - 2 * slot.thickness) * .35)))
        or kind == "aura" and min(22, max(11, floor((cfg.iconSize or 45) * .39)))
    Style(slot.timer, cfg.outline, fontSize or nil, texts and texts.timer)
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
    PaintTime(slot, kind, row, clock)
end

local function AlertPoint(frame, parent, stacked)
    frame:ClearAllPoints()
    if stacked then frame:SetPoint("BOTTOM", parent, "BOTTOM", 0, 2)
    else frame:SetPoint("CENTER") end
end
-- 雪球两种原生透明度共用一行。已有正式大字时，两个分支都按下行尺寸排版。
local function BindSnow(tile, row, cfg, clock, stacked)
    local snow = tile.snow
    if not snow then
        snow = {large=BuildSlot(tile.frame, "alert"), small=BuildSlot(tile.frame, "alert")}
        tile.snow = snow
        snow.large.frame:Hide()
    end
    snow.active = row
    -- 两层都不启动发光，避免为透明的一层保留动画。确认后走普通大字样式。
    Bind(snow.large, "alert", row, cfg, 1, clock, true, stacked)
    Bind(snow.small, "alert", row.snowHint, cfg, 1, clock, true)
    AlertPoint(snow.large.frame, tile.frame, stacked)
    AlertPoint(snow.small.frame, tile.frame, stacked)
    snow.small.frame:Show()
    return max(snow.large.frame:GetWidth(), snow.small.frame:GetWidth()),
        max(snow.large.frame:GetHeight(), snow.small.frame:GetHeight())
end

local function Visible(layer)
    if layer == sample then return sample.parent and sample.parent:IsVisible() end
    if layer == preview then return View.edit or View.ghost end
    return View.ctx and View.ctx.boss and not View.ctx.dead and not (View.edit or View.ghost)
end
local function Moving(kind)
    return View.animate and (not View.solo or View.selected == kind)
end
local function Editing(kind)
    return View.interactive and View.selected == kind
end
local function Reveal(slot, row)
    if not Animation or not Animation.FadeIn or slot.revealAt == row.at then return end
    slot.fading, slot.revealAt = true, row.at
    Animation:FadeIn(slot.frame, { owner = slot, key = "yhud-raid-sample",
        from = 0, to = 1, duration = .2 })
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
    icon:SetVertexColor(.67, .67, .67)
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
local function TimelineTitle(row, cfg)
    local meta, title = row.item or row, row.name
    row.enrage = meta.category == "enrage"
    if row.enrage then return T("enrage") end
    if row.possible then title = string.format(T("possible"), title) end
    if row.occurrence then title = title .. " (" .. row.occurrence .. ")" end
    if row.window then title = title .. " " .. string.format(T("window"), row.window) end
    if cfg.showType ~= false and meta.categoryName and meta.category ~= "timeline" then
        local color = typeColors[meta.dispel] or typeColors[meta.category] or "82dcf7"
        title = "|cff" .. color .. meta.categoryName .. "|r " .. title
    end
    return title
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
            local left = (row.at or clock) - clock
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
        if nextRow and nextRow.at and nextRow.at > clock + AXIS_SECONDS then
            tile.enterAt = nextRow.at - AXIS_SECONDS
            count = min(#rows, active + 2)
        else
            count = active
        end
        tile.activeCount, tile.axisCount = active, count
        MatchAxisSlots(tile, rows, count)
    end
    if not tile.measure then tile.measure = Label(tile.frame, 14); tile.measure:Hide() end
    Style(tile.measure, cfg.outline, nil, cfg.texts and cfg.texts.title)
    -- 数字列保持独立。以实际字形确定整组最小宽度，倒计时刷新不重新量字。
    local titleWidth = 0
    for i = 1, count do
        local row = rows[i]
        local slot = vertical and tile.slots[i]
        if not (incremental and slot and slot.axisRow == row and row.measured) then
            row.displayTitle = TimelineTitle(row, cfg)
            row.measured = TextWidth(tile.measure, row.displayTitle)
        end
        titleWidth = max(titleWidth, row.measured)
    end
    local gap = cfg.rowGap or 6
    if tile.rail then tile.rail:SetShown(vertical) end
    if not vertical then
        tile.timerWidth = max(54, TextSize(cfg, "timer", 0) * 4)
        tile.barWidth = max(cfg.barWidth or 184, titleWidth + tile.timerWidth + 16)
        tile.rowHeight, tile.iconGap = BarHeight(cfg, cfg.rowHeight or 24), cfg.iconGap or 4
        tile.step = tile.rowHeight + gap
        if tile.textureKey ~= cfg.fillTexture and GUI.CompileStatusBarStyle then
            tile.material = GUI:CompileStatusBarStyle(cfg, tile.material)
            tile.textureKey = cfg.fillTexture
        end
        return count
    end
    local size, width = cfg.axisSize or 32, max(cfg.axisWidth or 148, titleWidth)
    tile.step, tile.rowHeight, tile.nameWidth = BarHeight(cfg, size) + gap, size, width
    tile.left = cfg.axisSide == "left"
    -- 固定预留两行和分隔线，进出等待区时锚点、主轴长度和速度均不变。
    local lanes = inline and min(#rows, capacity.timeline) or capacity.timeline
    tile.length = max(inline and 86 or cfg.axisLength or 240, (lanes - 1) * tile.step)
    local reserve = inline and min(2, #rows) or 2
    if inline and #rows == 1 and not tile.enterAt then reserve = 0 end
    tile.head = reserve > 0 and tile.step * reserve + 8 or 0
    if not tile.rail then
        tile.rail = Texture(tile.frame, "BACKGROUND")
        tile.rail:SetColorTexture(.74, .84, .94, .75)
        tile.divider = Texture(tile.frame, "BACKGROUND")
        tile.divider:SetColorTexture(.74, .84, .94, .42)
    end
    local rail = tile.rail
    local x, y = size / 2 + (tile.left and width + 8 or 0), -size / 2 - tile.head
    if not incremental or tile.railX ~= x or tile.railY ~= y or tile.railWidth ~= width then
        rail:ClearAllPoints()
        rail:SetPoint("TOP", tile.frame, "TOPLEFT", x, y)
        rail:SetSize(1, tile.length)
        tile.divider:ClearAllPoints()
        tile.divider:SetPoint("TOPLEFT", tile.frame, "TOPLEFT", 0, -tile.head + (gap + 8) / 2)
        tile.divider:SetSize(width + size + 8, 1)
        tile.railX, tile.railY, tile.railWidth = x, y, width
    end
    tile.divider:SetShown(count > tile.activeCount)
    return count
end
local function ConfigureRow(tile, slot, cfg)
    local height, width = tile.rowHeight, tile.barWidth
    slot.iconSize = height
    if slot.vertical then
        local side, other = tile.left and "RIGHT" or "LEFT", tile.left and "LEFT" or "RIGHT"
        slot.frame:SetSize(tile.nameWidth + height + 8, height)
        slot.carrier:SetSize(tile.nameWidth + height + 8, height)
        slot.icon:ClearAllPoints()
        slot.icon:SetPoint(side, slot.frame, side)
        slot.title:ClearAllPoints()
        slot.title:SetPoint(side, slot.icon, other, tile.left and -8 or 8, 0)
        slot.title:SetJustifyH(side)
        slot.title:SetWidth(tile.nameWidth)
        slot.timerSize = min(cfg.bold and 19 or 16, floor(height * .49))
        return
    end
    slot.frame:SetSize(width + height + tile.iconGap, height)
    slot.bar:SetSize(width, height)
    slot.timer:SetWidth(tile.timerWidth)
    slot.barWidth, slot.width = width - 2, nil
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
    local dirty = false
    tile.pendingSlide = nil
    for i = 1, count do
        local slot, row = tile.slots[i], rows[i]
        local queued = i > tile.activeCount
        local y, waiting, rest = nil, false, 0
        if queued then
            y = length + 8 + (i - tile.activeCount) * step
        else
            local desired = row.at and max(0, row.at - clock) * speed or 0
            local limit = length - (tile.activeCount - i) * step
            y = max(desired, previous + step)
            waiting = blocked or y > limit + .001
            y = min(y, limit)
            -- 相贴的图标同一时刻停止，等首项过期再补位。低帧率下也不穿过前一行。
            if i > 1 and y - previous <= step + speed * .2 then rest = floorY + step end
            previous, floorY, blocked = y, rest, waiting
            if not frozen and row.at and (waiting or not slot.motion) then tile.pendingSlide = true end
        end
        local slide = not (frozen or queued or waiting) and slot.motion and y > rest + .001
        local finish = slide and clock + (y - rest) / speed or nil
        local base = slide and rest or y
        local same = slot.axisKey == row.key and slot.wave == row.occurrence
            and not (slot.axisDue and slot.axisDue <= clock and row.at and row.at > slot.axisDue)
        local reanchor = slot.base ~= base or slot.left ~= tile.left or slot.size ~= tile.rowHeight
        local changed = not same or reanchor or slot.speed ~= speed
            or math.abs((slot.axisEnd or 0) - (finish or 0)) > .0001
        slot.goal, slot.nextBase, slot.nextEnd = y, base, finish
        slot.reanchor, slot.changed = reanchor, changed or frozen and slot.settleAt
        slot.axisDue = row.at
        local delta, duration = 0, 0
        if slot.changed then
            dirty = true
            if same and not frozen and slot.motion then
                delta = AxisPosition(slot, clock) - y
                duration = min(.22, (finish or row.at or clock) - clock)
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
            slot.frame:SetAlpha(queued and .72 or 1)
        end
    end
end
-- 大字、小字分别取优先级最高的一条。隐藏的候选不占用时钟，到补位时再丢弃过期行。
local function AlertRows(rows)
    local large, small
    for i = 1, #rows do
        local row = rows[i]
        if row.smallText or row.snowHint then small = small or row
        else large = large or row end
        if large and small then break end
    end
    return large, small
end
local function LayoutAlerts(tile, large, small, cfg, clock)
    local f = tile.frame
    local stacked = large ~= nil and small ~= nil
    local w, h = 0, 0
    if large then
        local frame = tile.slots[1].frame
        w, h = frame:GetWidth(), frame:GetHeight()
    end
    tile.alertAt = large and large.at
    tile.countdown = large and large.countdown or small and small.countdown
    if not small then return w, h end
    local sw, sh
    if small.snowHint then
        sw, sh = BindSnow(tile, small, cfg, clock, stacked)
    elseif small == gazeTarget then
        local spec = cfg.texts and cfg.texts.title
        Style(tile.gaze, cfg.outline, 22, spec, SmallSize(cfg))
        TintText(tile.gaze, spec, RGB(cfg.color))
        local size = tile.gaze.raidTextStyle.size
        sw, sh = 24 * size, size + 8
        tile.gaze:SetSize(sw, sh)
        AlertPoint(tile.gaze, f, stacked)
        tile.gaze:Show()
    else
        local frame = tile.slots[stacked and 2 or 1].frame
        sw, sh = frame:GetWidth(), frame:GetHeight()
    end
    if small.at then tile.alertAt = min(tile.alertAt or small.at, small.at) end
    return max(w, sw), h + sh + (stacked and 6 or 0)
end
-- 隐藏整个界面时原生位移会被中断。重新显示按绝对截止时间定位，
-- 不沿用隐藏前的动画进度。设置页小样由自己的宿主 OnHide 回收。
SyncAxisVisibility = function(visible)
    local now = Now()
    if not visible and live.rows.cast[1] == genericCast then HideTile(live.tiles.cast) end
    local alert = live.tiles.alert
    if not visible and alert and (gazeTarget.item or alert.snow and alert.snow.active) then
        HideTile(alert)
    elseif visible and Visible(live) and live.rows.alert[1] then
        Render(live, "alert", now)
    end
    local layer = (View.edit or View.ghost) and preview or live
    local tile = layer.tiles.timeline
    if tile and tile.vertical and tile.frame:IsShown() and (layer == live or Moving("timeline")) then
        if visible then
            Render(layer, "timeline", now)
        else
            for _, slot in ipairs(tile.slots) do StopSlot(slot) end
        end
    end
    SyncClock(now)
end
Render = function(layer, kind, clock, incremental)
    local rows, tile = layer.rows[kind], layer.tiles[kind]
    if layer == live and (kind == "aura" or kind == "ring" and View.ctx and View.ctx.boss == 3346) then
        -- 副坦行变动、自然到期和计时调度失败也会改变原生栏的占位。倒数跳字不进入这里。
        DrawNative(SyncNative(), false)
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
    if not (Visible(layer) and cfg and (cfg.show or inline or editing or empty and View.full) and rows[1]) then
        HideTile(tile)
        return
    end
    tile = Tile(layer, kind)
    local frozen = design and not Moving(kind)
    if frozen then clock = preview.staticAt or clock end
    if empty and View.ghost then HideTile(tile); return end
    local large, small
    local count = empty and 0 or min(capacity[kind], #rows)
    if kind == "alert" and not empty then
        large, small = AlertRows(rows)
        if tile.gaze and gazeTarget.item and small ~= gazeTarget then ClearGaze(tile) end
        if tile.snow and tile.snow.active ~= small then ClearSnow(tile) end
        count = (large and 1 or 0) + (small and small ~= gazeTarget and not small.snowHint and 1 or 0)
    end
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
    if empty then tile.alertAt, tile.countdown = nil, nil end
    if kind == "timeline" then
        incremental = incremental and tile.vertical and f:IsShown()
        count = PrepareTimeline(tile, cfg, rows, count, inline, clock, incremental)
    end
    for i = 1, count do
        local slot = tile.slots[i] or BuildSlot(f, kind)
        tile.slots[i] = slot
        local row = kind == "alert" and (i == 1 and large or small) or rows[i]
        if incremental and tile.vertical and slot.axisRow == row and slot.axisWidth == tile.nameWidth then
            PaintTime(slot, kind, row, clock)
        else
            if kind == "timeline" then ConfigureRow(tile, slot, cfg) end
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
        elseif large and small then
            if i == 1 then slot.frame:SetPoint("TOP", f, "TOP", 0, -2)
            else slot.frame:SetPoint("BOTTOM", f, "BOTTOM", 0, 2) end
        else slot.frame:SetPoint("CENTER") end
        slot.frame:Show()
        if frozen and slot.fading then StopSlot(slot)
        elseif layer ~= live and not frozen and kind == "alert" then Reveal(slot, row) end
    end
    for i = count + 1, #tile.slots do
        StopSlot(tile.slots[i])
        tile.slots[i].frame:Hide()
    end
    local first = tile.slots[1] and tile.slots[1].frame
    local w, h = first and first:GetWidth() or 160, first and first:GetHeight() or 42
    if large or small then
        w, h = LayoutAlerts(tile, large, small, cfg, clock)
    elseif empty then w, h = max(160, tile.empty:GetStringWidth() + 12), 42
    elseif kind == "ring" and rows[1].soulHint then
        -- 为小样缩放和拖动边界留出文字高度，保持圆心在原锚点。
        local hint = tile.slots[1].soulHint
        w = max(w, hint:GetStringWidth() + 4)
        h = h + 2 * (hint.raidTextStyle.size + 10)
    elseif tile.vertical then
        h = tile.length + tile.rowHeight + tile.head
    elseif kind == "timeline" then h = (count - 1) * tile.step + tile.rowHeight
    elseif kind == "aura" then
        w, h = min(maxCols, count) * (cellW + gapX) - gapX, ceil(count / maxCols) * (cellH + gapY) - gapY
    end
    if not (incremental and tile.vertical and f:GetWidth() == w + 4 and f:GetHeight() == h + 4) then
        f:SetSize(w + 4, h + 4)
        if inline then
            f:SetScale(max(.05, min(cfg.size / 100, (sample.width-8) / (w+4), (sample.height-4) / (h+4))))
            f:ClearAllPoints()
            f:SetPoint("CENTER", sample.parent, "CENTER")
        elseif View.drag ~= f then Place(tile, cfg) end
    end
    f:SetAlpha(cfg.opacity / 100 * (design and View.ghost and .25 or 1))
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
    if tile.vertical then PositionAxis(tile, rows, count, clock, frozen or not f:IsVisible()) end
end

local function Earlier(a, b)
    if a.priority ~= b.priority then return a.priority > b.priority end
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
    if elapsed >= first then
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
                wave = floor((elapsed - first) / period) + 2
                due = first + (wave - 1) * period
                row.span = period
            else
                -- 单次事件随样片重播，不凭空递增施法次数。
                due = first + (floor((elapsed - first) / row.loop) + 1) * row.loop
                row.span = row.loop
            end
        end
    end
    row.at = row.origin + due
    row.occurrence = spec.id and wave or nil
    row.window = wave > 1 and spec.window or wave == 1 and spec.firstWindow or nil
    row.possible = spec.earlyLead and wave % 3 == 0 or nil
    row.measured = nil
end
local function AdvanceSample(row, now)
    if row.example and row.at <= now then NextExample(row, now); return true end
    if row.at and row.period and row.at <= now then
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
                if rows[i].at and rows[i].at <= clock then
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
            Render(layer, kind, clock)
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
    if not Visible(layer) then return deadline end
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
    local due = View.animate and View.full and View.previewEnd or nil
    due = LayerWake(View.animate and preview or live, now, due)
    if sample.parent then due = LayerWake(sample, now, due) end
    return due
end
local function ClockFired(_, _, now)
    if not View.clockAt then return end
    View.clockAt = nil
    View.ticks = View.ticks + 1
    if View.animate then
        if View.full and now >= View.previewEnd then BuildPreview(now)
        else UpdateLayer(preview, now) end
    elseif Visible(live) then UpdateLayer(live, now) end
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
                Render(live, kind, now)
            end
        end
    end
end

local function AlertCue(item, override)
    if override and override ~= item.voice then return override end
    if item.cue and item.cue ~= "" then return item.cue end
    if item.boss == 3342 and (item.key == "crystal" or item.key == "crystalPrep")
        or item.boss == 3347 and item.key == "roarPrep" then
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
local function Record(kind, item, key, at, span, opts, visual)
    local provisional = opts and opts.provisional
    local moveHint = kind == "alert" and opts and opts.moveHint == true
    local small = kind == "alert" and (moveHint or SmallAlert(item, visual))
    local countdown = kind == "alert" and item.source == "timer" and not provisional
        and (visual and visual.lead or item.lead or 0) > 0
    local text, hint
    if kind == "alert" and (moveHint or item.key == "guard" or item.key == "totems") then
        -- 守卫只报在场状态，实战和预览都不借用坦克口令。
        if moveHint then
            text = T("moveHint")
        elseif item.key == "guard" then
            text = T(provisional and "candidate.guard" or "guardAppears")
        elseif item.key == "totems" then
            text = provisional and T("candidate.totems") or AlertCue(item)
        end
    else
        if provisional then hint = T("candidate." .. item.key) end
        if kind == "alert" then text = hint or AlertCue(item, opts and opts.text) end
    end
    -- 本人和副坦可同时中同一个减益。与原生精确槽一样，关闭技能名也保留副坦标识。
    local tank = kind == "aura" and item.source == "otherTank"
    return { item = item, uid = tank and key or item.uid, key = key,
        name = tank and T(opts and opts.tankSlot == 2 and "tankExact2" or "tankExact"):format(item.name) or hint or item.name,
        tank = tank,
        provisional = provisional, text = text, smallText = small, moveHint = moveHint, countdown = countdown,
        soulHint = kind == "ring" and not provisional and SoulRing(item),
        icon = opts and opts.icon or item.icon, at = at, span = span,
        priority = small and -2 or provisional and -1 or item.personal and 2 or item.source == "aura" and 1 or 0 }
end
local function Put(kind, item, key, at, span, opts, visual, count, instance, dispel, batchAura, selfSource)
    local rows = live.rows[kind]
    -- 正式提醒直接接管，不把通用行放入排序或等待队列。
    if rows[1] == genericCast then rows[1] = nil end
    if kind == "alert" then
        -- 正式提醒只接管同一机制的目标提示，其他机制仍可占用另一行。
        local tile = live.tiles.alert
        if gazeTarget.item and gazeTarget.uid == item.uid then ClearGaze(tile) end
        local snow = tile and tile.snow
        if snow and snow.active and snow.active.uid == item.uid then ClearSnow(tile) end
    end
    local index, prev = Find(rows, key)
    if opts and opts.provisional and prev and not prev.provisional and (not prev.at or prev.at > Now()) then return end
    if prev and prev.at == at and prev.count == count and prev.instance == instance and prev.uid == item.uid
        and prev.dispel == dispel and prev.selfSource == selfSource and not prev.provisional
        and (not opts and not prev.moveHint or opts and opts.moveHint and prev.moveHint) then return end
    local row = Record(kind, item, key, at, span, opts, visual)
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
    if not (self.ctx and not self.ctx.dead and item and self.ctx.boss == item.boss) then return end
    if opts and opts.provisional and SoulRing(item) then return end
    if opts and opts.snowHint then return self:ShowSnowballTarget(item, nil, seconds) end
    local visual
    if opts and opts.moveHint then
        -- 成功后的小字沿用调谐的开关和职责，位置只取机制提醒组。
        if not Attunement(item) or not Visible(live) or not AlertVisual(self.ctx, item) then return end
        kind = "alert"
    else
        visual = HUD.RaidSettings and HUD.RaidSettings:Visual(item, false)
        if not (visual and visual.on) then return end
        if visual.view ~= item.kind then kind = visual.view end
    end
    if not (capacity[kind] and live.config and live.config.layout[kind].show) then return end
    if item.source == "otherTank" and kind == "aura" then
        -- 两名坦克可同时持有同号、甚至同一实例序号的减益。
        local key = opts and opts.key or item.uid
        local at = type(seconds) == "number" and seconds > 0 and Now() + seconds or nil
        return Put(kind, item, key, at, seconds, opts, visual, opts and opts.count)
    end
    if type(seconds) ~= "number" or seconds <= 0 then return end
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
    if changed then Render(live, kind, Now()); SyncClock() end
end
local function TimelineWindow(value)
    if type(value) ~= "number" or _G.issecretvalue and _G.issecretvalue(value) then return end
    if value >= 0 and value < math.huge then return value end
end
local function SameForecast(row, candidate, now)
    return candidate and candidate.uid == row.key and candidate.at == row.at and candidate.at > now
        and candidate.startedAt == row.startedAt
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
function View:SetTimeline(input)
    if self.stopped or Faulted() then return end
    local rows = live.rows.timeline
    local now = Now()
    -- Runtime may republish unchanged deadlines after an unrelated roster or
    -- native event. Preserve the bound bars and their running clocks.
    local canShow = self.ctx and not self.ctx.dead and self.ctx.boss and live.config and live.config.layout.timeline.show
    -- 界面时钟可能已经移除了到期行。先同步记录，避免相同行快速返回吞掉结束时刻。
    local ctx = HUD.RaidContext
    if ctx and ctx.capture and ctx.RecordAxis then ctx:RecordAxis(canShow and input, now) end
    if canShow and input then
        local index, same = 0, true
        for _, row in ipairs(rows) do
            if row.timeline then
                index = index + 1
                if not SameForecast(row, input[index], now) then same = false; break end
            end
        end
        if same and index == #input then return end
    end
    for i = #rows, 1, -1 do
        if rows[i].timeline then table.remove(rows, i) end
    end
    if canShow then
        for _, r in ipairs(input or {}) do
            if r.uid and r.at and r.at > now then
                rows[#rows + 1] = AxisForecast(live.tiles.timeline, r, now) or {
                    key = r.uid, uid = r.uid, name = r.name, icon = r.icon,
                    occurrence = r.occurrence, window = TimelineWindow(r.window), possible = r.possible == true,
                    categoryName = r.categoryName, category = r.category, dispel = r.dispel,
                    at = r.at, startedAt = r.startedAt, span = r.at - min(now, r.startedAt or now),
                    timeline = true, estimated = r.estimated == true, priority = 0 }
            end
        end
        table.sort(rows, Earlier)
    end
    Render(live, "timeline", now, true)
    SyncClock(now)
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
    if kind == "timeline" then
        row.timeline = true
        if item.id then row.occurrence = 1 end
        row.window = TimelineWindow(item.window)
    end
    rows[#rows + 1] = row
    return row
end
local function PreviewSlamEnabled(item)
    if item.boss ~= 3491 or item.key == "slam" then return end
    local slam = HUD.RaidCatalog:Get("3052.3491.slam")
    return slam and HUD.RaidSettings:Visual(slam, true).on
end
local function TimelineExamples(boss, item, now, layer)
    local shown, loop = 0, 0
    local soloSlam = boss.boss == 3491 and item.key == "slam"
    local includeSlam = PreviewSlamEnabled(item)
    for _, timer in ipairs(boss.timers) do
        -- 白霜猛击的小样只演示自身。总时间轴按草稿开关决定是否加入它。
        local slam = boss.boss == 3491 and timer.key == "slam"
        if (slam and (soloSlam or includeSlam)) or (not slam and not soloSlam) then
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
            AdvanceSample(row, now)
            -- 尚未播放的静态布局以半条展示材质。暂停后保留真正的进度。
            if row.timeline and elapsed == 0 and rows == preview.rows.timeline and not Moving(kind) then
                row.span = (row.at - now) * 2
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
    local includeSlam = kind == "timeline" and PreviewSlamEnabled(item)
    local same = sample.parent == parent and sample.item == item and sample.kind == kind and sample.includeSlam == includeSlam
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
        sample.parent, sample.item, sample.kind, sample.includeSlam = parent, item, kind, includeSlam
        sample.smallText, sample.lead = vis.smallText, vis.lead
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

-- 组预览优先选用这个首领已开启的两种提醒。缺一行时用明确的示例，
-- 不把同一机制演示两次，也不改变单机制卡片的内容。
local function AlertExamples(item, byKind, left, now)
    local large, small = byKind.largeAlert, byKind.smallAlert
    if SmallAlert(item, HUD.RaidSettings:Visual(item, true)) then small = item else large = item end
    DemoRow("alert", large or { uid="largeSample", name=T("alert"), voice=T("largeSample") }, left, now)
    if not small and byKind.attunement and byKind.attunement ~= large then
        DemoRow("alert", byKind.attunement, left, now, preview, {moveHint=true})
    else
        DemoRow("alert", small or { uid="smallSample", name=T("smallSample"), smallText=true }, left, now)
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
        elseif shown and kind == "alert" then AlertExamples(sample, byKind, 5.6, now)
        elseif shown then DemoRow(kind, sample, kind == "cast" and 2.3 or 5.6, now)
        else
            preview.rows[kind][1] = { placeholder = true, name = T(sample and "disabled" or "empty") }
        end
        if kind ~= "timeline" and byKind.timeline and boss.timers and preview.config.layout.timeline.show then
            TimelineExamples(boss, byKind.timeline, now)
        end
        View.previewEnd = shown and kind == "ring" and preview.rows.ring[1].at or now + (kind == "cast" and 2.3 or 5.6)
        if shown and kind ~= "alert" and byKind.alert then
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
    -- 首领可能仍选中坦克。只按接口是否存在分流，受限结果直接交给原生透明度。
    local mine
    if _G.PlayerIsSpellTarget then
        mine = _G.PlayerIsSpellTarget(unit)
    else
        mine = _G.UnitIsUnit(unit .. "target", "player")
    end
    snow.large.frame:SetAlphaFromBoolean(mine, 1, 0)
    snow.small.frame:SetAlphaFromBoolean(mine, 0, 1)
end
-- 目标提示不排队，也不能覆盖已经确认的本人提醒（包括使用自定义 key 的提醒）。
local function TargetConflict(uid, now)
    for _, row in ipairs(live.rows.alert) do
        if (not row.at or row.at > now) and (row.uid == uid or row.smallText or row.snowHint) then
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
        row = Record("alert", item, item.uid, now + seconds, seconds)
        row.priority = -2
        row.snowHint = { item=item, icon=item.icon, name=item.name, text=T("snowHint"), smallText=true }
        rows[#rows + 1] = row
        Render(live, "alert", now)
        SyncClock(now, nil, row)
        local tile = live.tiles.alert
        if not (tile and tile.snow and tile.snow.active == row) then return false end
    end
    -- 同次的普通提示不撤销已交给原生层的目标。目标变化只更新两层透明度。
    unit = api and api.Public and api.Public(unit)
    if type(unit) == "string" and unit ~= "" then
        local snow = live.tiles.alert.snow
        if pcall(ApplySnowTarget, snow, unit) then
            snow.large.frame:Show()
        else
            snow.large.frame:Hide()
            snow.small.frame:SetAlpha(1)
        end
    end
    return true
end
local function GazeEnabled(ctx, item)
    local visual = AlertVisual(ctx, item)
    local group = visual and live.config.layout[visual.view or item.kind]
    return group and group.show
end
-- 和原生施法条一样只取施法目标，不借用当前选中目标，也不据此判断本人中招。
local function PaintGaze(unit, label)
    if HUD.RaidAPI.Public(_G.UnitShouldDisplaySpellTargetName(unit)) ~= true then return false end
    local name = _G.UnitSpellTargetName(unit)
    if not _G.issecretvalue(name) and (type(name) ~= "string" or name == "") then return false end
    label:SetFormattedText(T("gazeTarget"), name)
    return true
end
function View:ShowGazeTarget(item, unit)
    local ctx, api = self.ctx, HUD.RaidAPI
    if self.stopped or Faulted() or not Visible(live) or ctx.map ~= 3052 or ctx.boss ~= 3489
        or not item or item.boss ~= ctx.boss or item.key ~= "fixate"
        or not GazeEnabled(ctx, item) or not _G.UIParent:IsVisible() then return false end
    if not (api and api.Public and api.Hostile and _G.issecretvalue
        and _G.UnitShouldDisplaySpellTargetName and _G.UnitSpellTargetName) then return false end
    unit = api.Public(unit)
    if type(unit) ~= "string" or unit == "" or not api.Hostile(unit) then return false end
    local now = Now()
    if TargetConflict(item.uid, now) then return false end
    local tile = Tile(live, "alert")
    if gazeTarget.item then ClearGaze(tile) end
    if not tile.gaze then
        tile.gaze = Label(tile.frame, 22)
        tile.gaze:Hide()
    end
    local ok, painted = pcall(PaintGaze, unit, tile.gaze)
    if not ok or not painted then ClearGaze(tile); return false end
    gazeTarget.item, gazeTarget.at = item, now + gazeTarget.span
    gazeTarget.uid, gazeTarget.key = item.uid, item.uid
    live.rows.alert[#live.rows.alert + 1] = gazeTarget
    Render(live, "alert", now)
    SyncClock(now, nil, gazeTarget)
    return gazeTarget.item ~= nil
end
local function AuraVisual(ctx, item)
    if item.source ~= "aura" or item.unit and item.unit ~= "player" then return end
    return RoleVisual(ctx, item)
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
    if item.id == 1258971 or item.dispelType == "Disease" then return "disease", "dispel" end
    if item.isBossAura == true then return "boss", "boss" end
    -- 独立预热两种不可变筛选条件，同一副本跨首领时不改原生容器。
    if encounter and encounter.externalDebuffs then return "external", "external" end
    return "shared", "encounter"
end
local function NativeInitializer(entry)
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
    -- The adapter catches optional tank binding failures. Do not fault all
    -- raid monitors when just one of these display slots is unavailable.
    return entry.tank and Initialize or Guarded(Initialize, true)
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
        if token then cols = min(3, cols) end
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
            maxFrameCount = (mode == "exact" or mode == "personal") and 1 or token and cols or 3,
            groupLayout = { layoutIndex = 1, elementWidth = w, elementHeight = h,
                elementSpacing = gapX, lineSpacing = gapY, groupSpacing = 0, groupLineSpacing = 0 },
            layout = { axis = anchors and anchors.FlowLayoutAxis and anchors.FlowLayoutAxis.Horizontal, anchorPoint = "TOPLEFT",
                horizontalGrowth = anchors and anchors.FlowDirection and anchors.FlowDirection.Right,
                verticalGrowth = anchors and anchors.FlowDirection and anchors.FlowDirection.Down,
                maximumLineSize = cols * (w + gapX) - gapX },
            initializeFrame = NativeInitializer(entry) }
        entry.spec.onBindingFailed = Guarded(function(handle)
            if entry.handle == handle then
                HealthyHandle(entry)
                if entry.activeSlot and View.tanks[entry.activeSlot] == entry then View:TankBindingFailed(entry) end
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
                for _, item in ipairs(encounter.items) do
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
            for _, item in ipairs(boss.items) do
                local visual = AuraVisual(ctx, item)
                if item.source == "otherTank" and ctx.role == "T" and ctx.otherTanks and ctx.otherTanks[1]
                    and Unit.CreateRaidHarmfulGroup and live.config.layout.aura.show then
                    local choice = RoleVisual(ctx, item)
                    if choice and choice.on and choice.view == "aura" then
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
SyncNative = function()
    local shared, disease, boss, external = false, false, false, false
    for _, obs in ipairs(View.observers) do
        if obs.unknown and obs.nativeKey then
            shared = shared or obs.nativeKey == "shared"
            external = external or obs.nativeKey == "external"
            disease = disease or obs.nativeKey == "disease"
            boss = boss or obs.nativeKey == "boss"
        end
    end
    -- 主栏只开一类。可选的自身来源格单独判定，与外来来源栏互斥。
    local broad = shared and "shared" or external and "external" or disease and boss and "shared"
        or disease and "disease" or boss and "boss"
    View.blockedLane, View.blockedWhy = nil, nil
    local category = broad and View.native[broad]
    local handle = HealthyHandle(category)
    if not handle then
        if broad then
            View.blockedLane = broad
            View.blockedWhy = category and category.reason == "player-harmful-bind-failed" and "failed"
                or View.prewarmPending and "pending" or "unbound"
        end
        return
    end
    -- 只按仍在显示的本人减益避重。观测快照可能早于倒计时到期，副坦与本人也可能同号。
    for _, row in ipairs(live.rows.aura) do
        local item = row.item
        if item.source == "aura" and not item.helpful and not ExcludesItem(handle, item)
            and not (broad == "external" and row.selfSource == true)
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
    frame:SetScale(scale)
    frame:ClearAllPoints()
    local bridge = HUD.LayoutBridge
    local anchor = bridge and bridge.GetRaidAnchor and bridge:GetRaidAnchor("aura", cfg)
    if anchor then
        frame:SetPoint("CENTER", anchor, "CENTER", dx, dy)
    else
        frame:SetPoint("CENTER", _G.UIParent, "TOPLEFT",
            _G.UIParent:GetWidth() * cfg.x / (scale * 100) + dx,
            -_G.UIParent:GetHeight() * cfg.y / (scale * 100) + dy)
    end
    frame:SetAlpha(cfg.opacity / 100)
end
local function DrawTank(force)
    local tanks = View.tanks
    if not (tanks[1] or tanks[2]) then return end
    local cfg = live.config and live.config.layout.aura
    local active = cfg and cfg.show and Visible(live)
    local total = tanks[1] and tanks[2] and 2 or 1
    for i = 1, 2 do
        local entry = tanks[i]
        if entry then
            local show = active and HealthyHandle(entry) ~= nil or false
            if show and (force or not entry.shown or entry.publicCount ~= #live.rows.aura or entry.total ~= total) then
                PositionNative(entry, i, total, cfg, 0)
                entry.publicCount, entry.total = #live.rows.aura, total
            end
            if entry.shown ~= show then entry.shown = show; entry.parent:SetShown(show) end
        end
    end
end

local function TankSlot(item, token, index)
    local native = View.native
    local exact = native[index == 2 and item.uid .. ":2" or item.uid]
    local external = View.tankExternal
    local broad = external and "tankExternal" or "tankRole"
    local category = native[index == 2 and broad .. ":2" or broad]
    local handle = exact and exact.tank and HealthyHandle(exact)
    if handle and handle.unit == token then return exact end
    -- 战中名单序号可能双向移动。只复用绑定在该单位的预热槽，优先精确筛选。
    local alternate = native[index == 2 and item.uid or item.uid .. ":2"]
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
    if not token or not units then return 0 end
    local index = units[1] == token and 1 or units[2] == token and 2
    local entry = index and TankSlot(item, token, index)
    return entry and (entry.mode == "exact" and 4 or 8) or 0
end

-- 只看预热绑定和外层显隐，不用受限按钮的数量、层数或位置推断命中。
function View:SetTankFallback(item, token, index)
    if not index and not token then
        for i = 1, 2 do
            if self.tanks[i] then self:SetTankFallback(nil, nil, i) end
        end
        return 16
    end
    local ctx, nextEntry, reason = self.ctx
    local units = ctx and ctx.otherTanks
    index = index or (units and units[2] == token and 2 or 1)
    local old = self.tanks[index]
    if token and units and not ctx.dead and ctx.role == "T" and ctx.boss == item.boss
        and units[index] == token and live.config and live.config.layout.aura.show then
        if old and old.item == item and old.handle and old.handle.unit == token and HealthyHandle(old) then
            nextEntry = old
        else
            nextEntry, reason = TankSlot(item, token, index)
        end
    end
    if old ~= nextEntry then
        if old then
            if old.shown then old.shown = false; old.parent:Hide() end
            old.item, old.activeSlot = nil, nil
        end
        self.tanks[index] = nextEntry
        if nextEntry then nextEntry.item, nextEntry.activeSlot = item, index end
        DrawTank(false)
    end
    if not nextEntry then return reason or 16 end
    if not nextEntry.shown then return 128 end
    return nextEntry.mode == "exact" and 4 or 8
end

function View:TankBindingFailed(entry)
    local ctx, item, index = HUD.RaidContext, entry.item, entry.activeSlot
    local token = entry.mode == "exact" and self.ctx and self.ctx.otherTanks[index]
    local route = self:SetTankFallback(item, token or nil, index)
    local obs = ctx and ctx.pull and ctx.pull.swapObserver
    if obs and obs.item == item and obs.slots[index] then obs.slots[index].route = route end
    if ctx and ctx.capture and ctx.RecordTankRoute and item then
        ctx:RecordTankRoute(item, 256, index)
        ctx:RecordTankRoute(item, route, index)
    end
end

DrawNative = function(broad, force)
    DrawTank(force)
    local cfg = live.config and live.config.layout.aura
    local active = cfg and cfg.show and Visible(live)
    local category = broad and View.native[broad].handle
    local exactCount, exactWidth = 0, 0
    local ring = live.rows.ring[1]
    for _, obs in ipairs(View.observers) do
        local entry = obs.nativeKey and View.native[obs.nativeKey]
        -- 夺魂由机制层精确读取一次。没有公开圆环时让客户端自行筛选原生图标，
        -- 即使查询资格可用也不能假定该次查询成功。共享槽始终不能证明本人命中。
        local fallback = obs.unknown
        if obs.kind == "ring" and SoulRing(obs.item) then fallback = not (ring and ring.soulHint) end
        if fallback and entry and entry.mode == "personal" then
            entry.overlap = broad and broad ~= "external" or false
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
            if entry.shown ~= show then entry.shown = show; entry.parent:SetShown(show) end
            if View.stopped then return end
            entry.index = nil
        end
    end
end

-- Record the public decision and the outer host only. Never inspect
-- restricted children to infer which effect the client displayed.
local function ReportRoutes(ctx, broad, now)
    local category = broad and View.native[broad]
    for _, obs in ipairs(View.observers) do
        if obs.kind == "aura" then
            local flag = 1024
            if obs.unknown then
                local entry = obs.nativeKey and View.native[obs.nativeKey]
                if entry and entry.mode == "exact" and entry.shown then flag = 128
                elseif obs.nativeKey == "personal" then flag = entry and entry.shown and 256 or 512
                elseif obs.nativeKey and category and category.shown then flag = 256
                else flag = 512 end
            elseif obs.present and (not obs.ends or obs.ends > now) then flag = 64 end
            local mode, reason
            if flag == 256 then mode = obs.nativeKey == "personal" and "shared" or broad
            elseif flag == 512 then
                local entry = obs.nativeKey and View.native[obs.nativeKey]
                mode = obs.nativeKey == "personal" and "shared" or broad or View.blockedLane or entry and entry.mode
                if mode == "encounter" then mode = "shared" end
                if mode == "dispel" then mode = "disease" end
                reason = entry and entry.reason == "player-harmful-bind-failed" and "failed"
                    or entry and entry.overlap and "duplicate"
                    or obs.nativeKey ~= "personal" and View.blockedWhy or not Visible(live) and "hidden" or "unbound"
            end
            ctx:RecordAuraRoute(obs.item, flag, mode, reason)
        end
    end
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
    live.allowGenericCast = nil
    self:SetTankFallback()
    for id in pairs(practice.bindings) do practice.bindings[id] = nil end
    self:SetPracticeTarget(false)
    Watch(false)
    ClearPlayerSources()
    for i = #self.observers, 1, -1 do self.observers[i] = nil end
    Clear(live)
    DrawNative(nil, false)
    SyncClock()
end
function View:SetContext(ctx)
    if Faulted() or self.stopped and not ctx then return end
    self.stopped = nil
    local old = self.ctx
    if not ctx or not old or ctx.epoch ~= old.epoch or ctx.map ~= old.map or ctx.boss ~= old.boss or ctx.dead then self:Reset() end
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
    if gazeTarget.item and not GazeEnabled(ctx, gazeTarget.item) then ClearGaze(live.tiles.alert) end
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
                local visual = settings:Visual(item, false)
                local role = visual.roles or item.who
                if not visual.on or not live.config.layout[kind].show or rows[i].snowHint and not SnowEnabled(ctx, item) or
                    rows[i].soulHint and visual.view ~= "ring" or
                    rows[i].moveHint and not AlertVisual(ctx, item) or
                    role and role ~= "ALL" and (not ctx.role or not role:find(ctx.role, 1, true)) then
                    table.remove(rows, i)
                end
            end
        end
    end
    for _, obs in ipairs(self.observers) do obs.keep = false end
    local watch = false
    for _, item in ipairs(encounter.items) do
        local visual = AuraVisual(ctx, item)
        if visual then
            if visual.on and live.config.layout[visual.view].show then
                local obs
                for _, current in ipairs(self.observers) do
                    if current.item == item then obs = current; break end
                end
                if not obs then
                    obs = { item = item, ids = item.ids or { item.id } }
                    self.observers[#self.observers + 1] = obs
                end
                if obs.kind == "aura" and visual.view ~= "aura" then self:Hide("aura", item.uid) end
                obs.keep, obs.kind = true, visual.view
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
    if not row or not (geometry or glow or field == "texts" or field == "size" or field == "opacity" or field == "x" or field == "y" or field == "color") then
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
        elseif type(value) ~= type(row[field]) or field == "color" and not value:match("^#%x%x%x%x%x%x$") then return false end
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
    if geometry or field == "texts" then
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
        if tile.gaze and gazeTarget.item then pcall(ClearGaze, tile) end
        if tile.snow then pcall(ClearSnow, tile) end
        for _, slot in ipairs(tile.slots) do
            if not pcall(StopSlot, slot) then
                -- A broken glow/clock must not strand a different driver.
                pcall(EndBar, slot)
                if slot.motion then pcall(slot.motion.Stop, slot.motion) end
                if slot.settle then pcall(slot.settle.Stop, slot.settle) end
                slot.settleAt, slot.axisKey, slot.axisEnd, slot.axisRow = nil, nil, nil, nil
                if slot.fading and Animation and Animation.StopTarget then
                    pcall(Animation.StopTarget, Animation, slot.frame, "yhud-raid-sample", false)
                    pcall(slot.frame.SetAlpha, slot.frame, 1)
                end
                slot.inMotion, slot.fading, slot.revealAt = nil, nil, nil
            end
        end
    end
    layer.config = nil
end
function View:Stop()
    if self.stopped then return end
    self.stopped, self.ctx, self.prewarmPending = true, nil, nil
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
    self.tanks[1], self.tanks[2], self.tankExternal = nil, nil, nil
    for _, entry in pairs(self.native) do
        local handle = entry.handle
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
