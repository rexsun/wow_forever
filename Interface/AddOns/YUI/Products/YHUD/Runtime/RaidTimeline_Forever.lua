-- A pull has one outstanding wake-up, even when several mechanics repeat.
local YUI = _G.YUI
local YHUD = YUI and YUI.YHUD
local API = YHUD and YHUD.RaidAPI
if not API or YUI.IsForever ~= true or YHUD.RaidTimeline then return end

local Timeline = { corrections = 0, expired = 0 }
YHUD.RaidTimeline = Timeline

local PIERCE, GAZE, BLIGHT = 1292327, 1308207, 1292328
local CHAIN, TOTEMS, RESURGENCE = 1302131, 1298801, 1302496
local PULSE, ATTUNE, BREAKER, SPRAY = 1305867, 1304518, 1322304, 1305127
local CRYSTAL, WIND, DREAM, WAKE = 1293889, 1285990, 1270643, 1270648

local function SetRows(rows)
    local view = YHUD.RaidView
    if view then view:SetTimeline(rows) end
end

local function Earlier(a, b)
    if a.at == b.at then return a.uid < b.uid end
    return a.at < b.at
end

-- Forecaster and combat observations use the same completion clock. Keep
-- phase-relative time separate from the initial encounter offset.
local function Trace(tag, record, value, extra)
    local ctx = YHUD.RaidContext
    if ctx and ctx.capture and ctx.Trace then ctx:Trace(tag, record.spec.id, value, extra) end
end

local function DetachNative(self, record, transient)
    if record.native then
        self.native[record.native] = nil
        if not transient then record.retiredNative = record.native end
    end
    record.native, record.paused = nil, nil
end

local function First(record, origin, delay, anchor)
    record.projection, record.stopAfter = nil, nil
    record.carryGap, record.liveWindow = nil, nil
    record.preparedDue, record.pairedRemoval = nil, nil
    record.crystalClock, record.breathClock = nil, nil
    record.mistAt, record.mistActor, record.prepareNext, record.firstMoon = nil, nil, nil, nil
    local spec = record.spec
    if spec.earlyLead then
        record.earlyFirst = anchor == ATTUNE and origin + delay or nil
        record.warnedDue, record.warnedStart = nil, nil
    end
    local first = delay or spec.times and spec.times[1] or spec.first
    -- A phase signal can refine an already announced opening estimate.
    local pending = anchor and record.due and record.due > origin
    record.sentVisual = pending and record.sentVisual or nil
    record.sentSound = pending and record.sentSound or nil
    -- A new phase changes the interval pattern, not the encounter-wide spell count.
    record.previousOccurrence = nil
    record.index, record.origin = not origin and spec.times and #spec.times or 1, origin
    record.anchor, record.canceled, record.unboundDue = anchor, nil, nil
    record.lastVisual, record.lastSound, record.lastDue = nil, nil, nil
    record.confirmedIndex = pending and record.measured and 1 or nil
    -- A known phase also restores interval order under a live deadline.
    if pending and (record.native or record.adjusted) then return end
    record.due = first and origin and origin + first or nil
    record.adjusted = nil
    record.lastObservation, record.lastEdge, record.measured = nil, nil, nil
end

local function Discard(self, r)
    if r.sentVisual and YHUD.RaidContext.Hide then YHUD.RaidContext:Hide(r.alert) end
    DetachNative(self, r)
    First(r, nil)
    r.canceled = true
end

local function WithdrawPrep(r)
    if r.prepOnly and r.sentVisual then
        r.sentVisual = false
        YHUD.RaidContext:Hide(r.alert)
    end
end

local function NextGap(record)
    local spec, i = record.spec, record.index
    -- 风和怒吼的阶段证据只覆盖当前一组。跨组只续预测，重载后不猜轮序。
    if record.phaseLimit and not record.origin then return end
    if record.stopAfter or record.twoOnly and i == 2 then return end
    -- 飓风有整场不启用的情况。开场只留一个内部核对点，之后最多空过一轮。
    if spec.id == 1289129 and not (record.native or record.adjusted)
        and (not record.confirmedIndex or i > record.confirmedIndex + 1) then return end
    -- 两次同节奏吐息才开放本阶段的连续预估，不能靠到点累积证据。
    if record.breathClock and i < 21 and not record.native then return record.observedPeriod end
    if record.crystalClock and not record.native and not record.adjusted
        and i >= record.crystalClock + 2 then return end
    local times = spec.times
    local intervals = spec.intervals
    -- 仅从有效开战时钟续排稳定技能。原生计时、战中恢复和超出样本范围的
    -- 实测仍只按各自证据处理，不启动新的整组开场。
    if spec.forecastLimit and record.origin and not record.native and i < spec.forecastLimit then
        return record.observedPeriod
    end
    if record.carryGap and i == 1 then return record.carryGap end
    -- 未见武装或风时，第二组取快慢两类开场的中间值。第五轮仍以长战斗样本为准。
    if spec.unconfirmedGaps and spec.unconfirmedGaps[i] and record.origin and record.origin == Timeline.pull.clockOrigin
        and not (record.anchor or record.lastObservation or record.native or record.adjusted or record.projection) then
        return spec.unconfirmedGaps[i]
    end
    -- Reload cannot tell which member of an alternating cycle was observed.
    if intervals then return record.origin and intervals[(i - 1) % #intervals + 1] end
    return times and times[i + 1] and times[i + 1] - times[i] or record.period
        or record.adjusted and record.observedPeriod
end

local function CountOccurrence(r)
    if r.occurrence then
        r.previousOccurrence, r.occurrence = r.occurrence, r.occurrence + 1
    end
end

local function LimitForecast(record)
    if record.due and record.spec.stopAt and record.origin and record.due >= record.origin + record.spec.stopAt then
        record.due = nil
    end
end

local function Advance(self, record, at)
    local gap = NextGap(record)
    record.preparedDue = nil
    if record.projection then
        if not record.phaseLimit then gap = nil end
        record.projection = nil
    end
    local nativeHit = record.native and (self.deep or self.bounded)
    if nativeHit then record.nativeHit = at end
    DetachNative(self, record)
    record.lastVisual, record.lastSound = record.sentVisual, record.sentSound
    record.sentVisual, record.sentSound = nil, nil
    record.index = record.index + 1
    CountOccurrence(record)
    record.lastDue = at
    record.adjusted, record.measured = nil, nil
    record.due = gap and gap > 0 and at + gap or nil
    LimitForecast(record)
    if record.prepareNext == record.index then
        record.preparedDue, record.prepareNext = record.due, nil
    end
    if record.due and record.spec.estimateNext then record.projection = "prepare" end
    -- Resurgence can arrive while the old native pair is still running.
    -- Honour that handle, then resume at the confirmed phase offset.
    if nativeHit and record.anchor == RESURGENCE then
        local nextPair = record.origin + record.spec.anchorDelay
        if at < nextPair - 2 then record.due, record.index = nextPair, 1 end
    end
end

local MAX_SKIP = 16
local function LoseSync(self, r, now)
    Trace("timeStale", r, now - r.due, r.index)
    r.occurrence = nil
    DetachNative(self, r)
    First(r, nil)
end

-- A start close to an expired forecast can end outside its tolerance.
-- Use the same test whether the shared wake has already run or not.
local function MatchesExpired(r, due, hit, at, edge)
    local tolerance = r.spec.tolerance or 2
    if math.abs(hit - due) <= tolerance then return true end
    if hit > at then return math.abs(at - due) <= tolerance end
    -- Without a start, a late completion can still be the closest match
    -- to an unconfirmed prediction. Never reuse an already confirmed hit.
    if edge ~= "success" and edge ~= "auraAdded" then return false end
    if due == r.lastObservation then return r.lastEdge == "start" end
    if due == r.lastDue then return r.due ~= nil end
    return NextGap(r) ~= nil
end

-- Combat events can beat a delayed wake by several occurrences. Skip
-- stale slots without playing their leads. A native deadline has no cast edge.
local function Align(self, r, hit, at, edge)
    -- Removal hides a native timer immediately. Retain its slot only for
    -- matching a replacement or the next public observation.
    if r.unboundDue then r.due, r.unboundDue = r.unboundDue, nil end
    local skipped = 0
    while r.due and r.due < hit and not r.paused do
        if not at or r.due >= at or MatchesExpired(r, r.due, hit, at, edge) then
            local gap = NextGap(r)
            if not gap or gap <= 0 or hit - r.due <= gap / 2 then break end
        end
        if skipped == MAX_SKIP then return LoseSync(self, r, hit) end
        Advance(self, r, r.due)
        skipped = skipped + 1
    end
end

-- Only the most recently consumed slot can be corrected. This is display
-- state only: an interrupt never rewinds the scheduler's interval pattern.
local function UndoOccurrence(r)
    if r.previousOccurrence then
        r.occurrence, r.previousOccurrence = r.previousOccurrence, nil
    end
end

local function RestorePrevious(r)
    UndoOccurrence(r)
    r.index, r.lastDue = r.index - 1, nil
    r.sentVisual, r.sentSound = r.lastVisual, r.lastSound
end

local function Wake(owner, key, now)
    if key ~= owner.task or not owner.pull then return end
    owner.wakeAt = nil
    YHUD:GuardRaidCall(owner.Update, owner, now, true)
end

function Timeline:Arm(when)
    local monitor = YUI.Monitor
    if not (monitor and monitor.ScheduleTask) or self.wakeAt == when then return end
    self.wakeAt = nil
    if when then
        if monitor:ScheduleTask(self, self.task, when, Wake) then self.wakeAt = when end
    elseif monitor.CancelTask then
        monitor:CancelTask(self, self.task)
    end
end

function Timeline:Reset()
    if self.pull then
        self:Arm(nil)
        SetRows({})
    end
    self.pull, self.records, self.byID, self.byAnchor, self.native = nil, nil, nil, nil, nil
    self.byCancel, self.deep, self.bounded, self.linked = nil, nil, nil, nil
    self.task, self.wakeAt, self.master = nil, nil, nil
end

local function Index(index, id, record)
    if not id then return end
    local list = index[id]
    if not list then list = {}; index[id] = list end
    list[#list + 1] = record
end

function Timeline:Begin(pull, origin)
    self:Reset()
    local timers = pull.boss.timers
    if not timers or #timers == 0 then return end
    self.pull, self.records, self.byID, self.byAnchor, self.native = pull, {}, {}, {}, {}
    self.byCancel = {}
    self.task = "raid.deadline." .. pull.epoch
    local boss = pull.boss.boss
    self.bounded = pull.boss.map == 3052 and (boss == 3491 or boss == 3483)
    if pull.recovered then origin = nil end
    if pull.boss.map == 3052 and (boss == 3489 or boss == 3486 or boss == 3484) then
        if pull.recovered then origin = nil end
        self.deep = { phase = boss == 3484 and origin and PULSE or nil, phaseAt = origin }
    end
    pull.clockOrigin = origin
    self.master = pull.items.timeline or pull.items.enrage
    for i = 1, #timers do
        local spec = timers[i]
        local record = {
            spec = spec, key = pull.boss.boss .. "." .. spec.key,
            item = pull.items[spec.itemKey], alert = pull.items[spec.alertKey],
            period = spec.period, observedPeriod = spec.observedPeriod,
            -- No reliable ordinal after a mid-fight reload, or for non-spell clocks.
            occurrence = origin and not pull.recovered and not spec.onEvidence and spec.id and 1 or nil,
        }
        if pull.boss.map == 2981 then
            -- These preparations end when the separate live cue takes over.
            record.prepOnly = spec.id == CRYSTAL or spec.id == WAKE or spec.id == WIND
            if spec.id == WIND then
                record.phaseLimit = #spec.intervals -- two winds per frost phase
            elseif spec.id == 1289145 then
                record.phaseLimit = 1 -- one roar per bear form
                Index(self.byCancel, 1289136, record)
            elseif spec.id == 1271352 then
                record.shadow = true
            elseif pull.boss.boss == 3341 and spec.cancelIDs then
                Index(self.byCancel, 1271352, record)
            end
            record.openingOnly = pull.boss.boss == 3341 or spec.id == 1263086
        end
        self.records[i] = record
        if self.deep then self.deep[spec.id] = record end
        if not spec.id and (spec.onEvidence or spec.key == "forms") then
            self.linked = self.linked or {}
            self.linked[spec.key] = record
        end
        First(record, not spec.requiresAnchor and not spec.onEvidence and origin or nil)
        if record.due then Trace("forecast", record, record.due - origin, i) end
        Index(self.byID, spec.id, record)
        if spec.anchorIDs then
            for _, id in ipairs(spec.anchorIDs) do Index(self.byAnchor, id, record) end
        end
        if spec.cancelIDs then
            for _, id in ipairs(spec.cancelIDs) do Index(self.byCancel, id, record) end
        end
    end
    self:ReadLeads()
    self:NativeRefresh()
    self:Update(API.Now(), origin and "pull" or nil)
end

-- Read settings at pull/profile changes, never for every timer tick or combat event.
function Timeline:ReadLeads()
    if not self.pull then return end
    local settings, sound = YHUD.RaidSettings, YUI.Sound and YUI.Sound.RaidRules
    for _, r in ipairs(self.records) do
        local item = r.alert
        if item then
            local visual = settings and settings:Visual(item, false)
            r.visualLead = visual and visual.lead or item.lead or r.spec.lead or 0
            if item.visualOnly == true then
                r.soundLead = nil
            else
                local voice = sound and sound.ReadEffective and sound:ReadEffective(item.uid)
                r.soundLead = voice and voice.lead or item.soundLead or item.lead or r.spec.lead or 0
            end
        end
    end
end

local function Deliver(r, field, left)
    if r.prepOnly and left <= 0 then return end
    local visual = field == "sentVisual" or field == "lastVisual"
    r[field] = true
    Trace("timeWarn", r, left, visual and 1 or 2)
    if r.spec.earlyLead then
        -- Only an accepted audio submission can suppress the live cast cue.
        if YHUD.RaidContext:Emit(r.item, "timer", left, false, true) == true then
            r.warnedDue = r.due
        end
        return
    end
    YHUD.RaidContext:Emit(r.alert, r.projection and "estimate" or "timer", left > 0 and left or 2, visual, not visual)
end

local function Warn(self, r, now, wake, deadline, field, lead)
    if r[field] or r.prepOnly and r[field] == false then return deadline end
    local warn = r.due - lead
    if warn > now then
        if r[field] == false then r[field] = nil end
        return math.min(warn, deadline)
    end
    if r[field] == false then return deadline end
    local rescue = r.spec.id == WAKE and field == "sentSound" and self.pull.rescueUntil
    if (wake == "pull" or wake and now - warn < 0.8) and not self.pull.dead and not (rescue and now < rescue)
        and (now < r.due or lead == 0) then
        Deliver(r, field, r.due - now)
    else
        -- A missed lead must stay silent on refresh. A real cast may
        -- still supply the explicit fallback for this channel.
        r[field] = false
        self.expired = self.expired + 1
        Trace("timeSkip", r, now - warn, field == "sentVisual" and 1 or 2)
    end
    return deadline
end

-- A clock alone can show an approximate row, but cannot confirm the form
-- or armament. An identified shadow mark also establishes its own phase.
local function InPhase(r)
    if r.phaseLimit then return r.index <= r.phaseLimit and r.anchor == r.spec.anchorIDs[1] end
    return not r.shadow or r.anchor or r.lastObservation
end

-- A native row or an inferred phase alone cannot start a burst countdown.
-- Compare each correction with its original phase slot, not a rolling period.
local function InBurstWindow(r, at)
    local spec, i = r.spec, r.index
    if not r.origin or r.anchor ~= spec.anchorIDs[1] and not r.pairedRemoval then return false end
    local offset
    if spec.id == CRYSTAL then
        offset = spec.times[i] or spec.times[2] + (i - 2) * spec.period
    elseif i == 1 then
        offset = spec.anchorDelay
    end
    return offset and math.abs(at - r.origin - offset) <= (spec.tolerance or 2)
end

-- A real deadline owns this occurrence. A measurement buys one subsequent
-- preparation, never a chain of calls. Estimated rows remain independent.
local function CanWarn(r)
    if r.projection then return false end
    -- 开场时钟只允许团队准备，不确认施法、阶段、点名或零提前量的行动指令。
    if r.origin and not (r.canceled or r.unboundDue or r.adjusted or r.native) then
        if r.spec.id == 1315307 then return true end
        if r.spec.id == WIND and r.origin == Timeline.pull.clockOrigin and not r.anchor
            and not r.lastObservation and r.index <= 4 then return true end
        if r.crystalClock and r.preparedDue == r.due then return true end
    end
    -- 互证只开放本轮提前准备，不把暗相或冰霜武装认作已经确认。
    if (r.shadow or r.spec.id == WIND) and r.preparedDue and r.preparedDue == r.due
        and not (r.native or r.adjusted) then return true end
    if not InPhase(r) then return false end
    if r.prepOnly and r.adjusted then return false end
    if r.spec.requiresAnchor then
        if not InBurstWindow(r, r.due) then return false end
        return r.index == 1 or r.native or r.confirmedIndex == r.index - 1 and r.lastObservation == r.lastDue
    end
    if r.native or r.adjusted or r.confirmedIndex == r.index - 1 then return true end
    -- 配对证据只允许下一次提前准备，不把预计当成落地。
    if r.preparedDue and r.preparedDue == r.due then return true end
    -- The moon dispel instruction needs a real mark, even on the opener.
    return r.index == 1 and r.origin ~= nil and r.spec.id ~= 1271351
end

local function Complete(self, r, now, wake)
    -- 梦境开场估计耗尽时才显示苏醒时间窗。没有实测锚点就不能触发爆发预警。
    if r.spec.id == DREAM and self.pull.clockOrigin and not self.pull.recovered then
        local target = self.byID[WAKE][1]
        local due = self.pull.clockOrigin + target.spec.fallbackAt
        if due > now and not (target.due or target.anchor or target.lastDue or target.lastObservation
            or target.unboundDue or target.canceled or target.native or target.paused) then
            First(target, self.pull.clockOrigin, target.spec.fallbackAt)
            target.projection, target.liveWindow = "opening", target.spec.fallbackWindow
        end
    end
    -- A zero lead asserts the current event, not a preparation for it.
    if r.alert and InPhase(r) and (r.native or r.confirmedIndex == r.index) then
        if r.visualLead == 0 then Warn(self, r, now, wake, r.due, "sentVisual", 0) end
        if r.soundLead == 0 then Warn(self, r, now, wake, r.due, "sentSound", 0) end
    end
    Advance(self, r, r.due)
end

-- An identified attunement covers only its first two hits. A measured
-- first hit can independently calibrate the second, never the third.
local function CanPrepareBreaker(self, r)
    if not r.origin or r.adjusted or r.stopAfter or self.deep.phase ~= BREAKER
        or not YHUD.RaidContext:Accepts(r.item.who) then return false end
    local gap = r.spec.intervals[1]
    local expected
    if r.index % 3 == 2 and r.lastDue and r.lastObservation == r.lastDue
        and r.confirmedIndex == r.index - 1 then
        expected = r.lastDue + gap
    elseif r.index == 2 and r.lastDue and r.estimateAt == r.lastDue
        and self.deep[ATTUNE].estimateAt == r.origin and self.deep.previousAt == r.lastDue
        and math.abs(r.lastDue - r.origin - r.spec.anchorDelay) <= 1 then
        -- 同轮长条和第一拳均已按同条完成校时，仅放行第二拳的提前量。
        expected = r.lastDue + gap
    elseif r.earlyFirst and r.index <= 2 then
        expected = r.earlyFirst + (r.index - 1) * gap
    end
    return expected and math.abs(r.due - expected) <= (r.spec.tolerance or 2)
end

-- Mechanics checks this after Observe(start), using the same timestamp.
function Timeline:BreakerWarned(pull, at)
    local r = self.deep and self.deep[BREAKER]
    return r ~= nil and pull == self.pull and not pull.dead and r.warnedStart ~= nil
        and r.warnedStart == API.Number(at)
end

-- A forecast is never a hit. Skip stale leads, including after reload and missed frames.
function Timeline:Update(now, fromWake)
    local pull = self.pull
    if not pull then return end
    -- A settings/roster event can run just before the scheduled callback in the same frame.
    if fromWake == nil then fromWake = self.wakeAt and self.wakeAt <= now end
    local rows, soonest = {}, nil
    local context = YHUD.RaidContext
    local visible = self.master and context:Visual(self.master) and not pull.dead
    local crystal = pull.boss.boss == 3342 and self.byID[CRYSTAL] and self.byID[CRYSTAL][1]
    local phaseTwo = crystal and (crystal.origin or crystal.lastObservation or pull.thornsDown)
    for i = 1, #self.records do
        local r = self.records[i]
        local spec, alert = r.spec, r.alert
        if phaseTwo and spec.openingPhase and r.due then Discard(self, r) end
        if r.due and not r.paused then
            local skipped = 0
            while r.due and r.due <= now do
                -- A stalled clock must never turn into an unbounded catch-up.
                skipped = skipped + 1
                if skipped > MAX_SKIP then
                    LoseSync(self, r, now)
                    break
                end
                Complete(self, r, now, fromWake)
            end
            local at = r.due
            if at then
                local show = visible and context:Accepts(spec.who)
                local waitingHurricane = spec.id == 1289129 and not (r.lastObservation or r.native or r.adjusted)
                if waitingHurricane then show = false end
                if spec.itemKey == "enrage" then
                    show = not pull.dead and context:Visual(r.item)
                end
                if show and self.bounded and spec.key == "slam" then
                    show = context:Visual(r.item)
                end
                if show then
                    local item = r.item or alert or self.master
                    -- 只供横条绘制。中途恢复的原生计时可能没有开战或上一轮时刻。
                    local start = r.lastDue or r.origin
                    if not start or start > now then
                        if r.displayDue ~= at then r.displayDue, r.displayStart = at, now end
                        start = r.displayStart
                    end
                    rows[#rows + 1] = {
                        uid = r.key, at = at, startedAt = start, id = spec.id, icon = spec.icon or item.icon,
                        categoryName = spec.categoryName, category = spec.category, dispel = spec.dispel,
                        name = spec.name or item.name, estimated = not r.native and not r.measured,
                        window = not r.native and not r.measured and (r.liveWindow
                            or (r.lastObservation or r.anchor) and spec.calibratedWindow
                            or r.index > 1 and spec.window or r.index == 1 and spec.firstWindow) or nil,
                        possible = spec.earlyLead and r.origin and r.index % 3 == 0
                            and not r.native and not r.adjusted or nil,
                        occurrence = r.occurrence,
                    }
                end
                local due = at
                if spec.earlyLead and CanPrepareBreaker(self, r) then
                    due = Warn(self, r, now, fromWake, due, "sentSound", spec.earlyLead)
                elseif alert and r.projection == "prepare" and r.visualLead > 0 then
                    due = Warn(self, r, now, fromWake, due, "sentVisual", r.visualLead)
                elseif alert and not waitingHurricane and CanWarn(r) then
                    local prep = r.preparedDue and r.preparedDue == r.due and not (r.native or r.adjusted)
                    if not prep or r.visualLead > 0 then
                        due = Warn(self, r, now, fromWake, due, "sentVisual", r.visualLead)
                    end
                    if r.soundLead and (not prep or r.soundLead > 0) then
                        due = Warn(self, r, now, fromWake, due, "sentSound", r.soundLead)
                    end
                end
                -- These bounded clocks have no timer alerts. Hidden rows need no wake;
                -- settings changes and observations still reconcile their clocks.
                if (show or not self.bounded and (alert or spec.earlyLead or self.deep or pull.phaseSpells))
                    and (not soonest or due < soonest) then soonest = due end
            end
        end
    end
    if #rows > 1 then table.sort(rows, Earlier) end
    SetRows(rows)
    self:Arm(soonest)
end

-- When the mechanic explicitly accepts a live cast as a fallback, only fill a
-- missed forecast. Channels already delivered, or set to a later lead, stay untouched.
local function CastFallback(record, now, hit)
    local alert = record.alert
    if not (alert and hit > now and CanWarn(record)) or record.spec.id == 1289129 then return end
    if not alert.castIDs then
        if not (record.spec.liveOnly or record.spec.offset) then return end
        -- A normal cast cue already covers this instant. Never double-call it.
        if record.item and record.item.source == "cast" and YHUD.RaidContext:Observes(record.item) then return end
    end
    local left = hit - now
    if not record.sentVisual and record.visualLead >= left then
        record.sentVisual = true
        YHUD.RaidContext:Emit(alert, "timer", left, true)
    end
    if record.soundLead and not record.sentSound and record.soundLead >= left then
        record.sentSound = true
        YHUD.RaidContext:Emit(alert, "timer", left, false, true)
    end
end

local function OutsidePhase(r, hit)
    if r.canceled then return true end
    if not r.phaseLimit then return false end
    -- After a switch, do not let a trailing success or a new native handle
    -- for the old cast consume the first occurrence of the new phase.
    if not r.anchor or r.anchor ~= r.spec.anchorIDs[2] then return false end
    return hit < r.origin + r.spec.alternateDelay - (r.spec.tolerance or 2)
end

-- 开场三轮星落有整组早到或晚到的差异，完读校时后改跟该场的轮间隔。
local STAR_WINDOW = 2.5

-- 只使用开场序列。印记预计点不移动，跨技能证据不写入个人印记或阶段命中。
local function PrepareMark(self, id, at)
    local pull = self.pull
    if pull.dead or pull.recovered or not pull.clockOrigin or pull.boss.boss ~= 3341 then return end
    local stars = self.byID[1286114][1]
    local r
    if id == 1286114 then
        local elapsed = at - pull.clockOrigin
        local times = stars.spec.times
        if math.abs(elapsed - times[1]) <= STAR_WINDOW then
            stars.firstStar = at
            r = self.byID[1271351][1]
            if r.index ~= 2 then return end
        elseif math.abs(elapsed - times[2]) <= STAR_WINDOW or math.abs(elapsed - times[3]) <= STAR_WINDOW then
            if stars.firstStar and at - stars.firstStar > 12 then stars.pairedStar = at end
            stars.firstStar = at
            return
        else return end
    elseif id == 1271632 then
        if not stars.pairedStar or stars.canceled or at <= stars.pairedStar
            or math.abs(at - pull.clockOrigin - self.byID[id][1].spec.first) > 1 then return end
        r = self.byID[1271352][1]
        if r.index ~= 1 then return end
    else return end
    if r.origin ~= pull.clockOrigin or not r.due or at >= r.due or r.preparedDue == r.due
        or r.lastObservation or r.anchor or r.native or r.unboundDue or r.paused or r.adjusted or r.canceled then return end
    r.preparedDue = r.due
    Trace("castShape", r, r.due - at, 14)
    return true
end

-- 公开开读与同条复核共用续排边界。只限制下一条预计，不认定阶段、命中或目标。
local function CastForecast(pull, r, at)
    local id, origin = r.spec.id, pull.clockOrigin
    if not origin or at < origin then return end
    if id == 1291080 then
        -- 首组到第二组约 17～18 秒，第二组到第三组散布在 21～28 秒。
        -- 六秒内的连投和迟到编号沿用原槽。失配或已过三组均不外推下一组。
        local delta = r.throwAt and at - r.throwAt
        if delta and delta <= 6 then return r.throwDue, r.throwWindow end
        local gap = not delta and r.observedPeriod
            or not r.throwSecond and delta >= 14 and delta <= 20 and 24
        r.throwSecond, r.throwAt = delta ~= nil, at
        r.throwDue, r.throwWindow = gap and at + gap or nil, delta and gap and 5 or nil
        return r.throwDue, r.throwWindow
    end
    -- 艾露恩的赐福在不同战斗中约 40～50 秒到来。越过最早转场的预测
    -- 暂停，窗口后仍须重新看见射击。无论是否识别到赐福都不从时钟续排。
    local elapsed = at - origin
    if elapsed >= 50 then return at + (r.spec.resumedPeriod or r.observedPeriod) end
    if elapsed + r.observedPeriod < 40 then return at + r.observedPeriod end
end

local function ObserveHit(self, r, at, edge, hit, hasEnd, silent)
    local spec = r.spec
    local tolerance = spec.tolerance or 2
    if OutsidePhase(r, hit) or r.origin and at < r.origin then return false end
    if r.lastEdge == "arrival" and r.lastObservation and math.abs(hit - r.lastObservation) <= tolerance then return false end
    if r.lastObservation and r.lastEdge == "success" and edge == "start"
        and at - r.lastObservation <= tolerance then return false end
    if r.lastEdge == "auraAdded" and edge == "success" and at - r.lastObservation <= tolerance then
        return false
    end
    -- A late crystal aura may corroborate the previous success. Outside the
    -- correction window, do not advance a second time for that same round.
    if spec.alsoAura and r.lastObservation and r.lastDue == r.lastObservation and r.due
        and hit - r.lastObservation > tolerance
        and hit - r.lastObservation < math.abs(r.due - hit) then return false end
    if r.lastObservation and r.lastEdge == edge and math.abs(hit - r.lastObservation) <= tolerance
        and not (hasEnd and r.adjusted and (not r.measured or hit ~= r.due)) then
        return false
    end
    local hadDeadline = r.due ~= nil
    Align(self, r, hit, at, edge)
    local previous = r.lastDue
    local late = previous and MatchesExpired(r, previous, hit, at, edge)
        and (not r.due or math.abs(hit - previous) < math.abs(hit - r.due))
    -- The rough singularity estimate can expire before its real cast starts.
    -- Accept the public end without restarting any opening sequence.
    if not late and not r.due and not (spec.period or spec.intervals or spec.observedPeriod or spec.liveOnly)
        and not (spec.id == 1293989 and edge == "start" and hasEnd)
        and (not r.origin or r.index > (spec.times and #spec.times or 1)) then return hadDeadline end

    local expected = late and previous or r.due
    if not r.lastObservation or math.abs(hit - r.lastObservation) > 0.5 then
        Trace("timeHit", r, expected and hit - expected, late and r.index - 1 or r.index)
    end
    -- 海山单轮预估到点即停。若同轮真事件稍后才到，恢复原槽再按实际落点推进。
    -- 晶化有后续周期，暗相只允许从第一轮接到第二轮。
    local expiredProjection = late and not r.due and self.pull.boss.map == 2981
        and r.origin and not (r.anchor or r.lastObservation)
        and (spec.id == CRYSTAL or r.index == 2 and (r.shadow or spec.id == 1270651))
    -- A late start can still have a public end in the future. Reuse the
    -- expired occurrence's leads and gap, never take over a newer live timer.
    if late and (hit > at or expiredProjection) and not (r.native or r.adjusted or previous == r.lastObservation) then
        RestorePrevious(r)
        late = false
    end
    if not late then WithdrawPrep(r) end
    -- 议会有两种飓风节奏。只用同场两次明确成功选周期，读条、估计、重复边沿都不能切换。
    local changedPeriod
    if spec.id == 1272973 and edge == "success" and not silent then
        -- 暮歌的陨灭有快慢两种节奏。缺轮后回到宽窗，绝不把诅咒目标当作阶段证据。
        local delta = r.lastObservation and hit - r.lastObservation
        r.observedPeriod = delta and delta >= 30 and delta <= 36 and 33
            or delta and delta >= 22 and delta <= 27 and 24.5 or spec.observedPeriod
        r.liveWindow = r.observedPeriod ~= spec.observedPeriod and 3 or nil
    elseif spec.id == 1289129 and edge == "success" and not silent then
        local interval = r.hurricaneSuccess and hit - r.hurricaneSuccess
        if not interval or interval > tolerance then r.hurricaneSuccess = hit end
        if interval then
            local period = math.abs(interval - 34) <= 1 and 34
                or math.abs(interval - spec.period) <= 1.5 and spec.period
            if period and period ~= r.period then r.period, changedPeriod = period, true end
        end
    end
    if spec.id == CRYSTAL then r.crystalClock = nil end
    if spec.id == 1315237 and r.origin and not self.pull.recovered and r.lastObservation then
        local interval = hit - r.lastObservation
        if interval > tolerance then
            r.breathClock = math.abs(interval - r.observedPeriod) <= tolerance
            r.liveWindow = r.breathClock and tolerance or nil
        end
    end
    r.lastObservation, r.lastEdge, r.projection = hit, edge, nil
    if edge ~= "start" or hasEnd then
        r.confirmedIndex = late and r.index - 1 or r.index
    end
    if late then
        -- An interrupted slot was withdrawn. If a success reuses its clock,
        -- count the successful cast once, just like a fresh completion.
        if not r.previousOccurrence and edge ~= "start" then CountOccurrence(r) end
        -- The wake may have expired an estimate immediately before a public
        -- success. Only the previous slot can consume that zero-lead signal.
        if edge == "success" and not silent and r.alert and InPhase(r) and not self.pull.dead then
            if r.visualLead == 0 and not r.lastVisual then Deliver(r, "lastVisual", 0) end
            if r.soundLead == 0 and not r.lastSound then Deliver(r, "lastSound", 0) end
        end
        if not (r.native or r.adjusted) then
            if spec.id == 1272973 then r.due = hit + r.observedPeriod
            elseif changedPeriod or spec.id == 1289129 and not r.due then r.due = hit + r.period
            elseif r.due then r.due = r.due + hit - previous
            elseif r.observedPeriod then r.due = hit + r.observedPeriod end
            LimitForecast(r)
            if r.due and spec.estimateNext then r.projection = "prepare" end
        end
        r.lastDue = hit
    else
        if hit > at and not hasEnd and r.native and not r.paused and r.due > at then
            hit, r.lastObservation = r.due, r.due
        else
            DetachNative(self, r)
        end
        r.adjusted = true
        r.due = hit
        if hit > at then
            CastFallback(r, at, hit)
            r.measured = hasEnd
        elseif silent then
            Advance(self, r, hit)
        else
            Complete(self, r, at, true)
        end
    end
    if (spec.id == 1291080 or spec.id == 1272758 or spec.id == 1272771)
        and not (r.native or r.adjusted or r.unboundDue) then
        r.due, r.liveWindow = CastForecast(self.pull, r, at)
    end
    -- 月光的开场预测不能直接当作第一枚实测。首枚确认后按实际间隔推算，
    -- 仅当两次明确落印间隔也吻合，才补第三轮。一次开启不继承到暗相。
    if spec.id == 1271351 and (edge == "success" or edge == "auraAdded")
        and not (r.canceled or r.native or r.unboundDue or r.adjusted or self.pull.recovered)
        and r.origin and r.origin == self.pull.clockOrigin then
        local elapsed = hit - r.origin
        if elapsed >= 5 and elapsed <= 16 and r.index == 2 then
            r.firstMoon = hit
            r.due = hit + 22
        elseif r.firstMoon and r.index == 3 and not r.due
            and math.abs(hit - r.firstMoon - 22) <= 1.2 then
            r.due = hit + (r.firstMoon - r.origin >= 12 and 24.3 or 21.9)
            r.firstMoon = nil
        end
    end
    if spec.id == WIND and edge == "success" and not silent and r.due and r.index % 2 == 0 then
        local phase = self.pull.phaseEvidence
        if phase and phase.pairedWind == at and math.abs(r.due - at - spec.intervals[1]) <= .2 then
            r.preparedDue = r.due
        end
    end
    if spec.id == 1286114 and edge == "success" then PrepareMark(self, spec.id, at) end
    self.corrections = self.corrections + 1
    return true
end

-- A wider public correction tolerance is not evidence for an anonymous cast.
local calibrationWindows = {
    [DREAM] = 3,
    [1315307] = 2, [1286114] = STAR_WINDOW, [WIND] = 3, [1263086] = 1,
    [1289129] = 2, [1315237] = 4,
}

function Timeline:Candidate(pull, id)
    local list = self.pull == pull and self.byID[id]
    local r = list and list[1]
    if r and not list[2] and r.due and r.origin and not (r.native or r.paused or r.canceled or r.adjusted) then
        if id == 1286114 then
            if pull.recovered or r.origin ~= pull.clockOrigin or r.unboundDue or r.index > #r.spec.times
                or pull.phaseEvidence and pull.phaseEvidence.dark then return end
            local aligned = r.lastEdge == "success" and r.lastObservation == r.lastDue
            return r, aligned and 1.5 or STAR_WINDOW, r.spec.offset
        end
        -- 仅供同条采样，不列入可校时的法术。
        if id == 1271632 or id == 1271352 and r.index == 1 and (r.preparedDue == r.due or r.anchor) then
            return r, .65, r.spec.offset
        end
        return r, calibrationWindows[id], id == 1315307 and 3 or r.spec.offset
    end
end

-- Retire pre-dream forecasts, never a live native bar. The next breath
-- has its own post-transition offset on a public dream success.
local function EnterDream(self, at, measured)
    local breath = self.byID[1315237] and self.byID[1315237][1]
    if breath and not (breath.native or breath.adjusted or breath.unboundDue)
        and not (breath.lastObservation and breath.lastObservation >= at)
        and not (breath.anchor == DREAM and at - breath.origin < 2) then
        -- 五秒同条完读也可为吐息恢复一次静默预测。无新读条不续排。
        if measured then
            First(breath, at, breath.spec.anchorDelay)
            breath.projection = "clock"
        else
            First(breath, nil)
        end
    end
    local r = self.byID[WAKE] and self.byID[WAKE][1]
    if measured and r and not (r.anchor or r.native or r.adjusted or r.unboundDue)
        and not (r.lastObservation and r.lastObservation >= at) then
        First(r, at, r.spec.anchorDelay)
        r.projection = "clock"
        Trace("timeAnchor", r, DREAM, r.spec.anchorDelay)
    end
end

-- 调用方已核实敌对首领、同条开读与成功、三秒耗时。两轮相邻才给下一轮准备，
-- 不移动时间轴，不标记真实命中。完读可能早于本轮预计点，也可能晚于定时回调。
function Timeline:PrepareMist(pull, sample, at)
    local r = self:Candidate(pull, 1315307)
    if not r or not r.period or r.origin ~= sample.phase or pull.dead or pull.recovered
        or r.unboundDue or not InPhase(r) then return end
    local previous = r.lastDue and math.abs(at - r.lastDue) <= 2
    if not previous and math.abs(at - r.due) > 2 then return end
    local actor = sample.guid or sample.unit
    local gap = r.mistAt and at - r.mistAt
    if gap and gap <= 2 then return end
    local paired = gap and math.abs(gap - r.period) <= 1 and r.mistActor == actor
    r.mistAt, r.mistActor = at, actor
    if not paired then return end
    Trace("castShape", r, gap, 13)
    if previous then
        r.preparedDue = r.due
        self:Update(at)
    else
        r.prepareNext = r.index + 1
    end
end

function Timeline:PrepareDispel(pull, sample, at)
    if pull ~= self.pull or pull.dead or pull.recovered then return end
    if sample.id == 1271632 or sample.id == 1286114 then
        if PrepareMark(self, sample.id, at) then self:Update(at) end
        return
    end
    -- 第一轮暗相已由阶段证据支持，只有该轮独有窗口内的同条完读能续一次。
    local r = self.byID[1271352][1]
    if r.paused or r.unboundDue or r.lastObservation or r.projection or not r.due
        or math.abs(at - sample.slot) > .65 then return end
    if r.index == 2 and r.lastDue == sample.slot then
        r.preparedDue = r.due
        self:Update(at)
    elseif r.index == 1 and r.due == sample.slot then
        r.prepareNext = 2
    else return end
    Trace("castShape", r, at - sample.slot, 14)
end

-- 同条完成或首次看到明确恐魔可校正下一轮，不补播本轮。
function Timeline:Calibrate(pull, id, startedAt, at, source)
    if not pull or pull ~= self.pull or pull.dead or pull.boss.map ~= 2981 then return false end
    id, startedAt, at = API.Number(id), API.Number(startedAt), API.Number(at)
    local list = self.byID[id]
    local arrival = id == 1315307 and source == "newHorror"
    if not list or #list ~= 1 or not at or not arrival and not (startedAt and startedAt < at) then return false end
    local r = list[1]
    local tolerance = calibrationWindows[id]
    if not tolerance or not InPhase(r)
        or not r.origin or (arrival and at or startedAt) < r.origin or r.native or r.adjusted
        or r.paused or r.canceled or r.unboundDue then return false end
    local span = id == 1315307 and 3 or r.spec.offset
    if not arrival and (not span or math.abs(at - startedAt - span) > .12) then return false end
    if r.lastObservation and at - r.lastObservation <= tolerance then return false end
    if not (r.due and math.abs(at - r.due) <= tolerance
        or r.lastDue and math.abs(at - r.lastDue) <= tolerance) then return false end
    if not ObserveHit(self, r, at, arrival and "arrival" or "success", at, false, true) then return false end
    if id == DREAM then EnterDream(self, at, true) end
    -- The corroborating plate can arrive after both completion and the wake.
    self:Update(math.max(at, API.Now()))
    return true
end

local function Reanchor(self, r, id, at)
    local spec = r.spec
    if r.deadCaster then return false end
    if r.origin and at < r.origin then return false end
    if (r.openingOnly or spec.id == CRYSTAL) and (r.anchor or r.lastObservation) then return false end
    if r.anchor == id and (at - r.origin <= (spec.tolerance or 2)
        or r.phaseLimit and r.index <= r.phaseLimit and r.due and at <= r.due) then return false end
    if spec.requiresAnchor and r.native and math.abs(r.due - at - spec.first) > (spec.tolerance or 2) then
        -- A handle published before the transition can belong to another slot.
        DetachNative(self, r)
    elseif r.phaseLimit and (id ~= spec.anchorIDs[1] or r.due and r.due <= at) then
        -- A form change invalidates both the live clock and its sent flags.
        Discard(self, r)
    elseif (r.native or r.adjusted) and not (r.due and r.due > at) then
        return false
    end
    local delay = spec.anchorDelay
    if spec.alternateDelay and id == spec.anchorIDs[2] then delay = spec.alternateDelay end
    First(r, at, delay, id)
    Trace("timeAnchor", r, id, r.due and r.due - at)
    return true
end

-- Deep clocks use completion times. Only named events can confirm a slot.
-- A hidden timeline still owns its windows, including a native totem timer.
local function Protected(r)
    return r.native or r.adjusted or r.unboundDue or r.canceled
end

local function NearHit(at, hit, window)
    return hit and math.abs(at - hit) <= window
end

-- 独立的阶段倒数没有法术编号。与实际转火、原生施法和声音完全分开。
function Timeline:Souls(pull, event, at)
    local links = self.linked
    if self.pull ~= pull or not links or not links.souls then return end
    if event == "begin" then
        -- 束缚改变施法顺序，旧尖啸和鬼影预测不能在连线期间继续倒数。
        for _, id in ipairs({1269546,1269872}) do
            local r = self.byID[id][1]
            if not Protected(r) then
                First(r, nil)
                r.occurrence = nil
            end
        end
        First(links.souls, at)
        First(links.tetherEnd, at)
    else
        Discard(self, links.souls)
        if event == "cancel" then Discard(self, links.tetherEnd) end
    end
    self:Update(API.Now(), false)
end

-- 同波两名守卫共用一条预估，当前读条仍由各自的施法记录负责。
function Timeline:Dragon(pull, event, at)
    if self.pull ~= pull or pull.boss.boss ~= 1084 or not self.byID[1298428] then return end
    local nova, flame = self.byID[1298428][1], self.byID[18435][1]
    if event == "ignite" then
        if pull.recovered or pull.deep.flying == false or nova.origin or nova.lastObservation or Protected(nova) then return end
        First(nova, at)
    elseif event == "air" then
        Discard(self, flame)
    elseif event == "land" then
        Discard(self, nova)
        if flame.canceled then
            First(flame, nil)
            flame.occurrence = nil
        end
    else return end
    self:Update(at, false)
end

-- Read-only eligibility for a provisional cast. A consumed slot cannot
-- authorize a new hint, and an inferred switch never establishes a half.
function Timeline:DeepDue(pull, id, finish)
    local s = self.deep
    if not s or pull ~= self.pull or pull.dead then return false end
    id, finish = API.Number(id), API.Number(finish)
    local r = s[id]
    if not finish or not r or not r.due or r.canceled or r.paused or r.unboundDue then return false end
    if s[SPRAY] and s.phase ~= id and not r.native then return false end
    return NearHit(finish, r.due, r.index > 1 and not r.native and r.spec.window or 2)
end

local function ClearForecast(r, inferred)
    if Protected(r) then
        -- Keep a live deadline intact but don't roll its old phase forward.
        if not inferred then r.stopAfter = true end
        return
    end
    if r.sentVisual and r.alert then YHUD.RaidContext:Hide(r.alert) end
    First(r, nil)
end

local function CalibrateBlight(self, at, hit)
    local s, origin = self.deep, self.pull.clockOrigin
    local b, p = s[BLIGHT], s[PIERCE]
    if not origin or not b.due or Protected(b) then return end
    -- Shift the pull estimate only for the actual opening slot. A missed
    -- first pierce must never move poison by a whole later occurrence.
    if b.index == 1 and not b.lastObservation and not b.nativeHit
        and NearHit(hit, origin + p.spec.first, p.spec.tolerance) then
        b.due = hit + (b.spec.first - p.spec.first)
    elseif b.due >= at and b.due < hit then
        b.due = hit
    end
end

-- The catalogue places attunement 29.5s into a 60.7s cycle. A real
-- attunement far from that split invalidates the previous preparation.
local function CheckSpray(s, hit)
    local r = s[SPRAY]
    if not r.due or r.due < hit - r.spec.duration or Protected(r) then return end
    local split = r.period - s[ATTUNE].spec.anchorDelay
    if math.abs(r.due - hit - split) > 6 then ClearForecast(r) end
end

-- No expired forecast counts as the previous short cast. A late third
-- pulse is evidence for the two-breaker variant, never a third tank cue.
local function ShortCast(s, id, hit, inferred)
    local spray, attune = s[SPRAY], s[ATTUNE]
    if s.phase ~= id or hit - s.phaseAt > 35 then
        s.phase, s.phaseAt = id, hit
        s.third = nil
    end
    s.previous, s.previousAt = id, hit
    if id == PULSE then
        if NearHit(hit, attune.due, 5) or NearHit(hit, attune.lastDue, 5) then
            s.third = true
            ClearForecast(s[PULSE], inferred)
        end
        if not inferred and NearHit(hit, spray.due, 25) then
            ClearForecast(s[BREAKER])
            if not Protected(spray) then ClearForecast(spray) end
        end
    end
end

local function SwitchHalf(self, id, at, inferred)
    local s = self.deep
    local pulseHalf = id == SPRAY
    local old = pulseHalf and s[BREAKER] or s[PULSE]
    ClearForecast(old, inferred)
    -- A projection cannot establish the next phase for another inference.
    s.phase, s.phaseAt = nil, at
    if not inferred then
        s.switchedAt = at
        s.phase = pulseHalf and PULSE or BREAKER
    end
    s.previous, s.previousAt = nil, nil
    if pulseHalf then
        s.third = nil
    else
        if not inferred then CheckSpray(s, at) end
        if not inferred or not Protected(s[BREAKER]) then s[BREAKER].twoOnly = s.third end
    end
    for _, r in ipairs(self.byAnchor[id]) do
        if inferred then
            if not Protected(r) and not NearHit(at, r.lastObservation, 3) then
                First(r, at, r.spec.anchorDelay)
            end
        else
            Reanchor(self, r, id, at)
        end
    end
end

local function DeepObserved(self, r, edge, at, hit)
    local id, s = r.spec.id, self.deep
    if id == PIERCE then
        CalibrateBlight(self, at, hit)
    elseif id == PULSE or id == BREAKER then
        ShortCast(s, id, hit)
    elseif id == ATTUNE or id == SPRAY then
        if edge == "success" then
            SwitchHalf(self, id, at, false)
        elseif id == ATTUNE then
            CheckSpray(s, hit)
        end
    end
end

-- 只有第一次三秒闪电链校准首波图腾。后续闪电链独立计时。
local function OpeningTotems(self, at)
    local s, origin = self.deep, self.pull.clockOrigin
    local r = s and s[TOTEMS]
    if not r or not origin or s.opener or s.resurgence or at < origin + 7 or at > origin + 10
        or r.index ~= 1 or not r.due or Protected(r) or r.paused or r.lastObservation then return false end
    s.opener = at
    local chain = s[CHAIN]
    if chain and not chain.lastObservation and not Protected(chain) then
        First(chain, at - 3, chain.observedPeriod)
        chain.occurrence, chain.projection = nil, "clock"
    end
    local due = at + r.spec.openingDelay
    Trace("timeEstimate", r, due - r.due, r.index)
    r.due = due
    self.corrections = self.corrections + 1
    self:Update(math.max(at, API.Now()), false)
    return true
end

-- One real edge buys at most one forecast. For Chillhowl only an accepted
-- channel replaces the two pre-storm estimates. The Well uses no anchors.
local function ObserveBounded(self, r, anchors, at, edge)
    local spec = r.spec
    local tolerance = spec.tolerance or 2
    if edge ~= spec.observeEdge or r.origin and at < r.origin
        or r.lastObservation and at <= r.lastObservation + tolerance then return end

    local previous = NearHit(at, r.lastDue, tolerance)
    if not previous and not NearHit(at, r.due or r.unboundDue, tolerance) then
        -- A later cast can restore the interval, not a missing ordinal.
        r.occurrence, r.previousOccurrence = nil, nil
    end
    if r.native and (r.paused or r.due > at + tolerance) then
        -- A native clock for the next cast may arrive before this start.
        r.lastObservation, r.lastEdge = at, edge
        Trace("timeHit", r, previous and at - r.lastDue or nil, previous and r.index - 1 or nil)
        self.corrections = self.corrections + 1
    elseif not ObserveHit(self, r, at, edge, at, false) then
        return
    end

    if anchors then
        for _, child in ipairs(anchors) do
            if child.spec.anchorEdge == edge and not child.paused
                and not (child.lastObservation and child.lastObservation >= at) then
                if child.native and child.due <= at then Advance(self, child, child.due) end
                -- Extra snowballs and slams between storms are not counted.
                child.occurrence, child.previousOccurrence = nil, nil
                Reanchor(self, child, spec.id, at)
            end
        end
    end
    self:Update(math.max(at, API.Now()), false)
end

-- Repeated success aliases must not shift either post-dream deadline.
-- The same dream spans both the sleep and the vulnerability that follows.
local function SameDream(r, at)
    local duration = r.item.duration
    return r.anchor == DREAM and at < r.origin + r.spec.anchorDelay + duration
        or r.lastObservation and at < r.lastObservation + duration
end

local beasts = { [1268774]=1269603, [1268815]=1269624, [1268826]=1269904 }
local function BeastForm(self, id, at)
    local forms = self.linked.forms
    if forms.canceled or self.pull.clockOrigin and at < self.pull.clockOrigin then return end
    if forms.lastObservation and at - forms.lastObservation < 4 then
        if forms.knownForm or not id or math.abs(at - forms.lastObservation) > 1 then return end
    end
    local phase = self.pull.phaseEvidence
    if phase and (phase.wildAt or phase.wildEnded) then return end
    forms.lastObservation, forms.lastDue, forms.knownForm = at, at, id
    local elapsed = self.pull.clockOrigin and at - self.pull.clockOrigin
    -- 按本场的实测时间定位开场各段，避免丢失一个成功后整组错位。
    -- 第四轮后只排第五个通用窗口。中途恢复时没有开战原点，也只给一次宽窗。
    local slot = elapsed and (elapsed < 40 and 1 or elapsed < 80 and 2 or elapsed < 122 and 3 or elapsed < 160 and 4)
    local times = forms.spec.times
    forms.index = slot and slot + 1 or #times + 1
    local gap = slot and times[slot+1] - times[slot] or 40
    if slot == 3 and elapsed < 100 then gap = 45 end
    forms.due = (slot or not elapsed) and at + gap or nil
    forms.liveWindow = not slot and 5 or nil
    for _, spell in pairs(beasts) do
        local r = self.byID[spell][1]
        if not Protected(r) and not (r.lastObservation and at <= r.lastObservation) then
            First(r, nil)
            r.wildCycle, r.beastAt = nil, nil
            if id and spell == beasts[id] then
                r.beastAt, r.lastDue = at, at
                r.due = at + (spell == 1269603 and 11 or r.spec.first)
                r.liveWindow = spell == 1269603 and 2.5 or r.spec.firstWindow
                Trace("timeAnchor", r, id, r.due - at)
            end
        end
    end
    self:Update(math.max(at, API.Now()), false)
end

-- 尾王的多目标命中只算一波。首次实测从自身起算，不拿开场表或上一形态的
-- 预计点凑第二次证据。每个技能只维护一个将来的时点。
local function WildHit(self, id, at, edge)
    if beasts[id] and (edge == "success" or edge == "auraAdded") then return BeastForm(self, id, at) end
    local list = self.byID[id]
    if not list or id == 1269150 or edge ~= "success" and edge ~= "auraAdded" then return end
    local r = list[1]
    local previous = r.lastObservation
    local delta = previous and at - previous
    if delta and delta <= 3 or r.paused or r.native and r.due > at + 2 then return end
    local gap, paired, window
    local final = self.pull.phaseEvidence and self.pull.phaseEvidence.wildEnded
    if r.beastAt and at < r.beastAt + 30 then
        if at < r.beastAt then return end
        local step = id == 1269904 and 8 or id == 1269624 and 10.5 or 18
        if at + step <= r.beastAt + (id == 1269904 and 31 or 30) then gap, window = step, 2.5 end
    elseif id == 1327369 or id == 1269603 then
        gap, window = r.observedPeriod, r.spec.window
        paired = delta and math.abs(delta - gap) <= (id == 1327369 and 1.4 or 2.5)
    elseif final and not r.wildCycle then
        -- 已确认的野性形态和紧跟其后的首次真实施法共同支持一个时间窗。
        local elapsed = at - final
        if id == 1269624 and elapsed >= 0 and elapsed <= 2 then gap, window = 21, 3
        elseif id == 1269904 and elapsed >= 10 and elapsed <= 17 then gap, window = 12.8, 3.2 end
    elseif r.wildCycle and delta then
        if id == 1269904 and delta >= 10.5 and delta <= 16 then
            gap, window = 12.8, 3.2
        elseif id == 1269624 and delta >= 17 and delta <= 24 then
            gap, window = 21, 3
        end
        -- 只有已确认的末阶段可跨一轮漏记。两倍间隔仅恢复下一条，不能自己再续。
        if final and previous >= final then
            if gap then paired = true
            elseif id == 1269904 and math.abs(delta - 25.6) <= 3 then gap, window = 12.8, 3.2
            elseif id == 1269624 and math.abs(delta - 42) <= 4 then gap, window = 21, 3 end
        end
    end
    DetachNative(self, r)
    Trace("timeHit", r, r.due and at - r.due, r.index)
    r.wildCycle, r.lastObservation, r.lastEdge, r.lastDue = true, at, edge, at
    r.occurrence, r.previousOccurrence, r.unboundDue, r.projection = nil, nil, nil, nil
    r.canceled, r.adjusted, r.measured = nil, nil, nil
    r.index = 1
    r.carryGap = paired and gap or nil
    r.liveWindow, r.due = window, gap and at + gap or nil
    self.corrections = self.corrections + 1
    self:Update(math.max(at, API.Now()), false)
end

-- 宝珠的一长一短只由相邻成功判定，漏掉一组后等待新的实测间隔。
local function OrbHit(self, id, at, edge)
    if id ~= 1295752 or edge ~= "success" then return end
    local r = self.byID[id][1]
    if r.paused or r.native and r.due > at + 4 then return end
    local delta = r.lastObservation and at - r.lastObservation
    if delta and delta < 10 then return end
    local short = delta and delta >= 16 and delta <= 26
    local long = delta and delta >= 31 and delta <= 47
    local first = not delta and r.origin and NearHit(at, r.origin + r.spec.first, 5)
    local gap = short and 38 or (long or first) and 21.4
    if not gap and not delta and r.origin and at < r.origin + r.spec.first - 5 then return end
    DetachNative(self, r)
    r.unboundDue, r.lastObservation, r.lastDue, r.lastEdge = nil, at, at, edge
    r.stopAfter, r.due, r.liveWindow = true, gap and at + gap or nil, 4
    r.occurrence, r.previousOccurrence = first and 2 or nil, nil
    Trace("timeHit", r, nil, r.index)
    self.corrections = self.corrections + 1
    self:Update(math.max(at, API.Now()), false)
end

-- 笼罩随阶段进度变化。这里仅限定匿名组合的适用范围，时间窗本身不创建计时。
local function SonyaWindow(t, previous, lead)
    if t <= 60 then return t >= 35 and not previous end
    local strong = lead == "strike" or lead == "public"
    if previous then
        local gap = t - previous
        if gap < (strong and 65 or 69) or previous > 145 then return false end
        -- 相邻两轮实测相隔约 68 至 86 秒。更早的第二轮需要完整的打击组合。
        if gap <= 90 then
            if previous <= 60 then return t >= (strong and 110 or 118) and t <= 145 end
            if previous >= 110 then return t <= 225 end
        end
    end
    -- 缺上一轮时，第三轮提前必须有打击组合或公开编号，单独一条短读条不够。
    local earliest = strong and 191 or 199
    return t >= 122 and t <= 145 or t >= earliest and t <= 225
end

-- 后续笼罩只画正在施放的剩余时间。条号中断或换人时只撤本条，原生计时优先。
function Timeline:SonyaCast(pull, row, now, cancel)
    if pull ~= self.pull or not pull.clockOrigin or pull.recovered then return end
    local veil = self.byID[1292989][1]
    if Protected(veil) or veil.paused then return end
    if cancel then
        if veil.pendingCast ~= row then return end
        veil.pendingCast = nil
        if not veil.due or veil.due <= now then return end
        veil.due = nil
    else
        local at = row.ends or row.at + 3
        local last = self.byID[1305053][1].sonyaAt
        local t = at - pull.clockOrigin
        if pull.dead or at <= now or veil.pendingCast
            or row.id ~= 1292989 and not SonyaWindow(t, last and last - pull.clockOrigin, row.sonyaLead) then return end
        -- 复查已排除半秒短读。只有前序、阶段和本条都吻合才提醒，和开场刀扇是否需要撤下无关。
        local barrage = self.byID[1305053][1]
        if row.sonyaLead and not row.id and not barrage.native and not barrage.paused
            and (t <= 60 and not barrage.firstBarrage or t > 60 and not barrage.due
                and (not barrage.lastDue or at > barrage.lastDue + 2)) then
            row.veilMatched = true
        end
        if t <= 60 then
            -- 笼罩提前开读时，和它冲突的开场刀扇不会再施放。只撤销尚未到期的估计。
            local fan = self.byID[1292396][1]
            if last or not veil.due or not fan.due or fan.due <= now or fan.due > at
                or row.id ~= 1292989 and row.sonyaLead ~= "strike" then return end
            if not fan.paused then ClearForecast(fan, true) end
        elseif veil.due then return end
        First(veil, row.at, at - row.at)
        veil.pendingCast, veil.liveWindow, veil.occurrence = row, 1, nil
    end
    self:Update(now, false)
end

-- 每轮只从完整读条续排一次。匿名组合不记作公开施法，返回值仅用于核对本次配对成功。
function Timeline:SonyaWave(pull, at, estimate, lead)
    if pull ~= self.pull or pull.boss.boss ~= 3490 or not pull.clockOrigin or pull.recovered then return end
    local t = at - pull.clockOrigin
    local veil, barrage = self.byID[1292989][1], self.byID[1305053][1]
    if Protected(barrage) or barrage.paused or veil.native or veil.unboundDue or veil.paused then return end
    local last = barrage.sonyaAt
    if t < 35 or t > 60 and t < 72 or last and at - last < 24 then return end
    if t <= 60 then
        if last or veil.canceled or barrage.firstBarrage then return end
    elseif barrage.due and at < barrage.due or barrage.lastDue and at <= barrage.lastDue + 2 then return end
    local inWindow = SonyaWindow(t, last and last - pull.clockOrigin, not estimate and "public" or lead)
    if estimate then
        -- 漏掉一轮时仍要求有本轮新证据。区分雕像的三秒读条和同轮弹幕。
        if pull.dead or not inWindow then return end
    end
    First(barrage, at, 7.3, not estimate and 1292989 or nil)
    barrage.sonyaAt, barrage.liveWindow = at, 1.5
    if t > 60 then barrage.occurrence = nil end
    veil.due, veil.pendingCast = nil, nil
    if not estimate then
        veil.lastObservation = at
        if t > 60 then Trace("timeAnchor", barrage, 1292989, 7.3) end
    end
    local fan = self.byID[1292396][1]
    -- 每次笼罩后只续一次刀扇，不重复套用开场表。
    local afterOpening = t >= 49 or t >= fan.spec.times[2] and (not estimate or lead == "strike")
    if not Protected(fan) and not fan.paused and afterOpening and inWindow then
        First(fan, at, 43.5)
        fan.liveWindow, fan.stopAfter, fan.occurrence = 2, true, nil
    end
    self:Update(at, false)
    return true
end

-- 时间轴按命中（雨为起引导）计时。长读条会推迟其它技能，但不覆盖原生条和实测条。
-- 匿名读条只修正下一次估计，不写入真实命中或触发个人提示。
function Timeline:Umbrinoth(id, at, edge, ends)
    local pull = self.pull
    if not pull or pull.boss.boss ~= 3488 or pull.dead or pull.clockOrigin and at < pull.clockOrigin then return end
    local slash, rain, marks = self.byID[1295903][1], self.byID[1295719][1], self.byID[1296016][1]
    local r = id == 1295903 and slash or id == 1295719 and rain or id == 1296016 and marks
    local lock, changed
    if r then
        if r.paused or r.native or r.unboundDue or r.canceled then return end
        if r == marks and (edge ~= "success" or not r.origin) then return end
        local start = edge == "start"
        local hit = start and at + r.spec.duration or at
        if r == rain and edge == "channel" then edge = "success" end
        if r == rain then lock = hit + 6 elseif r == slash then lock = hit end
        if edge == "estimate" then
            if r.adjusted or r.lastObservation and hit - r.lastObservation < 12
                or r.estimateAt and hit - r.estimateAt < 12 then return end
            r.estimateAt = hit
            if not r.lastDue or hit - r.lastDue > 12 then
                CountOccurrence(r)
                r.index = r.index + 1
            end
            r.lastDue, r.due = hit, hit + (r.period or r.observedPeriod)
            Trace("timeEstimate", r, r.due - hit, r.index)
            changed = true
        elseif edge == "success" or start then
            if r.lastObservation and hit < r.lastObservation - .3 then return end
            if start and ends and math.abs(ends - hit) <= .3 then hit = ends end
            changed = ObserveHit(self, r, at, edge, hit, start and ends == hit)
        end
    elseif edge == "start" then
        local items = pull.casts and pull.casts[id]
        local item = items and items[1]
        if item and (item == pull.items.portal or item == pull.items.cave) then
            lock = ends or at + item.duration
        end
    end
    if lock then
        for i = 1, #self.records do
            local other = self.records[i]
            -- 印记可以在开门读条中落下，不能跟着其他读条推迟。
            if other ~= r and other ~= marks and other.spec.id and other.due and other.due >= at and not Protected(other)
                and not other.paused and other.due < lock + other.spec.duration then
                other.due = lock + other.spec.duration
                changed = true
            end
        end
    end
    if changed then self:Update(at) end
end

function Timeline:Observe(id, at, edge, ends)
    if not self.pull or self.pull.clockOrigin and at < self.pull.clockOrigin then return end
    if self.pull.boss.boss == 3488 then return self:Umbrinoth(id, at, edge, ends) end
    if self.pull.boss.boss == 3349 then
        if id == 1269150 then
            if edge == "start" then self:Phase(self.pull, "wild_start", id, at, nil, ends)
            elseif edge == "success" then self:Phase(self.pull, "wild_end", id, at) end
            return
        end
        return WildHit(self, id, at, edge)
    end
    if self.pull.boss.boss == 3487 then return OrbHit(self, id, at, edge) end
    if self.pull.boss.boss == 3485 then return end
    if self.pull.boss.boss == 3490 then
        local origin = self.pull.clockOrigin
        if edge ~= "success" or not origin or self.pull.recovered or id ~= 1292989 and id ~= 1305053 then return end
        local veil, barrage = self.byID[1292989][1], self.byID[1305053][1]
        if Protected(barrage) or barrage.paused or veil.native or veil.unboundDue or veil.paused then return end
        if id == 1292989 then return self:SonyaWave(self.pull, at, false) end
        if barrage.sonyaAt or veil.canceled then return end
        -- 弹幕已经放完，撤下过期的笼罩。首次看见的弹幕只支持后续读条辨认，不据此重排波次。
        if at - origin < 43 or at - origin > 68 or barrage.firstBarrage then return end
        barrage.firstBarrage = at
        if veil.due then
            Discard(self, veil)
            self:Update(at)
        end
        return
    end
    if id == CHAIN and edge == "success" then
        OpeningTotems(self, at)
        return
    end
    local targets, anchors = self.byID[id], self.byAnchor[id]
    local cancels = self.byCancel[id]
    if not (targets or anchors or cancels) then return end
    if self.bounded then
        if targets then ObserveBounded(self, targets[1], anchors, at, edge) end
        return
    end
    local deep = self.deep
    if deep then
        if deep[SPRAY] then
            if deep.switchedAt and at < deep.switchedAt then return end
            -- A trailing short success from the old half cannot change
            -- the phase again before even the first new short cast.
            if edge == "success" and (id == PULSE or id == BREAKER) and id ~= deep.phase
                and NearHit(at, deep.switchedAt, 2) then return end
            -- Switch all four records together, only after accepting the hit.
            if id == ATTUNE or id == SPRAY then anchors = nil end
        elseif id == TOTEMS and NearHit(at, deep.resurgence, 4) then
            return
        elseif id == TOTEMS and edge == "success" and NearHit(at, deep.earlyBatch, 2) then
            -- 同波稍后收到普通召唤的明确成功，撤回较长的复苏估算。
            local r = deep[TOTEMS]
            if r.lastDue == deep.earlyBatch and r.due and not Protected(r) then
                r.due = r.lastDue + r.period
            end
            deep.earlyBatch = nil
        elseif id == RESURGENCE and edge == "success" then
            if NearHit(at, deep.resurgence, 4) then return end
            deep.resurgence = at
        elseif id == 1308194 and edge == "success" then
            if NearHit(at, deep.cocoon, 2) then return end
            deep.cocoon = at
        elseif id == GAZE and edge == "channel" then
            edge = "success" -- the preceding cast ended at channel start
        end
    end
    if self.pull.boss.boss == 1084 then
        local airborne = self.pull.deep and self.pull.deep.flying
        if id == 18435 and airborne or id == 1298428 and airborne == false then return end
        if id == 1298428 and edge == "start" and targets[1].lastObservation then
            targets[1].observedPeriod = 46.2
        end
    end
    local changed = false
    local cascade = edge == "channel" and id == 1288388
    if id == DREAM and edge == "success" then
        -- When Mechanics checks the caster, only the accepted boss edge is
        -- forwarded to Phase. A five-second start is never this proof.
        local phase = self.pull.phaseEvidence
        if self.pull.phaseSpells and self.pull.phaseSpells[id] and not (phase and phase.dreamSuccess == at) then return end
        local wake = self.byID[WAKE] and self.byID[WAKE][1]
        if wake and (SameDream(wake, at) or phase and phase.woke and at < phase.woke + wake.item.duration) then return end
        EnterDream(self, at, false)
        changed = true
    elseif id == WAKE and (edge == "success" or edge == "auraAdded") then
        -- 苏醒眩晕期间只撤掉落在窗口内的预估吐息，保留公开读条与原生计时。
        local breath = self.byID[1315237][1]
        if breath.due and not Protected(breath) and breath.due <= at + targets[1].item.duration then
            First(breath, nil)
            changed = true
        end
    end
    if id == 1271632 and edge == "success" and PrepareMark(self, id, at) then changed = true end
    if cancels and (edge == "success" or cascade or edge == "start" and id == 1271352) then
        for _, r in ipairs(cancels) do
            if not r.canceled and (not r.origin or at >= r.origin) then
                -- Cocoon breaks the regular cycle. Wait for gaze itself to
                -- restart it and never discard a live public deadline.
                if r.spec.id == GAZE or id == 1272794 then ClearForecast(r, true) else Discard(self, r) end
                changed = true
            end
        end
    end
    -- Cascade channel start only retires moon timers. All offsets are
    -- relative to the independent success edge, never the channel end.
    if cascade then
        if changed then self:Update(at) end
        return
    end
    if anchors then
        for _, r in ipairs(anchors) do
            if (r.spec.anchorEdge or "success") == edge and Reanchor(self, r, id, at) then
                changed = true
            end
        end
    end
    if targets then
        for _, r in ipairs(targets) do
            local live = r.spec.liveOnly
            local hasEnd = type(ends) == "number" and ends > at and ends - at <= 180
            local success = edge == "success" and r.spec.offset
            -- 腐烂的首领增益和引导是同一次。增益刷新不能推迟下一轮。
            local sameRot = id == 1258974 and NearHit(at, r.lastObservation, r.spec.tolerance)
            local match = (r.spec.observeEdge or "start") == edge or success
                or ((r.spec.alsoAura or id == WAKE) and edge == "auraAdded")
            if match and not sameRot and (not live or hasEnd and not r.native) then
                -- Only completion deadlines use the public end time. Start-based
                -- sequences must remain aligned to the observed starting edge.
                local hit = success and at or hasEnd and (live or r.spec.offset) and ends or at + (r.spec.offset or 0)
                if r.spec.earlyLead and edge == "start" then
                    r.warnedStart = NearHit(hit, r.warnedDue, r.spec.tolerance or 2) and at or nil
                end
                if ObserveHit(self, r, at, edge, hit, hasEnd) then
                    if deep then DeepObserved(self, r, edge, at, hit) end
                    changed = true
                end
            end
        end
    end
    if changed then
        if self.pull.boss.map == 2981 then at = math.max(at, API.Now()) end
        self:Update(at)
    end
end

-- Accept the same slot on either side of the shared wake. Never set
-- lastObservation, measured or confirmedIndex from anonymous evidence.
local function DeepWindow(r, at, wave, tolerance)
    if not r or r.paused or r.unboundDue or r.canceled or r.adjusted then return end
    if r.origin and at < r.origin or r.estimateAt and at <= r.estimateAt + 4
        or r.lastObservation and at <= r.lastObservation + 4 then return end
    if r.native then
        if wave and NearHit(at, r.due, 2) then return r.due, "native" end
        return
    end
    if NearHit(at, r.nativeHit, tolerance) then
        if wave and NearHit(at, r.nativeHit, 2) then return r.nativeHit, "native" end
        return
    end
    if not (r.origin or r.lastObservation) then return end
    if NearHit(at, r.due, tolerance) then return r.due, "current" end
    if wave and r.index == 2 then tolerance = math.min(tolerance, 4) end
    if NearHit(at, r.lastDue, tolerance) then return r.lastDue, "expired" end
end

local function MeasuredSpell(s, id, startedAt, at)
    if not startedAt or startedAt >= at then return end
    if id == 0 or id == ATTUNE or id == SPRAY then
        local prev = s.previous
        if not prev or prev ~= s.phase or startedAt < s.previousAt or at - s.previousAt > 17 then return end
        local candidate = prev == PULSE and ATTUNE or SPRAY
        if id ~= 0 and id ~= candidate then return end
        local other = s[candidate == SPRAY and ATTUNE or SPRAY]
        if NearHit(at, other.due, 2) or NearHit(at, other.lastDue, 2)
            or NearHit(at, other.lastObservation, 4) then return end
        id = candidate
    elseif id == PULSE or id == BREAKER then
        -- 仅在上一条长读条实际结束后，用新一条相符的短读条重新识别阶段。
        -- 下方仍须通过对应技能的时间窗，不凭预计时间直接切段。
        local split = s[id == PULSE and SPRAY or ATTUNE]
        if not split or not s.phaseAt or startedAt < s.phaseAt or at - s.phaseAt > (id == PULSE and 25 or 30) then return end
        if s.phase ~= id and (s.phase or split.estimateAt ~= s.phaseAt) then return end
        if id == BREAKER then
            local b = s[BREAKER]
            if math.abs(at - startedAt - 1) > .12 or not b.origin
                or (b.anchor ~= ATTUNE and b.origin ~= split.estimateAt) then return end
        end
    elseif id ~= PIERCE then
        return
    end
    local r = s[id]
    if r and math.abs(at - startedAt - r.spec.duration) <= .17 then return id end
end

local function SpiderDeath(self, npc)
    local s = self.deep
    if not s[GAZE] then return false end
    local r = npc == 271308 and s[PIERCE] or npc == 259902 and s[GAZE]
    if not r or r.deadCaster then return false end
    r.deadCaster = true
    Discard(self, r)
    if npc == 271308 then Discard(self, s[BLIGHT]) end
    Trace("timeDeath", r, npc)
    return true
end

-- Mechanics owns identity, same-cast completion and combination checks.
-- A native deadline may support a wave, but is never moved by that evidence.
function Timeline:DeepEvidence(pull, id, startedAt, at, kind)
    local s = self.deep
    if not s or pull ~= self.pull or pull.dead then return false end
    if API.Public then kind = API.Public(kind) end
    id, at = API.Number(id), API.Number(at)
    if not id or not at or not (at >= (pull.clockOrigin or 0) and at < math.huge) then return false end
    if kind == "death" then
        if not SpiderDeath(self, id) then return false end
    else
        local wave = (kind == "wave" or kind == "batch") and id == TOTEMS
        if kind == "measured" then
            startedAt = API.Number(startedAt)
            if id == CHAIN then
                if not startedAt or math.abs(at - startedAt - 3) > .17 then return false end
                return OpeningTotems(self, at), CHAIN
            end
            id = MeasuredSpell(s, id, startedAt, at)
        elseif not wave and not (kind == "gaze" and id == GAZE) then
            return false
        end
        local r = s[id]
        -- Only a corroborated batch widens the ordinary repeat window.
        -- Keep the tighter opener and the post-refill anchor separate.
        local tolerance = r and r.index > 1 and not r.native and r.spec.window or 2
        if wave and r then
            startedAt = API.Number(startedAt)
            if startedAt and startedAt >= (r.origin or 0) and startedAt <= at and at - startedAt <= 2.5 then
                tolerance = r.index > 1 and r.spec.waveTolerance or 4
            end
        end
        -- 连续两波新单位相距 30–40 秒时，后一波比普通周期显著提前。
        -- 只把下一格延长一次，不标记已确认复苏，也不增加提醒。
        local refill = kind == "batch" and r and r.index >= 3 and not s.resurgence and not s.earlyBatch
            and not Protected(r) and r.lastDue and (r.estimateAt == r.lastDue or r.lastObservation == r.lastDue)
            and at - r.lastDue >= 30 and at - r.lastDue <= 40 and NearHit(r.due, r.lastDue + r.period, .1)
        local due, slot = DeepWindow(r, at, wave, refill and r.period - 30 or tolerance)
        if not due or wave and s.resurgence and at < s.resurgence + r.spec.anchorDelay - 4
            and not (r.lastObservation and r.lastObservation > s.resurgence) then return false end
        r.estimateAt = at
        Trace("timeEstimate", r, at - due, r.index - (slot == "expired" and 1 or 0))
        if slot == "native" then return true end
        if slot == "current" then
            if r.sentVisual and r.alert then YHUD.RaidContext:Hide(r.alert) end
            Advance(self, r, at)
        else
            if r.due then r.due = r.due + at - due end
            r.lastDue = at
        end
        r.confirmedIndex = nil
        if refill and slot == "current" then
            s.earlyBatch = at
            r.due = at + r.spec.anchorDelay
        elseif id == PIERCE then
            r.due = at + r.observedPeriod
            CalibrateBlight(self, startedAt, at)
        elseif id == PULSE or id == BREAKER then
            ShortCast(s, id, at, true)
        elseif id == ATTUNE or id == SPRAY then
            SwitchHalf(self, id, at, true)
            if id == ATTUNE then
                local spray = s[SPRAY]
                if not Protected(spray) and NearHit(spray.due, at + spray.period - r.spec.anchorDelay, 2) then
                    spray.preparedDue = spray.due
                end
            end
        end
        self.corrections = self.corrections + 1
    end
    self:Update(math.max(at, API.Now()), false)
    return true, id
end

-- One state per relevant pull. A projection is a single approximate row.
-- It cannot start a forecast chain, confirm a cast, or submit audio.
local function Evidence(id, code, value)
    local c = YHUD.RaidContext
    if c.capture and c.PhaseSample then c:PhaseSample(id, code, value) end
end

local function Project(self, id, now, due, prepare)
    local r = self.byID[id][1]
    if r.native or r.adjusted or r.unboundDue or due <= now
        or r.lastObservation and now - r.lastObservation < 2 then return false end
    if r.sentVisual and r.alert then YHUD.RaidContext:Hide(r.alert) end
    First(r, now, due - now)
    r.projection = prepare and "prepare" or "clock"
    Evidence(id, 2, due - now)
    return true
end

-- 同条耗时和施法者等证据只支持下一条参考。保留真实记录与原生接管的优先级。
function Timeline:HintNext(pull, id, start, now, interval)
    local group = self.pull == pull and self.byID[id]
    local r = group and group[1]
    if not r or not r.observedPeriod or r.alert or pull.dead or not start or start > now
        or r.lastObservation and start <= r.lastObservation + (r.spec.tolerance or 2) then return end
    local due, window
    if id == 1291080 or id == 1272758 or id == 1272771 then
        if Protected(r) or r.paused then return end
        due, window = CastForecast(pull, r, start)
        if not due then
            -- 本组已经开始，先前的估计可能还差几帧才会到点。立即撤掉，不能再续一轮。
            if r.due then
                r.due, r.projection, r.liveWindow = nil, nil, nil
                self:Update(now, false)
            end
            return
        end
    else
        due = start + (interval or r.observedPeriod)
    end
    if r.projection and NearHit(due, r.due, .4) then return end
    if Project(self, id, now, due) then
        r.liveWindow = window
        r.occurrence = nil
        self:Update(now, false)
    end
end

local function Retire(self, id)
    local r = self.byID[id][1]
    if r.native or r.adjusted or r.canceled then return false end
    Discard(self, r)
    Evidence(id, 3)
    return true
end

local function Near(now, at, seconds)
    return at and now >= at and now - at <= seconds
end

-- Keep the clock of a measured mark separate from the person it affected.
-- Only a fresh gain can correct the NEXT mark. It never sends a dispel now.
local function MarkClock(self, s, id, now)
    local shadow = id == 1271352
    local r = self.byID[id][1]
    if Near(now, s[id], 12) or r.native or r.unboundDue or r.adjusted
        or Near(now, r.lastObservation, 3) then return end
    if not shadow and r.canceled then
        if not s.dark or now - s.dark < 30 then return end
        -- The first new moon is a measured edge, not a new combat start.
        Retire(self, 1271352)
        Retire(self, 1270651)
        First(r, now, 0)
        s.dark, s.barrier, s.cascade = nil, nil, nil
    elseif shadow then
        if not s.dark then
            Retire(self, 1271351)
            Retire(self, 1270650)
            Retire(self, 1286114)
            s.dark = now
        end
        if r.canceled then First(r, now, 0) end
    end
    s[id] = now
    if ObserveHit(self, r, now, "auraAdded", now, false, true) then
        Evidence(id, 5)
        self:Update(now)
    end
end

function Timeline:Returned(pull, now)
    if self.pull ~= pull or not self.linked or not self.linked.returning then return end
    local spit = self.byID[1263726][1]
    if spit.canceled then First(spit, nil) end
    if self.linked.returning.due then
        Discard(self, self.linked.returning)
        self:Update(now, false)
    end
end

local function Tide(self, s, event, id, now, actor)
    if event == "away" then
        if not actor or s.away and not s.returned then return end
        self.pull.tideAt, self.pull.tideActor, self.pull.tidePace, self.pull.tideSeen = nil, nil, nil, nil
        self.pull.tideUnit, self.pull.secondScream, s.spitActor = nil, nil, nil
        s.away, s.spitUntil, s.returned = actor, nil, nil
        s.leftAt, s.returnCast = now, nil
        -- Retire even an older native handle when this boss leaves.
        Discard(self, self.byID[1263086][1])
        if self.linked and self.linked.returning then
            Discard(self, self.byID[1263726][1])
            Discard(self, self.byID[1298627][1])
            First(self.linked.returning, now)
        end
        Evidence(1263086, 3)
        self:Update(now)
        return
    end
    if event == "return" then
        if actor == s.away and s.leftAt and not s.returned then
            s.returned = now
            self:Returned(self.pull, now)
            Evidence(1263086, 1, now - s.leftAt)
        end
        return
    end
    -- 回场后的第一条喷吐有时只收到完成。和已经核实的同一首领回场配对，
    -- 扣掉三秒喷吐再给一条静音窗。不能据此触发提前口令。
    if event == "success" and s.away and actor == s.away and s.returned
        and now >= s.returned and now - s.returned <= 11 and (id == 1263726 or id == 1263086) then
        s.away = nil
        self:Returned(self.pull, now)
        if id == 1263726 and Project(self, 1263086, now, now + (s.gap or 6) - 3) then
            self:Update(now, false)
        end
    end
    if event == "success" and actor and not s.away then
        -- 两种冷却都从开读算。只用成功的同一条喷吐排除下一条竞争施法。
        local pull = self.pull
        local pace = pull.tidePace or {}
        if id == 1263086 then
            pace.scream, pace.source = now - 2, actor
        elseif id == 1263726 and actor == s.spitActor and s.spitUntil and math.abs(now - s.spitUntil) <= .2 then
            local cast = pull.latest and pull.latest[id]
            pace.spit = s.spitUntil - 3
            pace.verified = cast and cast.start and not cast.done and math.abs(cast.at - pace.spit) <= .2
            pull.tideAt, pull.tideActor, pull.tideUnit = now, actor, nil
        end
        pull.tidePace = pace
        return
    end
    if event == "cancel" and id == 1263726 then
        self.pull.tideAt, self.pull.tideActor, self.pull.tideUnit = nil, nil, nil
        s.spitUntil, s.spitActor = nil, nil
        if self.byID[1263086][1].projection and Retire(self, 1263086) then self:Update(now) end
        return
    end
    if event ~= "start" then return end
    if id == 1263726 then
        s.spitUntil, s.spitActor = now + 3, actor
    elseif id == 1263086 and s.spitUntil and actor and actor == s.spitActor and not s.away then
        local gap = now + 2 - (s.spitUntil - 3)
        if gap >= 5 and gap <= 8 then s.gap = gap end
        s.spitUntil = nil
    end
    if not s.away then
        local r = self.byID[1263086][1]
        if id == 1263086 and r.canceled then First(r, now, r.spec.duration) end
        return
    end
    if actor ~= s.away then Evidence(1263086, 4); return end
    s.away = nil
    self:Returned(self.pull, now)
    local r = self.byID[1263086][1]
    if id == 1263086 then
        First(r, now, r.spec.duration)
    elseif id == 1263726 and (s.returned and Near(now, s.returned, 8) or not s.returned and actor ~= "boss1") then
        -- First hull: spit starts near 8, scream completes near 14.
        -- Reuse this spacing once, only after the same actor returns.
        local delay = s.gap or 6
        if Project(self, 1263086, now, now + delay, true) then self:Update(now, true) end
    else
        Evidence(1263086, 4)
    end
end

local function Eclipse(self, s, event, id, now, actor)
    if event == "gain" then return MarkClock(self, s, id, now) end
    if event == "success" and id == 1271632 then
        s.barrier, s.barrierActor = now, actor
    elseif event == "success" and id == 1288388 then
        s.cascade, s.dark = now, now
    elseif event == "channel" and id == 1288388 then
        s.flow, s.flowActor = now, actor
        Evidence(id, 1)
    elseif event == "stop" and id == 1288388 then
        local at = s.flow
        s.flow = nil
        if not at or Near(now, s.cascade, 20) then return end
        if not actor or actor ~= s.flowActor or actor ~= s.barrierActor or not Near(at, s.barrier, 10)
            or now - at < 7 or now - at > 14 then Evidence(id, 4); return end
        -- The offsets start at the beginning of the flow, never at its end.
        s.dark = now
        local changed
        for _, r in ipairs(self.byAnchor[id]) do
            local due = at + r.spec.anchorDelay
            -- 瀑流自然结束与已有互证一致时，保留原准备及已发标记，不降回单轮静默预计。
            local prepared = r.shadow and r.preparedDue and r.preparedDue == r.due and NearHit(due, r.due, 1.5)
            if not prepared and not r.anchor and not r.lastObservation and Project(self, r.spec.id, now, due) then
                changed = true
            end
        end
        if changed then self:Update(now) end
    elseif event == "cancel" and id == 1288388 then
        local r = self.byID[1271352][1]
        if s.flow and r.index == 1 and r.preparedDue and not (r.anchor or r.lastObservation or r.native) then
            if r.sentVisual then YHUD.RaidContext:Hide(r.alert) end
            r.preparedDue, r.prepareNext = nil, nil
            self:Update(now)
        end
        s.flow = nil
        Evidence(id, 3)
    end
end

-- 只认同一首领同一条的两秒完读。喊话后约 15.5 秒符合首轮旋风，
-- 后续在预计晶化后 11～14 秒再次吻合才开放下一轮准备。绝不补喊已过的爆发。
local function CrystalCast(self, s, now, actor)
    local r = self.byID[CRYSTAL][1]
    if not actor or self.pull.recovered or s.crystal or r.lastObservation or r.anchor or Protected(r) then return end
    if r.crystalClock then
        if not r.due or not r.lastDue or actor ~= s.crystalActor or r.index <= r.crystalClock + 1
            or now - r.lastDue < 11 or now - r.lastDue > 14 then return end
        r.crystalClock, r.preparedDue = r.index - 1, r.due
    else
        local start = s.yell
        if not start or s.crystalEstimate or now - start < 14 or now - start > 17 then return end
        First(r, start, r.spec.times[2])
        r.index, r.lastDue, r.crystalClock = 2, start + r.spec.first, 1
        CountOccurrence(r)
        s.crystalEstimate, s.crystalActor, s.yell = true, actor, nil
        Evidence(CRYSTAL, 2, r.due - now)
    end
    self:Update(now, false)
end

local function Crystal(self, s, event, id, now, actor)
    if event == "crystalCast" then return CrystalCast(self, s, now, actor) end
    if event == "slotRemoved" and id == 1288548 then
        -- 同槽的可读移除能给一次静默预估。直到真实施法或增益出现才允许推算后续轮次。
        local r = self.byID[1293889][1]
        if not s.crystal and not r.anchor and not r.lastObservation
            and Project(self, 1293889, now, now + r.spec.times[1], true) then
            s.crystalEstimate, s.yell, s.thornsActor = true, nil, actor
            self:Update(now)
        end
    elseif event == "yell" then
        if self.pull.clockOrigin and now - self.pull.clockOrigin > 10 and not s.crystal and not s.crystalEstimate
            and not Near(now, s.yell, 10) then
            s.yell = now
            Evidence(1293889, 1)
        end
    elseif id == 1293889 then
        -- 匿名槽移除本身不喊。仅同一首领的真实首轮晶化落在移除后的窗口内，
        -- 才允许后续按实测节奏准备。保留匿名身份，不写成已确认的移除。
        local r = self.byID[CRYSTAL][1]
        if actor and actor == s.thornsActor and r.origin and not r.lastObservation
            and (event == "success" or event == "bossAura")
            and math.abs(now - r.origin - r.spec.first) <= 1 then
            r.pairedRemoval = true
        end
        s.crystal = true
    elseif s.yell and not s.crystal and (id == 1289916 or id == 1286043) then
        local r = self.byID[1293889][1]
        if not Near(now, s.yell, 35) then s.yell = nil; Evidence(1293889, 6); return end
        local start = s.yell
        s.yell = nil
        if r.anchor or r.lastObservation then return end
        local index = now >= start + r.spec.times[1] and 2 or 1
        if Project(self, 1293889, now, start + r.spec.times[index]) then
            -- 保留刚过期的首轮供迟到的实测校正，第二轮以后使用正常周期。
            if index == 2 then
                r.index, r.lastDue = index, start + r.spec.times[1]
                CountOccurrence(r)
            end
            s.crystalEstimate = true
            self:Update(now)
        end
    end
end

-- 冰冻箭与同源首阵风互证，仅放行本阶段第二次提前准备，不确认武装或命中。
function Timeline:PrepareWind(pull, sample, at)
    local phase = pull.phaseEvidence
    if self.pull ~= pull or pull.dead or pull.recovered or not phase or phase.weapon ~= 1294274
        or not phase.arrowAt or phase.arrowAt >= sample.at or phase.arrowActor ~= (sample.guid or sample.unit)
        or phase.changed ~= sample.phase or phase.arrowAt < sample.phase - 2 then return end
    local r = self:Candidate(pull, WIND)
    if not r or r.origin ~= sample.phase or r.anchor or r.unboundDue or r.lastObservation
        or math.abs(at - sample.slot) > 1 or math.abs(sample.slot - r.origin - r.spec.anchorDelay) > .01 then return end
    if r.index == 1 and r.due == sample.slot then
        Advance(self, r, at)
    elseif r.index == 2 and r.lastDue == sample.slot then
        r.lastDue, r.due = at, at + r.spec.intervals[1]
    else return end
    r.preparedDue = r.due
    Trace("castShape", r, at - sample.slot, 14)
    self:Update(at)
end

local function Weapons(self, s, event, id, now, actor)
    if id == 1294274 or id == 1294270 then
        if event == "success" then
            s.weapon, s.changed = id, now
            s.arrowAt, s.arrowActor, s.pairedWind = nil, nil, nil
        end
        return
    end
    local frost = id == 1288850 or id == WIND
    if not frost and id ~= 1288961 then return end
    local form = frost and 1294274 or 1294270
    local anchor = self.byID[form][1]
    local due = anchor.due
    if not due or due > now + 2 then due = anchor.lastDue end
    if not due or now < due - 2 or now - due > 44 then return end
    local wind = self.byID[WIND][1]
    local first = due + wind.spec.anchorDelay
    if id == WIND then
        -- 明确的风由 Observe 自己对齐，先排第二轮会把成功边沿错算成第二轮。
        if event == "success" and actor and actor == s.arrowActor and s.arrowAt >= due - 2
            and s.arrowAt < now and math.abs(now - first) <= 2 then s.pairedWind = now end
        return
    end
    if frost and event == "success" then s.arrowAt, s.arrowActor = now, actor end
    -- 冰冻箭与开场表同一轮时，保留本来就允许的第一、三阵准备及已发标记。
    -- 不把箭当武装，第二、四阵仍须同源首阵互证。晚到的箭不能重置正在读的风。
    if frost and first > now and (wind.occurrence == 1 or wind.occurrence == 3)
        and not (wind.anchor or wind.lastObservation or Protected(wind) or wind.paused)
        and NearHit(first, wind.due, 2) and (not s.changed or due > s.changed + 3
            or due == s.changed and wind.projection == "clock" and event == "success") then
        s.weapon, s.changed = form, due
        wind.origin, wind.index, wind.due = due, 1, first
        if event == "success" or wind.sentVisual or wind.sentSound then
            wind.projection, wind.preparedDue = nil, first
        else
            wind.projection = "clock"
        end
        self:Update(now)
        return
    end
    if s.changed and due <= s.changed + 3 then return end
    s.weapon, s.changed = form, due
    local changed
    if frost then
        local nextAt = first > now and first or first + wind.spec.intervals[1]
        if nextAt > now and Project(self, 1285990, now, nextAt) then
            -- Preserve interval position, without granting a confirmed frost anchor.
            wind.origin = due
            wind.index = nextAt > first + 10 and 2 or 1
            changed = true
        end
    else
        s.arrowAt, s.arrowActor, s.pairedWind = nil, nil, nil
        changed = Project(self, WIND, now, due + wind.spec.alternateDelay)
    end
    if changed then self:Update(now) end
end

local function Forms(self, s, event, id, now, actor)
    if not actor then return end
    if event == "success" and (id == 1289136 or id == 1289137) then
        s.member, s.form, s.formAt = actor, id, now
        return
    end
    if event ~= "model" and event ~= "formAura" or s.member and s.member ~= actor then return end
    local r = self.byID[1289145][1]
    if event == "formAura" then
        if id ~= 1289136 and id ~= 1289137 or s.form == id then return end
        local wasBear = s.form == 1289137
        s.member, s.form, s.formAt = actor, id, now
        if id == 1289136 then
            if wasBear and Retire(self, 1289145) then self:Update(now) end
        elseif Project(self, 1289145, now, now + r.spec.anchorDelay, true) then
            self:Update(now)
        end
        return
    end
    if id == 1289136 and s.form == 1289137 then
        s.form, s.formAt = id, now
        if Retire(self, 1289145) then self:Update(now) end
        return
    end
    if Near(now, s.modelAt, 1) then return end
    if s.form == 1289137 and Near(now, s.formAt, 45) then return end
    local fromCat = s.form == 1289136 and now - s.formAt >= 27 and now - s.formAt <= 33
    if id ~= 1289137 and (id or not fromCat) then return end
    if Near(now, s.formAt, 20) or r.native or r.anchor == 1289137 and r.index == 1 and r.due then return end
    s.modelAt, s.member, s.form, s.formAt = now, actor, 1289137, now
    if Project(self, 1289145, now, now + r.spec.anchorDelay, true) then self:Update(now) end
end

local function Dream(self, s, event, id, now, actor)
    if id == WAKE and (event == "success" or event == "bossAura") then
        s.dream, s.dreamSuccess, s.model, s.buff, s.woke = nil, nil, nil, nil, now
        return
    end
    if Near(now, s.woke, 8) then return end
    if event == "model" then
        if Near(now, s.model, 1) then return end
        s.model, s.modelActor = now, actor
        Evidence(1270648, 1)
    elseif id == 1270810 and event == "gain" then s.buff = now
    elseif id == DREAM then
        if event == "cancel" then
            s.dream, s.dreamSuccess = nil, nil
            if s.castProjection and self.byID[1270648][1].projection and Retire(self, 1270648) then
                s.projected, s.castProjection = nil, nil
                self:Update(now)
            end
            return
        end
        if event == "start" then s.dream, s.dreamActor = now + 5, actor end
        if event == "success" then s.dream, s.dreamSuccess = now, now; return end
    else return end
    local r = self.byID[1270648][1]
    if Near(now, s.projected, r.spec.anchorDelay) or SameDream(r, now) or r.projection and r.projection ~= "opening" then return end
    -- 玩家从明确无到有可单独计时。模型变化只接受首个梦境窗口，或与同首领开读配对。
    -- 这两条路径都不标记入梦成功，也不发布个人点名和苏醒口令。
    local gain, fromCast
    if event == "gain" then
        gain = s.buff
    elseif s.model and s.dream and s.dreamActor and s.dreamActor == s.modelActor
        and s.dream <= now + .3 and math.abs(s.dream - s.model) <= 1.5 and now - s.dream <= 2 then
        gain, fromCast = s.dream, true
    elseif event == "model" and actor and not s.dream and not self.pull.recovered then
        local dream = self.byID[DREAM][1]
        if dream.origin and not (dream.native or dream.adjusted or dream.unboundDue or dream.lastObservation)
            and math.abs(now - dream.origin - dream.spec.first) <= calibrationWindows[DREAM] then
            gain = now
        end
    end
    if not gain then return end
    if Project(self, 1270648, now, gain + r.spec.anchorDelay) then
        s.projected, s.castProjection = now, fromCast
        self:Update(now)
    end
end

-- 野性形态完成后短时间内三个技能依次出现。起读时先排静音窗，完成时校准，
-- 中断只回收带有本次标记的预测。计时本身不算一次技能命中。
local wildDelay = { [1269624]=.8, [1269603]=2, [1269904]=14 }
local function Wild(self, s, event, id, at, actor, ends)
    if event == "beast_change" then return BeastForm(self, nil, at) end
    if id ~= 1269150 or s.wildEnded or self.pull.clockOrigin and at < self.pull.clockOrigin then return end
    local r = self.byID[id][1]
    local now = math.max(at, API.Now())
    if event == "wild_start" then
        if s.wildAt then return end
        s.wildAt = at
        if not (r.native or r.paused or r.unboundDue) then
            local finish = API.Number(ends)
            local span = finish and finish - at
            First(r, at, span and span > 0 and span <= 30 and span or r.spec.first)
            r.projection = "clock"
            Evidence(id, 2, r.due - at)
        end
        for spell, delay in pairs(wildDelay) do
            local past = self.byID[spell][1]
            if r.due and not r.paused and r.due > now and not Protected(past)
                and not (past.lastObservation and past.lastObservation >= at) then
                First(past, nil)
                past.beastAt, past.wildCycle = nil, nil
                past.lastDue, past.due, past.liveWindow = at, r.due + delay, spell == 1269904 and 3 or 1
                past.projection = "wild"
            end
        end
    elseif event == "wild_end" then
        if s.wildAt and at < s.wildAt then return end
        s.wildAt, s.wildEnded = nil, at
        Discard(self, r)
        for spell, delay in pairs(wildDelay) do
            local prior = self.byID[spell][1]
            if not Protected(prior) and not (prior.lastObservation and prior.lastObservation >= at - 1) then
                local expired = prior.lastDue and prior.lastDue >= at - 1 and not prior.due
                First(prior, nil)
                prior.wildCycle, prior.beastAt, prior.occurrence = nil, nil, nil
                if not expired and at + delay > now then
                    prior.lastDue, prior.due, prior.liveWindow = at, at + delay, spell == 1269904 and 3 or 1
                    Trace("timeAnchor", prior, id, delay)
                end
            end
        end
        Evidence(id, 1)
    else return end
    local forms = self.linked.forms
    -- 开读只暂停通用变形，保留原始截止时间和轮次。确认完成才撤销。
    if event == "wild_end" then Discard(self, forms) else forms.paused = true end
    self:Update(now, false)
end

local phases = { [3345]=Tide, [3341]=Eclipse, [3342]=Crystal, [3343]=Weapons, [3347]=Forms, [3348]=Dream, [3349]=Wild }
function Timeline:Phase(pull, event, id, now, actor, ends)
    if self.pull ~= pull or pull.dead then return end
    local fn = phases[pull.boss.boss]
    if not fn then return end
    local s = pull.phaseEvidence
    if not s then s = {}; pull.phaseEvidence = s end
    fn(self, s, event, id, now, actor, ends)
end

function Timeline:Interrupted(id, at)
    if id == 1298428 then return end
    local targets = self.byID and self.byID[id]
    if not targets then return end
    local changed = false
    for _, r in ipairs(targets) do
        local s = self.deep
        if s and r.lastEdge == "start" and NearHit(at, r.lastObservation, r.spec.duration + .5) then
            if r.spec.earlyLead then
                r.warnedDue, r.warnedStart, r.earlyFirst, r.confirmedIndex = nil, nil, nil, nil
            end
            if s.previous == id then
                s.previous, s.previousAt, s.third = nil, nil, nil
            elseif id == PIERCE then
                local b = s[BLIGHT]
                if self.pull.clockOrigin and b.index == 1 and b.due and not Protected(b) then
                    b.due = self.pull.clockOrigin + b.spec.first
                end
            elseif id == SPRAY and r.sentVisual then
                YHUD.RaidContext:Hide(r.alert)
            end
        end
        if id == 1269150 and self.pull.phaseEvidence and self.pull.phaseEvidence.wildAt then
            self.pull.phaseEvidence.wildAt = nil
            -- 由下方 Update 跳过已过期的窗口，不重启开场序列。
            self.linked.forms.paused = nil
            if not r.native then First(r, nil) end
            for spell in pairs(wildDelay) do
                local prior = self.byID[spell][1]
                if prior.projection == "wild" and not Protected(prior) then First(prior, nil) end
            end
            changed = true
        elseif id == 1263086 and not r.canceled and (r.due or r.unboundDue) then
            Discard(self, r)
            changed = true
        elseif r.adjusted and r.due and (r.due >= at or r.observedPeriod or r.alert and r.lastEdge == "start") then
            r.adjusted, r.confirmedIndex = nil, nil
            Advance(self, r, r.due)
            UndoOccurrence(r)
            changed = true
        elseif not r.native and r.lastEdge == "start" and r.lastDue
            and r.lastDue == r.lastObservation and math.abs(at - r.lastDue) <= (r.spec.tolerance or 2) then
            if r.previousOccurrence then
                UndoOccurrence(r)
                changed = r.due ~= nil or changed
            end
            if (r.observedPeriod or r.alert) and r.due then
                -- The shared wake ran before the interrupt in the same cast.
                r.confirmedIndex = nil
                if r.observedPeriod then r.due = nil end
                changed = true
            end
        end
    end
    if changed then self:Update(at) end
end

function Timeline:Native(id, remove, batch)
    if not (self.pull and id) then return end
    local r = self.native[id]
    local state, spell, at
    if not remove then state, spell, at = API.NativeEvent(id) end
    if state == "finished" and r then
        -- A delayed state notification is not a new completion clock.
        local now = API.Now()
        WithdrawPrep(r)
        r.due = r.paused and now or math.min(now, r.due)
        r.confirmedIndex = r.index
        if r.observedPeriod and (r.spec.period or r.spec.estimateNext) then r.adjusted = true end
        Complete(self, r, now, true)
    elseif remove or state == "removed" or (not state and r) then
        if not r then return end
        WithdrawPrep(r)
        DetachNative(self, r, not remove and not state)
        r.unboundDue, r.due, r.adjusted = r.due, nil, nil
    elseif state == "paused" and r then
        if r.paused then return end
        WithdrawPrep(r)
        r.paused = true
    elseif state == "active" then
        local list = self.byID[spell]
        if not list or #list ~= 1 or r and r ~= list[1] then return end
        r = list[1]
        if OutsidePhase(r, at) or r.measured or r.retiredNative == id or r.native and r.native ~= id then return end
        if r.openingOnly and r.alert then
            local due = r.due or r.unboundDue
            if not due then return end
            -- The next scream can be published before the overdue wake runs.
            if spell == 1263086 and not r.native and math.abs(at - due) > (r.spec.tolerance or 2) then return end
        end
        if not r.native then
            if r.spec.requiresAnchor and r.anchor and not InBurstWindow(r, at) then return end
            if self.bounded then
                local tolerance = r.spec.tolerance or 2
                if r.lastObservation and at <= r.lastObservation + tolerance then return end
                -- A finished native slot does not predict another one. If
                -- its successor is actually published, keep a known count.
                local due = r.due or r.unboundDue
                if not due and r.nativeHit and r.nativeHit == r.lastDue and r.observedPeriod then
                    due = r.nativeHit + r.observedPeriod
                end
                if not NearHit(at, due, tolerance) and not NearHit(at, r.lastDue, tolerance) then
                    r.occurrence, r.previousOccurrence = nil, nil
                end
            end
            if r.lastDue and math.abs(at - r.lastDue) <= (r.spec.tolerance or 2) then
                if r.lastDue == r.lastObservation or r.adjusted then return end
                RestorePrevious(r)
            end
            Align(self, r, at)
        elseif not r.paused and r.due == at then
            return
        end
        self.native[id] = r
        Trace("timeNative", r, at - API.Now(), r.index)
        r.carryGap, r.liveWindow = nil, nil
        r.due, r.native, r.paused, r.projection = at, id, nil, nil
    else
        return
    end
    if not batch then self:Update(API.Now()) end
end

function Timeline:NativeRefresh()
    if not self.pull then return end
    local list = API.NativeList()
    if not list then return end
    local keep = {}
    for _, raw in ipairs(list) do
        local id = API.Number(raw)
        if id then keep[id] = true end
    end
    -- Release old owners before binding replacements for the same spell.
    for id in pairs(self.native) do
        self:Native(id, not keep[id], true)
        keep[id] = nil
    end
    for _, raw in ipairs(list) do
        local id = API.Number(raw)
        if keep[id] then self:Native(id, false, true); keep[id] = nil end
    end
end
