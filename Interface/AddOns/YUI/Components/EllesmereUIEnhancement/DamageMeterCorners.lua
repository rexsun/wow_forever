local _, addonTable = ...
local YUI = _G.YUI or addonTable
if not (YUI and (YUI.IsForever or YUI.IsRetail) and YUI.Components) then return end
if YUI._EllesmereUIDamageMeterCorners or (YUI.Components.features and YUI.Components.features.EllesmereUIEnhancement) then return end

local GUI, Security = YUI.GUI2, YUI.API and YUI.API.Security
local Corners = { enabled = false, active = 0, created = 0, failures = 0 }
YUI._EllesmereUIDamageMeterCorners = Corners

-- 两种窗口各自持有行池。只合并调度，某一侧换装不遍历另一侧。
local function NewPool()
    return { rows = setmetatable({}, { __mode = "k" }), active = 0, fixed = 0 }
end
local damage = NewPool()
local threat = YUI.IsForever and NewPool()
local MAX_WINDOWS, MAX_ROWS = 5, 40
local MAX_THREAT_ROWS, MAX_THREAT_PREVIEW = 40 * 2 + 1, 6 + 1 -- 团员、宠物和拉怪警戒条
local hooks = { "RegisterDMUnlock", "DMRoundSettle", "ApplyBorder", "ApplyIconBorder", "ApplyBarBg", "RefreshMeter", "Rescale" }
local hooked, generation, radius = {}, 0, 0
local layoutTimer
local paths = {}
local iconPath, leftPath, rightPath, trackPath

local function Accessible(object)
    if Security.IsSecretValue(object) or not object then return false end
    if object.CanBeAccessedInContext then
        local allowed = object:CanBeAccessedInContext()
        if Security.IsSecretValue(allowed) or not allowed then return false end
    end
    if object.IsForbidden then
        local forbidden = object:IsForbidden()
        if Security.IsSecretValue(forbidden) or forbidden then return false end
    end
    return true
end

local function Mounted(target, mask)
    if not (target.GetNumMaskTextures and target.GetMaskTexture) then return nil end
    local count = target:GetNumMaskTextures()
    if Security.IsSecretValue(count) or not count then return nil end
    for i = 1, count do
        local attached = target:GetMaskTexture(i)
        if Security.IsSecretValue(attached) then return nil end
        if attached == mask then return true end
    end
    return false
end

local function Remove(binding)
    local target, mask = binding.target, binding.mask
    if not Accessible(target) then return false end
    if Mounted(target, mask) == false then
        -- 独立仇恨行没有延迟归还遮罩的队列，换材质后仍可复用原来的端点。
        if binding.standalone then
            mask:ClearAllPoints()
            return true
        end
        -- 窗口圆角可能在等贴图加载，稍后会放回临时摘下的全部遮罩。
        -- 把离队的自有遮罩改成全白，避免关闭后又裁掉原图。
        if mask:SetTexture("Interface\\Buttons\\WHITE8x8", "CLAMPTOWHITE", "CLAMPTOWHITE") == false then return false end
        binding.parked, binding.path = target, nil
    else
        if target:RemoveMaskTexture(mask) == false then return false end
        mask:ClearAllPoints()
    end
    return true
end

local function Detach(binding)
    if not binding or not binding.target then return true end
    local ok, removed = pcall(Remove, binding)
    if not ok or not removed then
        Corners.pending = true
        return false
    end
    binding.target = nil
    binding.anchor = nil
    return true
end

local function CanStyle(row)
    if not Accessible(row) then return false end
    if not row.IsProtected then return true end
    local protected = row:IsProtected()
    return not Security.IsSecretValue(protected) and not protected
end

local function Release(state, row)
    if Security.InCombatLockdown() then
        local ok, allowed = pcall(CanStyle, row)
        if not ok or not allowed then
            state.live, state.retry, Corners.pending = false, true, true
            return
        end
    end
    local detached = Detach(state.icon)
    detached = Detach(state.pet) and detached
    detached = Detach(state.left) and detached
    detached = Detach(state.right) and detached
    detached = Detach(state.back) and detached
    detached = Detach(state.overlay) and detached
    state.retry = not detached
    state.live, state.fixed, state.retryTip, state.limited = false, false, false, false
    state.fill, state.art = nil, nil
end

-- 两个遮罩分别覆盖左右端。右端从轨道左侧额外伸出一段，保证即便伤害为零，
-- 九宫格中间仍有空间。引擎跟随原生填充末端，不在 Lua 读取进度或受限几何。
local function Bind(state, key, target, anchor, path, margin)
    if not Accessible(target) or not target.AddMaskTexture or not target.RemoveMaskTexture then return false end
    local binding = state[key]
    if binding and binding.target == target and binding.anchor == anchor and binding.path == path then return true end
    if not Detach(binding) then return false end
    local owner = target:GetParent()
    if not Accessible(owner) or not owner.CreateMaskTexture then return false end
    if not binding or binding.owner ~= owner or (binding.parked and binding.parked ~= target) then
        local mask = owner:CreateMaskTexture()
        if not mask then return false end
        binding = { mask = mask, owner = owner, standalone = state.standalone }
        state[key] = binding
        Corners.created = Corners.created + 1
        if GUI.ApplyTexturePixelPolicy then GUI:ApplyTexturePixelPolicy(mask) end
    end
    local mask = binding.mask
    if binding.path ~= path then
        -- 自身白线始终在填充框内，左边缘与端点同样钳制。跨过图标区的底板仍需透明外沿。
        local clamp = key == "left" or key == "right" or (state.standalone and key == "overlay")
        local wrap = clamp and "CLAMP" or "CLAMPTOBLACKADDITIVE"
        if mask:SetTexture(path, wrap, wrap, "LINEAR") == false then return false end
        if margin then
            mask:SetTextureSliceMargins(margin, margin, margin, margin)
            mask:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
        end
        binding.path = path
    end
    mask:ClearAllPoints()
    if key == "right" then
        mask:SetPoint("TOPLEFT", anchor, "TOPLEFT", -(2 * margin + 1), 0)
        mask:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
    else
        mask:SetAllPoints(anchor)
    end
    if not (binding.parked and Mounted(target, mask)) and target:AddMaskTexture(mask) == false then return false end
    binding.parked = nil
    binding.target, binding.anchor = target, anchor
    return true
end

-- 系统允许同一纹理挂三个遮罩。战斗中未能移除的自有遮罩仍能继续使用。
local function FreeSlots(target, state)
    if not target.GetNumMaskTextures then return 3 end
    local count = target:GetNumMaskTextures()
    if Security.IsSecretValue(count) then
        if Security.InCombatLockdown() then Corners.pending = true end
        return 0
    end
    if not count then return 3 end
    local slots = 3 - count
    if not state then return slots end
    local left = state.left and state.left.target == target and state.left
    local right = state.right and state.right.target == target and state.right
    if not (left or right) then return slots end
    if not state.standalone or not target.GetMaskTexture then
        return slots + (left and 1 or 0) + (right and 1 or 0)
    end
    -- 换材质时纹理对象可能不变，但遮罩已被摘下。只核对正在换装的填充，最多三个槽。
    for i = 1, count do
        local mask = target:GetMaskTexture(i)
        if Security.IsSecretValue(mask) then
            if Security.InCombatLockdown() then Corners.pending = true end
            return 0
        end
        if left and mask == left.mask then left, slots = nil, slots + 1 end
        if right and mask == right.mask then right, slots = nil, slots + 1 end
    end
    if left then left.target, left.anchor = nil, nil end
    if right then right.target, right.anchor = nil, nil end
    return slots
end

local function Optional(state, key, target, anchor, path, margin)
    local binding = state[key]
    if not Accessible(target) then
        if (Security.IsSecretValue(target) or target) and Security.InCombatLockdown() then Corners.pending = true end
        return Detach(binding)
    end
    -- 可选层没有空位时保留其外观，不能让隐藏的宠物图标连带取消整行圆角。
    if (not binding or (binding.target ~= target and binding.parked ~= target))
        and FreeSlots(target) < 1 then return Detach(binding) end
    return Bind(state, key, target, anchor, path, margin)
end

local function Apply(state, fill, art, icon, pet, back, overlay)
    -- 同一个槽位会在玩家、宠物和警戒条之间切换。图标各挂一次，显隐归原窗口。
    if not Optional(state, "icon", icon, icon, iconPath) then return false end
    if not Optional(state, "pet", pet, pet, iconPath) then return false end
    -- 战斗中拒绝的锚点脱战后再试一次。非战斗下仍不可用时保持固定轮廓。
    if state.limited then
        state.fixed, state.retryTip = true, false
        if not Detach(state.right) then return false end
    elseif not state.fixed or state.art ~= art or (state.retryTip and not Security.InCombatLockdown()) then
        local ok, bound = pcall(Bind, state, "right", art, fill, rightPath, radius)
        state.fixed = not (ok and bound)
        state.retryTip = state.fixed and Security.InCombatLockdown()
        if state.fixed and not Detach(state.right) then return false end
    end
    if not Bind(state, "left", art, fill, state.fixed and trackPath or leftPath, radius) then return false end
    -- 底板、悬停层或自身白线贴合轨道，图标隐藏时自动跟随原窗口移到行首。
    return Optional(state, "back", back, fill, trackPath, radius)
        and Optional(state, "overlay", overlay, fill, trackPath, radius)
end

local function SelectStyle(cfg, standalone)
    -- 独立窗口解析出可用的行间分隔线后，原行边框实际宽度为零。
    if type(cfg) ~= "table" or (cfg.barCornerRadius or 0) > 0
        or ((cfg.borderSize or 0) > 0 and not (standalone and cfg.barSeparatorsOn))
        or cfg.barTexture == "thin-line-top" or cfg.barTexture == "thin-line-bottom" then return false end
    if cfg.iconStyle ~= "none" and cfg.customIconBorder and (cfg.iconBorderSize or 0) > 0 then return false end
    local r = (cfg.barHeight or 18) < 9 and 2 or math.min(Corners.themeRadius, 4)
    if radius == r and trackPath then return true end
    local path = paths[r]
    if not path then
        local root = GUI:GetCornerRoot()
        local preset = GUI:GetIconAppearancePreset("roundedSquare")
        if not (root and preset and preset.mask) then return false end
        local prefix = root .. "mask-" .. r .. "-"
        path = { left = prefix .. "5.tga", right = prefix .. "10.tga", track = prefix .. "15.tga", icon = preset.mask }
        paths[r] = path
    end
    leftPath, rightPath, trackPath, iconPath, radius = path.left, path.right, path.track, path.icon, r
    return true
end

local function StyleRow(pool, bar, cfg)
    local fill = bar.fill
    if not (fill and fill.GetStatusBarTexture) then return end
    local row, bg, overlay, pet
    if pool == threat then
        cfg = bar._style
        if not SelectStyle(cfg, true) then return end
        row, bg = bar, bar.bg
        if cfg.iconStyle ~= "none" then pet = bar.petIcon end
        if cfg.showPlayerMarker then overlay = bar.self end
    else
        -- 首次布局前只有占位白图。细线和纯色共用白图，隐藏窗口改回纯色时不会再通知。
        if not fill._dmTexPath or bar._dmRound or (fill._thinLineActive and cfg.barTexture ~= "none") then return end
        row, bg, overlay = bar.row, bar._bg, bar._hl
    end
    -- 同一行也可能在下一次布局时受保护，缓存命中前先确认访问权限。
    local art = CanStyle(row) and Accessible(fill) and fill:GetStatusBarTexture()
    if not Accessible(art) then
        if Security.InCombatLockdown() then Corners.pending = true end
        return
    end
    local state = pool.rows[bar]
    if not state then
        state = { standalone = pool == threat }
        pool.rows[bar] = state
    end
    local icon = cfg.iconStyle ~= "none" and bar.classIcon or nil
    local back = (cfg.barBgAlpha or 0) > 0 and bg or nil
    -- 只剩一个空位时先用固定轨道。下次换装重新核对，位置释放后同一张纹理也能恢复动态端点。
    if state.limited or state.art ~= art or state.changed then
        local slots = FreeSlots(art, state)
        if slots < 1 then return end
        if state.limited and slots >= 2 then state.fixed = false end
        state.limited = slots < 2
    end
    if state.live and state.fill == fill and state.art == art and state.left and state.left.target == art
        and (state.icon and state.icon.target) == icon
        and (state.pet and state.pet.target) == pet and (state.overlay and state.overlay.target) == overlay
        and (state.back and state.back.target) == back
        and state.radius == radius and (state.fixed or (state.right and state.right.target == art))
        and (not state.retryTip or Security.InCombatLockdown()) then
        if state.retryTip then Corners.pending = true end
        state.generation = generation
        return
    end
    if not Apply(state, fill, art, icon, pet, back, overlay) then return false end
    if state.retryTip then Corners.pending = true end
    state.live, state.fill, state.art, state.retry = true, fill, art, false
    state.generation, state.radius = generation, radius
end

local function Visit(pool, bar, cfg)
    if type(bar) ~= "table" then return end
    local ok, applied = pcall(StyleRow, pool, bar, cfg)
    if ok and applied ~= false then return end
    Corners.failures = Corners.failures + 1
    -- 故障只影响这一行，统一在本次遍历结束时撤销可能已挂上的部分遮罩。
    if pool.rows[bar] then pool.rows[bar].retry = true end
    if Security.InCombatLockdown() then Corners.pending = true end
end

local function SyncPool(pool)
    pool.queued = false
    generation = generation + 1
    -- 独立预览没有公开的窗口引用。直角下只监听换装以记住窗口，不扫描行或创建遮罩。
    local observe = pool == threat and Corners.enabled and Security and Security.SafeHook
    if (Corners.following or observe) and not pcall(pool.update) then
        Corners.failures = Corners.failures + 1
        generation = generation + 1
        if Security.InCombatLockdown() then Corners.pending = true end
    end
    pool.full = false
    pool.active, pool.fixed = 0, 0
    for bar, state in pairs(pool.rows) do
        if state.generation == generation then
            pool.active = pool.active + 1
            if state.fixed then pool.fixed = pool.fixed + 1 end
        elseif state.live or state.retry then
            Release(state, pool == threat and bar or bar.row)
        end
    end
end

local function FlushLayout()
    layoutTimer = nil
    if damage.queued then SyncPool(damage) end
    if threat and threat.queued then SyncPool(threat) end
    Corners.active = damage.active + (threat and threat.active or 0)
    Corners.fixed = damage.fixed + (threat and threat.fixed or 0)
end

local function Queue(pool)
    pool.queued = true
    if layoutTimer then return end
    if not (C_Timer and C_Timer.NewTimer) then return FlushLayout() end
    layoutTimer = C_Timer.NewTimer(0, FlushLayout)
end

local function OnLayout()
    if not Corners.following then return end
    if layoutTimer then layoutTimer:Cancel() end
    damage.queued = true
    FlushLayout()
end

local function QueueLayout()
    if Corners.following then Queue(damage) end
end

function damage.update()
    local ui = _G.EllesmereUI
    local meter = ui and ui._ModuleNS and ui._ModuleNS.EllesmereUIDamageMeters
    if not (meter and meter.EDM and meter.EDM.DB and meter.DMBlizz and meter.RegisterDMUnlock
        and meter.DMRoundSettle and type(meter._windows) == "table") then return end
    if hooked.meter ~= meter then hooked = { meter = meter } end
    if not hooked.complete then
        hooked.complete = true
        for _, method in ipairs(hooks) do
            if not hooked[method] and type(meter[method]) == "function" then
                local batch = method == "DMRoundSettle" or method == "Rescale"
                hooked[method] = Security.SafeHook("EllesmereUIEnhancement.Corners", meter, method, batch and QueueLayout or OnLayout)
                if not hooked[method] then
                    hooked.complete = false
                    if Security.InCombatLockdown() then Corners.pending = true end
                end
            end
        end
    end
    if meter.DMBlizz() then return end
    local cfg = meter.EDM.DB()
    if not SelectStyle(cfg) then return end
    for index = 1, math.min(#meter._windows, MAX_WINDOWS) do
        local window = meter._windows[index]
        local pool = window and window.rowPool
        if type(pool) == "table" then
            for slot = 1, math.min(#pool, MAX_ROWS) do Visit(damage, pool[slot], cfg) end
            Visit(damage, window.stickyPlayer, cfg)
        end
    end
end

if threat then
    local provider, look, rowHook, applyHook, resetHook
    local missedPreview, refreshingPreview
    local surfaces = setmetatable({}, { __mode = "v" })

    -- RowStyled 在换材质之后、图标定位和 _style 赋值之前调用。等本轮绘制结束后统一处理。
    -- 普通仇恨变化、排名换位和滚动复用不会进入这个回调。
    local function OnRowStyled(row)
        if not provider or (not Corners.enabled and surfaces.preview) then return end
        if Security.IsSecretValue(row) or type(row) ~= "table" then return end
        if Corners.following and not refreshingPreview then Queue(threat) end
        local state = threat.rows[row]
        if state then
            state.changed = true
            return
        end
        if not Accessible(row) or not row.GetParent then return end
        local parent = row:GetParent()
        if parent ~= provider.frame and Accessible(parent) and parent.rows then surfaces.preview = parent end
    end

    local function OnApply()
        if not Corners.following then return end
        threat.full = true
        Queue(threat)
    end

    local function VisitSurface(surface, limit)
        if not Accessible(surface) then return end
        local list = surface and surface.rows
        if type(list) ~= "table" then return end
        -- 新行与换装行才读取填充纹理。其余行只确认仍在受管窗口内，离池的行照常回收。
        for i = 1, math.min(#list, limit) do
            local row = list[i]
            local state = threat.rows[row]
            if not threat.full and state and state.live and not state.changed then
                state.generation = generation
            else
                Visit(threat, row)
                if state then state.changed = nil end
            end
        end
    end

    function threat.update()
        local ui = _G.EllesmereUI
        local module = ui and ui._ModuleNS and ui._ModuleNS.EllesmereUIForeverEssentials
        local ns = module and module.ThreatMeter
        if not (ns and ns.Look and ns.TM_Style and ns.Get and ns.TM_Style() == "eui") then return end
        if provider ~= ns or look ~= ns.Look then
            provider, look, rowHook, applyHook, surfaces.preview = ns, ns.Look, nil, nil, nil
        end
        if not rowHook and type(look.RowStyled) == "function" then
            rowHook = Security.SafeHook("EllesmereUIEnhancement.ThreatRow", look, "RowStyled", OnRowStyled)
            missedPreview = rowHook and type(_G._EUI_ThreatHeaderBuilder) == "function"
        end
        if not applyHook and type(ns.Apply) == "function" then
            applyHook = Security.SafeHook("EllesmereUIEnhancement.ThreatApply", ns, "Apply", OnApply)
        end
        -- 设置页重置通过另一张表中预存的 Apply 关闭仇恨窗口，隐藏的行不会再换装。
        local reset = ui._ThreatMeter
        if reset and reset ~= ns and reset ~= resetHook and reset.Get == ns.Get and type(reset.Apply) == "function" then
            if Security.SafeHook("EllesmereUIEnhancement.ThreatReset", reset, "Apply", OnApply) then
                resetHook = reset
            elseif Security.InCombatLockdown() then
                Corners.pending = true
            end
        end
        if not rowHook or not applyHook then
            if Security.InCombatLockdown() then Corners.pending = true end
            return
        end
        if not Corners.following or not ns.Get("enabled") then return end
        -- 设置页比首次接入更早加载时，复用的预览可能不再触发 RowStyled。
        -- 仅在首次接入后补一次样式失效。可见预览同步绘制，隐藏预览下次显示时绘制。
        if missedPreview and not surfaces.preview and type(ns.ApplyStyle) == "function" then
            if Security.InCombatLockdown() then
                Corners.pending = true
            else
                missedPreview, refreshingPreview = false, true
                local ok = pcall(ns.ApplyStyle)
                refreshingPreview = false
                if not ok then Corners.failures = Corners.failures + 1 end
            end
        end
        VisitSurface(ns.frame, MAX_THREAT_ROWS)
        VisitSurface(surfaces.preview, MAX_THREAT_PREVIEW)
    end
end

function Corners:Refresh()
    if not self.enabled and not self.following and not self.pending and self.active == 0 then return end
    if layoutTimer then layoutTimer:Cancel() end
    self.pending = false
    self.themeRadius = self.enabled and GUI and GUI.GetThemeCornerRadius and GUI:GetThemeCornerRadius("bar") or 0
    self.following = self.themeRadius > 0 and Security and Security.SafeHook and GUI.GetCornerRoot
        and GUI.GetIconAppearancePreset and Enum and Enum.UITextureSliceMode ~= nil
    damage.queued = true
    if threat then threat.queued, threat.full = true, true end
    FlushLayout()
end

function Corners:RefreshTheme()
    if self.enabled and GUI.GetThemeCornerRadius and self.themeRadius ~= GUI:GetThemeCornerRadius("bar") then
        self:Refresh()
    end
end

function Corners:SetEnabled(enabled)
    self.enabled = enabled == true
    if self.enabled and GUI and GUI.RegisterThemeObject and not self.gui2ThemeRegistered then
        GUI:RegisterThemeObject(self)
    end
    self:Refresh()
end

function Corners:GetStats()
    return {
        enabled = self.enabled, active = self.active, fixed = self.fixed or 0,
        threatActive = threat and threat.active or 0,
        created = self.created, pending = self.pending == true, scheduled = layoutTimer ~= nil, failures = self.failures,
    }
end
