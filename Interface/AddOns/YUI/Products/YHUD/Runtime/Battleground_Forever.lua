local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
if not (HUD and YUI.IsForever == true) or HUD.Battleground then return end

local API, M = HUD.BattlegroundAPI, HUD.BattlegroundModel
local BG = { stats = { renders = 0, wakes = 0, faults = 0, snapshots = 0 } }
HUD.Battleground = BG

local min, max, abs = math.min, math.max, math.abs
local task = "battleground"
local home = { "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "ZONE_CHANGED_NEW_AREA", "UPDATE_BATTLEFIELD_STATUS" }
local widgets = { "UPDATE_UI_WIDGET", "UPDATE_ALL_UI_WIDGETS" }
local match = {
    "PVP_MATCH_ACTIVE", "PVP_MATCH_COMPLETE", "PVP_MATCH_INACTIVE", "PVP_MATCH_STATE_CHANGED",
    "START_TIMER", "STOP_TIMER_OF_TYPE", "CHAT_MSG_BG_SYSTEM_NEUTRAL",
    "AREA_SPIRIT_HEALER_IN_RANGE", "AREA_SPIRIT_HEALER_OUT_OF_RANGE", "PLAYER_UNGHOST", "PLAYER_ALIVE",
}
local options = { moduleId = HUD.PRODUCT_ID, traceName = "YHUD.Battleground" }
local left, right, codes, seconds = {}, {}, {}, {}
local duration = { ab = 61, av = 301, ds = 60 }
local entryDelays = { .25, .75, 2 }

local function Set(s, key, value)
    if s[key] == value then return end
    s[key], s.rev = value, s.rev + 1
end

local function Timer(s, key)
    for i = 1, #s.timers do
        if s.timers[i].key == key then return s.timers[i] end
    end
end

-- 秒数可能是整秒，重复通知不把截止时间往后推。
local function Countdown(s, key, label, team, leftTime, total, kind)
    if not leftTime or leftTime <= 0 then return M:Timer(s, key) end
    local old, ends = Timer(s, key), s.now + leftTime
    if old and abs(old.ends - ends) <= 1 and old.team == team then return end
    M:Timer(s, key, label, team, ends, total, kind)
end

local function UnknownFlag(s, p)
    if p.unknown or not p.known then return end
    local lost = p.carrier ~= nil
    M:Flag(s, p.id, nil, false)
    -- 数据缺失后允许新快照恢复。已观察到持旗消失则需等独立的旗帜信号。
    p.known, p.unknown, s.rev = lost or (s.map == "ws" and p.widgetHeld ~= nil), true, s.rev + 1
end

local function ReturnFlags(s)
    -- 交旗与比分控件的归位可能在同一帧，下一轮仍需识别同一方再次持旗。
    for i = 1, 2 do
        s.points[i].widgetHeld, s.points[i].awaitClear = false, nil
        M:Flag(s, i, nil, false)
    end
end

local function ResetFlags(s, team)
    if s.resetAt then return end
    ReturnFlags(s)
    s.resetAt = s.now + 12
    M:Timer(s, "flag:reset", HUD:T("bg.model.timer.flag"), team, s.resetAt, 12, "flag")
end

local function ClearReset(s)
    if not s.resetAt then return end
    s.resetAt = nil
    M:Timer(s, "flag:reset")
end

local function FlagMessage(s, action, id)
    if action == "reset" then
        ClearReset(s)
        ReturnFlags(s)
    elseif action == "capture" then
        ResetFlags(s, id == 1 and "H" or "A")
    elseif action == "take" then
        ClearReset(s)
        M:Flag(s, id, id == 1 and "H" or "A", false)
    elseif action == "drop" and not s.resetAt and not s.points[id].dropped then
        s.points[id].awaitClear = s.points[id].carrier ~= nil
        M:Flag(s, id, nil, true, s.now + 12)
    elseif action == "home" then
        M:Flag(s, id, nil, false)
    end
end

-- 只在首次观测和原生状态变化时同步。另一方刷新时，旧快照不能覆盖刚到的旗帜公告。
local function WarsongFlag(s, id, held)
    local p = s.points[id]
    if p.widgetHeld == held then return end
    if not held or not p.dropped then p.awaitClear = nil end
    p.widgetHeld = held
    if held then
        if not p.awaitClear then M:Flag(s, id, id == 1 and "H" or "A", false) end
    elseif p.carrier then
        -- 闪烁消失本身不足以区分掉旗、交旗和归还。
        UnknownFlag(s, p)
    elseif not p.ends and (not p.known or not p.unknown) then
        M:Flag(s, id, nil, false)
    end
end

local function Score(s)
    local a, h, limit, widget, stateA, stateH = API:Score(s.map)
    local oldA, oldH = s.scoreA, s.scoreH
    local comparable = s.ready and s.max == limit
    local side, delivery
    if s.map == "ds" and s.phase == "battle" and comparable then
        side = s.points[5].carrier or s.lostSide
        local delta = side == "A" and a - oldA or side == "H" and h - oldH
        if delta and delta > 50 then delivery = M:IsDeliveryGain(s, side, delta) end
    end
    M:Score(s, a, h, limit)
    s.scoreComparable = comparable and s.ready
    Set(s, "scoreWidget", s.ready and widget or nil)
    if s.map == "ws" then
        if not s.ready then return end
        if comparable and s.phase == "battle" then
            if a == oldA + 1 and h == oldH then ResetFlags(s, "A")
            elseif h == oldH + 1 and a == oldA then ResetFlags(s, "H") end
        end
        if not s.resetAt then
            WarsongFlag(s, 1, stateH == 2)
            WarsongFlag(s, 2, stateA == 2)
        end
        return
    end
    if not s.ready or not comparable then
        s.deliverySide, s.lostSide = nil, nil
        return
    end
    if delivery ~= nil then
        -- false 表示检测到异常跳分，但稳定据点不支持这个交旗分值。
        s.deliverySide, s.deliveryAt = delivery and side or false, s.scoreAt or s.now
    end
end

-- 两个控件的事件顺序不固定，等一个短窗口再合并。无可比比分时保持未知。
local function CentralFlag(s, carrier)
    local p = s.points[5]
    if carrier then
        if p.carrier ~= carrier then s.lostSide, s.deliverySide = nil, nil end
        M:Flag(s, 5, carrier, false)
    elseif p.carrier then
        if s.scoreComparable then s.lostSide, s.lostAt = p.carrier, s.pointsAt or s.now end
        UnknownFlag(s, p)
    elseif not s.lostSide and not p.ends and (not p.known or not p.unknown) then
        M:Flag(s, 5, nil, false)
    end
end

local function ResolveLoss(s)
    if not s.lostSide or s.now < s.lostAt + 0.5 then return end
    if s.scoreAt and s.scoreAt <= s.lostAt + 0.5 then return end
    local nearby = s.deliverySide ~= nil and abs(s.deliveryAt - s.lostAt) <= 0.5
    local scored = nearby and s.deliverySide == s.lostSide
    local ends = s.lostAt + (scored and 24 or 12)
    if s.ready and s.now < ends and (not nearby or scored) then
        M:Flag(s, 5, nil, not scored, ends)
    end
    s.lostSide, s.deliverySide = nil, nil
end

-- 地图新旧标记可能重叠，阿拉希计分栏也可能错峰。只短暂保留同一点的可信观测。
local function ReconcilePoint(s, p, code, row, remaining)
    local saved = p.dispute
    -- false 表示同一点出现了两种地图标记，nil 才表示没有地图来源。
    if code == false or (code and row and row ~= code) or (not code and not row) then
        if p.observed then
            saved = saved or {}
            p.dispute = saved
            saved.at, saved.poi, saved.row = s.now, code, row
            saved.observed, saved.known = true, p.known
            saved.owner, saved.ownerUnknown = p.owner, p.ownerUnknown
            saved.attack, saved.ends = p.attack, p.ends
            saved.deadline = remaining and remaining > 0 and remaining <= duration[s.map] and s.now + remaining or nil
        end
        return nil, p
    end
    if saved and saved.at then
        local at = saved.at
        if s.now - at <= .5 then
            if saved.poi and saved.row and (not code or not row) then return nil, p end
            local current = code or row
            local sameAttack = (current == 3 and saved.attack == "A") or (current == 4 and saved.attack == "H")
            if saved.poi == false or current == saved.poi or current == saved.row
                or (not saved.poi and not saved.row and sameAttack) then
                saved.at = nil
                return current, saved, at
            end
        end
        saved.at = nil
    end
    return code or row, p
end

-- 1/2 已占，3/4 争夺，5 中立（塔为已毁）。首次见到争夺不能补满整条。
local function Objective(s, p, code, remaining, row)
    local previous, started
    code, previous, started = ReconcilePoint(s, p, code, row, remaining)
    if s.map == "ab" then
        local attack = code == 3 and "A" or code == 4 and "H" or nil
        local unknown = attack and (not previous.known or previous.ownerUnknown or previous.owner == attack) or false
        if (p.ownerUnknown == true) ~= unknown then
            p.ownerUnknown, s.rev = unknown, s.rev + 1
        end
    end
    if not code then
        M:Point(s, p.id, nil)
    elseif code == 3 or code == 4 then
        local attack = code == 3 and "A" or "H"
        local owner = p.original or (previous.known and previous.owner or "N")
        if owner == attack then
            if p.original then
                p.observed = false
                return M:Point(s, p.id, nil)
            end
            owner = "N"
        end
        local ends = previous.attack == attack and previous.ends or nil
        local cap = duration[s.map]
        if remaining and remaining > 0 and remaining <= cap then
            local deadline = s.now + remaining
            if not ends or abs(deadline - ends) > 1 then ends = deadline end
        elseif started and previous.poi == code and previous.deadline then
            ends = previous.deadline
        elseif previous.observed and previous.attack ~= attack then
            ends = (started or s.now) + cap
        end
        M:Point(s, p.id, owner, attack, ends)
    elseif code == 5 and p.original then
        M:Point(s, p.id, p.original, nil, nil, true)
    else
        M:Point(s, p.id, code == 1 and "A" or code == 2 and "H" or "N")
    end
    p.observed = code and true or false
end

local function RowCode(i)
    if left[i] == 2 then return 1 end
    if right[i] == 2 then return 2 end
    if left[i] == 1 then return 3 end
    if right[i] == 1 then return 4 end
    return 5
end

local function Objectives(s)
    local map = s.map
    if map == "ws" then return end
    local icons = map ~= "av" and API:Icons(map, left, right)
    if map == "ab" or map == "av" then API:POIs(map, codes, seconds) end
    if map == "ds" then
        if icons then
            CentralFlag(s, left[5] == 1 and "A" or right[5] == 1 and "H" or nil)
        else
            s.lostSide, s.deliverySide = nil, nil
            if not s.points[5].ends then UnknownFlag(s, s.points[5]) end
        end
    end
    local anyPOI = false
    for i = 1, map == "ds" and 4 or #s.points do
        local code, remaining
        if map ~= "ds" then code, remaining = codes[i], seconds[i] end
        if code then anyPOI = true end
        local row = icons and RowCode(i)
        if map == "ds" then code = row end
        Objective(s, s.points[i], code, remaining, row)
    end
    if map == "av" then s.missingPOIs = not anyPOI end
end

local function Snapshot(s, score, points)
    BG.stats.snapshots = BG.stats.snapshots + 1
    -- 丢旗可能没有伴随比分事件。只有能对照前后公开比分时才区分交旗和掉落。
    if s.map == "ds" and points and s.points[5].carrier then score = true end
    if score and s.map ~= "av" then Score(s) end
    if points then Objectives(s) end
end

local function Release()
    local native = HUD.BattlegroundNative
    if native then native:Sync(nil, false) end
end

local function Hide()
    local view = HUD.BattlegroundView
    local owned = BG.ownsView
    BG.ownsView = nil
    if not owned or not view or view.design then return end
    local ui = HUD.DesignerUI
    if ui and ui.active and ui.designerMode == "battleground" and view.state ~= BG.state then return end
    if not view.state or view.state == BG.state then view:Hide() end
end

local function Paint(s)
    BG.ownsView = true
    BG.stats.renders = BG.stats.renders + 1
    return HUD.BattlegroundView:Render(s, BG.layout, false) == true
end

local function WantsScore(layout)
    return layout.replace == true and layout.points ~= false and layout.info.enabled ~= false and layout.info.alpha ~= 0
end

local function Draw(s, changed, verify)
    if not changed and not verify then return end
    local native, layout, complete = HUD.BattlegroundNative, BG.layout, BG.complete
    if changed then BG.complete = Paint(s) end
    if not native or (not verify and s.drawnRev == s.rev and complete == BG.complete) then return end
    -- 暗矛保留独立的开门隐藏规则。阿拉希跟随美化开关。
    if M:HideOpeningScore(s) and (s.map == "ds" or WantsScore(layout)) then
        native:Sync(s, true)
        return
    end
    local claim = BG.complete and WantsScore(layout)
        and s.ready and s.scoreWidget ~= nil and (s.phase == "result" or s.objectivesReady)
    local before = native:IsReplaced()
    if claim then native:Sync(s, true) else Release() end
    -- 先备好替代内容，接管状态切换后再同步实际可见性。
    if before ~= native:IsReplaced() then
        BG.complete = Paint(s)
    end
    -- 内容就绪不代表框体已经显示。仅开门倒计时内允许临时同时收起两栏。
    if native:IsReplaced() and (not BG.complete or (s.phase ~= "ready" and not HUD.BattlegroundView:IsInfoShown(s))) then
        Release()
    end
end

local function Disarm()
    if not BG.due then return end
    BG.due = nil
    YUI.Monitor:CancelTask(BG, task)
end

local function Leave()
    Disarm()
    BG.entryAttempt = nil
    if BG.room then YUI.Event:OffOwner(BG.room) end
    BG.room = nil
    Release()
    Hide()
    BG.state, BG.complete = nil, nil
end

local function Suspend()
    local hadLayout = BG.layout ~= nil
    BG.listening, BG.away, BG.ended, BG.layout = nil, nil, nil, nil
    if YUI.Event then YUI.Event:OffOwner(BG) end
    Leave()
    if hadLayout and HUD.LayoutBridge and HUD.LayoutBridge.SyncBattlegroundAnchors then
        HUD.LayoutBridge:SyncBattlegroundAnchors(nil)
    end
end

local function Guard(fn, ...)
    local ok, err = pcall(fn, ...)
    if ok then return true end
    BG.stats.faults = BG.stats.faults + 1
    -- 即使绘制或原生桥本身出错，也独立清理两个视图及事件、任务。
    BG.started = nil
    pcall(Suspend)
    pcall(Release)
    pcall(Hide)
    BG.state, BG.room = nil, nil
    return nil, err
end

function BG:Stop()
    self.started = nil
    return Guard(Suspend)
end

local Handle
local function Wake(owner, key, now)
    if owner ~= BG or key ~= task or not BG.due or now < BG.due or not BG.listening then return end
    BG.due = nil
    BG.stats.wakes = BG.stats.wakes + 1
    Guard(Handle, "wake", now)
end

local function Arm(at)
    if not at then return Disarm() end
    if BG.due and BG.due <= at then return end
    assert(YUI.Monitor:ScheduleTask(BG, task, at, Wake))
    BG.due = at
end

-- 事件快照合并、图标/条读秒、关联交旗共用一个截止任务。不从时钟轮询控件。
local function Schedule(s)
    local layout, now, first = BG.layout, s.now, s.timers[1]
    local due = first and first.ends or math.huge
    if s.pending then due = min(due, s.pending) end
    if s.widgetCheck then due = min(due, s.widgetCheck) end
    if s.startAt then due = min(due, s.gateCheck or s.startAt, s.startAt) end
    if s.lostSide and s.lostAt + 0.5 > now then due = min(due, s.lostAt + 0.5) end
    local info = layout.info.enabled and s.phase == "battle"
        and (s.map == "av" or HUD.BattlegroundNative and HUD.BattlegroundNative:IsReplaced())
    local pace, tagAt
    if first then
        for i = 1, #s.timers do
            local t = s.timers[i]
            if layout.timers.enabled and M:ShowTimer(layout, t.kind) then
                pace = layout.style == "axis" and t.ends - now > 30 and min(1, t.ends - now - 30) or 0.1
                break
            elseif not tagAt and info and layout.points ~= false and t.kind == "capture"
                and s.points[t.point] and s.points[t.point].kind ~= "grave" then
                pace = 1
                -- 与最先到期的据点图标同步，避免沿用比分刷新的时刻而晚跳一秒。
                tagAt = t.ends - math.ceil(t.ends - now) + 1
            end
        end
    end
    -- 资源预测只在相邻两次计分之间走秒，超过最长一跳就等新观测。
    if not pace and info and layout.forecast ~= false and s.ready and (s.map == "ab" or s.map == "ds")
        and now < max(s.anchorA, s.anchorH) + (s.map == "ab" and 12 or 2)
        and M:Predict(s) then pace = 1 end
    if pace then
        if tagAt and pace == 1 then
            s.paintAt = tagAt
        elseif not s.paintAt or s.pace ~= pace or s.paintAt <= now then
            s.paintAt = now + pace
        end
        due = min(due, s.paintAt)
    else
        s.paintAt = nil
    end
    s.pace = pace
    Arm(due < math.huge and due or nil)
end

local function Flush(s, score, points)
    s.pending, s.needScore, s.needPoints = nil, nil, nil
    Snapshot(s, score, points)
    s.scoreAt, s.pointsAt = nil, nil
end

local function ClearGate(s, pending)
    s.startAt, s.gateCheck, s.gateTotal, s.gatePending = nil, nil, nil, pending
    Set(s, "preparing", false)
    M:Timer(s, "start")
end

local function ConfirmGate(s)
    ClearGate(s)
    if s.phase == "battle" then return end
    local phase = API:Phase()
    if phase == nil and s.activeEvent then return end
    if phase ~= "battle" then s.activeEvent, s.gatePending = nil, true end
    Set(s, "phase", phase == "battle" and "battle" or "ready")
end

local function Advance(s, now)
    M:Tick(s, now)
    if s.phase == "invite" and not s.timers[1] then
        Leave()
        return false
    end
    if s.startAt and now >= s.startAt then
        ConfirmGate(s)
    elseif s.gateCheck and now >= s.gateCheck then
        s.gateCheck = nil
        if API:HasGateTimer() then
            M:Timer(s, "start")
        else
            M:Timer(s, "start", HUD:T("bg.runtime.start"), s.team, s.startAt, s.gateTotal, "start")
        end
    end
    if s.resetAt and now >= s.resetAt then
        s.resetAt = nil
        for i = 1, 2 do UnknownFlag(s, s.points[i]) end
    end
    return true
end

-- 开门通知可能先于阶段切换。等待确认期间保留原生栏，补查耗尽后只等事件。
local function PendingCheck(s, native)
    if s.phase == "ready" then
        if s.gatePending then return "gate" end
        if not s.preparing then
            if not s.waitingForStart then return "entry" end
            return
        end
    elseif s.phase ~= "battle" then
        return
    end
    if s.map == "av" then
        if s.phase == "battle" and s.missingPOIs then return "pois" end
    elseif native and (WantsScore(BG.layout) or (s.map == "ds" and s.preparing)) then
        return s.phase
    end
end

local function Present(s, force, verify)
    ResolveLoss(s)
    Set(s, "objectivesReady", M:CanDisplayObjectives(s))
    local changed = force or s.drawnRev ~= s.rev
    local native = HUD.BattlegroundNative
    local owned = native and native:IsReplaced()
    Draw(s, changed, verify)
    s.drawnRev = s.rev
    -- 进入准备、开战及已接管后失效各自允许有限补查。重复通知不能延长或重启补查。
    local phase = PendingCheck(s, native)
    local replaced = native and native:IsReplaced()
    if phase ~= s.checkedPhase or (owned and not replaced) then
        s.checkedPhase, s.widgetTry, s.widgetCheck = phase, phase and 1 or nil, nil
    end
    if replaced and phase == s.phase then
        s.widgetTry, s.widgetCheck = nil, nil
    elseif s.widgetTry and not s.widgetCheck then
        local delay = entryDelays[s.widgetTry]
        if delay then s.widgetCheck = s.now + delay else s.widgetTry = nil end
    end
    Schedule(s)
end

local function OnEvent(owner, event, ...)
    if not BG.listening or (owner ~= BG and owner ~= BG.room) then return end
    Guard(Handle, event, ...)
end

local function Bind(owner, list)
    owner.OnEvent = OnEvent
    for i = 1, #list do YUI.Event:On(list[i], "OnEvent", owner, options) end
end

local function Join(map, now)
    local s = M:New(map, now, API:Team())
    s.phase = "ready"
    BG.state, BG.room = s, {}
    for i = 1, #s.points do
        local p = s.points[i]
        if p.kind == "tower" then p.original = p.owner end
    end
    Bind(BG.room, match)
    if map ~= "av" then Bind(BG.room, widgets) end
    if map == "av" or map == "ab" then YUI.Event:On("AREA_POIS_UPDATED", "OnEvent", BG.room, options) end
    if map == "av" then YUI.Event:On("CHAT_MSG_MONSTER_YELL", "OnEvent", BG.room, options) end
    if map == "ws" then
        YUI.Event:On("CHAT_MSG_BG_SYSTEM_ALLIANCE", "OnEvent", BG.room, options)
        YUI.Event:On("CHAT_MSG_BG_SYSTEM_HORDE", "OnEvent", BG.room, options)
    end
    return s
end

local function Battle(s)
    ClearGate(s)
    Set(s, "phase", "battle")
end

-- 结算面板出现时玩家仍在战场。停掉实战订阅和计时，只跟踪最终比分及原生控件复用。
local function Finish(map, force)
    BG.ended = map
    local layout, native = BG.layout, HUD.BattlegroundNative
    if map == "av" or not native or not WantsScore(layout) then return Leave() end
    local now = API:Now()
    if not now then return Leave() end
    local s = BG.state
    if not s or s.map ~= map or s.phase ~= "result" then
        if s and s.map ~= map then Leave() end
        Disarm()
        BG.entryAttempt = nil
        if BG.room then YUI.Event:OffOwner(BG.room) end
        s = M:New(map, now, API:Team())
        s.phase, s.resultTry = "result", 1
        BG.state, BG.room = s, {}
        Bind(BG.room, widgets)
    end
    -- 终场事件可能先于最后一次加分。直接读双方比分，不推算胜负或启动旗帜计时。
    local a, h, limit, id = API:Score(map)
    M:Score(s, a, h, limit)
    Set(s, "scoreWidget", s.ready and id or nil)
    Draw(s, force or s.drawnRev ~= s.rev, true)
    s.drawnRev = s.rev
    if not BG.due and entryDelays[s.resultTry] and (not native:IsReplaced()
        or (s.scoreA < s.max and s.scoreH < s.max)) then
        Arm(now + entryDelays[s.resultTry])
        s.resultTry = s.resultTry + 1
    end
end

-- 入场信息可能分帧就绪，复用现有任务，失败三次后仅等正常事件。
local function RetryEntry(conflictingWinner)
    -- 胜方仍可能属于上一场，但已读到开战阶段，不能在补查后沿用旧倒计时。
    if conflictingWinner and BG.state and BG.state.phase == "ready" then ClearGate(BG.state, true) end
    if not BG.entryAttempt then
        -- 场内短暂丢失地图时先让位，保留本场的绝对截止时间。重新确认身份前不接收局内快照。
        Disarm()
        Release()
        Hide()
        BG.complete = nil
    elseif BG.due then return end
    local nextAttempt = (BG.entryAttempt or 0) + 1
    local delay = entryDelays[nextAttempt]
    local now = delay and API:Now()
    if not now then
        if BG.state then Leave() end
        BG.entryAttempt = #entryDelays
        return
    end
    BG.entryAttempt = nextAttempt
    Arm(now + delay)
end

local function Context(force)
    local map, blocked, pending = API:Context()
    local s = BG.state
    if pending then
        if not BG.ended or s then RetryEntry() end
        return
    end
    if BG.ended and BG.ended ~= map then BG.ended = nil end
    local phase, conflictingWinner, preparing
    if map and map ~= BG.ended then
        phase, conflictingWinner, preparing = API:Phase()
        if conflictingWinner then return RetryEntry(conflictingWinner) end
    end
    if BG.entryAttempt then
        Disarm()
        BG.entryAttempt = nil
        force = true
    end
    if map then
        if map == BG.ended or phase == "end" then return Finish(map, force) end
        local now = API:Now()
        if not now then return Leave() end
        if not s or s.map ~= map or s.phase == "invite" or s.phase == "result" then
            if s then Leave() end
            s = Join(map, now)
        else
            Advance(s, now)
            Set(s, "team", API:Team() or "N")
        end
        if phase == "battle" then
            Battle(s)
        elseif phase or not s.activeEvent then
            s.activeEvent = nil
            -- 阶段本身没有截止时间。只有 Gate 收到有效倒计时才允许临时隐藏零比分。
            s.waitingForStart = preparing
            if s.phase == "battle" then s.gatePending = true end
            Set(s, "phase", "ready")
        end
        -- 地图恢复时可能已经错过原定的控件补查。本次完整读取可抵一次，不能再提交过期任务。
        if s.widgetCheck and now >= s.widgetCheck then
            s.widgetTry, s.widgetCheck = s.widgetTry + 1, nil
        end
        Flush(s, true, true)
        Present(s, force, true)
        return
    end
    local invite, remaining, slot
    if not blocked then invite, remaining, slot = API:Invite() end
    if not invite then
        if s then Leave() end
        return
    end
    local now = API:Now()
    if not now then return Leave() end
    if not s or s.phase ~= "invite" or s.map ~= invite or s.slot ~= slot then
        if s then Leave() end
        s = M:New(invite, now, API:Team())
        s.phase, s.slot, s.total = "invite", slot, remaining
        BG.state = s
    else
        M:Tick(s, now)
    end
    Countdown(s, "invite", M:MapName(invite), s.team, remaining, s.total, "invite")
    Present(s, force)
end

local function Gate(s, remaining, total)
    if not remaining or s.phase == "battle" or s.gatePending then return end
    if remaining == 0 then return ConfirmGate(s) end
    s.activeEvent = nil
    Set(s, "phase", "ready")
    Set(s, "preparing", true)
    local ends = s.now + remaining
    if not s.startAt or abs(s.startAt - ends) > 1 then s.startAt = ends end
    -- 同一事件的原生监听可能后执行。合并短时间内的通知，不按读秒频率查询原生栏。
    s.gateTotal = total or 120
    s.gateCheck = s.gateCheck or s.now + 0.03
end

local function Notice(s, event, text)
    local action, value = API:Notice(s.map, event, text)
    if action == "start" then
        if not s.startAt or s.now + value < s.startAt - 1 then Gate(s, value) end
    elseif action == "boss" then
        local key = "boss:" .. value
        if not Timer(s, key) then
            M:Timer(s, key, HUD:T("bg.model.timer.boss." .. value), value, s.now + 600, 600, "boss")
        end
    elseif action and s.map == "ws" then
        FlagMessage(s, action, value)
    end
end

function Handle(event, a, b, c)
    if HUD.DesignerUI and HUD.DesignerUI.active then return Suspend() end
    if event == "PLAYER_LEAVING_WORLD" then
        BG.away, BG.ended = true, nil
        return Leave()
    end
    if event == "PLAYER_ENTERING_WORLD" then BG.away, BG.ended = nil, nil end
    if BG.away then return end
    if event == "wake" and BG.entryAttempt then return Context(false) end
    if event == "UPDATE_BATTLEFIELD_STATUS" or event == "PLAYER_ENTERING_WORLD"
        or event == "ZONE_CHANGED_NEW_AREA" or event == "PVP_MATCH_STATE_CHANGED" then
        return Context(false)
    end
    local s = BG.state
    if not s then return end
    if BG.entryAttempt and s.phase == "result" then return end
    if s.phase == "result" then
        if event == "wake" then return Finish(s.map) end
        if event == "UPDATE_ALL_UI_WIDGETS" or (event == "UPDATE_UI_WIDGET" and API:Widget(s.map, a)) then
            local now = API:Now()
            if now then Arm(now + 0.03) end
        end
        return
    end
    if event == "wake" and s.widgetCheck and a >= s.widgetCheck then return Context(false) end
    if event == "PVP_MATCH_COMPLETE" or event == "PVP_MATCH_INACTIVE" then
        local map, _, pending = API:Context()
        if map ~= s.map then
            BG.ended = s.map
            if pending and s.map ~= "av" and WantsScore(BG.layout) then return RetryEntry() end
            return Leave()
        end
        return Finish(s.map)
    end
    if BG.entryAttempt then
        -- 身份待核实时不接管新数据，但必须让已到达的开门信号终止旧的隐藏。
        if s.phase == "ready" and (event == "PVP_MATCH_ACTIVE"
            or (event == "STOP_TIMER_OF_TYPE" and API:Gate(a, 0) == 0)
            or (event == "START_TIMER" and API:Gate(a, b, c) == 0)) then
            ClearGate(s, true)
        end
        return
    end
    if event == "UPDATE_UI_WIDGET" or event == "UPDATE_ALL_UI_WIDGETS" or event == "AREA_POIS_UPDATED" then
        local change
        if event == "UPDATE_UI_WIDGET" then
            change = API:Widget(s.map, a)
            if not change then return end
        end
        local at = API:Now()
        if event == "UPDATE_ALL_UI_WIDGETS" or change == "score" then
            s.needScore = true
            if s.map == "ds" then s.scoreAt = s.scoreAt or at end
        end
        if change ~= "score" then
            s.needPoints = true
            if s.map == "ds" then s.pointsAt = s.pointsAt or at end
        end
        if not s.pending then
            s.pending = at + 0.03
            Arm(s.pending)
        end
        return
    end
    local now = event == "wake" and a or API:Now()
    if not now then return Leave() end
    local wasReady = s.phase == "ready"
    if not Advance(s, now) then return end
    -- 进度控件和地图标记按已有窗口合并。只在等待开战时借用局内事件重新确认阶段，
    -- 不从倒计时的绘制唤醒查询。转入实战后在下方统一补齐双方比分和目标。
    if s.phase == "ready" and event ~= "PVP_MATCH_ACTIVE" and event ~= "STOP_TIMER_OF_TYPE"
        and (event ~= "wake" or s.pending and s.pending <= now) then
        local phase, conflictingWinner = API:Phase()
        if conflictingWinner then return RetryEntry(conflictingWinner) end
        if phase == "end" then return Finish(s.map) end
        if phase == "battle" then Battle(s) end
    end
    local verify
    if event == "wake" then
        if s.pending and s.pending <= now and not (wasReady and s.phase == "battle") then
            Flush(s, s.needScore, s.needPoints)
            verify = true
        end
    elseif event == "PVP_MATCH_ACTIVE" then
        local phase, conflictingWinner = API:Phase()
        if conflictingWinner then return RetryEntry(conflictingWinner) end
        if phase == "end" then return Finish(s.map) end
        if phase == "ready" then
            ClearGate(s, true)
            return Context(false)
        end
        s.activeEvent = true
        Battle(s)
        Flush(s, true, true)
    elseif event == "START_TIMER" then
        Gate(s, API:Gate(a, b, c))
    elseif event == "STOP_TIMER_OF_TYPE" then
        if API:Gate(a, 0) == 0 then ConfirmGate(s) end
    elseif event == "AREA_SPIRIT_HEALER_IN_RANGE" then
        Countdown(s, "res", HUD:T("bg.runtime.res"), s.team, API:Spirit(), 31.5, "res")
    elseif event == "AREA_SPIRIT_HEALER_OUT_OF_RANGE" or event == "PLAYER_UNGHOST" or event == "PLAYER_ALIVE" then
        M:Timer(s, "res")
    else
        Notice(s, event, a)
    end
    -- 只有倒计时到点或停止信号，缺少开战事件时也要重新读取开门后的比分和目标。
    if wasReady and s.phase == "battle" and event ~= "PVP_MATCH_ACTIVE" then
        Flush(s, true, true)
        verify = true
    end
    Present(s, s.paintAt and s.paintAt <= now, verify)
end

local function Refresh()
    Release()
    if not HUD:IsBattlegroundEnabled() or (HUD.IsEnabled and not HUD:IsEnabled()) then return BG:Stop() end
    if HUD.DesignerUI and HUD.DesignerUI.active then return Suspend() end
    BG.layout = HUD.BattlegroundSettings:Get(false)
    if HUD.LayoutBridge and HUD.LayoutBridge.SyncBattlegroundAnchors then
        HUD.LayoutBridge:SyncBattlegroundAnchors(BG.layout)
    end
    if not BG.listening then
        BG.listening = true
        Bind(BG, home)
    end
    if not BG.away then Context(true) end
end

function BG:Refresh()
    if not self.started then return true end
    return Guard(Refresh)
end

function BG:Start()
    if self.started and self.listening then return true end
    self.started = true
    return self:Refresh()
end
