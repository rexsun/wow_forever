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
local defaultBorder = "medium"
local oldSkinOptions = { ["minimal-rounded"] = { border = "thin", shadow = true } }

local function EnsureBorder(options, id)
    local skin = options[id]
    if not skin then skin = {}; options[id] = skin end
    if skin.border == nil then skin.border = defaultBorder end
end

local function BarDefaults(buff)
    return {
        size = buff and 30 or 36, perRow = buff and 12 or 8, gap = 2, direction = "LEFT_DOWN",
        followTheme = true, skinId = "minimal-rounded",
        skinOptions = { ["minimal-rounded"] = { border = defaultBorder, shadow = true } },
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
local function NormalizeAppearance(bar, base, strict, migrateBorder)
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
    -- 旧版把细边框写进了默认配置。仅一次升级完整匹配的跟随主题配方，保留其他手选值。
    local id = Valid("skinId", bar.skinId) and bar.skinId or base.skinId
    if migrateBorder and bar.followTheme and id == base.skinId and Fonts.Equal(bar.skinOptions, oldSkinOptions) then
        bar.skinOptions[id].border = defaultBorder
    end
    EnsureBorder(bar.skinOptions, id)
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
            if key ~= "enabled" and key ~= "_migrationVersion" and not A.layoutIds[key] then return end
        end
        if type(config.enabled) ~= "boolean" then return end
        if config._migrationVersion ~= nil and config._migrationVersion ~= 1 then return end
    end
    config.enabled = config.enabled == true
    for _, kind in ipairs(kinds) do
        local bar, base = config[kind], defaults[kind]
        if type(bar) ~= "table" or not next(bar) then
            if strict then return end
            bar = Fonts.Copy(base)
            config[kind] = bar
        end
        if not NormalizeAppearance(bar, base, strict, config._migrationVersion == nil) then return end
        for key, value in pairs(base) do
            if type(value) ~= "table" and not Valid(key, bar[key]) then
                if strict then return end
                bar[key] = value
            end
        end
    end
    if config._migrationVersion == nil then config._migrationVersion = 1 end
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
        if key == "skinId" then
            bar.followTheme = false
            EnsureBorder(bar.skinOptions, value)
        end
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
        if nextSkin and not (previous and previous.borderColor) then nextSkin.borderColor = nil end
    end
    -- 皮肤齿轮的“恢复默认”会清空参数，避免回落到公共皮肤的细边框。
    EnsureBorder(options, patch.skinId)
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
local weapons = {
    [16] = { imbue = {}, temporary = {} },
    [17] = { imbue = {}, temporary = {} },
}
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

-- 只借用暴雪已有的武器按钮。保存几何与原画透明度，不写入按钮数据、脚本或安全属性。
local weaponParts = { "Icon", "TempEnchantBorder", "Duration", "Count" }
local function SaveWeaponGeometry(cell, button)
    assert(button:GetNumPoints() == 1, "unexpected weapon anchors")
    local point, relative, relativePoint, x, y = button:GetPoint(1)
    cell.point, cell.relative, cell.relativePoint = point, relative, relativePoint
    cell.x, cell.y = x, y
    cell.width, cell.height = button:GetSize()
    cell.scale = button:GetScale()
end

local function RestoreWeapon(cell)
    local button = cell.weaponButton
    A:HideWeaponEffect(cell)
    assert(Usable(button), "cannot restore restricted weapon button")
    button:ClearAllPoints()
    button:SetParent(cell.parent)
    button:SetScale(cell.scale)
    button:SetSize(cell.width, cell.height)
    button:SetPoint(cell.point, cell.relative, cell.relativePoint, cell.x, cell.y)
    button:SetAlpha(cell.alpha)
    for part, alpha in pairs(cell.art) do
        part:SetAlpha(alpha)
        cell.art[part] = nil
    end
    cell.parent, cell.layout = nil, nil
end

local function ReleaseWeapons(bar, keep, releasing)
    if not bar.weaponCells then return end
    local failed
    for index = #bar.weaponCells, keep + 1, -1 do
        local cell = bar.weaponCells[index]
        if cell.parent then
            local ok, err = pcall(RestoreWeapon, cell)
            if not ok then failed = err end
        end
    end
    bar.weaponCount = keep
    -- 原按钮一旦受限，必须连同持有它的外框一起隐藏，防止留下透明点击区。
    bar.restorePending = failed ~= nil
    if failed then
        if not releasing then error(failed) end
        Fail(failed)
    end
end

local function AttachWeapon(bar, button, index)
    local cell = bar.weaponCells[index]
    if not cell or cell.weaponButton ~= button then
        if cell and cell.parent then RestoreWeapon(cell) end
        cell = A:CreateWeaponEffect(button)
        cell.art = {}
        bar.weaponCells[index] = cell
        stats.created = stats.created + 1
    end
    if not cell.parent then
        assert(button:GetParent() == bar.original.AuraContainer, "weapon button is in use")
        SaveWeaponGeometry(cell, button)
        cell.alpha = button:GetAlpha()
        cell.parent = button:GetParent()
        for _, key in ipairs(weaponParts) do
            local part = button[key]
            cell.art[part] = part:GetAlpha()
            part:SetAlpha(0)
        end
        -- 原生界面先前可能已经启用本组件的换肤包装。
        local wrapper = button.SkinnedIcon and button.SkinnedIcon:GetParent()
        if wrapper and wrapper ~= button and wrapper:GetParent() == button then
            cell.art[wrapper] = wrapper:GetAlpha()
            wrapper:SetAlpha(0)
        end
        button:SetParent(bar.weaponRoot)
        button:SetAlpha(1)
    end
    return cell
end

local function RestoreDisplay(bar)
    local wasActive = bar.active
    bar.active = false
    if bar.holder then bar.holder:Hide() end
    ReleaseWeapons(bar, 0, true)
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
    if bar.weaponRoot then bar.weaponRoot:SetShown(not bar.preview) end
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
    if bar.weaponRoot then bar.weaponRoot:SetShown(not bar.preview) end
end

local function InitButton(bar, button, enchant)
    if YUI.IsForever and enchant then
        -- 该占位按钮只按栏位取消，绝不允许它接收悬停或右键，也不在它上面绘制。
        button:SetSize(32, 32)
        button:SetMouseMotionEnabled(false)
        button:SetMouseClickEnabled(false)
        button:SetCancelAuraButtons(nil)
        return
    end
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
    if bar.kind == "buffs" and YUI.IsForever then
        if not bar.weaponRoot then
            bar.weaponCells = {}
            bar.weaponRoot = YUI.GUI2:CreateFrame(holder, { width = 1, height = 1, mouse = false })
        end
        bar.weaponRoot:SetScale(scale)
        bar.weaponRoot:ClearAllPoints()
        bar.weaponRoot:SetPoint(point, holder, point, 0, up and timeHeight / scale or 0)
        layout.groupSpacing = 0
        bar.baseLayout, bar.extraCount = layout, nil
    else
        c:SetAuraGroupLayout("player", layout)
    end
    if bar.kind == "buffs" then c:SetItemEnchantmentLayout(layout) end
    bar.laidOut = true
    stats.layouts = stats.layouts + 1
end

local function HasNativeWeaponEffect(slot)
    local visible = C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot)
    if Security.IsSecretValue(visible) then return nil end
    if not visible then return false end
    if not Security.CanAccessTable(visible) then return nil end
    return Security.SafeBoolean(visible.hasExpirationTime)
end

-- 同一个原生按钮同时提供显示数据和交互。收起或换装时队列和已分配的按钮可能不同。
local function MatchesWeaponButton(button, info)
    return Usable(button) and not Security.IsSecretValue(info) and type(info) == "table"
        and Security.CanAccessTable(info) and Security.SafeString(info.auraType) == "TempEnchant"
        and Security.SafeString(button.auraType) == "TempEnchant"
        and not Security.IsSecretValue(button.buttonInfo) and button.buttonInfo == info
        and not Security.IsSecretValue(info.OnCancel) and type(info.OnCancel) == "function"
        and not Security.IsSecretValue(button.isExample) and not button.isExample
        and Security.SafeBoolean(button:IsShown()) == true
end

local function ReadWeaponButtons(count)
    local frame = BuffFrame
    local frames, list = frame and frame.auraFrames, frame and frame.auraInfo
    if not frames or not list or not frame.UpdateAuraButtons or not frame.UpdateGridLayout or not hooksecurefunc then
        return false
    end
    local following = list[count + 1]
    if Security.IsSecretValue(following) or (following and Security.CanAccessTable(following)
        and Security.SafeString(following.auraType) == "TempEnchant") then return false end
    local main, off, ranged = 0, 0, 0
    for i = 1, count do
        local button, info = frames[i], list[i]
        if not MatchesWeaponButton(button, info) then return false end
        local slot = Security.SafeNumber(info.ID)
        if slot == 16 then main = main + 1
        elseif slot == 17 then off = off + 1
        elseif slot == 18 then ranged = ranged + 1
        else return false end
        local icon = Security.SafeNumber(info.texture) or Security.SafeString(info.texture)
        local expires = Security.SafeNumber(info.expirationTime)
        if not icon or icon == 0 or not expires then return false end
        local row = weapons[i]
        if not row then row = {}; weapons[i] = row end
        row.button, row.slot, row.icon = button, slot, icon
        row.charges, row.expires = Security.SafeNumber(info.count) or 0, expires
    end
    return main == weapons[16].count and off == weapons[17].count and ranged == weapons.ranged
end

-- 自定义容器的武器槽只用于排版。校验原生按钮数量，避免收起、换装或读取受限时交叉覆盖。
local function NeedsOriginalEnchants()
    local item = YUI.API.Item
    if not (item and item.ReadWeaponEnchants and C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo) then
        return YUI.IsForever == true
    end
    local nativeCount, extraCount = 0, 0
    for slot = 16, 17 do
        local weapon = weapons[slot]
        weapon.count = 0
        local data, supported = item.ReadWeaponEnchants(slot, weapon)
        if not supported then return YUI.IsForever == true end
        if not data then return true end
        local first, second = data.imbue, data.temporary
        if first.hasEnchant == nil or second.hasEnchant == nil then return true end
        local active = first.hasEnchant and first or second.hasEnchant and second
        if active then
            local visible = C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot)
            if Security.IsSecretValue(visible) or not visible or not Security.CanAccessTable(visible)
                or Security.SafeBoolean(visible.hasExpirationTime) ~= true then return true end
            local id = Security.SafeNumber(visible.enchantID)
            if not id then return true end
            nativeCount = nativeCount + 1
            weapon.count = 1
            if first.hasEnchant and second.hasEnchant then
                if not YUI.IsForever or not first.enchantID or not second.enchantID
                    or (id ~= first.enchantID and id ~= second.enchantID) then return true end
                weapon.count = 2
                extraCount = extraCount + 1
            elseif id ~= active.enchantID then
                return true
            end
        end
    end
    if YUI.IsForever then
        if nativeCount == 1 and HasNativeWeaponEffect(weapons[16].count == 0 and 16 or 17) ~= false then return true end
        local ranged = AuraContainerItemEnchantmentSlot.Ranged ~= nil and HasNativeWeaponEffect(INVSLOT_RANGED or 18)
        if ranged == nil then return true end
        weapons.ranged = ranged and 1 or 0
        nativeCount = nativeCount + weapons.ranged
        if nativeCount > 0 and not ReadWeaponButtons(nativeCount + extraCount) then
            -- 装备事件可能先于原生按钮更新。仅在下一次原生分配完成后再核对一次。
            bars.buffs.retryWeapons = true
            return true
        end
    end
    weapons.nativeCount, weapons.extraCount = nativeCount, extraCount
    return false
end

local function CheckEnchants()
    bars.buffs.retryWeapons = nil
    local ok, native = pcall(NeedsOriginalEnchants)
    return not ok or native
end

local function PlaceWeapon(bar, cell, index)
    local cfg, layout = bar.cfg, bar.baseLayout
    local point, button = points[cfg.direction], cell.weaponButton
    local step, row = 32 + layout.elementSpacing, 32 + layout.lineSpacing
    local dx = (point == "TOPLEFT" or point == "BOTTOMLEFT") and step or -step
    local dy = (point == "BOTTOMLEFT" or point == "BOTTOMRIGHT") and row or -row
    button:ClearAllPoints()
    button:SetScale(1)
    button:SetSize(32, 32)
    button:SetPoint(point, bar.weaponRoot, point, ((index - 1) % cfg.perRow) * dx, math.floor((index - 1) / cfg.perRow) * dy)
    cell.layout = layout
end

-- 每个栏位已有一个不可交互的占位。只为同槽第二项留出额外空间，跨行时普通增益另起一行。
local function SyncWeaponEffects(bar)
    local cfg, layout = bar.cfg, bar.baseLayout
    local count, lead = weapons.extraCount, weapons.nativeCount
    if lead == 0 and bar.extraCount == 0 and bar.weaponCount == 0 and not bar.restorePending then return end
    local perRow = cfg.perRow
    local step, row = 32 + layout.elementSpacing, 32 + layout.lineSpacing
    local overflow = 0
    if count > 0 then
        overflow = math.floor((lead + count - 1) / perRow) - math.floor((lead - 1) / perRow)
    end
    if bar.extraCount ~= count or bar.extraRows ~= overflow then
        local group = layout
        if count > 0 then
            group = {
                elementWidth = 32, elementHeight = 32,
                elementSpacing = layout.elementSpacing, lineSpacing = layout.lineSpacing,
                groupSpacing = count * step, forceNewLine = overflow > 0,
                groupLineSpacing = layout.lineSpacing + overflow * row,
            }
        end
        bar.container:SetAuraGroupLayout("player", group)
        if bar.extraCount ~= nil then stats.layouts = stats.layouts + 1 end
        bar.extraCount, bar.extraRows = count, overflow
    end
    local total = lead + count
    ReleaseWeapons(bar, total)
    for i = 1, total do
        local data = weapons[i]
        local cell = AttachWeapon(bar, data.button, i)
        if cell.layout ~= layout then PlaceWeapon(bar, cell, i) end
        A:UpdateWeaponEffect(cell, cfg, data.slot, data.icon, data.charges, data.expires)
    end
    bar.weaponCount = total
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
    if bar.kind == "buffs" and YUI.IsForever then SyncWeaponEffects(bar) end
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
    local buffs = bars.buffs
    if native == buffs.nativeEnchants then
        if native or not YUI.IsForever or not buffs.active then return end
        -- 沿用已应用的配置，战斗中也只更新显示，不调整受保护的点击属性。
        local ok, err = pcall(SyncWeaponEffects, buffs)
        if ok then return end
        Fail(err)
        native = true
    end
    if Security.InCombatLockdown() then
        -- 无法核对时先恢复不受保护的原增益宿主，脱战后重新确认。
        if native and bars.buffs.active and Usable(bars.buffs.original) then
            RestoreDisplay(bars.buffs)
        end
        Defer()
        return
    end
    A:Refresh("equipment", native)
end

-- 暴雪会复用前几枚按钮。效果变化后若原按钮已转作普通增益，必须在同一轮更新归还。
-- 普通光环更新只核对已借用的按钮，不扫描增益列表，也不重复读取装备。
local function WeaponButtonsChanged(bar)
    local list, frames = bar.original.auraInfo, bar.original.auraFrames
    for i = 1, bar.weaponCount do
        local cell = bar.weaponCells[i]
        local button, info = frames[i], list[i]
        if not MatchesWeaponButton(button, info) or button ~= cell.weaponButton
            or Security.SafeNumber(info.ID) ~= cell.slot
            or (Security.SafeNumber(info.texture) or Security.SafeString(info.texture)) ~= cell.iconID
            or (Security.SafeNumber(info.count) or 0) ~= cell.charges then return true end
        local expires = Security.SafeNumber(info.expirationTime)
        if not expires or math.abs(expires - cell.expires) > 0.25 then return true end
    end
    return false
end

local function OnNativeButtons(frame)
    local bar = bars.buffs
    if not listening or frame ~= BuffFrame then return end
    if bar.retryWeapons then
        -- 收起时长效按钮尚未分配，期间的刷新不能用掉展开后的这次核对。
        if frame.IsExpanded and Security.SafeBoolean(frame:IsExpanded()) ~= true then return end
        OnEquipment()
        bar.retryWeapons = nil
        return
    end
    if not bar.active or frame ~= bar.original or not bar.weaponCount or bar.weaponCount == 0 then return end
    local ok, changed = pcall(WeaponButtonsChanged, bar)
    if not ok or changed then OnEquipment() end
end

-- 原生网格更新可能发生在新队列生成后、按钮分配前。只刷新几何，不在这里读取半更新的效果。
local function ReanchorWeapons(bar)
    for i = 1, bar.weaponCount do
        local cell = bar.weaponCells[i]
        local button = cell.weaponButton
        assert(Usable(button), "cannot reanchor restricted weapon button")
        if select(2, button:GetPoint(1)) ~= bar.weaponRoot then
            SaveWeaponGeometry(cell, button)
            PlaceWeapon(bar, cell, i)
        end
    end
end

local function OnNativeGrid(frame)
    local bar = bars.buffs
    if not bar.active or frame ~= bar.original or not bar.weaponCount or bar.weaponCount == 0 then return end
    local ok, err = pcall(ReanchorWeapons, bar)
    if not ok then
        Fail(err)
        RestoreDisplay(bar)
        if Security.InCombatLockdown() then Defer() else A:Refresh("equipment", true) end
    end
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
    if YUI.IsForever and BuffFrame and BuffFrame.UpdateAuraButtons and BuffFrame.UpdateGridLayout
        and hooksecurefunc and not bars.buffs.weaponHooked then
        hooksecurefunc(BuffFrame, "UpdateAuraButtons", OnNativeButtons)
        hooksecurefunc(BuffFrame, "UpdateGridLayout", OnNativeGrid)
        bars.buffs.weaponHooked = true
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

function A:Refresh(reason, nativeEnchants)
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
    if reason ~= "equipment" or nativeEnchants == nil then nativeEnchants = CheckEnchants() end
    buffs.nativeEnchants = nativeEnchants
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
