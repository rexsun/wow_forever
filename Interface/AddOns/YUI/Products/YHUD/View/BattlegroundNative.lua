local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
if not (HUD and YUI.IsForever) or HUD.BattlegroundNative then return end

-- 仅接管已核对的比分子控件及其提示区，不动顶部容器、事件或脚本。
-- The native pool assigns a new widgetID on reuse and resets alpha on AnimIn.
local Native = { writes = 0, restores = 0, failures = 0 }
HUD.BattlegroundNative = Native
local Security = YUI.API and YUI.API.Security
local Secret = Security and Security.IsSecretValue or _G.issecretvalue
local Access = Security and Security.CanAccessTable or _G.canaccesstable
local function Read(v)
    if not Secret or not Secret(v) then return v end
end
local function PublicTable(value)
    if type(Read(value)) ~= "table" then return false end
    if not Access then return true end
    local ok = Access(value)
    return ok == true or (ok == nil and not _G.canaccesstable)
end
local function Accessible(frame)
    if not PublicTable(frame) then return false end
    if frame.CanBeAccessedInContext and Read(frame:CanBeAccessedInContext()) ~= true then return false end
    if frame.IsForbidden and Read(frame:IsForbidden()) ~= false then return false end
    return frame.IsProtected and Read(frame:IsProtected()) == false
end

local claimed, wanted = setmetatable({}, { __mode = "k" }), {}
local function Original(frame, id)
    if not Accessible(frame) or Read(frame.widgetID) ~= id or not frame.SetAlpha then return end
    return Read(frame:GetAlpha())
end

-- 透明控件仍会弹出原生提示。原生 Setup 每次都可能重新启用悬停。
local function MuteMotion(frame, record, target, field)
    if Secret and Secret(target) then return false end
    if not target then return true end
    if not Accessible(target) then return false end
    if target ~= frame and Read(target:GetParent()) ~= frame then return false end
    local enabled = Read(target:IsMouseMotionEnabled())
    if enabled == false then return true end
    if enabled ~= true then return false end
    record.motion = record.motion or {}
    record.motion[target] = field or true
    target:SetMouseMotionEnabled(false)
    local tip = _G.EmbeddedItemTooltip
    if tip and Read(tip:IsOwned(target)) == true then tip:Hide() end
    return Read(target:IsMouseMotionEnabled()) == false
end

local function MuteWidget(frame, record)
    if not MuteMotion(frame, record, frame) then return false end
    local id = record.id
    if id == 7467 then
        return MuteMotion(frame, record, frame.LeftBar, "LeftBar") and MuteMotion(frame, record, frame.RightBar, "RightBar")
    elseif id == 1640 or id == 1645 or id == 7860 then
        local pool = frame.iconPool
        if Secret and Secret(pool) then return false end
        if pool == nil then return true end
        if not PublicTable(pool) or not pool.EnumerateActive then return false end
        for icon in pool:EnumerateActive() do
            if not MuteMotion(frame, record, icon, pool) then return false end
        end
        return true
    end
    return MuteMotion(frame, record, frame.DynamicIconButton, "DynamicIconButton")
end

-- 回池的图标可能仍挂在原父级。恢复悬停前也要确认它仍是当前控件的活动成员。
local function StillOwned(frame, target, field)
    if target == frame then return true end
    if type(field) == "string" then
        if Secret and Secret(frame[field]) then return nil end
        return frame[field] == target
    end
    local pool = frame.iconPool
    if Secret and Secret(pool) then return nil end
    if pool ~= field then return false end
    if not PublicTable(pool) or not pool.EnumerateActive then return nil end
    for icon in pool:EnumerateActive() do
        if Secret and Secret(icon) then return nil end
        if icon == target then return true end
    end
    return false
end

local function Restore(frame, record)
    if not Accessible(frame) or not Read(frame.widgetID) then return false end
    if frame.widgetID ~= record.id then return true end
    local alpha = Read(frame:GetAlpha())
    if not alpha then return false end
    if alpha == 0 then
        frame:SetAlpha(record.alpha)
        if Read(frame:GetAlpha()) ~= record.alpha then return false end
        Native.restores = Native.restores + 1
    end
    if record.motion then
        for target, field in pairs(record.motion) do
            local owned = StillOwned(frame, target, field)
            if owned == nil or (owned and not Accessible(target)) then return false end
            if owned and (target == frame or Read(target:GetParent()) == frame) then
                local enabled = Read(target:IsMouseMotionEnabled())
                if enabled == nil then return false end
                if not enabled then
                    target:SetMouseMotionEnabled(true)
                    if Read(target:IsMouseMotionEnabled()) ~= true then return false end
                end
            end
            record.motion[target] = nil
        end
    end
    return true
end
local retryDelays = { 0.2, 1, 3 }
local function RetryOnEvent(_, event, widget)
    if event == "UPDATE_UI_WIDGET" then
        if not PublicTable(widget) then return end
        local id = Read(widget.widgetID)
        for frame, record in pairs(claimed) do
            if record.pending and (id == record.id or (id and Accessible(frame) and Read(frame.widgetID) == id)) then
                Native:ReleaseWidgets(false, true)
                return
            end
        end
        if next(claimed) then return end
    end
    Native:ReleaseWidgets(false, true)
end
local function Retry()
    Native.retryScheduled = nil
    if Native.afterCombat then
        YUI.Event:OffOwner(Native)
        Native.afterCombat = nil
    end
    Native:ReleaseWidgets(false, true)
end

-- Only a failed restoration can outlive a match. Wait for combat to end or
-- retry a transient failure a bounded number of times, with no frame driver.
local function ScheduleRestore(pending)
    if not pending then
        if Native.retryScheduled then YUI.Monitor:CancelTask(Native, "restore") end
        if Native.afterCombat or Native.waitForWidget then YUI.Event:OffOwner(Native) end
        Native.waitForWidget = nil
        Native.retryScheduled, Native.afterCombat, Native.retries = nil, nil, nil
        return
    end
    if Native.retryScheduled or Native.afterCombat or Native.waitForWidget then return end
    local security = YUI.API and YUI.API.Combat
    if security and security.InCombatLockdown and security.InCombatLockdown() and YUI.Event then
        Native.afterCombat = true
        YUI.Event:On("PLAYER_REGEN_ENABLED", Retry, Native, { moduleId = HUD.PRODUCT_ID })
        return
    end
    local n = (Native.retries or 0) + 1
    if retryDelays[n] and YUI.Monitor and YUI.Monitor.ScheduleTask then
        local now = HUD.BattlegroundAPI and HUD.BattlegroundAPI:Now()
        if now then
            Native.retries = n
            Native.retryScheduled = YUI.Monitor:ScheduleTask(Native, "restore", now + retryDelays[n], Retry)
        end
    end
    if not Native.retryScheduled and YUI.Event then
        Native.waitForWidget = true
        local opts = { moduleId = HUD.PRODUCT_ID }
        for _, event in ipairs({ "UPDATE_UI_WIDGET", "UPDATE_ALL_UI_WIDGETS", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
            YUI.Event:On(event, RetryOnEvent, Native, opts)
        end
    end
end

function Native:ReleaseWidgets(all, retry)
    local pending = false
    for frame, record in pairs(claimed) do
        if retry and not record.pending then
            -- A different widget may have been acquired since the last attempt.
        elseif not retry and not all and wanted[frame] == record.id then
            record.pending = nil
        else
            local ok, done = pcall(Restore, frame, record)
            if not ok then Native.failures = Native.failures + 1 end
            if ok and done then claimed[frame] = nil
            else record.pending, pending = true, true end
        end
    end
    if all then Native.replaced = nil end
    ScheduleRestore(pending)
end

local function Match(frames, id)
    local frame = Read(frames[id])
    if not frame then return false end
    local alpha = Original(frame, id)
    if not alpha or Read(frame:IsShown()) ~= true or Read(frame.markedForRemove) then return false end
    local record = claimed[frame]
    if record and record.id == id then
        -- Respect an external change while our layout was visible.
        if alpha ~= 0 and alpha ~= record.alpha then return false end
    elseif alpha <= 0 or alpha > 1 then return false end
    wanted[frame] = id
    return true
end

local function Acquire(s, scoreOnly)
    local root = _G.UIWidgetTopCenterContainerFrame
    if not Accessible(root) then return false end
    local frames = Read(root.widgetFrames)
    if not PublicTable(frames) then return false end
    local id = s.scoreWidget
    if id == 7467 and (s.map == "ds" or s.map == "ab") then
        if not Match(frames, id) then return false end
    elseif (s.map == "ws" and id == 1891) or (s.map == "ab" and id == 1893) then
        if not Match(frames, id) or not Match(frames, id + 1) then return false end
    else
        return false
    end
    if not scoreOnly then
        local row = s.map == "ws" and 1640 or s.map == "ab" and 1645 or 7860
        if Secret and Secret(frames[row]) then return false end
        if frames[row] ~= nil and not Match(frames, row) then return false end
    end
    Native:ReleaseWidgets(false)
    for frame, widget in pairs(wanted) do
        local alpha = Read(frame:GetAlpha())
        local record = claimed[frame]
        if alpha ~= 0 then
            record = record or { id = widget, alpha = alpha }
            claimed[frame] = record
            frame:SetAlpha(0)
            Native.writes = Native.writes + 1
            if Read(frame:GetAlpha()) ~= 0 then return false end
        end
        if not MuteWidget(frame, record) then return false end
    end
    return true
end

function Native:IsReplaced()
    return self.replaced == true
end

function Native:Sync(s, canReplace)
    local success = false
    local opening = canReplace and s and HUD.BattlegroundModel:HideOpeningScore(s)
    if opening or (canReplace and s and s.ready and (s.objectivesReady or s.phase == "result") and not s.sample
        and HUD.BattlegroundModel:InfoPhase(s)) then
        local ok, result = pcall(Acquire, s, opening and s.map == "ds")
        if not ok then self.failures = self.failures + 1 end
        success = ok and result == true
    end
    for frame in pairs(wanted) do wanted[frame] = nil end
    if success then self.replaced = true else self:ReleaseWidgets(true) end
    return success
end
