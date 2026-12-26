local Native = _G.YUI and _G.YUI.NativeInterface
local A = Native and Native.PlayerAuras
if not A then return end

local GUI = _G.YUI.GUI2
local BASE = 32
local regions = setmetatable({}, { __mode = "k" })
local recipes = setmetatable({}, { __mode = "k" })

-- 增益、减益即使选用同一个形状，也各自保留一份配方。
local function Recipe(cfg)
    local skins, id = GUI.IconSkins, cfg.skinId
    if not skins.definitions[id] then id = skins.defaultId end
    local shapeId = cfg.followTheme and A.appliedThemeSkin or id
    local options = cfg.skinOptions
    local cached = recipes[options]
    if not cached or cached.id ~= id or cached.shapeId ~= shapeId then
        local recipe = skins:Resolve({ skinId = id, skinOptions = options }, "NativeInterface")
        recipe.shape = skins.definitions[shapeId].shape
        recipe.customColor = options[id] and options[id].borderColor ~= nil
        recipe.customBorder = options[id] and options[id].border ~= nil
        cached = { id = id, shapeId = shapeId, recipe = recipe }
        recipes[options] = cached
    end
    return cached.recipe
end

local function NewMask(parent, texture)
    local mask = parent:CreateMaskTexture()
    mask:SetAllPoints(texture)
    return mask
end

local function CreateRegions(owner, debuff)
    local border = owner:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("CENTER")
    border:SetColorTexture(1, 1, 1, 1)
    local icon = owner:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER")

    local cooldown = CreateFrame("Cooldown", nil, owner, "CooldownFrameTemplate")
    cooldown:EnableMouse(false)
    cooldown:SetAllPoints(icon)
    -- 光环遮住已经消耗的时间，刚获得时图标清晰，临近到期时遮罩接近铺满。
    cooldown:SetReverse(true)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(true)

    -- 层数和角标在遮罩之上，时间始终相对完整的 32 格定位。
    local overlay = GUI:CreateFrame(owner, { allPoints = true, mouse = false, level = cooldown:GetFrameLevel() + 1 })
    local count = overlay:CreateFontString(nil, "OVERLAY")
    count:SetWordWrap(false)
    local duration = overlay:CreateFontString(nil, "OVERLAY")
    duration:SetWordWrap(false)
    local badge
    if debuff then
        badge = overlay:CreateTexture(nil, "ARTWORK")
        badge:SetSize(12, 12)
        badge:SetPoint("TOPLEFT", border, "TOPLEFT")
    end
    -- 原生驱散颜色仍由按钮写入。用户自选的边框单独绘制，切回默认立即恢复类型色。
    local paint = owner:CreateTexture(nil, "BACKGROUND", nil, 1)
    paint:SetAllPoints(border)
    return {
        border = border, paint = paint, icon = icon, cooldown = cooldown, badge = badge,
        count = count, duration = duration, coords = {},
        borderMask = NewMask(owner, border), iconMask = NewMask(owner, icon),
        shadow = GUI:CreateShapeShadow(owner),
    }
end

-- 原生 BuffFrame 在剩余不足 31 秒时以 1.5 秒为周期改变透明度。
-- 原生容器里的光环只向客户端提交静态规则，不从受限按钮读取时间。
local WARNING_TIME, HALF_PERIOD, MIN_ALPHA = 31, 0.75, 0.3
local warningFormat
local function WarningFormat()
    if warningFormat ~= nil then return warningFormat end
    -- 透明文字只提供排版宽度。所有皮肤和栏位共用同一条规则。
    local marker = "00000000"
    local formatter = C_StringUtil.CreateNumericRuleFormatter()
    formatter:SetBreakpoints({
        { threshold = 0, format = "" },
        { threshold = 0.001, format = marker },
        { threshold = WARNING_TIME, format = "" },
    })
    warningFormat = formatter:FormatNumber(0) == "" and formatter:FormatNumber(1) == marker
        and formatter:FormatNumber(WARNING_TIME) == "" and formatter or false
    return warningFormat
end

local function Pulse(owner, target, from, to)
    local group = owner:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local alpha = group:CreateAnimation("Alpha")
    if alpha:SetTarget(target) == false then return end
    alpha:SetDuration(HALF_PERIOD)
    alpha:SetFromAlpha(from)
    alpha:SetToAlpha(to)
    return group
end

-- 空串时裁剪框的右沿停在图标左侧，临期时展开并露出完整贴图。
-- 只让客户端跟随锚点，不读取文字、尺寸或剩余时间。倒计时独立显示。
local function CreateWarningClip(r)
    local cd = r.cooldown
    local formatter = WarningFormat()
    if not formatter then return end
    local text = cd:GetCountdownFontString()
    if not text:SetFont(GUI:GetDefaultFont(), BASE / 2, "") then return end
    text:SetAlpha(0)
    text:SetTextColor(0, 0, 0, 0)
    text:SetShadowOffset(0, 0)
    text:SetWordWrap(false)
    text:ClearAllPoints()
    text:SetWidth(0)
    text:SetPoint("LEFT", r.icon, "LEFT", -8, 0)
    cd:SetCountdownFormatter(formatter)
    cd:SetMinimumCountdownDuration(0)

    local level = cd:GetFrameLevel()
    local clip = GUI:CreateFrame(cd, {
        mouse = false, level = level, template = "DisableUntrustedLayoutScriptsTemplate",
    })
    clip:SetClipsChildren(true)
    clip:SetHeight(BASE + 4)
    clip:SetPoint("LEFT", text, "LEFT", -8, 0)
    clip:SetPoint("RIGHT", text, "RIGHT", 0, 0)
    return GUI:CreateFrame(clip, {
        mouse = false, level = level, allPoints = r.icon, template = "DisableUntrustedLayoutScriptsTemplate",
    })
end

local function BindWarning(r, owner, texture)
    if r.warningGroup == nil then
        r.warningGroup = false
        local host = r.weaponButton and r.cooldown or CreateWarningClip(r)
        if not host then return false end
        local shade = host:CreateTexture(nil, "OVERLAY")
        shade:SetAllPoints(host)
        shade:SetVertexColor(0, 0, 0)
        shade:SetAlpha(0)
        r.warningShade = shade
        r.warningGroup = Pulse(owner, shade, 0, 1 - MIN_ALPHA) or false
    end
    if not r.warningGroup then return false end
    r.warningShade:SetTexture(texture)
    if not r.warningBound and not r.weaponButton then
        owner:AddAuraShownAnimation(r.warningGroup)
        r.warningBound = true
    end
    return true
end

local function ApplySkin(r, recipe, outlined, owner, buff)
    local shape = recipe.shape
    local edge = outlined and not recipe.customBorder and "medium" or recipe.border
    local material = GUI:IsIconBorderMaterial(edge)
    -- 圆角内容遮罩只负责裁剪。和 GUI2 图标槽一样，在图案上方绘制独立轮廓。
    local borders = GUI.IconAppearanceBorderTextures
    local family = buff and _G.YUI.IsForever and borders and GUI:GetIconBorderFamily(shape, edge)
    local stroke = family and borders[family] and borders[family][GUI:GetIconBorderThickness(edge)] or nil
    local override = material or recipe.customColor or stroke ~= nil
    r.border:SetAlpha((override or edge == "none") and 0 or 1)
    r.paint:SetShown(override and edge ~= "none" or false)
    if stroke then
        r.paint:SetDrawLayer("OVERLAY", 1)
        r.paint:SetTexture(stroke)
        if material then
            r.paint:SetVertexColor(1, 1, 1, 1)
        elseif outlined and not recipe.customColor then
            r.paint:SetVertexColor(GUI:GetColor("color.state.warning"))
        else
            local color = recipe.borderColor
            r.paint:SetVertexColor(color[1], color[2], color[3], color[4])
        end
    else
        if r.stroke then
            r.paint:SetDrawLayer("BACKGROUND", 1)
            r.paint:SetVertexColor(1, 1, 1, 1)
        end
        if material then
            local materialFamily = GUI:GetIconBorderFamily(shape, edge)
            r.paint:SetTexture(borders[materialFamily][GUI:GetIconBorderThickness(edge)])
        elseif override then
            local color = recipe.borderColor
            r.paint:SetColorTexture(color[1], color[2], color[3], color[4])
        end
    end
    r.stroke = stroke
    local w, h = GUI:GetIconAppearanceSize(BASE, shape)
    local outer = GUI:GetIconAppearanceMask(shape, "none")
    local inner = GUI:GetIconAppearanceMask(shape, edge)
    local inset = inner and 0 or GUI:GetIconBorderThickness(edge)
    r.border:SetSize(w, h)
    r.icon:SetSize(w - 2 * inset, h - 2 * inset)
    GUI:ApplyIconTexCoord(r.icon, recipe.zoom, w / h, r.coords)
    if outer and inner then
        r.borderMask:SetTexture(outer, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        r.iconMask:SetTexture(inner, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        if not r.masked then
            r.border:AddMaskTexture(r.borderMask)
            r.icon:AddMaskTexture(r.iconMask)
            r.masked = true
        end
    elseif r.masked then
        r.border:RemoveMaskTexture(r.borderMask)
        r.icon:RemoveMaskTexture(r.iconMask)
        r.masked = false
    end
    if r.masked and not stroke and not r.paintMasked then
        r.paint:AddMaskTexture(r.borderMask)
        r.paintMasked = true
    elseif r.paintMasked and (not r.masked or stroke) then
        r.paint:RemoveMaskTexture(r.borderMask)
        r.paintMasked = false
    end
    local texture = GUI:GetIconCooldownTexture(shape, edge)
    r.cooldown:SetSwipeTexture(texture, 0, 0, 0, 0.8)
    if not r.canvas and (r.weaponButton or (owner.AddAuraShownAnimation and r.cooldown.SetCountdownFormatter)) then
        local ok, bound = pcall(BindWarning, r, owner, texture)
        if not r.weaponButton then r.cooldown:SetHideCountdownNumbers(not (ok and bound)) end
    end
    r.cooldown:SetUseCircularEdge(shape == "circle")
    GUI:ApplyShapeShadow(r.shadow, { enabled = recipe.shadow, shape = shape, color = recipe.shadowColor },
        { anchor = r.border, width = w, height = h })
end

local function ApplyText(r, owner, cfg, prefix, text, scale)
    local point = cfg[prefix .. "Point"]
    local x, y = cfg[prefix .. "X"], cfg[prefix .. "Y"]
    local size, color = cfg[prefix .. "Size"], cfg[prefix .. "Color"]
    local key = prefix .. "Style"
    local last = r[key]
    local target = A.textTargets[r.kind][prefix]
    GUI.FontStyle.ApplyConfigFont(text, target, cfg, size / scale)
    if not last or last.color ~= color then
        text:SetTextColor(GUI.FontStyle.ConfigColor(target, cfg))
    end
    if not last or last.scale ~= scale or last.size ~= size then
        text:SetHeight((size + 2) / scale)
    end
    if not last or last.scale ~= scale or last.point ~= point or last.x ~= x or last.y ~= y then
        text:ClearAllPoints()
        if point == "BELOW" then
            text:SetPoint("TOP", owner, "BOTTOM", x / scale, y / scale)
        else
            text:SetPoint(point, r.border, point, x / scale, y / scale)
        end
    end
    last = last or {}
    last.scale, last.size, last.color = scale, size, color
    last.point, last.x, last.y = point, x, y
    r[key] = last
end

local function ApplyStyle(r, owner, kind, cfg, isEnchant)
    local recipe = Recipe(cfg)
    local debuff = kind == "debuffs"
    local enchant = not debuff and isEnchant == true
    if r.recipe ~= recipe or r.kind ~= kind or r.enchant ~= enchant then
        ApplySkin(r, recipe, debuff or enchant, owner, not debuff)
        if enchant then
            r.border:SetVertexColor(GUI:GetColor("color.state.warning"))
        elseif not debuff then
            local c = recipe.borderColor
            r.border:SetVertexColor(c[1], c[2], c[3], c[4])
        end
        r.recipe, r.kind, r.enchant = recipe, kind, enchant
    end

    local scale = cfg.size / BASE
    ApplyText(r, owner, cfg, "time", r.duration, scale)
    ApplyText(r, owner, cfg, "count", r.count, scale)
    r.size = cfg.size
    if r.showTime ~= cfg.showTime then
        r.duration:SetShown(cfg.showTime)
        r.showTime = cfg.showTime
    end
    if r.showCount ~= cfg.showCount then
        r.count:SetAlpha(cfg.showCount and 1 or 0)
        r.showCount = cfg.showCount
    end
    if r.showSwipe ~= cfg.showSwipe then
        r.cooldown:SetDrawSwipe(cfg.showSwipe)
        r.showSwipe = cfg.showSwipe
    end
end

-- 只给原生计时绑定传格式规则。真实光环的剩余时间始终由客户端处理。
local formats = { native = {} }
local function DurationOptions(mode)
    if formats[mode] then return formats[mode] end
    local formatter
    if mode == "compact" then
        formatter = GUI:GetDurationTextFormatter(0)
    elseif C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
        local rounding = Enum.NumericRuleFormatRounding
        local down, up = rounding.Down, rounding.Up
        local rules = {}
        local smart = mode == "smart"
        if smart then
            rules[1] = { threshold = 0, min = 0, step = 0.1, rounding = down, format = "%.1f" }
            rules[2] = { threshold = 10, step = 1, rounding = down, format = "%d" }
        end
        rules[#rules + 1] = { threshold = smart and 60 or 0, format = "%d:%02d", components = {
            { div = 60, step = 1, rounding = down }, { mod = 60, step = 1, rounding = down },
        } }
        if smart then
            rules[#rules + 1] = { threshold = 600, format = "%dm", components = {
                { div = 60, step = 1, rounding = up },
            } }
        end
        rules[#rules + 1] = { threshold = 3600, format = "%dh", components = {
            { div = 3600, step = 1, rounding = up },
        } }
        formatter = C_StringUtil.CreateNumericRuleFormatter()
        formatter:SetBreakpoints(rules)
    end
    if not formatter then return formats.native end
    formats[mode] = { textFormatter = formatter }
    return formats[mode]
end

-- 时间文字有独立的原生颜色曲线。每栏只缓存当前配色，保留字体组件的自定义透明度。
local warningColors = {}
local function WarningColor(kind, cfg)
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and Enum.DurationTextBindingProperty) then return end
    local cache = warningColors[kind]
    if cache and cache.color == cfg.timeColor then return cache.options end
    local red, green, blue, alpha = GUI.FontStyle.ConfigColor(A.textTargets[kind].time, cfg)
    local curve = C_CurveUtil.CreateColorCurve()
    curve:SetType(Enum.LuaCurveType.Linear)
    for i = math.floor(WARNING_TIME / HALF_PERIOD), 0, -1 do
        local opacity = i % 2 == 0 and alpha or alpha * MIN_ALPHA
        curve:AddPoint(WARNING_TIME - i * HALF_PERIOD, CreateColor(red, green, blue, opacity))
    end
    local options = { curve = curve, property = Enum.DurationTextBindingProperty.RemainingDuration }
    warningColors[kind] = { color = cfg.timeColor, options = options }
    return options
end

local function BindDuration(button, r, cfg)
    if r.timeFormat == cfg.timeFormat and r.timeColor == cfg.timeColor then return end
    local options = DurationOptions(cfg.timeFormat)
    local ok, color = pcall(WarningColor, r.kind, cfg)
    if not (ok and color and pcall(button.SetDurationText, button, r.duration,
        { textFormatter = options.textFormatter, textColor = color })) then
        button:SetDurationText(r.duration, options)
    end
    r.timeFormat, r.timeColor = cfg.timeFormat, cfg.timeColor
end

function A:RestyleButton(button, kind, cfg, isEnchant)
    local r = regions[button]
    if not r or r.kind ~= kind then return false end
    -- 调用方检查按钮，子区域可能已单独受限。整组保留旧样式，等下次允许更新。
    local access = _G.YUI.API.Unit.CanAccessAuraRegion
    if not (access(r.icon) and access(r.border) and access(r.paint) and access(r.count) and access(r.duration)
        and access(r.cooldown) and access(r.iconMask) and access(r.borderMask)
        and (not r.warningShade or access(r.warningShade))
        and (not r.shadow or access(r.shadow.texture))) then return false end
    ApplyStyle(r, button, kind, cfg, isEnchant)
    BindDuration(button, r, cfg)
    return true
end

function A:StyleButton(button, kind, cfg, isEnchant)
    if regions[button] then return self:RestyleButton(button, kind, cfg, isEnchant) end
    button:SetSize(BASE, BASE)
    local r = CreateRegions(button, kind == "debuffs")
    ApplyStyle(r, button, kind, cfg, isEnchant)
    -- 层数默认隐藏单层。计时格式或配色改变时更新文字绑定。
    button:SetIcon(r.icon)
    button:SetApplicationCount(r.count, {})
    BindDuration(button, r, cfg)
    button:SetDurationCooldown(r.cooldown)
    if r.badge then
        local style = Enum.CustomAuraButtonDispelTypeTextureStyle
        button:AddDispelTypeTexture(r.border, { style = style.PreserveAsset, showWithoutDispelType = true })
        button:AddDispelTypeTexture(r.badge, { style = style.Icon })
    end
    regions[button] = r
    return true
end

local samples = {
    buffs = { 135987, 135940, 136078, 135932, 135953, 132333, 136081, 135970 },
    debuffs = { 136207, 136016, 136140, 136182, 135846, 136093, 136139, 136118 },
}
local dispels = { "Magic", "Poison", "Curse", "Disease" }
-- 每个样例用同一组剩余秒数、总秒数绘制文字和遮罩。零时长表示永久光环。
local times = {
    {2700, 3600}, {7.45, 60}, {125, 180}, {7200, 7200}, {37, 60}, {593, 600}, {2.85, 60}, {0, 0},
    {1860, 3600}, {11, 15}, {62, 120}, {3600, 7200}, {45, 60}, {15, 60}, {6.65, 10}, {185, 600},
}

-- 样例和额外武器效果共用与原生按钮相同的单位进位规则。
local nativeFormatter
local function NativeFormatter()
    if not nativeFormatter then
        local units = Enum.SecondsFormatterInterval
        local curve = C_CurveUtil.CreateCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, units.Seconds)
        curve:AddPoint(91, units.Minutes)
        curve:AddPoint(5401, units.Hours)
        curve:AddPoint(129601, units.Days)
        nativeFormatter = C_StringUtil.CreateSecondsFormatter()
        nativeFormatter:SetDefaultAbbreviation(Enum.SecondsFormatterAbbreviation.OneLetter)
        nativeFormatter:SetRounding(Enum.SecondsFormatterRounding.Truncate)
        nativeFormatter:SetCanRoundUpLastUnit(true)
        nativeFormatter:SetMinInterval(units.Seconds)
        nativeFormatter:SetMaxIntervalCurve(curve)
        nativeFormatter:SetDesiredUnitCount(1)
    end
    return nativeFormatter
end

local function SampleDuration(mode, seconds)
    if seconds == 0 then return "" end
    local formatter = DurationOptions(mode).textFormatter
    if formatter then return formatter:FormatNumber(seconds) end
    return NativeFormatter():Format(seconds)
end

-- 无限服借用的武器按钮有已核验的公开到期时间。每项至多等一次，续期和隐藏时取消。
local function StopWeaponWarning(r)
    if r.warningTimer then
        r.warningTimer:Cancel()
        r.warningTimer = nil
    end
    if r.warningGroup then r.warningGroup:Stop() end
end

local function ScheduleWeaponWarning(r)
    if not r.warningGroup or not r.expires then return end
    local left = r.expires - GetTime()
    if left >= WARNING_TIME then
        r.warningTimer = C_Timer.NewTimer(left - WARNING_TIME, r.playWarning)
    elseif left > 0 then
        r.warningGroup:Play()
    end
end

local function WeaponShown(frame)
    local r = regions[frame]
    r.binding:SetEnabled(r.showTime)
    ScheduleWeaponWarning(r)
end

local function WeaponHidden(frame)
    local r = regions[frame]
    r.binding:SetEnabled(false)
    StopWeaponWarning(r)
    if GameTooltip and GameTooltip:IsOwned(r.weaponButton) then GameTooltip:Hide() end
end

-- 鼠标与取消保持由原按钮处理。美化层只绘制该按钮的当前内容。
function A:CreateWeaponEffect(button)
    local frame = GUI:CreateFrame(button, { allPoints = true, mouse = false })
    frame:Hide()
    local r = CreateRegions(frame, false)
    regions[frame] = r
    r.weaponButton, r.frame = button, frame
    r.timer = C_DurationUtil.CreateDuration()
    r.binding = C_DurationUtil.CreateDurationTextBinding()
    r.playWarning = function()
        r.warningTimer = nil
        if r.expires and r.expires > GetTime() and frame:IsVisible() then r.warningGroup:Play() end
    end
    frame:SetScript("OnShow", WeaponShown)
    frame:SetScript("OnHide", WeaponHidden)
    return r
end

function A:UpdateWeaponEffect(r, cfg, slot, icon, charges, expires)
    if r.cfg ~= cfg then
        ApplyStyle(r, r.frame, "buffs", cfg, true)
        local binding = r.binding
        binding:SetToDefaults()
        binding:SetFontString(r.duration)
        binding:SetFormatter(DurationOptions(cfg.timeFormat).textFormatter or NativeFormatter())
        local color = WarningColor("buffs", cfg)
        if color then binding:SetTextColorCurve(color.curve, color.property) end
        binding:SetDuration(r.timer)
        binding:SetEnabled(cfg.showTime and r.frame:IsVisible())
        r.cfg = cfg
    end
    if r.iconID ~= icon then
        r.icon:SetTexture(icon)
        r.iconID = icon
    end
    if r.charges ~= charges then
        r.count:SetText(charges > 1 and tostring(charges) or "")
        r.charges = charges
    end
    -- 只知道剩余时间。以首次看到或续期时的时长为遮罩基准，消耗次数不重启计时。
    if r.slot ~= slot or r.timerIcon ~= icon or not r.expires or math.abs(expires - r.expires) > 0.25 then
        local left = math.max(0, expires - GetTime())
        r.timer:SetTimeFromEnd(expires, left)
        r.cooldown:SetCooldown(expires - left, left)
        r.slot, r.timerIcon, r.expires = slot, icon, expires
        if r.frame:IsVisible() then
            StopWeaponWarning(r)
            ScheduleWeaponWarning(r)
        end
    end
    if not r.frame:IsShown() then r.frame:Show() end
end

function A:HideWeaponEffect(r)
    if not r or not r.frame:IsShown() then return end
    r.frame:Hide()
    r.cooldown:Clear()
    r.slot, r.expires = nil, nil
end

-- 预览只有静态样例，可以直接判断秒数。隐藏、过滤或回收样例时停止动画。
local function ShowSample(frame)
    local r = regions[frame]
    if r and r.pulse and r.expiring then r.pulse:Play() end
end

local function HideSample(frame)
    local r = regions[frame]
    if r and r.pulse then r.pulse:Stop() end
end

function A:UpdateSample(frame, kind, cfg, index)
    local r = regions[frame]
    if not r or not r.canvas then return false end
    local slot = (index or 1) - 1
    local i, sample = slot % #samples[kind] + 1, times[slot % #times + 1]
    local seconds, total = sample[1], sample[2]
    if r.size ~= cfg.size then
        frame:SetSize(cfg.size, cfg.size)
        r.canvas:SetScale(cfg.size / BASE)
    end
    local changed = r.kind ~= kind or r.index ~= i
    local updateSwipe = r.sample ~= sample or r.showSwipe ~= cfg.showSwipe
    ApplyStyle(r, r.canvas, kind, cfg, false)
    if changed then
        r.icon:SetTexture(samples[kind][i])
        r.count:SetText(i == 1 and "3" or "")
        r.badge:SetShown(kind == "debuffs")
        if kind == "debuffs" then
            local dispel = dispels[slot % #dispels + 1]
            AuraUtil.SetAuraBorderColor(r.border, dispel)
            AuraUtil.SetAuraDispelTypeIcon(r.badge, dispel)
        end
        r.index = i
    end
    if updateSwipe then
        if cfg.showSwipe and total > 0 then
            -- 静态预览按比例映射到一分钟，长效光环也无需回溯数小时的系统时间。
            r.cooldown:SetCooldown(GetTime() - 60 * (1 - seconds / total), 60)
            r.cooldown:Pause()
        else
            r.cooldown:Clear()
        end
    end
    if r.sample ~= sample then
        local expiring = seconds > 0 and seconds < WARNING_TIME
        if expiring and not r.pulse then
            r.pulse = Pulse(frame, r.canvas, 1, MIN_ALPHA)
            frame:HookScript("OnShow", ShowSample)
            frame:HookScript("OnHide", HideSample)
        end
        r.expiring = expiring
        if not expiring then HideSample(frame)
        elseif frame:IsVisible() then ShowSample(frame) end
    end
    if r.sample ~= sample or r.timeFormat ~= cfg.timeFormat then
        r.duration:SetText(SampleDuration(cfg.timeFormat, seconds))
        r.sample, r.timeFormat = sample, cfg.timeFormat
    end
    return true
end

function A:CreateSample(parent, kind, cfg, index)
    local frame = GUI:CreateFrame(parent, { mouse = false })
    local canvas = GUI:CreateFrame(frame, { width = BASE, height = BASE, mouse = false })
    canvas:SetPoint("CENTER")
    local r = CreateRegions(canvas, true)
    r.canvas = canvas
    regions[frame] = r
    self:UpdateSample(frame, kind, cfg, index)
    return frame
end
