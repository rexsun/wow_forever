local ADDON, ns = ...
local YUI = _G.YUI or ns
local A = YUI and YUI.RaidBuffAssistant
if not A then return end

local Event, Security, Unit = YUI.Event, YUI.API.Security, YUI.API.Unit
local basic, checks, dirty = {}, {}, {}
local listening, watching, pending, wake, wakeAt, clock
local roster, force, learn, replan, retries, saved
local ready, lastReady
local completePlan
local basicEvents = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
local checkEvents = { "READY_CHECK", "UNIT_AURA", "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_PHASE", "UNIT_IN_RANGE_UPDATE",
    "PLAYER_TALENT_UPDATE", "SPELLS_CHANGED", "PLAYER_ROLES_ASSIGNED", "PLAYER_ALIVE", "PLAYER_UNGHOST" }

local function Locked()
    return Security.SafeBoolean(Security.InCombatLockdown()) ~= false
end

local function InBattleground()
    local inside, kind = IsInInstance()
    return inside and kind == "pvp"
end

local function Visible()
    if not A.active or A.inBattleground or Locked() then return false end
    local mode = A.cfg.visibility
    if mode == "always" or A.editLayout then return true end
    if mode == "group" then return IsInGroup() end
    if not IsInRaid() then return false end
    if mode == "raid" then return true end
    -- 黑石塔等地下城允许团队进入。队伍类型与副本分类分别判断。
    local inside, kind = IsInInstance()
    return inside and (kind == "raid" or (mode == "instance" and kind == "party"))
end

local function Tick()
    clock = nil
    if not A.showing then return end
    A.now = GetTime()
    A.stats.clockUpdates = A.stats.clockUpdates + 1
    A:UpdateClock()
    if A.clockWanted then A:RequestClock(true) end
end

function A:RequestClock(wanted)
    self.clockWanted = wanted
    if not wanted or not self.showing then
        if clock then clock:Cancel(); clock = nil end
    elseif not clock then
        clock = C_Timer.NewTimer(1, Tick)
    end
end

function A:Refresh(aurasOnly)
    if not self.showing then return end
    self.stats.refreshes = self.stats.refreshes + 1
    self:Render(aurasOnly)
end

-- 临期、到期、就位摘要消失共用最近一次唤醒，不为摘要创建轮询或额外定时器。
local Schedule
local function Deadline()
    wake, wakeAt = nil, nil
    if not A.showing then return end
    A.now = GetTime()
    if A.readyUntil and A.readyUntil <= A.now then A:HideReady() end
    if A.deadline and A.deadline <= A.now then A:UpdateState("auras") else Schedule() end
end

Schedule = function()
    local due = A.deadline
    if A.readyUntil and (not due or A.readyUntil < due) then due = A.readyUntil end
    if wakeAt == due then return end
    if wake then wake:Cancel(); wake = nil end
    wakeAt = due
    if due then wake = C_Timer.NewTimer(math.max(0.03, due - GetTime()), Deadline) end
end

function A:ShowReady()
    if not self.showing then return end
    self.readyUntil = GetTime() + 8
    self:DrawReady()
    Schedule()
end

function A:ReadyOptionChanged()
    if self.cfg.readyCheck == false then
        ready = false
        self:HideReady()
        if self.showing then Schedule() end
    end
end

function A:UpdateState(change)
    if not self.showing then return end
    self.now = GetTime()
    -- 若另一种增益的唤醒已到，先处理阶段变化，不能被同帧的续时掩盖。
    local retime = change == "retime" and (not self.deadline or self.now < self.deadline)
    if retime then
        self:Retime()
    else
        local aurasOnly = change == "auras" or change == "retime"
        self:Summarize(aurasOnly)
        self:Refresh(aurasOnly)
        if self.readyUntil then self:DrawReady() end
    end
    Schedule()
end

local function ClearTeam()
    if not saved then
        completePlan = nil
        A:StopSync(true)
    end
    A.members, A.byId, A.byUnit = {}, {}, {}
    A.incomplete, A.knightDrafts = false, nil
    A.live, A.draft, A.me, A.published, A.edit = nil, nil, nil, false, false
end

local function Suspend()
    if watching then Event:OffOwner(checks); watching = false end
    A:StopSync()
    if pending then pending:Cancel(); pending = nil end
    if wake then wake:Cancel(); wake, wakeAt = nil, nil end
    A:RequestClock(false)
    roster, force, learn, replan, retries = false, false, false, false, 0
    ready, lastReady = false, nil
    wipe(dirty)
    if A.showing then
        A.showing = false
        A:HideView()
        A.anchor:Hide()
    end
end

local function Rebuild()
    -- 名单不完整期间只展示临时分工。等完整名单回来，再按真实的离队、换人情况校验原方案。
    if A.incomplete then
        A:StopSync()
        if A.live and not completePlan then
            completePlan = { live = A.live, draft = A.draft, published = A.published }
        end
        A.live = A:BuildPlan(A.live, false)
        A.draft, A.published = CopyTable(A.live), false
        return
    end
    if completePlan then
        A.live, A.draft, A.published = completePlan.live, completePlan.draft, completePlan.published
        completePlan = nil
    end
    local previous, draft = A.live, A.draft
    local regularEdited = draft and not A:EqualPlan(draft, previous, "regular", true)
    local blessEdited = draft and not A:EqualPlan(draft, previous, "bless", true)
    local valid = A.published and previous and A:ValidatePlan(previous)
    -- 两页分别发布。常规分工保留手动留空，新到的职业只填原本无人可加的项目。
    local issued = previous and previous.blessPublished
    local autoBless = not issued and (not valid or #previous.knights < 3)
    local plan = A:BuildPlan(previous, autoBless, nil, true)
    if previous and previous.vacant then
        plan.vacant = previous.vacant
        for key in pairs(plan.vacant) do plan.regular[key], plan.pins[key] = nil, nil end
    end
    if valid then
        for key, id in pairs(previous.regular) do plan.regular[key] = id end
        if #plan.knights == #previous.knights then plan.knights, plan.rows = previous.knights, previous.rows end
    end
    if not valid or not A:EqualPlan(previous, plan, nil, true) then
        if issued then plan.blessPublished = A:EqualPlan(previous, plan, "bless", true) end
        A.live = plan
        if A.published then
            A.published = false
            if A.edit and (issued or not A:EqualPlan(previous, plan, "regular")) then
                A:Notify(A.L.changed)
            end
        end
    end
    if draft and A.edit and (regularEdited or blessEdited) then
        local nextDraft = A:BuildPlan(draft, false, nil, true)
        if regularEdited then
            -- 既保留新清空的格子，也保留已发布的留空。不阻止手动重新指定负责人。
            for _, key in ipairs(A.keys) do
                if not draft.regular[key] and (previous.regular[key] or (previous.vacant and previous.vacant[key])) then
                    nextDraft.regular[key], nextDraft.pins[key] = nil, nil
                end
            end
        else
            nextDraft.regular, nextDraft.pins = CopyTable(A.live.regular), CopyTable(A.live.pins)
        end
        if not blessEdited then
            nextDraft.knights, nextDraft.rows = CopyTable(A.live.knights), CopyTable(A.live.rows)
        end
        A.draft = nextDraft
    else
        A.draft = CopyTable(A.live)
    end
end

local Flush
local function Queue(delay)
    if not pending then pending = C_Timer.NewTimer(delay or 0.16, Flush) end
end

function A:AcceptSkills(id, skills, spec, boosts)
    local m = self.byId[id]
    if not watching or self.preview or not m or m.me or not m.online or Locked() then return end
    local changed = m.spec ~= spec
    for _, key in ipairs(self.keys) do
        if skills[key] ~= m.skills[key] or boosts[key] ~= m.boosts[key] then changed = true end
    end
    if changed then
        m.skills, m.spec, m.boosts, replan = skills, spec, boosts, true
        Queue(0.25)
    end
end

function A:AcceptPlan(plan, sender)
    if not watching or self.preview or self.incomplete or Locked() or not self:IsOfficer(self.byId[sender])
        or not self:ValidatePlan(plan) then return false end
    local draft = CopyTable(plan)
    -- 另一名助理只改了一页时，另一页尚未发布的选择和锁定仍归本机。
    if self.edit and self.draft then
        if self:EqualPlan(plan, self.live, "regular", true) then
            draft.regular, draft.pins = self.draft.regular, self.draft.pins
        end
        if self:EqualPlan(plan, self.live, "bless", true) then
            draft.knights, draft.rows = self.draft.knights, self.draft.rows
        end
    end
    self:RememberVacancies(plan)
    self.live, self.draft, self.published = plan, draft, true
    self:UpdateState()
    self:Notify(self.L.received:format(self.byId[sender].name))
    return true
end

local function OnCheck(event, unit, update)
    if not watching then return end
    A.stats.events = A.stats.events + 1
    if event == "READY_CHECK" then
        -- 不读取受限的发起人和时长，也不订阅每名成员的确认事件。
        if ready or A.cfg.readyCheck == false or A.editLayout or Locked() or not IsInGroup() then return end
        if lastReady and GetTime() - lastReady < 2 then return end
        ready, roster = true, true
    elseif event == "PLAYER_TALENT_UPDATE" or event == "SPELLS_CHANGED" then
        roster, learn = true, true
    elseif event == "UNIT_CONNECTION" or event == "PLAYER_ROLES_ASSIGNED" then
        roster = true
    else
        if event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then unit = "player" end
        if Security.IsSecretValue(unit) then return end
        local m = A.byUnit[unit]
        if not m or dirty[m] == true or force then return end
        local change = true
        if event == "UNIT_AURA" then
            change = A:Relevant(m, update)
            if not change then return end
        end
        -- 同一批次的后续通知仍需合并，防止更新后又被移除或换成另一种增益。
        if dirty[m] then
            if dirty[m] ~= change then dirty[m] = true end
            return
        end
        dirty[m] = change
    end
    Queue()
end

Flush = function()
    pending = nil
    if A.preview then return end
    if not Visible() then
        Suspend()
        if not IsInGroup() then ClearTeam() end
        return
    end
    -- 单人编辑只需要图标和尺寸，不为它读名单、扫光环或开启同步。
    if A.editLayout and not watching then
        if not A.showing then
            A.showing = true
            A:Mount(false)
        end
        A:RefreshStrip()
        return
    end
    local start = not watching
    local changed, incomplete = false, false
    A.now = GetTime()
    if start or roster then
        changed, incomplete = A:ReadRoster(learn or start)
        roster, learn = false, false
        if incomplete and retries < 3 then
            retries, roster = retries + 1, true
            Queue(0.5)
        elseif not incomplete then
            retries = 0
        end
        if not A.byId[A.me] then
            if watching then
                local count, retry = retries, roster
                Suspend()
                if retry then
                    retries, roster = count, true
                    Queue(0.5)
                end
            end
            return
        end
    end
    if start then
        A:PrepareAnchor()
        watching, A.showing = true, true
        A:Mount(false)
        for _, event in ipairs(checkEvents) do Event:On(event, OnCheck, checks) end
    end
    if start or changed or replan then Rebuild() end
    local checking = ready and not incomplete and not A.editLayout and IsInGroup()
    ready = ready and incomplete and roster
    local rebuild = start or changed or force or replan
    local full = start or changed or force or checking
    local redraw, retime = rebuild, false
    if full or next(dirty) then
        local canRead = Unit.CanConfirmAuraAbsence()
        for _, m in ipairs(A.members) do
            if full or dirty[m] then
                local result = A:Scan(m, canRead, full or dirty[m])
                if result == true then redraw = true
                elseif result == "retime" then retime = true end
            end
        end
    end
    wipe(dirty)
    force, replan = false, false
    if rebuild then
        -- 技能补报可能让同步队列中的计划立即生效。AcceptPlan 已经汇总并绘制新方案。
        local beforeSync = A.live
        A:StartSync()
        if A.live == beforeSync then A:UpdateState() end
    elseif redraw then A:UpdateState("auras")
    elseif retime then A:UpdateState("retime")
    elseif checking and A.deadline and A.deadline <= A.now then A:UpdateState("auras") end
    if checking then
        lastReady = A.now
        A.stats.readyChecks = A.stats.readyChecks + 1
        A:ShowReady()
    end
end

function A:Check(silent)
    if self.preview then
        self:UpdateState()
    elseif self.active then
        if pending then pending:Cancel(); pending = nil end
        force, learn, roster = true, true, true
        Flush()
    end
    if self.showing and not silent then
        local confirmed = 0
        for _, m in ipairs(self.members) do
            local complete = m.online and not m.dead and (m.known or m.partial)
            if complete then
                for _, key in ipairs(self.visibleKeys) do
                    if self:Condition(m, key) == "unknown" then complete = false break end
                end
            end
            if complete then confirmed = confirmed + 1 end
        end
        self:Notify(self.L.checked:format(confirmed, #self.members))
    end
end

function A:SetLayoutPreview(enabled)
    if self.inBattleground then return end
    self.editLayout = enabled
    if self.preview then return self:TogglePreview() end
    -- 团队中沿用真实的监控和分工，不因开关编辑器重新分配或发包。
    if watching and Visible() then
        if enabled then self:HideView() end
        -- 即使图标数未变，进出编辑时也要重新解析模拟锚点与真实锚点。
        self:RefreshStrip(true)
        return
    end
    if not enabled and not watching and self.showing then Suspend() end
    self:Check(true)
end

local function Restore()
    if not saved then return end
    local leftGroup = saved.grouped and not IsInGroup()
    A.preview, A.inlinePreview = false, false
    if A.previewFrame then A.previewFrame:Hide() end
    A.members, A.byId, A.byUnit = saved.members, saved.byId, saved.byUnit
    A.incomplete, A.knightDrafts = saved.incomplete, saved.knightDrafts
    A.live, A.draft, A.me, A.published, A.edit = saved.live, saved.draft, saved.me, saved.published, saved.edit
    saved = nil
    if leftGroup then ClearTeam() end
    A:Mount(false)
end

local function Unlisten()
    if listening then Event:OffOwner(basic); listening = false end
end

local function Change(event)
    -- 战场准备阶段也无法可靠判缺。只在转区时重判，进场立即取消已排队的检查和同步。
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        A.inBattleground = InBattleground()
    elseif A.inBattleground then
        if event == "GROUP_ROSTER_UPDATE" and A.me and not IsInGroup() then ClearTeam() end
        return
    end
    if A.inBattleground or event == "PLAYER_REGEN_DISABLED" then
        if A.inBattleground then A.editLayout = false end
        Suspend()
        Restore()
        if not A.active then Unlisten() end
    elseif A.preview then
        if event == "GROUP_ROSTER_UPDATE" and saved.grouped ~= IsInGroup() then A:TogglePreview() end
    elseif A.editLayout and A.showing and not watching then
        -- 静态预览不跟随名单伸缩。真正退队仍需丢弃上次的分工。
        if event == "GROUP_ROSTER_UPDATE" and A.me and not IsInGroup() then ClearTeam() end
    else
        if event == "GROUP_ROSTER_UPDATE" then
            if not IsInGroup() then
                Suspend()
                ClearTeam()
            end
            if not watching and not Visible() then return end
        else
            force = true
        end
        roster = true
        Queue()
    end
end

local function Listen()
    if listening then return end
    A.inBattleground = InBattleground()
    listening = true
    for _, event in ipairs(basicEvents) do Event:On(event, Change, basic) end
end

function A:TogglePreview(expanded)
    if self.preview then
        Suspend()
        Restore()
        if self.active then self:Check(true) else Unlisten() end
        return
    end
    if Locked() or self.editLayout or InBattleground() then return self:Notify(self.L.busy) end
    self:Config()
    self:PrepareAnchor()
    Suspend()
    Listen()
    saved = { members = self.members, byId = self.byId, byUnit = self.byUnit, me = self.me, incomplete = self.incomplete,
        live = self.live, draft = self.draft, published = self.published, edit = self.edit, grouped = IsInGroup(),
        knightDrafts = self.knightDrafts }
    ClearTeam()
    self.preview, self.showing, self.now = true, true, GetTime()
    self.inlinePreview = self.previewDock ~= nil and not expanded
    self:StartDemo()
    self:Mount(true)
    self:UpdateState()
    if not self.inlinePreview then self:OpenBlessings() end
end

function A:Activate(enabled)
    Suspend()
    Restore()
    Unlisten()
    ClearTeam()
    self.active = enabled == true
    if self.active then
        self:Config()
        self:PrepareAnchor()
        Listen()
        self:Check(true)
    elseif self.anchor and not Locked() then
        self:RefreshLayout()
    end
end

function A:GetStats()
    local sync = self:SyncStats()
    return { active = self.active, preview = self.preview, visible = self.showing == true,
        listeners = (listening and #basicEvents or 0) + (watching and #checkEvents or 0) + sync.listeners,
        timers = (clock and 1 or 0) + (wake and 1 or 0) + (pending and 1 or 0) + sync.timers,
        events = self.stats.events, scans = self.stats.scans, passes = self.stats.passes,
        rosterChecks = self.stats.rosterChecks, readyChecks = self.stats.readyChecks,
        fullReads = self.stats.fullReads, singleReads = self.stats.singleReads, retimes = self.stats.retimes,
        refreshes = self.stats.refreshes, clockUpdates = self.stats.clockUpdates, idleTickers = 0, sync = sync }
end
