local Native = _G.YUI and _G.YUI.NativeInterface
local A = Native and Native.PlayerAuras
if not A then return end

local YUI = _G.YUI
local Security = YUI.API.Security
local bars = {}
local holderNames = { buffs = "YUIPlayerBuffsHolder", debuffs = "YUIPlayerDebuffsHolder" }

local PREVIEW_ROWS = 3

local function Left(point)
    return point == "TOPLEFT" or point == "BOTTOMLEFT"
end

local function Bottom(point)
    return point == "BOTTOMLEFT" or point == "BOTTOMRIGHT"
end

local function MinimapAnchor()
    return YUI.YMap and "YMapMinimapPlacementAnchor" or "Minimap"
end

-- 用增长起点换算偏移，让四种排列方向的默认右上角一致。
local function DefaultPlacement(bar)
    local x = Left(bar.point) and -bar.width or 0
    local y = (bar.kind == "debuffs" and -140 or 0) - (Bottom(bar.point) and bar.height or 0)
    return {
        version = 2,
        anchor = { point = bar.point, relative = MinimapAnchor(), relativePoint = "TOPLEFT" },
        offset = { x = x - 5, y = y },
        fallback = {
            version = 2,
            anchor = { point = bar.point, relative = "UIParent", relativePoint = "TOPRIGHT" },
            offset = { x = x - 216, y = y - 1 },
        },
    }
end

-- 互相锚定时，目标栏可能稍后才加载，或因武器效果暂时交还原生显示。
-- 只向 YMove 提供几何信息，保存的位置、占位和真实框体切换由布局系统管理。
if YUI.Layout and YUI.Layout.RegisterAnchorProvider then
    for key, name in pairs(holderNames) do
        local kind = key
        YUI.Layout:RegisterAnchorProvider(A.layoutIds[kind], {
            name = name,
            resolve = function()
                local cfg = A:GetConfig()[kind]
                local point, _, _, width, height = A:GetGeometry(kind, cfg)
                return DefaultPlacement({ kind = kind, point = point, width = width, height = height }), width, height, 1
            end,
        })
    end
end

-- 编辑框包住三排样例，保留真实外框的尺寸和其他框体的锚点。
local function PreviewBounds(bar)
    local cfg = bar.cfg
    local _, gap, timeHeight = A:GetGeometry(bar.kind, cfg)
    local height = PREVIEW_ROWS * (cfg.size + gap + timeHeight) - gap
    local dy = (bar.height - height) / 2
    return bar.width, height, 0, Bottom(bar.point) and -dy or dy
end

local function ArrangeSamples(bar)
    local cfg = bar.cfg
    if not bar.preview then
        bar.preview = YUI.GUI2:CreateFrame(bar.holder, { allPoints = true, mouse = false, hidden = true })
    end
    local point, gap, timeHeight = A:GetGeometry(bar.kind, cfg)
    local dx = (cfg.size + gap) * (Left(point) and 1 or -1)
    local dy = (cfg.size + gap + timeHeight) * (Bottom(point) and 1 or -1)
    local base = Bottom(point) and timeHeight or 0
    local count = cfg.perRow * PREVIEW_ROWS
    for index = 1, count do
        local sample = bar.samples[index]
        if not sample then
            sample = A:CreateSample(bar.preview, bar.kind, cfg, index)
            sample:EnableMouse(false)
            bar.samples[index] = sample
        else
            A:UpdateSample(sample, bar.kind, cfg, index)
        end
        sample:ClearAllPoints()
        sample:SetPoint(point, bar.preview, point, ((index - 1) % cfg.perRow) * dx,
            base + math.floor((index - 1) / cfg.perRow) * dy)
        sample:Show()
    end
    for index = count + 1, #bar.samples do bar.samples[index]:Hide() end
end

local function Preview(bar, visible)
    visible = visible and bar.enabled and not Security.InCombatLockdown() or false
    if bar.previewing == visible then return end
    if visible then
        ArrangeSamples(bar)
        bar.preview:Show()
    else
        bar.preview:Hide()
    end
    bar.previewing = visible
    A:SetPreviewing(bar.kind, visible)
end

local function NewBar(kind, id, holder)
    local bar = { kind = kind, id = id, holder = holder, samples = {}, enabled = false, previewing = false }
    local other = kind == "buffs" and "debuffs" or "buffs"
    local map = YUI.YMap
    bar.spec = {
        frame = holder, title = Native:GetLocaleText("player_auras." .. kind),
        category = "component", editModeCategory = "information",
        movable = true, snap = true, combatProtected = true,
        lateAnchorTargets = {
            { name = holderNames[other], label = Native:GetLocaleText("player_auras." .. other) },
            { name = MinimapAnchor(),
                label = map and map:T("settings.section.minimap", "Minimap") or MINIMAP_LABEL },
        },
        defaultPlacement = function() return DefaultPlacement(bar) end,
        getMoverBounds = function() return PreviewBounds(bar) end,
        getClampBounds = function() return bar.width, bar.height end,
        isEditModeEnabled = function() return bar.enabled end,
        openPluginSettings = function()
            local settings = YUI.Settings
            if settings and settings.OpenPlayerAuraSettings then return settings:OpenPlayerAuraSettings(kind) end
            return Native:OpenSettings()
        end,
        onEnterEditMode = function() Preview(bar, YUI.Layout:IsEditMoverVisible(id)) end,
        onExitEditMode = function() Preview(bar, false) end,
        onEditModeFilterChanged = function(_, visible) Preview(bar, visible) end,
    }
    return bar
end

local function PlaceBar(bar, oldPoint, changed)
    local layout, id = YUI.Layout, bar.id
    if not bar.registered then
        if not layout:RegisterFrame(id, bar.spec) then return false end
        bar.registered = true
    elseif changed then
        layout:RefreshFrame(id)
    end
    if not layout:IsPlacementReady(id) and layout:GetPlacementState(id) ~= "fallback" then return false end

    -- 只转换跟随增长方向的锚点，保留玩家手动选择的其他锚点。
    if oldPoint and oldPoint ~= bar.point and layout:HasPlacement(id) then
        local saved = layout:GetPlacement(id)
        if saved.anchor.point == oldPoint then
            local offset = saved.offset
            if Left(oldPoint) ~= Left(bar.point) then
                offset.x = offset.x + (Left(bar.point) and -bar.width or bar.width)
            end
            if Bottom(oldPoint) ~= Bottom(bar.point) then
                offset.y = offset.y + (Bottom(bar.point) and -bar.height or bar.height)
            end
            saved.anchor.point = bar.point
            layout:SetPlacement(id, saved)
        end
    end
    return true
end

function A:PrepareHolder(kind, cfg, reloadPlacement)
    local layout, gui, id = YUI.Layout, YUI.GUI2, self.layoutIds[kind]
    if not (id and gui and gui.CreateFrame and layout and layout.RegisterFrame)
        or Security.InCombatLockdown() then return end
    local point, _, _, width, height = self:GetGeometry(kind, cfg)
    local bar = bars[kind]
    local resized = not bar or bar.width ~= width or bar.height ~= height
    if not bar then
        local holder = gui:CreateFrame(UIParent, { name = holderNames[kind], width = width, height = height, mouse = false })
        if not holder then return end
        bar = NewBar(kind, id, holder)
        bars[kind] = bar
    elseif resized then
        bar.holder:SetSize(width, height)
    end
    -- 新配置自带 YMove 位置，不按上一套配置的增长方向折算。
    local oldPoint = not reloadPlacement and bar.point
    bar.cfg, bar.point, bar.width, bar.height = cfg, point, width, height
    if not PlaceBar(bar, oldPoint, resized or oldPoint ~= point) then return end
    if bar.previewing then ArrangeSamples(bar) end
    if not bar.holder:IsShown() then bar.holder:Show() end
    return bar.holder
end

function A:SetLayoutEnabled(kind, enabled)
    local bar = bars[kind]
    if not enabled then
        if not bar then return true end
        bar.enabled = false
        Preview(bar, false)
        if bar.registered then
            YUI.Layout:UnregisterFrame(bar.id)
            bar.registered = false
        end
        return true
    end
    if not bar or Security.InCombatLockdown() then return false end
    if not bar.registered and not PlaceBar(bar) then return false end
    if not bar.enabled then
        bar.enabled = true
        YUI.Layout:RefreshEditSessionEntry(bar.id)
    end
    return true
end

function A:EditLayout()
    local layout = YUI.Layout
    local bar = bars.buffs and bars.buffs.enabled and bars.buffs or bars.debuffs
    if not (bar and bar.enabled and layout and layout.OpenEditMode)
        or Security.InCombatLockdown() or not layout:OpenEditMode("player-auras") then return false end
    for _, active in pairs(bars) do
        if active.enabled then layout:SetEditMoverVisible(active.id, true) end
    end
    return layout:SelectFrame(bar.id)
end
