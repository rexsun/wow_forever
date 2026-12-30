local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
if not (HUD and YUI.IsForever) or HUD.BattlegroundSettings then return end

local Settings = { framePrefix = "YUI_YHUD_Battleground_", defaultInfoY = -60 }
HUD.BattlegroundSettings = Settings

-- 与 SharedMedia 注册的 H2 键一致。缺少材质包时 GUI2 使用纯色。
Settings.defaultTimerTexture = " |cFFFF00FFY|r|cFFFF6666U|r|cFFFF9900I|r |CFFBA55D3H2|r"
local defaultTimers = {
    gap = 0, fillTexture = Settings.defaultTimerTexture, gradient = true, endColor = "#ff7100",
    sheen = true, track = false, border = false, edge = false,
}

-- The character switch is independent of layout drafts and profile imports.
function HUD:IsBattlegroundEnabled()
    local row = self.consolePreferences or self:LoadConsolePreferences()
    return row ~= nil and row.battlegroundEnabled ~= false
end

function HUD:SetBattlegroundEnabled(on)
    if type(on) ~= "boolean" then return false, "invalid-settings" end
    local row, code = self:LoadConsolePreferences()
    if not row then return false, code end
    if (row.battlegroundEnabled ~= false) == on then return true end
    row.battlegroundEnabled = on
    local bg = self.Battleground
    if bg then
        if on and self:IsEnabled() then bg:Start() else bg:Stop() end
    end
    return true
end

local function Number(n, fallback, low, high)
    if type(n) ~= "number" or n ~= n or n < low or n > high then return fallback end
    return n
end

local function Pixels(n, fallback, low, high)
    return math.floor(Number(n, fallback, low, high) + .5)
end

local timerColors = {
    gold = { .97, .72, .39 }, blue = { .31, .63, .87 }, green = { .37, .73, .62 },
    purple = { .68, .55, .85 }, red = { .8, .4, .38 },
}
Settings.timerColors = timerColors

-- 旧方案继续使用预设键。自选颜色只保存 RGB，透明度由组件统一控制。
local function NormalizeTimerColor(key, fallback)
    if timerColors[key] then return key end
    if type(key) == "string" and key:match("^#%x%x%x%x%x%x$") then return key:lower() end
    return fallback or "gold"
end

function Settings:TimerColor(key)
    key = NormalizeTimerColor(key)
    local color = timerColors[key]
    if color then return color[1], color[2], color[3] end
    return tonumber(key:sub(2, 3), 16) / 255, tonumber(key:sub(4, 5), 16) / 255,
        tonumber(key:sub(6, 7), 16) / 255
end

local points = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

-- 方案只保存稳定框体名和一层屏幕回退。临时投影与导入的循环关系退回原 x/y。
local function Anchor(value, key, rows)
    if type(value) ~= "table" or value.version ~= 2 then return end
    local a, o = value.anchor, value.offset
    if type(a) ~= "table" or not points[a.point] or not points[a.relativePoint]
        or type(o) ~= "table" or not Number(o.x, nil, -4096, 4096)
        or not Number(o.y, nil, -4096, 4096) then return end
    local name = a.relative
    if type(name) ~= "string" or name == "" or #name > 160 or name:find("[%s%c|]")
        or name:match("^YUI_YHUD_Design") or name:match("^YUI_YHUD_RaidPreview_")
        or name:match("^YUI_YHUD_BattlegroundPreview_") or name:match("^YUI_LayoutOverlay_")
        or (not key and name ~= "UIParent") then return end
    local prefix = Settings.framePrefix
    if name:sub(1, #prefix) == prefix then
        local other = key == "info" and "timers" or "info"
        if name ~= prefix .. other then return end
        local link = type(rows[other]) == "table" and rows[other].placement
        local parent = type(link) == "table" and link.anchor
        if type(parent) == "table" and parent.relative == prefix .. key then return end
    end
    return {
        version = 2, anchor = { point = a.point, relative = name, relativePoint = a.relativePoint },
        offset = { x = o.x, y = o.y }, fallback = key and Anchor(value.fallback) or nil,
    }
end

local function Component(rows, key, x, y)
    local row = rows[key]
    -- 仅新建和重置采用新外观。旧版计时配置可能省略默认字段，仍按原规则补齐。
    if type(row) ~= "table" or not next(row) then
        row = key == "timers" and defaultTimers or {}
    end
    local cfg = {
        enabled = row.enabled ~= false,
        x = Number(row.x, x, -4096, 4096), y = Number(row.y, y, -4096, 4096),
        scale = Number(row.scale, 1, 0.55, 1.6), alpha = Number(row.alpha, 1, 0.1, 1),
        placement = Anchor(row.placement, key, rows),
    }
    if key == "info" then
        cfg.width = Pixels(row.width, 118, 80, 186)
        cfg.height = Pixels(row.height, 16, 12, 30)
        cfg.font = Pixels(row.font, 15, 11, 20)
        cfg.size = Pixels(row.size, 26, 18, 40)
        cfg.space = Pixels(row.space, 14, 4, 30)
        cfg.count = Pixels(row.count, 12, 9, 18)
    else
        cfg.width = Pixels(row.width, 182, 108, 360)
        cfg.height = Pixels(row.height, 22, 18, 40)
        cfg.size = Pixels(row.size, 24, 16, 36)
        cfg.gap = Pixels(row.gap, 6, 0, 20)
        cfg.iconGap = Pixels(row.iconGap, 4, 0, 16)
        cfg.stripHeight = Pixels(row.stripHeight, 7, 4, 14)
        cfg.barRadius = Pixels(row.barRadius, 6, 0, 12)
        cfg.alertPeriod = Pixels(row.alertPeriod, 14, 9, 24)
        if HUD.NormalizeTimerBarAppearance then HUD:NormalizeTimerBarAppearance(cfg, row) end
        cfg.iconX = Pixels(row.iconX, 0, -32, 32)
        cfg.iconY = Pixels(row.iconY, 0, -20, 20)
        cfg.radius = Pixels(row.radius, 0, 0, 12)
        cfg.fillHeight = Pixels(row.fillHeight, 100, 10, 100)
        cfg.track = row.track ~= false
        cfg.border = row.border ~= false
        cfg.edge = row.edge ~= false
        cfg.gradient = row.gradient == true
        cfg.sheen = row.sheen == true
        cfg.endColor = NormalizeTimerColor(row.endColor, "#ffe498")
        cfg.font = Pixels(row.font, 14, 11, 18)
        cfg.digits = Pixels(row.digits, 15, 11, 20)
        cfg.color = NormalizeTimerColor(row.color)
        cfg.fillTexture = HUD.NormalizeRaidTimelineTexture
            and HUD:NormalizeRaidTimelineTexture(row.fillTexture) or "solid"
    end
    return cfg
end

function Settings:Normalize(input)
    local v = type(input) == "table" and input or {}
    return {
        info = Component(v, "info", 0, self.defaultInfoY), timers = Component(v, "timers", 180, -20),
        points = v.points ~= false, forecast = v.forecast ~= false,
        capture = v.capture == true, flag = v.flag ~= false, res = v.res ~= false,
        boss = v.boss ~= false, start = v.start ~= false,
        style = v.style == "axis" and "axis" or "bars",
        fill = v.fill ~= false, replace = v.replace == nil or v.replace == true,
    }
end

local defaults = Settings:Normalize()

local max, min, ceil = math.max, math.min, math.ceil
Settings.axisLength = 200

-- 共享本地尺寸。无样本时按最多八个目标预留，战歌双旗保持额外间距。
function Settings:MeasureInfo(layout, count)
    local cfg = layout.info and layout.info.width and layout.info or defaults.info
    local center = max(100, ceil(cfg.font * 100 / defaults.info.font))
    local bar = max(cfg.height, cfg.font + 1)
    local top = max(34, bar + 8)
    local width = 2 * (cfg.width + 26) + center
    -- 战歌沿用双旗额外间距。其余地图仅在 5:00 或 +200 可能挤在一起时扩大中心距。
    local pitch = cfg.size + cfg.space
    pitch = count == 2 and pitch + 48 or max(pitch, ceil(cfg.count * 2.5))
    if layout.points ~= false then
        width = max(width, (count or 8) * pitch)
        return width, top + cfg.size + cfg.count + 10, top, bar, center, pitch
    end
    return width, top, top, bar, center, pitch
end

function Settings:MeasureTimers(layout, count)
    local cfg = layout.timers and layout.timers.width and layout.timers or defaults.timers
    if layout.style == "axis" then
        -- 保留原时间轴较大的徽记。条宽和条高只影响计时条，主轴不含上方候场区。
        local size = cfg.size + 8
        local width = size + 164 + max(0, cfg.font - defaults.timers.font) * 7
            + max(0, cfg.digits - defaults.timers.digits) * 3
        return width, self.axisLength + size, size, size + cfg.gap, size
    end
    local bar = max(cfg.height, cfg.font + 2, cfg.digits + 2)
    local styled = cfg.barStyle == "full" or cfg.barStyle == "split"
    if cfg.barStyle == "split" then
        bar = max(cfg.font, cfg.digits) + 10 + cfg.stripHeight
    elseif styled then
        bar = max(cfg.height, cfg.font + 4, cfg.digits + 4)
    end
    local height = max(cfg.size, bar + ((styled or cfg.border == false) and 0 or 2))
    local step = height + cfg.gap
    local rows = max(1, min(4, count or 0))
    local footer = count and count > 4 and 20 or 0
    -- 两侧对称留出图标越界的空间，偏移不挪动进度条中心，也不改变行距。
    local padX = max(0, -(cfg.iconX or 0))
    local padY = max(0, math.abs(cfg.iconY or 0) - math.floor((height - cfg.size) / 2))
    return cfg.size + (cfg.iconGap or 4) + cfg.width + (styled and 0 or 2) + 2 * padX,
        height + (rows - 1) * step + footer + 2 * padY,
        height, step, cfg.size, bar, padX, padY
end

function Settings:GetFrameSize(key, layout, count)
    local width, height
    if key == "info" then width, height = self:MeasureInfo(layout or defaults, count)
    elseif key == "timers" then width, height = self:MeasureTimers(layout or defaults, count) end
    return width, height
end

local function Draft()
    local ui, designer = HUD.DesignerUI, HUD.Designer
    local session = ui and ui.active and designer and designer:GetSession()
    local draft = session and not session.closed and session.draft
    if draft and not draft.closed and draft.root then return draft, session end
end

-- Runtime callers can explicitly request the committed layout even while editing.
function Settings:Get(useDraft)
    local draft = useDraft ~= false and Draft()
    if draft then return draft.root.battleground or defaults end
    local profile = HUD:GetConfigProfile()
    return profile and profile.battleground or defaults
end

local function ApplyPatch(component, fields, page)
    local draft, session = Draft()
    if not draft then return false, "designer-not-open" end
    local ui = HUD.DesignerUI
    if session.saving or ui.saving or ui.busyKind or ui.designOperation
        or ui.designerMode ~= "battleground" then return false, "designer-busy" end
    if component and component ~= "info" and component ~= "timers" then return false, "invalid-component" end
    if fields ~= nil and type(fields) ~= "table" then return false, "invalid-settings" end
    local nextLayout = Settings:Normalize(draft.root.battleground)
    if page == "common" then
        for key, value in pairs(defaults) do
            if type(value) == "boolean" then nextLayout[key] = value end
        end
    elseif page then
        local current, reset = nextLayout[page], defaults[page]
        for key, value in pairs(reset) do
            if key ~= "enabled" and key ~= "x" and key ~= "y" and key ~= "placement" then
                current[key] = value
            end
        end
        if page == "timers" then
            nextLayout.style = defaults.style
            current.barPalettes = nil
        end
    elseif fields == nil then
        if component then nextLayout[component] = defaults[component] else nextLayout = defaults end
    else
        local target = component and nextLayout[component] or nextLayout
        -- 普通画布拖动或重置回到屏幕坐标，YMove 提交时同时带上相对锚点。
        if component and (fields.x ~= nil or fields.y ~= nil) then target.placement = nil end
        for k, value in pairs(fields) do
            local v = value
            if component and k == "placement" then
                v = Anchor(v, component, nextLayout)
                if not v then return false, "invalid-settings" end
            elseif component == "timers" and k == "alertColor" then
                if type(v) ~= "string" or not v:match("^#%x%x%x%x%x%x$") then return false, "invalid-settings" end
            elseif component == "timers" and k == "barPalettes" then
                if not HUD:IsRaidBarPalettes(v) then return false, "invalid-settings" end
            elseif component == "timers" and (k == "barStyle" or k == "barFinish" or k == "alertMode") then
                if not HUD:IsRaidTimelineChoice(k, v) then return false, "invalid-settings" end
            elseif type(v) ~= type(target[k]) or type(v) == "table" then
                return false, "invalid-settings"
            end
            target[k] = v
        end
    end
    local ok, code, changed = HUD.ProfileModel:SetBattlegroundSettings(draft, nextLayout)
    if ok and changed and not ui.battlegroundLayoutActive then ui:RefreshBattlegroundPreview() end
    return ok, code, changed
end

function Settings:Patch(component, fields)
    return ApplyPatch(component, fields)
end

-- 只改条身外观。保留布局、字号、图标、整体透明度、YMove 锚点和显隐。
local timerPresets = {
    clean = { track = false, border = false, edge = false, sheen = false },
    orbit = {
        track = true, border = false, edge = false, radius = 3, fillHeight = 100,
        fillTexture = "solid", color = "#cb6e8a", endColor = "#ffe498", gradient = true, sheen = true,
    },
}

function Settings:ApplyTimerPreset(key)
    if key == "palette" or key == "sample" then
        local row = self:Get().timers
        local patch = { barPalettes = HUD:CopyValue(row.barPalettes or {}) }
        patch.barPalettes[row.barFinish] = nil
        if key == "sample" then
            patch.width, patch.gap, patch.iconGap, patch.barRadius = 180, 7, 0, 6
            patch.alertMode, patch.alertColor, patch.alertPeriod = "pulse", "#ffac3e", 14
            if row.barStyle == "split" then patch.stripHeight = 7 else patch.height = 27 end
        end
        return self:Patch("timers", patch)
    end
    local preset = timerPresets[key]
    if not preset then return false, "invalid-preset" end
    return self:Patch("timers", preset)
end

function Settings:ResetPage(key)
    if key ~= "info" and key ~= "timers" and key ~= "common" then return false, "invalid-component" end
    return ApplyPatch(nil, nil, key)
end
