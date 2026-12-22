local YUI = _G.YUI
local Native = YUI and YUI.NativeInterface
if not (Native and Native.IS_SUITE and (YUI.IsForever or YUI.IsRetail)) then return end

local A = {
    onRestoreSkin = {},
    layoutIds = { buffs = "yui.native.playerAuras.buffs", debuffs = "yui.native.playerAuras.debuffs" },
}
Native.PlayerAuras = A

local Fonts, Skins = YUI.GUI2.FontStyle, YUI.GUI2.IconSkins
local positions = {
    TOPLEFT = {1, -1}, TOP = {0, -1}, TOPRIGHT = {-1, -3},
    LEFT = {1, 0}, CENTER = {0, 0}, RIGHT = {-1, 0},
    BOTTOMLEFT = {1, 1}, BOTTOM = {0, 1}, BOTTOMRIGHT = {-1, 1},
    BELOW = {1, 2},
}
local function BarDefaults(buff)
    return {
        size = buff and 30 or 36, perRow = buff and 12 or 8, gap = 2, direction = "LEFT_DOWN",
        followTheme = true, skinId = "minimal-rounded",
        skinOptions = { ["minimal-rounded"] = { border = "thin", shadow = true } },
        showTime = true, showCount = true, showSwipe = false,
        timeSize = buff and 12 or 14, timeFormat = buff and "compact" or "smart",
        timePoint = "BELOW", timeX = 0, timeY = 0,
        countSize = 16, countColor = { 1, 234 / 255, 46 / 255, 1 },
        countPoint = "BOTTOMRIGHT", countX = buff and 1 or -1, countY = buff and -1 or 1,
    }
end
local defaults = { buffs = BarDefaults(true), debuffs = BarDefaults(false) }

local function PositionOffset(kind, prefix, point)
    local bar = defaults[kind]
    if point == bar[prefix .. "Point"] then return bar[prefix .. "X"], bar[prefix .. "Y"] end
    return positions[point][1], positions[point][2]
end

local ranges = { size = {20,64}, perRow = {1,20}, gap = {0,16}, timeSize = {8,24}, countSize = {8,24} }
local points = { LEFT_DOWN = "TOPRIGHT", RIGHT_DOWN = "TOPLEFT", LEFT_UP = "BOTTOMRIGHT", RIGHT_UP = "BOTTOMLEFT" }
local kinds = { "buffs", "debuffs" }

local offsetRange = { -64, 64 }
ranges.timeX, ranges.timeY, ranges.countX, ranges.countY = offsetRange, offsetRange, offsetRange, offsetRange
local optionalFonts = {}
local fontValidation = { capabilities = {}, colorModes = { class = true, state = true } }
for _, attr in ipairs({"font", "outline", "shadow", "monochrome", "color"}) do
    fontValidation.capabilities[attr] = true
    local suffix = attr:sub(1, 1):upper() .. attr:sub(2)
    optionalFonts["time" .. suffix], optionalFonts["count" .. suffix] = attr, attr
end

local function ValidFont(attr, value)
    if attr == "font" and (type(value) ~= "string" or #value > 512) then return false end
    if attr == "color" and type(value) == "table" then
        for key in pairs(value) do
            if key ~= "mode" and key ~= "alpha" and key ~= 1 and key ~= 2 and key ~= 3 and key ~= 4 then return false end
            if key ~= "mode" then
                local v = value[key]
                if type(v) ~= "number" or not (v >= 0 and v <= 1) then return false end
            end
        end
    end
    return Fonts.Validate(fontValidation, { [attr] = value }, { [attr] = true })
end

function A:GetThemeSkinId()
    return YUI.GUI2.roundedEnabled and "minimal-rounded" or "minimal-square"
end

local function Valid(key, value)
    local range = ranges[key]
    if range then
        return type(value) == "number" and value >= range[1] and value <= range[2] and value == math.floor(value)
    elseif key == "timeFormat" then
        return value == "compact" or value == "smart" or value == "clock" or value == "native"
    elseif key == "timePoint" or key == "countPoint" then
        return positions[value] ~= nil
    elseif key == "skinId" then
        return type(value) == "string" and Skins.definitions[value] ~= nil
    elseif key == "direction" then
        return points[value] ~= nil
    end
    return (key == "showTime" or key == "showCount" or key == "showSwipe" or key == "followTheme")
        and type(value) == "boolean"
end

-- 只在载入配置与导入时检查嵌套外观，界面上的写入另由两个标准组件校验。
local initialized = setmetatable({}, { __mode = "k" })
local function NormalizeAppearance(bar, base, strict)
    if not strict and initialized[bar] then return true end
    for key, value in pairs(bar) do
        local attr = optionalFonts[key]
        if attr then
            if not ValidFont(attr, value) then
                if strict then return false end
                bar[key] = nil
            end
        elseif strict and base[key] == nil then
            return false
        end
    end
    local options = bar.skinOptions
    if options ~= nil then
        options = Skins:NormalizeOptions(options)
        if not options and strict then return false end
    end
    bar.skinOptions = options or {}
    -- 旧版本没有记录是否手选过默认圆角方形，其他明确选择的形状保持固定。
    if bar.followTheme == nil or (not strict and type(bar.followTheme) ~= "boolean") then
        bar.followTheme = bar.skinId == nil or bar.skinId == base.skinId
    end
    if bar.followTheme == true and bar.skinId and bar.skinId ~= "minimal-square" and bar.skinId ~= "minimal-rounded" then
        if strict then return false end
        bar.followTheme = false
    end
    -- 旧版缺省层数颜色为模块白色，缺省计时格式为紧凑，导入时同样保留。
    if bar.countSize and bar.countColor == nil then bar.countColor = { mode = "state" } end
    if bar.timeFormat == nil then bar.timeFormat = "compact" end
    -- 旧版的时间在下方，层数在右下角。仅对新建和重置的栏使用新预设。
    if bar.timeSize and bar.timePoint == nil then
        bar.timePoint, bar.timeX, bar.timeY = "BELOW", 0, -1
    end
    if bar.countSize and bar.countPoint == nil then
        bar.countPoint, bar.countX, bar.countY = "BOTTOMRIGHT", -1, 1
    end
    initialized[bar] = true
    return true
end

local function Normalize(config, strict)
    if type(config) ~= "table" then
        if strict then return end
        config = {}
    end
    if strict then
        for key in pairs(config) do
            if key ~= "enabled" and not A.layoutIds[key] then return end
        end
        if type(config.enabled) ~= "boolean" then return end
    end
    config.enabled = config.enabled == true
    for _, kind in ipairs(kinds) do
        local bar, base = config[kind], defaults[kind]
        if type(bar) ~= "table" or not next(bar) then
            if strict then return end
            bar = Fonts.Copy(base)
            config[kind] = bar
        end
        if not NormalizeAppearance(bar, base, strict) then return end
        for key, value in pairs(base) do
            if type(value) ~= "table" and not Valid(key, bar[key]) then
                if strict then return end
                bar[key] = value
            end
        end
    end
    return config
end

-- 单独保存，避免旧版暴雪界面迁移提前清除新字段。
function A:GetConfig()
    local profile = YUI.DB:GetProfile(Native.PRODUCT_ID)
    if not profile then return Normalize() end
    profile.Components = profile.Components or {}
    local store = profile.Components
    store.PlayerAuras_Config = Normalize(store.PlayerAuras_Config)
    return store.PlayerAuras_Config
end

function A:SetOption(kind, key, value)
    local config = self:GetConfig()
    if kind == nil and key == "enabled" and type(value) == "boolean" then
        config.enabled = value
    elseif self.layoutIds[kind] and Valid(key, value) then
        local bar = config[kind]
        if key == "followTheme" then return false end
        if bar[key] == value and not (key == "skinId" and bar.followTheme) then return true end
        if key == "skinId" then bar.followTheme = false end
        if key == "timePoint" or key == "countPoint" then
            local prefix = key == "timePoint" and "time" or "count"
            bar[prefix .. "X"], bar[prefix .. "Y"] = PositionOffset(kind, prefix, value)
        end
        bar[key] = value
    else
        return false
    end
    self:Refresh("option")
    return true
end

function A:SetSkin(kind, patch)
    if not self.layoutIds[kind] or type(patch) ~= "table" or not Valid("skinId", patch.skinId) then return false end
    local options = Skins:NormalizeOptions(patch.skinOptions)
    if not options then return false end
    local bar = self:GetConfig()[kind]
    local previousId = bar.followTheme and self:GetThemeSkinId() or bar.skinId
    if previousId ~= patch.skinId then
        -- 同系形状切换会带入配方默认值，保留尚未手动覆盖的类型色。
        local previous = bar.skinOptions[bar.skinId]
        local nextSkin = options[patch.skinId]
        if nextSkin then
            if not (previous and previous.borderColor) then nextSkin.borderColor = nil end
            if not (previous and previous.border) then nextSkin.border = nil end
        end
    end
    bar.followTheme = patch.followTheme == true and patch.skinId == self:GetThemeSkinId()
    bar.skinId, bar.skinOptions = patch.skinId, options
    self:Refresh("skin")
    return true
end

function A:ResetOptions(kind)
    if not self.layoutIds[kind] then return false end
    self:GetConfig()[kind] = Fonts.Copy(defaults[kind])
    self:Refresh("reset")
    return true
end

function A:GetGeometry(kind, cfg)
    local timeHeight = cfg.showTime and cfg.timePoint == "BELOW" and cfg.timeSize + 2 + math.max(1, -cfg.timeY) or 0
    if cfg.showCount and cfg.countPoint == "BELOW" then
        timeHeight = math.max(timeHeight, cfg.countSize + 2 + math.max(1, -cfg.countY))
    end
    local rows = math.ceil((kind == "buffs" and 32 or 22) / cfg.perRow)
    local width = cfg.perRow * (cfg.size + cfg.gap) - cfg.gap
    return points[cfg.direction], cfg.gap, timeHeight, width, rows * (cfg.size + cfg.gap + timeHeight) - cfg.gap, rows
end

local Security = YUI.API.Security
local Unit = YUI.API.Unit
local Event = YUI.Event
local bars = { buffs = { kind = "buffs" }, debuffs = { kind = "debuffs" } }
local stats = { created = 0, layouts = 0, failures = 0, switches = 0 }
local status, pending, listening = "off", false, false
local watcher, recovery = {}, {}
local hooks = setmetatable({}, { __mode = "k" })

local function SetStatus(value)
    if value == status then return end
    status = value
    if A.onStatusChanged then pcall(A.onStatusChanged) end
end

function A:GetStatus() return status end
function A:Owns(kind) return bars[kind] and bars[kind].active == true end
function A:GetStats()
    return { status = status, pending = pending, listening = listening,
        created = stats.created, layouts = stats.layouts, failures = stats.failures, switches = stats.switches }
end

local function Fail(reason)
    stats.failures = stats.failures + 1
    if YUI.Debug then YUI:Debug("PlayerAuras", Security.SafeString(reason) or "unavailable") end
end

-- 原框依然负责系统事件和致命警告，不改原有脚本与点击处理。
local function OnOriginalShow(frame)
    local entry = hooks[frame]
    if entry and entry.claimed then
        entry.shown = true
        frame:Hide()
    end
end

local function Usable(frame)
    if not Unit.CanAccessAuraRegion(frame) then return false end
    if frame.IsForbidden and Security.SafeBoolean(frame:IsForbidden()) ~= false then return false end
    if frame.IsProtected and Security.SafeBoolean(frame:IsProtected()) ~= false then return false end
    return true
end

local function WatchOriginal(bar, frame)
    assert(Usable(frame), "player aura frame unavailable")
    local entry = hooks[frame]
    if not entry then
        entry = {}
        frame:HookScript("OnShow", OnOriginalShow)
        hooks[frame] = entry
    end
    bar.targets[#bar.targets + 1] = frame
end

local function PrepareOriginal(bar, frame)
    if frame and bar.original == frame then return end
    assert(not bar.active and Usable(frame) and Usable(frame.AuraContainer), "missing aura region")
    bar.targets = {}
    if bar.kind == "buffs" then
        WatchOriginal(bar, frame)
    else
        WatchOriginal(bar, frame.AuraContainer)
        for _, anchor in ipairs(frame.PrivateAuraAnchors or {}) do WatchOriginal(bar, anchor) end
    end
    bar.original = frame
end

local function RestoreDisplay(bar)
    local wasActive = bar.active
    bar.active = false
    if bar.holder then bar.holder:Hide() end
    for _, frame in ipairs(bar.targets or {}) do
        local entry = hooks[frame]
        if entry.claimed then
            entry.claimed = nil
            if entry.shown then frame:Show() end
        end
    end
    local refresh = A.onRestoreSkin[bar.kind]
    if wasActive and refresh then pcall(refresh, bar.original) end
end

local function Release(bar)
    if bar.recoveryTimer then bar.recoveryTimer:Cancel(); bar.recoveryTimer = nil end
    RestoreDisplay(bar)
    if bar.container then pcall(bar.container.SetEnabled, bar.container, false) end
    if bar.registered then
        bar.registered = nil
        A:SetLayoutEnabled(bar.kind, false)
    end
    bar.preview = nil
end

local function Claim(bar)
    if bar.active then return end
    bar.container:SetEnabled(true)
    assert(not bar.broken, "player aura activation failed")
    bar.container:SetShown(not bar.preview)
    bar.holder:Show()
    assert(A:SetLayoutEnabled(bar.kind, true), "player aura layout registration failed")
    for _, frame in ipairs(bar.targets) do
        local entry = hooks[frame]
        entry.shown = frame:IsShown()
        entry.claimed = true
        frame:Hide()
    end
    bar.active = true
    stats.switches = stats.switches + 1
end

function A:SetPreviewing(kind, preview)
    local bar = bars[kind]
    bar.preview = preview == true
    if bar.container then bar.container:SetShown(not bar.preview) end
end

local function InitButton(bar, button, enchant)
    local cancel = bar.kind == "buffs"
    button:SetMouseMotionEnabled(true)
    button:SetMouseClickEnabled(cancel)
    button:SetTooltipAnchorPoint("ANCHOR_BOTTOMLEFT", -4, -4)
    button:SetHideTooltipInCombat(false)
    button:SetCancelAuraButtons(cancel and "RightButtonUp" or nil)
    assert(A:StyleButton(button, bar.kind, bar.cfg, enchant), "missing player aura bindings")
    bar.buttons[button] = enchant
    stats.created = stats.created + 1
end

-- 原生分配器隔离初始化回调的异常，必须显式确认初始化结果。
local function TryInit(bar, button, enchant)
    if bar.broken then return end
    local ok, err = pcall(InitButton, bar, button, enchant)
    if ok then return end
    bar.broken = true
    if bar.active then
        Fail(err)
        -- 退出原生分配回调后再停止容器，避免重入正在分配的按钮池。
        bar.recoveryTimer = C_Timer.NewTimer(0, function()
            bar.recoveryTimer = nil
            if Security.InCombatLockdown() then RestoreDisplay(bar) end
            A:Refresh("button-failed")
        end)
    end
end

local function CreateContainer(bar)
    local c = CreateFrame("AuraContainer", nil, bar.holder, "CustomAuraContainerTemplate")
    bar.container = c
    c:SetEnabled(false)
    c:SetSize(1, 1)
    bar.buttons = {}
    local helpful = bar.kind == "buffs"
    c:AddAuraGroup("player", helpful and "HELPFUL" or "HARMFUL", {
        initializeFrame = function(button) TryInit(bar, button, false) end,
        layout = { elementWidth = 32, elementHeight = 32 },
    })
    assert(not bar.broken and next(bar.buttons), "player aura button creation failed")
    if helpful then
        local slots = AuraContainerItemEnchantmentSlot
        local options = {
            hidePermanent = true,
            initializeFrame = function(button) TryInit(bar, button, true) end,
        }
        c:AddItemEnchantment(slots.MainHand, options)
        c:AddItemEnchantment(slots.OffHand, options)
        if slots.Ranged then c:AddItemEnchantment(slots.Ranged, options) end
    end
    assert(not bar.broken, "player enchant creation failed")
    bar.built = true
end

local function Configure(bar, config, original, force)
    assert(not bar.broken, "player aura binding failed")
    PrepareOriginal(bar, original)
    local cfg = config[bar.kind]
    -- 切换配置可能延至脱战或原生栏让出后才生效。单栏重置只替换子表。
    local reloadPlacement = force or bar.placementOwner ~= config
    local skin = cfg.followTheme and A.appliedThemeSkin or cfg.skinId
    local changed = bar.appliedSkin ~= skin or not Fonts.Equal(bar.cfg, cfg)
    if not changed and not reloadPlacement and bar.built and bar.active then return end
    bar.registered = true
    local holder = assert(A:PrepareHolder(bar.kind, cfg, reloadPlacement), "player aura layout unavailable")
    bar.placementOwner = config
    bar.holder = holder
    if not changed and bar.built then return end
    local previous = bar.cfg
    -- 齿轮提交总是替换整份已校验的参数。只调文字时复用旧配方和颜色。
    local snapshot = {}
    for key, value in pairs(cfg) do
        if type(value) == "table" and key ~= "skinOptions" then
            snapshot[key] = previous and Fonts.Equal(previous[key], value) and previous[key] or Fonts.Copy(value)
        else
            snapshot[key] = value
        end
    end
    bar.cfg, bar.appliedSkin = snapshot, skin
    if not bar.built then
        assert(not bar.container, "incomplete player aura container")
        CreateContainer(bar)
    else
        for button, enchant in pairs(bar.buttons) do
            assert(Unit.CanAccessAuraRegion(button), "player aura button inaccessible")
            assert(A:RestyleButton(button, bar.kind, bar.cfg, enchant) ~= false, "player aura style unavailable")
        end
    end
    -- 只改画面时不触碰原生容器的锚点和排列。
    if bar.laidOut and previous and previous.size == cfg.size and previous.perRow == cfg.perRow
        and previous.gap == cfg.gap and previous.direction == cfg.direction then
        local _, _, oldHeight = A:GetGeometry(bar.kind, previous)
        local _, _, newHeight = A:GetGeometry(bar.kind, cfg)
        if oldHeight == newHeight then return end
    end
    local c = bar.container
    local point, gap, timeHeight, width = A:GetGeometry(bar.kind, cfg)
    local scale = cfg.size / 32
    c:SetScale(scale)
    c:ClearAllPoints()
    local up = point == "BOTTOMLEFT" or point == "BOTTOMRIGHT"
    local left = point == "BOTTOMLEFT" or point == "TOPLEFT"
    c:SetPoint(point, holder, point, 0, up and timeHeight / scale or 0)
    c:SetFlowLayoutAnchorPoint(point)
    c:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    c:SetFlowLayoutGrowthDirection(left and AnchorUtil.FlowDirection.Right or AnchorUtil.FlowDirection.Left,
        up and AnchorUtil.FlowDirection.Up or AnchorUtil.FlowDirection.Down)
    c:SetFlowLayoutMaximumLineSize(width / scale + 0.001)
    local layout = {
        elementWidth = 32, elementHeight = 32, elementSpacing = gap / scale,
        lineSpacing = (gap + timeHeight) / scale, groupSpacing = gap / scale,
        groupLineSpacing = (gap + timeHeight) / scale,
    }
    c:SetAuraGroupLayout("player", layout)
    if bar.kind == "buffs" then c:SetItemEnchantmentLayout(layout) end
    bar.laidOut = true
    stats.layouts = stats.layouts + 1
end

-- 容器每个装备位只有一个格子。双效果或数据不一致时，整条增益交还系统。
local weapon = { imbue = {}, temporary = {} }
local function NeedsOriginalEnchants()
    local item = YUI.API.Item
    if not (item and item.ReadWeaponEnchants and C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo) then
        return YUI.IsForever == true
    end
    for slot = 16, 17 do
        local data, supported = item.ReadWeaponEnchants(slot, weapon)
        if not supported then return YUI.IsForever == true end
        if not data then return true end
        local first, second = data.imbue, data.temporary
        if first.hasEnchant == nil or second.hasEnchant == nil or (first.hasEnchant and second.hasEnchant) then
            return true
        end
        local active = first.hasEnchant and first or second.hasEnchant and second
        if active then
            local visible = C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot)
            if Security.IsSecretValue(visible) or not visible or not Security.CanAccessTable(visible) or not active.enchantID
                or Security.SafeNumber(visible.enchantID) ~= active.enchantID
                or Security.SafeBoolean(visible.hasExpirationTime) ~= true then return true end
        end
    end
    return false
end

local function CheckEnchants()
    local ok, native = pcall(NeedsOriginalEnchants)
    return not ok or native
end

local function CurrentUnit()
    if UnitHasVehiclePlayerFrameUI then
        return Security.SafeBoolean(UnitHasVehiclePlayerFrameUI("player")) and "vehicle" or "player"
    end
    return PlayerFrame and Security.SafeString(PlayerFrame.unit) == "vehicle" and "vehicle" or "player"
end

local function ApplyUnit(bar, unit)
    if bar.unit ~= unit then
        bar.container:SetUnit(unit)
        bar.unit = unit
    end
end

local function Occupied(bar, frame)
    if bar.active or not frame or not frame.AuraContainer then return false end
    if not Usable(frame) or not Usable(frame.AuraContainer) then return true end
    return not frame:IsShown() or not frame.AuraContainer:IsShown() or Security.SafeNumber(frame:GetAlpha()) == 0
end

local function ReconcileBar(bar, cfg, original, unit, force)
    if Occupied(bar, original) then return "conflict" end
    Configure(bar, cfg, original, force)
    ApplyUnit(bar, unit)
    Claim(bar)
    return "active"
end

local function TryBar(bar, cfg, original, unit, force)
    local ok, result = pcall(ReconcileBar, bar, cfg, original, unit, force)
    if ok then return result end
    bar.cfg = nil
    Fail(result)
    Release(bar)
    return "failed"
end

local function AfterCombat()
    A:Refresh("regen")
end

local function Defer()
    if not pending then
        pending = true
        Event:On("PLAYER_REGEN_ENABLED", AfterCombat, recovery, { moduleId = Native.MODULE_ID })
    end
    SetStatus("combat")
end

local function OnEquipment()
    if not listening then return end
    local native = CheckEnchants()
    if native == bars.buffs.nativeEnchants then return end
    if Security.InCombatLockdown() then
        -- 已接管的原增益宿主不受保护。优先保证刚获得的第二项不会丢失。
        if native and bars.buffs.active and Usable(bars.buffs.original) then
            RestoreDisplay(bars.buffs)
        end
        Defer()
        return
    end
    A:Refresh("equipment")
end

local function OnUnit()
    if not listening then return end
    local unit = CurrentUnit()
    for _, bar in pairs(bars) do
        if bar.active then
            local ok, reason = pcall(ApplyUnit, bar, unit)
            if not ok then
                Fail(reason)
                if Security.InCombatLockdown() then Defer() else A:Refresh("vehicle") end
                return
            end
        end
    end
end

local function OnWorld()
    A:Refresh("world")
end

-- 整个组件只注册一次。配色变化、固定皮肤及未接管的栏无需重绘。
function A:RefreshTheme()
    if not listening then return end
    local skin = self:GetThemeSkinId()
    for _, bar in pairs(bars) do
        if bar.active and bar.cfg and bar.cfg.followTheme and bar.appliedSkin ~= skin then
            self:Refresh("theme")
            return
        end
    end
end

local function Watch(enable)
    if enable == listening then return end
    listening = enable
    if not enable then
        Event:OffOwner(watcher)
        return
    end
    if not A.gui2ThemeRegistered then YUI.GUI2:RegisterThemeObject(A) end
    local options = { moduleId = Native.MODULE_ID, traceName = "NativeInterface:player-auras" }
    Event:On("PLAYER_ENTERING_WORLD", OnWorld, watcher, options)
    Event:On("WEAPON_SLOT_CHANGED", OnEquipment, watcher, options)
    Event:On("WEAPON_ENCHANT_CHANGED", OnEquipment, watcher, options)
    local unitOptions = { moduleId = Native.MODULE_ID, unit = "player" }
    Event:On("UNIT_ENTERED_VEHICLE", OnUnit, watcher, unitOptions)
    Event:On("UNIT_EXITED_VEHICLE", OnUnit, watcher, unitOptions)
end

local function Stop()
    Watch(false)
    for _, bar in pairs(bars) do
        if bar.registered or bar.active then Release(bar) end
    end
end

local function Ready()
    local system = YUI.API.System
    if system and system.IsAddOnLoadedSafe and not system.IsAddOnLoadedSafe("Blizzard_AuraContainer") then
        system.LoadAddOn("Blizzard_AuraContainer")
    end
    return Unit.EnsureFilteredAuraDisplay()
end

function A:Refresh(reason)
    local cfg = Native.runtimeEnabled and self:GetConfig()
    local enabled = cfg and cfg.enabled
    if not enabled and not listening and not pending then SetStatus("off") return end
    if Security.InCombatLockdown() then Defer() return end
    if pending then
        pending = false
        Event:OffOwner(recovery)
    end
    if not enabled then
        Stop()
        SetStatus("off")
        return
    end
    local ok, ready = pcall(Ready)
    if not ok or not ready then
        Stop()
        Fail(ready)
        SetStatus("failed")
        return
    end
    local force = reason == "profile-changed" or reason == "config-transfer"
    -- 战斗中追加的原生按钮也沿用上次实际应用的主题，避免同栏混用两种轮廓。
    self.appliedThemeSkin = self:GetThemeSkinId()
    local unit = CurrentUnit()
    local buffs, debuffs = bars.buffs, bars.debuffs
    buffs.nativeEnchants = CheckEnchants()
    local b
    if buffs.nativeEnchants then
        if buffs.active or buffs.registered then Release(buffs) end
        b = "enchants"
    else
        b = TryBar(buffs, cfg, BuffFrame, unit, force)
    end
    local d = TryBar(debuffs, cfg, DebuffFrame, unit, force)
    if b == d then SetStatus(b)
    elseif b == "enchants" and d == "active" then SetStatus("enchants")
    elseif b == "active" or d == "active" then SetStatus("partial")
    elseif b == "conflict" or d == "conflict" then SetStatus("conflict")
    else SetStatus("failed") end
    Watch(buffs.active or debuffs.active or buffs.nativeEnchants)
end

local function FontTarget(kind, prefix)
    local x, y, point = prefix .. "X", prefix .. "Y", prefix .. "Point"
    return Fonts.FullConfig({
        id = prefix, label = function() return Native:GetLocaleText("player_auras." .. prefix .. "_font") end,
        fields = { size = prefix .. "Size" }, defaults = defaults[kind], minSize = 8, maxSize = 24,
        position = function(db, current)
            local function Apply(patch)
                if not current() then return false end
                for axis, value in pairs(patch) do
                    if (axis ~= "x" and axis ~= "y") or not Valid(x, value) then return false end
                end
                db[x], db[y] = patch.x or db[x], patch.y or db[y]
                A:Refresh("text-offset")
                return true
            end
            return {
                x = {min = offsetRange[1], max = offsetRange[2]}, y = {min = offsetRange[1], max = offsetRange[2]},
                read = function() return { x = db[x], y = db[y] } end,
                apply = Apply,
                reset = function()
                    local dx, dy = PositionOffset(kind, prefix, db[point])
                    return Apply({ x = dx, y = dy })
                end,
            }
        end,
    }, prefix, { outline = "OUTLINE", shadow = true })
end

A.textTargets = {}
for _, key in ipairs(kinds) do
    local kind = key
    local targets = { time = FontTarget(kind, "time"), count = FontTarget(kind, "count") }
    A.textTargets[kind] = targets
    Fonts:RegisterConfig("player_auras_" .. kind, {
        label = function() return Native:GetLocaleText("player_auras." .. kind) end,
        get = function()
            local cfg, profile = Fonts.ComponentConfig(Native.PRODUCT_ID, "PlayerAuras_Config")
            return cfg and cfg[kind], profile
        end,
        refresh = function() A:Refresh("font") end,
        targets = { targets.time, targets.count },
    })
end

local transfer = YUI.Settings and YUI.Settings.ConfigTransfer
if transfer and transfer.RegisterModule then
    local path = "Components.PlayerAuras_Config"
    local layouts = { A.layoutIds.buffs, A.layoutIds.debuffs }
    local function Validate(payload)
        if type(payload) ~= "table" or type(payload.data) ~= "table" or type(payload.present) ~= "table"
            or type(payload.layouts) ~= "table" or type(payload.layoutPresent) ~= "table"
            or payload.configSets ~= nil then return nil, "invalid_module_payload" end
        if type(payload.present[path]) ~= "boolean" then return nil, "unexpected_data_path" end
        for key in pairs(payload.present) do if key ~= path then return nil, "unexpected_data_path" end end
        for key in pairs(payload.data) do
            if key ~= path or not payload.present[path] then return nil, "unexpected_data_path" end
        end
        if payload.present[path] and not Normalize(payload.data[path], true) then return nil, "invalid_data_field" end
        for _, id in ipairs(layouts) do
            if type(payload.layoutPresent[id]) ~= "boolean" then return nil, "unexpected_layout" end
        end
        for id in pairs(payload.layoutPresent) do
            if id ~= layouts[1] and id ~= layouts[2] then return nil, "unexpected_layout" end
        end
        for id in pairs(payload.layouts) do
            if not payload.layoutPresent[id] then return nil, "unexpected_layout" end
        end
        return payload
    end
    transfer:RegisterModule({
        id = "core.player_auras", kind = "core", productId = Native.PRODUCT_ID, schemaVersion = 1,
        label = Native:GetLocaleText("player_auras.title"),
        clients = { retail = YUI.IsRetail == true, forever = YUI.IsForever == true },
        dataPaths = { path }, layoutIds = layouts, normalize = Validate,
        refresh = function() A:Refresh("config-transfer") return true end,
    })
end
