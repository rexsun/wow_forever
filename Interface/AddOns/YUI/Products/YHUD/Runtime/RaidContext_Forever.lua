-- Own the instance session and the shorter encounter session separately.
-- Disabling Halo or leaving the instance removes every listener owned by the latter.
local YUI = _G.YUI
local YHUD = YUI and YUI.YHUD
local API = YHUD and YHUD.RaidAPI
local Catalog = YHUD and YHUD.RaidCatalog
local Timeline = YHUD and YHUD.RaidTimeline
if not (API and Catalog and Timeline) or YUI.IsForever ~= true or YHUD.RaidContext then return end

local Context = { epoch = 0, starts = 0, ignored = 0, duplicates = 0, emitted = 0 }
YHUD.RaidContext = Context
local options = { moduleId = YHUD.PRODUCT_ID, traceName = "YHUD.Raid" }
local preferences = {}
local function Sound()
    return YUI.Sound and YUI.Sound.RaidRules
end

-- Beta diagnostics share the existing encounter lifetime. No combat log,
-- player identity, free text, absolute clock or native child is recorded.
-- 团本修订号只在开场时写入，不补标旧记录。R84 增加荒野之王前段闪电链参考。
local RAID_REVISION = 84
local FRAME_LIMIT, WILD_LIMIT, DISPLAY_LIMIT = 64, 96, 128
local MAX_PULLS, PER_BOSS, MAX_ROWS, PEAK, MAX_TAGS = 48, 4, 256, 24, 64
local function Numeric(v)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) == "number" and v >= -9007199254740991 and v <= 9007199254740991 then return v end
end
local function Version(v)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) == "string" and #v <= 24 and v:match("^[vV]?%d[%d%.]*$") then return v end
    return nil
end
local function Elapsed(c)
    local now = Numeric(API.Now())
    if now then c.ms = math.max(c.ms, math.floor((now - c.start) * 1000 + .5)) end
    return c.ms
end
-- Q,1 仅保留实际走过的判断。编号是协议常量，不按能力清单的排序重新编号。
-- 每场至多 32 个不同的 (步骤、目录法术、分支)，不用时不分配，不重复查游戏。
local witnessIDs = {
    airPhase=1, attuneMove=2, bearProof=3, breakerLead=4, cascadeEnd=5, chainWindow=6,
    chaseBreak=7, crystalShift=8, dreamCast=9, fireTarget=10, gazeClock=11, gazeTarget=12, markGain=13,
    mine=14, name=15, native=16, npc=17, orbStorm=18,
    pairedYell=19, peer=20, pierceWindow=21, pulseWindow=22, self=23, slot=24,
    snowLead=25, spray=26, squallReturn=27, tankExact=28, tearWave=29,
    totemRevival=30, unitName=31, wildCancel=32, huntress=33, peerTarget=34,
    wakeBreath=35,
}
function Context:Witness(key, spell, variant)
    local c = self.capture
    local run = c and c.run
    if not run or not c.canWitness or self.faulted or self.monitoring == false then return end
    local step = witnessIDs[key]
    local id = Numeric(spell)
    if not step or not id or id < 1 or id > 2147483647 or id%1 ~= 0 then return end
    if issecretvalue and issecretvalue(variant) then return end
    local branch = variant == nil and 1 or variant
    if type(branch) ~= "number" or not (branch >= 1 and branch <= 9 and branch%1 == 0) then return end
    local code = id*512 + step*10 + branch
    local seen = c.witnessSeen
    if seen and seen[code] then return end
    if not seen then
        seen = {}
        c.witnessSeen, run.witnesses = seen, {}
    end
    local rows = run.witnesses
    if #rows >= 32 then c.canWitness, run.witnessFull = false, true; return end
    seen[code], rows[#rows+1] = true, code
end
-- Z,2 每个设置的每种判断只记首次，点名与救人还记末次。与 Q、原生绑定、提交和画面回执分别限量。
-- 只记录目录序号、固定原因和相对毫秒，不存队员身份、目标名或喊话。
local decisions = {
    send=1, silent=2, disabled=3, dead=4, repeatCue=5, rescueFirst=6,
    waterAura=7, waterFrost=8, peerAura=9, staleAura=10, tankSeen=11,
    tankChanged=12, tankLost=13, tankReturn=14, guarded=15, invalidTarget=16,
    targetMissing=17, targetShown=18, targetPrivate=19, targetSelf=20,
    targetPeer=21, targetBlocked=22, rescueBlocked=23, targetDispute=24,
    targetOther=25, targetUnknown=26, rescueAbsent=27, rescueSelf=28, targetMine=29,
}
function Context:Decision(item, reason, at)
    local c = self.capture
    local run = c and c.run
    if not run or not c.canDecide or not c.indices or not c.start or not c.ms or run.recovered or run.witnessRoleChanged
        or self.faulted or self.monitoring == false then return end
    local index, kind = c.indices[item], decisions[reason]
    if not index or not kind or index > 64 then return end
    local key = index*32 + kind
    local seen = c.decisionSeen
    local prior = seen and seen[key]
    if prior then
        if kind >= 17 or kind >= 7 and kind <= 10 then
            local now = Numeric(at)
            local ms = now and math.max(c.ms, math.floor((now-c.start)*1000+.5)) or Elapsed(c)
            if ms <= 7200000 then
                if not run.decisionLast then run.decisionLast = {} end
                run.decisionLast[prior] = math.max(run.decisionLast[prior] or 0, ms)
            end
        end
        return
    end
    if run.decisionFull then return end
    if not seen then
        seen, run.decisions = {}, {}
        c.decisionSeen = seen
    end
    local rows = run.decisions
    if #rows >= 32 then run.decisionFull = true; return end
    local now = Numeric(at)
    local ms = now and math.max(c.ms, math.floor((now-c.start)*1000+.5)) or Elapsed(c)
    if ms > 7200000 then return end
    c.ms = ms
    seen[key], rows[#rows+1] = #rows+1, ms*4096 + key
end
-- R1 rule<n> records preserve which stages actually ran, even after the
-- example budget is full. No engine playback or on-screen hit is inferred.
local stages = {trigger=1, viewCall=2, submitted=4, throttled=8, rejected=16, submitUnknown=16,
    missDisabled=32, missDead=32, missUnavailable=32}
local function Mark(c, index, flag)
    if not flag or flag <= 0 or not index or not c.run.rules[index] then return end
    local mask = c.run.rules[index]
    if mask % (2 * flag) < flag then c.run.rules[index] = mask + flag end
end
-- Fixed internal tags. The aggregate is counted even when the example
-- is suppressed. Pull boundaries are stored separately from this budget.
local SampleTimeline
local function decision(tag)
    return stages[tag] or tag == "candidate" or tag == "auraRoute" or tag == "tankRoute" or tag == "timeHit"
        or tag == "timeAnchor" or tag == "onyMatch" or tag == "testEnd" or tag == "testInput"
end
-- 满后给普通事件保留分时样本和最近窗口，优先换掉同一时间段的重复例。
-- 开头和末尾限速窗口不移动，任何情况下仍保留全场的计数与规则掩码。
local function rotateEvent(events, preferDecision)
    local slice, first
    for i=17,MAX_ROWS-PEAK do
        local old = events[i]
        if (not not decision(old[2])) == preferDecision then
            local current = math.floor(old[1]/30000)
            if current == slice then return i end
            first, slice = first or i, current
        end
    end
    return first or 17
end
local function Append(c, tag, id, value, extra)
    local run = c.run
    if issecretvalue and issecretvalue(tag) or type(tag) ~= "string" or #tag > 32
        or not tag:match("^[A-Za-z][A-Za-z0-9_.:-]*$") then
        run.invalid = run.invalid + 1
        return false
    end
    id, value, extra = Numeric(id), Numeric(value), Numeric(extra)
    if run.boss == 3338 and (id == 1306438 or id == 1271848) then
        SampleTimeline(tag, id, value, extra)
    end
    if stages[tag] then Mark(c, extra, stages[tag])
    elseif tag == "auraRoute" then Mark(c, extra, value) end
    local count = run.counts[tag]
    if not count then
        if c.tags >= MAX_TAGS then run.overflow = run.overflow + 1; return false end
        c.tags = c.tags + 1
    end
    run.counts[tag] = (count or 0) + 1
    local events = run.events
    local full = #events >= MAX_ROWS
    local ms = Elapsed(c)
    local important = decision(tag)
    if ms > 7200000 or full and not important and c.tailAt and ms-c.tailAt < 250 then
        run.overflow = run.overflow + 1
        return false
    end
    -- Sliding one-second window, bounded even across a second boundary.
    local oldest = events[#events - PEAK + 1]
    if oldest and ms - oldest[1] < 1000 then run.limited = run.limited + 1; return false end
    for i = #events, math.max(1, #events - PEAK + 1), -1 do
        local row = events[i]
        if ms - row[1] >= 150 then break end
        if row[2] == tag and row[3] == id and row[4] == value and row[5] == extra then
            run.repeated = run.repeated + 1
            return false
        end
    end
    if full then
        run.overflow = run.overflow + 1
        if not important then c.tailAt = ms end
        -- 两类均可借位，决策密集时也给后期未识别事件留出空间。
        local slot = rotateEvent(events,(c.decisions or 0) >= 176)
        local row = table.remove(events,slot)
        if decision(row[2]) then c.decisions = math.max(0,(c.decisions or 0)-1) end
        if important then c.decisions = (c.decisions or 0)+1 end
        row[1],row[2],row[3],row[4],row[5] = ms,tag,id,value,extra
        events[MAX_ROWS] = row
        return true
    end
    if important then c.decisions = (c.decisions or 0)+1 end
    events[#events + 1] = { ms, tag, id, value, extra }
    return true
end

function Context:Trace(tag, id, value, extra)
    local c = self.capture
    if not c or not self.monitoring or not (self.pull or c.unmatched) or self.faulted then return false end
    local ok, recorded = pcall(Append, c, tag, id, value, extra)
    if not ok then
        -- Retain the outcome, existing samples and storage owner. A broken
        -- trace must not detach the pull or abort live alerts.
        c.run.invalid = (Numeric(c.run.invalid) or 0) + 1
        if type(c.run.events) ~= "table" then c.run.events = {} end
        if type(c.run.counts) ~= "table" then c.run.counts = {} end
        return false
    end
    return recorded
end

-- R1 filter<n> 独立于提醒结果。只累计本场出现过的状态，不从容器推断命中。
local filterRoutes = { shared = 1, external = 2, disease = 4 }
local function MarkFilter(c, index, bit)
    local filters = c.run.filters
    if not filters then filters = {}; c.run.filters = filters end
    local mask = filters[index] or 0
    if mask % (bit * 2) < bit then filters[index] = mask + bit end
end
-- R1 diag<n> 保存整场出现过的情况。匿名读条仅是尝试，不能写入已匹配位。
function Context:RecordCastRoute(item, bit)
    local c = self.capture
    local index = c and c.indices[item]
    if not index then return end
    local diag = c.run.diag
    if not diag then diag = {}; c.run.diag = diag end
    local mask = diag[index] or 0
    if mask % (bit * 2) < bit then diag[index] = mask + bit end
end
local function PublicFlag(value)
    if issecretvalue and issecretvalue(value) then return nil end
    if type(value) == "boolean" then return value end
end
-- 只复用已确认法术身份的本人光环。缺字段和受限字段均不当作 false。
function Context:SampleAuraFilter(c, id, data)
    local index = c.filterIndex and c.filterIndex[id]
    if not index or c ~= self.capture then return end
    local source = PublicFlag(data.isFromPlayerOrPlayerPet)
    local boss = PublicFlag(data.isBossAura)
    local tank = PublicFlag(data.isTankRoleAura)
    local healer = PublicFlag(data.isHealerRoleAura)
    local damage = PublicFlag(data.isDPSRoleAura)
    MarkFilter(c, index, source == false and 8 or source and 16 or 32)
    if boss or tank or healer or damage then
        MarkFilter(c, index, 64)
    elseif boss == false and tank == false and healer == false and damage == false then
        MarkFilter(c, index, 128)
    else
        MarkFilter(c, index, 256)
    end
end
-- R 行只跟踪本插件作出的路由决定。原生外层显示不代表客户端生成了子图标。
local slotModes = {none=0, public=1, exact=2, shared=3, external=4, disease=5, boss=6, all=7}
local slotReasons = {shown=1, miss=2, hidden=3, disabled=4, dead=5, unbound=6, failed=7,
    duplicate=8, released=9, ineligible=10, unavailable=11, pending=12}
local peerSlots = {}
for i=1,40 do peerSlots["raid"..i] = i end

-- 保留开场和末段，独立于普通事件、输入及声画回执。满后复用被换出的行。
local function ChangeRow(c, log, limit)
    local ms = Elapsed(c)
    local rows, row = log.rows
    if #rows == limit then
        log.skipped = math.min(log.skipped+1,2147483647)
        row = table.remove(rows,17)
    else row = {} end
    row[1] = ms
    rows[#rows+1] = row
    return row
end
function Context:RecordSlotRoute(item, slot, token, mode, reason)
    local c = self.capture
    local index = c and c.indices[item]
    if not index or not c.run.slots or issecretvalue and (issecretvalue(slot) or issecretvalue(token)
        or issecretvalue(mode) or issecretvalue(reason)) then return end
    if slot ~= 0 and slot ~= 1 and slot ~= 2 then return end
    local peer = slot == 0 and 0 or peerSlots[token] or 0
    local route, why = slotModes[mode], slotReasons[reason]
    if not route or not why then return end
    local key, state = index*3+slot, (peer*8+route)*16+why
    if c.slotStates[key] == state then return end
    c.slotStates[key] = state
    local row = ChangeRow(c,c.run.slots,96)
    row[2],row[3],row[4],row[5],row[6] = index,slot,peer,route,why
end
function Context:RecordAuraRoute(item, flag, broad, reason)
    local c = self.capture
    local index = c and c.indices[item]
    if not index then return end
    if c.run.slots then
        local mode = broad or (flag == 128 and "exact" or flag == 64 and "public" or "none")
        self:RecordSlotRoute(item,0,nil,mode,reason or (flag == 512 and "unbound" or flag == 1024 and "miss" or "shown"))
    end
    local filter = flag == 256 and filterRoutes[broad]
    if filter then MarkFilter(c, index, filter) end
    if c.auraRoutes[index] == flag then return end
    c.auraRoutes[index] = flag
    self:Trace("auraRoute", item.id, flag, index)
end

-- 只在输入池已满时使用公开的原始输入列。不得从触发结果、时间轴或回执补造证据。
function Context:InputPriority(c, row)
    local edge, unit = row[2], row[3]
    if edge == 8 then
        if unit == 10 and row[5] >= 0 and c.filterIndex and c.filterIndex[row[4]] then return 4 end
        if row[5] == 1 or unit == 10 and row[5] >= 0 then return 3 end
        if unit == 10 or unit > 50 and c.run.peers and c.run.peers[unit-50] == 2 then return row[5] == 0 and 2 or 1 end
    elseif edge <= 10 then
        if c.inputWeights and row[6] > 0 then
            local priority = c.inputWeights[row[6]]
            if priority then return priority end
            -- 深穴有条号的复查失去同条输入后，先让位给后续完整样本。
            if edge == 9 or edge == 10 then return 0 end
        end
        if edge == 9 or edge == 10 or (edge == 5 or edge == 7) and row[7] == 1 then return 3 end
        if self.pull and self.pull.casts and (self.pull.casts[row[4]] or self.pull.casts[row[8]]) then return 3 end
        if row[6] > 0 and c.protectedBars and c.protectedBars[row[6]] then return c.protectedBars[row[6]] end
        if unit <= 5 or row[14] == 1 and row[15] == 1 then return 2 end
        if edge <= 2 and unit <= 8 then return 1 end
    elseif edge == 15 or edge == 16 then return 4
    elseif edge == 14 or edge == 17 then
        -- 普通姓名板的出入不应挤走同一额度内的复查、转阶段和目标变化。
        if row[14] == 1 and row[15] == 1 then return 2 end
        if c.run.boss == 3483 and row[13] == 264891 then return 2 end
        if row[13] == 267488 or row[13] == 267489 then return 3 end
        return 0
    else return 2 end
    return 0
end

-- One swap mechanic per encounter. Preserve the set of observed states
-- even when the timeline sample budget is full. No player ID or aura data.
local tankModes = {[1]="public",[2]="public",[4]="exact",[8]="shared"}
local tankReasons = {[1]="shown",[2]="miss",[4]="shown",[8]="shown",[16]="unbound",
    [32]="released",[64]="unavailable",[128]="hidden",[256]="failed"}
function Context:RecordTankRoute(item, flag, slot, token, mode, reason)
    local c = self.capture
    if not c then return end
    if slot and c.run.slots then
        local swap = self.pull and self.pull.swapObserver
        local state = swap and swap.slots and swap.slots[slot]
        local external = flag == 8 and self.pull and self.pull.boss.externalDebuffs
        self:RecordSlotRoute(item,slot,token or state and state.token,mode or external and "external" or tankModes[flag] or "none",
            reason or (self.pull and self.pull.dead and "dead") or tankReasons[flag])
        if c.tankRoutes[slot] == flag then return end
        c.tankRoutes[slot] = flag
    elseif c.tankRoute == flag then return end
    local routes = c.run.routes
    if not routes then return end
    if not slot then c.tankRoute = flag end
    local mask = routes.tankMask or 0
    if mask % (2 * flag) < flag then routes.tankMask = mask + flag end
    self:Trace("tankRoute", item.id, flag, c.indices and c.indices[item])
end

local function CaptureStorage()
    local db = _G.YUI_DB
    local global = type(db) == "table" and db.global or YUI.global
    if type(global) ~= "table" or YUI.CoreMode and YUI.CoreMode ~= "suite"
        or YUI.global and YUI.global ~= global then return end
    return global
end
-- Reading the feedback window after a reload must not start a capture or rotate history.
function Context:FeedbackHistory()
    local global = not self.captureLog and CaptureStorage()
    local log = self.captureLog or (global and rawget(global, "yhudRaidCapture"))
    if type(log) ~= "table" or log.schema ~= 1 or type(log.pulls) ~= "table" then return end
    local pulls = log.pulls
    -- Keep past diagnostic data intact, but never offer a test pull as raid feedback.
    if not (Catalog.StockadeEnabled and Catalog:StockadeEnabled()) then
        local filtered
        for i = 1, #pulls do
            local run = pulls[i]
            if type(run) == "table" and (run.map == 34 or run.boss == -34) then
                if not filtered then
                    filtered = {}
                    for j = 1, i - 1 do filtered[j] = pulls[j] end
                end
            elseif filtered then
                filtered[#filtered + 1] = run
            end
        end
        if filtered then return filtered end
    end
    return pulls
end
local function ObservedID(value)
    local n = Numeric(value)
    if n and n > 0 and n <= 2147483647 and n % 1 == 0 then return n end
end
local function SaveRun()
    local global = CaptureStorage()
    if not global then return end
    local saved = rawget(global, "yhudRaidCapture")
    -- Rebuild the small outer list on load. Never iterate a claimed
    -- history length or follow an untrusted metatable from a bad save.
    local log = Context.captureLog
    if type(saved) == "table" and saved ~= log and rawget(saved, "schema") == 1 then
        local runs = rawget(saved, "pulls")
        if type(runs) == "table" then
            for i = 1, MAX_PULLS do
                local prior = rawget(runs, i)
                if type(prior) == "table" and Numeric(rawget(prior, "boss"))
                    and type(rawget(prior, "events")) == "table" and #prior.events <= MAX_ROWS
                    and type(rawget(prior, "counts")) == "table" then
                    -- Older R1 pulls only carried the key in the opening event.
                    if rawget(prior,"map") == 3052 and rawget(prior,"boss") == 0
                        and not rawget(prior,"observedBoss") then
                        local event = rawget(prior.events, 2)
                        if type(event) == "table" and rawget(event,2) == "unmatched" then
                            rawset(prior,"observedBoss", ObservedID(rawget(event,3)) or nil)
                        end
                    end
                    log.pulls[#log.pulls + 1] = prior
                end
            end
        end
    end
    rawset(global, "yhudRaidCapture", log)
    return true
end
-- Keep the catalog ID at zero. A public encounter key only partitions evidence.
local function SameHistory(old, run)
    if rawget(old,"boss") ~= run.boss then return false end
    if run.boss ~= 0 then return true end
    if rawget(old,"map") ~= run.map then return false end
    return ObservedID(rawget(old,"observedBoss")) == run.observedBoss
end
local function TrimHistory(runs, run)
    local same = 0
    local limit = run.boss == 0 and run.map == 3052 and not run.observedBoss and 12 or PER_BOSS
    for i = #runs, 1, -1 do
        local old = runs[i]
        if type(old) ~= "table" then table.remove(runs, i)
        elseif SameHistory(old, run) then
            same = same + 1
            if same > limit then table.remove(runs, i) end
        end
    end
    while #runs > MAX_PULLS do table.remove(runs, 1) end
end
local function StartCapture(pull, size, replace)
    if not Context.active or not Context.monitoring or YUI.Sound:IsRaidMonitorEnabled() ~= true then return end
    local start = Numeric(API.Now())
    if not start then return end
    local run = { raidRevision = RAID_REVISION, map = Numeric(Context.room.map), boss = Numeric(pull.boss.boss),
        difficulty = Numeric(Context.room.difficulty), size = Numeric(size), recovered = pull.recovered == true,
        core = Numeric(YUI.CoreVersion), events = {}, counts = {}, routes = {}, config = {}, rules = {},
        overflow = 0, limited = 0, repeated = 0, invalid = 0, result = "open" }
    if _G.GetBuildInfo then
        local ok, version, build = pcall(_G.GetBuildInfo)
        if ok then
            run.version = Version(version)
            run.build = Numeric(build) or tonumber(Version(build))
        end
    end
    local system = YUI.API and YUI.API.System
    if system and system.GetAddOnMetadata then
        local ok, version = pcall(system.GetAddOnMetadata, YUI.AddonName or "YUI", "Version")
        if ok then run.addon = Version(version) end
    end
    if not Context.captureLog then Context.captureLog = { schema = 1, pulls = {} } end
    if not Context.saved then
        local ok, saved = pcall(SaveRun)
        Context.saved = ok and saved
    end
    if pull.unmatched and run.map == 3052 then run.observedBoss = ObservedID(pull.id) end
    local runs = Context.captureLog.pulls
    -- 首领框略早于正式开战时，复用末尾的临时位置，避免一场占用两条历史。
    if replace and runs[#runs] == replace then runs[#runs] = run
    else runs[#runs + 1] = run end
    TrimHistory(runs, run)
    run.outputs = { rows={}, skipped=0 }
    run.displays = {rows={}, skipped=0, failed=0}
    run.slots, run.bindings = {rows={}, skipped=0}, {rows={}, skipped=0}
    run.peers = {}
    run.visibility = { version=1, rows={}, skipped=0, collapsed=0, failed=0 }
    local indices = {}
    local personal, filterIndex
    for i,item in ipairs(pull.boss.items) do
        if i > 64 then break end
        indices[item], run.rules[i] = i, 0
        -- 仅复用本场监控已查询的本人光环，包含多编号的同一机制。不开额外扫描。
        if item.source == "aura" and item.ids then
            if run.map == 2981 then
                personal = personal or {}
                for _, id in ipairs(item.ids) do personal[id] = true end
            end
            if not item.helpful and (not item.unit or item.unit == "player") then
                filterIndex = filterIndex or {}
                for _, id in ipairs(item.ids) do filterIndex[id] = i end
            end
        end
    end
    Context.capture = { run = run, start = start, ms = 0, tags = 0, indices = indices, auraRoutes = {},
        canWitness = not pull.unmatched and not pull.boss.practice and run.boss and run.boss > 0,
        canDecide = not pull.unmatched and not pull.boss.practice and run.boss and run.boss > 0,
        slotStates = {}, tankRoutes = {}, bindingStates = {},
        unmatched = pull.unmatched, personal = personal, filterIndex = filterIndex,
        tokens = {}, instances = {}, actors = {}, lastAura = {},
        ignored = Context.ignored, duplicates = Context.duplicates, emitted = Context.emitted }
    Context:Trace("begin", run.boss, run.size, run.recovered and 1 or 0)
end
local function FinishCapture(result, success, size)
    local c = Context.capture
    if not c then return end
    local pull = Context.pull
    if pull and pull.boss.practice then
        Context:Trace("testInput", pull.targetCasts or 0, pull.targetPublic or 0, pull.targetUpdates or 0)
    end
    Context.capture = nil
    local run = c.run
    success = Numeric(success)
    run.result = success == 1 and "kill" or success == 0 and "wipe" or result
    run.size = Numeric(size) or run.size
    run.ignored, run.duplicates = Context.ignored - c.ignored, Context.duplicates - c.duplicates
    run.emitted = Context.emitted - c.emitted
    local timed, duration = pcall(Elapsed, c)
    run.durationMs = timed and duration or c.ms
    if not timed then run.invalid = run.invalid + 1 end
end

-- A 行记录原生声音注册变化。0 本人，1/2 对应副坦位置，3 是全部其他坦克的合计。
-- 只编码固定原因，不持久化引擎返回值、错误文本、句柄或单位令牌。
local bindingIssues = {
    ["aura-sound-registration-pending"]=6, ["aura-sound-combat-pending"]=7,
    ["aura-sound-restriction-pending"]=8, ["aura-sound-registration-failed"]=9,
    ["aura-sound-conflict"]=10, ["aura-sound-file-required"]=11,
    ["aura-sound-unavailable"]=12, ["aura-sound-removal-failed"]=13,
    ["aura-sound-tank-unconfirmed"]=14, ["raid-storage-unavailable"]=15,
}
local function Binding(c, index, slot, peer, why, requested, registered)
    local key = index*4+slot
    local state = ((peer*32+why)*65536+requested)*65536+registered
    if c.bindingStates[key] == state then return end
    c.bindingStates[key] = state
    local row = ChangeRow(c,c.run.bindings,64)
    row[2],row[3],row[4],row[5],row[6],row[7] = index,slot,peer,why,requested,registered
end
local function BindingReason(issue, idle, requested, registered)
    if issue then return bindingIssues[issue] or 16 end
    if idle then return idle end
    return registered > 0 and registered == requested and 1 or 6
end
local function CaptureBindings(pull)
    local c, sound = Context.capture, Sound()
    if not c or not c.run.bindings or not sound or not sound.BindingStatus then return end
    local snapshot = Context.snapshot
    for i,item in ipairs(pull.boss.items) do
        local row = c.run.config[i]
        local other = item.source == "otherTank"
        if row and not item.visualOnly and (other or item.source == "aura" or item.testTargetAura) then
            local requested,registered,issue = sound:BindingStatus(item.uid)
            row.requested,row.registered,row.issue = requested,registered,issue ~= nil
            if registered > 0 then Mark(c,i,2048) end
            if issue then Mark(c,i,4096) end
            local idle = not row.audio and 2 or c.run.sound == false and 18 or pull.dead and 3
                or not Context:Accepts(row.voiceRoles) and 4 or other and #snapshot.otherTanks == 0 and 5
                or sound.resumePending and 17
            Binding(c,i,other and 3 or 0,0,BindingReason(issue,idle,requested,registered),requested,registered)
            if other then
                for slot=1,2 do
                    local unit = snapshot.otherTanks[slot]
                    local peer = peerSlots[unit]
                    if peer then
                        local n,r,why = sound:BindingStatus(item.uid,unit)
                        Binding(c,i,slot,peer,BindingReason(why,idle,n,r),n,r)
                    elseif c.bindingStates[i*4+slot] then
                        Binding(c,i,slot,0,5,0,0)
                    end
                end
            end
        end
    end
end
local function BindingChanged(pull, _, source)
    if not source and Context.pull == pull and Context.capture and not Context.publishing then
        pcall(CaptureBindings,pull)
    end
end

-- One small row per catalog item, in boss order. A registered native
-- sound is not proof that the engine played it.
local function CaptureSettings(pull, force)
    local c = Context.capture
    if not c then return end
    local role = Context.snapshot and Context.snapshot.role
    -- 倒地后只剩观战用的团队声音。保留生前的配置快照，避免误判职责口令未开启。
    if pull.dead and c.configured and c.role == role then
        c.dead = true
        return
    end
    if not force and c.configured and c.role == role and c.dead == pull.dead then return end
    -- Q,1 只有整场职责。换职责后仍保留其他回执，不把前一段判断算到新职责。
    if c.configured and c.role ~= role then
        c.canWitness, c.run.witnessRoleChanged = false, true
        c.witnessSeen, c.run.witnesses, c.run.witnessFull = nil, nil, nil
        c.decisionSeen, c.run.decisions, c.run.decisionFull, c.run.decisionLast = nil, nil, nil, nil
    end
    c.configured, c.role, c.dead = true, role, pull.dead
    c.run.rank = Context.snapshot.rank
    c.run.role = role == "T" and "T" or role == "H" and "H" or role == "D" and "D" or nil
    local sound, settings = Sound(), YHUD.RaidSettings
    local prefs = YUI.Sound.GetPreferences and YUI.Sound:GetPreferences()
    if prefs then c.run.sound = prefs.enabled == true end
    local profile = settings and settings.Read and settings:Read(false)
    for _,token in ipairs(Context.snapshot.otherTanks or {}) do
        local slot = tonumber(token:match("^raid(%d+)$"))
        if slot and slot <= 40 then c.run.peers[slot] = 2 end
    end
    for i, item in ipairs(pull.boss.items) do
        if i > 64 then break end
        local visual = settings and settings:Visual(item, false)
        local layout = profile and profile.layout and profile.layout[visual and visual.view or item.kind]
        local audio = sound and sound.ReadEffective and sound:ReadEffective(item.uid)
        local row = { id = Numeric(item.id), visual = visual and visual.on == true or false,
            eligible = pull.display[item] == true, group = layout and layout.show == true or false,
            audio = audio and audio.enabled == true or false, active = sound and sound.WantsEvent
                and sound:WantsEvent(item) == true or false, unavailable = item.source == "unavailable",
            requested = audio and Numeric(audio.requested), registered = audio and Numeric(audio.registered),
            issue = audio and audio.issue ~= nil or false }
        if item.source == "otherTank" then
            local view, units = YHUD.RaidView, Context.snapshot.otherTanks
            local mode = view and view.TankMode and units[1] and view:TankMode(item, units[1], 1) or 0
            if mode == 0 and view and view.TankMode and units[2] then
                mode = view:TankMode(item, units[2], 2) or 0
            end
            row.nativeReady = row.eligible and row.group and visual and visual.view == "aura" and mode > 0 or false
        elseif item.testTargetAura then
            local view = YHUD.RaidView
            local mode = view and view.GetPracticeMode and view:GetPracticeMode(item.id) or 0
            local old = c.run.config[i]
            row.nativeReady = mode > 0
            row.active = row.active or (row.registered or 0) > 0
            c.testModes = c.testModes or {}
            if mode ~= c.testModes[item.id] or not old or row.registered ~= old.registered then
                c.testModes[item.id] = mode
                Context:Trace("testBinding",item.id,mode,row.registered)
            end
        end
        row.view, row.roles = visual and visual.view or item.kind, visual and visual.roles or item.who
        if item.source == "aura" and row.view == "aura" and not item.helpful then
            local why = pull.dead and "dead" or not (row.visual and row.group) and "disabled"
                or not row.eligible and "ineligible"
            if why then Context:RecordSlotRoute(item,0,nil,"none",why) end
        end
        row.lead = visual and Numeric(visual.lead)
        row.voiceRoles, row.voiceLead = audio and audio.roles, audio and Numeric(audio.lead)
        c.run.config[i] = row
        if (row.registered or 0) > 0 then Mark(c, i, 2048) end
        if row.issue then Mark(c, i, 4096) end
    end
    CaptureBindings(pull)
    -- Only inspect our own public observer descriptors, never engine frames.
    local view = YHUD.RaidView
    if view and view.observers then
        for _, observer in ipairs(view.observers) do
            local row = c.run.config[c.indices[observer.item]]
            if row then
                local entry = view.native and view.native[observer.nativeKey]
                row.readable = observer.readable == true
                row.nativeReady = entry and entry.handle ~= nil or false
            end
        end
    end
end

function Context:RegisterProvider()
    local sound = Sound()
    if sound then sound:SetProvider(Catalog) end
end

local function Publish(ctx)
    local sound = Sound()
    if sound then sound:SetContext(ctx) end
    if Context.faulted then return end
    if YHUD.RaidView then YHUD.RaidView:SetContext(ctx) end
end

-- Rank alone changes the audio audience, never the overlay or its deadlines.
local function UpdateRank(snapshot, rank)
    if snapshot.rank == rank then return end
    snapshot.rank = rank
    local sound = Sound()
    if sound then sound:SetContext(snapshot, true) end
end

local function Broadcast(self, force, roster)
    local room, pull, old = self.room, self.pull, self.snapshot
    if not room then return end
    local role, tanks, rank, owners = API.Roster(room.tankOwners)
    room.tankOwners = owners
    local boss = pull and pull.boss.boss
    local dead = pull and pull.dead or false
    if not force and old and not old.heldSound and old.epoch == self.epoch and old.role == role and old.dead == dead
        and #tanks == #old.otherTanks then
        local same = true
        for i = 1, #tanks do
            if old.otherTanks[i] ~= tanks[i] then same = false; break end
        end
        if same then
            local swap = pull and pull.swapObserver
            if swap and swap.enabled and #tanks > 0 then
                local first, second = swap.slots[1], swap.slots[2]
                -- 同区重入可能沿用两个团队位置，仍要核验换人和死亡。稳定身份不重读光环。
                if roster or swap.health1 or not first.token or first.unknown == "notVisible"
                    or tanks[2] and (not second.token or second.unknown == "notVisible") then
                    self:RefreshTank(pull, true)
                end
            end
            if roster and pull and pull.rescueObserver and not dead then self:RefreshRescuePeers(pull) end
            if roster and pull and pull.peerTargets then self:RefreshPeerTargets(pull, true) end
            return UpdateRank(old, rank)
        end
    end
    self.snapshot = {
        map = room.map, boss = boss, epoch = self.epoch, role = role, otherTanks = tanks, rank = rank,
        dead = dead, watchRaid = pull and pull.watchRaid, difficulty = room.difficulty,
    }
    local swap = pull and pull.swapObserver
    if swap and self.capture and old and old.epoch == self.epoch then
        for i=1,2 do
            local prior = old.otherTanks[i]
            if prior and prior ~= tanks[i] then
                pcall(self.RecordSlotRoute,self,swap.item,i,prior,"none","released")
            end
        end
    end
    -- Rebuild only at pull, roster and profile boundaries. Health and aura
    -- events can then test eligibility without resolving the profile again.
    if pull then
        pull.genericCast = false
        for _, item in ipairs(pull.boss.items) do
            pull.display[item] = self:Visual(item) or false
            local settings = YHUD.RaidSettings
            if not (dead or pull.recovered) and settings and settings.PrepareLead then
                local lead, spec = settings:PrepareLead(item, role)
                if lead then
                    self.snapshot.prepare = self.snapshot.prepare or {}
                    self.snapshot.prepare[item.uid] = { lead = lead,
                        text = YHUD:T("designer.raid.prepare." .. (spec.textKey or spec.kind)) }
                end
            end
            if pull.boss.practice and pull.display[item] and (item.source == "cast" or item.castIDs) then
                local row = YHUD.RaidSettings and YHUD.RaidSettings:Visual(item, false)
                if (row and row.view or item.kind) == "cast" then pull.genericCast = true end
            end
        end
    end
    self.publishing = true
    Publish(self.snapshot)
    self.publishing = nil
    if swap and self.pull == pull then self:RefreshTank(pull) end
    if pull and self.pull == pull and pull.peerSpec then self:RefreshPeerTargets(pull, roster) end
    if roster and pull and self.pull == pull and pull.rescueObserver and not dead then self:RefreshRescuePeers(pull) end
    if pull and self.capture then pcall(CaptureSettings, pull, swap ~= nil) end
    if pull and Timeline.pull then
        if Timeline.ReadPreparations then Timeline:ReadPreparations() end
        Timeline:Update(API.Now())
    end
end

function Context:Accepts(who)
    if who == nil or who == "ALL" then return true end
    local role = self.snapshot and self.snapshot.role
    return role and role ~= "UNKNOWN" and who:find(role, 1, true) ~= nil
end

function Context:Visual(item)
    if not item then return false end
    local row = YHUD.RaidSettings and YHUD.RaidSettings:Visual(item, false)
    if row then return row.on and self:Accepts(row.roles or item.who) end
    return item.visual == true and self:Accepts(item.who)
end

-- Voice compiles its own audience at registration time. In particular a
-- caller can hear a team cue while this role's overlay remains hidden.
local function WantsSound(self, sound, item, edge)
    if not sound or item.visualOnly == true then return false end
    if sound.WantsEvent then return sound:WantsEvent(item, edge) end
    return self:Accepts(item.who)
end

function Context:Observes(item)
    local pull = self.pull
    return WantsSound(self, Sound(), item) or pull and pull.display[item]
end

-- 与普通事件预算分离。记录调用及提交回执，不推断屏幕可见性或扬声器状态。
local reasons = { timer=1,estimate=2,candidate=3,snowHint=4,novaTone=5,moveHint=6,
    channel=7,derived=8,bossAura=9,cast=10,aura=11,success=12,start=13 }
-- 192 行内保留触发、声音及图标开关。时间轴反复校时和图标刷新优先让位。
local outputPriority = {3,3,3,3,3,2,3,1,3,2,1,2,2}
local function Output(c, index, kind, reason, seconds)
    local out = c.run.outputs
    if not out then return end
    local rows, row = out.rows
    if not index or #rows >= 192 then
        out.skipped = math.min(out.skipped+1,2147483647)
        if not index then return end
        local rank, victim = outputPriority[kind]
        for i=1,#rows do
            local priority = outputPriority[rows[i][3]]
            if priority < rank or priority == rank and not victim and i > 16 then
                victim,rank = i,priority
                if rank == 1 then break end
            end
        end
        if not victim then return end
        row = table.remove(rows,victim)
    end
    local span = Numeric(seconds)
    row = row or {}
    row[1],row[2],row[3],row[4] = Elapsed(c),index,kind,reason or 0
    row[5] = span and math.floor(math.max(0,span)*1000+.5) or 0
    rows[#rows+1] = row
end

-- 只记录公开界面行的变化。原生受限子项继续只报告外层就绪。
function Context:RecordIcon(item, active, ends, now)
    local c = self.capture
    if not c or not c.indices[item] or item.source ~= "aura" then return end
    if not c.icons then c.icons = {} end
    local was = c.icons[item]
    if not active and not was then return end
    c.icons[item] = active or nil
    Output(c,c.indices[item],not active and 9 or was and 8 or 7,0,active and ends and ends-now)
end

-- 图标回执的依据 0 保留给公开光环。预警只记客户端已接收的状态，不采集目标或透明度。
function Context:RecordTargetIcon(item, kind, state, seconds)
    local c = self.capture
    local index = c and c.indices[item]
    if index and item.targetIcon then Output(c,index,kind,state,seconds) end
end

-- Y 是自有框体的现场回执，与 W/X、O 和输入独立。只写目录编号与相对时间。
-- 组件 1 提醒 2 光环 3 圆环 4 读条 5 时间轴 6 原生外框 7 点名预警外框。
-- 状态 1 可见 2 本层隐藏 3 父层隐藏 4 配置透明 5 到期 6 撤回/换位 7 关闭
-- 8 死亡 9 编辑 10 未分配行 11 原生未绑定 12 调度失败 13 清场 14 故障
-- 15 候补 16 条回退 17 数字更新间隔 18 同轮延后 19 同轮提前。
local function WriteDisplay(c,index,kind,state,id,slot,millis)
    local log = c.run.displays
    local rows,row = log.rows
    if #rows >= DISPLAY_LIMIT then
        log.skipped = math.min(log.skipped+1,2147483647)
        row = table.remove(rows,17)
    else row = {} end
    row[1] = math.min(Context.capture == c and Elapsed(c) or c.ms,7200000)
    row[2],row[3],row[4],row[5],row[6],row[7] = index,kind,state,Numeric(id) or 0,slot,
        math.min(7200000,math.max(0,math.floor((Numeric(millis) or 0)+.5)))
    rows[#rows+1] = row
end
function Context:RecordDisplay(c,index,kind,state,id,slot,millis)
    if c and c.run.displays and index and not pcall(WriteDisplay,c,index,kind,state,id,slot,millis) then
        c.run.displays.failed = 1
    end
end

-- W 是实战框体的状态变化，X 是提前撤销的具体计时。与 O 请求、I 输入各自限额。
-- 仅记录公开枚举和相对毫秒，不保留框体、文字、行键或单位。保留开场和最近变化。
local function FrameRow(c)
    local log = c.run.frames
    local rows, row = log.rows
    if #rows == FRAME_LIMIT then
        log.skipped = math.min(log.skipped+1,2147483647)
        row = table.remove(rows,9)
    else row = {} end
    rows[#rows+1] = row
    row[1] = math.min(Context.capture == c and Elapsed(c) or c.ms,7200000)
    return row
end

-- 原因 0 正常 1 空 2 到期 3 提前撤回 4 暂停 5 排期取消 6 规则或职责
-- 7 组件关闭 8 死亡 9 编辑 10 父层隐藏 11 重置 12 调度失败 13 离场 14 故障
-- 15 显示后仍隐藏 16 透明 17 中途恢复待信号 18 形态切换 19 匿名完成待佐证 20 变形中止。
function Context:RecordAxisFrame(c,mode,shown,visible,count,queued,why)
    if not c or not c.run.frames then return end
    local state = (((mode*2+shown)*2+visible)*7+count)*3+queued
    if state == c.frameState and why == c.frameReason then return end
    local row = FrameRow(c)
    row[2],row[3],row[4],row[5],row[6],row[7] = mode,shown,visible,count,queued,why
    c.frameState,c.frameReason = state,why
end

-- 只在首领实际切换排期状态的那次提交上标注原因。此状态不导出为回放输入。
local function WildChange(c,pull)
    if not pull.wild or Timeline.pull ~= pull then return end
    local phase = pull.phaseEvidence
    local at,ended = phase and phase.wildAt,phase and phase.wildEnded
    local forms = Timeline.linked and Timeline.linked.forms
    local last = forms and forms.lastObservation
    if at == c.wildAt and ended == c.wildEnded and last == c.beastAt then return end
    local change
    if at and at ~= c.wildAt or ended and ended ~= c.wildEnded or last and last ~= c.beastAt then
        change = 18
    elseif c.wildAt and not at then
        change = pull.wild.completed and 19 or 20
    end
    c.wildAt,c.wildEnded,c.beastAt = at,ended,last
    return change
end
local function WithdrawReason(pull,uid,why,change)
    if pull.dead and not pull.watchRaid then return 8 end
    if why then return why end
    if pull.display[pull.items.timeline] == false then return 6 end
    if change then return change end
    if Timeline.pull == pull and Timeline.records then
        for _,record in ipairs(Timeline.records) do
            if record.key == uid then
                if record.paused then return 4 end
                if record.canceled then return 5 end
                if record.due and not Context:Accepts(record.spec.who) then return 6 end
                break
            end
        end
    end
    return 3
end

function Context:RecordAxis(input, now, why)
    local c, pull = self.capture, self.pull
    local master = pull and pull.items.timeline
    if not c or not master or not c.indices[master] then return end
    local axis = c.axis
    if not axis then
        axis = {}
        c.axis = axis
        c.run.frames = {rows={},skipped=0,failed=0}
    end
    c.axisPass = (c.axisPass or 0)+1
    for _,row in ipairs(input or {}) do
        if row.uid and row.at and row.at > now then
            local old = axis[row.uid]
            if not old then
                local separate = row.category == "enrage" and pull.items.enrage or pull.items.slam
                local item = separate and separate.id == row.id and separate or master
                old = {index=c.indices[item],id=Numeric(row.id) or 0}
                axis[row.uid] = old
            end
            -- 反馈精度为毫秒，避免把同帧浮点误差当作校时。
            local due = math.floor((row.at-c.start)*1000+.5)
            if old.due ~= due or old.occurrence ~= row.occurrence then
                Output(c,old.index,old.due and 11 or 10,old.id,row.at-now)
                old.due,old.occurrence = due,row.occurrence
            end
            old.pass = c.axisPass
        end
    end
    local removed,change = nil,WildChange(c,pull)
    for uid,old in pairs(axis) do
        if old.pass ~= c.axisPass then
            local expired = old.due <= math.floor((now-c.start)*1000+.5)
            Output(c,old.index,expired and 12 or 13,old.id)
            if expired then removed = removed or 2
            else
                removed = WithdrawReason(pull,uid,why,change)
                local row = FrameRow(c)
                row[2],row[3],row[4],row[5],row[6],row[7] = 0,old.id,removed,nil,nil,nil
            end
            axis[uid] = nil
        end
    end
    return why or removed or (pull.display[master] == false and 6) or (pull.recovered and 17) or 1
end

local function TraceSubmission(ok, why, id, index, reason, seconds)
    if issecretvalue and (issecretvalue(ok) or issecretvalue(why)) then
        Output(Context.capture,index,5,reason,seconds)
        Context:Trace("submitUnknown", id, nil, index)
    else
        Output(Context.capture,index,ok and 2 or why == "throttled" and 3 or 4,reason,seconds)
        Context:Trace(ok and "submitted" or why == "throttled" and "throttled" or "rejected", id, nil, index)
    end
end

function Context:Preparation(item)
    local snapshot = self.snapshot
    local spec = snapshot and snapshot.prepare and item and snapshot.prepare[item.uid]
    local rules = spec and Sound()
    if rules and rules.CanPrepare and rules:CanPrepare(item) then return spec end
end

-- 仅在匿名新星通过持续读条复查时查询本人。两种谢幕各自注册，注册不代表实际起播。
local finaleSpells = { {1292397}, {1292407} }
local function NovaVoice(pull, sound)
    local finale = pull.items.finale
    if not (finale and sound.BindingStatus and API.Aura) then return "advance" end
    local requested, armed, issue = sound:BindingStatus(finale.uid)
    if issue or requested ~= #finaleSpells or armed ~= requested then return "advance" end
    local now, uncertain = API.Now(), false
    -- 合并查询只会返回第一条，旧的未消失时还要检查第二条的获得时间。
    for i=1,#finaleSpells do
        local mine, ends, _, _, _, _, span = API.Aura("player", finaleSpells[i], nil, true)
        if mine == nil or mine and not (ends and span and span > 0) then
            uncertain = true
        elseif mine and ends > now and now >= ends-span and now < ends-span+2 then
            return "novaQuiet"
        end
    end
    if uncertain then
        -- 受限时只用本轮排期缩短准备声，不认领点名，不撤原生、不影响明确开读。
        local list = Timeline.pull == pull and Timeline.byID and Timeline.byID[finale.id]
        local row = list and list[1]
        if row and not (row.canceled or row.paused or row.unboundDue) then
            local due = row.due and row.due <= now and row.due or row.lastDue
            if due and now >= due and now < due+2 then return "novaWarning" end
        end
    end
    return "advance"
end

function Context:Emit(item, edge, seconds, visualOnly, soundOnly, evidence, tankSlot, round)
    local pull = self.pull
    if not (pull and item and item.boss == pull.boss.boss) then
        if self.capture then self:Trace("missContext") end
        return
    end
    local index = self.capture and self.capture.indices[item]
    if pull.dead and not (pull.watchRaid and item.raidWide) or item.source == "unavailable" then
        if index and pull.dead then self:Decision(item,"dead") end
        if self.capture then self:Trace(pull.dead and "missDead" or "missUnavailable", item.id, nil, index) end
        return
    end
    local sound = Sound()
    local view = YHUD.RaidView
    local novaTone = edge == "novaTone" and item.uid == "249.1084.nova"
    local candidate = edge == "candidate" or edge == "snowHint" or novaTone
    local moveHint = edge == "moveHint"
    local veilImpact = edge == "success" and item.uid == "3052.3490.veil"
    local prepare = edge == "prepare" and soundOnly and self:Preparation(item)
    -- 开读、成功和画面跟随可能都经过这里。已单独确认的声音只允许从确认入口发出。
    local checked = pull.cueOnly and pull.cueOnly[item]
    local play = (not checked or edge == "confirmedCue" or edge == "avoidPair" or prepare)
        and not moveHint and (not candidate or novaTone) and not visualOnly
        and (prepare or edge ~= "prepare" and WantsSound(self, sound, item, edge))
    local show = view and not soundOnly and pull.display[item]
    if self.capture then
        if index and item.source ~= "timeline" and not item.visualOnly then
            self:Decision(item, play and "send" or (visualOnly or moveHint or candidate) and "silent" or "disabled")
        end
        -- Keep a provisional cue out of the rule's matched bit, including
        -- when the bounded event history can no longer retain the example.
        if candidate then
            if show and not play then self:RecordCastRoute(item, 1) end
            self:Trace("candidate", item.id, seconds, index)
        else
            self:Trace("trigger", item.id, (play and 1 or 0) + (show and 2 or 0)
                + (visualOnly and 4 or 0) + (soundOnly and 8 or 0), index)
        end
    end
    if not play and not show then
        if self.capture then self:Trace("missDisabled", item.id, nil, index) end
        return
    end
    local reason = evidence or prepare and reasons.estimate or reasons[edge] or reasons[item.source]
    local submitted, ticket
    if play then
        local ok, why
        if prepare then
            ok, why, ticket = sound:Prepare(item, prepare.text)
        else
            local raven = item == pull.items.raven and (edge == "lock" or edge == "hit")
            local mode
            if edge == "timer" or edge == "estimate" then mode = "advance"
            elseif edge == "confirmedCue" and item == pull.items.passion and evidence == reasons.candidate then
                mode = NovaVoice(pull, sound)
            end
            local groupText = item.id == 1295752 and round and YHUD:T("raid.orbGroup" .. round) or nil
            ok, why, ticket = sound:Notify(item, (novaTone or veilImpact or raven or edge == "avoidPair") and edge or item.source or edge, round, mode, groupText)
        end
        if soundOnly or novaTone then submitted = API.Public(ok) == true end
        if self.capture then pcall(TraceSubmission, ok, why, item.id, index, reason, seconds) end
    end
    if show then
        local opts = edge == "estimate" and { text = item.name } or nil
        if candidate then opts = edge == "snowHint" and { snowHint = true } or { provisional = true } end
        if moveHint then opts = { moveHint = true } end
        if veilImpact then opts = { veilImpact = true } end
        if tankSlot and item.source == "otherTank" and pull.swapObserver and pull.swapObserver.slots then
            opts = pull.swapObserver.slots[tankSlot]
        end
        local kind = (moveHint or veilImpact) and "alert" or candidate and item.key == "cocoon" and "cast" or item.kind
        if item.source ~= "otherTank" then seconds = seconds or item.duration or 3 end
        view:Show(item, kind, seconds, opts)
        if self.capture then
            Output(self.capture,index,1,reason,seconds)
            self:Trace("viewCall", item.id, seconds or 0, index)
        end
    end
    self.emitted = self.emitted + 1
    if soundOnly or novaTone then return submitted or false, ticket end
    return nil, ticket
end

function Context:Hide(item, tankSlot)
    local view = YHUD.RaidView
    if view and item then
        local visual = YHUD.RaidSettings and YHUD.RaidSettings:Visual(item, false)
        local kind = visual and visual.view or item.kind
        local other = tankSlot == 2 and item.source == "otherTank"
        local swap = other and self.pull and self.pull.swapObserver
        local second = swap and swap.slots and swap.slots[2]
        view:Hide(kind, second and second.key or other and item.uid .. ":2" or item.uid)
        if self.capture then Output(self.capture,self.capture.indices[item],6) end
        if item.key == "cocoon" and kind ~= "cast" then view:Hide("cast", item.uid) end
    end
end

local function Dispatch(owner, event, ...)
    local handler = owner.raidHandlers[event]
    if handler then
        local prior = Context.event
        Context.event = event
        YHUD:GuardRaidCall(handler, owner, event, ...)
        Context.event = prior
    end
end

local function On(owner, name, handler, filter)
    -- Named handlers retain the owner. All pulls share the protected entry.
    owner.raidHandlers = owner.raidHandlers or {}
    owner.raidHandlers[name] = type(handler) == "string" and owner[handler] or handler
    owner.DispatchRaid = Dispatch
    YUI.Event:On(name, "DispatchRaid", owner, filter or options)
end

-- 索尼娅无换坦血量监听。仅在确立唯一化身后订阅其姓名板，移除、死亡或脱战即释放。
function Context:WatchAvatarHealth(pull, unit, handler)
    if pull.avatarHealth then
        YUI.Event:Off("UNIT_HEALTH", "DispatchRaid", pull)
        pull.raidHandlers.UNIT_HEALTH = nil
    end
    pull.avatarHealth = unit
    if unit then
        On(pull, "UNIT_HEALTH", handler, {unit=unit, moduleId=YHUD.PRODUCT_ID, traceName="YHUD.Raid.Avatar"})
    end
end

-- 仅监听换坦的两个团队单位。只在单位集合变化或开关切换时重绑，结算随 pull 释放。
function Context:WatchTankHealth(pull, handler)
    local obs, tanks = pull.swapObserver, self.snapshot.otherTanks
    local first, second
    if obs.enabled then first, second = tanks[1], tanks[2] end
    if first == obs.health1 and second == obs.health2 then return end
    if obs.health1 then
        YUI.Event:Off("UNIT_HEALTH", "DispatchRaid", pull)
        pull.raidHandlers.UNIT_HEALTH = nil
    end
    obs.health1, obs.health2 = first, second
    if first then
        On(pull, "UNIT_HEALTH", handler, {units={first, second}, moduleId=YHUD.PRODUCT_ID, traceName="YHUD.Raid.Tank"})
    end
end

local function Unbind(owner)
    if not owner then return end
    if YUI.Event and YUI.Event.OffOwner then YUI.Event:OffOwner(owner) end
    if YUI.Monitor and YUI.Monitor.CancelTasks then YUI.Monitor:CancelTasks(owner) end
end

function YHUD:IsRaidFaulted()
    return Context.faulted == true
end

local function Warn()
    if YUI.Print then YUI:Print(YHUD:T("raid.panel.fault")) end
end

local function RestoreEditor()
    local ui = YHUD.DesignerUI
    if not (ui and ui.active) then return end
    if ui.designerMode == "raid" then
        ui.designerMode = "cooldown"
        if ui.modeSwitcher then ui.modeSwitcher:SetValue("cooldown", true); ui.modeSwitcher:Show() end
        if ui.toolbar then ui.toolbar:Show() end
    end
    if ui.raidEditor then ui.raidEditor:Hide(); ui.raidEditor.reopen:Hide() end
    if ui.raidPreviewInput then ui.raidPreviewInput:Hide() end
    ui.raidFullPreview, ui.raidAnimating = nil, nil
    if ui.designerMode ~= "battleground" and YHUD.View and YHUD.View.SetDesignerClassLayer then
        YHUD.View:SetDesignerClassLayer(true, false)
    end
    if ui.RefreshMonitorModules then ui:RefreshMonitorModules() end
end

local function SetFeedbackMap(map)
    local feedback = YHUD.RaidFeedback
    if not feedback or Context.feedbackMap == map then return end
    -- A UI or compression failure must never quarantine combat monitoring.
    if map and Context.feedbackMap then pcall(feedback.SetEnabled, feedback, false) end
    Context.feedbackMap = nil
    if pcall(feedback.SetEnabled, feedback, map ~= false) then Context.feedbackMap = map end
end

-- Failures in one cleanup must not skip another owner, especially when the
-- original failure happened halfway through Leave, Reset or voice refresh.
local faultSource = {ENCOUNTER_START=1, ENCOUNTER_END=2, UNIT_AURA=3, UNIT_SPELLCAST_START=4,
    UNIT_SPELLCAST_CHANNEL_START=5, UNIT_SPELLCAST_SUCCEEDED=6, PLAYER_ENTERING_WORLD=7,
    PLAYER_REGEN_ENABLED=8, INSTANCE_ENCOUNTER_ENGAGE_UNIT=9}
local function RecordFault(reason)
    -- A setup failure can precede the first pull. Keep a single diagnostic
    -- record only if the same opt-in and supported-room checks still pass.
    local room = Context.room
    if not Context.capture and room and room.raid and not room.raid.practice then
        StartCapture(Context.pull or {boss={boss=0,items={}}, unmatched=true})
    end
    if Context.capture and type(Context.capture.run.routes) == "table" then
        local routes = Context.capture.run.routes
        routes.faultSource = faultSource[Context.event] or 0
        if not (issecretvalue and issecretvalue(reason)) and type(reason) == "string" then
            local file, line = reason:sub(1,256):match("(Raid[%a_]+)%.lua%]?:(%d+):")
            routes.faultFile = ({RaidContext_Forever=1,RaidMechanics_Forever=2,RaidTimeline_Forever=3,
                RaidView=4,RaidAPI_Forever=5,RaidRules=6})[file]
            if routes.faultFile then routes.faultLine = tonumber(line) end
        end
    end
end
-- 沿用原来的停止采集顺序。只有视图清场后才能回读最后一次显隐，不伪造隐藏回执。
local function CloseFrames(c,failed)
    local view = YHUD.RaidView
    if c and (c.run.frames or c.run.displays) and view and view.CloseAxisFeedback then
        pcall(view.CloseAxisFeedback,view,c,failed)
    end
end
local function Quarantine(reason)
    pcall(RecordFault, reason)
    Context.faulted = true
    local closed = Context.capture
    pcall(FinishCapture, "fault")
    if not (issecretvalue and issecretvalue(reason)) and type(reason) == "string" then
        Context.lastError = reason
    end
    local room, pull = Context.room, Context.pull
    Context.active, Context.monitoring, Context.loading = false, false, false
    SetFeedbackMap(false)
    Context.room, Context.pull, Context.snapshot = nil, nil, nil
    Context.epoch = Context.epoch + 1
    local sound = YUI.Sound
    if sound then sound.raidFaulted = true end
    pcall(Unbind, preferences)
    pcall(Unbind, Context)
    pcall(Unbind, Context.unknown)
    Context.unknown = nil
    pcall(Unbind, pull)
    pcall(Unbind, room)
    if YUI.Monitor then pcall(YUI.Monitor.CancelTasks, YUI.Monitor, Timeline) end
    pcall(Timeline.Reset, Timeline)
    Timeline.pull, Timeline.wakeAt, Timeline.task = nil, nil, nil
    local rules = Sound()
    if rules then
        pcall(rules.Quarantine, rules)
        rules.context, rules.provider = nil, nil
    end
    if YHUD.RaidView then pcall(YHUD.RaidView.Stop, YHUD.RaidView) end
    CloseFrames(closed,true)
    if YHUD.RaidPanel then pcall(YHUD.RaidPanel.Close, YHUD.RaidPanel) end
    pcall(RestoreEditor)
    if sound and sound.SetRaidMonitorEnabled then pcall(sound.SetRaidMonitorEnabled, sound, false) end
    pcall(Warn)
end

function YHUD:GuardRaidCall(fn, ...)
    if Context.faulted then return false end
    local ok, result, detail = pcall(fn, ...)
    if not ok and not Context.faulted then
        pcall(Quarantine, result)
    end
    if Context.faulted then return false end
    return ok, result, detail
end

local function NativeChanged(pull, event, raw)
    if pull ~= Context.pull then return end
    if event == "ENCOUNTER_TIMELINE_STATE_UPDATED" then
        Timeline:NativeRefresh()
        Timeline:Update(API.Now())
        return
    end
    local id = API.Public(raw)
    if type(id) == "table" then id = id.id end
    Timeline:Native(API.Number(id), event == "ENCOUNTER_TIMELINE_EVENT_REMOVED")
end

local function TestLabel(key)
    local feedback = YHUD.RaidFeedback
    if feedback and feedback.SetTestLabel then pcall(feedback.SetTestLabel, feedback, key) end
end

local function EndEvent(pull, _, id, name, difficulty, size, success)
    if Context.pull == pull and pull.boss.practice then
        Context:Trace("testEnd", API.Number(id), API.Number(success))
        if API.Number(id) == pull.encounter then
            pull.encounter, pull.encounterName = nil, nil
            if Context.ResetTestCasts then Context:ResetTestCasts(pull) end
            local view = YHUD.RaidView
            if view and view.SetPracticeTarget then pcall(view.SetPracticeTarget, view, false) end
            TestLabel("testListen")
        end
        return
    end
    if Context.pull == pull and API.Number(id) == pull.boss.boss then
        local closed = Context.capture
        pcall(FinishCapture, "unknown", success, size)
        Context:EndPull(false,closed)
    end
end

-- A supported raid may announce a hidden or not-yet-catalogued encounter.
-- Keep it separate from the alert engine. Never guess the nearest boss or
-- promote the diagnostic start to a confirmed pull or timer origin.
local function EndUnknown(result, success, size)
    local owner = Context.unknown
    if not owner then return end
    Context.unknown = nil
    pcall(FinishCapture, result, success, size)
    Unbind(owner)
end
local function UnknownEnded(owner, _, raw, _, _, size, success)
    if owner ~= Context.unknown then return end
    local id = ObservedID(raw)
    if owner.id and id and owner.id ~= id then return end
    local run = Context.capture and Context.capture.run
    if run and run.map == 3052 and not owner.id and id then
        run.observedBoss = id
        TrimHistory(Context.captureLog.pulls, run)
    end
    EndUnknown("unknown", success, size)
    -- 战斗中重载可能错过进本预热，且脱战兜底已随本场撤销。
    local view = YHUD.RaidView
    if view and view.prewarmPending and view.RetryPrewarm then view:RetryPrewarm() end
end
local function ObserveUnknown(room, id, size, recovered)
    if not room or room.raid.practice or Context.pull or not Context.monitoring then return end
    id = ObservedID(id)
    local prior = Context.unknown
    if prior then
        if room.map ~= 3052 or recovered or not id or prior.id == id then return end
        -- A different confirmed start supersedes a missed end. Never merge two bosses.
        EndUnknown("unknown")
    end
    local owner = {boss={boss=0, items={}}, id=id, unmatched=true, recovered=recovered}
    if not pcall(StartCapture, owner, size) or not Context.capture then return end
    Context.unknown = owner
    Context:Trace("unmatched", id, size, recovered and 1 or 0)
    On(owner, "ENCOUNTER_END", UnknownEnded)
    if Context.ObserveUnknownCasts then Context:ObserveUnknownCasts(owner, On) end
end

local function RefreshDeadlines(pull)
    if Context.pull == pull then
        if Context.capture then pcall(CaptureSettings, pull, true) end
        if Timeline.pull then
            Timeline:ReadLeads()
            Timeline:Update(API.Now())
        end
    end
end

function Context:EndPull(leaving,closed)
    local pull = self.pull
    if not pull then return end
    closed = closed or self.capture
    if self.capture then pcall(FinishCapture, leaving and "left" or "unknown") end
    self.pull = nil
    Unbind(pull)
    Timeline:Reset()
    -- 留在副本时下方广播的新 epoch 会在 SetContext 内清场，避免同帧清两次。
    if (leaving or not self.room) and YHUD.RaidView then YHUD.RaidView:Reset() end
    self.epoch = self.epoch + 1
    if not leaving then Broadcast(self, true) end
    CloseFrames(closed)
end

local START_GRACE = 2
function Context:BeginPull(id, recovering, size)
    local room = self.room
    if not room then return end
    local boss = id and Catalog:GetBoss(id)
    if not boss or boss.map ~= room.map then
        if self.pull and room.map == 3052 and not recovering and not boss and ObservedID(id) then
            self:EndPull()
        end
        ObserveUnknown(room, id, size, recovering)
        return
    end
    EndUnknown("unknown")
    local prior, replace = self.pull
    if prior and prior.boss == boss then
        -- 恢复并没有开战时钟。正式开始可接管它，但恢复、重复开始不能重置正式场次。
        -- 漏结算时还需有脱战边沿，单凭开战已过多久不切场。
        if recovering or boss.practice then return end
        local elapsed = API.Now() - prior.openedAt
        if not prior.recovered and (not prior.regenChecks or elapsed < START_GRACE) then return end
        local closed = self.capture
        if closed then
            if prior.recovered and elapsed < START_GRACE and self.emitted == closed.emitted then
                replace = closed.run
            end
            pcall(FinishCapture, "unknown")
        end
        self:EndPull(true, closed)
    elseif prior then
        self:EndPull(true)
    end
    if room.recoverPending then
        room.recoverPending = nil
        if YUI.Monitor and YUI.Monitor.CancelTask then YUI.Monitor:CancelTask(room, "raid.recover") end
    end
    self.epoch = self.epoch + 1
    self.starts = self.starts + 1
    local pull = { epoch = self.epoch, boss = boss, items = {}, display = {}, recovered = recovering, openedAt = API.Now() }
    -- 只在开战或恢复时检查，随本场释放。无法确认加载时沿用原点名。
    local loaded = YUI.API and YUI.API.System and YUI.API.System.IsAddOnLoadedSafe
    if loaded and not boss.practice then
        pull.hasBossMod = loaded("DBM-Core") or loaded("BigWigs")
    end
    self.pull = pull
    pcall(StartCapture, pull, size, replace)
    pull.dead = API.Dead()
    pull.watchRaid = not boss.practice
    for _, item in ipairs(boss.items) do pull.items[item.key] = item end
    On(pull, "ENCOUNTER_END", EndEvent)
    if self.capture then On(pull, "YUI_SOUND_BINDING_STATUS_CHANGED", BindingChanged) end
    Broadcast(self, true)
    if self.pull ~= pull then return end
    if boss.practice and boss.probe then return end
    local origin
    if not recovering then origin = pull.openedAt end
    Timeline:Begin(pull, origin)
    if self.pull ~= pull then return end
    if not boss.practice and (Timeline.pull or self.capture) then
        On(pull, "YUI_SOUND_RULES_CHANGED", RefreshDeadlines)
    end
    if Timeline.pull and not boss.practice then
        On(pull, "ENCOUNTER_TIMELINE_EVENT_ADDED", NativeChanged)
        On(pull, "ENCOUNTER_TIMELINE_EVENT_REMOVED", NativeChanged)
        On(pull, "ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED", NativeChanged)
        On(pull, "ENCOUNTER_TIMELINE_STATE_UPDATED", NativeChanged)
    end
    if self.AttachMechanics then self:AttachMechanics(pull, On) end
end

-- Resolve only within the current instance. An active fight can lack boss
-- frames, and the encounter title need not equal the actor's localized name.
local recoveryUnits = { "boss1", "boss2", "boss3", "boss4", "boss5", "target", "focus", "softenemy" }
local function MatchBoss(bosses, unit)
    local npc = API.NPC and API.NPC(unit)
    local name = API.Name(unit)
    for _, boss in ipairs(bosses) do
        if npc and npc == boss.npc or name and name == boss.name and not (npc and boss.npc) then
            return boss.boss
        end
    end
end

-- Recover only from a confirmed encounter. Never start a pull clock at reload.
local function Recover(room)
    if room ~= Context.room or Context.pull or API.InProgress() ~= true then return end
    if room.map == 3052 and Context.unknown and Context.unknown.id then return end
    local bosses = room.raid.bosses
    if #bosses == 1 then Context:BeginPull(bosses[1].boss, true); return end
    for i, unit in ipairs(recoveryUnits) do
        if i <= 5 or API.HostileBoss and API.HostileBoss(unit) then
            local id = MatchBoss(bosses, unit)
            if id then Context:BeginPull(id, true); return end
        end
    end
    ObserveUnknown(room, nil, nil, true)
end

-- 玩家脱战可能早于团队结算。只在本场补查，后续不重复刷新名单、声音和画面。
local regenDelays = { 1, 3, 6 }
local ScheduledRecheck
local function Recheck(owner, key)
    local room = Context.room
    if not room then return end
    if key == "raid.regen" then
        -- 正常结算会随本场撤销兜底。即使旧回调已经出队，也不能结算下一场。
        if owner ~= (Context.pull or Context.unknown or room) then return end
        if owner ~= room then
            if API.InProgress() == false then
                if Context.pull then Context:EndPull(); return end
                EndUnknown("unknown")
            else
                owner.regenChecks = owner.regenChecks + 1
                local delay = regenDelays[owner.regenChecks]
                if delay and YUI.Monitor and YUI.Monitor.ScheduleTask then
                    YUI.Monitor:ScheduleTask(owner, key, API.Now() + delay, ScheduledRecheck)
                end
                if owner.regenChecks > 1 then return end
            end
        end
    elseif owner ~= room then return
    elseif key == "raid.roster" then room.rosterPending = nil
    elseif key == "raid.recover" then
        if not room.recoverPending then return end
        room.recoverPending = nil
        Recover(room)
        if Context.pull or Context.room ~= room then return end
    end
    -- 结算后的限制切换和首领框消失只核对阵容。未知首领没有声画上下文。
    local refresh = key ~= "raid.roster"
    local snapshot = Context.snapshot
    Broadcast(Context, refresh and Context.pull ~= nil, key == "raid.roster")
    local view = YHUD.RaidView
    if refresh and not Context.pull and snapshot == Context.snapshot and view and view.RetryPrewarm then
        view:RetryPrewarm()
    end
end

ScheduledRecheck = function(owner, key)
    YHUD:GuardRaidCall(Recheck, owner, key)
end

local function Schedule(room, key, delay)
    if room ~= Context.room or Context.faulted then return end
    local owner = room
    if key == "raid.regen" then
        owner = Context.pull or Context.unknown or room
        if owner == room and not (YHUD.RaidView and YHUD.RaidView.prewarmPending) then return end
        if owner ~= room then owner.regenChecks = 0 end
    elseif key == "raid.recover" then
        room.recoverPending = true
    end
    if YUI.Monitor and YUI.Monitor.ScheduleTask then
        if YUI.Monitor:ScheduleTask(owner, key, API.Now() + delay, ScheduledRecheck) then return end
    end
    if key ~= "raid.restriction" then Recheck(owner, key) end
end

local function InstanceEvent(room, event)
    if Context.room ~= room then return end
    if event == "PLAYER_REGEN_ENABLED" then
        Schedule(room, "raid.regen", 0.35)
    elseif event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
        if not Context.pull then Schedule(room, "raid.recover", 0.2) end
    elseif event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        local pull = Context.pull
        if pull then
            local wasDead = pull.dead
            pull.dead = event == "PLAYER_DEAD" or API.Dead()
            if Context.capture then Context:Trace("dead", nil, pull.dead and 1 or 0) end
            if pull.dead and pull.boss.map == 2981 and Context.ClearHyjalCasts then Context:ClearHyjalCasts(pull) end
            if pull.dead and pull.diseaseAt then
                YUI.Monitor:CancelTask(pull, "raid.disease")
                pull.diseaseAt = nil
            end
            if pull.dead and pull.charmedPeer then
                YUI.Monitor:CancelTask(pull, "raid.attraction")
                pull.charmedPeer, pull.charmAt = nil, nil
            end
            if pull.dead then pull.ravenAt, pull.ravenSource = nil, nil end
            if pull.dead and pull.units then
                for _, r in pairs(pull.units) do r.stoppedAt = nil end
            end
            if pull.dead and pull.deep and pull.deep.sonya then Context:ClearSonyaCasts(pull) end
            if pull.field and (pull.dead or wasDead) then YHUD.RaidField.Reset(pull) end
            if pull.dead and pull.deep then
                pull.deep.pulseUnit, pull.deep.pulsePair = nil, nil
                if pull.deep.orbReads then pull.deep.orbReads = {} end
            end
            -- 旁观时也可能收到新的开读，复活前再撤掉其个人复查。重复存活通知不动新条。
            if (pull.dead or wasDead) and Context.ResetRaidTargets then Context:ResetRaidTargets(pull) end
            if pull.dead and YHUD.RaidView then YHUD.RaidView:Reset() end
        end
        Broadcast(Context, true)
    else
        -- Revoke a lost or unreadable rank before another cue can be queued.
        -- Ordinary members and tank scans wait for the first pending deadline.
        local snapshot = Context.snapshot
        if snapshot and snapshot.rank then UpdateRank(snapshot, API.PlayerRank()) end
        local pull = Context.pull
        if pull and pull.swapObserver and snapshot and event ~= "ADDON_RESTRICTION_STATE_CHANGED" then
            -- 原生获得音也绑定在团队位置上。只复查已绑定的位置，失效时同步撤销声音与界面。
            -- 新成员仍等名单合并后再加入，不在这里扫描全团。
            local retained
            local prior = snapshot.heldSound or snapshot.otherTanks
            local current, revoke, eligible
            if prior[2] then
                -- 后面的位置可能才是原来的副坦，先比完再撤。只有一位时不需要临时名单。
                current = {}
                for _, unit in ipairs(prior) do
                    revoke, eligible = API.TankDisqualified(unit, current, room.tankOwners)
                    if revoke then current[unit] = false else current[unit] = eligible end
                end
            end
            for i, unit in ipairs(prior) do
                if current then revoke, eligible = current[unit] == false, current[unit]
                else revoke, eligible = API.TankDisqualified(unit) end
                if not eligible then
                    for index, slot in ipairs(pull.swapObserver.slots) do
                        if slot.token == unit then Context:ClearTank(pull.swapObserver, 32, index) end
                    end
                    if revoke and room.tankOwners then room.tankOwners[unit] = false end
                    if revoke and not retained then
                        retained = {}
                        for j = 1, i-1 do retained[j] = prior[j] end
                    elseif not revoke and retained then retained[#retained+1] = unit end
                elseif retained then retained[#retained+1] = unit end
            end
            local sound = retained and Sound()
            if sound then
                -- 旧栏位暂时留空，不能把第二位提前移到第一位。完整名单恢复时即使位置相同也要重绑。
                local limited = {}
                for key, value in pairs(snapshot) do limited[key] = value end
                limited.otherTanks, limited.heldSound = retained, nil
                snapshot.heldSound = retained
                Context.publishing = true
                sound:SetContext(limited)
                Context.publishing = nil
            end
        end
        if event == "ADDON_RESTRICTION_STATE_CHANGED" then
            Schedule(room, "raid.restriction", 0.10)
        elseif not room.rosterPending then
            room.rosterPending = true
            Schedule(room, "raid.roster", 0.12)
        end
    end
end

local roomEvents = {
    "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM", "PLAYER_REGEN_ENABLED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
    "ADDON_RESTRICTION_STATE_CHANGED",
}

function Context:Leave()
    if not self.room then return end
    EndUnknown("left")
    self:EndPull(true)
    Unbind(self.room)
    self.room, self.snapshot = nil, nil
    self.epoch = self.epoch + 1
    Publish(nil)
end

-- Nonpersistent, manual and bounded. Do not assume that a low-level
-- dungeon sends ENCOUNTER_START or exposes a boss unit.
local function IsStockade(map, kind)
    return map == 34 and kind == "party" and Catalog.StockadeEnabled and Catalog:StockadeEnabled()
end

function Context:StockadeAction()
    if not self.monitoring or self.faulted or self.loading then return end
    local map, _, kind = API.Map()
    if not IsStockade(map, kind) then return end
    if self.pull and self.pull.boss.practice then return "testStop" end
    if not self.room and not API.Dead() then return "testRun" end
end

local function FinishTest(room)
    if room ~= Context.room or not room.raid.practice then return end
    pcall(FinishCapture, "test")
    Context:Leave()
    TestLabel("test")
    local feedback = YHUD.RaidFeedback
    if feedback and feedback.RefreshTest then pcall(feedback.RefreshTest, feedback) end
end

local function TestDeadline(room)
    YHUD:GuardRaidCall(FinishTest, room)
end

local function ArmTest(room)
    local deadline = API.Now() + 90
    if YUI.Monitor and YUI.Monitor.ScheduleTask and
        YUI.Monitor:ScheduleTask(room, "raid.stockade", deadline, TestDeadline) then
        room.testDeadline = deadline
        return true
    end
end

local function TestEncounter(pull, id, name, size)
    if not id or pull.encounter == id then return end
    Context:Trace("testEncounter", id, API.Number(size))
    local room = Context.room
    for _, encounter in pairs(pull.boss.creatures) do
        if id == encounter then
            if pull.encounter and Context.ResetTestCasts then Context:ResetTestCasts(pull) end
            pull.encounter = id
            name = API.Public(name)
            pull.encounterName = type(name)=="string" and name~="" and name or nil
            -- Replace the same owned deadline once. A late pull gets a full
            -- observation window, but repeated starts cannot keep it alive.
            if not room.extended and ArmTest(room) then
                room.extended = true
                Context:Trace("testWindow", id, 90)
            end
            TestLabel("testLive")
            if Context.CheckStockadeBuff then Context:CheckStockadeBuff(pull) end
            return
        end
    end
end

function Context:RunStockadeAction(action, probe)
    if not action or self:StockadeAction() ~= action then return end
    if action == "testStop" then FinishTest(self.room); return true end
    local map, difficulty = API.Map()
    local raid = Catalog:Stockade(probe)
    local room = { map = map, difficulty = difficulty, raid = raid }
    if not ArmTest(room) then return end
    self.room = room
    On(room, "PLAYER_DEAD", TestDeadline)
    self:BeginPull(raid.bosses[1].boss, false)
    local pull = self.pull
    if not pull then self:Leave(); return end
    if raid.probe then
        TestLabel("testListen")
        return true
    end
    self:Trace("testSample")
    self:Emit(pull.items.testStart, "derived", 3)
    self:Emit(pull.items.testAura, "derived", 6, true)
    TestLabel("testListen")
    if self.CheckStockadeBuff then self:CheckStockadeBuff(pull) end
    return true
end

function Context:Reconcile(reopening)
    if not self.monitoring or self.loading then return end
    local map, difficulty, kind = API.Map()
    if self.room and self.room.map == map and self.room.difficulty == difficulty then
        Broadcast(self, false)
        return
    end
    self:Leave()
    local raid = map and Catalog:GetRaid(map)
    -- The Stockade launcher starts the test and stays available for export
    -- after its temporary room has ended. A normal raid lasts between pulls.
    local supported = raid and not raid.practice or IsStockade(map, kind)
    SetFeedbackMap(supported and map or false)
    if not raid or raid.practice then return end
    self.epoch = self.epoch + 1
    local room = { map = map, difficulty = difficulty, raid = raid }
    self.room = room
    for _, event in ipairs(roomEvents) do On(room, event, InstanceEvent) end
    -- BeginPull already publishes the full snapshot on a confirmed recovery.
    if reopening then Recover(room) end
    if self.room == room and not self.pull then
        Broadcast(self, true)
        Schedule(room, "raid.recover", 0.35)
    end
end

function Context:World(event, raw, name, difficulty, size)
    if event == "PLAYER_LEAVING_WORLD" then
        self.loading = true
        SetFeedbackMap(false)
        self:Leave()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then self.loading = false end
    self:Reconcile()
    if event == "ENCOUNTER_START" then
        if self.pull and self.pull.boss.practice then
            TestEncounter(self.pull, API.Number(raw), name, size)
        else
            self:BeginPull(API.Number(raw), false, size)
        end
    end
end

-- While muted only the settings listener remains. Keep the catalog available
-- to both editors, and use the normal recovery rules for an in-progress fight.
local function ApplyEnabled(_, event)
    if not Context.active then return end
    local sound = YUI.Sound
    local enabled = sound and sound.IsRaidMonitorEnabled and sound:IsRaidMonitorEnabled() == true or false
    local previous = Context.monitoring
    if previous == enabled then
        if event == "YUI_SOUND_PREFERENCES_CHANGED" and Context.capture and Context.pull then
            pcall(CaptureSettings, Context.pull, true)
        end
        return
    end
    Context.monitoring, Context.loading = enabled, false
    if enabled then
        On(Context, "PLAYER_ENTERING_WORLD", "World")
        On(Context, "PLAYER_LEAVING_WORLD", "World")
        On(Context, "ZONE_CHANGED_NEW_AREA", "World")
        On(Context, "ENCOUNTER_START", "World")
        Context:Reconcile(previous == false)
    else
        SetFeedbackMap(false)
        Context:Leave()
        Unbind(Context)
    end
    return true
end

function Context:RefreshSettings()
    if self.active and not ApplyEnabled() and self.room then
        if self.capture then self.capture.configured = false end
        if self.pull then
            Timeline:ReadLeads()
            local view = YHUD.RaidView
            if view and view.RetryPrewarm then view.prewarmPending = true end
        end
        Broadcast(self, true)
    end
end

function Context:Enable()
    if self.faulted or self.active or not YUI.Event then return end
    self:RegisterProvider()
    if self.faulted then return end
    self.active = true
    On(preferences, "YUI_SOUND_PREFERENCES_CHANGED", ApplyEnabled)
    ApplyEnabled()
end

function Context:Stop()
    self.active, self.monitoring = false, nil
    SetFeedbackMap(false)
    Unbind(preferences)
    self:Leave()
    Unbind(self)
    local sound = Sound()
    if sound then sound:StopPreview(); sound:SetProvider(nil) end
    if YHUD.RaidView then YHUD.RaidView:Stop() end
end

-- 海山采样只消费当前遭遇已有的公开观察。S 行与 E/I 明细分开计量，
-- 按观察项及变化类型各留首末例，后续只改末例和累计值。关联键仅存活一场。
do
    local MAX, LIMIT, UNKNOWN = 2147483647, 256, -2147483647
    local secret = _G.issecretvalue
    local phases = {
        [3345]={1263086}, [3341]={1271351,1271352,1270650,1286114,1271632,1288388,1270651,1293989},
        [3342]={1293889,1288548}, [3343]={1294274,1294270,1285990},
        [3347]={1289145,1289129,1289137,1289136}, [3348]={1315237,1270643,1270648},
    }
    local auras = {
        [3346]={1289435,1289434}, [3341]={1271351,1271414,1271352,1294914},
        [3344]={1258572}, [3348]={1315237,1270810}, [3339]={1313330,1291383}, [3349]={1269603},
    }
    local casts = {
        [3345]={1263086,1263726},
        [3338]={1306438,1271848}, [3346]={1269546,1270498,1289434}, [3341]={1271414,1294914},
        [3342]={1289916,1286043}, [3347]={1289129,1280472,1280634}, [3348]={1270643,1270648,1296416},
        [3339]={1291107,1291088,1291080,1291019,1291383},
    }
    local competition = { [3345]=1263086, [3346]=1269546, [3342]=1289916, [3347]=1289129, [3339]=1291107 }
    local targets = { [3338]=1271848, [3342]=1289916 }
    local events = { UNIT_SPELLCAST_START=11, UNIT_SPELLCAST_CHANNEL_START=12,
        UNIT_SPELLCAST_SUCCEEDED=13, UNIT_SPELLCAST_FAILED=14, UNIT_SPELLCAST_INTERRUPTED=15,
        UNIT_SPELLCAST_STOP=16, UNIT_SPELLCAST_CHANNEL_STOP=17 }
    local units, peers, plates = {target=6,softenemy=7,focus=8,targettarget=9}, {}, {}
    for i=1,5 do units["boss"..i]=i end
    for i=1,40 do peers["raid"..i],plates["nameplate"..i]=i,true end
    local function index(groups)
        for boss, ids in pairs(groups) do
            local set = {}
            for _,id in ipairs(ids) do set[id] = true end
            groups[boss] = set
        end
    end
    index(phases)
    index(auras)
    index(casts)

    local function public(v)
        if secret and secret(v) then return nil end
        return v
    end
    local function integer(v)
        local n = Numeric(v)
        if n and n >= 0 and n <= MAX and n%1 == 0 then return n end
    end
    local function field(v)
        if secret and secret(v) then return -1 end
        return integer(v) or -2
    end
    local function state(v)
        if secret and secret(v) then return -1 end
        if v == true or v == 1 then return 1 end
        if v == false or v == 0 then return 0 end
        return v == -1 and -1 or -2
    end
    local function millis(v)
        local n = Numeric(v)
        return n and math.abs(n) <= 7200 and math.floor(n*1000+.5) or UNKNOWN
    end
    -- 只保留最近的关联键。序号单调递增，淘汰后不会将旧序号分给新施法。
    local function assignOrdinal(keys, v)
        local byKey = keys.byKey
        if byKey[v] then return byKey[v] end
        local slot = keys.n%128+1
        if keys[slot] then byKey[keys[slot]] = nil end
        keys.n = keys.n + 1
        keys[slot],byKey[v] = v,keys.n
        return keys.n
    end
    local function ordinal(keys, v)
        v = public(v)
        if (type(v) ~= "string" or #v == 0 or #v > 128) and not integer(v) then return -2 end
        return assignOrdinal(keys, v)
    end
    -- 事件、回读和专项记录共享本场序号。标识可以是字符串，不能转数字或原样落盘。
    function Context:CaptureBar(c, raw, missing)
        if secret and secret(raw) then return -1 end
        if raw == nil then return missing end
        if type(raw) == "number" then
            if raw ~= raw or math.abs(raw) == math.huge then return -3 end
        elseif type(raw) ~= "string" or #raw == 0 or #raw > 128 then return -3 end
        if not c.bars then c.bars = {n=0,byKey={}} end
        return assignOrdinal(c.bars, raw)
    end
    local function actor(s, guid)
        guid = public(guid)
        if type(guid) ~= "string" or not guid:match("^Creature%-") then return -2 end
        return ordinal(s.actors, guid)
    end
    local function session(c)
        if not c.study then
            c.study = { groups={}, slots={}, auras={}, actors={n=0,byKey={}}, tokens={n=0,byKey={}}, pending={}, npc={}, targets={} }
            c.run.samples = {}
        end
        return c.study
    end
    -- S,1,相对毫秒,观察编号,类型,累计次数,九个按类型定义的整数。序号只表示本场相等。
    local function save(c, ms, id, code, lane, v1,v2,v3,v4,v5,v6,v7,v8,v9)
        local rows, groups = c.run.samples, c.study.groups
        local key = (id*100+code)*100+(lane or 0)
        local row = groups[key]
        local n = row and row[4]+1 or 1
        -- 后 64 格留给新状态。没有第二格时原位更新，不能在首例冻结累计值。
        if not row or n == 2 and #rows < LIMIT-64 then
            local slot = #rows+1
            if #rows >= LIMIT then
                c.run.overflow = math.min(MAX,(c.run.overflow or 0)+1)
                -- 极端多种状态轮换末段，回收旧索引，不让新来源永久失采。
                local study = c.study
                study.tail = (study.tail or 0)%64+1
                slot = LIMIT-64+study.tail
                local old = study.slots[slot]
                if groups[old] == rows[slot] then groups[old] = nil end
                row = rows[slot]
            else
                row = {}
            end
            rows[slot],groups[key],c.study.slots[slot] = row,row,key
        end
        row[1],row[2],row[3],row[4] = math.min(ms,7200000),id,code,math.min(n,65535)
        row[5],row[6],row[7],row[8],row[9] = v1 or -2,v2 or -2,v3 or -2,v4 or -2,v5 or -2
        row[10],row[11],row[12],row[13] = v6 or -2,v7 or -2,v8 or -2,v9 or -2
    end
    local function record(fn,...)
        local c = Context.capture
        if not c or not Context.monitoring or not Context.pull or not Context.pull.boss or Context.faulted or c.unmatched
            or type(c.run) ~= "table"
            or c.run.map ~= 2981 or c.run.boss ~= Context.pull.boss.boss then return end
        if not pcall(fn,c,c.run.boss,...) then c.run.invalid = math.min((Numeric(c.run.invalid) or 0)+1,65535) end
    end
    local function phase(c,boss,id,code,value)
        id,code = integer(id),integer(code)
        if not phases[boss] or not phases[boss][id] or not code or code < 1 or code > 6 then return end
        session(c)
        save(c,Elapsed(c),id,code,nil,millis(value))
    end
    function Context:PhaseSample(...) record(phase,...) end
    local clock = {forecast=7,timeHit=8,timeStale=9}
    local function timing(c,boss,tag,id,value,round)
        session(c)
        save(c,Elapsed(c),id,clock[tag],nil,millis(value),field(round))
    end
    function SampleTimeline(tag,id,value,round)
        if clock[tag] then record(timing,tag,id,value,round) end
    end

    -- 对公开中断分开累计有无可配对的开读。缺号时只在同一怪物、同一条
    -- 得到互证后列为配对样本，不回填原事件法术号，也不修改机制状态。
    local interruptible = { [3346]=1269546, [3347]=1280634 }
    local function interrupt(c,s,ms,id,topic,edge,slot,who,token,bar,raw)
        if edge == 11 or edge == 12 then
            if topic ~= id then return end
            local start = s.opening
            if not start then start = {}; s.opening = start end
            start.ms,start.actor,start.token,start.bar,start.slot = ms,who,token,bar,slot
        elseif edge%10 == 5 then
            local start = s.opening
            local hasToken = start and token > 0 and start.token > 0
            local hasBar = start and bar >= 0 and start.bar >= 0
            local match = start and who > 0 and start.actor == who and ms-start.ms <= 30000
                and (hasToken or hasBar) and (not hasToken or token == start.token)
                and (not hasBar or bar == start.bar) and (raw <= 0 or raw == id)
            if match or topic == id then
                save(c,ms,id,match and 19 or 20,nil,raw,who,token,bar,match and start.ms,match and start.slot)
            end
        end
    end
    local function cast(c,boss,event,unit,id,token,bar,guid,readID,readBar,length,retry,target,interrupted)
        unit = public(unit)
        local edge,slot = events[public(event)],units[unit]
        if not slot and plates[unit] then slot = 10 + tonumber(unit:sub(10)) end
        local tracked = casts[boss]
        if not tracked or not edge or not slot then return end
        local raw,read = field(id),field(readID)
        local topic = tracked[raw] and raw or tracked[read] and read
        if public(retry) then edge=18
        elseif state(interrupted)==1 then edge=15 end
        if not topic then
            topic = competition[boss]
            if not topic then return end
            -- 未知条、其他公开条分别保留，绝不把观察项当作读条身份。
            edge = edge + ((raw > 0 or read > 0) and 20 or 10)
        end
        local s,ms = session(c),Elapsed(c)
        local original,current = Context:CaptureBar(c,bar,-2),Context:CaptureBar(c,readBar,-2)
        local who,castKey = actor(s,guid),ordinal(s.tokens,token)
        if interruptible[boss] and (who > 0 or edge%10 == 5) then
            interrupt(c,s,ms,interruptible[boss],topic,edge,slot,who,castKey,original,raw)
        end
        -- 延迟复核分别保留同条、条号变化、无法核对三种结果。
        local lane = 0
        if edge%10 == 8 then lane = (original < 0 or current < 0) and 1 or original == current and 2 or 3 end
        -- 匿名姓名板、目标和首领栏各自累计，观察槽位只标来源，不代表怪物身份。
        if who < 0 then lane = lane + (slot > 10 and 12 or slot > 5 and 8 or 4) end
        save(c,ms,topic,edge,lane,raw,who,castKey,original,
            read,current,millis(length),state(target),slot)
    end
    function Context:SampleCast(...) record(cast,...) end
    -- 同波只表示五秒内同时观察到。先看到姓名板时仅在内存中短暂保留候选，
    -- 不落盘玩家、单位名或 GUID，也不把本人的荆棘作为救人证据。
    local function paired(c,s,ms,npc,which)
        local lane = npc < 0 and 17 or s.npc[npc]
        if not lane then
            s.kinds = (s.kinds or 0)+1
            lane = math.min(s.kinds,16)
            if lane < 16 then s.npc[npc] = lane end
        end
        save(c,ms,1271000,56,lane,npc,which,s.wave,ms-s.waveAt,lane == 16 and 1 or 0)
    end
    local function trapped(c,s,ms)
        if not s.waveAt or ms-s.waveAt > 5000 then
            s.wave, s.waveAt = (s.wave or 0)+1, ms
            for _,p in ipairs(s.pending) do
                if ms-p[1] <= 5000 then paired(c,s,p[1],p[2],p[3]) end
                p[1] = -6000
            end
        end
        save(c,ms,1271000,55,nil,s.wave)
    end
    local function aura(c,boss,unit,id,verdict,data)
        unit,id = public(unit),integer(id)
        local peer = boss == 3348 and id == 1271000 and peers[unit]
        if not peer and (unit ~= "player" or not ((c.personal and c.personal[id]) or (auras[boss] and auras[boss][id]))) then return end
        local s, status = session(c),state(verdict)
        local key = peer or id
        local old = s.auras[key]
        data = public(data)
        local stacks,expiry,instance = -2
        if status == 1 and type(data) == "table" then
            stacks,expiry,instance = field(data.applications),Numeric(data.expirationTime),integer(data.auraInstanceID)
        end
        if old and old.status == status and old.stacks == stacks and old.expiry == expiry and old.instance == instance then return end
        local code
        if status < 0 then code = status == -1 and 47 or 48
        elseif status == 0 then code = old and old.status == 1 and 45 or 49
        elseif not old or old.status ~= 1 then code = 40
        elseif instance and old.instance and old.instance ~= instance then code = 46
        elseif stacks < 0 or old.stacks < 0 then code = 44
        elseif stacks > old.stacks then code = 41
        elseif stacks < old.stacks then code = 42
        elseif expiry and old.expiry and expiry > old.expiry then code = 43
        else code = 44 end
        if peer then
            if code == 40 or code == 46 then trapped(c,s,Elapsed(c))
            elseif code == 47 or code == 48 then save(c,Elapsed(c),id,code,1,nil,nil,nil,nil,2) end
        else
            local ms = Elapsed(c)
            save(c,ms,id,code,nil,stacks,old and old.stacks,
                expiry and expiry > 0 and millis(expiry-c.start-ms/1000) or UNKNOWN,old and old.status,id == 1271000 and 1 or nil)
        end
        if not old then old = {}; s.auras[key] = old end
        old.status, old.stacks, old.expiry, old.instance = status,stacks,expiry,instance
    end
    function Context:SampleAura(...) record(aura,...) end

    local function signal(c,boss,kind,unit,value,guid)
        kind,unit,guid = public(kind),public(unit),public(guid)
        local slot = units[unit]
        if kind == "plate" and boss == 3348 and plates[unit] then
            local npc = field(value)
            if npc == 0 or guid and (type(guid) ~= "string" or not guid:match("^Creature%-")) then return end
            local s,ms = session(c),Elapsed(c)
            local which = actor(s,guid)
            if s.waveAt and ms-s.waveAt <= 5000 then paired(c,s,ms,npc,which)
            else
                s.nextPlate = (s.nextPlate or 0)%16+1
                local p = s.pending[s.nextPlate]
                if not p then p = {}; s.pending[s.nextPlate] = p end
                p[1],p[2],p[3] = ms,npc,which
            end
        elseif slot and slot <= 5 then
            if kind == "target" and targets[boss] then
                local s,v = session(c),state(value)
                local who = actor(s,guid)
                local old = s.targets[slot]
                if old and old.who == who and old.v == v then return end
                if not old then old = {}; s.targets[slot] = old end
                local prior = old.who == who and old.v or -2
                old.who,old.v = who,v
                save(c,Elapsed(c),targets[boss],v == 1 and 50 or v == 0 and 51 or 52,
                    prior == 1 and 1 or 0,prior,who,slot,v)
            elseif kind == "model" and boss == 3348 then
                local s = session(c)
                save(c,Elapsed(c),1270643,53,nil,slot,actor(s,guid))
            elseif kind == "phase" and competition[boss] then
                local s = session(c)
                save(c,Elapsed(c),competition[boss],54,nil,field(value),actor(s,guid),slot)
            end
        end
    end
    function Context:SampleSignal(...) record(signal,...) end

    -- U 记录新增光环、模型变化、喊话时刻、合格板和配对结果。沿用已读到的公开值，
    -- 不再查单位。记录同毫秒已有的 I 行数，回放时恢复先后，不能拿框体变化反推输入。
    local function validWild(edge,slot,id,span,left,npc,who,form)
        if edge == 22 then
            return slot == 10 and id == 0 and span == 0 and left == 0 and npc == 0 and who == 0 and form == -2
        elseif edge == 23 or edge == 24 then
            return slot and slot >= 11 and slot <= 50 and id == 0 and span == 0
                and (npc == 0 or npc == 256654) and who and who <= 128 and (npc ~= 0 or who == 0)
                and (edge == 23 and form == -2 and left == 0 or edge == 24 and
                    (form == 0 and left == 0 or form == 1 and npc == 256654 and left and left > 0 and left <= 3200))
        end
        if not (slot and id and span and left and npc and who and form)
            or who > 128 or (npc ~= 0 and npc ~= 250079 and npc ~= 256466)
            or (npc == 0 and who ~= 0) or span > 7200000 or left > 7200000 then return false end
        if edge == 21 then
            return slot == 1 and id == 0 and span == 0 and left == 0 and (form == -2 or form == 0 or form == 1)
        end
        if edge ~= 20 or form ~= -2 then return false end
        if slot == 1 then
            return id == 1269150 or id == 1268774 or id == 1268815 or id == 1268826 or id == 1269047 and npc == 250079
        end
        return (slot == 10 or slot >= 51 and slot <= 90) and (id == 1327369 or id == 1269603) and npc == 0
    end
    local function positiveMs(n)
        return n and n > 0 and n <= 7200 and math.floor(n*1000+.5) or 0
    end
    local function wildInput(c,boss,edge,unit,id,now,duration,ends,npc,guid,form)
        if boss ~= 3349 then return end
        unit,now,guid = public(unit),Numeric(now),public(guid)
        local slot = unit == "boss1" and 1 or unit == "player" and 10 or peers[unit] and peers[unit]+50
        if plates[unit] then slot = 10 + tonumber(unit:sub(10)) end
        if not slot or not now then return end
        edge = integer(edge)
        id = edge == 21 and 0 or integer(id)
        npc = (slot == 1 or edge == 23 or edge == 24) and integer(npc) or 0
        local who = npc > 0 and guid and c.actors[guid] or 0
        local span = positiveMs(Numeric(duration))
        local left = positiveMs(Numeric(ends) and ends-now)
        form = state(form)
        if not validWild(edge,slot,id,span,left,npc,who,form) then return end
        local log = c.run.wildInputs
        if not log then log = {rows={},skipped=0,failed=0}; c.run.wildInputs = log end
        local ms = math.max(0,math.floor((now-c.start)*1000+.5))
        if ms > 7200000 or #log.rows >= WILD_LIMIT then
            log.skipped = math.min(log.skipped+1,MAX)
            return
        end
        local inputs,prior = c.run.visibility.rows,0
        for i=#inputs,1,-1 do
            if inputs[i][1] ~= ms then break end
            prior = prior+1
        end
        log.rows[#log.rows+1] = {ms,prior,edge,slot,id,span,left,npc,who,form}
    end
    function Context:WildInput(...) record(wildInput,...) end

    -- 深穴和黑龙使用单独的 S,2 行。编号是观察项，包含关联效果和 NPC，
    -- 不据此匹配机制。0 只收匿名施法，不能挂到某个已知技能上。
    local topics = {
        [3489]={1292328,1308194,1292327,1308207,259902,271308},
        [3486]={1301177,1298801,1302496,1302131},
        [3491]={1302882,1302770,1302987,1305105,1304936,1302623,1302609,1302766,1305338},
        [3483]={1293537,1293400,1293401,1293569,1293599,1311134},
        [3484]={1303673,1305127,1305867,1322304,1304518},
        [3487]={1295651,1295752,1298674,1296873,1296945,1297898,1297966,1297971},
        [3485]={1292397,1292407,1292375,1292376,1293180,1292465},
        [3490]={1305343,1292387,1310753,1293002,1292396,1292753,1292467,1292989,1305053,1308915,1295565,1308908},
        [3488]={1295704,1295767,1295903,1295719,1295984,1295983,1296016,1295809,1295687,1295722,1296468,1296469,1301741,1304890,1304892},
        [1084]={1297517,1298428,267197,18392,22686,18431,18435,1298427,1298437,18500},
    }
    index(topics)
    local function encounterTopics(map,boss)
        if map == (boss == 1084 and 249 or 3052) then return topics[boss] end
    end
    -- 仅在采集边界转换缺失和受限值。调用方的 -1 按各字段的语义保留。
    local function observation(v)
        if secret and secret(v) then return -3 end
        if v == nil then return -2 end
        if type(v) == "number" and v >= -1 and v <= MAX and v%1 == 0 then return v end
    end
    local kinds = {edge=1, aura=2, target=3, proof=4}
    local function allowed(set,id,kind,a,b,d)
        if not (set and (set[id] or id == 0) and kinds[kind] and a and b and d)
            or a < -3 or b < -3 or d < -3 then return false end
        if kind == "edge" then
            -- 中断共用 5，缺少公开编号时也只进入未分类。
            if a == 10 then
                return (set == topics[3491] or set == topics[3483]) and id == 0 and d == 3 and b >= 0 and b <= 3500
            end
            return a ~= 0 and a <= 9 and (id == 0 and a >= 5 or id ~= 0 and a <= 5)
                and b <= 600000 and d ~= 0 and d <= 4
        end
        if id == 0 then return false end
        if kind == "aura" then return a ~= 0 and a <= 3 and b <= 1 and d <= 600000 end
        if kind == "target" then return a <= 1 and b <= 1 and d <= 1 end
        if a == 18 then
            return set == topics[3489] and d <= 600000 and d >= -1
                and (id == 1292328 and b == 8 or (id == 1292327 or id == 1308207) and b >= 1 and b <= 7)
        end
        if a == 16 or a == 17 then
            if b < 1 or b > 6 or d > 600000 then return false end
            if a == 16 then return id == 1298428 or id == 267197 and b == 6 end
            return id == (b <= 4 and 1298428 or 267197)
        end
        return a ~= 0 and a <= 15 and b <= MAX and d <= 600000
    end

    -- 合计最多 240 条。各类后半容量留给新状态，匿名流量不占已知施法额度。
    -- 组键只用有界枚举，不按毫秒、层数或新单位编号建索引。每组最多四例，
    -- 优先保留开头和最近一例，150 ms 内合并。计数达到上限后明示丢弃。
    local quotas = {anonymous=24, edge=56, aura=48, target=32, proof=80}
    local ENCOUNTER_LIMIT = quotas.anonymous+quotas.edge+quotas.aura+quotas.target+quotas.proof
    local function critical(id,a,b)
        return a == 16 or a == 17 or id == 1298428 and a == 11 and b >= 0 and b <= 4
            or id == 1297517 and (a == 2 or a == 10 and (b == 0 or b == 1))
    end
    -- 仅在证据额度用满且首次遇到一种守卫/表情结果时，回收普通证据的一格。
    -- 组索引始终指向末例，先换掉不再用于累计的旧例。
    local function reserveProof(study,rows)
        local fallback
        for i,r in ipairs(rows) do
            if r[3] == "proof" and not critical(r[2],r[5],r[6]) then
                if not study.latest[r] then return i end
                fallback = fallback or i
            end
        end
        if fallback then
            local r = rows[fallback]
            study.groups[study.latest[r]],study.latest[r] = nil,nil
        end
        return fallback
    end
    local function encounter(c,run,id,kind,value,extra,third)
        local set = encounterTopics(run.map,run.boss)
        id,kind = integer(id),public(kind)
        if not set or not id or not kinds[kind] then return end
        local a,b,d = observation(value),observation(extra),observation(third)
        if not allowed(set,id,kind,a,b,d) then return end
        local study = c.encounter
        if not study then
            study = {groups={},latest={}}
            c.encounter,run.samples,run.sampleStats = study,{}, {merged=0,dropped=0}
        end
        local rows,stats = run.samples,run.sampleStats
        local bucket = id == 0 and "anonymous" or kind
        local used,quota = study[bucket] or 0,quotas[bucket]
        -- 复查和首发、光环状态、已知施法来源分别累计，避免把多路输入算给末次来源。
        local lane = kind == "target" and (b+3)*5+d+3 or kind == "aura" and b+3
            or kind == "edge" and d+3 or 0
        if run.boss == 3486 and kind == "proof" and id == 1298801 and a == 2 and b >= 1 and b <= 8 then
            lane = b -- 召唤、复苏、组合与独立证据分开计数，沿用全场额度。
        elseif run.boss == 3489 and kind == "proof" and a == 18 then
            lane = b
        elseif run.boss == 1084 and kind == "proof" then
            -- 区分每种表情和距离结果。保留前 16 次同编号咆哮的间隔，仍受全场额度限制。
            if id == 1297517 and a == 10 and (b == 0 or b == 1) then lane = b + 1
            elseif id == 1298428 and a == 11 and b >= 0 and b <= 4 then lane = b + 1
            elseif a == 16 or a == 17 then lane = b
            elseif (id == 22686 or id == 18431) and a == 12 and b > 0 then lane = math.min(b, 17) end
        end
        local key = ((id*5+kinds[kind])*32+a+3)*25+lane
        local group = study.groups[key]
        local row = group and group.row
        local count = row and row[4]+1 or 1
        local slot
        if not group and used >= quota and run.boss == 1084 and kind == "proof" and critical(id,a,b) then
            slot = reserveProof(study,rows)
        end
        if count > 65535 or not group and used >= quota then
            stats.dropped = math.min(MAX,stats.dropped+1)
            if row then
                -- 计数已封顶也要保留末波时间和观测值。
                row[1],row[6],row[7] = math.min(Elapsed(c),7200000),b,d
            end
            if not slot then return end
        end
        local ms = math.min(Elapsed(c),7200000)
        local changed = row and (row[6] ~= b or row[7] ~= d)
        -- 匿名换号只占姓名板一类。优先保留其他来源的首次样本。
        local extraLimit = bucket == "anonymous" and ((run.boss == 3491 or run.boss == 3483) and 4 or 5) or quota/2
        local rolling = kind == "edge" or kind == "proof" and critical(id,a,b)
        if not group or used < extraLimit and group.size < 4 and (ms-row[1] >= 150 or group.size == 1 and changed) then
            if not group then
                group = {size=0}
                study.groups[key] = group
            end
            if rolling and group.size >= 2 then group.older,group.previous = group.previous,row end
            row = {ms,id,kind,count,a,b,d}
            if kind == "proof" then
                if group.row then study.latest[group.row] = nil end
                study.latest[row] = key
            end
            rows[slot or #rows+1],group.row,group.size,study[bucket] = row,row,group.size+1,slot and used or used+1
        else
            stats.merged = math.min(MAX,stats.merged+1)
            -- 首例不动，已有的其余格位滚动保留最近几波。只搬字段，不新增样本或关联键。
            if group.previous and ms-row[1] >= 150 then
                local older,previous = group.older,group.previous
                if older then older[1],older[4],older[6],older[7] = previous[1],previous[4],previous[6],previous[7] end
                previous[1],previous[4],previous[6],previous[7] = row[1],row[4],row[6],row[7]
            end
            row[4] = count
            if changed or ms-row[1] >= 150 then
                row[1],row[6],row[7] = ms,b,d
            end
        end
    end
    function Context:SampleEncounter(id,kind,value,extra,third)
        local c,pull = self.capture,self.pull
        if not c or not self.monitoring or self.faulted or c.unmatched or not pull or not pull.boss then return end
        local run = c.run
        if type(run) ~= "table" or run.boss ~= pull.boss.boss
            or pull.boss.map and run.map ~= pull.boss.map or self.room and run.map ~= self.room.map then return end
        if not pcall(encounter,c,run,id,kind,value,extra,third) then
            run.invalid = math.min((Numeric(run.invalid) or 0)+1,65535)
        end
    end

    -- 导出只允许定长行、固定枚举和整数。单条坏样本不能破坏整场反馈。
    local function plain(t)
        if not public(t) or type(t) ~= "table" or getmetatable(t) ~= nil then return false end
        local security = YUI.API and YUI.API.Security
        return not (security and security.CanAccessTable) or security.CanAccessTable(t) ~= false
    end
    -- S,2,stats,合并次数,限额丢弃次数,导出异常数
    -- S,2,相对毫秒,观察编号,类别,组内累计次数,value,extra,third
    local function encounterLine(set,r)
        if not plain(r) or #r ~= 7 then return end
        local ms,id,kind,n = integer(r[1]),integer(r[2]),public(r[3]),integer(r[4])
        local a,b,d = Numeric(r[5]),Numeric(r[6]),Numeric(r[7])
        if not ms or ms > 7200000 or not n or n < 1 or n > 65535 or not allowed(set,id,kind,a,b,d)
            or a%1 ~= 0 or b%1 ~= 0 or d%1 ~= 0 then return end
        return string.format("S,2,%d,%d,%s,%d,%d,%d,%d",ms,id,kind,n,a,b,d)
    end
    local function exportEncounter(run,lines,set,rows)
        local stats = rawget(run,"sampleStats")
        if not plain(stats) then stats = {} end
        local merged,dropped = integer(stats.merged),integer(stats.dropped)
        local failed = merged and dropped and 0 or 1
        local count = #rows
        for i=ENCOUNTER_LIMIT,count+1,-1 do
            if (secret and secret(rows[i])) or rows[i] ~= nil then count = i; break end
        end
        local header = #lines+1
        lines[header] = "S,2,stats,0,0,1"
        for i=1,math.min(count,ENCOUNTER_LIMIT) do
            local ok,line = pcall(encounterLine,set,rows[i])
            if ok and line then lines[#lines+1] = line else failed = failed+1 end
        end
        lines[header] = string.format("S,2,stats,%d,%d,%d",merged or 0,dropped or 0,
            math.min(MAX,failed+math.max(0,count-ENCOUNTER_LIMIT)))
    end
    local function export(run,lines)
        local rows = rawget(run,"samples")
        if not plain(rows) then return end
        local map = Numeric(run.map)
        if map ~= 2981 then
            local set = encounterTopics(map,integer(run.boss))
            if set then exportEncounter(run,lines,set,rows) end
            return
        end
        local cells = {}
        for i=1,math.min(#rows,LIMIT) do
            local r = rows[i]
            if plain(r) then
                local valid = true
                for k=1,13 do
                    local n = Numeric(r[k])
                    if not n or n%1 ~= 0 or math.abs(n) > MAX then valid=false; break end
                    cells[k] = n
                end
                if valid and cells[1] >= 0 and cells[1] <= 7200000 and cells[2] > 0
                    and cells[3] >= 1 and cells[3] <= 56 and cells[4] >= 1 and cells[4] <= 65535 then
                    lines[#lines+1] = "S,1,"..table.concat(cells,",")
                end
            end
        end
    end
    local function wildLine(row,last)
        if not plain(row) or #row ~= 10 then return end
        local ms,prior = integer(row[1]),integer(row[2])
        local form = Numeric(row[10])
        if not ms or ms < last or ms > 7200000 or not prior or prior > 128
            or not validWild(integer(row[3]),integer(row[4]),integer(row[5]),integer(row[6]),
                integer(row[7]),integer(row[8]),integer(row[9]),form) then return end
        return string.format("U,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d",ms,prior,row[3],row[4],row[5],
            row[6],row[7],row[8],row[9],form),ms
    end
    -- F,1,省略,异常,明细数。W,毫秒,视图,自身显示,父链可见,已显示行,其中等待行,原因。
    -- X,毫秒,目录技能编号（非技能为 0）,提前撤回原因。只接受固定数字列。
    local function frameLine(row,last,boss)
        if not plain(row) then return end
        local ms,mode = integer(row[1]),integer(row[2])
        if not ms or ms < last or ms > 7200000 then return end
        local a,b = integer(row[3]),integer(row[4])
        if not a or not b then return end
        if mode == 0 and #row == 4 and (b >= 3 and b <= 8 or boss == 3349 and b >= 18 and b <= 20) then
            return string.format("X,%d,%d,%d",ms,a,b),ms
        elseif (mode == 1 or mode == 2) and #row == 7 and a <= 1 and b <= a then
            local count,waiting,why = integer(row[5]),integer(row[6]),integer(row[7])
            if count and waiting and why and why <= (boss == 3349 and 20 or 17) and waiting <= (mode == 2 and 2 or 0)
                and waiting <= count and count-waiting <= 4 and (a == 1 or count == 0) then
                return string.format("W,%d,%d,%d,%d,%d,%d,%d",ms,mode,a,b,count,waiting,why),ms
            end
        end
    end
    local function displayLine(row,last)
        if not plain(row) or #row ~= 7 then return end
        local ms,index,kind,state = integer(row[1]),integer(row[2]),integer(row[3]),integer(row[4])
        local id,slot,value = integer(row[5]),integer(row[6]),integer(row[7])
        if ms and ms >= last and ms <= 7200000 and index and index >= 1 and index <= 64
            and kind and kind >= 1 and kind <= 7 and state and state >= 1 and state <= 19
            and id and slot and slot <= 8 and value and value <= 7200000
            and (state < 15 or kind == 5) then
            return string.format("Y,%d,%d,%d,%d,%d,%d,%d",ms,index,kind,state,id,slot,value),ms
        end
    end
    local function appendLog(log,lines,tag,limit,formatLine,boss)
        local rows = plain(log) and rawget(log,"rows")
        if not plain(rows) then return end
        local skipped,failed = integer(log.skipped),integer(log.failed)
        local count = #rows
        local last,header = 0,#lines+1
        lines[header] = tag..",1,0,1,0"
        failed = (failed or 1)+(skipped and 0 or 1)
        for i=1,math.min(count,limit) do
            local ok,line,ms = pcall(formatLine,rows[i],last,boss)
            if ok and line then lines[#lines+1],last = line,ms else failed = failed+1 end
        end
        lines[header] = string.format("%s,1,%d,%d,%d",tag,math.min(MAX,(skipped or 0)+math.max(0,count-limit)),
            math.min(MAX,failed),#lines-header)
    end
    -- 只在导出时展开。不能挤掉旧版输入或原有诊断信息。
    local function witnessLine(run)
        local rev = integer(rawget(run,"raidRevision"))
        if not rev or rev < 28 or rev > RAID_REVISION or not integer(run.boss) or run.boss == 0
            or public(rawget(run,"witnessRoleChanged")) then return end
        local rows = rawget(run,"witnesses")
        if secret and secret(rows) then return end
        if rows ~= nil and (not plain(rows) or #rows > 32) then return end
        local size = rows and #rows or 0
        local full = public(rawget(run,"witnessFull"))
        if full and size ~= 32 then return end
        local fields = {"Q",1,full and 1 or 0,size}
        local seen = {}
        for i=1,size do
            local code = Numeric(rawget(rows,i))
            if not code or code%1 ~= 0 or code < 512 or code >= 2147483648*512 or seen[code] then return end
            local id, flag = math.floor(code/512), code%512
            local step, branch = math.floor(flag/10), flag%10
            if step < 1 or step > (rev >= 32 and 35 or rev >= 31 and 34 or 33) or branch == 0 then return end
            seen[code] = true
            fields[#fields+1], fields[#fields+2], fields[#fields+3] = step, id, branch
        end
        return table.concat(fields,",")
    end
    local function decisionLine(run)
        local rev, rows = integer(rawget(run,"raidRevision")), rawget(run,"decisions")
        if (rev ~= 48 and rev ~= 49 and rev ~= 51 and rev ~= 52 and rev ~= 57 and rev ~= 58 and rev ~= 67
            and rev ~= 70 and rev ~= 71 and rev ~= 72 and rev ~= 73 and rev ~= 74 and rev ~= 75 and rev ~= 76 and rev ~= 78 and rev ~= RAID_REVISION) or not plain(rows) or #rows < 1 or #rows > 32 or public(rawget(run,"witnessRoleChanged"))
            or public(rawget(run,"recovered")) or not integer(run.boss) or run.boss == 0 then return end
        local full = public(rawget(run,"decisionFull"))
        if full and #rows ~= 32 then return end
        local tails = rawget(run, "decisionLast")
        if not plain(tails) then tails = nil end
        local fields, seen, last = {"Z",tails and 2 or 1,full and 1 or 0,#rows}, {}, 0
        for i=1,#rows do
            local code = Numeric(rawget(rows,i))
            if not code or code%1 ~= 0 or code < 0 or code >= 7200001*4096 then return end
            local ms, key = math.floor(code/4096), code%4096
            local index, kind = math.floor(key/32), key%32
            if ms < last or seen[key] or index < 1 or index > 64 or kind < 1 or kind > 29
                or not plain(run.config) or not plain(rawget(run.config,index)) then return end
            last, seen[key] = ms, true
            fields[#fields+1], fields[#fields+2], fields[#fields+3] = ms, index, kind
            if tails then
                local t = Numeric(rawget(tails,i)) or ms
                if t < ms or t > 7200000 or t%1 ~= 0 then return end
                fields[#fields+1] = t
            end
        end
        return table.concat(fields,",")
    end
    -- L,1,略去的专项行数,按 I 行顺序的公开等级（0 为未记录）。不改变旧版 I
    -- 的宽度、骷髅标志或个体序号。只写敌对读条，损坏的级别绝不原样导出。
    local function append(run,lines,inputBytes,firstEvent)
        local lastEvent = #lines
        if (integer(rawget(run,"raidRevision")) or 0) >= 26 then
            appendLog(rawget(run,"displays"),lines,"D",DISPLAY_LIMIT,displayLine)
        end
        if (integer(rawget(run,"raidRevision")) or 0) >= 13 then
            appendLog(rawget(run,"frames"),lines,"F",FRAME_LIMIT,frameLine,integer(run.boss))
            if integer(run.map) == 2981 and integer(run.boss) == 3349 then
                appendLog(rawget(run,"wildInputs"),lines,"G",WILD_LIMIT,wildLine)
            end
        end
        local before = #lines
        export(run,lines)
        local v = rawget(run,"visibility")
        local rows = plain(v) and rawget(v,"rows")
        local count = plain(rows) and math.min(128,#rows) or 0
        local levels
        for i=1,count do
            local row = rows[i]
            if plain(row) then
                local level = integer(rawget(row,"level"))
                if level and level > 0 and level <= 255 and integer(row[14]) == 1 and integer(row[15]) == 0
                    and integer(row[3]) and row[3] <= 50 and row[3] ~= 10 and integer(row[2]) ~= 8 then
                    if not levels then levels = {} end
                    levels[i] = level
                end
            end
        end
        -- 按真实 V/I 字节预留空间。普通 E 示例在导出器中先让位，避免每场
        -- 都为最坏输入宽度提前丢弃专项证据。L 头和最坏 128 个等级另留额度。
        local remaining = 65536 - 64 - (inputBytes or 128*132) - 528
        for i=1,#lines do
            if not firstEvent or i < firstEvent or i > lastEvent then remaining = remaining - #lines[i]-1 end
        end
        local omitted = 0
        while remaining < 0 and #lines > before+1 do
            local line = table.remove(lines, before+1+math.floor((#lines-before)/2))
            remaining,omitted = remaining+#line+1,omitted+1
        end
        if levels or omitted > 0 then
            levels = levels or {}
            for i=1,count do levels[i] = levels[i] or 0 end
            lines[#lines+1] = "L,1,"..omitted..(count > 0 and ","..table.concat(levels,",") or "")
        end
        local extra = witnessLine(run)
        local bytes = inputBytes or 128*132
        for i=1,#lines do bytes = bytes + #lines[i]+1 end
        if extra and bytes + #extra <= 65536 then
            lines[#lines+1], bytes = extra, bytes + #extra + 1
        end
        local decisionsLine = decisionLine(run)
        if decisionsLine and bytes + #decisionsLine <= 65536 then lines[#lines+1] = decisionsLine end
    end
    function Context:AppendSamples(run,lines,inputBytes,firstEvent) pcall(append,run,lines,inputBytes,firstEvent) end
end

-- 仅丢弃诊断记录。已识别首领的提醒继续运行，下一场再绑定新历史。
function Context:ClearFeedbackHistory(global)
    if not global or global ~= CaptureStorage() then return false end
    EndUnknown("left")
    self.capture, self.captureLog, self.saved = nil, nil, nil
    rawset(global, "yhudRaidCapture", nil)
    local feedback = YHUD.RaidFeedback
    if feedback and feedback.RefreshTest then feedback:RefreshTest() end
    return true
end
