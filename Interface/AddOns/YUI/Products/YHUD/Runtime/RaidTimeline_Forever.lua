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
local BREATH, DREAM_WINDOW = 1315237, 3
-- 只对有开读、同条完读的五秒施法放宽识别，模型变化等单一信号仍沿用原窗口。
local DREAM_MIN, DREAM_MAX = 50, 62
-- 苏醒后第一口可能先于闪电。只为同条完读采样，12.5–22 秒不作展示周期。
local WAKE_CENTER, WAKE_WINDOW = 17.25, 4.75

local function SetRows(rows, planned)
    local view = YHUD.RaidView
    if view then view:SetTimeline(rows, planned) end
end

local function Scheduled(a, b)
    if a.at == b.at then return a.uid < b.uid end
    return a.at < b.at
end

local function Earlier(a, b)
    local left, right = a.opensAt or a.at, b.opensAt or b.at
    if left ~= right then return left < right end
    return Scheduled(a, b)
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
    record.pendingNativeAt = nil
    if record.spec.resumedPeriod or record.spec.floodClock or record.spec.id == 1263726 then
        record.returnWindow, record.cycleFrom, record.floodActor, record.lateCycle = nil, nil, nil, nil
        record.shotActor, record.shotPair, record.blockedUntil = nil, nil, nil
    end
    record.previewStart = nil
    if record.backupAt or record.backupSource or record.spitCheck then
        record.backupAt, record.backupSource, record.spitCheck = nil, nil, nil
    end
    record.optionalDue = nil
    record.wildClock = nil
    record.rangeRow, record.delayedRow = nil, nil
    record.projection, record.stopAfter = nil, nil
    record.carryGap, record.liveWindow = nil, nil
    record.markPlan, record.markShift, record.attractionActor = nil, nil, nil
    record.preparedDue, record.pairedRemoval = nil, nil
    record.crystalClock, record.breathClock = nil, nil
    if record.spec.id == BREAKER then record.projectedSplit = nil end
    record.mistAt, record.mistActor, record.prepareNext, record.firstMoon = nil, nil, nil, nil
    local spec = record.spec
    if spec.snowRepeat then record.snowLate, record.snowClosed = nil, nil end
    if spec.fungusGap then record.fungusAt, record.fungusSource, record.rotPlan = nil, nil, nil end
    if spec.rotClock then record.rotActor, record.rotFinished = nil, nil end
    if spec.tetherReturn then
        record.hauntAt, record.hauntSource, record.tetherActor, record.hauntShift = nil, nil, nil, nil
    end
    if spec.ruinOpening then record.ruinShort, record.ruinQuick, record.observedPeriod = nil, nil, spec.observedPeriod end
    if spec.id == PIERCE then record.pierceBand, record.silentPierce = nil, nil end
    if spec.id == GAZE then record.chaseSource = nil end
    if spec.id == BLIGHT then record.blockingBar, record.blockFrom, record.blockEnd = nil, nil, nil end
    if spec.id == 18435 then
        record.openingAt, record.openingActor, record.openingSpent = nil, nil, nil
        record.flameActor, record.spentDue, record.flameSuccess = nil, nil, nil
        record.pairedFlame, record.pairedActor, record.shortFlame = nil, nil, nil
    end
    if spec.rotEnd then record.breathSource, record.rotFrom, record.rotTo, record.rotResume = nil, nil, nil, nil end
    if spec.id == BREATH then
        record.wakeSample, record.breathDelay = nil, nil
        record.wakeReturn, record.breathRow, record.gapBreath = nil, nil, nil
    end
    if spec.earlyLead then
        record.earlyFirst = anchor == ATTUNE and origin + delay or nil
        record.warnedDue, record.warnedStart, record.warnedTicket = nil, nil, nil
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

local function LastDreamBreath(r, hit)
    local sample = r.wakeSample
    return sample and sample.wakeAt > r.origin and math.abs(hit - sample.wakeAt) <= r.spec.tolerance
end

local function NextGap(record)
    local spec, i = record.spec, record.index
    -- 风和怒吼的阶段证据只覆盖当前一组。跨组只续预测，重载后不猜轮序。
    if record.phaseLimit and not record.origin then return end
    if record.stopAfter or record.twoOnly and i == 2 then return end
    -- 末轮的公开开读可能在苏醒时被打断。到期本身不算成功，迟到的同条成功仍能接续。
    if record.wakeSample and record.lastEdge == "start" and record.due and LastDreamBreath(record, record.due) then return end
    -- 飓风有整场不启用的情况。开场只留一个内部核对点，之后最多空过一轮。
    if spec.id == 1289129 and not (record.native or record.adjusted)
        and (not record.confirmedIndex or i > record.confirmedIndex + 1) then return end
    -- 两次同节奏吐息才开放本阶段的连续预估，不能靠到点累积证据。
    if record.breathClock and i < 21 and not record.native then return record.observedPeriod end
    -- 黑龙两场开场第二次火息均接近 34 秒。只补这一格，落地、重载和原生条到期不外推。
    if spec.id == 18435 and i == 1 and record.origin and not record.native then return record.observedPeriod end
    if record.crystalClock and not record.native and not record.adjusted
        and i >= record.crystalClock + 2 then return end
    local times = record.finalRaven and spec.finalTimes or spec.times
    local intervals = spec.intervals
    -- 仅从有效开战时钟续排稳定技能。原生计时、战中恢复和超出样本范围的
    -- 实测仍只按各自证据处理，不启动新的整组开场。
    if spec.forecastLimit and record.origin and not record.native and i < spec.forecastLimit then
        -- 白霜只延后眼前这一轮。没见到风暴引导时，下一轮仍按开场时钟走。
        if spec.id == 1302882 and i == 1 and record.due == record.delayedDue
            and record.delayedFrom and not record.adjusted then
            return record.observedPeriod - (record.due - record.delayedFrom)
        end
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
    -- 入梦可能插在第二次或第三次吐息后。仅停掉跨入开读窗口的开场外推，
    -- 否则时长受限时三秒和五秒同时入选，机制层会放弃整根匿名读条。
    if record.spec.id == BREATH and record.due and record.origin and record.origin == Timeline.pull.clockOrigin then
        local dream = Timeline.byID[DREAM][1].spec
        local finish = record.origin + dream.first
        if record.due >= finish - dream.offset - DREAM_WINDOW
            and (not record.lastObservation or record.lastObservation <= finish + DREAM_WINDOW) then
            record.due, record.breathClock = nil, nil
        end
    end
end

local function ClearBeastStart(r)
    r.formBar, r.formToken, r.formActor, r.formSpell = nil, nil, nil, nil
    r.formDue, r.formSaved, r.formCastEnd = nil, nil, nil
end

local function Advance(self, record, at)
    record.pendingNativeAt = nil
    local gap = NextGap(record)
    -- 普通变形开读只校这一格。没等到成功时，下一格仍接原表。
    if record.formDue then
        if not record.spec.blockCast and at == record.formDue and not (record.native or record.adjusted) then
            at = record.formSaved or at
        end
        ClearBeastStart(record)
    end
    -- 腐烂只推迟当前一口。漏读成功时仍从原表推下一格，真正的成功照常校时。
    if record.rotTo then
        if at == record.rotTo and record.due == at and not (record.adjusted or record.native
            or record.unboundDue or record.canceled or record.paused) then at = record.rotFrom end
        record.rotFrom, record.rotTo = nil, nil
    end
    -- 印记或强化只校一格。缺少实测时，下格仍按原表续排。
    if record.markPlan then
        if not record.adjusted and not record.native and at == record.markShift then at = record.markPlan end
        record.markPlan, record.markShift = nil, nil
    end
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
    local tolerance = r.spec.id == DREAM and DREAM_MAX - r.spec.first or r.spec.tolerance or 2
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
    self.task, self.wakeAt, self.master, self.multi = nil, nil, nil, nil
end

local function Index(index, id, record)
    if not id then return end
    local list = index[id]
    if not list then list = {}; index[id] = list end
    list[#list + 1] = record
end

-- 预告的声音归属独立于时间轴条目。回场计时没有法术编号，不给旧条补写编号或 itemKey。
local prepareIDs = { kick=1292753, avatar=1292836, marks=1296016, screech=1269585, returning=1287664, haunt=1269872 }
local multiSpec = { id=1288961, first=12.2, secondGap=20.7 }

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
    -- 多重射击只借用本场的唤醒任务，不进入可见计时、原生绑定或轮次统计。
    if boss == 3343 and origin and pull.items.cue1288961 then
        self.multi = { spec = multiSpec, prepareItem = pull.items.cue1288961,
            origin = origin, fireAt = origin, due = origin + multiSpec.first }
    end
    for i = 1, #timers do
        local spec = timers[i]
        if spec.firstLate or spec.repeatLate or spec.spiritLate or spec.wakeRange or spec.shortLate or spec.totemTail or spec.slamTail or spec.tetherReturn then
            self.records.ranged = true
        end
        local prepareID = prepareIDs[spec.key]
        local record = {
            spec = spec, key = pull.boss.boss .. "." .. spec.key,
            item = pull.items[spec.itemKey], alert = pull.items[spec.alertKey],
            prepareItem = prepareID and pull.items["cue" .. prepareID],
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

function Timeline:ReadPreparations()
    local ctx = YHUD.RaidContext
    if not self.pull or not ctx.Preparation then return end
    for _, r in ipairs(self.records) do
        local prep = ctx:Preparation(r.prepareItem or r.item)
        r.prepareLead = prep and prep.lead
    end
    if self.multi then
        local prep = ctx:Preparation(self.multi.prepareItem)
        self.multi.prepareLead = prep and prep.lead
    end
end

-- Read settings at pull/profile changes, never for every timer tick or combat event.
function Timeline:ReadLeads()
    if not self.pull then return end
    self:ReadPreparations()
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
        if API.ConfirmedDead and API.ConfirmedDead("boss1") then return end
        local context = YHUD.RaidContext
        local sent, ticket = context:Emit(r.item, "timer", left, false, true)
        if sent == true then
            r.warnedDue = r.due
            r.warnedTicket = ticket
            local ctx = YHUD.RaidContext
            if ctx and ctx.capture and ctx.Witness then ctx:Witness("breakerLead", r.spec.id) end
        end
        return
    end
    YHUD.RaidContext:Emit(r.alert, r.projection and "estimate" or "timer", left > 0 and left or 2, visual, not visual)
end

local function Warn(self, r, now, wake, deadline, field, lead)
    if r[field] or r.prepOnly and r[field] == false then return deadline end
    local warn = r.due - lead
    -- 出梦准备音给同批救人留出与出梦爆发相同的优先时间。沿用本条的唤醒，不推迟画面。
    if r.spec.id == WAKE and field == "sentSound" and lead >= 1 and self.pull.items and self.pull.items.rescue then
        local rules = YUI.Sound and YUI.Sound.RaidRules
        if rules and rules.WantsEvent and rules:WantsEvent(self.pull.items.rescue) then warn = warn + .15 end
    end
    if warn > now then
        if r[field] == false then r[field] = nil end
        return math.min(warn, deadline)
    end
    if r[field] == false then return deadline end
    local rescue = r.spec.id == WAKE and field == "sentSound" and self.pull.rescueUntil
    if (wake == "pull" or wake and now - warn < 0.8)
        and (not self.pull.dead or self.pull.watchRaid and r.alert and r.alert.raidWide)
        and not (rescue and now < rescue)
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
    if r.projection then
        -- 入梦与梦中首口分别同条完读且来源一致，只准这一轮的提前准备。
        return r.spec.id == WAKE and r.projection == "clock" and r.preparedDue == r.due
            and not (r.native or r.adjusted or r.paused or r.canceled or r.unboundDue)
    end
    -- 开场时钟只允许团队准备，不确认施法、阶段、点名或零提前量的行动指令。
    if r.origin and not (r.canceled or r.unboundDue or r.adjusted or r.native) then
        if r.spec.id == 1315307 then return true end
        if r.spec.id == WIND and r.origin == Timeline.pull.clockOrigin and not r.anchor
            and not r.lastObservation and r.index <= 4 then return true end
        if r.crystalClock and r.preparedDue == r.due then return true end
        if r.spec.id == CRYSTAL and not Timeline.pull.legacy81 and r.index > 1 and r.lastDue and r.lastDue == r.lastObservation
            and r.confirmedIndex == r.index - 1 and not Timeline.pull.recovered then
            -- 喊话只能给首格。长者本体本轮实际获得晶化且与阶段吻合，才准备紧接的一轮。
            local s = Timeline.pull.phaseEvidence
            if s and s.crystalGain == r.lastDue and s.yell == r.origin
                and math.abs(r.due - r.origin - r.spec.times[2] - (r.index - 2) * r.spec.period) <= 1 then
                return true
            end
        end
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

-- 苏醒预计可以先于原生条建立，也可能在暂停中才拿到入梦成功。
-- 只同步同一阶段的弱预计，不改已观测到的苏醒和首口。
local function SyncWakeClock(self, at)
    local s = self.byID[BREATH][1].wakeSample
    if not s or s.actual or s.closed then return end
    s.blocked = not at
    if at and s.wakeAt ~= at then
        s.wakeAt, s.due = at, at + WAKE_CENTER
        s.lightning, s.withdrawn = nil, nil
        if s.early and (at - s.early < 3.2 or at - s.early > 5.2) then s.early = nil end
    end
end

-- 漏读时的单格只画在时间轴上。不能写入 due、确认轮次或为读条识别和准备声提供依据。
local function Backup(r, from, gap, early, late, wait)
    r.backupFrom, r.backupAt = from, from + gap
    r.backupEarly, r.backupLate, r.backupWait = early, late, wait
end

local function Complete(self, r, now, wake)
    if r.native then
        if r.spec.id == WAKE then
            SyncWakeClock(self, r.due)
        elseif r.wakeSample and r.due >= r.wakeSample.wakeAt + 9.5 then
            -- 原生首口已结束，不再补出同一口。梦末的原生条仍允许醒后另补。
            r.wakeSample.closed = true
        end
    end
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
    -- 开场实测第二次穿刺约在 26–31 秒读完，闪电链约在 18–21 秒开读。
    -- 只从未校正的本场首格接一次。已收到首招时仍按原来的实测倒数。
    local id, pull = r.spec.id, self.pull
    if r.spec.wildCountdown and r.backupSource then
        -- 已经完整读完十五秒。即使看不见首发，仍可从这次完读给第二轮一个范围。
        -- 只限原来的首发格，换形、真实出招或原生接管均优先。
        local from = r.backupSource
        r.backupSource = nil
        if not (pull.dead or pull.recovered or r.native or r.retiredNative or r.adjusted or r.canceled
            or r.unboundDue or r.lastObservation and r.lastObservation >= from - 1) then
            if id == 1269904 then Backup(r, from, 27.5, 3.5, 3.5)
            elseif id == 1269624 then Backup(r, from, 22, 2.5, 2.5)
            elseif id == 1269603 then Backup(r, from, 20.5, 3.5, 3.5) end
        end
    end
    if id == 1306438 and r.backupSource then
        -- 首次迷雾通常略早于首击。先走完原来的坦克预警，后面只接一格参考。
        if not (pull.dead or pull.recovered or r.native or r.retiredNative or r.lastObservation
            or r.adjusted or r.canceled or r.unboundDue) and r.index == 1 and r.origin == pull.clockOrigin then
            Backup(r, r.backupSource, r.origin + 70.6 - r.backupSource, 1.6, 1.6)
        end
        r.backupSource = nil
    end
    if (id == PIERCE or id == CHAIN) and not (pull.legacyTimeline or pull.dead or pull.recovered or r.native
        or r.adjusted or r.unboundDue or r.canceled or r.deadCaster or r.stopAfter)
        and pull.clockOrigin and r.observedPeriod then
        local opening = r.index == 1 and r.origin == pull.clockOrigin and not (r.lastObservation
            or r.estimateAt or r.projection or r.anchor or r.retiredNative)
            and r.due == r.origin + r.spec.first
        if opening or r.backupSource and r.due == r.backupSource + r.observedPeriod then
            -- 闪电链按开读计时，但同条复核还要等三秒成功。留出迟到余量，避免跳两次数字。
            local wait = id == CHAIN and r.due + (opening and 4.5 or r.spec.repeatLate + 3.2)
            Backup(r, r.due, r.observedPeriod, r.spec.repeatEarly, r.spec.repeatLate, wait)
        end
        r.backupSource = nil
    end
    -- 歌木的推进是瞬发，受限时可能整轮都拿不到编号。开场两颗结束后仍保留
    -- 下一颗的时间窗，覆盖先出风暴和直接推进两种节奏。只补一格，绝不当作施法。
    if id == 1295752 and not (pull.legacyOrb or pull.previousPlans or pull.legacyTimeline or pull.dead or pull.recovered
        or r.native or r.adjusted or r.unboundDue or r.canceled or r.deadCaster or r.pushAt or r.retiredNative)
        and pull.clockOrigin and r.origin == pull.clockOrigin and not r.orbPaired
        and (r.index == 2 and not r.lastObservation and math.abs(r.due - r.origin - r.spec.times[2]) < .001
            or r.lastObservation and r.lastObservation <= r.origin + 27
                and math.abs(r.due - r.lastObservation - 21.4) < .01) then
        Backup(r, r.due, 41, 6.5, 6)
    end
    Advance(self, r, r.due)
end

-- An identified attunement covers only its first two hits. A measured
-- first hit can independently calibrate the second, never the third.
local function CanPrepareBreaker(self, r)
    if not r.origin or r.adjusted or r.stopAfter
        or not YHUD.RaidContext:Accepts(r.item.who) then return false end
    if self.deep.phase ~= BREAKER then
        return not self.deep.phase and r.index == 1 and r.preparedDue and r.preparedDue == r.due
            and self.deep[ATTUNE].estimateAt == r.origin and not (r.native or r.unboundDue or r.canceled)
    end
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
    if not r or pull ~= self.pull or pull.dead or not r.warnedStart or r.warnedStart ~= API.Number(at) then return false end
    local rules = YUI.Sound and YUI.Sound.RaidRules
    return not r.warnedTicket or not (rules and rules.ConsumeAdvance) or rules:ConsumeAdvance(r.warnedTicket)
end

local function WakeEvidence(variant)
    local ctx = YHUD.RaidContext
    if ctx.capture and ctx.Witness then ctx:Witness("wakeBreath", BREATH, variant) end
end

-- 弱预计与实测共用行标识，不写入正常周期、改变轮数或占用同条完读的核验窗口。
local function BreathEstimate(r, rows, start, due, soonest, name)
    local spec, item = r.spec, r.item
    rows[#rows + 1] = {
        uid = r.key, id = BREATH, at = due, startedAt = start, estimated = true, possible = true,
        icon = spec.icon or item.icon, name = name or spec.name or item.name, window = 1.5,
        categoryName = spec.categoryName, category = spec.category, dispel = spec.dispel,
    }
    return (not soonest or due < soonest) and due or soonest
end

-- 梦末真成功已经排出的下一格优先。无新证据，到点即收，不自行续排。
local function FirstBreath(r, rows, now, soonest)
    local s = r.wakeSample
    if r.native or r.adjusted or r.unboundDue or r.paused or r.canceled or s.closed or s.blocked then return soonest end
    if now < s.wakeAt then
        if not soonest or s.wakeAt < soonest then return s.wakeAt end
        return soonest
    end
    if r.due then return soonest end
    local due = s.early and s.early + 21 or s.lightning and s.lightning + 3.5 or s.wakeAt + 14.5
    if due <= now then
        s.closed = true
        return soonest
    end
    local variant = s.early and 3 or s.lightning and 4 or 2
    if s.shown ~= variant then
        s.shown = variant
        WakeEvidence(variant)
    end
    -- 共用本次时间轴唤醒，只在原格上标出已接近最早开读时间。
    local ready, name = s.wakeAt + 9.5
    if now >= ready then
        name = "! " .. (r.spec.name or r.item.name)
    elseif not soonest or ready < soonest then
        soonest = ready
    end
    return BreathEstimate(r, rows, s.wakeAt, due, soonest, name)
end

-- 已经连续对上过的吐息偶尔晚三四秒。预计到期时先留出原有校时窗口，
-- 避免上一口还没开读就让玩家看到下一口。窗口内仍可用原条完读纠正后续。
local function PendingBreath(r, now)
    if r.breathClock and r.lastDue and r.lastObservation and r.lastDue > r.lastObservation
        and not (r.native or r.adjusted or r.paused or r.canceled or r.unboundDue)
        and now < r.lastDue + r.spec.tolerance then return r.lastDue + r.spec.tolerance end
end

-- 短条后 0–1.25 秒内接三秒读条。保留同条核验到最迟成功，显示仍在预计终点收起。
local function AfterLightning(r, start)
    return r.breathDelay and r.breathClock and start >= r.breathDelay - 3.5
        and start <= r.breathDelay - 2.25
end

local function NearHit(at, hit, window)
    return hit and math.abs(at - hit) <= window
end

-- 预计时点仍用于原有校时、轮次和声音。只有实际展示过的预计可以留到区间末端，
-- 不能因为还有浮动时间就放宽匿名读条识别、补排一次或把重载当作开场。
-- 在已确定的当前轮留下有上限的等待。终点不写回预测、触发条件或语音。
local function ConfirmedTail(pull, r, due)
    local spec, phase = r.spec, pull.phaseEvidence
    if spec.formClose then
        if phase and phase.wildAt then return end
        if phase and phase.wildEnded then
            if spec.wildFirstLate and phase.wildSource and not r.wildCycle and r.lastDue == phase.wildEnded then
                return due + spec.wildFirstLate
            end
        elseif r.beastAt and r.beastActor then
            -- 变形后的第一招与命中后重排分别计时。下一形态不得继承。
            if r.lastDue == r.beastAt and not r.lastObservation then return r.beastAt + spec.formClose end
            if r.lastEdge == "success" and r.lastObservation == r.lastDue and r.liveWindow
                and r.lastDue > r.beastAt and r.beastConfirmed then
                return math.min(due + r.liveWindow, r.beastAt + 30)
            end
        end
    elseif spec.spiritLate and r.spiritSlot and r.lastEdge == "success" and r.lastDue == r.lastObservation
        and r.spiritOrigin and r.spiritActor then
        local phaseDue = r.spiritOrigin + (r.spiritSlot + 1) * r.observedPeriod
        if NearHit(due, phaseDue + (r.spiritOffset or 0), .001) then return phaseDue + spec.spiritLate end
    elseif spec.shortLate and r.lastEdge == "success" and r.lastDue == r.lastObservation and r.lastDue
        and NearHit(due, r.lastDue + spec.shortGap, .001) then
        return due + spec.shortLate
    elseif spec.estimateRange and r.verifiedSlash and r.verifiedSlash == r.lastDue
        and (NearHit(due, r.verifiedSlash + r.observedPeriod + (spec.slashDelay or 0), .001) or r.blockDue == due) then
        return due + spec.repeatLate
    elseif spec.wakeRange and r.breathClock and r.lastEdge == "success" and r.lastObservation == r.lastDue
        and r.lastDue and r.origin and r.origin ~= pull.clockOrigin and not r.breathDelay
        and phase and phase.woke and r.lastDue > phase.woke
        and not LastDreamBreath(r, due) and NearHit(due, r.lastDue + r.observedPeriod, .001) then
        return due + spec.tolerance
    end
end

local function SnowAfterSlam(self, snow)
    local slam = self.byID[1302623][1]
    return slam.lastObservation and slam.snowInterrupted ~= slam.lastObservation and slam.lastEdge == "start"
        and slam.lastObservation >= snow.origin + 10
        and slam.lastObservation <= snow.origin + 16 and not (slam.paused or slam.canceled or slam.native)
end

local function ForecastRange(pull, r, row)
    local spec = r.spec
    local preview = spec.roundPreview
    -- 回场只预估第一轮；公开开读和同条完读共用此后的浮动区。
    if r.returnWindow and r.projection == "clock" and row.at == r.due and not (pull.dead or pull.recovered
        or r.native or r.adjusted or r.paused or r.unboundDue or r.canceled) then
        row.opensAt, row.closesAt = row.at - 1.5, row.at + 2
        row.countdownAt, row.possible, r.rangeRow = row.at, true, row
        if spec.id == 1272771 then
            -- 回场充能可能排在弹射之后，保留最早警戒，数字靠近常见的十二秒。
            row.opensAt, row.countdownAt, row.closesAt = row.at - 2, row.at + .5, row.at + 3
        end
        return
    end
    if spec.resumedPeriod and not pull.legacyTimeline and row.estimated and row.at == r.due
        and pull.clockOrigin and not (pull.dead or pull.recovered or r.paused or r.canceled or r.unboundDue or r.native or r.adjusted)
        and (r.projection == "clock" or not r.projection and r.lastEdge == "start" and r.lastObservation
        and NearHit(row.at, r.lastObservation + spec.resumedPeriod, .001)) then
        if row.at - spec.resumedPeriod >= pull.clockOrigin + 50 then
            row.opensAt, row.closesAt = row.at - spec.window, row.at + (spec.tolerance or spec.window)
            row.countdownAt, r.rangeRow = row.at, row
            if spec.id == 1272771 and not pull.previousPlans then
                -- 充能与弹射争用读条。警戒不推迟，已有慢轮时再放宽数字。
                row.countdownAt = row.at + (r.lateCycle and 2.5 or 1)
            end
            return
        end
    end
    if spec.id == 1272758 and row.estimated and row.at == r.due and pull.clockOrigin
        and row.at < pull.clockOrigin + 40 and not (pull.previousPlans or pull.legacyTimeline or pull.dead or pull.recovered
        or r.native or r.adjusted or r.paused or r.canceled or r.unboundDue)
        and (r.projection == "clock" or r.lastObservation and r.lastObservation + spec.observedPeriod == row.at) then
        -- 弹射最早八秒半，插入四秒充能时常等到它读完。过场不续。
        row.opensAt, row.closesAt = row.at, math.min(pull.clockOrigin + 40, row.at + 4.8)
        row.countdownAt = math.min(math.max(row.at + 1.5, r.blockedUntil or 0), row.closesAt)
        r.rangeRow = row
        return
    end
    -- 过场只提供一条预计，警戒起点与倒数数字分开，不能驱动施法或个人提示。
    if (spec.tetherReturn or spec.ruinOpening) and row.estimated and row.at == r.due and not (pull.recovered
        or pull.dead or r.paused or r.adjusted or r.unboundDue or r.canceled or r.native or r.lastObservation)
        and r.origin and pull.clockOrigin then
        if spec.tetherReturn and r.anchor == 1270498 then
            row.opensAt, row.closesAt = r.origin + 30, r.origin + 38
        elseif spec.ruinOpening and r.anchor == 1272794 then
            row.opensAt, row.closesAt = r.origin + 10.8, r.origin + 16
        end
        if row.closesAt then
            row.countdownAt, r.rangeRow = r.hauntShift or row.at, row
            return
        end
    end
    if spec.fungusGap and row.estimated and row.at == r.due and pull.clockOrigin
        and not (pull.recovered or pull.dead or r.paused or r.adjusted or r.projection or r.unboundDue or r.canceled) then
        local rot = r.anchor == 1258974
        row.opensAt = row.at - (rot and .3 or 3.5)
        row.closesAt = row.at + (rot and 3 or 4)
        row.countdownAt = rot and r.origin + spec.afterRot or row.at
        -- 两轮感染之间本体又完成吐息，给后半段留一秒衔接，最早警戒不推迟。
        if not rot and r.fungusAt and r.fungusSource and Timeline.byID[1258974][1].rotActor == r.fungusSource then
            local x = Timeline.byID[1258572][1]
            if x.lastObservation and x.breathSource == r.fungusSource and x.lastEdge == "success"
                and x.lastObservation >= r.fungusAt + 4 and x.lastObservation <= row.at - 2
                and not (x.paused or x.canceled or x.native or x.adjusted) then
                row.countdownAt = row.at + 1
            end
        end
        row.confirmedTail, r.rangeRow = true, row
        return
    end
    -- 没收到吐息成功时只修开场表的显示。完整腐烂后第三、四口容易迟发，保留短等待。
    -- 第二次腐烂可能把第四口压到引导后，与第五口无法区分，只画一个窗口。
    if spec.breathTail and row.estimated and row.at == r.due and pull.clockOrigin and r.origin == pull.clockOrigin
        and not (pull.legacy81 or pull.dead or pull.recovered or r.lastObservation or r.paused or r.adjusted
            or r.projection or r.unboundDue or r.canceled or r.native) then
        local rot = Timeline.byID[1258974][1]
        local t = rot.lastObservation
        if t and rot.rotFinished and not (rot.paused or rot.native or rot.adjusted or rot.unboundDue or rot.canceled) then
            if (r.index == 3 or r.index == 4) and rot.rotFinished == t and t - r.origin >= 24 and t - r.origin <= 29 then
                row.opensAt, row.countdownAt, row.closesAt = row.at - 3, row.at + 1, row.at + 3.5
                -- 第四口的等待已进入下一次腐烂窗口，短暂等到预计引导点，避免先翻到远期再跳回。
                if not pull.legacy82 and r.index == 4 and rot.due and rot.due > row.closesAt
                    and rot.due - rot.spec.repeatEarly <= row.closesAt then
                    row.closesAt = math.min(rot.due, row.at + 6)
                end
                row.confirmedTail, r.rangeRow = true, row
            elseif r.index == 5 and row.at - t >= 9 and row.at - t <= 14.5
                and (rot.rotFinished == t or Timeline.byID[1258747][1].anchor == 1258974
                    and Timeline.byID[1258747][1].origin == t) then
                row.opensAt, row.countdownAt, row.closesAt = t + 8, t + 10.5, t + 15
                row.confirmedTail, row.possible, r.rangeRow = true, true, row
            end
        end
        return
    end
    if spec.breathTail and row.estimated and row.at == r.due and r.breathSource and r.lastObservation
        and (r.lastObservation == r.lastDue or r.rotResume == r.due) and r.lastEdge == "success" and pull.clockOrigin
        and not (pull.dead or pull.recovered or r.paused or r.adjusted or r.projection or r.unboundDue or r.canceled) then
        local rot = Timeline.byID[1258974][1]
        local t = rot.lastObservation
        -- 只预测同一古树下一口。没有公开结束时刻就保留原排期，色带覆盖本轮可能的阻挡。
        local blocked = t and rot.rotActor == r.breathSource and t > r.lastDue and t <= row.at
            and not (rot.native or rot.adjusted or rot.canceled or rot.paused) and t + 8 > row.at
        row.opensAt = r.rotResume == row.at and row.at - .5 or r.lastDue + 15.4
        if r.rotTo == row.at then row.previousPlan = r.rotFrom end
        row.countdownAt = blocked and t + 8.5 or r.rotTo == row.at and row.at + .5 or row.at
        local overlap = rot.due and rot.due > row.at and rot.due - row.at <= 7
        row.closesAt = row.countdownAt + spec.breathTail + (overlap and 2 or 0)
        row.confirmedTail, r.rangeRow, row.cueLead = true, row, spec.cueLead
        return
    end
    if spec.slamTail and row.estimated and row.at == r.due and pull.clockOrigin
        and not (pull.dead or pull.recovered or r.paused or r.adjusted or r.native or r.unboundDue or r.canceled)
        and (r.projection == "clock" or not r.projection and r.lastObservation and r.lastObservation == r.lastDue
            and r.lastEdge == "start" and NearHit(row.at, r.lastDue + r.observedPeriod, .001)) then
        row.opensAt, row.closesAt = row.at, row.at + spec.slamTail
        row.countdownAt, row.confirmedTail, r.rangeRow = row.at + .5, true, row
        return
    end
    -- 实发、复苏或新一批图腾只保护紧接的一轮，不能给失联后的循环无限续窗。
    if spec.totemTail and row.estimated and row.at == r.due and pull.clockOrigin
        and not (pull.dead or pull.recovered or r.paused or r.adjusted or r.projection or r.unboundDue or r.canceled)
        and (r.lastObservation and r.lastObservation == r.lastDue and r.lastEdge == "success"
            or r.estimateAt and r.estimateAt == r.lastDue
            or r.anchor == RESURGENCE and r.index == 1) then
        row.opensAt, row.closesAt = row.at - spec.totemLead, row.at + spec.totemTail
        row.countdownAt, row.confirmedTail, r.rangeRow = row.at, true, row
        return
    end
    if preview and preview.tail and row.estimated and row.at == r.due and r.lastObservation
        and r.lastObservation == r.lastDue and r.lastEdge == spec.observeEdge
        and not (pull.dead or pull.recovered or r.paused or r.adjusted or r.projection or r.unboundDue) then
        -- 只延续确认过的下一波。内部校时和实发判定仍在原来的时刻。
        row.opensAt, row.closesAt = row.at, row.at + preview.tail
        row.countdownAt, row.confirmedTail, r.rangeRow = row.at + preview.digitShift, true, row
        return
    end
    if (spec.formClose or spec.spiritLate or spec.shortLate or spec.estimateRange or spec.wakeRange)
        and row.estimated and row.at == r.due and not (r.adjusted or r.unboundDue or r.canceled
            or r.paused or r.projection or pull.dead or pull.recovered) and pull.clockOrigin then
        local finish = ConfirmedTail(pull, r, row.at)
        if spec.id == BREATH and not finish and r.wakeReturn and not pull.legacy81 and r.lastDue == r.lastObservation
            and r.lastDue and r.lastDue > r.wakeReturn and r.breathClock and r.lastEdge == "success"
            and not r.breathDelay and NearHit(row.at, r.lastDue + r.observedPeriod, .001) then
            -- 苏醒本身不可读。先记住这次画出的格子，到点仍有本轮同源开读才留等待。
            r.breathRow = row
        end
        if finish and finish > row.at then
            row.opensAt, row.closesAt, r.rangeRow = row.at, finish, row
            row.confirmedTail = true
            -- 短间隔印记到点后按原表推下一轮，仍用原表的本轮时刻检查归属。
            if spec.repeatDigit and not r.blockDue then
                row.countdownAt = row.at + spec.repeatDigit
            elseif spec.blockedDigit and r.blockDue == row.at then
                -- 这一刀已被完整引导或开门占用。同条恢复后只调整数字，不推迟分摊警戒。
                row.countdownAt = row.opensAt + spec.blockedDigit
            end
            if spec.shortLate and r.markShift == row.at then row.previousPlan = r.markPlan end
            return
        end
    end
    if spec.id == BLIGHT and row.estimated and not (pull.dead or pull.recovered or r.adjusted
        or r.unboundDue or r.canceled or r.paused) then
        -- 只给与穿刺开读范围相交的预计点留一小段事件到达余量。真实开读才可续到完读。
        local p = Timeline.deep and Timeline.deep[PIERCE]
        local bar = r.blockingBar
        if bar and bar.blockDue == row.at then
            row.holdUntil = bar.at + 2.17
        elseif p and p.due and p.lastDue and (p.lastDue == p.estimateAt or p.lastDue == p.lastObservation)
            and not (p.native or p.paused or p.adjusted or p.unboundDue or p.canceled or p.measured)
            and row.at >= p.due - p.spec.repeatEarly - p.spec.duration - .35
            and row.at <= p.due + p.spec.repeatLate then
            row.holdUntil = row.at + .35
        end
        if row.holdUntil then r.rangeRow = row end
        return
    end
    -- 只给开读或本体完读支持的地面下一口加警戒范围。校时、反馈排期和读条匹配仍用原预计点。
    -- 黑龙开场第二口曾在 33.9 至 35.2 秒开读。钟表本身只够保留这格，不产生第三格。
    if spec.id == 18435 and r.index == 2 and not pull.legacyTimeline and row.estimated and r.origin and r.origin == pull.clockOrigin
        and r.lastDue == r.origin + spec.first and not (r.lastObservation or r.projection or r.openingAt
        or r.openingSpent or r.native or r.adjusted or r.unboundDue or r.paused or pull.recovered or pull.dead) then
        row.opensAt, row.closesAt = row.at, row.at + spec.tolerance
        row.holdUntil, r.rangeRow = row.closesAt, row
        return
    end
    if spec.holdAfterDue and row.estimated and r.observedPeriod and r.lastDue and row.at == r.due
        and not (r.adjusted or r.unboundDue or r.canceled or r.paused or pull.recovered or pull.dead)
        and pull.clockOrigin and math.abs(row.at - (r.lastDue + r.observedPeriod)) < .000001
        and (r.projection == "clock" and r.pairedFlame == r.lastDue
        or not r.projection and r.lastEdge == "start" and r.lastObservation == r.lastDue
            or r.openingActor and (r.projection == "clock" and r.flameSuccess
                or r.openingAt and r.openingSpent and r.index == 2)) then
        row.holdUntil, r.rangeRow = row.at + spec.window, row
        row.opensAt, row.closesAt = YHUD.RaidCatalog:ForecastRange(spec, row.at, false, false)
        if row.opensAt then return end
    end
    -- 洪流与闪电链沿用后续范围。能否预告另查上轮证据，不能仅凭预计条发声。
    if (spec.id == 1293569 or spec.id == CHAIN and not pull.dead) and r.projection == "clock" and row.estimated and row.at == r.due
        and not (r.adjusted or r.unboundDue or r.canceled or r.native or pull.recovered) and pull.clockOrigin then
        row.opensAt, row.closesAt = YHUD.RaidCatalog:ForecastRange(spec, row.at, false, false)
        if row.closesAt then
            r.rangeRow = row
            if spec.id == CHAIN then row.countdownAt = (row.opensAt + row.closesAt) * .5
            elseif not pull.previousPlans then row.countdownAt = row.at + .5 end
        end
        return
    end
    if not (spec.firstLate or spec.repeatLate or spec.cueLead or spec.wildReady) or not row.estimated or r.adjusted or r.unboundDue
        or r.canceled or r.projection or pull.recovered or not pull.clockOrigin then return end
    -- 只改实际上一发排出的直接后续。野性首招、普通形态、漏一轮后的外推均不带警戒区。
    if (spec.cueLead or spec.wildReady) and r.lastObservation and r.lastDue == r.lastObservation and row.at == r.due
        and not r.paused and row.at ~= r.delayedDue then
        local phase = pull.phaseEvidence
        if spec.wildReady and phase and phase.wildEnded and r.lastDue >= phase.wildEnded
            and r.wildCycle and r.liveWindow and not pull.dead and row.at == r.lastDue + (spec.wildGap or 12.8) then
            row.opensAt, row.closesAt, r.rangeRow = r.lastDue + spec.wildReady, row.at + r.liveWindow, row
            -- 只改变数字。警戒、排序、续排和到期继续用原来的时间。
            if r.wildClock == r.lastDue and spec.wildCountdown then
                -- 变形结束紧接的第一发恶毒有独立起点。后续可能与别的招式交错，不沿用首轮偏移。
                local opening = spec.wildOpeningDigit and r.lastDue <= phase.wildEnded + 2
                row.countdownAt = r.lastDue + (opening and spec.wildOpeningDigit or spec.wildCountdown)
            end
        elseif spec.id == 18435 and r.lastEdge == "start" and r.observedPeriod == spec.observedPeriod and (row.at == r.lastDue + spec.observedPeriod or row.holdUntil)
            or spec.id == 1258572 and r.lastEdge == "success" and spec.confirmedGap and row.at <= r.lastDue + spec.confirmedGap then
            row.cueLead = spec.cueLead
        end
    end
    if not (spec.firstLate or spec.repeatLate) then return end
    local first = r.index == 1 and r.origin == pull.clockOrigin and not (r.lastObservation or r.openingAt)
    local pierce = spec.id == PIERCE and r.pierceBand and r.pierceBand == r.lastDue
        and r.lastDue == r.estimateAt and row.at == r.due and not (pull.dead or r.paused or r.native)
    if not first and not pierce and (spec.holdAfterDue or not r.lastObservation or r.lastDue ~= r.lastObservation) then return end
    row.opensAt, row.closesAt = YHUD.RaidCatalog:ForecastRange(spec, row.at, first, row.at == r.delayedDue)
    if spec.ruinOpening and row.closesAt and r.lastEdge == "success" then
        if r.ruinShort then row.closesAt = row.at + 4 end
        row.countdownAt = row.at + 1.2
    end
    if spec.floodClock and row.closesAt then
        if not pull.previousPlans then
            row.countdownAt = (first or row.at == r.delayedDue) and row.at or row.at + .5
        elseif first then row.countdownAt = row.opensAt + 1.5 end
    elseif spec.id == 1263726 and row.closesAt and not pull.previousPlans then
        row.countdownAt = row.at
    end
    if spec.rotClock and row.opensAt and row.closesAt and not pull.dead then
        row.countdownAt = first and row.at + .75 or row.at
    end
    -- 仍在最早可能出招时亮起。只修正本轮显示，不改变开读匹配、下一轮或声音。
    if spec.repeatDigit and not first and row.opensAt and row.closesAt and not pull.dead then
        if spec.rainDigit then
            local rain = Timeline.byID[1295719][1]
            -- 只有完整的雨确实把挥砍挡到引导结束时，才额外留出衔接时间。
            if rain.lastObservation and rain.lastEdge == "success" and not (rain.paused or rain.native)
                and NearHit(row.at, rain.lastObservation + 6 + spec.duration, .001) then
                row.countdownAt = row.opensAt + spec.rainDigit
            elseif r.lastDue and NearHit(row.at, r.lastDue + r.observedPeriod + spec.slashDelay, .001) then
                local gap = spec.betweenRainDigit and rain.lastObservation and rain.lastEdge == "success"
                    and r.lastDue - rain.lastObservation
                -- 雨紧跟上一刀，或上一刀发生在雨后五秒内。同一条只校一次，仍从最短间隔准备分摊。
                local near = gap and (gap >= 6 and gap <= 11 or gap >= -2 and gap <= 0)
                    and not (rain.paused or rain.native or rain.canceled)
                row.countdownAt = row.opensAt + (near and spec.betweenRainDigit or spec.repeatDigit)
                if spec.betweenRainDigit then row.opensAt = r.lastDue + r.observedPeriod end
            elseif spec.blockedDigit and r.lastDue and r.lastEdge == "success" and row.at == r.due
                and row.at > r.lastDue + r.observedPeriod + spec.slashDelay then
                -- 实际看到上一刀成功，并且插招占到原定时刻之后。开门和雨都留相同交接时间。
                row.countdownAt = row.opensAt + spec.blockedDigit
            end
        else
            local blight = spec.afterBlightDigit and Timeline.deep[BLIGHT]
            local gap = blight and blight.lastEdge == "success" and blight.lastObservation
                and r.lastDue and blight.lastObservation - r.lastDue
            -- 仅用前一轮穿刺完成后、同一大蜘蛛已经确认的下一次毒波。两条同时到达不调。
            local shift = spec.repeatDigit
            if gap and gap >= 1 and gap <= 12 and not (blight.native or blight.canceled or blight.paused) then
                shift = gap <= 5 and spec.afterBlightDigit or 1.2
            end
            row.countdownAt = row.opensAt + shift
        end
    end
    if preview and row.opensAt and row.closesAt and row.estimated and row.at == r.due
        and not (pull.dead or pull.recovered or r.adjusted or r.projection or r.unboundDue) then
        if first and preview.opening then
            row.countdownAt = row.at
        elseif not first and preview.midpoint and r.lastEdge == spec.observeEdge then
            -- 危险区间从左端亮起，倒数走到区间中点。保留原定校时点和右端。
            row.countdownAt = (row.opensAt + row.closesAt) * .5
        end
    end
    if row.closesAt then r.rangeRow = row end
end

-- 仅在准备出声时复核，不缓存血量。躯壳仍能攻击、身份不明或灵体接近 40% 撤退线都静默。
local tideUnits = { "boss1", "boss2", "boss3", "boss4", "boss5", "target", "focus" }
local function ReturnReady(phase)
    local unitAPI = YUI.API and YUI.API.Unit
    if not (unitAPI and unitAPI.ReadHealthDisplay) then return false end
    local spirit
    for _, unit in ipairs(tideUnits) do
        local npc, guid = API.NPC(unit)
        if npc == 250075 then
            if guid ~= phase.away or API.Attackable(unit) == true then return false end
        elseif npc == 254472 and API.Attackable(unit) and not API.ConfirmedDead(unit) then
            spirit = spirit or unit
        end
    end
    if not spirit then return false end
    local state = unitAPI.ReadHealthDisplay(spirit)
    if not state or state.secret then return false end
    local value, maximum = API.Number(state.value), API.Number(state.maxValue)
    return value and maximum and maximum > 0 and value <= maximum and value > maximum * .5
end

local function CueRound(self, r, id, source)
    local pull = self.pull
    if id == 1269872 then
        return not pull.previousPlans and r.index == 1 and (source == pull.clockOrigin
            or r.anchor == 1270498 and r.tetherActor and source == r.origin)
    end
    if id == 1292753 or id == 1292836 then
        local veil = self.byID[1292989][1]
        if veil.pendingCast or veil.paused or veil.native or veil.unboundDue then return false end
        local wave = self.byID[1305053][1].sonyaAt
        if id == 1292836 then
            return not veil.avatarAt and r.veilCount == 3 and source == wave and source == veil.phaseAt
        end
        -- 新笼罩撤掉上一段的踢击，只有完整笼罩或上一脚成功才能再续一轮。
        return not (wave and source < wave) and (source == pull.clockOrigin or source == r.kicked
            or source == wave and source == veil.phaseAt)
    elseif id == 1296016 then
        return r.index == 1 and source == pull.clockOrigin
            or r.lastDue == r.lastObservation and r.lastEdge == "success"
    elseif id == 1269585 then
        local phase, forms = pull.phaseEvidence, self.linked.forms
        if forms.formDue or pull.wild and pull.wild[id] and pull.wild[id] >= source then return false end
        if r.projection == "wild" then
            -- 只接已识别的野性变形原条。匿名长条、普通换形和打断后遗留的预计都不报。
            local wild = pull.wild
            return phase and phase.wildAt == source and phase.wildDue and wild and wild.live and wild.known
                and wild.at == source and wild.actor and not wild.stopDue and NearHit(phase.wildDue, source + 15, .35)
        end
        return forms.knownForm == 1268774 and forms.lastObservation == source and not (phase and phase.wildEnded)
    elseif id == 1287664 then
        local phase = pull.phaseEvidence
        return phase and phase.leftAt == source and phase.away and phase.away ~= "boss1" and not phase.returned
    end
    return r == self.multi and r.fireAt
end

-- 提前语音只借用已排好的本轮。按上一发或本段起点去重，插招、换条和重排不再喊第二次。
local function PrepareRound(self, r, now, soonest)
    local pull, spec = self.pull, r.spec
    local item = r.prepareItem or r.item
    local id, due, prior = spec.id or item.id, r.due, r.lastDue
    if not due or not pull.clockOrigin or pull.dead or pull.recovered or r.native or r.adjusted
        or r.unboundDue or r.canceled or r.paused or r.pendingCast or r.deadCaster
        or r.projection and not (id == 1269585 and r.projection == "wild"
            or spec.floodClock and r.floodActor and not r.returnWindow and r.projection == "clock")
        or r.stopAfter and id ~= 1295752 or r.silentPierce == due then return soonest end
    local source = spec.floodClock and r.cycleFrom or prior or r.origin
    if not source or r.prepareSource and math.abs(source - r.prepareSource) < 2 then return soonest end
    local start = due - (spec.offset or 0)
    local earliest, waitRain = start
    local observed = prior and prior == r.lastObservation
    if r.prepareItem then
        if not CueRound(self, r, id, source) then return soonest end
    elseif spec.floodClock then
        if pull.previousPlans or r.returnWindow then return soonest end
        if not r.cycleFrom then
            if r.index ~= 1 or source ~= pull.clockOrigin or due ~= source + spec.first then return soonest end
        elseif not r.floodActor or due ~= source + spec.observedPeriod and due ~= r.delayedDue then
            return soonest
        end
        -- 准备群疗要照顾最早一发，不能等到迟发轮的数字走完才喊。
        start = due - (due == r.delayedDue and spec.refinedEarly or r.cycleFrom and spec.repeatEarly or spec.firstEarly)
        earliest = start
    elseif id == 1295719 then
        -- 首雨按开场排期。只从确实看到的上一轮成功或引导续报，不用匿名短读、开读或空过的轮次。
        if not prior then
            if r.origin ~= pull.clockOrigin or r.index ~= 1 or due ~= r.origin + spec.first
                or r.lastObservation or r.estimateAt or pull.signals and pull.signals.rain then return soonest end
        elseif not observed or r.lastEdge ~= "success" or not NearHit(due, prior + spec.period, .01) then
            return soonest
        end
    elseif id == 1295752 then
        -- 只用开场和实测放球接出的同组第二颗。推进、风暴和开门改变组间距离。
        if pull.previousPlans or not (not prior and r.origin == pull.clockOrigin and r.index == 1
            and due == r.origin + spec.first or observed and r.lastEdge == "success"
            and r.stopAfter and NearHit(due, prior + 21.4, .01)) then return soonest end
    elseif id == PIERCE then
        -- 开场由机制模块核对。后续从大蜘蛛的上一发算起，给最短间隔留出反应时间。
        if not prior or not (observed or prior == r.pierceBand and prior == r.estimateAt) then return soonest end
        earliest = start - spec.repeatEarly
        start = earliest + spec.repeatDigit
    elseif id == PULSE then
        -- 开场两轮已有独立的完整施法核对。以后每次喷射成功重新开始一组。
        local phase = self.deep
        if r.origin == pull.clockOrigin or phase.phase ~= PULSE or phase.third or r.index > 2
            or not (r.index == 1 and r.anchor == SPRAY or r.index == 2 and prior and phase.previousAt == prior
                and (observed or prior == r.estimateAt)) then return soonest end
    elseif id == BREAKER then
        local phase = self.deep
        if not CanPrepareBreaker(self, r) and not (r.index == 3 and not r.twoOnly and not phase.third
            and phase.phase == BREAKER and prior and phase.previousAt == prior
            and (observed or r.estimateAt == prior) and NearHit(due, prior + spec.intervals[2], .25)) then return soonest end
    elseif not prior then
        if r.origin ~= pull.clockOrigin or r.index ~= 1 or due ~= r.origin + spec.first
            or r.lastObservation or pull.signals and pull.signals[item.key] then return soonest end
    elseif id == 1295903 then
        if not (observed or r.verifiedSlash == prior) then return soonest end
        -- 17 秒是最短间隔，通常还要等。只给未被雨或传送门推迟的预告留余量。
        -- 即使选了晚报，也要在最早可能开读前留出准备时间。
        if due <= prior + r.observedPeriod + spec.slashDelay + .001 then
            earliest = prior + r.observedPeriod - spec.offset
            start = earliest + math.min(2, r.prepareLead - 1.65)
            -- 已确认上一场雨，且下一场雨应在挥砍冷却前开始，给它一次推迟挥砍的机会。
            -- 没等到雨也必须在最早开读前提醒，不因预测的雨直接等到引导结束。
            local rain = self.byID[1295719][1]
            if rain.lastObservation and rain.lastObservation == rain.lastDue and rain.lastEdge == "success"
                and rain.due and not (rain.native or rain.adjusted or rain.paused or rain.canceled or rain.unboundDue)
                and NearHit(rain.due, rain.lastDue + rain.period, .01) then
                local at = rain.due - rain.spec.offset
                if at < earliest - 1 then waitRain = math.min(at + .2, earliest - 1.2) end
            end
        end
    elseif not observed then
        -- 海山有固定节奏的条也不靠倒数走完一直喊。
        return soonest
    end
    local warn = start - r.prepareLead
    if waitRain and waitRain > warn then warn = waitRain end
    if r.prepareRetry and r.prepareRetry > warn then warn = r.prepareRetry end
    if now < warn then
        r.prepareDue = due
        return math.min(soonest or warn, warn)
    end
    -- 插招后重新计算的准备时刻可能已经过去，只在同一格仍有反应时间时接回。
    local shifted = r.prepareDue and r.prepareDue ~= due and id == 1295903
    local left = earliest - now
    -- 双蛛的首领槽可能交换，穿刺只认大蜘蛛自己的死亡记录。
    if left >= 1 and (now - warn <= .75 or shifted)
        and (not r.prepareAt or now - r.prepareAt >= 6)
        and not (id ~= PIERCE and API.ConfirmedDead and API.ConfirmedDead("boss1")) then
        local rules = YUI.Sound and YUI.Sound.RaidRules
        local delay = rules and rules.PreparationDelay and rules:PreparationDelay(now)
        if delay and delay + 1.1 <= left and (r.prepareTries or 0) < 2 then
            r.prepareRetry, r.prepareTries = now + delay, (r.prepareTries or 0) + 1
            return math.min(soonest or r.prepareRetry, r.prepareRetry)
        end
        if not delay and (id ~= 1287664 or ReturnReady(pull.phaseEvidence)) then
            Trace("timeWarn", r, start - now, 2)
            YHUD.RaidContext:Emit(item, "prepare", start - now, false, true)
        end
    end
    r.prepareSource, r.prepareAt = source, now
    r.prepareDue, r.prepareRetry, r.prepareTries = nil, nil, nil
    return soonest
end

-- A forecast is never a hit. Skip stale leads, including after reload and missed frames.
-- 第二口还在读时，旧条按原上限收起。只在已复查同一根条的情况下借用一次
-- 共用唤醒，检查机制层是否已收到它的成功。不能从到期、空档或新条号续排。
local function SpitContinuation(self, pull, r, now, soonest)
    local pace = pull.tidePace
    if not pace or not pace.actor or pace.actor ~= r.backupSource or pull.dead or pull.recovered
        or r.due or r.native or r.adjusted or r.paused or r.unboundDue or r.canceled
        or r.lastObservation or pull.phaseEvidence and pull.phaseEvidence.leftAt then
        r.backupAt, r.spitCheck, r.backupSource = nil, nil, nil
        return soonest
    end
    local start = r.spitCheck
    -- 每一口都要在本轮窗口内看到原条并等到同源完读。到点本身不再生下一格。
    if not start and r.backupAt and now >= r.backupAt + r.backupLate
        and (not pull.legacy81 or r.backupFrom <= pull.clockOrigin + 10) then
        local s = pull.sample
        if s and s.tide and s.checked and s.bar and s.id == 1263726 and (s.guid or s.unit) == pace.actor
            and s.at >= r.backupAt - r.backupEarly and s.at <= r.backupAt + r.backupLate
            and now < s.at + 3.2 then
            start, r.spitCheck = s.at, s.at
        end
    end
    if start then
        if now < start + 3.2 then return math.min(soonest or start + 3.2, start + 3.2) end
        r.spitCheck = nil
        if pace.verified and pace.at == start and pace.spit == start and now < start + 4 then
            -- 开场喷吐、尖啸和第二口完读连续吻合。只给第二次瘴气一个静音范围，
            -- 回场和后续轮次的先后顺序不同，不以喷吐单独推断。
            local origin = pull.clockOrigin
            if not pull.legacy82 and origin and r.backupFrom <= origin + 10 and pace.source == pace.actor
                and pace.scream and math.abs(pace.scream - origin - 12) <= 1
                and start >= origin + 23.5 and start <= origin + 28.5 then
                local mist = self.byID[1298627][1]
                if mist.origin == origin and not (mist.due or mist.lastObservation or mist.paused or mist.native
                    or mist.canceled or mist.adjusted or mist.unboundDue or mist.retiredNative or mist.backupAt) then
                    Backup(mist, start, origin + 32.5 - start, 3.5, 3.5)
                end
            end
            Backup(r, start, r.observedPeriod, r.spec.repeatEarly, r.spec.repeatLate)
        end
    end
    return soonest
end

function Timeline:Update(now, fromWake)
    local pull = self.pull
    if not pull then return end
    -- A settings/roster event can run just before the scheduled callback in the same frame.
    if fromWake == nil then fromWake = self.wakeAt and self.wakeAt <= now end
    local rows, soonest = {}, nil
    local context = YHUD.RaidContext
    local visible = self.master and context:Visual(self.master) and (not pull.dead or pull.watchRaid)
    -- 排期在预计时刻照常到期、换轮。续显的上一轮只参与框体与显示回执。
    local planned = context.capture and self.records.ranged and {}
    local crystal = pull.boss.boss == 3342 and self.byID[CRYSTAL] and self.byID[CRYSTAL][1]
    -- 单次喊话只加一格静音预计，不能据此撤掉仍在进行的一阶段。
    local phaseTwo = crystal and (crystal.anchor or crystal.lastObservation or pull.thornsDown
        or pull.phaseEvidence and pull.phaseEvidence.crystalEstimate)
    for i = 1, #self.records do
        local r = self.records[i]
        local spec, alert = r.spec, r.alert
        if pull.dead or pull.recovered then
            if r.returnWindow and not (r.native or r.adjusted or r.paused or r.unboundDue) then First(r, nil) end
            if r.cycleFrom or r.shotActor then
                r.cycleFrom, r.floodActor, r.lateCycle, r.shotActor, r.shotPair = nil, nil, nil, nil, nil
            end
        end
        if r.previewStart and (pull.dead or pull.recovered or r.native or r.adjusted or r.canceled
            or r.paused or r.unboundDue or now >= r.previewStart + spec.roundPreview.high) then
            r.previewStart = nil
        end
        if phaseTwo and spec.openingPhase and r.due then Discard(self, r) end
        local delayed
        if spec.id == BREATH and r.breathDelay then
            if pull.dead or r.native or r.adjusted or r.unboundDue or r.paused or r.canceled
                or now >= r.breathDelay and (not r.breathClock or now > r.breathDelay + .75 + .12) then
                r.breathDelay = nil
            elseif now < r.breathDelay then
                delayed = r.breathDelay
            end
        end
        if spec.id == BREATH and r.breathRow then
            local row, s = r.breathRow, pull.sample
            r.breathRow = nil
            if visible and not (pull.dead or pull.recovered or r.breathDelay or r.native or r.adjusted
                or r.paused or r.canceled or r.unboundDue or r.projection) and row.at == r.due and now >= row.at
                and s and s.id == BREATH and s.bar and s.phase == r.origin and s.slot == row.at
                and pull.breathSource and pull.breathSource == (s.guid or s.unit) and s.at < row.at then
                local finish = math.min(row.at + spec.tolerance, s.at + spec.offset + .12)
                if now < finish then
                    row.opensAt, row.closesAt, row.confirmedTail = row.at, finish, true
                    s.breathWait, r.rangeRow = row, row
                end
            end
        end
        local tail = r.rangeRow
        if spec.id == BLIGHT and r.blockingBar and (now >= r.blockingBar.at + 2.17
            or pull.dead or pull.recovered or r.paused or r.native or r.adjusted or r.canceled or r.unboundDue) then
            r.blockingBar, r.rangeRow, tail = nil, nil, nil
        end
        if r.due and not r.paused then
            local skipped = 0
            while r.due and r.due <= now do
                -- A stalled clock must never turn into an unbounded catch-up.
                skipped = skipped + 1
                if skipped > MAX_SKIP then
                    LoseSync(self, r, now)
                    break
                end
                -- 计时归零不代表已收到原生结束。只保留紧邻的上一格等同一句柄确认。
                local pendingNativeAt = r.native and r.alert and r.due
                Complete(self, r, now, fromWake)
                r.pendingNativeAt = pendingNativeAt
            end
        end
        if tail and tail.confirmedTail and (pull.dead or pull.recovered or delayed or r.breathDelay
            or r.projection or not visible or r.adjusted) then
            r.rangeRow, tail = nil, nil
        end
        if tail and (r.returnWindow or spec.resumedPeriod) and (pull.dead or pull.recovered) then
            r.rangeRow, tail = nil, nil
        end
        if tail then
            local finish = tail.holdUntil or tail.closesAt
            if tail.at <= now and now < finish and r.lastDue == (tail.previousPlan or tail.at)
                and not (r.paused or r.native or r.adjusted or r.canceled or r.unboundDue)
                and not (tail.holdUntil and pull.dead or not tail.holdUntil and r.openingAt)
                and visible and context:Accepts(spec.who) then
                rows[#rows + 1] = tail
                soonest = math.min(soonest or finish, finish)
            else
                r.rangeRow, tail = nil, nil
            end
        end
        if spec.rotClock and (pull.dead or pull.recovered) then r.rotFinished = nil end
        if spec.fungusGap and r.rotPlan then
            -- 三格都从同一条实测完整引导算，取当前窗口，不把前一格到期当作感染成功。
            -- 新增感染、另一次腐烂和原生条均接管；最晚在下次腐烂最早警戒前收完。
            local rot = self.byID[1258974][1]
            local elapsed = now - r.rotPlan
            if pull.dead or pull.recovered or r.paused or r.native or r.adjusted or r.unboundDue or r.canceled
                or r.origin ~= r.rotPlan or r.anchor ~= 1258974 or not rot.due or rot.lastObservation ~= r.rotPlan
                or rot.paused or rot.native or rot.adjusted or rot.unboundDue or rot.canceled or elapsed >= 46.5 then
                r.rotPlan, r.backupAt = nil, nil
            elseif not r.due and not tail then
                local gap = elapsed < 24.5 and 20.5 or elapsed < 36.5 and 32.5 or 42.5
                if r.rotPlan + gap + 4 < rot.due - rot.spec.repeatEarly then
                    if r.backupAt ~= r.rotPlan + gap then Backup(r, r.rotPlan, gap, 4, 4) end
                else
                    r.rotPlan, r.backupAt = nil, nil
                end
            end
        end
        if spec.id == 1263726 and (r.backupAt or r.spitCheck) then
            soonest = SpitContinuation(self, pull, r, now, soonest)
        elseif spec.id == 1327369 and r.backupSource then
            -- 相位已交叉核实，只给当前单板多留一波。到点不能反过来当作新单板。
            if not r.backupAt or pull.dead or pull.recovered or r.due or r.native or r.adjusted
                or r.paused or r.unboundDue or r.canceled or r.retiredNative then
                r.backupSource, r.backupAt = nil, nil
            elseif now >= r.backupAt + r.backupLate then
                Backup(r, r.backupAt, r.observedPeriod, r.spec.window, r.spec.window)
                r.backupSource = nil
            end
        elseif r.backupSource and (pull.dead or pull.recovered or r.native or r.unboundDue or r.paused) then
            r.backupSource = nil
        end
        -- 首次迷雾预留的另一格与第二次迷雾相邻。中间可能整轮跳过，绝不拿哀嚎到点当作实测。
        if spec.id == 1271848 and r.backupSource and r.backupAt and now >= r.backupAt + r.backupLate then
            local mist = r.backupSource
            r.backupSource = nil
            if not (pull.legacy82 or r.lastObservation or r.previewStart or r.retiredNative)
                and r.origin == pull.clockOrigin and now < mist + 38.5 then
                Backup(r, mist, 38.5, 6, 6)
            end
        end
        -- 只认出开场第一颗，第二颗整条丢失时，保留与完全缺输入相同的一格余量。
        if spec.id == 1295752 and r.backupAt and now >= r.backupAt + r.backupLate
            and r.orbPaired and r.orbPaired == r.backupFrom and not r.pushAt
            and pull.clockOrigin and r.orbPaired <= pull.clockOrigin + 27 then
            Backup(r, r.backupAt, 41, 6.5, 6)
        end
        if r.backupAt and (pull.dead or pull.recovered or r.due or r.native or r.adjusted
            or r.paused or r.unboundDue or r.canceled or r.deadCaster or now >= r.backupAt + r.backupLate) then
            r.backupAt = nil
        end
        if not r.paused then
            local backup = not tail and r.backupAt
            if backup and r.backupWait and now < r.backupWait then
                if visible then soonest = math.min(soonest or r.backupWait, r.backupWait) end
                backup = nil
            end
            local at = r.due or backup
            -- 短周期与鬼影后的同一格重合时，只更新这一格的显示。打断仍可恢复旧计时。
            local preview = r.previewStart and spec.roundPreview
            if preview and at and (spec.id ~= 1269546 or at < r.previewStart + preview.low
                or at > r.previewStart + preview.high) then preview = nil end
            if preview then at = r.previewStart + preview.after end
            local snowUntil, snowStart, snowWait
            -- 只调整画面，不向个人点名复查写入新的 due 或 lastDue。每个阶段最多接一颗。
            if spec.id == 1302770 and not at and r.origin and r.index == 2 and r.lastDue
                and not (pull.dead or pull.recovered or r.native or r.adjusted or r.canceled or r.unboundDue)
                and r.snowClosed ~= r.origin and r.nativeHit ~= r.lastDue then
                local opening = spec.snowRepeat and not r.anchor and r.origin == pull.clockOrigin
                    and r.lastObservation == r.lastDue and math.abs(r.lastDue - r.origin - spec.first) <= 2
                local complete = r.anchor == 1302882 and pull.squallNext and pull.squallNext.at == r.origin
                    and pull.latest[1302882] == pull.squallNext and math.abs(r.lastDue - r.origin - spec.anchorDelay) <= 2
                if opening or complete then
                    snowStart = r.snowLate or r.lastDue
                    local ready = snowStart + 20.5
                    local previewAt = opening and math.max(r.origin + 34, ready - 2)
                    if complete and spec.snowRepeat and not (r.lastObservation or r.snowLate)
                        and now < r.origin + 22.5 and SnowAfterSlam(self, r) then
                        -- 猛击已发生但还没见到首颗，不能到预计时刻就跳到下一颗。
                        at, snowUntil, snowWait = r.lastDue, r.origin + 22.5, true
                    elseif previewAt and now < previewAt then
                        soonest = math.min(soonest or previewAt, previewAt)
                    elseif now < snowStart + 25.5 then
                        at, snowUntil = snowStart + 23, snowStart + 25.5
                    end
                end
            end
            if at then
                local show = visible and context:Accepts(spec.who)
                -- 笼罩按血量转段。保留内部识别窗口，只画实读或外部已确认的条。
                if spec.phaseOnly and not (r.pendingCast or r.native or r.adjusted) then show = false end
                if spec.finalTimes and self.byID[1292989][1].pendingCast and not (r.native or r.adjusted) then show = false end
                if spec.afterKick and not (r.native or r.adjusted) then
                    if self.byID[1292989][1].pendingCast then show = false end
                    if show and r.lastInPhase and now < at - 3 then
                        show = false
                        soonest = math.min(soonest or at, at - 3)
                    end
                end
                -- 首刀落地就排期，条件刀扇靠近时才画。复用现有唤醒，不为候选长期刷新画面。
                if show and spec.fanPreview and r.optionalDue == at and not (r.native or r.adjusted)
                    and now < at - spec.fanPreview then
                    show = false
                    soonest = math.min(soonest or at, at - spec.fanPreview)
                end
                -- 首口成功早于开场估计时，内部保留下一口的时钟，不再显示已发生的首口。
                local spent = (r.spentDue == at or r.openingSpent and r.index == 1)
                    and not (r.native or r.projection or r.adjusted)
                if show and spec.id == BREATH then
                    if delayed then show = false end
                    local wait = PendingBreath(r, now)
                    if wait then
                        show = false
                        if not soonest or wait < soonest then soonest = wait end
                    end
                end
                local waitingHurricane = spec.id == 1289129 and not (r.lastObservation or r.native or r.adjusted)
                if waitingHurricane then show = false end
                if spec.itemKey == "enrage" then
                    show = (not pull.dead or pull.watchRaid) and context:Visual(r.item)
                end
                if show and self.bounded and spec.key == "slam" then
                    show = context:Visual(r.item)
                end
                if show and (tail or spent) then
                    if planned then
                        planned[#planned + 1] = {uid=r.key, at=at, id=spec.id, category=spec.category, occurrence=r.occurrence}
                    end
                elseif show then
                    local item = r.item or alert or self.master
                    -- 只供横条绘制。中途恢复的原生计时可能没有开战或上一轮时刻。
                    local start = r.lastDue or r.origin
                    if not start or start > now then
                        if r.displayDue ~= at then r.displayDue, r.displayStart = at, now end
                        start = r.displayStart
                    end
                    local row = {
                        uid = r.key, at = at, startedAt = start, id = spec.id, icon = spec.icon or item.icon,
                        categoryName = spec.categoryName, category = spec.category, dispel = spec.dispel,
                        name = spec.name or item.name, estimated = not r.native and not r.measured,
                        window = not r.native and not r.measured and (r.liveWindow
                            or (r.lastObservation or r.anchor) and spec.calibratedWindow
                            or r.index > 1 and spec.window or r.index == 1 and spec.firstWindow) or nil,
                        possible = (r.optionalDue == at or spec.id == 1302770 and not r.due
                            or spec.earlyLead and r.origin and r.index % 3 == 0
                            or r.wakeSample and LastDreamBreath(r, at))
                            and not r.native and not r.adjusted or nil,
                        occurrence = r.occurrence,
                    }
                    if backup then
                        row.startedAt, row.possible, row.occurrence = r.backupFrom, true, nil
                        row.opensAt, row.closesAt = at - r.backupEarly, at + r.backupLate
                        row.countdownAt, row.window = (row.opensAt + row.closesAt) * .5, nil
                    else
                        ForecastRange(pull, r, row)
                    end
                    if r.shortFlame and r.shortFlame == r.lastDue and r.projection == "clock"
                        and not (r.native or r.adjusted) and at == r.shortFlame + 2 then
                        row.currentOnly = true
                    end
                    if preview then
                        row.startedAt, row.estimated, row.possible = r.previewStart, true, true
                        row.countdownAt, row.occurrence = at, nil
                        row.opensAt, row.closesAt = r.previewStart + preview.low, r.previewStart + preview.high
                    end
                    if snowUntil then
                        row.estimated, row.occurrence = true, nil
                        row.opensAt, row.closesAt = snowWait and at or snowStart + 20.5, snowUntil
                        if snowWait then
                            row.possible, row.countdownAt = nil, at
                        elseif spec.snowRepeat then
                            row.countdownAt = snowStart + spec.snowRepeat
                            -- 首轮风暴前，若猛击抢占了投掷时刻，等该次猛击和动作间隔过去。仅校正未归零的候选。
                            if not r.anchor then
                                local slam = self.byID[1302623][1]
                                local seen = slam.lastObservation
                                if seen and seen ~= slam.snowInterrupted and seen >= row.opensAt and seen < row.countdownAt and slam.lastEdge == "start"
                                    and not (slam.native or slam.adjusted or slam.paused or slam.canceled) then
                                    row.countdownAt = math.max(row.countdownAt, seen + 2.5)
                                end
                            end
                        end
                    end
                    rows[#rows + 1] = row
                    if planned then planned[#planned + 1] = row end
                end
                if r.prepareLead and not backup then soonest = PrepareRound(self, r, now, soonest) end
                local due = snowUntil or at
                if backup then
                    due = at + r.backupLate
                elseif preview then
                    -- 只画一格。没有 due，不进预警，也不能自行续排。
                    due = r.due or r.previewStart + preview.high
                elseif spec.earlyLead and not r.prepareLead and CanPrepareBreaker(self, r) then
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
                if (show or not self.bounded and (alert or spec.earlyLead or r.prepareLead and r.adjusted or self.deep or pull.phaseSpells))
                    and (not soonest or due < soonest) then soonest = due end
            end
        end
        if spec.id == BREATH and not tail and visible and (delayed or r.wakeSample) and context:Accepts(spec.who) then
            local count = #rows
            if delayed then
                soonest = BreathEstimate(r, rows, r.lastObservation, delayed, soonest)
            else
                soonest = FirstBreath(r, rows, now, soonest)
            end
            if planned and #rows > count then planned[#planned + 1] = rows[#rows] end
        end
    end
    local multi = self.multi
    if multi and multi.due and multi.prepareLead then
        soonest = PrepareRound(self, multi, now, soonest)
    end
    if #rows > 1 then table.sort(rows, Earlier) end
    if planned and #planned > 1 then table.sort(planned, Scheduled) end
    SetRows(rows, planned)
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
        -- 只保留首组窗口内、长条刚结束就接第二投的慢起手。正常节奏仍由下方规则处理。
        if pull.throwWaveEnd and (r.throwSecond or not delta or delta <= 20 or delta > 24
            or not r.backupAt or r.backupFrom ~= r.throwAt or at < pull.throwWaveEnd
            or at - pull.throwWaveEnd > 4) then pull.throwWaveEnd = nil end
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

-- 只有上一轮也是同一种节奏才修数字。漏轮、转场或异常长的间隔不参加。
local function Cycle(r, start, previous)
    local gap = previous and start - previous
    r.cycleFrom = start
    r.lateCycle = r.spec.id == 1272771 and gap and gap >= 18 and gap <= 22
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

    if spec.holdAfterDue and not late and previous and previous ~= r.lastObservation
        and hit > previous + tolerance then
        -- 预计已推进又超出校时容差。无法分清漏记与迟到，续排秒数但不猜轮号。
        r.occurrence, r.previousOccurrence = nil, nil
    end
    r.rangeRow = nil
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
    if spec.id == 1289129 and edge == "success" and not silent then
        local interval = r.hurricaneSuccess and hit - r.hurricaneSuccess
        if not interval or interval > tolerance then r.hurricaneSuccess = hit end
        if interval then
            local period = math.abs(interval - 34) <= 1 and 34
                or math.abs(interval - spec.period) <= 1.5 and spec.period
            if period and period ~= r.period then r.period, changedPeriod = period, true end
        end
    end
    if spec.id == CRYSTAL then r.crystalClock = nil end
    -- 结茧时已经交给原生的凝视可走完，但要等新的明确凝视才恢复周期。
    if spec.id == GAZE and r.stopAfter then
        r.stopAfter = nil
        if late and not (r.native or r.adjusted or r.due) then r.due = previous + r.period end
    end
    if r.wakeSample and hit >= r.wakeSample.wakeAt + 10 then
        r.wakeSample.closed = true
    end
    if spec.id == BREATH and r.origin and not self.pull.recovered and r.lastObservation then
        r.breathDelay = nil
        local interval = hit - r.lastObservation
        if interval > tolerance then
            -- 已有两次同阶段实测时，跨过缺采样的槽仍可用本轮吻合的完读对时。
            -- 只有一次实测时，不能拿跳轮后的时间反推中间也施放过。
            local unfinished = r.lastEdge == "start" and LastDreamBreath(r, r.lastObservation)
            r.breathClock = not unfinished and (math.abs(interval - r.observedPeriod) <= tolerance
                or r.breathClock and expected and math.abs(hit - expected) <= tolerance)
            r.liveWindow = r.breathClock and tolerance or nil
        end
    end
    -- 按本场相邻两次成功分辨快慢节奏。缺轮、重载或跨阶段时恢复原有周期。
    if spec.ruinOpening and edge == "success" and not silent then
        local gap = r.lastObservation and hit - r.lastObservation
        local quick = gap and gap >= 22.5 and gap <= 27 and not (self.pull.dead or self.pull.recovered)
        -- 孤立一次提速仍可能是插招。连续两段吻合才切换，出现反证立即退出。
        r.ruinShort, r.ruinQuick = quick and r.ruinQuick, quick
        r.observedPeriod = r.ruinShort and 23 or spec.observedPeriod
    end
    if spec.floodClock or spec.id == 1272771 then Cycle(r, at, r.cycleFrom) end
    r.returnWindow = nil
    r.lastObservation, r.lastEdge, r.projection, r.pendingNativeAt = hit, edge, nil, nil
    if spec.id == PIERCE then r.silentPierce, r.pierceBand = nil, nil
    elseif spec.id == GAZE then r.chaseSource = nil
    elseif spec.id == BLIGHT then r.blockingBar, r.rangeRow, r.blockFrom, r.blockEnd = nil, nil, nil, nil end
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
            if spec.id == 1302882 and r.delayedDue and r.delayedDue == previous then
                r.due = hit + r.observedPeriod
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
    -- 保留开场表。确实看到上一招时，只校正已经存在的下一格。
    if spec.confirmedGap and r.due and r.lastDue == hit and edge == spec.observeEdge
        and self.pull.clockOrigin and not (r.native or r.adjusted or r.unboundDue or r.canceled or self.pull.recovered) then
        r.due = math.min(r.due, hit + spec.confirmedGap)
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
    [DREAM] = DREAM_WINDOW,
    [1315307] = 2, [1286114] = STAR_WINDOW, [WIND] = 3, [1263086] = 1,
    [1289129] = 2, [BREATH] = 4,
}

-- 出梦首口缺采或时长不符时，只在次口窗口核验新的完整读条。不给漏掉的首口补成功。
local SECOND_CENTER, SECOND_WINDOW = 34, 5.000001 -- 29–39 秒，容纳浮点时间相减的边界误差。
local function SecondBreath(r, hit)
    local s = r.wakeSample
    return s and not (s.blocked or r.due) and (not r.lastObservation or r.lastObservation < s.wakeAt)
        and math.abs(hit - s.wakeAt - SECOND_CENTER) <= SECOND_WINDOW
end

-- 入梦整条缺失时，只找同一绑定上的两次三秒完读。前一口只留样，不能据此确认梦境或苏醒。
local function LostDreamBreath(self, r, hit)
    local pull = self.pull
    if pull.legacy82 or pull.dead or pull.recovered or not pull.clockOrigin or r.origin ~= pull.clockOrigin
        or not pull.breathSource or pull.dreamOpener ~= pull.breathSource
        or r.lastEdge ~= "success" or not r.lastObservation or r.lastObservation > r.origin + 40
        or r.due or r.native or r.retiredNative or r.adjusted or r.paused or r.canceled or r.unboundDue
        or r.wakeSample or pull.phaseEvidence and (pull.phaseEvidence.woke or pull.phaseEvidence.dream) then return end
    local wake = self.byID[WAKE][1]
    if wake.origin ~= r.origin or wake.native or wake.retiredNative or wake.adjusted or wake.paused
        or wake.canceled or wake.unboundDue or wake.lastObservation then return end
    if not r.gapBreath and wake.projection == "opening" and NearHit(hit, r.origin + 67, 4) then
        return r.origin + 67, 4
    end
    if r.gapBreath and wake.lastDue == r.origin + wake.spec.fallbackAt
        and NearHit(hit, r.origin + 102, 5) and NearHit(hit, r.gapBreath + 33.5, 3.5) then
        return r.gapBreath + 33.5, 3.5
    end
end

function Timeline:Candidate(pull, id, at)
    local list = self.pull == pull and self.byID[id]
    local r = list and list[1]
    if id == DREAM and r and r.origin and not (r.lastObservation or r.native or r.paused or r.adjusted
        or r.unboundDue or r.canceled or pull.recovered) and r.origin == pull.clockOrigin then
        local finish = at and at + r.spec.offset - r.origin
        if finish and (finish < DREAM_MIN - .12 or finish > DREAM_MAX + .12) then return end
        -- 开场估计在 55 秒到期，晚入梦仍能提供真实的五秒同条完读。
        local slot = r.due or r.lastDue
        if slot == r.origin + r.spec.first then
            if not r.due then
                r.dreamSlot = r.dreamSlot or {origin=r.origin, due=slot}
                r = r.dreamSlot
            end
            return r, DREAM_MAX - list[1].spec.first + .12, list[1].spec.offset
        end
        return
    end
    if id == BREATH and at and r and not r.due then
        local due, window = LostDreamBreath(self, r, at + r.spec.offset)
        if due then return {origin=r.origin, due=due}, window, r.spec.offset end
    end
    -- 只有一口实测时，下一格到期就停止显示。迟到的同条仍可在原容差内完读，
    -- 不用另开一条长计时，也不能凭跨轮的孤立开读推回上次命中。
    if id == BREATH and at and r and r.origin and r.lastDue and at >= r.lastDue
        and not (r.native or r.paused or r.canceled or r.adjusted or r.unboundDue or pull.recovered)
        and (r.due and PendingBreath(r, at) or not r.due and r.origin ~= pull.clockOrigin
            and r.lastEdge == "success" and r.lastObservation and r.lastDue == r.lastObservation + r.observedPeriod) then
        local window = r.spec.tolerance
        if AfterLightning(r, at) then window = math.max(window, r.breathDelay + .75 - r.lastDue) end
        if at + r.spec.offset <= r.lastDue + window then
            return {origin=r.origin, due=r.lastDue}, window, r.spec.offset
        end
    end
    if r and r.wakeSample and not (r.due or r.native or r.paused or r.unboundDue or r.canceled or r.adjusted or r.wakeSample.blocked) then
        if at and not (pull.recovered or pull.dead) and SecondBreath(r, at + r.spec.offset) then
            return {origin=r.origin, due=r.wakeSample.wakeAt + SECOND_CENTER}, SECOND_WINDOW, r.spec.offset
        end
        return r.wakeSample, WAKE_WINDOW, r.spec.offset
    end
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

-- 真实阶段或同条入梦才留首口窗口。单靠开怪倒数不进入此路径。
local function WakeSample(self, breath, wakeAt, actual)
    if self.pull.recovered or not self.pull.clockOrigin then return end
    breath.wakeSample = { origin = breath.origin, wakeAt = wakeAt, due = wakeAt + WAKE_CENTER, actual = actual }
    local wake = self.byID[WAKE][1]
    if not actual and (wake.native or wake.unboundDue) then
        SyncWakeClock(self, not wake.paused and wake.due)
    end
end

-- Retire pre-dream forecasts, never a live native bar. The next breath
-- has its own post-transition offset on a public dream success.
local function EnterDream(self, at, measured)
    self.pull.dreamOpener, self.pull.dreamPairAt = nil, nil
    self.pull.dreamSource = nil
    local breath = self.byID[BREATH] and self.byID[BREATH][1]
    if breath and not (breath.native or breath.adjusted or breath.unboundDue)
        and not (breath.lastObservation and breath.lastObservation >= at)
        and not (breath.anchor == DREAM and at - breath.origin < 2) then
        -- 五秒同条完读也可为吐息恢复一次静默预测。无新读条不续排。
        if measured then
            First(breath, at, breath.spec.anchorDelay)
            breath.projection = "clock"
            WakeSample(self, breath, at + self.byID[WAKE][1].spec.anchorDelay)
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

-- 悲哀之击是瞬发。迷雾只证明本场还在对应轮次，不能当作击飞或哀嚎已经施放。
-- 两者周期不同，按开战时钟取下一格。超过四轮可能跳过整轮，不向后外推。
local function MistPreview(self, mist, at, verified)
    local pull = self.pull
    local origin = pull.clockOrigin
    if not origin or pull.dead or pull.recovered or pull.legacyField or pull.previousPlans or pull.legacy81 then return end
    local round = math.floor((at - origin - mist.spec.first) / mist.spec.period + .5)
    if round < 0 or round > 3 or math.abs(at - origin - mist.spec.first - round * mist.spec.period) > 2 then return end
    local blow = self.byID[1306438][1]
    local changed
    if not (blow.lastObservation or blow.native or blow.retiredNative or blow.adjusted or blow.paused
        or blow.canceled or blow.unboundDue or blow.backupAt) and blow.origin == origin then
        if not blow.due then
            Backup(blow, at, origin + (round + 2) * 35.3 - at, 1.6, 1.6)
            changed = true
        elseif round == 0 and blow.index == 1 then
            blow.backupSource = at
        end
    end
    local wail = self.byID[1271848][1]
    if round == 0 and at < origin + 36.5 and wail.origin == origin and not (wail.due or wail.lastObservation
        or wail.previewStart or wail.native or wail.retiredNative or wail.adjusted or wail.paused
        or wail.canceled or wail.unboundDue or wail.backupAt) then
        Backup(wail, at, origin + 36.5 - at, 3.5, 3.5)
        -- 仅同条完读或明确成功才预留远端窗口，恐魔出现和开场预计都不能单独补。
        if verified and not pull.legacy82 and math.abs(at - origin - mist.spec.first) <= .5 then
            wail.backupSource = at
        end
        changed = true
    end
    return changed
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
    local preview = MistPreview(self, r, at, sample.bar)
    if paired then
        Trace("castShape", r, gap, 13)
        if previous then
            r.preparedDue = r.due
            self:Update(at)
            return
        end
        r.prepareNext = r.index + 1
    end
    if preview then self:Update(at, false) end
end

-- 两轮同源完读只能补一格参考，不写入落印、治疗准备或个人减益。
function Timeline:MoonPair(pull, first, second, now)
    if self.pull ~= pull or pull.boss.boss ~= 3341 or pull.dead or pull.recovered or pull.legacy81
        or not pull.clockOrigin or pull.phaseEvidence and (pull.phaseEvidence.dark or pull.phaseEvidence.barrier) then return end
    local moon, stars = self.byID[1271351][1], self.byID[1286114][1]
    if moon.origin ~= pull.clockOrigin or moon.index ~= 3 or moon.due or moon.backupAt or moon.anchor
        or moon.paused or moon.adjusted or moon.canceled or moon.native or moon.unboundDue or moon.retiredNative
        or stars.canceled or stars.origin ~= pull.clockOrigin then return end
    Backup(moon, second, first - pull.clockOrigin >= 12 and 24.3 or 21.9, 1, 1)
    self:Update(now, false)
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

-- 开场两口后约 12–17 秒可能直接入梦。只容纳这次同源成功边沿提前，不能单凭时长转阶段。
local function ShortDream(self, startedAt, at, actor)
    local pull = self.pull
    local second = pull.dreamPairAt
    local elapsed = at - startedAt
    if not second or not actor or actor ~= pull.dreamOpener or elapsed < 4.8 - .000001
        or elapsed >= 5 or startedAt - second < 12 or startedAt - second > 17 then return false end
    local r = self.byID[BREATH][1]
    return r.origin == pull.clockOrigin and r.lastObservation == second and r.lastEdge == "success"
        and not (r.due or r.native or r.paused or r.unboundDue or r.adjusted or r.canceled)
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
    if not arrival and (not span or math.abs(at - startedAt - span) > .12
        and not (id == DREAM and ShortDream(self, startedAt, at, source))) then return false end
    if id == DREAM then
        if pull.recovered or not pull.clockOrigin or r.origin ~= pull.clockOrigin or r.lastObservation
            or at - r.origin < DREAM_MIN or at - r.origin > DREAM_MAX
            or pull.phaseEvidence and pull.phaseEvidence.woke then return false end
        tolerance = DREAM_MAX - r.spec.first
    end
    if r.lastObservation and at - r.lastObservation <= tolerance then return false end
    local resume = not r.due and r.wakeSample and not r.wakeSample.blocked and math.abs(at - r.wakeSample.due) <= WAKE_WINDOW
        and math.abs(startedAt + span - r.wakeSample.due) <= WAKE_WINDOW
    local second = id == BREATH and not pull.recovered and SecondBreath(r, at) and SecondBreath(r, startedAt + span)
    local reconnect = id == BREATH and source and source == pull.breathSource and not r.due
        and LostDreamBreath(self, r, at) and LostDreamBreath(self, r, startedAt + span)
    if reconnect and not r.gapBreath then
        r.gapBreath = at
        return false
    end
    -- 苏醒仍是估计时，开读冲突撤掉的只是显示。同一条确实成功仍以完读校时。
    local completed = not r.due and r.wakeSample and r.wakeSample.withdrawn == startedAt
    if not (resume or second or reconnect or completed or id == BREATH and AfterLightning(r, startedAt)
        or r.due and math.abs(at - r.due) <= tolerance
        or r.lastDue and math.abs(at - r.lastDue) <= tolerance) then return false end
    local prior = id == BREATH and r.lastEdge == "success" and r.lastObservation
    if not ObserveHit(self, r, at, arrival and "arrival" or "success", at, false, true) then return false end
    if id == 1263086 and r.origin == pull.clockOrigin and not (pull.recovered or pull.legacyTimeline) then
        -- 姓名板没有公开身份时，单根三秒条不够。复查过原条且同一绑定紧接首轮
        -- 两秒尖啸，才从三秒条起点接一次静默喷吐。换板会清除 pace.actor。
        local pace, spit = pull.tidePace, self.byID[1263726][1]
        if pace and pace.verified and pace.actor and pace.actor == pace.source and pace.scream == startedAt
            and pace.spit and pace.at == pace.spit and NearHit(pace.spit, pull.clockOrigin + spit.spec.first, 1)
            and at - pace.spit >= 5 and at - pace.spit <= 8 and not (pull.phaseEvidence and pull.phaseEvidence.leftAt)
            and not (spit.due or spit.native or spit.paused or spit.adjusted or spit.canceled or spit.unboundDue
                or spit.lastObservation or spit.retiredNative or spit.projection) then
            Backup(spit, pace.spit, spit.observedPeriod, spit.spec.repeatEarly, spit.spec.repeatLate)
            spit.backupSource = pace.actor
        end
    elseif id == BREATH and source and r.origin == pull.clockOrigin then
        -- 只有这次明确接受的同条完读计入开场。预计到点、公开开读和梦中吐息均不累计。
        if not prior and math.abs(at - r.origin - r.spec.first) <= tolerance then
            pull.dreamOpener = source
        elseif prior and source == pull.dreamOpener and math.abs(at - prior - r.observedPeriod) <= tolerance then
            pull.dreamPairAt = at
        end
    end
    if id == BREATH then
        pull.breathSource = source
        if resume and r.wakeSample.paired and r.wakeSample.lightning then r.wakeReturn = at end
    end
    if reconnect then
        -- 漏过的轮数未知。只认刚刚完整结束的这一口，后续仍须再次完读才能连排。
        r.gapBreath, r.occurrence, r.previousOccurrence = nil, nil, nil
    elseif resume or second then
        r.wakeSample, r.occurrence, r.previousOccurrence = nil, nil, nil
        if resume then WakeEvidence(5) end
    elseif completed then
        r.wakeSample.withdrawn = nil
    end
    if id == DREAM then
        EnterDream(self, at, true)
        pull.dreamSource = source
        WakeEvidence(1)
    elseif id == BREATH and pull.dreamSource then
        local wake = self.byID[WAKE][1]
        local same = pull.dreamSource == source
        pull.dreamSource = nil
        -- 复用已接受的第一格。缺采后补回的次口、跨阶段吐息和开场兜底都不授权。
        if same and wake.projection == "clock" and wake.origin == r.origin and r.origin ~= pull.clockOrigin
            and wake.due == r.origin + wake.spec.anchorDelay and not (wake.native or wake.unboundDue
            or wake.canceled or wake.paused or wake.adjusted or pull.recovered)
            and math.abs(at - r.origin - r.spec.anchorDelay) <= r.spec.tolerance then
            wake.preparedDue = wake.due
            if r.wakeSample then r.wakeSample.paired = true end
        end
    end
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
    -- 同一成员上一轮有真实变熊和怒吼才校时。换成员、推断变形与同步恢复沿用原值。
    if spec.learnDelay and not (r.native or r.adjusted or r.paused or r.unboundDue or self.pull.recovered) then
        local phase = self.pull.phaseEvidence
        if phase and phase.roarDelay and phase.member == phase.roarMember and phase.formAt == at
            and phase.form == id and not phase.inferredBear then
            delay = phase.roarDelay
        end
    end
    First(r, at, delay, id)
    -- 首轮喊话预估可能已到期。真实荆棘移除仍从第一轮开始。
    if spec.id == CRYSTAL and r.occurrence then r.occurrence = 1 end
    if spec.id == BREATH and id == DREAM and not (r.native or r.adjusted) then
        WakeSample(self, r, at + self.byID[WAKE][1].spec.anchorDelay)
    end
    Trace("timeAnchor", r, id, r.due and r.due - at)
    return true
end

-- Deep clocks use completion times. Only named events can confirm a slot.
-- A hidden timeline still owns its windows, including a native totem timer.
local function Protected(r)
    return r.native or r.adjusted or r.unboundDue or r.canceled
end

-- 只撤本轮预计。不能用上次成功加周期硬切，真实第二口仍可能早于苏醒完成。
-- 机制层已核实开读来源和候选唯一性，中断另须复核同单位同条号。
function Timeline:DreamBreath(pull, sample, at, canceled)
    if not pull or pull ~= self.pull or pull.dead then return end
    local r = self.byID[BREATH][1]
    if canceled and sample.breathWait and r.rangeRow == sample.breathWait then
        r.rangeRow = nil
        self:Update(at, false)
        return
    end
    local s = r.wakeSample
    -- 仅限出梦后上次实测直接排出的下一格。未知时长的同条仍可按三秒正常校时。
    if r.origin and r.origin ~= pull.clockOrigin and sample.phase == r.origin and r.lastEdge == "success"
        and r.lastObservation and (not s or s.closed and not s.blocked and r.lastObservation >= s.wakeAt + 10)
        and not (pull.recovered or r.paused or Protected(r)) then
        if canceled and r.breathDelay and (sample.slot == r.due or sample.slot == r.lastDue) then
            r.breathDelay = nil
            self:Update(at)
        elseif not (canceled or sample.finish or r.breathDelay) and sample.bar and r.due
            and r.due == sample.slot and r.lastDue == r.lastObservation then
            local finish = at + 2
            if finish >= r.due - 2 - .12 and finish <= r.due + (r.breathClock and 1.5 or .5) + .12 then
                sample.wakeShort, sample.laterBreath = true, r.lastObservation
            end
        end
        return
    end
    if s and r.origin == sample.phase and not Protected(r) then
        if canceled then
            if s.early == sample.at then
                s.early = nil
                if s.shown == 3 then self:Update(at) end
            elseif s.withdrawn == sample.at then
                s.withdrawn = nil
            end
            -- 无法区分闪电与吐息的中断不能当作吐息完读，更不能续排。
            if sample.at >= s.wakeAt + 9.5 and sample.slot == s.due and not r.due then
                s.closed = true
                self:Update(at)
            end
        elseif r.due == sample.slot and LastDreamBreath(r, r.due) then
            -- 仅在本来就在等梦末一口时接受弱证据。只看到开读也不能称为命中。
            local left = s.wakeAt - sample.at
            sample.dreamEnd = true
            if left >= 3.2 and left <= 5.2 then
                s.early = sample.at
            elseif left > 0 then
                s.early = nil
            end
        end
    end
    if not r.due or r.origin ~= sample.phase or r.due ~= sample.slot or Protected(r)
        or not LastDreamBreath(r, r.due) then return end
    if not canceled and (sample.finish or sample.at + sample.span) <= r.wakeSample.wakeAt + .12 then return end
    if not canceled then r.wakeSample.withdrawn = sample.at end
    r.due, r.breathClock, r.liveWindow = nil, nil, nil
    self:Update(at)
end

-- 同一首领、同一根短条完整结束，只校正尚未过期的弱预计，不抢真实吐息的下一格。
function Timeline:WakeLightning(pull, sample, at)
    if not pull or self.pull ~= pull or pull.dead or pull.recovered then return end
    local r = self.byID[BREATH][1]
    -- 已有两次吻合的吐息时，短条最晚可在上口后 19.5 秒完成。仅修正本格。
    if sample.laterBreath then
        if r.origin ~= sample.phase or r.lastObservation ~= sample.laterBreath or r.lastEdge ~= "success"
            or r.breathDelay or r.paused or Protected(r) or math.abs(at - sample.at - 2) > .12
            or sample.slot ~= r.due and sample.slot ~= r.lastDue
            or at < sample.slot - 2 or at > sample.slot + (r.breathClock and 1.5 or .5) then return end
        r.breathDelay = at + 3.5
        self:Update(at)
        return
    end
    local s = r.wakeSample
    if not s or s.closed or s.blocked or s.early or s.lightning or r.due or Protected(r)
        or s.origin ~= sample.phase or s.due ~= sample.slot or at >= s.wakeAt + 14.5
        or sample.at < s.wakeAt + 9.7 or sample.at > s.wakeAt + 11.5
        or math.abs(at - sample.at - 2) > .12 then return end
    s.lightning = at
    self:Update(at)
end

-- 独立的阶段倒数没有法术编号。与实际转火、原生施法和声音完全分开。
function Timeline:Souls(pull, event, at, actor, interrupted)
    local links = self.linked
    if self.pull ~= pull or not links or not links.souls then return end
    local haunt = self.byID[1269872][1]
    local canResume = haunt.spec.tetherReturn and pull.clockOrigin
        and not (pull.dead or pull.recovered or haunt.paused or Protected(haunt))
    local source, estimate
    if event == "begin" then
        local gap = haunt.hauntAt and at - haunt.hauntAt
        if canResume and gap and gap >= 18 and gap <= 40 then source = haunt.hauntSource end
        -- 鬼影开读缺测时，同一本体两轮明确束缚也能独立定位本轮结束。
        -- 不能覆盖已见的冲突开读，匿名前摇须等同一条确认。
        local cycle = links.tetherAt and at - links.tetherAt
        if canResume and not pull.legacyTimeline and not gap and cycle and cycle <= 64 then
            if cycle >= 54 then
                source = links.tetherSource
            elseif cycle >= 52 and not pull.legacy77 and not pull.legacy81 then
                -- 更短的两轮只补画面，不扩大同源准备音的区间。
                estimate = links.tetherSource
            end
        end
        links.shortTether = not actor and estimate or nil
        links.tetherAt, links.tetherSource = at, canResume and actor or nil
        -- 先排匿名束缚时保留本轮鬼影来源，明确确认只补鬼影，不重开已排好的束缚和碎魂。
        links.tetherCandidate = not actor and source or nil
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
    elseif event == "estimate" or event == "opening" then
        -- 首轮过快会直接再束缚。只有复查通过且位于慢组的首轮才允许先留静音参考。
        local opening = event == "opening"
        if opening and (pull.legacy82 or not canResume or at - pull.clockOrigin < 39
            or at - pull.clockOrigin > 57) then return end
        -- 同条转引导后沿用原来的起点，并把撤销责任交给新条号。
        if not canResume or links.tetherEnd.origin ~= at or haunt.origin or haunt.hauntAt
            or pull.legacy77 or pull.legacy81 or pull.legacyTimeline then return end
        if haunt.backupAt then return not pull.legacy82 and not opening and haunt.backupFrom == at end
        Backup(haunt, at, haunt.spec.tetherReturn, 1.5, 1.5, opening and at + 5 or nil)
        self:Update(API.Now(), false)
        return true
    elseif event == "confirm" then
        if links.tetherEnd.origin ~= at then return end
        source, links.tetherCandidate = links.tetherCandidate, nil
        estimate, links.shortTether = links.shortTether, nil
        if canResume and actor and not links.tetherSource then links.tetherSource = actor end
        if not (canResume and actor and (actor == source or actor == estimate)) or haunt.origin or haunt.hauntAt then return end
    else
        Discard(self, links.souls)
        if event == "cancel" then
            links.tetherCandidate, links.shortTether = nil, nil
            if links.tetherAt and (interrupted or (at or API.Now()) < links.tetherAt + 29.8) then
                links.tetherSource, haunt.backupAt = nil, nil
            end
            Discard(self, links.tetherEnd)
            -- 正常引导结束也会收到停止，只在明显中断时撤回尚未发生的预计。
            if haunt.anchor == 1270498 and (interrupted or (at or API.Now()) < haunt.origin + 29.8)
                and not (haunt.lastObservation or Protected(haunt)) then First(haunt, nil) end
        end
    end
    if actor and actor == source then
        First(haunt, at, haunt.spec.tetherReturn, 1270498)
        haunt.tetherActor = actor
    elseif actor and actor == estimate then
        Backup(haunt, at, haunt.spec.tetherReturn, 1.5, 1.5)
    end
    self:Update(API.Now(), false)
end

local function ConfirmFlame(r, actor)
    -- 取得可靠起点后，不再沿用开场仅收到成功时留下的限制。
    r.openingAt, r.openingActor, r.openingSpent = nil, nil, nil
    r.flameActor, r.spentDue, r.pairedFlame, r.pairedActor = actor or nil, nil, nil, nil
end

-- 同波两名守卫共用一条预估，当前读条仍由各自的施法记录负责。
function Timeline:Dragon(pull, event, at, started, source, paired)
    if self.pull ~= pull or pull.boss.boss ~= 1084 or not self.byID[1298428] then return end
    local nova, flame = self.byID[1298428][1], self.byID[18435][1]
    if event == "firstBall" then
        -- 只接受本体升空时的首发。后见的火球、恢复和目标切换都不能重置首波。
        if pull.dead or pull.recovered or not pull.clockOrigin or not started or started < pull.clockOrigin + 30
            or at < started or at - started > 3.2 or not pull.deep.flying or pull.deep.breathSeen
            or nova.guardBar or nova.origin or nova.lastObservation or nova.paused or Protected(nova) then return end
        First(nova, started, 27.9, 18392)
        nova.projection = "clock"
    elseif event == "ignite" then
        if pull.recovered or pull.deep.flying == false or nova.guardBar or nova.lastObservation
            or nova.paused or Protected(nova) then return end
        if nova.origin and (nova.anchor ~= 18392 or not nova.due
            or math.abs((started or at) + nova.spec.first - nova.due) > nova.spec.tolerance) then return end
        First(nova, started or at)
    elseif event == "guardBar" then
        -- 已确认守卫的完整五秒条与首波预估冲突。后续点燃不再是首轮前招，不用匿名条推下一波。
        if pull.deep.flying == false or nova.guardBar or nova.lastObservation then return end
        nova.guardBar = true
        if not nova.origin or not nova.due or nova.paused or Protected(nova) then return end
        nova.due = nil
    elseif event == "air" then
        Discard(self, flame)
    elseif event == "land" then
        Discard(self, nova)
        -- 首吼到首口及后续间隔都不固定。保留原生条，不沿用开场的 17 秒。
        if not (flame.native or flame.unboundDue or flame.paused) then
            First(flame, nil)
            flame.occurrence = nil
        end
        flame.observedPeriod = nil
    elseif event == "holdFlame" or event == "checkedFlame" then
        -- 复查看见公开编号先撤旧估计，同条成功才按开读校时。按当前时间刷新，避免回拨别的倒数。
        if not started or pull.dead or pull.recovered or pull.deep.flying ~= nil or pull.deep.breathSeen
            or Protected(flame) or flame.paused
            or flame.lastObservation and started <= flame.lastObservation + flame.spec.tolerance then return end
        if event == "holdFlame" then
            if not (flame.due or flame.rangeRow and flame.rangeRow.holdUntil) then return end
            flame.due, flame.projection, flame.rangeRow = nil, nil, nil
        elseif not ObserveHit(self, flame, started, "start", started, true) then return
        else ConfirmFlame(flame, source) end
    elseif event == "flame" and paired and pull.deep.flying == nil and not pull.deep.breathSeen then
        -- 同一条两秒普通施法经过中途复查并成功。只授权下一口的静默警戒，
        -- 不登记公开开读、不猜轮号，也不能用到期回调继续滚动。
        if not started or math.abs(at - started - 2) > .12 or pull.dead or pull.recovered
            or not flame.origin or flame.origin ~= pull.clockOrigin or flame.paused or Protected(flame)
            or not flame.observedPeriod then return end
        -- 上一口公开、这一口受限时，也须同一本体。不能用陈旧的开读通过漏轮检查。
        local prior = flame.pairedFlame or flame.lastObservation
        if prior then
            local actor = flame.pairedActor
            if not flame.pairedFlame then actor = flame.flameActor end
            if started - prior < 13 or actor and source and actor ~= source then return end
            if started - prior > 22.5 or actor ~= source
                or not flame.pairedFlame and (not source or flame.lastEdge ~= "start") then
                -- 漏轮或身份可读性改变后，先保留新起点，等另一条同源完读佐证。
                flame.pairedFlame, flame.pairedActor = started, source
                return
            end
        elseif flame.openingAt or flame.openingSpent then
            -- 单独的成功不能代替完整施法，也不能封死余下整段地面阶段。
            if flame.openingAt and started - flame.openingAt < 13
                or flame.openingActor and source and source ~= flame.openingActor then return end
            flame.pairedFlame, flame.pairedActor = started, source
            return
        elseif math.abs(started - flame.origin - flame.spec.first) > flame.spec.firstWindow then
            if started - flame.origin > flame.spec.first + flame.spec.firstWindow then
                flame.pairedFlame, flame.pairedActor = started, source
            end
            return
        end
        flame.pairedFlame, flame.pairedActor = started, source
        flame.openingAt, flame.openingActor, flame.openingSpent = nil, nil, nil
        flame.rangeRow, flame.occurrence = nil, nil
        flame.lastDue, flame.due, flame.projection = started, started + flame.observedPeriod, "clock"
        flame.flameSuccess = nil
    elseif event == "flame" or event == "flameSuccess" then
        -- 起飞前须有两次本体完读才能补第三口。时钟到点、同条重复和其他两秒法术不算第二次。
        if not started or pull.dead or pull.recovered or Protected(flame) or flame.paused
            or flame.lastObservation and started <= flame.lastObservation + 3 then return end
        local landed = pull.deep.flying == false
        local gap = landed and 2 or flame.observedPeriod
        if not gap or pull.deep.flying or not landed and pull.deep.breathSeen or started + gap <= at then return end
        if not landed then
            -- 上一口见过开读，这一口只见本体成功。收起已用掉的预计，不冒充开读续排。
            local tail = flame.rangeRow
            if tail and tail.holdUntil and event == "flameSuccess" and source
                and (not flame.openingActor or source == flame.openingActor)
                and (not flame.flameActor or source == flame.flameActor)
                and started >= tail.at - flame.spec.window and (flame.lastObservation or at >= tail.at) then
                if flame.lastObservation then flame.spentDue = tail.at end
                flame.rangeRow = nil
                self:Update(at, false)
            end
            if not flame.origin or flame.lastObservation then return end
            -- 第三口早于预计放完时，只收本体两次完读留下的旧条，不续第四口。
            if flame.spec.retireSpent and event == "flameSuccess" and source and source == flame.openingActor
                and not flame.openingAt and flame.projection == "clock" and flame.due and flame.due > at
                and started >= flame.due - flame.spec.window then
                flame.due, flame.projection, flame.openingActor = nil, nil, nil
                self:Update(at, false)
                return
            end
            if flame.openingAt then
                local delta = started - flame.openingAt
                if source ~= flame.openingActor or delta < 13 or delta > 22.5 then return end
                if event ~= "flameSuccess"
                    and math.abs(flame.openingAt - flame.origin - flame.spec.first) > flame.spec.tolerance then return end
                flame.openingAt = nil
                flame.openingActor = flame.spec.retireSpent and event == "flameSuccess" and source or nil
            else
                if flame.projection then return end
                local errorSec = math.abs(started - flame.origin - flame.spec.first)
                -- 本体明确成功，首口在原开场窗内且明显偏早。只把下一口提前到本次起读估计加 17 秒。
                -- 晚到不能推迟已有预告。匿名两秒条仍按原先的窄窗处理。
                local early = flame.spec.holdAfterDue and event == "flameSuccess" and source
                    and started < flame.origin + flame.spec.first and errorSec <= flame.spec.firstWindow
                if errorSec > flame.spec.tolerance and not early then
                    -- 首口只收到明确编号的成功时，保留开场浮动范围内的证据。不动第二口，
                    -- 还要同一本体再一次明确成功，才接回第三口。匿名两秒条不能借用宽窗。
                    if event == "flameSuccess" and source then
                        -- 明确成功可以结束首口显示。过早的首口不参与后两口校时。
                        if errorSec <= flame.spec.firstWindow then
                            flame.openingAt, flame.openingActor = started, source
                        end
                        flame.openingSpent = true
                        if flame.rangeRow or flame.openingAt and flame.spec.holdAfterDue then
                            flame.rangeRow = nil
                            self:Update(at, false)
                        end
                    end
                    return
                end
                if source then flame.openingAt, flame.openingActor = started, source end
            end
        end
        flame.flameSuccess = event == "flameSuccess"
        if flame.due and math.abs(flame.due - started - gap) < .2 then
            if not landed then flame.projection = "clock" end
            if flame.rangeRow or flame.flameSuccess and flame.spec.holdAfterDue then
                flame.rangeRow = nil
                self:Update(at, false)
            end
            return
        end
        flame.due, flame.projection, flame.occurrence = started + gap, "clock", nil
        flame.lastDue = started
        -- 只在首次认出时判断。较早出现的正常倒数，最后半秒仍保留数字。
        flame.shortFlame = landed and at - started >= 1.5 and started or nil
    elseif event == "stopFlame" then
        if not started or flame.projection ~= "clock" or flame.lastDue ~= started
            or pull.deep.flying ~= false or Protected(flame) then return end
        flame.due, flame.projection = nil, nil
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
    if id == PIERCE and r.silentPierce == r.due and not (r.native or r.adjusted) then return false end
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

-- 同条匿名穿刺只能暂留画面，不占用排期。失败、换条、换绑都由原读条的退场路径释放。
function Timeline:SpiderBlock(pull, bar, stop)
    local b = self.deep and self.deep[BLIGHT]
    if not b or self.pull ~= pull then return end
    local now = API.Now()
    if stop then
        if b.blockingBar ~= bar then return end
        b.blockingBar = nil
        if b.rangeRow and b.rangeRow.at == bar.blockDue then b.rangeRow = nil end
    else
        if pull.dead or pull.recovered or not pull.clockOrigin or b.paused or Protected(b) or not b.due
            or b.blockingBar or not bar.bar or now > bar.at + .35 then return end
        local due = b.due
        if b.lastDue and b.lastDue >= bar.at - .35 and b.lastDue <= bar.at
            and b.lastDue ~= b.lastObservation and b.lastDue ~= b.nativeHit
            and b.rangeRow and b.rangeRow.at == b.lastDue then due = b.lastDue end
        if due < bar.at - .35 or due >= bar.at + 2 then return end
        b.blockingBar, bar.blockDue = bar, due
        if b.rangeRow and b.rangeRow.at == due then b.rangeRow.holdUntil = bar.at + 2.17 end
    end
    self:Update(now, false)
end

local function CalibrateBlight(self, at, hit, corroborated)
    local s, origin = self.deep, self.pull.clockOrigin
    local b, p = s[BLIGHT], s[PIERCE]
    if not origin or not b.due or Protected(b) or b.paused or self.pull.dead then return end
    -- Shift the pull estimate only for the actual opening slot. A missed
    -- first pierce must never move poison by a whole later occurrence.
    if b.index == 1 and not b.lastObservation and not b.nativeHit
        and NearHit(hit, origin + p.spec.first, p.spec.tolerance) then
        b.due = hit + (b.spec.first - p.spec.first)
    elseif b.due >= at and b.due < hit then
        if not corroborated and hit > API.Now() then b.blockFrom, b.blockEnd = b.due, hit end
        b.due = hit
        b.rangeRow = nil
        return true
    elseif corroborated and not self.pull.recovered and b.lastDue and b.lastDue >= at - .35
        and b.lastDue < hit and b.lastDue ~= b.lastObservation and b.lastDue ~= b.nativeHit
        and NearHit(b.due, b.lastDue + b.period, .001) then
        -- 到点唤醒可能早于成功事件。只修紧邻的一格，不改上次实测，也不使用本人中毒时间。
        b.due, b.rangeRow = hit + b.period, nil
        return true
    end
end

-- The catalogue places attunement 29.5s into a 60.7s cycle. A real
-- attunement far from that split invalidates the previous preparation.
local function CheckSpray(s, hit)
    local r = s[SPRAY]
    if not r.due or r.due < hit - r.spec.duration or Protected(r) then return end
    local split = r.period - s[ATTUNE].spec.anchorDelay
    if math.abs(r.due - hit - split) > 6 then
        ClearForecast(r)
        local ctx = YHUD.RaidContext
        if ctx and ctx.capture and ctx.Witness then ctx:Witness("crystalShift", r.spec.id) end
    end
end

-- No expired forecast counts as the previous short cast. A late third
-- pulse is evidence for the two-breaker variant, never a third tank cue.
local function ShortCast(s, id, hit, inferred, priorPulse)
    local spray, attune = s[SPRAY], s[ATTUNE]
    if s.phase ~= id or hit - s.phaseAt > 35 then
        s.phase, s.phaseAt = id, hit
        s.third = nil
    end
    if id == PULSE then
        -- 喷射撤掉上一段的旧拳。两次新的脉冲各有同条完读，才按新一组接回预计。
        -- 保持脉冲阶段，不能把预计调谐当成实发，也不赋予重击预告资格。
        local b, pulse = s[BREAKER], s[PULSE]
        if inferred and priorPulse and priorPulse == s.previousAt and s.previous == PULSE and not s.third
            and spray.estimateAt and s.previousAt > spray.estimateAt
            and NearHit(s.previousAt, spray.estimateAt + pulse.spec.anchorDelay, 2)
            and NearHit(hit, s.previousAt + pulse.spec.intervals[1], 1)
            and attune.due and not Protected(attune) and not attune.paused
            and not (b.due or b.paused or b.twoOnly or Protected(b)) then
            local split = hit + attune.spec.anchorDelay - pulse.spec.anchorDelay - pulse.spec.intervals[1]
            if NearHit(split, attune.due, 2) then
                First(b, split, b.spec.anchorDelay)
                b.projectedSplit = split
            end
        end
        if NearHit(hit, attune.due, 5) or NearHit(hit, attune.lastDue, 5) then
            s.third = true
            ClearForecast(s[PULSE], inferred)
            if b.projectedSplit and b.origin == b.projectedSplit then ClearForecast(b, true) end
        end
        if not inferred and NearHit(hit, spray.due, 25) then
            ClearForecast(s[BREAKER])
            if not Protected(spray) then ClearForecast(spray) end
            local ctx = YHUD.RaidContext
            if ctx and ctx.capture and ctx.Witness and not spray.due then ctx:Witness("crystalShift", spray.spec.id, 2) end
        end
    end
    s.previous, s.previousAt = id, hit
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
local function OpeningTotems(self, at, variant)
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
    local ctx = YHUD.RaidContext
    if ctx and ctx.capture and ctx.Witness then ctx:Witness("chainWindow", r.spec.id, variant or 2) end
    self.corrections = self.corrections + 1
    self:Update(math.max(at, API.Now()), false)
    return true
end

-- 用确认的前招校时。普通预计到期就停，迟发洪流只接同源强化。
local function DelayBounded(self, r, at, actor)
    local id, pull = r.spec.id, self.pull
    if id == 1293569 then
        r.floodActor = not pull.dead and actor or nil
        return
    end
    if not actor or not pull.clockOrigin or pull.recovered or pull.dead then return end
    local target, due
    if id == 1311134 then
        target = self.byID[1293569][1]
        local prior = target.cycleFrom
        if not prior or target.floodActor ~= actor or target.paused or Protected(target) then return end
        -- 旧窗已结束。同一本体确实开始强化，才接一格即将到来的洪流，不重复预告。
        if not target.due and not pull.previousPlans and at - prior >= 31.8 and at - prior <= 34
            and target.lastDue == prior + target.observedPeriod and not target.nativeHit then
            target.delayedFrom, target.delayedRow = nil, nil
            target.due, target.delayedDue = at + 4, at + 4
            target.projection, target.returnWindow = "clock", true
            r.delayedTarget, r.delayAt = target, at
            return
        end
        if at - prior < 23 or at - prior >= 25
            or target.due ~= prior + target.observedPeriod then return end
        due = at + 4.5
    elseif id == 1302623 then
        target = self.byID[1302882][1]
        if target.index ~= 1 or target.lastObservation or at < pull.clockOrigin + 36
            or target.due ~= pull.clockOrigin + target.spec.first then return end
        due = pull.clockOrigin + 42.5
    else return end
    if target.paused or Protected(target) or target.due <= math.max(at, API.Now()) then return end
    target.delayedFrom, target.delayedDue = target.due, due
    target.delayedRow = target.rangeRow
    target.due, r.delayedTarget, r.delayAt = due, target, at
end

local function ObserveBounded(self, r, anchors, at, edge, actor)
    local spec = r.spec
    local tolerance = spec.tolerance or 2
    -- 首轮或迟到的首颗采用单独显示的起点，不能按原到期点判断第二颗是否仍然在场。
    if spec.snowRepeat and not r.due and r.origin and r.snowClosed ~= r.origin
        and (edge == "start" or edge == "success") and (r.snowLate or not r.anchor and r.lastObservation) then
        local since = at - (r.snowLate or r.lastObservation)
        if since > tolerance and since <= 25.5 then
            r.snowClosed = r.origin
            self:Update(math.max(at, API.Now()), false)
        end
        return
    end
    -- 第二颗已经出现就撤掉静音预计，不能把本次开读再当首颗续排。
    if spec.id == 1302770 and r.anchor == 1302882 and not r.due and r.lastDue
        and at > r.lastDue + tolerance and at < r.lastDue + 25.5 and r.snowClosed ~= r.origin
        and (edge == "start" or edge == "success") and self.pull.squallNext then
        if spec.snowRepeat and not (r.lastObservation or r.snowLate) and edge == "start"
            and at <= r.origin + 22.5 and SnowAfterSlam(self, r) and not (Protected(r) or r.paused
            or self.pull.dead or self.pull.recovered) then
            r.snowLate = at
        else
            r.snowClosed = r.origin
        end
        self:Update(math.max(at, API.Now()), false)
        return
    end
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

    if edge == "start" then DelayBounded(self, r, at, actor) end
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
local function RestoreBeastStart(r)
    r.rejectedFormToken = r.formToken
    local restore = r.due == r.formDue and not (r.paused or Protected(r))
    if restore then r.due = r.formSaved end
    ClearBeastStart(r)
    return restore
end

function Timeline:BeastCancel(pull, at, bar, token, target)
    if self.pull ~= pull then return end
    local r = target or self.linked and self.linked.forms
    if not r or not r.formDue or bar and bar ~= r.formBar or token and token ~= r.formToken then return end
    if RestoreBeastStart(r) then self:Update(math.max(at, API.Now()), false) end
end

-- 调用方已确认本体和同一根普通读条。只动通用条，不提前确认形态或计算对应技能。
function Timeline:BeastStart(pull, id, at, actor, bar, token)
    local r = self.pull == pull and self.linked and self.linked.forms
    local span = r and r.spec.formCast
    if not span or span <= 0 or not beasts[id] or not actor or not bar or not token
        or not pull.clockOrigin or at < pull.clockOrigin or pull.recovered or pull.dead
        or r.paused or Protected(r) or r.rejectedFormToken == token then return end
    local phase = pull.phaseEvidence
    if phase and (phase.wildAt or phase.wildEnded) or r.lastObservation and at - r.lastObservation < 4 then return end
    if r.formDue then
        if r.formBar == bar and r.formToken == token and r.formActor == actor and r.formSpell == id then return end
        self:BeastCancel(pull, at)
        if r.rejectedFormToken == token then return end
    end
    local due = at + span
    if r.due then
        if r.due <= at or math.abs(r.due - due) > span then return end
    elseif not (r.lastObservation and r.index > #r.spec.times and at - r.lastObservation >= 30) then
        return
    end
    r.formBar, r.formToken, r.formActor, r.formSpell = bar, token, actor, id
    r.formSaved, r.formDue, r.due = r.due, due, due
    self:Update(math.max(at, API.Now()), false)
    return true
end

-- 已确认普通雷霆蜥蜴，同一首领放过链又开读猛击，才推迟本轮。
-- 最后一秒有打断后立即出链的反例，不在此时把倒数往后推。
function Timeline:ChainBlock(pull, at, ends, actor, bar, token)
    local list = self.pull == pull and self.byID and self.byID[1269904]
    local r = list and list[1]
    if not r or not r.spec.blockCast or not actor or not bar or not token or not ends
        or not pull.clockOrigin or pull.recovered or pull.dead or r.paused or Protected(r)
        or r.formDue or token == r.rejectedFormToken or not r.beastAt or not r.due
        or r.beastActor ~= actor or r.chainActor ~= actor or r.lastEdge ~= "success"
        or r.lastObservation ~= r.lastDue or not r.lastDue or r.lastDue < r.beastAt or at <= r.lastDue
        or r.due - at < 1 or ends <= r.due or ends > r.beastAt + 30
        or math.abs(ends - at - r.spec.blockSpan) > .2 then return end
    local phase = pull.phaseEvidence
    if phase and (phase.wildAt or phase.wildEnded) then return end
    r.formBar, r.formToken, r.formActor, r.formSpell = bar, token, actor, r.spec.blockCast
    -- 猛击占用已跨过下一发。仅在本形态内给首领留下很短的转招时间。
    local resume = math.min(ends + (r.spec.blockRecovery or 0), r.beastAt + 30)
    r.formSaved, r.formDue, r.due, r.formCastEnd = r.due, resume, resume, ends
    Trace("timeAnchor", r, r.spec.blockCast, ends - at)
    self:Update(math.max(at, API.Now()), false)
    return true
end

local function BeastForm(self, id, at, actor)
    local forms = self.linked.forms
    if forms.canceled or self.pull.clockOrigin and at < self.pull.clockOrigin then return end
    if forms.lastObservation and at - forms.lastObservation < 4 then
        if forms.knownForm or not id or math.abs(at - forms.lastObservation) > 1 then return end
    end
    local phase = self.pull.phaseEvidence
    if phase and (phase.wildAt or phase.wildEnded) then return end
    if forms.formDue then ClearBeastStart(forms) end
    local screech = self.byID[1269585][1]
    if not (screech.paused or Protected(screech)) then
        local raven = id == 1268774 and actor and not (self.pull.recovered or self.pull.dead)
        First(screech, raven and at or nil)
    end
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
            if r.formDue then ClearBeastStart(r) end
            First(r, nil)
            r.wildCycle, r.beastAt, r.beastConfirmed = nil, nil, nil
            r.beastActor, r.chainActor = actor, nil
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
-- 同一只灵魂可能反复点人。只为下一只安排倒计时，个人减益仍逐次处理。
local function SpiritSlot(r, at, actor)
    if actor then
        local seen = r.spiritSeen
        if not seen then
            seen = {}
            r.spiritSeen, r.spiritCount = seen, 0
        end
        if seen[actor] then return false end
        if r.spiritCount < 128 then
            seen[actor] = true
            r.spiritCount = r.spiritCount + 1
        end
    end
    if not r.spiritOrigin then
        -- 只收到队员新增减益时，不能把明显早于下一波的改点当作新的起点。
        if not actor and r.lastObservation and r.due and r.due - at > 2
            and at - r.lastObservation < r.observedPeriod - 2 then return false end
        return
    end
    local slot = math.floor((at - r.spiritOrigin) / r.observedPeriod + .5)
    local due = r.spiritOrigin + slot * r.observedPeriod
    if slot < 0 or r.spiritSlot and slot <= r.spiritSlot or math.abs(at - due) > 2 then return false end
    return slot
end

-- 仅给这一格画范围。换目标、断条时只撤自己的参考，不动真实施法和野性排期。
function Timeline:ChainPreview(pull, at, cancel)
    local r = self.pull == pull and pull.wild and pull.wild.chain
    if not r then return end
    if cancel then
        if not r.backupAt or r.backupFrom ~= at then return end
        r.backupAt = nil
    else
        local phase = pull.phaseEvidence
        if pull.dead or pull.recovered or pull.legacy83 or r.paused or Protected(r)
            or r.canceled or r.retiredNative or r.adjusted or r.due or r.backupAt or r.backupSource
            or r.lastObservation or r.beastAt or phase and (phase.wildAt or phase.wildEnded) then return end
        Backup(r, at, 4.25, 1.5, 1.5)
    end
    self:Update(API.Now(), false)
end

-- 受限单板只给画面提供参考。已有本轮时不重开，刚好补齐缺失的板也只续一次。
function Timeline:SpiritPreview(pull, at)
    if self.pull ~= pull or pull.dead or pull.recovered or pull.legacy82 then return end
    local list = self.byID[1327369]
    local r = list and list[1]
    if not r or not r.spec.spiritBackup or r.paused or Protected(r) or r.due or r.retiredNative
        or r.spiritOrigin or r.lastObservation or r.lastDue then return end
    local now, delay = API.Now(), r.spec.spiritLead - r.observedPeriod
    if at + delay - now <= 1 then return end
    r.backupSource = at
    if r.backupAt and math.abs(r.backupAt - at - delay) < .01 then return end
    Backup(r, at, delay, r.spec.window, r.spec.window)
    self:Update(now, false)
end

-- 身份明确的姓名板只补眼前一波。不能重置真实点名、召唤相位或原生接管，也不触发声音。
function Timeline:SpiritPlate(pull, at, actor, paired)
    if self.pull ~= pull or pull.dead or pull.recovered or not actor then return end
    local list = self.byID[1327369]
    local r = list and list[1]
    if not r or not r.spec.spiritLead or r.paused or Protected(r) or r.due
        or r.spiritSeen and r.spiritSeen[actor] then return end
    local period = r.observedPeriod
    local due = at + (r.spec.spiritLead - period)
    if r.spiritOrigin then
        local slot = math.floor((due - r.spiritOrigin) / period + .5)
        local phase = r.spiritOrigin + slot * period
        if slot < 0 or r.spiritSlot and slot <= r.spiritSlot or math.abs(phase - due) > .5 then return end
        due = math.min(phase, due)
    elseif not paired then return end
    local now = API.Now()
    if due - now <= 1 or r.lastDue and due - r.lastDue < period - 2
        or r.lastObservation and due - r.lastObservation < period - 2 then return end
    r.index, r.due, r.projection = 1, due, "clock"
    r.carryGap, r.liveWindow, r.preparedDue = nil, r.spec.window, nil
    r.sentVisual, r.sentSound, r.occurrence = nil, nil, nil
    self:Update(now, false)
    return due
end

local function WildHit(self, id, at, edge, actor)
    if id == 1269047 then
        local list = self.byID[1327369]
        local r = list and list[1]
        if not r or not r.spec.spiritLead or not actor or self.pull.recovered or self.pull.dead
            or r.lastObservation or r.spiritOrigin or r.due or r.paused or Protected(r)
            or edge ~= "success" and edge ~= "auraAdded" then return end
        -- 只有明确的召唤成功可以覆盖第二只。仅有光环仍只估首只。
        First(r, at, r.spec.spiritLead)
        r.spiritOrigin = r.due
        if r.spec.spiritBackup and edge == "success" and self.pull.clockOrigin then
            r.carryGap = r.observedPeriod
            r.optionalDue = r.spiritOrigin + r.observedPeriod
        end
        Trace("forecast", r, r.due - at, 1)
        self:Update(math.max(at, API.Now()), false)
        return
    end
    if beasts[id] and (edge == "success" or edge == "auraAdded") then return BeastForm(self, id, at, actor) end
    local list = self.byID[id]
    if not list or id == 1269150 or id == 1269585 or edge ~= "success" and edge ~= "auraAdded" then return end
    local phase = self.pull.phaseEvidence
    local transition = phase and (phase.wildEnded or phase.wildAt)
    -- 凝视来自野性之魂，独立于首领变形。上一形态迟到的记录不能冲掉末段倒数。
    if id ~= 1327369 and transition and at < transition then return end
    local r = list[1]
    local slot
    if id == 1327369 and r.spec.spiritLead then
        slot = SpiritSlot(r, at, actor)
        if slot == false then return end
    end
    local previous = r.lastObservation
    local delta = previous and at - previous
    if delta and delta <= 3 or r.paused or r.native and r.due > at + 2 then return end
    local gap, paired, window, optional
    local final = phase and phase.wildEnded
    if slot then
        paired = r.spiritSlot and slot == r.spiritSlot + 1
        -- 只认连续两只不同灵魂的首次施放。两波都偏晚才微调下一波，不移动召唤起点。
        local drift = r.spec.spiritDrift
        local late = drift and actor and edge == "success" and not self.pull.recovered and not self.pull.dead
            and at - (r.spiritOrigin + slot * r.observedPeriod) >= drift
        r.spiritOffset = paired and late and r.spiritActor and r.spiritActor ~= actor
            and (r.spiritLate and drift or r.spec.spiritBackup and drift * .5) or nil
        r.spiritLate, r.spiritActor = late, actor
        r.spiritSlot = slot
        gap, window = r.spiritOrigin + (slot + 1) * r.observedPeriod - at + (r.spiritOffset or 0), r.spec.window
    elseif r.beastAt and not transition and at < r.beastAt + 30 then
        if at < r.beastAt then return end
        local step = id == 1269904 and 8 or id == 1269624 and 10.5 or 18
        if at + step <= r.beastAt + (id == 1269904 and 31 or 30) then
            gap, window = step, 2.5
        elseif r.spec.lastPoison and actor and actor == r.beastActor and r.beastConfirmed
            and edge == "success" and r.lastEdge == "success" and previous and previous > r.beastAt
            and delta >= 8.5 and delta <= 11 and at + r.spec.lastPoison <= r.beastAt + 30
            and self.pull.clockOrigin and not (self.pull.recovered or self.pull.dead or Protected(r)) then
            -- 同一形态已连放两次，剩余时间还够一个短间隔。变形即撤，绝不跨形态。
            gap, window, optional = r.spec.lastPoison, 2.5, true
        end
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
            -- 已有稳定节奏时，只认同一本体连续两次成功。容差只核对上一发，
            -- 不延长警戒，不置 paired，补出的这条过期后不能再自行外推。
            elseif id == 1269904 and r.spec.wildGrace and r.carryGap and r.liveWindow
                and edge == "success" and r.lastEdge == "success" and actor and actor == r.chainActor
                and self.pull.clockOrigin and not (self.pull.dead or self.pull.recovered or Protected(r))
                and at >= previous + r.spec.wildReady and at <= previous + (16 + r.spec.wildGrace) then
                gap, window = 12.8, 3.2
            elseif id == 1269904 and math.abs(delta - 25.6) <= 3 then gap, window = 12.8, 3.2
            elseif id == 1269624 and math.abs(delta - 42) <= 4 then gap, window = 21, 3 end
        end
    end
    -- 末段漏首发或连续漏两轮后，重新见到野性变形的同一首领明确成功，
    -- 可只接它的下一招。短间隔反例仍走原有校验，不能绕开边缘间隔去重。
    if not gap and final and actor and actor == phase.wildSource and edge == "success" and not self.pull.legacyTimeline
        and self.pull.clockOrigin and not (self.pull.dead or self.pull.recovered or Protected(r))
        and (not previous or previous < final or delta >= (id == 1269904 and 30 or 51)) then
        if id == 1269904 and at >= final + 20 then gap, window, optional = 12.8, 3.2, true
        elseif id == 1269624 and at >= final + 17 then gap, window, optional = 21, 3, true end
    end
    DetachNative(self, r)
    Trace("timeHit", r, r.due and at - r.due, r.index)
    r.backupAt, r.backupSource = nil, nil
    r.wildCycle, r.lastObservation, r.lastEdge, r.lastDue, r.rangeRow = true, at, edge, at, nil
    -- 形态结束和上一发必须能认出同一本体。光环和未署名的成功沿用最早警戒点。
    if r.spec.wildCountdown then
        r.wildClock = final and at >= final and edge == "success" and actor and actor == phase.wildSource and at or nil
    end
    if r.spec.formClose then r.beastConfirmed = actor and actor == r.beastActor end
    if r.spec.blockCast then
        if r.formDue then ClearBeastStart(r) end
        r.chainActor = actor
    end
    r.occurrence, r.previousOccurrence, r.unboundDue, r.projection = nil, nil, nil, nil
    r.canceled, r.adjusted, r.measured = nil, nil, nil
    r.index = 1
    r.carryGap = paired and gap or nil
    -- 灵魂上一波点人偏晚时，提前一点准备下一波。漏记时仍守原先的第二个时点。
    if slot then
        r.carryGap = paired and r.observedPeriod - (r.spiritOffset or 0) or nil
    elseif paired and r.spec.catchUp and delta > gap and not self.pull.recovered then
        local advance = math.min(r.spec.catchUp, (delta - gap) * .5)
        r.carryGap, gap = gap + advance, gap - advance
    end
    -- 只调已确认野性阶段的直接下一次，不改普通形态、漏轮识别及第二次外推的落点。
    if gap and final and r.spec.wildGap and not self.pull.recovered then
        if paired then r.carryGap = gap + gap - r.spec.wildGap end
        gap = r.spec.wildGap
    end
    r.liveWindow, r.due = window, gap and at + gap or nil
    r.optionalDue = optional and r.due or nil
    self.corrections = self.corrections + 1
    self:Update(math.max(at, API.Now()), false)
    return true
end

-- 推进成功到下一颗宝珠成功实测 34.925–37.276 秒。只补缺失或冲突的一颗，
-- 保留已吻合的球对估计。冲击、预计推进到期都不能续排。
-- 开场每组两颗。只用开场、实测短/长间隔或明确的推进重定位，绝不按播放次数计数。
-- 匿名完读只能补画面。组号要求本次已辨认开读，并有独立的轮次依据。
function Timeline:OrbGroup(pull, finish)
    if self.pull ~= pull or pull.legacyOrb or not pull.clockOrigin or pull.dead or pull.recovered or pull.previousPlans
        or pull.legacyTimeline then return end
    local r = self.byID[1295752] and self.byID[1295752][1]
    if not r or r.canceled or r.paused or r.deadCaster then return end
    local prev = r.lastObservation
    if r.orbKnown and (not prev or r.orbKnown > prev) then prev = r.orbKnown end
    if r.pushAt and (not prev or r.pushAt > prev) then
        if NearHit(finish, r.pushAt + 36.1, 4) then return 1 end
        return
    end
    if prev then
        local gap = finish - prev
        if gap >= 16 and gap <= 26 then return 2 end
        if gap >= 31 and gap <= 47 then return 1 end
    elseif NearHit(finish, pull.clockOrigin + r.spec.first, 4) then
        return 1
    end
end

-- 匿名成功不能写入公开施法记录，也不能直接喊组号、推进或准备。每次需要新的
-- 3.5 秒开读和成功配对，且放球时机符合本场。漏掉成功后不按固定间隔无限续排。
function Timeline:OrbPair(pull, at, portal, known)
    if self.pull ~= pull or pull.legacyOrb or pull.dead or pull.recovered or pull.previousPlans or pull.legacyTimeline
        or not pull.clockOrigin then return end
    local r, advance = self.byID[1295752][1], self.byID[1296945][1]
    if Protected(r) or r.paused or r.deadCaster or r.retiredNative then return end
    if portal then
        -- 五秒长条与接球冲突，只放弃这一格候选，不能据此宣告转阶段。
        if r.backupAt then r.backupAt = nil; self:Update(at) end
        return
    end
    local prev = r.orbPaired or r.lastObservation
    local fromPush = r.pushAt and (not prev or prev < r.pushAt)
    local delta = prev and at - prev
    local first = fromPush and NearHit(at, r.pushAt + 36.1, 4)
        or not fromPush and (not prev and NearHit(at, pull.clockOrigin + r.spec.first, 4)
            or delta and delta >= 31 and delta <= 47)
    local second = not fromPush and (delta and delta >= 16 and delta <= 26
        or not prev and NearHit(at, pull.clockOrigin + r.spec.times[2], 3))
    if not first and not second then return end
    r.orbPaired = at
    -- 公开开读且同条完整结束可辨认下次组号。仅凭时长不授予语音。
    if known then r.orbKnown = at end
    r.due, r.occurrence, r.previousOccurrence = nil, nil, nil
    if first then
        Backup(r, at, 21.4, 1.5, 2.1)
    else
        Backup(r, at, 41, 6.5, 6)
        if not Protected(advance) and not advance.paused and not advance.retiredNative
            and (not advance.due or not advance.anchor and advance.origin == pull.clockOrigin
            and advance.due == pull.clockOrigin + advance.spec.first) then
            advance.due, advance.occurrence = nil, nil
            Backup(advance, at, 5.55, 3.1, 3.25)
        end
    end
    self:Update(at)
end

local function OrbHit(self, id, at, edge)
    local rune = id == 1295651 and edge == "auraAdded"
    if edge ~= "success" and not rune then return end
    local r, advance = self.byID[1295752][1], self.byID[1296945][1]
    if id == 1297966 or id == 1297971 then
        -- 时间停止或开门已确认，末段不再沿用接球和推进的估计。
        if r.canceled then return end
        if r.native then r.stopAfter, r.canceled = true, true else Discard(self, r) end
        if advance.native then advance.stopAfter, advance.canceled = true, true else Discard(self, advance) end
        self:Update(at)
        return
    end
    if self.pull.dead or r.canceled or r.pushAt and at <= r.pushAt then return end
    if id == 1296945 then
        if Protected(advance) or advance.paused or r.pushAt and at - r.pushAt < 10
            or r.lastObservation and at <= r.lastObservation then return end
        r.pushAt = at
        First(advance, nil)
        advance.occurrence = nil
        if self.pull.clockOrigin and not self.pull.recovered and not Protected(r) and not r.paused
            and not NearHit(at + 36.1, r.due, 2) then
            r.due, r.stopAfter, r.liveWindow = at + 36.1, true, 4
            r.occurrence, r.previousOccurrence = nil, nil
            Trace("timeAnchor", r, id, 36.1)
            self.corrections = self.corrections + 1
        end
        self:Update(at)
        return
    end
    local direct, afterStorm = 2.55, 6.05
    if id == 1296873 or rune then
        -- 风暴恰在直接推进的预计点出现。即使倒数先到期，也只替换这一对宝珠的一次估计。
        if Protected(advance) or advance.anchor ~= 1295752 or advance.origin ~= r.lastObservation
            or not NearHit(at, advance.origin + direct, .6) then return end
        First(advance, at, afterStorm, id)
        advance.occurrence = nil
        local shiftedOrb = r.due and not Protected(r)
        if shiftedOrb then r.due = r.due + afterStorm end
        Trace("timeAnchor", advance, id, afterStorm)
        local ctx = YHUD.RaidContext
        if ctx and ctx.capture and ctx.Witness then
            ctx:Witness("orbStorm", advance.spec.id, rune and 2 or 1)
            if shiftedOrb then ctx:Witness("orbStorm", r.spec.id, rune and 2 or 1) end
        end
        self.corrections = self.corrections + 1
        self:Update(at)
        return
    end
    if id ~= 1295752 then return end
    if r.paused or r.native and r.due > at + 4 then return end
    local prev = r.lastObservation
    if r.orbPaired and at - r.orbPaired >= 10 then prev = r.orbPaired end
    local delta = prev and at - prev
    if delta and delta < 10 then return end
    local short = delta and delta >= 16 and delta <= 26
    local long = delta and delta >= 31 and delta <= 47
    local first = not delta and r.origin and NearHit(at, r.origin + r.spec.first, 5)
    local afterPush = r.pushAt and (not r.lastObservation or r.lastObservation < r.pushAt)
        and NearHit(at, r.pushAt + 36.1, 4)
    local gap = short and 38 or (long or first or afterPush) and 21.4
    if not gap and not delta and r.origin and at < r.origin + r.spec.first - 5 then return end
    DetachNative(self, r)
    local paired = prev and prev == r.orbPaired
    r.orbPaired, r.orbKnown, r.backupAt = nil, nil, nil
    r.unboundDue, r.lastObservation, r.lastDue, r.lastEdge = nil, at, at, edge
    r.stopAfter, r.due, r.liveWindow = true, gap and at + gap or nil, 4
    r.occurrence, r.previousOccurrence = first and 2 or nil, nil
    if not self.pull.legacyOrb and not delta and not gap and r.origin and NearHit(at, r.origin + r.spec.times[2], 3)
        and not (self.pull.previousPlans or self.pull.legacyTimeline or self.pull.recovered) then
        Backup(r, at, 41, 6.5, 6)
    end
    -- 只用连续两次明确放球确认第二颗。推进成功才播报，未见风暴时到点即停。
    if short and not paired and not Protected(advance) then
        First(advance, at, direct, id)
        advance.occurrence = nil
        Trace("timeAnchor", advance, id, direct)
    end
    Trace("timeHit", r, nil, r.index)
    self.corrections = self.corrections + 1
    self:Update(math.max(at, API.Now()), false)
end

-- 笼罩随阶段进度变化。这里仅限定匿名组合的适用范围，时间窗本身不创建计时。
local function SonyaWindow(t, previous, lead)
    if t <= 60 then return t >= 35 and not previous end
    -- 快轮次已明确认出笼罩时，相邻两轮最短实测约 52.7 秒。匿名喊话仍要求至少 55 秒。
    if lead == "yell" or lead == "public" and previous and t >= 90 then
        if t < 90 or t > 225 then return false end
        if not previous then return true end
        return t - previous >= (lead == "public" and 52.5 or 55) and previous <= 145 and (previous <= 60 or t > 145)
    end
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

-- 首波只接本体公开的原条。到期的开场表可以校正，已见弹幕或原生接管后不能重开。
local function SonyaOpening(pull, veil, shots)
    return veil.spec.confirmedOpener and not (pull.dead or veil.avatarAt or veil.openerSpent
        or veil.lastObservation or shots.sonyaAt or shots.firstBarrage or veil.paused or shots.paused
        or Protected(veil) or Protected(shots) or veil.retiredNative or shots.retiredNative)
end

-- 后续笼罩只画正在施放的剩余时间。条号中断或换人时只撤本条，原生计时优先。
function Timeline:SonyaCast(pull, row, now, cancel, explicit)
    if pull ~= self.pull or not pull.clockOrigin or pull.recovered then return end
    local veil = self.byID[1292989][1]
    if Protected(veil) or veil.paused or veil.avatarAt then
        if cancel and row.confirmedOpener and veil.pendingCast == row then veil.pendingCast = nil end
        return
    end
    if cancel then
        if veil.pendingCast ~= row then return end
        veil.pendingCast = nil
        -- 只恢复被这条笼罩临时挡住且尚未到点的一刀。成功转场会先清除 pendingCast。
        local fan = self.byID[1292396][1]
        if row.deferredFan and row.deferredFan == fan.optionalDue and row.deferredFan > now
            and now < (row.ends or row.at + 3) - .2
            and not (pull.dead or fan.due or fan.paused or Protected(fan)) then
            fan.due = row.deferredFan
        elseif not veil.due or veil.due <= now then return end
        veil.due = nil
    else
        local at = row.ends or row.at + 3
        local barrage = self.byID[1305053][1]
        local last = not barrage.openerActor and barrage.sonyaAt
        local t = at - pull.clockOrigin
        local pending = veil.pendingCast
        if pending and pending.confirmedOpener and now > pending.ends + .15 then veil.pendingCast = nil end
        if pull.dead or at <= now or veil.pendingCast
            or row.id ~= 1292989 and not SonyaWindow(t, last and last - pull.clockOrigin, row.sonyaLead) then return end
        -- 前序短读或紧随开读的喊话，还须通过本轮和原条复查。
        if row.sonyaLead and not row.id and not barrage.native and not barrage.paused
            and (t <= 60 and not barrage.firstBarrage or t > 60 and not barrage.due
                and (not barrage.lastDue or at > barrage.lastDue + 2)) then
            row.veilMatched = true
        end
        if row.sonyaLead == "yell" and not row.veilMatched then return end
        local opener = explicit and row.id == 1292989 and not row.channel and row.npc == 259912
            and row.guid and row.unit and row.token and row.bar and row.ends and row.at >= pull.clockOrigin
            and t < 72 and math.abs(at - row.at - 3) <= .15 and (not row.length or math.abs(row.length - 3) <= .15)
            and SonyaOpening(pull, veil, barrage)
        if t <= 60 then
            -- 只撤下读条期间冲突的刀扇。更晚的刀扇等笼罩成功再改，避免打断后丢失。
            local fan = self.byID[1292396][1]
            if barrage.sonyaAt or not veil.due and not opener then return end
            local conflict = fan.due and fan.due > now and fan.due <= at
            if not opener and row.sonyaLead ~= "yell" and (not conflict or row.id ~= 1292989 and row.sonyaLead ~= "strike") then return end
            if veil.due and conflict and not fan.paused then ClearForecast(fan, true) end
        elseif veil.due and not opener then return end
        local fan = self.byID[1292396][1]
        if fan.due and fan.optionalDue == fan.due and not (fan.paused or Protected(fan)) then
            row.deferredFan, fan.due = fan.due, nil
        end
        First(veil, row.at, at - row.at)
        if opener then row.confirmedOpener = true end
        veil.pendingCast, veil.liveWindow, veil.occurrence = row, 1, opener and 1 or nil
    end
    self:Update(now, false)
end

-- 每轮只从完整读条续排一次。匿名组合不记作公开施法，返回值仅用于核对本次配对成功。
function Timeline:SonyaWave(pull, at, estimate, lead, opener, matched)
    if pull ~= self.pull or pull.boss.boss ~= 3490 or not pull.clockOrigin or pull.recovered then return end
    local t = at - pull.clockOrigin
    local veil, barrage = self.byID[1292989][1], self.byID[1305053][1]
    if Protected(barrage) or barrage.paused or veil.native or veil.unboundDue or veil.paused or veil.avatarAt then return end
    -- 旧窗口之外只补这一组三发。它不证明阶段，不提前推刀扇，也不改变下轮的匿名窗口。
    local outside = t < 35 or t > 60 and t < 72
    local last = not barrage.openerActor and barrage.sonyaAt
    if opener then
        if not outside or estimate or not opener.confirmedOpener or not SonyaOpening(pull, veil, barrage)
            or veil.pendingCast ~= opener and (veil.pendingCast or not opener.stopped)
            or math.abs(at - opener.ends) > .15
            or math.abs(at - opener.at - 3) > .15 then return end
    elseif outside or barrage.sonyaAt and at - barrage.sonyaAt < 24 then return
    elseif t <= 60 then
        if barrage.sonyaAt or veil.canceled or barrage.firstBarrage then return end
    elseif barrage.due and at < barrage.due or barrage.lastDue and at <= barrage.lastDue + 2 then return end
    local inWindow = not opener and SonyaWindow(t, last and last - pull.clockOrigin, not estimate and "public" or lead)
    if estimate then
        -- 漏掉一轮时仍要求有本轮新证据。区分雕像的三秒读条和同轮弹幕。
        if pull.dead or not inWindow then return end
    end
    First(barrage, at, 7.3, not estimate and 1292989 or nil)
    -- 同条复查且成功的匿名笼罩也能校正阶段。仅有预计、喊话或普通收条均不算。
    local kick, avatar = self.byID[1292753][1], self.byID[1292836][1]
    local confirmed = inWindow and not pull.dead and (not estimate or matched and not pull.legacySonya)
    veil.phaseAt = confirmed and at or nil
    if not (kick.paused or Protected(kick)) then
        First(kick, confirmed and at or nil, kick.spec.afterVeil)
        kick.inPhase, kick.lastInPhase, kick.kicked = 0, nil, nil
    end
    if confirmed and (not barrage.sonyaAt and t <= 60 or avatar.veilCount and at - barrage.sonyaAt <= 90) then
        avatar.veilCount = (avatar.veilCount or 0) + 1
    else
        avatar.veilCount = nil
    end
    if not (avatar.paused or Protected(avatar)) then First(avatar, avatar.veilCount == 3 and at or nil) end
    local beam = self.byID[1308908] and self.byID[1308908][1]
    if beam and not pull.legacySonya and not (beam.paused or Protected(beam)) then
        beam.finalRaven = avatar.veilCount == 3
        First(beam, veil.phaseAt, beam.finalRaven and beam.spec.finalTimes[1] or nil)
    end
    barrage.openerActor = opener and opener.guid
    barrage.sonyaRounds = inWindow and (barrage.sonyaRounds or 0) + 1 or 0
    barrage.sonyaAt, barrage.liveWindow = at, 1.5
    if pull.field and not pull.legacyField then YHUD.RaidField.Barrage(pull, veil.phaseAt) end
    if opener then barrage.occurrence = 1 elseif t > 60 then barrage.occurrence = nil end
    veil.due, veil.pendingCast = nil, nil
    if not estimate then
        veil.lastObservation = at
        if opener or t > 60 then Trace("timeAnchor", barrage, 1292989, 7.3) end
    end
    local fan = self.byID[1292396][1]
    -- 笼罩本身只预告首刀。第二刀需要这轮新的完成依据。
    if fan.optionalDue and not (fan.paused or Protected(fan)) then ClearForecast(fan) end
    local afterOpening = not estimate or lead == "yell" or t >= 49 or t >= fan.spec.times[2] and lead == "strike"
    if not Protected(fan) and not fan.paused and afterOpening and inWindow then
        First(fan, at, 43.5)
        fan.liveWindow, fan.stopAfter, fan.occurrence = 2, true, nil
    end
    self:Update(at, false)
    return true
end

-- 同一来源的首刀、打击之后出现新的不明读条。只撤销可能的第二刀，
-- 不据此认定笼罩，也不动原生条。随后有闪现依据仍能单独补回。
function Timeline:SonyaConflict(pull, first, now)
    if not pull or self.pull ~= pull or not first or pull.dead or pull.recovered or not self.byID[1292396] then return end
    local fan = self.byID[1292396][1]
    if not fan.due or fan.optionalDue ~= fan.due or fan.lastDue ~= first
        or now - first < 20 or fan.paused or Protected(fan) then return end
    fan.due = nil
    self:Update(now, false)
end

-- 前两轮的闪现可以校正第二刀，也能在漏掉首刀时单独补回这一刀。
-- 匿名组合还要等紧跟的短条开读，仍从瞬发时刻算一秒。
function Timeline:SonyaBlink(pull, at, now)
    if not pull or pull ~= self.pull or pull.boss.boss ~= 3490 or pull.dead or pull.recovered
        or not pull.clockOrigin or at + 1 <= now then return end
    local fan, veil, shots = self.byID[1292396][1], self.byID[1292989][1], self.byID[1305053][1]
    if fan.due and fan.due ~= fan.optionalDue or fan.paused or Protected(fan) or veil.pendingCast or veil.avatarAt
        or not shots.sonyaAt or fan.origin ~= shots.sonyaAt or not fan.stopAfter
        or shots.sonyaRounds ~= 1 and shots.sonyaRounds ~= 2
        or not NearHit(at, shots.sonyaAt + 73.5, 1.5) then return end
    First(fan, at, 1)
    fan.liveWindow, fan.stopAfter, fan.occurrence = .2, true, nil
    self:Update(now, false)
end

-- 化身之后不再有笼罩。只有对上末段首口刀扇或刚接续的一格，才再推一格。
-- 匿名短条还须命中同来源打击组合。提前收条、空等到期和漏轮都不接。
function Timeline:SonyaFan(pull, at, anonymous, strike)
    if not pull or pull ~= self.pull or pull.boss.boss ~= 3490 or pull.dead or pull.recovered or not pull.clockOrigin then return end
    local fan, veil, shots = self.byID[1292396][1], self.byID[1292989][1], self.byID[1305053][1]
    if Protected(fan) or fan.paused or fan.followDone then return end
    local anchor = veil.avatarAt
    -- 前两轮只从本轮首刀的完整短读续一次。匿名短读已经过同来源打击组合核对。
    -- 保留原笼罩起点供闪现复查。候选到期、别名重复成功都不能滚到第三刀。
    if not anchor and fan.spec.nextFan and not strike and not veil.pendingCast and shots.sonyaAt
        and (shots.sonyaRounds == 1 or shots.sonyaRounds == 2) and shots.sonyaAt <= pull.clockOrigin + 145
        and fan.origin == shots.sonyaAt and fan.stopAfter and not (veil.paused or Protected(veil)) then
        if fan.optionalDue then
            if fan.due == fan.optionalDue and NearHit(at, fan.due, 2) then
                ClearForecast(fan)
                self:Update(at, false)
            end
        elseif NearHit(at, shots.sonyaAt + 43.5, anonymous and 1.5 or 2.5)
            and NearHit(at, fan.due or fan.lastDue, 2.5) then
            fan.due, fan.lastDue = at + fan.spec.nextFan, at
            fan.optionalDue, fan.occurrence, fan.liveWindow = fan.due, nil, 1
            self:Update(at, false)
        end
        return
    end
    -- 首次笼罩之前仍用开场表，打击只校准已有预计。
    if not anchor and fan.spec.openingPair and fan.due and not veil.pendingCast and not pull.dead then
        if not strike and not anonymous and not shots.sonyaAt and fan.origin == pull.clockOrigin
            and NearHit(at, pull.clockOrigin + fan.spec.first, fan.spec.firstWindow)
            and (fan.index == 1 or fan.index == 2 and fan.lastDue == pull.clockOrigin + fan.spec.first) then
            if fan.index == 1 then Advance(self, fan, at) end
            fan.lastDue = at
            fan.due = at + fan.spec.openingPair
            self:Update(at, false)
            return
        elseif strike and not anonymous and shots.sonyaAt and fan.origin == shots.sonyaAt
            and NearHit(at, shots.sonyaAt + 39, 1.5) and NearHit(fan.due, shots.sonyaAt + 43.5, .001) then
            fan.due = shots.sonyaAt + fan.spec.afterStrike
            self:Update(at, false)
            return
        end
    end
    if not anchor and shots.sonyaRounds ~= 3 then return end
    if strike then
        -- 再下一次间隔可拉长到近 38 秒。确认前一刀之后，还得在末段看见准时的打击。
        local gap = fan.secondFan and at - fan.secondFan
        if not gap or gap < 25.5 or gap > 28.5 or fan.due then return end
        First(fan, fan.secondFan, 30.6)
        fan.followDone = true
    else
        if fan.secondFan then return end
        local expected = fan.followAt or (anchor and anchor + 16 or shots.sonyaAt + 43.5)
        if not NearHit(at, expected, anonymous and 1.5 or 2) then return end
        if fan.due and not NearHit(at, fan.due, 2) then return end
        if fan.followAt then
            fan.secondFan = at
            if fan.due then ClearForecast(fan); self:Update(at, false) end
            return
        end
        First(fan, at, 30.6)
        fan.followAt = fan.due
    end
    fan.liveWindow, fan.stopAfter, fan.occurrence = 2, true, nil
    self:Update(at, false)
end

-- 两条同源短读都完成后，只续当前预计附近的一脚。到期后仍可用上一格核对迟到的组合。
function Timeline:SonyaPair(pull, start, now)
    if self.pull ~= pull or pull.dead or pull.recovered or pull.legacySonya or not pull.clockOrigin then return end
    local kick, veil = self.byID[1292753][1], self.byID[1292989][1]
    local due = kick.due or kick.lastDue
    if not due or not NearHit(start, due, 1.8) or kick.paused or Protected(kick) or kick.canceled
        or veil.pendingCast or veil.paused
        or kick.kicked and start <= kick.kicked + 2 then return end
    local phase = self.byID[1305053][1].sonyaAt
    if phase and (phase ~= veil.phaseAt or start <= phase) then return end
    local final = veil.avatarAt or self.byID[1292836][1].veilCount == 3
    kick.kicked, kick.inPhase = start, (kick.inPhase or 0) + 1
    First(kick, (final or kick.inPhase < 3) and start or nil, phase and 21.2 or 15.75)
    kick.lastInPhase = not final and kick.inPhase == 2
    self:Update(now, false)
end

function Timeline:SonyaWeakness(pull, now)
    if self.pull ~= pull or pull.dead or pull.recovered or pull.legacySonya or not self.byID[1292832] then return end
    local weak, veil = self.byID[1292832][1], self.byID[1292989][1]
    if not veil.avatarAt or weak.origin or Protected(weak) or weak.paused then return end
    First(weak, now)
    self:Update(now, false)
end

-- 只校正已经由笼罩建立的本组三连。到点和成功可能同帧，不能把同一发消费两次。
-- 复仇化身由本体施放，结束笼罩循环。八场随后的首个刀扇成功相隔 15.488–16.712 秒。
function Timeline:SonyaSuccess(pull, id, at, actor)
    if self.pull ~= pull or pull.boss.boss ~= 3490 or pull.recovered or not pull.clockOrigin
        or at < pull.clockOrigin then return end
    local veil, shots = self.byID[1292989][1], self.byID[1305053][1]
    if id == 1292753 then
        local kick = self.byID[id][1]
        if not actor or pull.dead or kick.paused or Protected(kick) or veil.pendingCast
            or shots.sonyaAt and at <= shots.sonyaAt or kick.kicked and at <= kick.kicked + 2 then return end
        kick.kicked, kick.inPhase = at, (kick.inPhase or 0) + 1
        local final = veil.avatarAt or self.byID[1292836][1].veilCount == 3
        local delay = shots.sonyaAt and kick.spec.laterKick or kick.spec.afterKick
        First(kick, (final or kick.inPhase < 3) and at or nil, delay)
        kick.lastInPhase = not final and kick.inPhase == 2
        self:Update(at, false)
        return
    end
    if veil.avatarAt then return end
    if id == 1295565 then
        if shots.sonyaAt and at <= shots.sonyaAt then return end
        local avatar = self.byID[1292836][1]
        if not (avatar.paused or Protected(avatar)) then First(avatar, nil) end
        veil.avatarAt, veil.pendingCast = at, nil
        if pull.field then YHUD.RaidField.Barrage(pull, nil) end
        ClearForecast(veil)
        ClearForecast(shots)
        local fan = self.byID[1292396][1]
        if not Protected(fan) and not fan.paused and not NearHit(at + 16, fan.due, 2) then
            First(fan, at, 16)
            fan.liveWindow, fan.stopAfter, fan.occurrence = 2, true, nil
            Trace("timeAnchor", fan, id, 16)
            self.corrections = self.corrections + 1
        end
    elseif id == 1305053 and shots.sonyaAt and shots.due and not shots.paused and not Protected(shots) then
        if shots.openerActor and (pull.dead or actor ~= shots.openerActor) then return end
        if shots.lastObservation and at <= shots.lastObservation + 2 then return end
        if NearHit(at, shots.due, 1.15) then
            Advance(self, shots, at)
        elseif NearHit(at, shots.lastDue, 1.15) then
            shots.due, shots.lastDue = shots.due + at - shots.lastDue, at
        else return end
        shots.lastObservation, shots.lastEdge = at, "success"
        Trace("timeHit", shots, nil, shots.index - 1)
        self.corrections = self.corrections + 1
    else return end
    self:Update(at, false)
end

-- 已进入色带后才插招，只顺延仍显示的本轮。上一轮必须明确成功。
local function ResumeSlash(slash, tail, pull, id, at, lock)
    local anchor = tail.confirmedTail and slash.verifiedSlash or slash.lastEdge == "success" and slash.lastObservation
    if at >= tail.closesAt or lock <= at or pull.recovered or not pull.clockOrigin
        or slash.paused or Protected(slash) or not anchor
        or not tail.occurrence or not tail.estimated
        or slash.blockFrom and slash.blockFrom.occurrence == tail.occurrence then return end
    -- 到色带左端时唤醒任务可能已经推进了一格。只退这一格，保留已经发过的提醒。
    if not slash.due and slash.lastDue == tail.at and slash.previousOccurrence == tail.occurrence then
        RestorePrevious(slash)
        slash.lastDue, slash.due = anchor, tail.at
    end
    if slash.due == tail.at and slash.lastDue == anchor and slash.occurrence == tail.occurrence then
        slash.due = lock + slash.spec.duration
        slash.blockFrom, slash.blockID, slash.blockDue = tail, id, slash.due
    end
end

-- 时间轴按命中（雨为起引导）计时。长读条会推迟其它技能，但不覆盖原生条和实测条。
-- 匿名读条只修正下一次估计，不写入真实命中或触发个人提示。
function Timeline:Umbrinoth(id, at, edge, ends, matched, actor)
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
            if r == slash then r.verifiedSlash = matched and hit or nil end
            r.estimateAt = hit
            r.rangeRow = nil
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
            if r == slash and changed then r.verifiedSlash = nil end
            local last = marks.lastObservation
            if changed and edge == "success" and r.lastObservation == at and marks.spec.afterRain
                and pull.clockOrigin and not pull.recovered and marks.origin == pull.clockOrigin
                and last and marks.lastDue == last and marks.due and not (marks.paused or Protected(marks)) then
                local due
                if r == marks and marks.due - last < 43 and marks.due - last > marks.spec.shortGap then
                    due = last + marks.spec.shortGap
                elseif r == rain and marks.index % 3 == 0 and marks.due - last >= 43
                    and at - last >= 34 and at - last <= 42 and marks.due >= at + 2 and marks.due <= at + 12 then
                    due = at + marks.spec.afterRain
                end
                if due then marks.markPlan, marks.markShift, marks.due = marks.due, due, due end
            end
        end
        -- 17 秒只代表挥砍冷却。上一条有本体或同条完读证据才加调度余量。
        -- 只在原始间隔上加一次，插招仍按实际占用覆盖，不能叠加。
        if r == slash and changed and r.spec.slashDelay and (edge == "success" and actor or edge == "estimate" and matched)
            and not pull.recovered and pull.clockOrigin and r.lastDue == hit and not Protected(r)
            and NearHit(r.due or 0, hit + r.observedPeriod, .001) then
            r.due = r.due + r.spec.slashDelay
        end
    elseif edge == "start" then
        local items = pull.casts and pull.casts[id]
        local item = items and items[1]
        if item and (item == pull.items.portal or item == pull.items.cave) then
            lock = ends or at + item.duration
        end
    end
    if changed and r == slash and slash.blockFrom then
        slash.blockFrom, slash.blockID, slash.blockDue = nil, nil, nil
    end
    if lock then
        local tail = slash.rangeRow
        local hold = slash.spec.resumeBlocked and r == rain and edge == "start" and tail and at >= tail.at
        if r ~= slash and tail and at >= tail.at and lock + slash.spec.duration >= tail.closesAt then
            -- 雨的短读还可能被打断，等看到引导再顺延。
            if slash.spec.resumeBlocked and (r == rain and edge == "success" and rain.lastObservation == at
                or not r and edge == "start" and lock - at <= pull.casts[id][1].duration + .3) then
                ResumeSlash(slash, tail, pull, id, at, lock)
            end
            if not hold then slash.rangeRow, changed = nil, true end
        end
        for i = 1, #self.records do
            local other = self.records[i]
            -- 印记可以在开门读条中落下，不能跟着其他读条推迟。
            if other ~= r and other ~= marks and other.spec.id and other.due and other.due >= at and not Protected(other)
                and not (other == slash and hold)
                and not (other == slash and slash.blockID == id and slash.due == slash.blockDue)
                and not other.paused and other.due < lock + other.spec.duration then
                if other == slash and slash.blockFrom and slash.due == slash.blockDue then
                    slash.blockID, slash.blockDue = id, lock + slash.spec.duration
                end
                other.due = lock + other.spec.duration
                changed = true
            end
        end
    end
    if changed then self:Update(at) end
end

-- 同一次腐烂的公开终点挡住下一口时才挪条。到期后不追回，也不从移除事件倒推。
local function DelayRotBreath(self, rot, at, ends, actor)
    local pull, list = self.pull, self.byID[1258572]
    local x = list and list[1]
    if not x or not x.spec.rotEnd or not actor or actor ~= x.breathSource
        or pull.dead or pull.recovered or not pull.clockOrigin or x.origin ~= pull.clockOrigin
        or rot.lastObservation ~= at or Protected(rot) or rot.paused or Protected(x) or x.paused
        or x.projection or x.rotTo or not x.due or not x.lastObservation or x.lastEdge ~= "success"
        or x.lastDue ~= x.lastObservation then return end
    local elapsed = at - x.lastObservation
    if elapsed >= 9 and elapsed <= 18.5 and ends - at >= 7.5 and ends - at <= 8.15
        and x.due - at >= 2 and ends - x.due > .2 then
        x.rotFrom, x.rotTo, x.due = x.due, ends, ends
    end
end

-- 同条正常结束才能采用腐烂后的分段样本。仅提供静音范围，不确认任何感染、吐息或目标。
function Timeline:RotFinished(pull, started, now)
    if self.pull ~= pull or pull.boss.boss ~= 3344 or pull.legacy81 or pull.legacy77 or pull.legacyField
        or not pull.clockOrigin or pull.recovered or pull.dead or math.abs(now - started - 8) > .2 then return end
    local rot, f = self.byID[1258974][1], self.byID[1258747][1]
    if not rot.spec.rotClock or not rot.due or rot.lastObservation ~= started or rot.rotFinished == started
        or rot.paused or Protected(rot) then return end
    rot.rotFinished = started
    if f.spec.fungusGap and f.anchor == 1258974 and f.origin == started and f.due
        and not (f.paused or Protected(f)) then f.rotPlan = started end
end

-- 只靠同一条匿名引导校准的感染预计，中断时不能继续留条。实名重排和已接上的下一轮不受影响。
function Timeline:CancelFieldRot(pull, started, now)
    if self.pull ~= pull or pull.boss.boss ~= 3344 then return end
    local f = self.byID[1258747][1]
    if f.spec.fungusGap and f.anchor == 1258974 and f.origin == started and f.due and not f.fungusSource
        and not (Protected(f) or f.paused) then
        First(f, nil)
        YHUD.RaidField.Count("fieldRotLost")
        self:Update(now, false)
    end
end

-- 新中招只能佐证本波，按原有间隔接一次预计，不补施放成功，也不改变腐烂和吐息。
function Timeline:PeerInfection(pull, at)
    if self.pull ~= pull or pull.boss.boss ~= 3344 or pull.dead or pull.recovered or not pull.clockOrigin
        or pull.legacy77 or pull.legacyField then return end
    local f, rot = self.byID[1258747][1], self.byID[1258974][1]
    if not f.spec.fungusGap or Protected(f) or f.paused or Protected(rot) or rot.paused or not rot.due
        or f.fungusAt and at-f.fungusAt < 5 or f.origin and at < f.origin then return end
    local gap = f.spec.fungusGap
    if rot.lastObservation and at - rot.lastObservation > 15 then gap = gap - 1 end
    local opens = rot.due - (rot.index == 1 and rot.spec.firstEarly or rot.spec.repeatEarly)
    if at + gap + 1.5 >= opens or rot.lastObservation and at-rot.lastObservation < 7.5 then return end
    First(f, at, gap)
    f.fungusAt, f.occurrence = at, nil
    YHUD.RaidField.Count("fieldDiseasePlan")
    self:Update(at, false)
end

function Timeline:RotReleased(pull, actor, started, at, ends)
    if not actor or not started or not pull or self.pull ~= pull or pull.boss.boss ~= 3344 then return end
    local x, rot = self.byID[1258572][1], self.byID[1258974][1]
    -- 提前结束只撤同一波腐烂带来的感染预计，不能撤掉已经由感染实发接上的下一轮。
    local fungus = self.byID[1258747][1]
    local cancel = fungus.spec.fungusGap and fungus.anchor == 1258974 and fungus.origin and fungus.due
        and fungus.fungusSource == actor and math.abs(fungus.origin - started) <= .2
        and at >= started and at < (ends or started + 8) - .2 and not (Protected(fungus) or fungus.paused)
    if cancel then First(fungus, nil) end
    if x.rotResume and x.due == x.rotResume and rot.rotActor == actor and rot.lastObservation
        and math.abs(started - rot.lastObservation) <= .2 and ends and math.abs(ends + .5 - x.rotResume) < .2
        and at >= started and at < ends - .2 and not (Protected(x) or x.paused) then
        x.due, x.rotResume, x.rangeRow = nil, nil, nil
        cancel = true
    elseif x.spec.rotEnd and x.rotTo and x.due == x.rotTo and actor == x.breathSource
        and rot.lastObservation and at >= started and at < x.rotTo - .2
        and not (Protected(x) or x.paused) then
        -- 增益和引导可能先后送达。另一条路径必须同时对得上本次起止时间。
        if ends and math.abs(ends - x.rotTo) <= .2 and math.abs(started - rot.lastObservation) <= .2 then
            x.due, x.rotFrom, x.rotTo = x.rotFrom, nil, nil
            cancel = true
        end
    end
    if cancel then
        rot.rotActor = nil
        self:Update(at, false)
    end
end

function Timeline:Observe(id, at, edge, ends, actor)
    if not self.pull or self.pull.clockOrigin and at < self.pull.clockOrigin then return end
    if id == 1258747 and self.pull.boss.boss == 3344 then
        local r = self.byID[id][1]
        if r.spec.fungusGap then
            if edge ~= "success" or not actor or not self.pull.clockOrigin or self.pull.dead or self.pull.recovered
                or Protected(r) or r.paused or r.origin and at < r.origin
                or r.fungusAt and at - r.fungusAt < 5 then return end
            -- 实发只续一轮。丢了下次成功就等新依据，不从预计自循环。
            local rot = self.byID[1258974][1]
            local opens = rot.due and rot.due - (rot.index == 1 and rot.spec.firstEarly or rot.spec.repeatEarly)
            local gap = r.spec.fungusGap
            if rot.lastObservation and at - rot.lastObservation > 15 then gap = gap - 1 end
            -- 同一本体的腐烂和上次感染都已核准时，沿用首轮的安全余量。仍须在下次腐烂
            -- 最早开始前留出时间。漏一发、换来源或腐烂提前都不能从预计点继续续排。
            local first = rot.index == 1 and not rot.lastObservation
            local confirmed = r.spec.fungusMargin and rot.rotActor == actor and r.fungusSource == actor
                and rot.lastObservation and r.fungusAt and r.fungusAt > rot.lastObservation
                and at - r.fungusAt <= r.spec.fungusGap + 4 and not (rot.paused or Protected(rot))
            local safe = opens and at + gap + (first and 2 or confirmed and r.spec.fungusMargin or 4) < opens
            First(r, safe and at or nil, gap)
            r.fungusAt, r.fungusSource, r.occurrence = at, safe and actor or nil, nil
            if not safe then self:Update(at, false); return end
            Trace("timeAnchor", r, id, gap)
            self:Update(at, false)
            return
        end
    end
    if self.pull.boss.boss == 3488 then return self:Umbrinoth(id, at, edge, ends, nil, actor) end
    if self.pull.boss.boss == 3349 then
        if id == 1269150 then
            if edge == "start" then self:Phase(self.pull, "wild_start", id, at, nil, ends)
            elseif edge == "success" then self:Phase(self.pull, "wild_end", id, at, actor) end
            return
        end
        return WildHit(self, id, at, edge, actor)
    end
    if self.pull.boss.boss == 3487 then return OrbHit(self, id, at, edge) end
    if self.pull.boss.boss == 3485 then
        if id ~= 1292375 or edge ~= "success" or not actor or self.pull.dead or self.pull.recovered then return end
        local r = self.byID[id] and self.byID[id][1]
        if not r or not r.spec.confirmedGap or not r.origin or not r.due or Protected(r) or r.paused
            or r.attractionActor and r.attractionActor ~= actor or r.lastObservation and at - r.lastObservation < 20
            or math.abs(r.due - at) > 5 and not (r.lastDue and math.abs(r.lastDue - at) <= 5) then return end
        if ObserveHit(self, r, at, edge, at, false, true) then
            r.attractionActor = actor
            self:Update(at)
        end
        return
    end
    if self.pull.boss.boss == 3490 then
        local origin = self.pull.clockOrigin
        if not origin or self.pull.recovered or id ~= 1292989 and id ~= 1305053 then return end
        local veil, barrage = self.byID[1292989][1], self.byID[1305053][1]
        if veil.spec.confirmedOpener and (id == 1305053 or edge == "success") then veil.openerSpent = true end
        if edge ~= "success" then return end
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
        OpeningTotems(self, at, 1)
        return
    end
    local targets, anchors = self.byID[id], self.byAnchor[id]
    local cancels = self.byCancel[id]
    if not (targets or anchors or cancels) then return end
    if self.bounded then
        if targets then ObserveBounded(self, targets[1], anchors, at, edge, actor) end
        return
    end
    local deep = self.deep
    local gazeChannel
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
        elseif id == TOTEMS and edge == "success" and NearHit(at, deep.earlyBatch, 4) then
            -- 同波稍后收到普通召唤的明确成功，撤回较长的复苏估算。
            local r = deep[TOTEMS]
            if r.lastDue == deep.earlyBatch and r.due and not Protected(r) then
                r.due = r.lastDue + r.period
            end
            deep.earlyBatch = nil
        elseif id == RESURGENCE and edge == "success" then
            if NearHit(at, deep.resurgence, 4) then return end
            -- 复苏取代本轮普通召唤。实测同波只合并四秒，纯预计到期仍允许按波次误差校正。
            local r = deep[TOTEMS]
            local observed = r.lastDue == r.lastObservation or r.lastDue == r.estimateAt or r.lastDue == r.nativeHit
            if not Protected(r) and not r.paused and not NearHit(at, r.lastDue, observed and 4 or r.spec.waveTolerance) then
                if not r.due or at > r.due + r.spec.waveTolerance then
                    r.occurrence = nil
                else
                    CountOccurrence(r)
                end
            end
            deep.resurgence, deep.earlyBatch = at, nil
        elseif id == 1308194 and edge == "success" then
            -- 同刻以结茧为准。迟到的旧结茧不能撤掉已重开的凝视，预估读完时间不作证据。
            local gaze = deep[GAZE]
            if deep.cocoon and at <= deep.cocoon + 2
                or gaze.lastEdge == "success" and at < gaze.lastObservation
                or gaze.chaseSource and gaze.estimateAt and at < gaze.estimateAt then return end
            deep.cocoon = at
        elseif id == GAZE then
            local gaze = deep[GAZE]
            if deep.cocoon and at <= deep.cocoon
                or gaze.lastEdge == "success" and at < gaze.lastObservation then return end
            if edge == "channel" then
                gazeChannel = true
                edge = "success" -- the preceding cast ended at channel start
            end
        end
    end
    if self.pull.boss.boss == 1084 then
        local airborne = self.pull.deep and self.pull.deep.flying
        if id == 18435 and airborne or id == 1298428 and airborne == false then return end
        if id == 1298428 and edge == "start" and targets[1].lastObservation then
            -- 同波第二名守卫也会开读，不能提前把首轮间隔切成后续间隔。
            if at - targets[1].lastObservation <= targets[1].spec.tolerance then return end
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
        -- 苏醒也撤掉仅有开读、缺少实测终点的末轮估计。实测终点和原生计时优先。
        local breath = self.byID[BREATH][1]
        local old = breath.wakeSample
        -- 苏醒可能比同帧的梦末成功先派发。只保留该条核验资格，不继承旧倒数。
        local bar = self.pull.sample
        local ending = old and bar and bar.id == BREATH and bar.phase == breath.origin
            and math.abs(bar.at + bar.span - at) <= .12
            and (old.withdrawn == bar.at or bar.slot == (breath.due or breath.lastDue))
        local estimatedEnd = breath.adjusted and not (breath.native or breath.measured or breath.unboundDue or breath.canceled)
            and breath.lastEdge == "start" and breath.due and LastDreamBreath(breath, breath.due)
        if breath.due and (estimatedEnd or not Protected(breath)) and breath.due <= at + targets[1].item.duration then
            First(breath, nil)
            changed = true
        end
        if not breath.due and not Protected(breath) and not self.pull.recovered and self.pull.clockOrigin
            and not NearHit(at, targets[1].lastObservation, targets[1].item.duration)
            and not (old and (old.closed or old.actual)) then
            -- 旧读条可能刚到期。不能让它和出梦后的首口凑成两次实测。
            if breath.lastObservation or breath.lastDue then First(breath, nil) end
            breath.origin = ending and bar.phase or at
            WakeSample(self, breath, at, true)
            local s = breath.wakeSample
            if ending then s.withdrawn = bar.at end
            if old and old.early and at - old.early >= 3.2 and at - old.early <= 5.2 then
                s.early = old.early
            end
            changed = true
        end
    end
    if id == 1315307 and edge == "success" and targets and MistPreview(self, targets[1], at, true) then changed = true end
    if (id == 1306438 or id == 1271848) and edge == "success" and targets then
        local r = targets[1]
        if r.backupAt or r.backupSource then r.backupAt, r.backupSource, changed = nil, nil, true end
    end
    local longShriek = id == 1269546 and edge == "start" and targets and targets[1].spec.roundPreview
        and targets[1].lastObservation and at - targets[1].lastObservation > targets[1].observedPeriod + targets[1].spec.window
    if id == 1269872 and edge == "start" and targets and targets[1].spec.tetherReturn then
        local r = targets[1]
        if not (self.pull.dead or self.pull.recovered or r.paused or Protected(r)) and self.pull.clockOrigin
            and (not r.hauntAt or at - r.hauntAt > 2) then
            r.hauntAt, r.hauntSource = at, actor
            if r.backupAt then r.backupAt, changed = nil, true end
            -- 到期后仍在警戒范围内的同一条，遇到真实开读立即收起。
            if r.anchor == 1270498 and r.rangeRow then r.rangeRow, changed = nil, true end
        end
    elseif id == 1269546 and edge == "start" and actor and self.pull.boss.boss == 3346 then
        -- 束缚结束时先读尖啸，本轮鬼影仍在原警戒范围内。只调整尚未走完的数字。
        local r = self.byID[1269872][1]
        if r.tetherActor == actor and r.anchor == 1270498 and r.due and at < r.due
            and at >= r.origin + 29.8 and not (r.hauntShift or r.lastObservation or r.paused
            or self.pull.dead or self.pull.recovered or Protected(r)) then
            r.hauntShift, changed = r.origin + 35.5, true
        end
    elseif id == 1272794 and edge == "success" and actor and self.pull.boss.boss == 3340 then
        local r = self.byID[1272973][1]
        if r.spec.ruinOpening and not (r.origin or r.due or r.lastObservation or Protected(r) or r.paused
            or self.pull.dead or self.pull.recovered) and self.pull.clockOrigin then
            First(r, at, r.spec.ruinOpening, id)
            changed = true
        end
    end
    if id == 1271848 and edge == "success" or id == 1269872 and edge == "start" and actor then
        local group = self.byID[id == 1271848 and id or 1269546]
        local r = group and group[1]
        if r and r.spec.roundPreview and not (self.pull.dead or self.pull.recovered or r.paused or Protected(r))
            and (not r.previewStart or at - r.previewStart > 2)
            and (not r.lastObservation or at - r.lastObservation > 2) then
            r.previewStart, changed = at, true
        end
    elseif id == 1269546 and edge == "start" and targets and targets[1].previewStart
        and at >= targets[1].previewStart then
        longShriek = longShriek or at >= targets[1].previewStart + targets[1].spec.roundPreview.low
            and at <= targets[1].previewStart + targets[1].spec.roundPreview.high
        targets[1].previewStart, changed = nil, true
    end
    if id == 1271351 and targets and targets[1].backupAt and (edge == "success" or edge == "auraAdded") then
        targets[1].backupAt, changed = nil, true
    end
    if id == 1271632 and edge == "success" and PrepareMark(self, id, at) then changed = true end
    if cancels and (edge == "success" or cascade or edge == "start" and id == 1271352) then
        for _, r in ipairs(cancels) do
            if not r.canceled and (not r.origin or at >= r.origin) then
                -- Cocoon breaks the regular cycle. Wait for gaze itself to
                -- restart it and never discard a live public deadline.
                if r.spec.id == GAZE or id == 1272794 then ClearForecast(r, id == 1272794) else Discard(self, r) end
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
            local match = (r.spec.anchorEdge or "success") == edge
            if r.spec.fungusGap then
                match = (match or edge == "auraAdded" and actor) and self.pull.clockOrigin
                    and not (self.pull.dead or self.pull.recovered or r.paused or Protected(r))
            end
            if match and Reanchor(self, r, id, at) then
                if r.spec.fungusGap then r.fungusSource = actor end
                if id == RESURGENCE and not r.native and not r.adjusted then
                    local ctx = YHUD.RaidContext
                    if ctx and ctx.capture and ctx.Witness then ctx:Witness("totemRevival", r.spec.id) end
                end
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
            -- 没有终点的开读不能接管现有原生吐息，否则随后打断会连原生条一起收掉。
            if id == BREATH and r.native and edge == "start" and not hasEnd then match = false end
            if match and not sameRot and (not live or hasEnd and not r.native) then
                -- Only completion deadlines use the public end time. Start-based
                -- sequences must remain aligned to the observed starting edge.
                local hit = success and at or hasEnd and (live or r.spec.offset) and ends or at + (r.spec.offset or 0)
                if r.spec.earlyLead and edge == "start" then
                    r.warnedStart = NearHit(hit, r.warnedDue, r.spec.tolerance or 2) and at or nil
                end
                if ObserveHit(self, r, at, edge, hit, hasEnd) then
                    if id == 1258974 and not self.pull.legacy82 then
                        local x = self.byID[1258572][1]
                        if x.index == 5 and not x.lastObservation and x.rangeRow and x.rangeRow.at == x.lastDue
                            and not (x.paused or Protected(x)) then x.rangeRow = nil end
                    end
                    if id == 1272758 then
                        r.shotActor, r.shotPair, r.blockedUntil = actor, nil, nil
                    elseif id == 1272771 and actor and not self.pull.previousPlans then
                        local shot = self.byID[1272758][1]
                        if shot.shotActor == actor and not (shot.paused or Protected(shot)
                            or self.pull.dead or self.pull.recovered) then
                            if shot.returnWindow and shot.origin and at - shot.origin >= 8
                                and at - shot.origin <= 11.5 and not shot.lastObservation
                                and not (hasEnd and math.abs(ends - at - 4) > .2) then
                                -- 也有先充能再弹射的回场。只替换尚未被实发接管的首轮预计。
                                First(shot, at, 4.5, id)
                                shot.returnWindow, shot.projection, shot.occurrence = true, "clock", nil
                            elseif shot.due and shot.due >= at and shot.due < at + 4 then
                                shot.blockedUntil = at + 4
                            end
                        end
                    end
                    if longShriek and r.lastDue == at and not Protected(r) then
                        -- 鬼影后已出招，或同阶段实测已超出短周期上界。等新信号，不盲推下一格。
                        r.due = nil
                    elseif id == 18435 and edge == "start" then
                        ConfirmFlame(r, actor)
                    elseif r.spec.rotEnd and edge == "success" then
                        r.breathSource, r.rotResume = actor or nil, nil
                    elseif id == 1258974 and actor then
                        if r.spec.rotClock then
                            r.rotActor = (not hasEnd or ends - at >= 7.5 and ends - at <= 8.15) and actor or nil
                            local x = self.byID[1258572][1]
                            local age = x.lastObservation and at - x.lastObservation
                            -- 旧一口已错过、尚未再出招时，只在同一只古树真正进入腐烂后补这一次。
                            if r.rotActor and age and age >= 20 and age <= 25 and x.breathSource == actor
                                and x.lastEdge == "success" and self.pull.clockOrigin and not (self.pull.dead
                                or self.pull.recovered or Protected(x) or x.paused or x.projection or x.rotTo
                                or Protected(r) or r.paused) then
                                x.due, x.rangeRow, x.occurrence = (hasEnd and ends or at + 8) + .5, nil, nil
                                x.rotResume = x.due
                                Trace("timeAnchor", x, id, x.due - at)
                            end
                        end
                        if hasEnd then DelayRotBreath(self, r, at, ends, actor) end
                    end
                    if gazeChannel and r.due and not r.native and not r.adjusted then
                        local ctx = YHUD.RaidContext
                        if ctx and ctx.capture and ctx.Witness then ctx:Witness("gazeClock", r.spec.id) end
                    end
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
function Timeline:ChaseLost(pull, source)
    local r = self.deep and self.deep[GAZE]
    if source and pull == self.pull and r and r.chaseSource == source and not Protected(r) then
        ClearForecast(r)
        self:Update(API.Now(), false)
    end
end

-- 失步后的首条只接受新的、已交叉核实的施法。不得把旧排期补作一次成功。
local function RejoinSpider(pull, s, r, id, at, actor)
    if not actor or not r or not pull.clockOrigin or pull.recovered or Protected(r)
        or r.paused or r.deadCaster or r.due or r.nativeHit and at <= r.nativeHit + 4
        or r.estimateAt and at <= r.estimateAt + 4 or r.lastObservation and at <= r.lastObservation + 4 then return end
    if id == GAZE then
        if r.origin or not s.cocoon or actor.cocoonAt ~= s.cocoon
            or at - s.cocoon < .65 or at - s.cocoon > 3 then return end
        First(r, at, r.period)
        r.index, r.lastDue = 2, at
    elseif id == PIERCE then
        if not r.origin or not r.lastDue or at < r.lastDue + r.observedPeriod - r.spec.window then return end
        r.lastDue, r.silentPierce = at, at + r.observedPeriod
    else return end
    r.occurrence, r.previousOccurrence = nil, nil
    return at, "rejoin"
end

function Timeline:DeepEvidence(pull, id, startedAt, at, kind, previousPierce, pairedAttune, actor)
    local s = self.deep
    if not s or pull ~= self.pull or pull.dead then return false end
    if API.Public then kind = API.Public(kind) end
    id, at = API.Number(id), API.Number(at)
    if not id or not at or not (at >= (pull.clockOrigin or 0) and at < math.huge) then return false end
    local rejoined, shifted
    if kind == "death" then
        if not SpiderDeath(self, id) then return false end
    else
        local wave = (kind == "wave" or kind == "batch") and id == TOTEMS
        if kind == "measured" then
            startedAt = API.Number(startedAt)
            if id == CHAIN then
                if not startedAt or math.abs(at - startedAt - 3) > .17 then return false end
                if OpeningTotems(self, at) then return true, CHAIN end
                -- 同一敌对首领的同条三秒施法完整成功，只够给下一发闪电链排一条。
                -- 重复成功、只有收条或其他单位不会挪动召唤图腾。
                local chain = s[CHAIN]
                if not actor or not pull.clockOrigin or pull.recovered or not chain or Protected(chain)
                    or chain.paused or startedAt < pull.clockOrigin + 12
                    or chain.lastObservation and startedAt <= chain.lastObservation + 9
                    or chain.estimateAt and startedAt <= chain.estimateAt + 9 then return false end
                local gap = chain.estimateAt and startedAt - chain.estimateAt
                First(chain, startedAt, chain.observedPeriod)
                -- 两次都是本体同条三秒完读，且相邻间隔处于已有警戒范围，才允许再漏一格。
                if gap and gap >= 12 and gap <= 16 then chain.backupSource = startedAt end
                chain.projection, chain.estimateAt, chain.occurrence = "clock", startedAt, nil
                self:Update(math.max(at, API.Now()), false)
                return true, CHAIN
            end
            id = MeasuredSpell(s, id, startedAt, at)
        elseif not wave and not (kind == "gaze" and id == GAZE) then
            return false
        end
        local r = s[id]
        if id == GAZE and r and r.chaseSource and actor ~= r.chaseSource then return false end
        -- Only a corroborated batch widens the ordinary repeat window.
        -- Keep the tighter opener and the post-refill anchor separate.
        local tolerance = r and r.index > 1 and not r.native and r.spec.window or 2
        -- 开读和点名仍限原窗。上一条匿名穿刺的预计刚过期时，允许同蛛两秒完读校准下一格。
        if id == PIERCE and r and not r.due and not pull.recovered and previousPierce and r.observedPeriod
            and previousPierce == r.estimateAt and NearHit(previousPierce + r.observedPeriod, r.lastDue, .001)
            and at > r.lastDue + tolerance then
            tolerance = r.spec.tolerance
        end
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
        if not due and actor then due, slot = RejoinSpider(pull, s, r, id, at, actor) end
        if not due or wave and s.resurgence and at < s.resurgence + r.spec.anchorDelay - 4
            and not (r.lastObservation and r.lastObservation > s.resurgence) then return false end
        local pairedPierce = id == PIERCE and actor and previousPierce and previousPierce == r.estimateAt
            and slot ~= "rejoin" and at - previousPierce >= 13 and at - previousPierce <= 18
        r.estimateAt = at
        if slot ~= "rejoin" then Trace("timeEstimate", r, at - due, r.index - (slot == "expired" and 1 or 0)) end
        if slot == "native" then return true end
        r.rangeRow = nil
        if slot == "current" then
            if r.sentVisual and r.alert then YHUD.RaidContext:Hide(r.alert) end
            Advance(self, r, at)
        elseif slot == "expired" then
            if r.due then r.due = r.due + at - due end
            r.lastDue = at
        end
        r.confirmedIndex = nil
        if refill and slot == "current" then
            s.earlyBatch = at
            r.due = at + r.spec.anchorDelay
        elseif id == PIERCE then
            r.due = at + r.observedPeriod
            r.backupSource = pairedPierce and at or nil
            r.pierceBand = actor and at or nil
            shifted = CalibrateBlight(self, startedAt, at, actor) and actor ~= nil
            local ctx = YHUD.RaidContext
            if ctx and ctx.capture and ctx.Witness then ctx:Witness("pierceWindow", r.spec.id) end
        elseif id == GAZE then
            if slot == "rejoin" or r.chaseSource then
                -- 一格走完即停。每一次续排仍要看到同一小蛛新的引导。
                r.chaseSource, r.stopAfter, r.due = actor, true, at + r.period
            end
            local ctx = YHUD.RaidContext
            if ctx and ctx.capture and ctx.Witness and r.due then ctx:Witness("gazeClock", r.spec.id, 2) end
        elseif id == PULSE or id == BREAKER then
            ShortCast(s, id, at, true, pairedAttune)
            local ctx = YHUD.RaidContext
            if ctx and ctx.capture and ctx.Witness and id == PULSE then ctx:Witness("pulseWindow", r.spec.id) end
        elseif id == ATTUNE or id == SPRAY then
            local firstPair = id == ATTUNE and pairedAttune and pairedAttune == s.previousAt and pull.clockOrigin
                and NearHit(at, pull.clockOrigin + r.spec.first, 2)
            SwitchHalf(self, id, at, true)
            if id == ATTUNE then
                -- 两次脉冲和调谐都由同一单位完整施放。只授权首拳提前量，不推断换阶段。
                local b = s[BREAKER]
                if firstPair and b.origin == at and b.index == 1 then b.preparedDue = b.due end
                local spray = s[SPRAY]
                if not Protected(spray) and NearHit(spray.due, at + spray.period - r.spec.anchorDelay, 2) then
                    spray.preparedDue = spray.due
                end
            end
        end
        self.corrections = self.corrections + 1
        rejoined = slot == "rejoin"
    end
    self:Update(math.max(at, API.Now()), false)
    return true, id, rejoined, shifted
end

-- 未知姓名板先读完，另一块板稍后才重新出现。只接原窗内已经读完的这一格。
-- 不补先前的显示或校正毒波。距离下一轮开读不足两秒时放弃。
function Timeline:PairPierce(pull, bar, now)
    local p = self.deep and self.deep[PIERCE]
    if not p or pull ~= self.pull or pull.dead or pull.recovered or not pull.clockOrigin
        or p.deadCaster or p.due or p.lastObservation and p.lastObservation >= bar.at
        or now < bar.done or now + p.spec.duration + 2 >= bar.done + p.observedPeriod - p.spec.repeatEarly
        or not DeepWindow(p, bar.done, false, p.spec.window) then return false end
    p.lastDue, p.estimateAt, p.pierceBand = bar.done, bar.done, bar.done
    p.due, p.silentPierce = bar.done + p.observedPeriod, bar.done + p.observedPeriod
    p.rangeRow, p.confirmedIndex = nil, nil
    self.corrections = self.corrections + 1
    self:Update(now, false)
    return true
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

-- 强化的三秒匿名完读只能修正紧接的一格，保留开战起点、轮次和狂暴截止。
function Timeline:WellPower(pull, start, now)
    local group = self.pull == pull and self.byID[1311134]
    local r = group and group[1]
    if not r or pull.dead or pull.recovered or not pull.clockOrigin or r.origin ~= pull.clockOrigin
        or Protected(r) or r.paused or r.markPlan or r.alert or r.projection or not r.due or r.due <= now
        or not r.observedPeriod or not start or math.abs(now - start - 3) > .12
        or r.lastObservation and start <= r.lastObservation + 2 then return end
    local due = start + r.observedPeriod
    if math.abs(due - r.due) > 1.5 or due == r.due or due >= r.origin + r.spec.stopAt then return end
    r.markPlan, r.markShift, r.due = r.due, due, due
    Evidence(1311134, 2, due - now)
    self:Update(now, false)
    return true
end

-- 每组都要丢目标并同条完读。插入同源长条的慢起手可再接一格，不据此认定雪崩。
function Timeline:LegionWindow(pull, started, now, lost)
    if self.pull ~= pull or pull.boss.boss ~= 3339 or pull.legacy81 then return end
    local r = self.byID[1291080][1]
    if lost then
        pull.throwWaveEnd = nil
        -- 首投中断或原姓名板换绑后，不能再用这个起点凑出两次投掷。保留公开校时。
        if not started and not r.backupAt or started and r.throwAt ~= started
            or r.lastObservation or r.paused or Protected(r) then return end
        local projected = r.projection == "clock" and r.due and r.due == r.throwDue
        if r.due and not projected then return end
        r.throwAt, r.throwSecond, r.throwDue, r.throwWindow = nil, nil, nil, nil
        if not r.backupAt and not projected then return end
        if projected then r.due, r.projection, r.liveWindow = nil, nil, nil end
        r.backupAt = nil
    else
        local wave = pull.throwWaveEnd
        pull.throwWaveEnd = nil
        if pull.dead or pull.recovered or not pull.clockOrigin or r.due or r.throwAt ~= started
            or r.paused or Protected(r) or r.lastObservation or r.backupAt then return end
        if r.throwSecond then
            if pull.legacy82 or not wave then return end
            -- 等六秒连投合并窗口结束，第三组只画一次，不能再推下一组。
            Backup(r, started, 16.5, 2, 2, started + 6)
        else
            if started - pull.clockOrigin < 34 or started - pull.clockOrigin > 67 then return end
            Backup(r, started, 20.5, 5, 5)
        end
    end
    self:Update(now, false)
end

-- 同条耗时和施法者等证据只支持下一条参考。保留真实记录与原生接管的优先级。
function Timeline:HintNext(pull, id, start, now, interval, confirmed, actor)
    local group = self.pull == pull and self.byID[id]
    local r = group and group[1]
    if not r or not r.observedPeriod or r.alert or pull.dead or pull.recovered or not start or start > now
        or Protected(r) or r.paused or r.origin and start < r.origin
        or r.lastObservation and start <= r.lastObservation + (r.spec.tolerance or 2) then return end
    local due, window
    if id == 1291080 or id == 1272758 or id == 1272771 then
        due, window = CastForecast(pull, r, start)
        -- 只有一次匿名巨石时，下一组可能跳过。仍记下起点供第二组核对，
        -- 不从一次候选开读推出 17.5 秒后的倒数。明确开读仍按原规则校时。
        if id == 1291080 and not (confirmed or r.throwSecond) then return end
        if not due then
            -- 本组已经开始，先前的估计可能还差几帧才会到点。立即撤掉，不能再续一轮。
            if id == 1291080 and r.backupAt then
                r.backupAt = nil
                self:Update(now, false)
            elseif r.due then
                r.due, r.projection, r.liveWindow = nil, nil, nil
                self:Update(now, false)
            end
            return
        end
    else
        due = start + (interval or r.observedPeriod)
    end
    if r.projection and NearHit(due, r.due, .4) then return end
    local previous, source = r.cycleFrom, r.shotActor
    if Project(self, id, now, due) then
        if id == 1293569 or id == 1272771 then Cycle(r, start, previous) end
        if id == 1293569 and confirmed and not pull.previousPlans then r.floodActor = actor end
        if id == 1272758 and actor then
            r.cycleFrom, r.shotActor = start, actor
            r.shotPair = previous and previous >= pull.clockOrigin + 50 and actor == source
                and NearHit(start, previous + r.spec.resumedPeriod, 2.5)
        elseif id == 1272771 and actor and not pull.previousPlans then
            -- 连续两次同源弹射后，已读完的四秒充能占住了第三次的预计点。
            -- 等到第三次完读仍缺测才显示一格参考，不补施法、不改轮次、不接语音。
            local shot = self.byID[1272758][1]
            if shot.shotPair and actor == shot.shotActor and not (shot.due or shot.paused or Protected(shot))
                and shot.lastDue == shot.cycleFrom + shot.spec.resumedPeriod
                and start <= shot.lastDue and now >= shot.lastDue and now <= shot.lastDue + 2.5 then
                Backup(shot, now, shot.spec.resumedPeriod, 2.5, 2.5, now + 2.2)
                shot.shotPair = nil
            end
        end
        r.liveWindow = window
        r.occurrence = nil
        self:Update(now, false)
    end
end

-- 暮歌首轮弹射与充能可互换顺序。只用已读完的前招补空格，既不认领施法，也不改轮次。
function Timeline:ChargeWindow(pull, start, now, previous, split)
    if self.pull ~= pull or pull.boss.boss ~= 3340 or pull.dead or pull.recovered or not pull.clockOrigin
        or pull.legacy82 or pull.previousPlans or pull.legacyTimeline or pull.shotActor then return end
    local r = self.byID[1272771][1]
    if r.due or r.backupAt or r.rangeRow or r.paused or Protected(r) or r.retiredNative then return end
    local age = start - pull.clockOrigin
    if split then
        -- 换号两段合计四秒，后半段又独立越过两秒。只给开场第二发，止于最早转场前。
        if age < 10.4 or age >= 20 or pull.shotBlessingAt or r.cycleFrom or r.lastObservation
            or r.lastDue ~= pull.clockOrigin + r.spec.first then return end
        Backup(r, start, 17, 2.5, 2.5)
    else
        local opening = age >= 10.4 and age <= 12.2 and not (previous or pull.shotBlessingAt)
            and r.lastDue == pull.clockOrigin + r.spec.first and not (r.cycleFrom or r.lastObservation)
        local resumed = age >= 50 and previous and previous < pull.clockOrigin + 40 and start - previous >= 35
            and not (r.returnWindow or r.origin and r.origin >= pull.clockOrigin + 40
                or r.lastObservation and r.lastObservation >= pull.clockOrigin + 40)
        if not (opening or resumed) then return end
        Backup(r, start, 4, 2, 2.2)
    end
    self:Update(now, false)
end

-- 开场弹射已在等待时，同源四秒充能可能占住余下的窗口。仅保留这一格到读完，
-- 不改轮次或数字，不把充能成功当弹射。提前停条撤回延长部分。
function Timeline:HoldBounce(pull, cast, now, canceled, previous)
    if self.pull ~= pull or pull.boss.boss ~= 3340 or pull.dead or pull.recovered or not pull.clockOrigin
        or pull.shotBlessingAt or pull.previousPlans or pull.legacyTimeline or pull.legacy81 then return end
    local shot = self.byID[1272758][1]
    local row = shot.rangeRow
    if not row or shot.due or shot.paused or Protected(shot) or row.at ~= shot.lastDue then return end
    if canceled then
        if cast.heldBounce ~= row then return end
        row.closesAt, cast.heldBounce = cast.oldClose, nil
    else
        local finish = math.min(cast.at + 4.15, pull.clockOrigin + 40)
        if not NearHit(row.at, previous + shot.spec.observedPeriod, .01)
            or cast.at < row.at or cast.at >= row.closesAt or finish <= row.closesAt or finish <= now then return end
        cast.heldBounce, cast.oldClose, row.closesAt = row, row.closesAt, finish
    end
    self:Update(now, false)
end

-- 首领恢复普通射击后只给两条短预估，不把回场当成技能开读。
function Timeline:ResumeShots(pull, now, actor)
    if self.pull ~= pull or pull.boss.boss ~= 3340 or not actor or pull.dead or pull.recovered
        or not pull.clockOrigin or pull.previousPlans or not pull.shotBlessingAt or now < pull.shotBlessingAt + 20 then return end
    local changed
    for _, r in ipairs(self.records) do
        if r.spec.resumedPeriod and not (r.origin or r.due or r.lastObservation or r.paused or Protected(r)) then
            if Project(self, r.spec.id, now, now + (r.spec.id == 1272758 and 9 or 11.5)) then
                r.returnWindow, r.occurrence, r.shotActor, changed = true, nil, actor, true
            end
        end
    end
    if changed then self:Update(now, false) end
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
    local firstShadow = shadow and not s[id] and not self.pull.recovered and self.pull.clockOrigin
        and NearHit(now, self.pull.clockOrigin + r.spec.first, 3)
    s[id] = now
    if ObserveHit(self, r, now, "auraAdded", now, false, true) then
        -- 仅首轮本人新获晦暗印记，沿用同轮两招相对瀑流的时间差。不开第二格、不接管真实条。
        if firstShadow then
            local fire = self.byID[1270651][1]
            local due = now + (fire.spec.anchorDelay - r.spec.anchorDelay)
            if fire.index == 1 and not NearHit(due, fire.due, .2)
                and not (fire.anchor or fire.lastObservation or Protected(fire) or fire.paused) then
                Project(self, 1270651, now, due)
            end
        end
        Evidence(id, 5)
        local ctx = YHUD.RaidContext
        if ctx and ctx.capture and ctx.Witness and not self.pull.recovered and r.due and r.due > now then
            ctx:Witness("markGain", r.spec.id)
        end
        self:Update(now)
    end
end

-- 重新附身或穿透哀嚎只关闭本轮语音。回场条和喷吐计时仍由原有阶段事件收回。
function Timeline:CancelReturnPreparation(pull, now)
    local r = self.pull == pull and self.linked and self.linked.returning
    if not r or not r.due or not r.origin or now < r.origin or r.prepareSource == r.origin then return end
    r.prepareSource, r.prepareRetry, r.prepareTries = r.origin, nil, nil
    if r.prepareLead then self:Update(now) end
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
    if event == "pairedSpit" and not self.pull.legacy81 then
        -- 没有回场通知时，只认本次绑定新取得的三秒、两秒完读组合。
        -- 不解除离场，不接治疗预警，也不覆盖已排好的下一口或原生计时。
        local pull, r = self.pull, self.byID[1263726][1]
        local pace = pull.tidePace
        if not (s.away or s.leftAt or pull.recovered or pull.legacyTimeline or r.due or r.paused
            or Protected(r) or r.lastObservation or r.retiredNative or r.projection or r.backupAt or r.spitCheck)
            and pace and pace.actor == actor and pace.source == actor and pace.spit and pace.at == pace.spit
            and (pace.verified or pace.reseen == pace.spit) and now - pace.spit >= 5 and now - pace.spit <= 8 then
            Backup(r, pace.spit, r.observedPeriod, r.spec.repeatEarly, r.spec.repeatLate)
            r.backupSource = actor
            self:Update(now, false)
        end
        return
    end
    if event == "away" then
        if not actor or s.away and not s.returned then return end
        self.pull.tideAt, self.pull.tideActor, self.pull.tidePace, self.pull.tideSeen = nil, nil, nil, nil
        self.pull.tideUnit, self.pull.secondScream, s.spitActor = nil, nil, nil
        if s.gapActor ~= actor then s.gap, s.gapActor = nil, nil end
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
            local pull, r = self.pull, self.byID[1263726][1]
            if not (pull.previousPlans or pull.dead or pull.recovered or r.paused or Protected(r)
                or r.due or r.lastObservation) and pull.clockOrigin and s.leftAt ~= s.interruptedAway and now - s.leftAt >= 20
                and now - s.leftAt <= 45 and Project(self, 1263726, now, now + 4) then
                r.returnWindow, r.occurrence = true, nil
                self:Update(now, false)
            end
            Evidence(1263086, 1, now - s.leftAt)
        end
        return
    end
    if event == "returnSpit" then
        -- 明确回场后的第一条已复查并正常完读。只沿用本轮间隔，不确认技能身份。
        local r = self.byID[1263086][1]
        if actor and actor == s.away and s.returned and s.returnCast and not self.pull.recovered
            and Near(s.returnCast, s.returned, 8) and math.abs(now - s.returnCast - 3) <= .12
            and not (r.due or r.paused or r.unboundDue or r.lastObservation)
            and Project(self, 1263086, now, s.returnCast + (s.gap or 6)) then
            self:Update(now, false)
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
            local ctx = YHUD.RaidContext
            if ctx and ctx.capture and ctx.Witness then ctx:Witness("spray", 1263086, 2) end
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
    if s.away and (actor ~= s.away or now <= s.leftAt or s.returned and now < s.returned) then
        Evidence(1263086, 4)
        return
    end
    if id == 1263726 then
        s.spitUntil, s.spitActor = now + 3, actor
    elseif id == 1263086 and s.spitUntil and actor and actor == s.spitActor and not s.away then
        local gap = now + 2 - (s.spitUntil - 3)
        if gap >= 5 and gap <= 8 then s.gap, s.gapActor = gap, actor end
        s.spitUntil = nil
    end
    if not s.away then
        local r = self.byID[1263086][1]
        if id == 1263086 and r.canceled then First(r, now, r.spec.duration) end
        return
    end
    s.away = nil
    self:Returned(self.pull, now)
    local r = self.byID[1263086][1]
    if id == 1263086 then
        First(r, now, r.spec.duration)
    elseif id == 1263726 and (s.returned and Near(now, s.returned, 8) or not s.returned and actor ~= "boss1") then
        -- First hull: spit starts near 8, scream completes near 14.
        -- Reuse this spacing once, only after the same actor returns.
        local delay = s.gap or 6
        if Project(self, 1263086, now, now + delay, true) then
            local ctx = YHUD.RaidContext
            if ctx and ctx.capture and ctx.Witness and s.returned then ctx:Witness("spray", r.spec.id) end
            self:Update(now, true)
        end
    else
        Evidence(1263086, 4)
    end
end

local function EclipseCancel(self, s, now)
    if not s.flow then return end
    local paired = s.flowActor and s.flowActor == s.barrierActor and Near(s.flow, s.barrier, 10)
        and not s.dark and not s.cascade
    local changed
    for _, r in ipairs(self.byAnchor[1288388]) do
        if not (r.anchor or r.lastObservation or Protected(r) or r.paused) then
            if r.shadow and r.index == 1 and r.preparedDue then
                if r.sentVisual then YHUD.RaidContext:Hide(r.alert) end
                r.preparedDue, r.prepareNext = nil, nil
                changed = true
            end
            -- 同源壁垒后瀑流被中断，不能继续消费开场暗相表。后续实测仍可接回。
            if paired and r.origin == self.pull.clockOrigin and r.index == 1 and r.due then
                r.due = nil
                changed = true
            end
        end
    end
    s.flow, s.flowActor = nil, nil
    if changed then self:Update(now, false) end
end

local function Eclipse(self, s, event, id, now, actor)
    if event == "gain" then return MarkClock(self, s, id, now) end
    if event == "moonReturn" and id == 1293989 then
        local pull = self.pull
        if pull.legacy82 or pull.recovered or not pull.clockOrigin or s.flow or s.moonReturn then return end
        -- 从奇点完读算到各自第一次生效。每格只显示一次，不复用开场的驱散和星落准备。
        s.moonReturn = now
        for _, spell in ipairs({1270650,1271351,1286114}) do
            local r = self.byID[spell][1]
            if not (r.due or r.paused or r.retiredNative or r.backupAt) then
                local delay = spell == 1270650 and 10.4 or spell == 1271351 and 14.1 or 21.1
                Project(self, spell, now, now + delay)
            end
        end
        self:Update(now, false)
    elseif event == "success" and id == 1271632 then
        s.barrier, s.barrierActor = now, actor
    elseif event == "success" and id == 1288388 then
        s.cascade, s.dark = now, now
    elseif event == "channel" and id == 1288388 then
        if s.flow and Near(now, s.flow, 1) then return end
        if s.flow then EclipseCancel(self, s, now) end
        s.flow, s.flowActor = now, actor
        Evidence(id, 1)
    elseif event == "stop" and id == 1288388 then
        local at = s.flow
        if not at then return end
        if Near(now, s.cascade, 20) then
            s.flow, s.flowActor = nil, nil
            return
        end
        if not actor or actor ~= s.flowActor or actor ~= s.barrierActor or not Near(at, s.barrier, 10)
            or now - at < 7 or now - at > 14 then
            EclipseCancel(self, s, now)
            Evidence(id, 4)
            return
        end
        s.flow, s.flowActor, s.dark = nil, nil, now
        local changed
        for _, r in ipairs(self.byAnchor[id]) do
            local due = at + r.spec.anchorDelay
            -- 瀑流自然结束与已有互证一致时，保留原准备及已发标记，不降回单轮静默预计。
            local prepared = r.shadow and r.preparedDue and r.preparedDue == r.due and NearHit(due, r.due, 1.5)
            if not prepared and not r.anchor and not r.lastObservation and not r.paused
                and not Protected(r) and Project(self, r.spec.id, now, due) then
                local ctx = YHUD.RaidContext
                if ctx and ctx.capture and ctx.Witness then ctx:Witness("cascadeEnd", r.spec.id) end
                changed = true
            end
        end
        if changed then self:Update(now) end
    elseif event == "cancel" and id == 1288388 then
        EclipseCancel(self, s, now)
        Evidence(id, 3)
    end
end

-- 只认同一首领同一条的两秒完读。喊话后约 15.5 秒符合首轮旋风，
-- 后续在预计晶化后 11～14 秒再次吻合才开放下一轮准备。绝不补喊已过的爆发。
local function CrystalCast(self, s, now, actor)
    local r = self.byID[CRYSTAL][1]
    if self.pull.recovered or s.crystal or r.lastObservation or r.anchor or Protected(r) then return end
    if r.crystalClock then
        if not r.lastDue or r.index <= r.crystalClock + 1
            or now - r.lastDue < 11 or now - r.lastDue > 14 then return end
        if s.crystalActor then
            if not r.due or actor ~= s.crystalActor then return end
            r.preparedDue = r.due
        else
            -- 临时目标通过同条成功与首领特征检查，但无法跨轮认作同一首领。
            -- 每次只补下一格，缺一轮即停。不给准备提示，也不确认易伤。
            if r.due then return end
            r.due, r.projection = r.lastDue + r.spec.period, "clock"
            Evidence(CRYSTAL, 2, r.due - now)
        end
        r.crystalClock = r.index - 1
    else
        local start = s.yell
        if not start or s.crystalEstimate or now - start < 14 or now - start > 17 then return end
        First(r, start, r.spec.times[2])
        r.index, r.lastDue, r.crystalClock = 2, start + r.spec.first, 1
        -- 首声定位后，第二声与原条成功互证时沿用两格上限。临时来源始终不授权准备音。
        if not actor and (self.pull.legacy82 or s.crystalLead ~= now) then r.projection = "clock" end
        r.occurrence = 1
        CountOccurrence(r)
        -- 机制层用喊话或稳定身份决定是否继续核验。保留原喊话，不把临时目标当身份。
        s.crystalEstimate, s.crystalActor, s.yell = true, actor, not actor and start or nil
        Evidence(CRYSTAL, 2, r.due - now)
    end
    self:Update(now, false)
end

local function Crystal(self, s, event, id, now, actor)
    -- 相隔超过十秒的另一声只保留时间。先让首个候选走完确认窗，再给后一声一次校准机会。
    if s.nextYell and s.yell and not s.crystalEstimate and not s.crystal and now > s.yell + 17 then
        s.yell, s.nextYell = s.nextYell, nil
    end
    if event == "crystalCast" then return CrystalCast(self, s, now, actor) end
    if event == "slotRemoved" and id == 1288548 then
        -- 同槽的可读移除能给一次静默预估。直到真实施法或增益出现才允许推算后续轮次。
        local r = self.byID[1293889][1]
        if not s.crystal and not r.anchor and not r.lastObservation
            and Project(self, 1293889, now, now + r.spec.times[1], true) then
            if r.occurrence then r.occurrence = 1 end
            s.crystalEstimate, s.yell, s.thornsActor = true, nil, actor
            self:Update(now)
        end
    elseif event == "yell" then
        local r = self.byID[CRYSTAL][1]
        if not self.pull.clockOrigin or now - self.pull.clockOrigin <= 10 or self.pull.recovered
            or s.crystal or s.crystalEstimate or r.anchor or r.lastObservation or Protected(r) then return end
        if Near(now, s.nextYell or s.yell, 10) then return end
        Evidence(CRYSTAL, 1)
        if s.yell and now <= s.yell + 17 then
            s.nextYell = now
            return
        end
        s.yell = now
        if not s.yellShown and not r.due and Project(self, CRYSTAL, now, now + r.spec.first) then
            s.yellShown = true
            self:Update(now, false)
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
        if event == "bossAura" and actor and s.yell and s.yell == r.origin and not s.thornsActor
            and not (r.anchor or r.paused or Protected(r) or self.pull.recovered) then
            if not s.crystalGainActor and math.abs(now - s.yell - r.spec.first) <= 1 then s.crystalGainActor = actor end
            if s.crystalGainActor == actor then s.crystalGain = now end
        end
        s.crystal = true
    elseif s.yell and not s.crystal and not s.crystalEstimate and (id == 1289916 or id == 1286043) then
        local r = self.byID[1293889][1]
        if not Near(now, s.yell, 35) then s.yell = nil; Evidence(1293889, 6); return end
        local start = s.yell
        s.yell = nil
        if r.anchor or r.lastObservation then return end
        local index = now >= start + r.spec.times[1] and 2 or 1
        if Project(self, 1293889, now, start + r.spec.times[index]) then
            -- 保留刚过期的首轮供迟到的实测校正，第二轮以后使用正常周期。
            r.occurrence = 1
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

-- 只取本次换火格。新冰、暂停和原生接管均不能用旧格补排。
local function FireSlot(self, now)
    local anchor = self.byID[1294270][1]
    if self.pull.legacy81 or anchor.paused or Protected(anchor) then return end
    local due = anchor.due
    if not due or due > now + 4 then due = anchor.lastDue end
    local phase = self.pull.phaseEvidence
    if not due or now < due - 4 or now > due + 15
        or self.multi.changed and self.multi.changed > due + 1
        or phase and phase.weapon == 1294274 and (not phase.changed or phase.changed > due - 40) then return end
    return due
end

-- 漏武装时只准核验本轮首发的半秒前招加同源引导。时钟本身不触发提醒。
function Timeline:MultiLead(pull, now)
    local m = self.pull == pull and self.multi
    if not m or pull.dead or pull.recovered or not pull.clockOrigin or m.fireAt and now - m.fireAt <= 45 then return end
    local due = FireSlot(self, now)
    return due and NearHit(now, due + multiSpec.first, 2)
end

-- 同一本体在第二阵风的三秒条后又读完一秒冰箭，才借换火格准备第一发。
-- 不改武器身份、风的排期或现场动作。首发缺失时不自动续排。
function Timeline:PrepareMulti(pull, windAt, now)
    local m = self.pull == pull and self.multi
    if not m or pull.dead or pull.recovered or not pull.clockOrigin or pull.legacyField then return end
    local due = FireSlot(self, now)
    if not due or now > due + 1 or windAt < due - 6 or windAt > due - 1.5
        or m.fireAt and m.fireAt > due - 45 or m.changed and m.changed > windAt then return end
    m.fireAt, m.origin, m.shotAt, m.pendingFire = due, due, nil, now
    m.due, m.prepareRetry, m.prepareTries = due + multiSpec.first, nil, nil
    if m.prepareLead then self:Update(now, false) end
end

-- 每个火焰阶段只排两发。换冰立刻撤，换火以本次武装成功校时，漏掉首发不按旧表推第二发。
local function MultiShot(self, r, event, id, now, actor)
    local pull = self.pull
    if not actor or not pull.clockOrigin or pull.dead or pull.recovered or now < pull.clockOrigin
        or r.changed and now < r.changed or event ~= "success" and event ~= "channel" then return end
    if id == 1288961 then
        -- 引导与成功常同帧出现，两个单位也可能分别上报。同一阶段只认一次首发。
        if not r.fireAt or not pull.legacy81 and now - r.fireAt > 45 then
            local due = FireSlot(self, now)
            if not due or not NearHit(now, due + multiSpec.first, 2) then return end
            r.fireAt, r.shotAt = due, nil
        end
        if now < r.fireAt or r.shotAt and (not pull.legacy81 and not r.due or now - r.shotAt < 10) then return end
        local first = not r.shotAt and now - r.fireAt < 24
        r.shotAt, r.origin = now, now
        r.due = first and now + multiSpec.secondGap or nil
    elseif id == 1294270 and event == "success" then
        if r.fireAt and now - r.fireAt < 45 and not r.pendingFire then return end
        if r.pendingFire and r.prepareSource == r.fireAt then r.prepareSource = now end
        r.changed, r.fireAt, r.shotAt, r.origin = now, now, nil, now
        r.due = now + multiSpec.first
    elseif id == 1294274 and event == "success" or id == 1288850 or id == WIND then
        if id == 1288850 and r.pendingFire == now then return end
        r.changed = now
        if not r.fireAt then return end
        r.fireAt, r.due = nil, nil
    else return end
    r.pendingFire, r.prepareRetry, r.prepareTries = nil, nil, nil
    if r.prepareLead then self:Update(now, false) end
end

function Timeline:FieldMulti(pull, now)
    if self.pull == pull and self.multi then MultiShot(self, self.multi, "channel", 1288961, now, true) end
end

local function Weapons(self, s, event, id, now, actor)
    if self.multi then MultiShot(self, self.multi, event, id, now, actor) end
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
    if event == "success" and id == 1289145 and actor == s.member and s.form == 1289137 and not s.inferredBear then
        local r = self.byID[1289145][1]
        local delay = now - s.formAt
        if r.spec.learnDelay and not self.pull.recovered and not (Protected(r) or r.paused)
            and NearHit(delay, r.spec.anchorDelay, r.spec.learnDelay) then
            s.roarMember, s.roarDelay = actor, delay
        end
    end
    if event == "success" and (id == 1289136 or id == 1289137) then
        if actor ~= s.roarMember then s.roarMember, s.roarDelay = nil, nil end
        s.member, s.form, s.formAt, s.inferredBear = actor, id, now, nil
        return
    end
    if event ~= "model" and event ~= "formAura" or s.member and s.member ~= actor then return end
    local r = self.byID[1289145][1]
    if id == 1289136 then
        if s.form == id or s.formAt and now <= s.formAt then return end
        local bear = self.byID[1289137][1]
        local wasBear = s.form == 1289137
        local elapsed = wasBear and not s.inferredBear and now - s.formAt
        s.member, s.form, s.formAt = actor, id, now
        -- 猫形态内不留上一轮怒吼。只有见过同一成员的上一轮熊形态且时序吻合，
        -- 才借新猫光环排一次变熊。首见的旧光环和单独的模型变化没有起点。
        local changed = (wasBear or r.due and r.due <= now + bear.spec.anchorDelay) and Retire(self, 1289145)
        if elapsed and math.abs(elapsed - (bear.spec.period - bear.spec.anchorDelay)) <= 2 and not self.pull.recovered
            and not (Protected(bear) or bear.paused)
            and Project(self, 1289137, now, now + bear.spec.anchorDelay) then changed = true end
        if changed then self:Update(now, false) end
        return
    end
    if event == "formAura" then
        if id ~= 1289137 or s.form == id or s.formAt and now <= s.formAt then return end
    else
        if Near(now, s.modelAt, 1) then return end
        if s.form == 1289137 and Near(now, s.formAt, 45) then return end
        local fromCat = s.form == 1289136 and now - s.formAt >= 27 and now - s.formAt <= 33
        if id ~= 1289137 and (id or not fromCat) then return end
        if Near(now, s.formAt, 20) or r.native or r.anchor == 1289137 and r.index == 1 and r.due then return end
        s.modelAt = now
    end
    local changed
    if id == 1289137 and s.form == 1289136 then
        local bear = self.byID[1289137][1]
        if bear.projection == "clock" and bear.origin == s.formAt and not (Protected(bear) or bear.paused) then
            bear.due, bear.projection = nil, nil
            changed = true
        end
    end
    s.member, s.form, s.formAt, s.inferredBear = actor, 1289137, now, id == nil
    if Project(self, 1289145, now, now + r.spec.anchorDelay, true) then
        local ctx = YHUD.RaidContext
        if ctx and ctx.capture and ctx.Witness and id == 1289137 then
            ctx:Witness("bearProof", r.spec.id, event == "formAura" and 1 or 2)
        end
        changed = true
    end
    if changed then self:Update(now) end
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
            self.pull.dreamOpener, self.pull.dreamPairAt = nil, nil
            self.pull.dreamSource = nil
            s.dream, s.dreamSuccess = nil, nil
            local projection = self.byID[WAKE][1].projection
            if projection and (s.castProjection or projection == "opening") and Retire(self, WAKE) then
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
        local ctx = YHUD.RaidContext
        -- 成功事件也会覆盖 s.dream，不能和之前残留的开读者拼成一组。
        if ctx and ctx.capture and ctx.Witness and fromCast and s.dream ~= s.dreamSuccess then
            ctx:Witness("dreamCast", r.spec.id)
        end
        self:Update(now)
    end
end

-- 野性形态完成后短时间内三个技能依次出现。起读时先排静音窗，完成时校准，
-- 中断只回收带有本次标记的预测。计时本身不算一次技能命中。
local wildDelay = { [1269585]=.8, [1269624]=.8, [1269603]=2, [1269904]=14 }
local function Wild(self, s, event, id, at, actor, ends)
    if event == "beast_change" then return BeastForm(self, nil, at) end
    if id ~= 1269150 or s.wildEnded or self.pull.clockOrigin and at < self.pull.clockOrigin then return end
    if event == "cancel" then return self:Interrupted(id, at) end
    if s.wildCanceled and at < s.wildCanceled then return end
    local r = self.byID[id][1]
    local now = math.max(at, API.Now())
    local forms = self.linked.forms
    if event == "wild_start" then
        if s.wildAt then return end
        if forms.formDue then RestoreBeastStart(forms) end
        s.wildAt = at
        if not (r.native or r.paused or r.unboundDue) then
            local finish = API.Number(ends)
            local span = finish and finish - at
            First(r, at, span and span > 0 and span <= 30 and span or r.spec.first)
            r.projection = "clock"
            Evidence(id, 2, r.due - at)
        end
        s.wildDue = r.due
        for spell, delay in pairs(wildDelay) do
            local past = self.byID[spell][1]
            if past.formDue then RestoreBeastStart(past) end
            if r.due and not r.paused and r.due > now and not Protected(past)
                and not (past.lastObservation and past.lastObservation >= at) then
                -- 第五次普通变形可能已成功。只临时替换显示时间，保留本轮实测和形态依据。
                past.beforeWild = past.due
                past.beforeWildLast, past.beforeWildWindow = past.lastDue, past.liveWindow
                past.lastDue, past.due, past.liveWindow = at, r.due + delay, spell == 1269904 and 3 or 1
                past.projection = "wild"
            end
        end
    elseif event == "wild_preview" then
        -- 隐藏身份时，只有同条复查和约十五秒成功同时成立，才保留短期预计。
        -- 解除临时暂停，不写入已确认的形态、来源和连发周期，允许真实换形重新校时。
        if not s.wildAt or not s.wildDue or math.abs(at - s.wildDue) > .35 then
            return self:Interrupted(id, at)
        end
        s.wildAt, s.wildDue = nil, nil
        if not Protected(r) then First(r, nil) end
        if not Protected(forms) then forms.due, forms.paused = nil, nil end
        for spell in pairs(wildDelay) do
            local prior = self.byID[spell][1]
            prior.beforeWild, prior.beforeWildLast, prior.beforeWildWindow = nil, nil, nil
            if not self.pull.legacy82 and prior.spec.wildCountdown and prior.projection == "wild"
                and prior.due and not Protected(prior) then prior.backupSource = at end
        end
        return self:Update(now, false)
    elseif event == "wild_end" then
        if s.wildAt and at < s.wildAt then return end
        if forms.formDue then RestoreBeastStart(forms) end
        local expected = s.wildDue or API.Number(ends)
        local observedSince = math.min(expected or at, at - 1)
        s.wildAt, s.wildDue, s.wildEnded, s.wildSource = nil, nil, at, actor
        Discard(self, r)
        for spell, delay in pairs(wildDelay) do
            local prior = self.byID[spell][1]
            prior.beforeWild, prior.beforeWildLast, prior.beforeWildWindow = nil, nil, nil
            if prior.formDue then ClearBeastStart(prior) end
            prior.beastAt, prior.beastActor, prior.beastConfirmed = nil, nil, nil
            -- 成功可能晚于预计结束和首招。已经过去的预计不重新出现，实测优先。
            if not Protected(prior) and not (prior.lastObservation and prior.lastObservation >= observedSince) then
                local expired = expected and expected + delay <= now
                First(prior, nil)
                prior.wildCycle, prior.occurrence = nil, nil
                if not expired and at + delay > now then
                    prior.lastDue, prior.due, prior.liveWindow = at, at + delay, spell == 1269904 and 3 or 1
                    if not self.pull.legacy82 and prior.spec.wildCountdown and actor and expected
                        and math.abs(expected - at) <= .35 then prior.backupSource = at end
                    Trace("timeAnchor", prior, id, delay)
                end
            end
        end
        Evidence(id, 1)
    else return end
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
    if id == 1272771 and self.byID and self.byID[1272758] then
        local shot = self.byID[1272758][1]
        if shot.returnWindow and shot.anchor == id and at >= shot.origin and at <= shot.origin + 4
            and not (shot.paused or Protected(shot)) then
            First(shot, nil)
            self:Update(at, false)
        elseif shot.blockedUntil and at <= shot.blockedUntil then
            shot.blockedUntil = nil
            if shot.rangeRow and not shot.due then
                shot.rangeRow.countdownAt = math.min(shot.rangeRow.at + 1.5, shot.rangeRow.closesAt)
            end
            self:Update(at, false)
        end
    end
    if id == 1269872 and self.byID and self.byID[1269546] then
        local haunt = self.byID[1269872][1]
        if haunt.hauntAt and at >= haunt.hauntAt and at <= haunt.hauntAt + 2 then
            haunt.hauntAt, haunt.hauntSource = nil, nil
        end
        local r = self.byID[1269546][1]
        if r.previewStart and at >= r.previewStart and at <= r.previewStart + 2 then
            r.previewStart = nil
            self:Update(at, false)
        end
    end
    -- 开门和塌方没有独立的排期记录，在按 id 早退前检查。只撤这次插招挪过的同一格。
    if self.pull and self.pull.boss.boss == 3488 and not self.pull.dead then
        local s = self.byID[1295903][1]
        local old = s.blockFrom
        if old and s.blockID == id and s.due == s.blockDue and s.occurrence == old.occurrence
            and not (s.paused or Protected(s)) and at >= old.at and at < s.due - s.spec.duration then
            s.due, s.rangeRow = old.at, old
            s.blockFrom, s.blockID, s.blockDue = nil, nil, nil
            self:Update(at)
        end
    end
    if id == 1298428 then return end
    local targets = self.byID and self.byID[id]
    if not targets then return end
    local changed = false
    for _, r in ipairs(targets) do
        r.pendingNativeAt = nil
        if r.backupAt or r.backupSource or r.spitCheck then
            r.backupAt, r.backupSource, r.spitCheck, changed = nil, nil, nil, true
        end
        if id == 1302623 and r.lastObservation and at >= r.lastObservation and at - r.lastObservation <= 2
            and self.byID[1302770][1].spec.snowRepeat then
            r.snowInterrupted, changed = r.lastObservation, true
        end
        if id == 1302770 and (r.anchor == 1302882 or r.spec.snowRepeat) and r.origin and at >= r.origin then
            r.snowClosed, changed = r.origin, true
        end
        local target = r.delayedTarget
        if target and r.lastObservation == r.delayAt and at >= r.delayAt and at - r.delayAt <= 4 then
            if target.due == target.delayedDue and not (target.paused or Protected(target)) then
                target.due, changed = target.delayedFrom, true
                if target.returnWindow and not target.due then
                    target.returnWindow, target.projection = nil, nil
                end
                if target.rangeRow and target.rangeRow.at == target.delayedDue then
                    target.rangeRow = target.delayedRow
                end
            end
            target.delayedRow = nil
            r.delayedTarget = nil
        end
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
                elseif b.blockFrom and b.due == b.blockEnd and not Protected(b) and not b.paused then
                    b.due, b.rangeRow = b.blockFrom, nil
                end
                b.blockFrom, b.blockEnd = nil, nil
            elseif id == SPRAY and r.sentVisual then
                YHUD.RaidContext:Hide(r.alert)
            end
        end
        if id == 1269150 and self.pull.phaseEvidence and self.pull.phaseEvidence.wildAt then
            local phase = self.pull.phaseEvidence
            if at < phase.wildAt then return end
            phase.wildAt, phase.wildDue, phase.wildCanceled = nil, nil, at
            at = math.max(at, API.Now())
            -- 由下方 Update 跳过已过期的窗口，不重启开场序列。
            local forms = self.linked.forms
            forms.paused = nil
            local ctx = YHUD.RaidContext
            if ctx and ctx.capture and ctx.Witness and forms.index == 5 and forms.due and forms.due > at then
                ctx:Witness("wildCancel", r.spec.id)
            end
            if not Protected(r) then First(r, nil) end
            for spell in pairs(wildDelay) do
                local prior = self.byID[spell][1]
                if prior.projection == "wild" and not Protected(prior) then
                    prior.due = prior.beforeWild and prior.beforeWild > at and prior.beforeWild or nil
                    prior.lastDue, prior.liveWindow, prior.projection = prior.beforeWildLast, prior.beforeWildWindow, nil
                end
                prior.beforeWild, prior.beforeWildLast, prior.beforeWildWindow = nil, nil, nil
            end
            changed = true
        elseif id == 1263086 and not r.canceled and (r.due or r.unboundDue) then
            Discard(self, r)
            changed = true
        elseif r.adjusted and r.due and (r.due >= at or r.observedPeriod or r.lastEdge == "start"
            and (r.alert or r.lastObservation == r.due and at - r.due <= (r.spec.tolerance or 2))) then
            r.adjusted, r.confirmedIndex = nil, nil
            if id == BREATH then r.breathClock = nil end
            Advance(self, r, r.due)
            UndoOccurrence(r)
            changed = true
        elseif not r.native and r.lastEdge == "start" and r.lastDue
            and r.lastDue == r.lastObservation and math.abs(at - r.lastDue) <= (r.spec.tolerance or 2) then
            if id == BREATH and LastDreamBreath(r, r.lastDue) then changed = true end
            if r.previousOccurrence then
                UndoOccurrence(r)
                changed = r.due ~= nil or changed
            end
            if r.confirmedIndex == r.index - 1 then r.confirmedIndex = nil end
            if (r.observedPeriod or r.alert) and r.due then
                -- The shared wake ran before the interrupt in the same cast.
                r.confirmedIndex = nil
                if r.observedPeriod or id == 1289129 then r.due = nil end
                changed = true
            end
        end
        if changed and id == BREATH and r.lastEdge == "start" then
            r.breathClock, r.liveWindow, r.lastObservation, r.lastEdge = nil, nil, nil, nil
        end
    end
    if changed then self:Update(at) end
end

-- 结束通知可能比本帧的唤醒晚。按原到期点确认刚走完的一格，不再推进轮次、补喊或接管新条。
local function FinishPreviousNative(self, id, finished)
    for _, r in ipairs(self.records) do
        local due = r.pendingNativeAt
        if due and r.retiredNative == id then
            r.pendingNativeAt = nil
            if not finished or r.lastDue ~= due or r.native or r.adjusted or r.canceled
                or r.unboundDue or r.paused or r.deadCaster or self.pull.dead then return end
            local now = API.Now()
            if now < due or now - due > (r.spec.tolerance or 2) then return end
            r.confirmedIndex = r.index - 1
            if r.spec.estimateNext and not r.due then
                r.due, r.projection = due + r.observedPeriod, "prepare"
            end
            return true
        end
    end
end

function Timeline:Native(id, remove, batch)
    if not (self.pull and id) then return end
    local r = self.native[id]
    local state, spell, at
    if not remove then state, spell, at = API.NativeEvent(id) end
    if not r and (remove or state == "removed" or state == "finished") then
        if FinishPreviousNative(self, id, state == "finished") and not batch then self:Update(API.Now()) end
        return
    elseif state == "finished" and r then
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
        -- 末段只允许同一根尚未退场的原生条恢复，拒绝为旧阶段绑定新句柄。
        if OutsidePhase(r, at) and not (r.canceled and r.native == id) then return end
        if r.measured or r.retiredNative == id or r.native and r.native ~= id then return end
        if r.openingOnly and r.alert then
            local due = r.due or r.unboundDue
            if not due then return end
            -- The next scream can be published before the overdue wake runs.
            if spell == 1263086 and not r.native and math.abs(at - due) > (r.spec.tolerance or 2) then return end
        end
        local binding = not r.native
        if binding then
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
        r.rangeRow = nil
        r.pendingNativeAt = nil
        self.native[id] = r
        if r.spec.id == BLIGHT then r.blockingBar, r.blockFrom, r.blockEnd = nil, nil, nil end
        if r.spec.id == GAZE and r.chaseSource then r.chaseSource, r.stopAfter = nil, nil end
        if r.spec.blockCast and r.formDue then ClearBeastStart(r) end
        if r.spec.id == 18435 then
            r.openingAt, r.openingActor, r.pairedFlame, r.pairedActor = nil, nil, nil, nil
        end
        if r.spec.rotEnd then r.breathSource, r.rotFrom, r.rotTo, r.rotResume = nil, nil, nil, nil end
        Trace("timeNative", r, at - API.Now(), r.index)
        r.carryGap, r.liveWindow, r.optionalDue = nil, nil, nil
        r.due, r.native, r.paused, r.projection = at, id, nil, nil
        local ctx = YHUD.RaidContext
        if ctx and ctx.capture and ctx.Witness and binding then ctx:Witness("native", r.spec.id) end
    else
        return
    end
    if r.spec.id == WAKE and state ~= "finished" then
        SyncWakeClock(self, not r.paused and r.due)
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
    -- 全量列表已移除的旧条，迟到的结束通知也不能恢复下一轮。
    for _, r in ipairs(self.records) do
        if r.pendingNativeAt and not keep[r.retiredNative] then r.pendingNativeAt = nil end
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
