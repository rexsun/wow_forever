-- The unrestricted display sink is reserved for explicit developer practice.
local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local Context, API = HUD and HUD.RaidContext, HUD and HUD.RaidAPI
if not Context or not API or YUI.IsForever ~= true or Context.AttachMechanics then return end

local Timeline = HUD.RaidTimeline
local bossUnits, observedUnits = {}, { target = "inTarget", softenemy = "inSoft", focus = "inOther", targettarget = "inOther" }
local peers = {}
for n = 1, 5 do
    local unit = "boss" .. n
    bossUnits[unit], observedUnits[unit] = true, "inBoss"
end
for n = 1, 40 do
    observedUnits["nameplate" .. n] = "inPlate"
    peers["raid" .. n] = true
end

local castEvents = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_STOP",
}
local messages = { CHAT_MSG_MONSTER_EMOTE = 1, CHAT_MSG_RAID_BOSS_EMOTE = 2, CHAT_MSG_SYSTEM = 3 }
local riskKeys = { [3337]="treants", [3344]="putrefaction", [3343]="wind", [3345]="scream", [3491]="squall", [1084]="breath" }
local function UniqueChannel(item)
    return item.key == "treants" or item.key == "putrefaction" or item.key == "squall"
end
local starts = { UNIT_SPELLCAST_START = "castStart", UNIT_SPELLCAST_CHANNEL_START = "castChannel",
    UNIT_SPELLCAST_SUCCEEDED = "castSuccess" }
local function Count(key)
    local capture = Context.capture
    local routes = capture and capture.run.routes
    if type(routes) == "table" then routes[key] = math.min(65535, (routes[key] or 0) + 1) end
end
local function Trace(tag, id, value, extra)
    if Context.Trace then Context:Trace(tag, id, value, extra) end
end

-- R1 input sample. Keep raw equality keys ONLY in the short-lived capture.
-- The persistent array consists of 16 small integers. Missing and unreadable
-- data must not acquire a spell identity from a catalog match or a timer.
local Deep = {}
local CaptureCast, CaptureRead, ReadAura
do
    local edges, units = {}, {target=6, softenemy=7, focus=8, targettarget=9, player=10}
    for i, event in ipairs(castEvents) do edges[event] = i end
    for i = 1, 5 do units["boss"..i] = i end
    for i = 1, 40 do units["nameplate"..i], units["raid"..i] = 10+i, 50+i end
    local secret = _G.issecretvalue
    local function field(v, missing)
        if secret and secret(v) then return -1 end
        if v == nil then return missing or 0 end
        if type(v) == "number" and v >= 0 and v <= 2147483647 and v == math.floor(v) then return v end
        return -3
    end
    local function span(ms, now, direction)
        if secret and secret(ms) then return -1 end
        if type(ms) ~= "number" then return -2 end
        local delta = (ms - now * 1000) * direction
        if delta >= -.5 and delta <= 7200000 then return math.max(0,math.floor(delta+.5))+1 end
        return -2
    end
    local function ordinal(keys, raw, index)
        if secret and secret(raw) then return -1 end
        if raw == nil then return 0 end
        if type(raw) ~= "number" and type(raw) ~= "string" then return -3 end
        if raw == "" then return 0 end
        if not keys[raw] then
            if not index then return -2 end
            keys[raw] = index
        end
        return keys[raw]
    end
    local function skipped(v, reason)
        v.skipped = math.min(v.skipped+1,65535)
        Count(reason)
    end
    -- 来源可借用空闲容量，满后从超额最多的来源换出。原始行仍按时间排序，
    -- 关联序号只在首次填充时分配，替换样本绝不复用已发出的身份。
    local reserve = { 24, 18, 18, 10, 18, 24, 16 } -- 首领、目标、姓名板、其他、光环、守卫、关键条
    local function lane(c, row)
        local edge, unit = row[2], row[3]
        if edge == 8 then return 5 end
        if c.run.boss == 1084 and (row[13] == 267197 or row[13] <= 0 and row.level == 61
            or row[4] == 1298428 or row[4] == 1298437) then return 6 end
        if edge == 5 or edge == 7 or edge > 8 or edge <= 2 and row[4] > 0
            and Context.pull and Context.pull.casts and Context.pull.casts[row[4]] then return 7 end
        return unit <= 5 and 1 or unit == 6 and 2 or unit > 10 and 3 or 4
    end
    -- 仅在满额换出时检查整条。条号是本场匿名序号，光环的第六列是层数。
    local function chain(row)
        if row[2] <= 10 and row[2] ~= 8 and row[6] > 0 then return row[6] end
    end
    local function keep(c, rows, row)
        if #rows == 128 and (row[2] == 14 or row[2] == 17) and Context:InputPriority(c, row) == 0 then
            -- 普通姓名板的出入仅在自己的旧样本中滚动，不能占用其他输入的保留份额。
            for i = 1, 128 do
                local old = rows[i]
                if (old[2] == 14 or old[2] == 17) and Context:InputPriority(c, old) == 0 then
                    local from = c.inputSources[old]
                    c.inputSizes[from] = c.inputSizes[from] - 1
                    c.inputSources[old], c.reuseInput = nil, table.remove(rows, i)
                    break
                end
            end
            skipped(c.run.visibility, "sampleFull")
            if #rows == 128 then c.reuseInput = row; return end
        end
        local sizes, sources = c.inputSizes,c.inputSources
        if not sizes then
            sizes,sources = {},{}
            c.inputSizes,c.inputSources = sizes,sources
            -- 来源表的行键只存分区。深穴复用其正整数键存池内条号权重，不另建表。
            if c.run.map == 3052 and c.run.boss > 0 then c.inputWeights = sources end
        end
        local source = lane(c,row)
        sources[row] = source
        sizes[source] = (sizes[source] or 0)+1
        if #rows == 128 then
            local donor, excess = source, sizes[source]-reserve[source]
            for i=1,#reserve do
                local surplus = (sizes[i] or 0)-reserve[i]
                if surplus > excess then donor, excess = i, surplus end
            end
            local victim
            -- 同一来源的开场突发保留最初 96 条；长战斗分时段保留首例，
            -- 优先替换相同时段的普通成功事件，再替换其他重复项。
            if row[1]-rows[1][1] < 15000 and sources[rows[97]] == donor then
                victim = 97
            else
                local first, duplicate, window
                -- 稀疏来源的末几波可能恰好落在同一时间段，不能作为重复项换出。
                local remaining = sizes[donor] - (source == donor and 1 or 0)
                for i=1,128 do
                    local old = rows[i]
                    if sources[old] == donor then
                        if remaining <= 4 then break end
                        remaining = remaining - 1
                        local slice = math.floor(old[1]/45000)
                        if window then first = first or i end
                        if slice == window then
                            duplicate = duplicate or i
                            if old[2] == 3 then victim = i; break end
                        end
                        window = slice
                    end
                end
                victim = victim or duplicate or first
            end
            victim = victim or 1
            local group
            if c.run.boss > 0 then
                local priority = Context.InputPriority
                local rank = priority(Context,c,rows[victim])
                local incoming = chain(row)
                if incoming and chain(rows[victim]) == incoming then rank = 5 end
                if rank > 0 then
                    -- 深穴次选留出最后 16 行（施法每秒上限），给新开读等复查和收尾的机会。
                    -- 主选仍按来源滚动。若主选正是本条，继续找遍原有候选以免拆条。
                    local limit = c.inputWeights and rank < 5 and 128-16 or 128
                    for i=1,limit do
                        local old = rows[i]
                        -- 只在超额来源之间挑更低优先级的行，不能挤掉守卫等稀少来源的保留份额。
                        local from = sources[old]
                        local weight = (from == donor or sizes[from] > reserve[from]) and priority(Context,c,old)
                        if weight and weight < rank and (not incoming or chain(old) ~= incoming) then
                            victim,rank = i,weight
                            if rank == 0 then break end
                        end
                    end
                end
                group = chain(rows[victim])
                -- 失去一环就释放整条的加权，避免残留的复查长期挤掉新的完整观察。
                if group and c.inputWeights and sources[group] then sources[group] = nil end
                if group and not (c.protectedBars and c.protectedBars[group]) then group = nil end
            end
            -- 同条的开读、复查、别名和结束共同进退。一次压紧有序数组。
            if group then
                local k = 1
                for i=1,128 do
                    local old = rows[i]
                    if chain(old) == group then
                        local from = sources[old]
                        sizes[from] = sizes[from]-1
                        sources[old],c.reuseInput = nil,old
                        skipped(c.run.visibility,"sampleFull")
                    else
                        rows[k],k = old,k+1
                    end
                end
                for i=k,128 do rows[i]=nil end
                if c.protectedBars then c.protectedBars[group] = nil end
            else
                local old = table.remove(rows,victim)
                local from = sources[old]
                sizes[from] = sizes[from]-1
                sources[old],c.reuseInput = nil,old
                skipped(c.run.visibility,"sampleFull")
            end
        end
        rows[#rows+1] = row
    end
    -- 海山没有黑龙守卫。复用第六组的 24 行额度，优先保留机制实际选中的原始输入。
    -- 只改本场替换次序。原始行不追加识别结果，别名与普通读条仍按来源竞争。
    function Deep.retainInput(row, protect)
        local c = Context.capture
        local sources = c and c.inputSources
        local old = sources and sources[row]
        if old and chain(row) then
            c.protectedBars = c.protectedBars or {}
            c.protectedBars[row[6]] = protect and 3 or c.protectedBars[row[6]] or 1
        end
        if not old or old == 6 then return end
        local sizes = c.inputSizes
        sizes[old], sizes[6], sources[row] = sizes[old]-1, (sizes[6] or 0)+1, 6
    end
    local function accept(c, edge, unit, now)
        local v, code = c.run.visibility, units[unit]
        local rows = v.rows
        if not code then skipped(v,"sampleOther"); return end
        local ms = math.max(0,math.floor((now-c.start)*1000+.5))
        if code == 9 then
            if not c.secondaryAt or ms-c.secondaryAt >= 1000 then c.secondaryAt,c.secondary = ms,0 end
            if c.secondary >= 4 then skipped(v,"sampleSecondary"); return end
            c.secondary = c.secondary+1
        end
        -- 成功和光环突发不能耗尽开读、复查、打断的采样机会。独立滑窗不依赖被换出的行。
        local rate = edge == 8 and 8 or edge == 3 and 12 or 16
        local bucket = c
        -- 姓名板成批移除不消耗施法或转阶段的额度。
        if edge == 8 and code == 10 then
            -- 本人光环独立滑窗，容纳同帧六种获得与移除，不抢施法额度。
            if not c.personalTimes then c.personalTimes = {} end
            bucket,rate = c.personalTimes,16
        elseif edge >= 11 then
            local key = (edge == 14 or edge == 17) and "plateTimes" or edge >= 15 and "phaseTimes" or "changeTimes"
            bucket = c[key]
            if not bucket then bucket = {}; c[key] = bucket end
            rate = 8
        end
        local times = bucket.inputTimes
        if not times then times = {}; bucket.inputTimes = times end
        local n = bucket.inputCount or 0
        if ms > 7200000 or n >= rate and ms-times[(n-rate)%16+1] < 1000 then
            skipped(v,"sampleRate"); return
        end
        times[n%16+1],bucket.inputCount = ms,n+1
        local index = #rows+1
        if index > 128 then index = nil end
        local row = c.reuseInput or {}
        c.reuseInput = nil
        row[1],row[2],row[3],row.level = ms,edge,code,nil
        for i=4,16 do row[i] = -2 end
        if (edge <= 10 or edge >= 15) and code ~= 10 and code <= 50 then
            local level
            row[13],row[14],row[15],row[16],level = API.VisibilityActor(unit,c.actors,index)
            if not row[16] then row[16] = -2 end
            if edge ~= 8 and row[14] == 1 and row[15] == 0 then
                if not (secret and secret(level)) and level == nil and API.Level then level = API.Level(unit) end
                level = field(level)
                if level > 0 and level <= 255 then row.level = level end
            end
        end
        return row, index
    end
    local function input(c, event, unit, token, id, fourth, fifth, retry)
        local edge = edges[event]
        if not edge then return end
        if retry then edge = edge+8 end
        local row, index = accept(c, edge, unit, API.Now())
        if not row then return end
        local rows = c.run.visibility.rows
        row[4],row[5] = field(id),ordinal(c.tokens,token,index)
        if edge == 5 or edge == 7 then
            row[6] = Context:CaptureBar(c, fifth, 0)
            if secret and secret(fourth) then row[7] = -1
            else row[7] = API.IsClearInterrupt(fourth) and 0 or 1 end
        else
            row[6] = Context:CaptureBar(c, fourth, 0)
        end
        -- 开场喷吐可能早于机制开始测量。按匿名条号给成功链升权，不要求机制已认出。
        if c.run.map == 2981 and c.run.boss > 0 and chain(row) then
            if edge <= 2 and row[14] == 1 and row[15] == 1 then
                c.protectedBars = c.protectedBars or {}
                c.protectedBars[row[6]] = c.protectedBars[row[6]] or 1
            elseif edge == 3 and c.protectedBars and c.protectedBars[row[6]] then
                c.protectedBars[row[6]] = 3
            end
        end
        keep(c,rows,row)
        -- 仅按原事件条号加权，不改原始行，不触发海山的整组压紧。
        local weights, bar = c.inputWeights, row[6]
        if weights and bar > 0 then
            if (edge == 4 or edge == 5 or edge == 7 and row[7] == 1)
                and (weights[bar] or row[3] <= 5 or row[14] == 1 and row[15] == 1) then
                weights[bar] = 4
            elseif retry and not weights[bar] then
                weights[bar] = 3
            end
        end
        -- 常规专项入口只接首领槽和骷髅首领。匿名敌对小怪的施法另留观察，
        -- 不补猜 NPC、法术或持续时间，也不将样本送入机制分流。
        local pull = Context.pull
        if not pull or row[3] <= 5 or row[14] ~= 1 or row[15] == 1 or row[13] > 0 then return row end
        if c.run.boss == 1084 and edge == 1 and row[4] <= 0 and not row.level
            and pull.deep and pull.deep.collect and pull.deep.flying ~= false and Context.SampleEncounter then
            Context:SampleEncounter(267197,"proof",16,6,-1)
        elseif pull.castSurvey and Context.SampleCast then
            local stopped = edge == 5 or edge == 7
            local bar = fourth
            if stopped then bar = fifth end
            Context:SampleCast(event,unit,id,token,bar,nil,nil,nil,nil,retry,nil,stopped and row[7] == 1)
        end
        return row
    end
    local function read(c, row, info)
        local now = c.start + row[1]/1000
        -- Core can filter timing values before this call. A filtered nil is
        -- unknown, never proof of a secret. Display-only raw fields are tested
        -- for secrecy but never persisted.
        row[8] = secret and secret(info.spellIDRaw) and -1 or field(info.spellID,-2)
        row[9] = Context:CaptureBar(c, info.castBarID, -2)
        -- 只记录原条上的公开冲突，不能把回读到的另一条归入本次施法。
        if c.inputWeights and row[6] > 0 and row[9] > 0 and row[6] ~= row[9]
            and c.inputSources[row] then c.inputWeights[row[6]] = 4 end
        row[10], row[11] = span(info.startTimeMS,now,-1), span(info.endTimeMS,now,1)
        if secret and (secret(info.nameRaw) or secret(info.name)) then row[12] = -1
        elseif type(info.name) == "string" and info.name ~= "" then
            local names = Context.pull and Context.pull.castNames
            row[12] = names and names[info.name] or -3
        end
    end
    local function aura(c, unit, id, verdict, data, byName, source)
        local v, code = c.run.visibility, units[unit]
        if not code then skipped(v,"sampleOther"); return end
        if unit == "player" and verdict == 1 and data and c.filterIndex then
            Context:SampleAuraFilter(c, id, data)
        end
        local key = id*100+code
        local old = c.lastAura[key]
        local stacks, instance, expiry = -2,nil,nil
        if data then
            stacks = field(data.applications)
            instance = API.Number(data.auraInstanceID)
            expiry = API.Number(data.expirationTime)
        end
        if old and old.verdict == verdict and old.stacks == stacks
            and old.instance == instance and old.expiry == expiry then
            v.collapsed = math.min(v.collapsed+1,65535)
            return
        end
        if unit == "player" and verdict == 1 and data and c.filterIndex and Context.capture and Context.Witness then
            local index = c.filterIndex[id]
            local item = index and Context.pull and Context.pull.boss.items[index]
            if item then Context:Witness("self", item.id) end
        end
        local now = API.Now()
        local row, index = accept(c,8,unit,now)
        if not row then return end
        if code > 50 and not c.run.peers[code-50] and API.IsPeer and API.IsPeer(unit) then
            c.run.peers[code-50] = 1
        end
        row[4],row[5],row[6] = id,verdict,stacks
        if byName then row[12] = id end
        if source then row[9] = units[source] or -2 end
        if data then
            row[7] = ordinal(c.instances,data.auraInstanceID,index)
            local duration = API.Number(data.duration)
            if duration and duration>0 and duration<=7200 then row[10]=math.floor(duration*1000+.5)+1 end
            if secret and secret(data.expirationTime) then row[11] = -1
            elseif expiry and expiry > 0 then row[11] = span(expiry*1000,now,1) end
        end
        c.lastAura[key] = {verdict=verdict,stacks=stacks,instance=instance,expiry=expiry}
        keep(c,v.rows,row)
    end
    local function record(fn,...)
        local c = Context.capture
        if not c or not c.tokens or Context.monitoring == false or Context.faulted then return end
        local ok, row = pcall(fn,c,...)
        if ok then return row end
        -- A broken diagnostic channel must not enter the raid fault handler.
        c.tokens = nil
        if type(c.run.visibility) == "table" then c.run.visibility.failed = 1 end
    end
    local changes = {PLAYER_TARGET_CHANGED=11,PLAYER_SOFT_ENEMY_CHANGED=12,PLAYER_FOCUS_CHANGED=13,
        NAME_PLATE_UNIT_REMOVED=14,away=15,back=16,NAME_PLATE_UNIT_ADDED=17,
        CHAT_MSG_MONSTER_YELL=18,UNIT_TARGET=19}
    local function change(c, event, unit)
        local edge = changes[event]
        if not edge or not units[unit] or (edge == 14 or edge == 17) and (units[unit]<11 or units[unit]>50) then return end
        local row = accept(c,edge,unit,API.Now())
        if not row then return end
        if edge == 15 or edge == 16 then row[14] = edge-15 end
        keep(c,c.run.visibility.rows,row)
        return row
    end
    function Deep.change(event, unit) return record(change,event,unit) end
    function CaptureCast(...) return record(input,...) end
    function CaptureRead(...) record(read,...) end
    local function captureAura(unit, id, verdict, data, byName, source)
        local pull = Context.pull
        if pull and pull.deep then
            Deep.aura(pull, unit, id, verdict, data)
        elseif pull and Context.capture and Context.SampleAura
            and (pull.playerSamples or unit == "player" and Context.capture.personal) then
            Context:SampleAura(unit, id, verdict, data)
        end
        record(aura, unit, id, verdict, data, byName, source)
    end
    Context.CaptureAura = captureAura
    function ReadAura(unit, ids, wantDuration)
        return API.Aura(unit,ids,Context.capture and captureAura or nil,wantDuration)
    end
end

-- Only attach to an unmatched encounter on a supported raid map. No
-- gameplay handlers, guessed spell mappings or time predictions here.
local function UnknownCast(owner, event, rawUnit, token, id, fourth, fifth)
    if Context.unknown ~= owner or not Context.capture then return end
    local unit = API.Public(rawUnit)
    if not observedUnits[unit] then
        if starts[event] then Count(unit and "inSkip" or "inHidden") end
        return
    end
    if starts[event] then
        Count(observedUnits[unit])
        Count(starts[event])
        Count(API.Number(id) and "publicID" or "opaqueID")
    end
    local row = CaptureCast(event,unit,token,id,fourth,fifth)
    -- Reuse the accepted input row. Only pull public timing on an actual
    -- cast/channel start, never on successes, stops or discarded events.
    if row and Context.capture.run.map == 3052 and row[2] <= 2 and API.Cast
        and (bossUnits[unit] or row[14] == 1 and (unit == "target" or row[15] == 1)) then
        local ok = pcall(API.Cast, unit, row[2] == 2, CaptureRead, row)
        if not ok then Context.capture.run.visibility.failed = 1 end
    end
end
function Context:ObserveUnknownCasts(owner, on)
    for _,name in ipairs(castEvents) do on(owner,name,UnknownCast) end
end

local function Index(pull, id, item)
    if not id then return end
    local list = pull.casts[id]
    if not list then list = {}; pull.casts[id] = list end
    if not item then return end
    for i = 1, #list do if list[i] == item then return end end
    list[#list + 1] = item
end

-- UNIT_SPELLCAST_* can report the same event on several unit tokens.
-- Keep one bounded correlation record per listed spell, not a history of cast GUIDs.
local function SameCast(record, token, bar, now)
    if not record then return false end
    if token and record.token then return token == record.token end
    if bar and record.bar and bar == record.bar then
        return not record.done and not record.success and now - record.at < 15 or now - record.at < .2
    end
    return now - record.at < 0.2
end

-- Only carry a verified start forward. A new start on this unit, even
-- an unrelated spell, severs the association before any spell filtering.
local function KnownCompletion(pull, unit, token, bar, now, read, npc, guid)
    local r = pull.units[unit]
    local knownToken = r and (r.tokens and r.tokens[unit] or r.token)
    if not r or not r.confirmed or r.success or r.channel then return end
    -- 普通停条可略早于成功。仅在原终点附近、同条且未被取消时接回公开开读。
    if r.done and (not r.stoppedAt or now-r.stoppedAt > .35 or now-r.ends > .35
        or pull.dead or API.ConfirmedDead(unit)) then return end
    -- 编号仅在起读时公开，成功时条号也可能隐藏。相同公开令牌能证明同条，但不能推翻冲突条号。
    local exactToken = token and token == knownToken and
        (pull.wild or r.id == 1295752 or r.id == 1292989 or r.id == 1305053)
    if not (bar and r.bars[unit] == bar or exactToken and not (bar and r.bars[unit])) or pull.latest[r.id] ~= r
        or token and knownToken and knownToken ~= token or now <= r.at
        or (r.ends and math.abs(now - r.ends) > .6) or (not r.ends and now - r.at > 10) then return end
    if not read then npc, guid = API.NPC(unit) end
    if r.actor and r.actor ~= guid or not r.actor and not bossUnits[unit] and not (token and token == knownToken) then return end
    if pull.boss.boss == 3341 and npc and npc ~= pull.boss.npc then return end
    Trace("castRead", r.id, now - r.at, 2)
    return r.id, npc, guid
end

local function VisualKind(item)
    local visual = HUD.RaidSettings and HUD.RaidSettings:Visual(item, false)
    return visual and visual.view or item.kind
end

local function MovementCast(id)
    return id == 1286114 or id == 1285990
end

-- Do not let one member of a multi-caster encounter mask another's volley.
-- Without an actor ID group only the public spell, never guess a direction.
local function FirstThrow(pull, guid, now, unit)
    local waves = pull.throws
    if not waves then waves = {}; pull.throws = waves end
    local slot
    for i = 1, 5 do
        local wave = waves[i]
        if not wave or now - wave.at >= 6 then
            slot = slot or i
        elseif not guid or not wave.guid or wave.guid == guid then
            return false
        end
    end
    if not slot then return false end
    waves[slot] = {guid=guid, at=now}
    if pull.throwWaveEnd and (not pull.throwCompleted or pull.throwActor ~= (guid or unit)
        or pull.throwCompleted >= pull.throwWaveEnd) then pull.throwWaveEnd = nil end
    pull.throwCompleted = nil
    pull.throwActor = guid or (bossUnits[unit] or observedUnits[unit] == "inPlate") and unit
    return true
end

-- 只合并同批救人和苏醒的语音。窗口立即显示，队友光环仍只查事件给出的单位。
local function CancelWakeVoice(pull)
    if not pull.wakeVoiceAt then return end
    pull.wakeVoiceAt = nil
    YUI.Monitor:CancelTask(pull, "raid.wake-voice")
end

local function WakeVoice(pull)
    local at = pull.wakeVoiceAt
    pull.wakeVoiceAt = nil
    if at and Context.pull == pull and not pull.dead and API.Now() - at < .5 then
        Context:Emit(pull.items.wake, "bossAura", nil, false, true)
    end
end

local function WakeDeadline(pull)
    HUD:GuardRaidCall(WakeVoice, pull)
end

local function RescuePriority(pull, item, now)
    local sound = YUI.Sound and YUI.Sound.RaidRules
    local rescue = pull.items.rescue
    if not (rescue and sound and sound.WantsEvent and sound:WantsEvent(rescue)) then return end
    if item == rescue then
        CancelWakeVoice(pull)
        pull.rescueUntil = now + (rescue.duration or 3)
    elseif sound:WantsEvent(item) then
        if pull.rescueUntil and now < pull.rescueUntil then
            if Context.capture and Context.Decision then Context:Decision(item, "rescueFirst", now) end
            return true
        end
        local monitor = YUI.Monitor
        if monitor and monitor.ScheduleTask and monitor.CancelTask
            and monitor:ScheduleTask(pull, "raid.wake-voice", now + .15, WakeDeadline) then
            pull.wakeVoiceAt = now
            return true
        end
    end
end

local function Signal(pull, item, edge, seconds, now, visualOnly, evidence, soundOnly)
    if not item or pull ~= Context.pull then return end
    local last = pull.signals[item.key]
    local dedupe = item.dedupe or (item.key == "breath" and item.boss == 1084 and 5)
        or (UniqueChannel(item) and 12)
        -- 读条由 record.shown 去重，夺魂由实例去重。中断后立即重读仍要显示。
        or ((item.groupFirstOnly or item == pull.items.soul or MovementCast(item.id)) and 0)
        or (item.edge == "otherAuraAdded" and 1.5) or 0.2
    if last and now - last < dedupe then
        if Context.capture and Context.Decision then Context:Decision(item, "repeatCue", now) end
        Context.duplicates = Context.duplicates + 1
        return
    end
    pull.signals[item.key] = now
    if pull.deep then
        -- 预计音没有写入真实施法记录。只有同一项提交成功，才静音本次现场提醒。
        local d = pull.deep
        if d.pendingVoice == item then
            YUI.Monitor:CancelTask(pull, "raid.opening")
            d.pendingVoice = nil
        end
        if d.spokenItem == item then
            -- 只合并该次出招。跨过本轮最晚读条后，下一轮仍可正常提醒。
            local recent = now >= d.spokenAt and now - d.spokenAt <= 5
            if recent and Deep.keepAdvance(d.advanceTicket) then
                visualOnly = true
            else
                d.spokenItem = nil
            end
            d.advanceTicket = nil
        end
        if item.key == "cocoon" and pull.deep.hints[item] then Context:Hide(item) end
        pull.deep.hints[item] = nil
        if item.id and item.source ~= "aura" then Deep.proof(pull, item.id, 2, evidence) end
    end
    if item.boss == 3348 and not pull.dead and not visualOnly and (item == pull.items.wake or item == pull.items.rescue) then
        visualOnly = RescuePriority(pull, item, now)
    end
    local _, ticket = Context:Emit(item, edge, seconds, visualOnly, soundOnly)
    if item.id == 18392 and pull.latest[18392] then pull.latest[18392].soundTicket = ticket end
    return true, ticket
end

function Deep.withdrawSound(row)
    local rules = YUI.Sound and YUI.Sound.RaidRules
    if row and row.soundTicket and rules and rules.CancelPending then
        rules:CancelPending(row.soundTicket)
        row.soundTicket = nil
    end
end

-- 腐烂和吐息必须来自同一只活着的古树。单位槽和同名技能都不能代替公开身份。
local function RotActor(pull, unit, read, npc, guid)
    local list = Timeline.pull == pull and Timeline.byID[1258572]
    if not list or not list[1].spec.rotEnd then return end
    if not read then npc, guid = API.NPC(unit) end
    if npc == 250076 and guid and API.Hostile(unit) and not API.ConfirmedDead(unit) then return guid end
end

-- 开局至多保留一个待播任务。时间轴的推算不会自动续订下一次口令。
do
    function Deep.keepAdvance(ticket)
        local rules = YUI.Sound and YUI.Sound.RaidRules
        return not ticket or not (rules and rules.ConsumeAdvance) or rules:ConsumeAdvance(ticket)
    end

    -- 不靠条号跨单位拼成功。相邻入口出现反证时，本场放弃这一组预告。
    function Deep.opposing(pull, unit, event, id, bar, token)
        local d, now = pull.deep, API.Now()
        local elapsed = now - pull.clockOrigin
        if elapsed > 8.75 then d.checkOpening = nil; return end
        if elapsed < 4.8 then return end
        local row = d.open[unit]
        local bad = id and id ~= 1305867 or event == "UNIT_SPELLCAST_CHANNEL_START"
            or event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED"
            or row and (bar and row.bar ~= bar or token and row.token and token ~= row.token
                or event == "UNIT_SPELLCAST_STOP"
                and now - row.at < 1.75)
        if bad then
            local npc = API.NPC(unit)
            if npc == pull.boss.npc or not npc and API.HostileBoss(unit) then d.contradicted = true end
        end
    end
    local function ready(pull, item, ordinal)
        if Context.pull ~= pull or pull.dead or pull.recovered or Timeline.pull ~= pull then return end
        local d = pull.deep
        if d.contradicted or d.lostOpening then return end
        if d.advanceUnit then
            local npc, guid = API.NPC(d.advanceUnit)
            if guid ~= d.advanceGUID or npc ~= d.advanceNPC or API.ConfirmedDead(d.advanceUnit) then return end
        elseif item == pull.items.pulse and API.ConfirmedDead("boss1") then return end
        local list = Timeline.byID[item.id]
        local r = list and list[1]
        if not r or r.native or r.paused or r.canceled or r.adjusted or r.unboundDue
            or not r.due or r.origin ~= pull.clockOrigin or r.index ~= ordinal then return end
        if ordinal == 1 then
            return not pull.signals[item.key] and not r.lastObservation and not r.estimateAt
        end
        return item == pull.items.pulse and Timeline.deep.phase == item.id
            and r.lastDue and math.abs(r.lastDue - pull.deep.pulseEnd) <= .25
            and math.abs(r.due - r.lastDue - r.spec.intervals[1]) <= .25
    end

    local function announce(pull, item, now, seconds)
        local sent, ticket = Context:Emit(item, "estimate", seconds, false, true)
        if sent then
            pull.deep.spokenItem, pull.deep.spokenAt, pull.deep.advanceTicket = item, now, ticket
        end
    end

    local function speak(pull)
        local d = pull.deep
        local item, at = d.pendingVoice, d.voiceAt
        d.pendingVoice = nil
        if not item then return end
        local now = API.Now()
        if now < at or now - at > .25 or not ready(pull, item, d.voiceRound) then return end
        if d.prepareAt then
            Context:Emit(item, "prepare", d.prepareAt - now, false, true)
        else
            announce(pull, item, now, at + 1.5 - now)
        end
    end
    local function wake(pull)
        HUD:GuardRaidCall(speak, pull)
    end
    local function plan(pull, item, at, ordinal, previousEnd)
        local d = pull.deep
        local prep = Context.Preparation and Context:Preparation(item)
        local row = prep and Timeline.byID[item.id] and Timeline.byID[item.id][1]
        -- 完整成功回调可能先于时间轴续排，第二次从刚确认的结束时间起算。
        local due = row and (previousEnd and previousEnd + row.spec.intervals[1] or row.due)
        local start = due and due - (row.spec.offset or 0)
        -- 关闭准备音时，保留治疗的现场口令，不能在开场计时点提前喊出“抬团血”。
        if item == pull.items.pulse and not start then return end
        if start then at = start - prep.lead end
        if item and not pull.dead and not d.pendingVoice and YUI.Monitor and YUI.Monitor.ScheduleTask and YUI.Monitor.CancelTask
            and YUI.Monitor:ScheduleTask(pull, "raid.opening", at, wake) then
            d.pendingVoice, d.voiceAt, d.voiceRound, d.prepareAt = item, at, ordinal, start
        end
    end
    function Deep.opening(pull)
        if not pull.clockOrigin or pull.recovered then return end
        pull.deep.checkOpening = pull.boss.boss == 3484
        if pull.boss.boss == 3489 then
            plan(pull, pull.items.pierce, pull.clockOrigin + 9.25, 1)
        elseif pull.boss.boss == 3484 then
            plan(pull, pull.items.pulse, pull.clockOrigin + 4.3, 1)
        end
    end
    function Deep.cancelOpening(pull)
        local d = pull.deep
        if not d then return end
        if d.pendingVoice then YUI.Monitor:CancelTask(pull, "raid.opening") end
        d.pendingVoice, d.checkOpening = nil, nil
        local rules = YUI.Sound and YUI.Sound.RaidRules
        if d.advanceTicket and rules and rules.CancelPending then rules:CancelPending(d.advanceTicket) end
        d.lostOpening = true
    end
    function Deep.afterPulse(pull, row, at)
        local d, origin = pull.deep, pull.clockOrigin
        if not origin or pull.recovered or d.lostOpening or d.pulseEnd or row.changed
            or row.at - origin < 5 or row.at - origin > 6.5 then return end
        d.advanceUnit, d.advanceGUID, d.advanceNPC = row.unit, row.guid, row.npc
        d.pulseEnd = at
        plan(pull, pull.items.pulse, at + 8.8, 2, at)
    end
end

-- 只用完整的上轮吸人预告紧接的一轮。计时条虽会继续外推，声音不跟着循环。
do
    -- 只在本轮完整引导后放行。别名的冲突不影响正常现场提示。
    function Deep.checkSquall(pull, event, unit, id, token, bar)
        local r = pull.latest[1302882]
        if not r or not r.squallStart then return end
        if API.Now() - r.at > 10.4 and (not pull.squallNext or not token or token ~= r.token) then return end
        local cancel = event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED"
        local replaced = (event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START")
            and id and id ~= 1302882 and not r.done
        if not (cancel and (id == 1302882 or bar and bar == r.bar or token and token == r.token) or replaced) then return end
        local npc, guid = API.NPC(unit)
        if r.squallActor and guid and guid ~= r.squallActor then return end
        if npc == pull.boss.npc or not npc and API.HostileBoss(unit) then
            r.squallStart = nil
            Deep.cancelSquall(pull)
        end
    end
    local function ahead(pull)
        local r = pull.squallNext
        pull.squallNext = nil
        if not r or Context.pull ~= pull or pull.dead or pull.latest[1302882] ~= r then return end
        local now = API.Now()
        if not r.squallStart or now < r.at + 49.5 or now > r.at + 49.9 then return end
        local npc, guid = API.NPC(r.squallUnit)
        if API.ConfirmedDead(r.squallUnit) or npc and npc ~= pull.boss.npc
            or r.squallActor and guid and r.squallActor ~= guid then return end
        local sent, ticket = Context:Emit(pull.items.squall, "estimate", r.at + 51 - now, false, true)
        if sent then
            pull.squallSpoken, pull.squallTicket = now, ticket
        end
    end
    local function deadline(pull)
        HUD:GuardRaidCall(ahead, pull)
    end
    function Deep.cancelSquall(pull)
        if pull.squallNext then
            pull.squallNext = nil
            YUI.Monitor:CancelTask(pull, "raid.squall")
        end
    end
    function Deep.nextSquall(pull, r, now)
        local monitor = YUI.Monitor
        if pull.dead or not r.squallStart or math.abs(now - r.at - 10) > .35
            or not (monitor and monitor.ScheduleTask and monitor.CancelTask) then return end
        if monitor:ScheduleTask(pull, "raid.squall", r.at + 49.5, deadline) then pull.squallNext = r end
    end
end

local function OnFinish(pull, unit, id, token, bar, now, canceled, channel)
    local record = pull.units[unit]
    if not record or record.done and not (canceled and record.stoppedAt) or pull.latest[record.id] ~= record
        or record.channel ~= channel and not canceled then return end
    local knownBar = record.bars[unit]
    local knownToken = record.tokens and record.tokens[unit] or record.token
    if record.firstUnit == unit and bar and bar == record.bar then
        knownBar, knownToken = record.bar, record.token
    end
    if id and id ~= record.id or token and knownToken and token ~= knownToken then return end
    if bar and knownBar and bar ~= knownBar then return end
    if not id and not (bar and knownBar == bar) and not (token and token == knownToken) then return end
    -- 只有同条号且离公开引导终点还很远，才能把单独的提前停条视为取消。
    if record.id == 1288388 and channel and record.channel and knownBar and knownBar == bar
        and record.ends and now < record.ends - .6 then canceled = true end
    if not record.channel and record.confirmed and not record.success
        and (bar and bar == knownBar or token and token == knownToken) then
        if canceled then
            record.canceledAt, record.stoppedAt = now, nil
        elseif not pull.dead and record.ends and math.abs(now-record.ends) <= .35 then
            record.stoppedAt = now
        end
    end
    if record.done then return end
    record.done = true
    if record.id == 18392 and canceled then Deep.withdrawSound(record) end
    if record.id == 1288388 and record.channel and knownBar and knownBar == bar and not canceled
        and record.ends and math.abs(now - record.ends) < .6 then
        local npc, guid = API.NPC(unit)
        Timeline:Phase(pull, "stop", record.id, now, Deep.phaseActor(pull, unit, npc, guid))
    elseif canceled and (record.id == 1270643 or record.id == 1288388 or record.id == 1263726) then
        Timeline:Phase(pull, "cancel", record.id, now)
    end
    Trace(canceled and "cancel" or "stop", record.id, now - record.at, record.channel and 1 or 0)
    if record.id == 1258974 and record.channel and knownBar and knownBar == bar
        and record.rotActor and record.rotActor == RotActor(pull, unit) then
        Timeline:RotReleased(pull, record.rotActor, record.at, now, record.ends)
        if not canceled and (not record.ends or math.abs(record.ends - now) <= .2) then
            Timeline:RotFinished(pull, record.at, now)
        end
    elseif record.id == 1258974 and record.channel and knownBar and knownBar == bar and not record.rotActor
        and record.fieldRotUnit == unit and record.fieldRotGuid == select(2, API.NPC(unit)) then
        if canceled or now-record.at < 7.5 then
            Timeline:CancelFieldRot(pull, record.at, now)
        elseif API.HostileBoss(unit) and not API.ConfirmedDead(unit)
            and (not record.ends or math.abs(record.ends - now) <= .2) then
            Timeline:RotFinished(pull, record.at, now)
        end
    end
    if record.id == 1302882 and channel and not canceled and (bar and bar == knownBar or token and token == knownToken) then
        local npc, guid = API.NPC(unit)
        if record.squallActor == guid and (not npc or npc == pull.boss.npc) and not API.ConfirmedDead(unit) then
            Deep.nextSquall(pull, record, now)
        end
    end
    if canceled then Timeline:Interrupted(record.id, now) end
    for _, item in ipairs(pull.casts[record.id]) do
        if record.shown[item.key] then
            local kind = VisualKind(item)
            -- The channel ends before impact. Leave the original deadline in
            -- place only for a natural stop, never after an early interruption.
            local impact = item.impactDelay and record.channel and not canceled
                and record.ends and math.abs(now - record.ends) < .4
            -- 混乱之雨的短读与引导共用一条提示。正常转段不停，打断或引导结束立即撤下。
            if record.id == 1295719 and not record.channel and not canceled then impact = true end
            if not impact and (kind == "ring" or kind == "cast" or MovementCast(record.id)
                or canceled and (item.key == "snowball" or item.key == "fireball")) then
                Context:Hide(item)
            end
        end
    end
end

-- 双蛛的虫茧沿用通常的点名记录。凝视、穿刺各有独立记录，开战时分配，按单位直接匹配。
local function TargetUnit(pull, unit)
    if pull.namedUnit == unit then return pull end
    if pull.gazeLabel then
        if pull.gazeLabel.namedUnit == unit then return pull.gazeLabel end
        if pull.pierceLabel.namedUnit == unit then return pull.pierceLabel end
    end
end

-- 机制复查仍只有一个待办。穿刺缺姓名时可与虫茧各补查一次，均由本场统一撤销。
local OnCast
local function ReleaseCheck(pull)
    local check = pull.checkData
    if check then
        check.at, check.guid, check.token, check.finish = nil, nil, nil, nil
        check.targetRecord, check.labelUntil = nil, nil
    end
    pull.checkBar, pull.checkUnit, pull.checkEvent, pull.checkID = nil, nil, nil, nil
end

local function Recheck(pull, slot)
    if Context.pull ~= pull or not slot.checkBar then return end
    local event, bar, id, unit = slot.checkEvent, slot.checkBar, slot.checkID, slot.checkUnit
    slot.checkBar, slot.checkUnit = nil, nil
    local check = slot.checkData
    local record = check.targetRecord
    if not record or not (record.done or record.success or pull.dead)
        and pull.latest[id] == record and pull.units[unit] == record then
        if check.labelUntil then
            Deep.recheckLabel(pull, unit, id, bar, check)
        else
            OnCast(pull, event, unit, nil, id, bar, nil, true, check)
        end
    end
    if not slot.checkBar then ReleaseCheck(slot) end
end

local function Retry(pull, key)
    HUD:GuardRaidCall(Recheck, pull, key == "raid.pierce-check" and pull.pierceLabel or pull)
end

local function Defer(pull, unit, event, id, bar, now, matched, guid, token, finish, record, labelUntil)
    local monitor = YUI.Monitor
    if not bar or not monitor or not monitor.ScheduleTask then return end
    local slot = labelUntil and id == 1292327 and pull.pierceLabel or pull
    -- 别名和重复开读不重排。共用待办时机制复查仍优先。
    if record and record.targetChecked then
        -- 稳定的首领单位接管同一条时，连同待办一起转交，保留首次安排的截止点。
        if bossUnits[unit] and not bossUnits[slot.checkUnit] and slot.checkBar == bar
            and slot.checkID == id and slot.checkData.targetRecord == record
            and not (guid and slot.checkData.guid and guid ~= slot.checkData.guid) then
            slot.checkUnit, slot.checkData.guid, slot.checkData.token = unit, guid, token
        end
        return
    end
    if slot.checkBar and (labelUntil or not slot.checkData.labelUntil and slot.checkUnit ~= unit and unit ~= "boss1") then return end
    Count("retryBar")
    -- 仅起读时事件和回读条号一致的普通条可按原起点补余时。
    local check = slot.checkData
    if not check then check = {}; slot.checkData = check end
    check.at = matched and event == "UNIT_SPELLCAST_START" and not pull.boss.practice and now or nil
    check.guid, check.token, check.finish = guid, token, finish
    check.targetRecord, check.labelUntil = record, labelUntil
    slot.checkEvent, slot.checkBar, slot.checkID, slot.checkUnit = event, bar, id, unit
    if not monitor:ScheduleTask(pull, slot.checkKey or "raid.cast-check", now + 0.15, Retry) then ReleaseCheck(slot)
    elseif record then record.targetChecked = true end
end

local function ClearCheck(pull, slot)
    slot = slot or pull
    ReleaseCheck(slot)
    if YUI.Monitor and YUI.Monitor.CancelTask then YUI.Monitor:CancelTask(pull, slot.checkKey or "raid.cast-check") end
end

-- 点名是当前读条的附加小字。只留同条关联信息，不把受限姓名/职业/法术传给诊断或计时。
-- 个人预警只跟真实开读走，不经姓名、点名文字开关或预测分支。
local function SameIconCast(bar, token, otherBar, otherToken)
    if bar and otherBar and bar ~= otherBar or token and otherToken and token ~= otherToken then return false end
    return bar and bar == otherBar or token and token == otherToken
end

-- 跨单位先核对上次保留的身份。一侧身份不可读时只接受客户端明确认同的别名。
local function SameTargetActor(unit, guid, priorUnit, actor)
    if guid and actor then return guid == actor end
    if not priorUnit then return false end
    if unit == priorUnit then return true end
    if not API.SameUnit or not API.SameUnit(unit, priorUnit) then return false end
    -- 两个入口现在都指向新单位，不能据此认领旧单位留下的条。
    if actor then
        local _, current = API.NPC(priorUnit)
        if current and current ~= actor then return false end
    end
    return true
end

local function AliasConflict(guid, token, finish, actor, priorToken, priorFinish, unit, priorUnit)
    return token and priorToken and token ~= priorToken
        or finish and priorFinish and math.abs(finish - priorFinish) > .35
        or not SameTargetActor(unit, guid, priorUnit, actor)
end

local function TargetConflict(pull, unit, id, bar, token, finish, guid, now)
    if not bar then return end
    local slot = id == 1292327 and pull.pierceLabel or id == 1308207 and pull.gazeLabel or pull
    if slot.namedItem and slot.namedUnit ~= unit and slot.namedBar == bar and slot.namedUntil > now
        and (slot.namedItem.id == id or slot.namedItem.targetSpans and slot.namedItem.targetSpans[id])
        and (slot.namedSpell and slot.namedSpell ~= id
            or AliasConflict(guid, token, finish, slot.namedActor, slot.namedToken, slot.namedFinish, unit, slot.namedUnit)) then return true end
    local icon = HUD.RaidView and HUD.RaidView.targetIcon
    local d = pull.deep or pull
    if icon and icon.unit ~= unit and icon.bar == bar and icon.at > now
        and (icon.item.id == id or icon.item.targetOwner and icon.item.targetOwner.targetDebuffs[id])
        and (icon.item.id ~= id or AliasConflict(guid, token, finish, d.iconActor, icon.token, d.iconFinish, unit, icon.unit)) then return true end
    -- 关闭点名行或减益图标不改变个人口令所需的证据。
    local record = pull.iconItem and pull.iconItem.personal and pull.iconItem.id == id and pull.latest[id]
    if record and not record.done and not record.success and record.bar == bar
        and (record.ends or record.at + pull.iconItem.duration) > now then
        if not record.bars[unit] then
            return AliasConflict(guid, token, finish, record.actor, record.token, record.ends, unit, record.targetUnit)
        end
        -- 同一位置换人时，旧条号和令牌仍可能留在本帧的施法缓存。新令牌另行判定。
        return guid and record.actor and guid ~= record.actor and token and token == record.token
    end
end

local function EndedTarget(d, unit, guid, id, bar, token)
    return SameIconCast(bar, token, d.endedIconBar, d.endedIconToken)
        and (not d.endedIconSpell or d.endedIconSpell == id)
        and SameTargetActor(unit, guid, d.endedIconUnit, d.endedIconActor)
end

function Deep.iconStart(pull, unit, id, channel, bar, token, now, finish, npc, guid, retry)
    local item, view = pull.iconItem, HUD.RaidView
    -- 凝视图标只显示一秒，同条核对仍用引导本身的公开终点。
    local castFinish = finish
    if (not item.targetDebuffs and id ~= item.id) or not pull.display[item] or pull.dead or not view or not view.ShowTargetIcon
        or guid and not npc or not API.Hostile(unit) or API.ConfirmedDead(unit) then return end
    if item.targetDebuffs then
        if not item.targetDebuffs[id] or not view.TargetDebuff then return end
        finish = finish or now + item.targetSpans[id]
        item = view:TargetDebuff(item, id)
        if not item then return end
    end
    local d = pull.deep or pull
    -- 同条已交给真实减益、过期或被撤销，迟到的开读不能再点亮。
    if not view.targetIcon and (SameIconCast(bar, token, d.iconBar, d.iconToken)
        and SameTargetActor(unit, guid, d.iconUnit, d.iconActor)
        or EndedTarget(d, unit, guid, id, bar, token)) then return end
    if id == 1308207 then
        if not channel or d[259902] or npc and npc ~= 259902 or not npc and not API.HostileBoss(unit) then return end
        -- 追击是长引导。只提示起手，不能把整段引导当作本人减益。
        finish = math.min(finish or now + 1, now + 1)
    else
        if channel or npc and npc ~= pull.boss.npc or not npc and not API.HostileBoss(unit) then return end
        if id == 18392 and (d.flying == false or d.breathAt and now - d.breathAt < 6) then return end
        finish = finish or now + (item.duration or .5)
    end
    local taken = view:ShowTargetIcon(item, unit, bar, token, now, finish, retry)
    local icon = view.targetIcon
    if icon then d.iconBar, d.iconToken = icon.bar, icon.token
    elseif taken then d.iconBar, d.iconToken = bar, token end
    if taken or icon and icon.item == item and icon.unit == unit then
        d.iconActor, d.iconSpell, d.iconFinish, d.iconUnit = guid, id, castFinish, unit
    end
end

function Deep.dropIcon(unit)
    local view = HUD.RaidView
    local pull = Context.pull
    local fire = pull and pull.items.fireball and pull.latest[18392]
    if fire and (not unit or fire.fireUnit == unit) then fire.fireUnit = nil end
    if view and view.targetIcon and (not unit or view.targetIcon.unit == unit) then view:HideTargetIcon() end
end

-- 姓名、待补的姓名和本人转向可能在不同单位上。条号缺失时允许令牌核对，
-- 但不能用令牌推翻明确矛盾的条号。原单位仍由 targetEdge / OnFinish 收尾。
local function StopTargetAlias(pull, unit, token, bar, id, event)
    local slot = id == 1292327 and pull.pierceLabel or pull
    local named = slot.namedItem and slot.namedUnit ~= unit
        and SameIconCast(bar, token, slot.namedBar, slot.namedToken)
    local check = slot.checkBar and slot.checkUnit ~= unit and slot.checkData
    local pending = check and check.targetRecord and (not id or id == slot.checkID)
        and SameIconCast(bar, token, slot.checkBar, check.token)
    local item = pull.iconItem
    local record = item and item.personal and (not id or id == item.id) and pull.latest[item.id]
    local personal = record and not record.done and not record.success and pull.units[unit] ~= record
        and SameIconCast(bar, token, record.bar, record.token)
    if not (named or pending or personal) then return end
    local _, guid = API.NPC(unit)
    if named and SameTargetActor(unit, guid, slot.namedUnit, slot.namedActor) then
        Deep.targetEdge(slot, event, token, bar, id)
    end
    if pending and SameTargetActor(unit, guid, slot.checkUnit, check.guid) then ClearCheck(pull, slot) end
    if personal and SameTargetActor(unit, guid, record.targetUnit, record.actor) then
        record.done = true
        if event ~= "UNIT_SPELLCAST_STOP" and record.shown[item.key] then Context:Hide(item) end
    end
end

function Deep.iconEdge(pull, event, unit, token, bar, id, fourth)
    local view = HUD.RaidView
    local icon = view and view.targetIcon
    local d = pull.deep or pull
    local cancel = event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_CHANNEL_STOP" and not API.IsClearInterrupt(fourth)
    if not starts[event] or event == "UNIT_SPELLCAST_SUCCEEDED" and pull.iconItem.id ~= 1308207 then
        local same = SameIconCast(bar, token, d.iconBar, d.iconToken)
        local known = id and (id == pull.iconItem.id or pull.iconItem.targetDebuffs and pull.iconItem.targetDebuffs[id])
        if (known or not id and same) and (bar or token) then
            local _, guid = API.NPC(unit)
            -- 收条事件可缺一项，沿用同条开读的公开信息，避免吞掉复用条号的新令牌。
            if same and (not id or id == d.iconSpell) then
                if not SameTargetActor(unit, guid, d.iconUnit, d.iconActor) then return end
                bar, token, guid, id = bar or d.iconBar, token or d.iconToken, guid or d.iconActor, id or d.iconSpell
            elseif pull.iconItem.personal and (not bar or not token) then
                local record = pull.latest[pull.iconItem.id]
                if record and SameIconCast(bar, token, record.bar, record.token)
                    and SameTargetActor(unit, guid, record.targetUnit, record.actor) then
                    bar, token = bar or record.bar, token or record.token
                end
            end
            -- 图标已经交给首领框时，旧目标的普通收条可能只是丢失观察位置。
            -- 只在交接的同条上复查一次，明确打断或失败仍立即撤销。
            if same and icon and event == "UNIT_SPELLCAST_STOP" and bossUnits[icon.unit]
                and not bossUnits[unit] and bar then
                local spell, ends, current, _, _, active = API.Cast(icon.unit, false)
                if active and current == bar and spell == icon.item.id and ends and ends > API.Now() then return end
            end
            d.endedIconBar, d.endedIconToken = bar, token
            d.endedIconUnit, d.endedIconActor, d.endedIconSpell = unit, guid, id
            if same and icon and icon.unit ~= unit and (not id or id == icon.item.id)
                and (cancel or event == "UNIT_SPELLCAST_STOP") then
                return view:HideTargetIcon(not cancel)
            end
            if cancel and same and not icon and view and view.CancelTargetHandoff and (not d.iconSpell or not id or d.iconSpell == id) then
                view:CancelTargetHandoff(pull.iconItem)
            end
        end
    end
    if not icon then
        return
    end
    if id == 1308194 and icon.item.id == 1308207 and event == "UNIT_SPELLCAST_START" then
        return view:HideTargetIcon()
    end
    if icon.unit ~= unit then return end
    local conflict = bar and icon.bar and bar ~= icon.bar or token and icon.token and token ~= icon.token
        or id and id ~= icon.item.id
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        if conflict or (icon.item.id == 1308207) ~= (event == "UNIT_SPELLCAST_CHANNEL_START") then
            view:HideTargetIcon()
        end
    elseif not conflict then
        local success = event == "UNIT_SPELLCAST_SUCCEEDED"
        if success and (icon.item.id == 1308207 or not (id or bar and icon.bar or token and icon.token)) then return end
        view:HideTargetIcon(success or event == "UNIT_SPELLCAST_STOP"
            or event == "UNIT_SPELLCAST_CHANNEL_STOP" and API.IsClearInterrupt(fourth))
    end
end

-- 和开读共用单位集合。只有持有预警或点名的单位才会回读当前施法。
Deep.turnOptions = {moduleId=HUD.PRODUCT_ID, traceName="YHUD.Raid", units={}}
for unit in pairs(observedUnits) do table.insert(Deep.turnOptions.units, unit) end

local function FlushIconTurn(pull, key)
    local slot = key == "raid.gaze-turn" and pull.gazeLabel or key == "raid.pierce-turn" and pull.pierceLabel or pull
    local handler = slot.pendingTurn
    slot.pendingTurn = nil
    if not handler or Context.pull ~= pull or pull.dead or slot.turnEnd <= API.Now() then return end
    if slot.turnFire then
        local record = pull.latest[18392]
        if not record or record.done or record.success or record.fireUnit ~= pull.turnUnit
            or record.bars[pull.turnUnit] ~= pull.turnBar or record.fireUntil ~= pull.turnEnd then return end
    elseif slot.turnIcon then
        local icon = HUD.RaidView and HUD.RaidView.targetIcon
        if not icon or icon.unit ~= slot.turnUnit or icon.bar ~= slot.turnBar
            or icon.token ~= slot.turnToken or icon.at ~= slot.turnEnd then return end
    elseif slot.namedUnit ~= slot.turnUnit or slot.namedBar ~= slot.turnBar
        or slot.namedToken ~= slot.turnToken or slot.namedUntil ~= slot.turnEnd then return end
    slot.turnFrame = nil
    HUD:GuardRaidCall(handler, pull, "UNIT_TARGET", slot.turnUnit)
end

-- 同帧首次立刻响应，重复事件合并为一次末态核对。只记公开条号，目标布尔值不离开原生绘制。
function Deep.deferTurn(pull, icon, now, handler, fire, slot)
    slot = slot or pull
    local unit, bar, token, stop
    if fire then unit, bar, token, stop = fire.fireUnit, fire.bars[fire.fireUnit], fire.token, fire.fireUntil
    elseif icon then unit, bar, token, stop = icon.unit, icon.bar, icon.token, icon.at
    else unit, bar, token, stop = slot.namedUnit, slot.namedBar, slot.namedToken, slot.namedUntil end
    if slot.turnFrame == now and slot.turnUnit == unit and slot.turnBar == bar
        and slot.turnToken == token and slot.turnEnd == stop then
        local monitor = YUI.Monitor
        if not slot.pendingTurn and monitor and monitor.ScheduleTask
            and monitor:ScheduleTask(pull, slot.turnKey or "raid.icon-turn", now + .001, FlushIconTurn) then
            slot.pendingTurn = handler
        end
        return true
    end
    slot.pendingTurn, slot.turnFrame, slot.turnUnit, slot.turnBar, slot.turnToken, slot.turnEnd, slot.turnIcon =
        nil, now, unit, bar, token, stop, icon ~= nil
    slot.turnFire = fire ~= nil
end

-- 只刷新同一条点名。姓名暂不可用时先撤字，保留公开的读条身份到原截止点。
function Deep.refreshName(pull, item, unit, name, id, spell, now)
    local view = HUD.RaidView
    if pull.namedNative and not (_G.issecretvalue and (_G.issecretvalue(id) or _G.issecretvalue(spell))) and not id
        or not (_G.issecretvalue and _G.issecretvalue(name)) and not name then
        if not pull.namedMissing then
            view:HideCastTarget(item)
            if item.map == 2981 then Count("targetMissing") end
        end
        pull.namedMissing = true
    elseif pull.namedMissing then
        if view:ShowCastTarget(item, unit, pull.namedUntil - now, name, id, spell) then
            pull.namedMissing = nil
            if item.id == 1308207 and Context.capture and Context.Witness then Context:Witness("gazeTarget", item.id) end
            if item.map == 2981 then Count("targetShown") end
        end
    elseif not view:RefreshCastTarget(item, unit, name, id, spell) then
        Deep.clearTarget(pull)
    end
end

-- 同一条可能同时从目标、首领框和姓名板到达。只在准备喊本人时复核已有的同条入口。
-- 另一个入口已经换人、换条或目标不可读时不否定本次命中，也不用它替本次确认。
function Deep.targetResult(item, mine, known, now)
    if Context.capture and Context.Decision then
        Context:Decision(item, mine and "targetMine" or known and "targetOther" or "targetUnknown", now)
    end
end
function Deep.disputedTarget(pull, unit, id, bar, token, guid, now)
    if not pull.deep or not (bar or token) then return end
    for other, r in pairs(pull.deep.open) do
        -- 两个单位的条号可能不同。相同施法令牌只用于复核反证，不能据此认领目标。
        if other ~= unit and not r.channel and (bar and r.bar == bar or token and token == r.token)
            and not (r.token and token and r.token ~= token)
            and (not r.ends or r.ends > now) and not (guid and r.guid and guid ~= r.guid) then
            local _, current = API.NPC(other)
            if not (current and r.guid and current ~= r.guid) and SameTargetActor(unit, guid, other, current)
                and not API.ConfirmedDead(other) then
                local spell, finish, activeBar, name = API.Cast(other, false)
                if activeBar and activeBar == r.bar and (not finish or finish > now) then
                    local named = name and pull.castNames[name]
                    if spell and spell ~= id or named and named ~= id then return true end
                    -- 首领框可以接管临时单位。匿名入口或低优先级入口的旧目标不能否定新转向。
                    if (spell == id or named == id) and (not bossUnits[unit] or bossUnits[other]) then
                        -- 第二个入口只能否定，短名相同无需再次遍历团队做同名确认。
                        local target = API.Public(API.SpellTargetName(other))
                        if target and not target:find("-", 1, true) then
                            local me = API.Name("player")
                            -- 已确认本人的入口有时仅有全名。只用公开的角色部分排除异名。
                            if not me then
                                local full = API.Public(API.SpellTargetName(unit))
                                if type(full) == "string" then me = full:match("^([^-]+)%-") end
                            end
                            if me and target ~= me then return true end
                        elseif target then
                            local mine, known = API.TargetsPlayer(other)
                            if known and not mine then return true end
                        end
                    end
                end
            end
        end
    end
end

-- 个人行动跟随真实施法，不依赖减益组件是否开启。只对仍在读同条的黑龙核对公开目标。
function Deep.fireTurn(pull, record, now, bar, npc, guid, late)
    local unit, item = record.fireUnit, pull.items.fireball
    if guid and npc ~= 10184 or record.actor and record.actor ~= guid
        or not guid and not API.HostileBoss(unit) or pull.deep.flying == false
        or not Context:Observes(item) then return end
    local mine, known, name = API.TargetsPlayer(unit)
    if Context.capture then Deep.targetResult(item, mine, known, now) end
    if late and not (known and mine) then return end
    if mine and not record.shown[item.key] and Deep.disputedTarget(pull, unit, item.id, bar, record.token, guid, now) then
        if Context.capture and Context.Decision then Context:Decision(item, "targetDispute", now) end
        return true
    end
    if Context.capture and Context.Witness and mine then Context:Witness("mine", item.id) end
    local left = record.fireUntil - now
    if record.shown[item.key] and not record.away then
        if mine then return true end
        record.away = true
        Deep.withdrawSound(record)
        if pull.namedItem == item then Deep.clearTarget(pull) end
        Context:Hide(item)
    end
    if not mine and not pull.namedItem then
        Deep.target(pull, item, unit, bar, record.token, now, left, name, true, nil, nil, nil, guid, record.ends)
        return true
    end
    if not known or not mine or left <= .2 then return end
    if pull.namedItem == item then Deep.clearTarget(pull) end
    if not record.shown[item.key] then
        record.shown[item.key] = true
        if Signal(pull, item, "cast", left, now) then return true end
    end
    record.away = nil
    if pull.display[item] then Context:Emit(item, "cast", left, true) end
    return true
end

-- 同条第一次回查后目标仍未公开，只补查一次仍在施法的原单位。
-- 不读取原生标签，不从队友补看、施法时长或受限姓名推断本人。
function Deep.lateFire(pull)
    local record = pull.lateFire
    pull.lateFire = nil
    if not record or Context.pull ~= pull or pull.dead or record.done or record.success
        or record.shown.fireball or pull.latest[18392] ~= record or pull.units[record.fireUnit] ~= record
        or pull.deep.flying ~= true or not Context:Observes(pull.items.fireball) then return end
    local unit, now = record.fireUnit, API.Now()
    local row = pull.deep.open[unit]
    if not row or row.id ~= 18392 or row.bar ~= record.bars[unit] then return end
    if now >= record.fireUntil - .2 or now - record.at > .8 or not API.Hostile(unit) or API.ConfirmedDead(unit) then return end
    local npc, guid = API.NPC(unit)
    if guid ~= record.actor or not guid and not bossUnits[unit] then return end
    local id, finish, bar, name, _, active = API.Cast(unit, false)
    if not active or id ~= 18392 or not bar or record.bars[unit] ~= bar
        or name and name ~= "" and pull.castNames[name] ~= id
        or finish and math.abs(finish-record.fireUntil) > .15 then return end
    Deep.fireTurn(pull, record, now, bar, npc, guid, true)
end

-- 软目标切换、玩家换目标或目标自身换目标时，旧单位不再代表正在施法的黑龙。
function Deep.forgetFireAlias(pull, event)
    if Context.pull ~= pull or pull.dead then return end
    local unit = event == "PLAYER_SOFT_ENEMY_CHANGED" and "softenemy" or "targettarget"
    if pull.deep and pull.deep.groundUnit == unit then pull.deep.groundUnit = nil end
    if pull.items.nova and pull.deep then
        Deep.forgetGuard(pull, unit)
        if event == "PLAYER_TARGET_CHANGED" then Deep.forgetGuard(pull, "target") end
    end
    if pull.namedUnit == unit then Deep.lostTarget(pull) end
    if pull.checkUnit == unit then ClearCheck(pull) end
    if pull.units[unit] and pull.units[unit].id == 18392 then pull.units[unit] = nil end
    Deep.dropIcon(unit)
end

function Deep.iconTurn(pull, event, raw)
    local view = HUD.RaidView
    local icon = view and view.targetIcon
    local fire = pull.items.fireball and pull.latest[18392]
    local guard = pull.items.nova and pull.deep and pull.deep.open.targettarget
    if not (icon or pull.namedItem or fire or guard or pull.gazeLabel and (pull.gazeLabel.namedItem or pull.pierceLabel.namedItem))
        or Context.pull ~= pull or pull.dead then return end
    local unit = API.Public(raw)
    if not unit then return end
    if unit == "target" and pull.items.fireball then Deep.forgetFireAlias(pull, event) end
    if icon and icon.unit ~= unit then icon = nil end
    if fire and (fire.fireUnit ~= unit or fire.done or fire.success or pull.units[unit] ~= fire) then fire = nil end
    local slot = TargetUnit(pull, unit)
    local named = slot and slot.namedItem
    if not icon and not named and not fire then return end
    local now = API.Now()
    if named and slot.namedUntil <= now then named = nil end
    if fire and fire.fireUntil <= now then fire = nil end
    if not (icon or named or fire) then return end
    -- 凝视图标只亮一秒，点名保留三秒。图标提前撤下不能吞掉同帧的末次转向。
    local turnIcon = icon
    if named and slot == pull.gazeLabel then turnIcon = nil end
    if Deep.deferTurn(pull, turnIcon, now, Deep.iconTurn, fire, slot or icon and pull.gazeLabel) then return end
    local id, finish, bar, castName, _, casting, spell = API.Cast(unit, (icon and icon.item or named or pull.items.fireball).id == 1308207)
    local live = casting and (bar or id) and (not finish or finish > now) and API.Hostile(unit)
    local npc, guid, readID = nil, nil, id
    if live then
        local hyjal = pull.boss.map == 2981
        local d = pull.deep or pull
        if hyjal or fire or icon and d.iconActor or named and slot.namedActor then npc, guid = API.NPC(unit) end
        local known = castName and castName ~= "" and pull.castNames[castName]
        -- 公开异名可以否定旧点名。只有本次回读的明确编号才能让火球走本人复核。
        if known and id and known ~= id or not id and castName and castName ~= "" and not known
            or API.ConfirmedDead(unit) or hyjal and not npc and not bossUnits[unit] and not API.HostileBoss(unit)
            or fire and (fire.actor and fire.actor ~= guid or finish and math.abs(finish - fire.fireUntil) > .35) then
            live = false
        end
        id = id or known
        if icon and ((hyjal or d.iconActor) and guid ~= d.iconActor
            or finish and d.iconFinish and math.abs(finish - d.iconFinish) > .35) then live = false end
        if named and ((hyjal or slot.namedActor) and guid ~= slot.namedActor
            or finish and slot.namedFinish and math.abs(finish - slot.namedFinish) > .35) then live = false end
        if named and hyjal and finish then slot.namedUntil = math.min(slot.namedUntil, finish) end
    end
    if icon then
        if not live or icon.bar and bar ~= icon.bar or id and id ~= icon.item.id then view:HideTargetIcon()
        else view:RefreshTargetIcon() end
    end
    if fire and live and readID == 18392 and bar and fire.bars[unit] == bar
        and Deep.fireTurn(pull, fire, now, bar, npc, guid) then return end
    if named and (view.RefreshCastTarget or slot.namedMissing) then
        if not live or slot.namedBar and bar ~= slot.namedBar or id and id ~= (slot.namedSpell or named.id)
            and not (not slot.namedSpell and named.targetSpans and named.targetSpans[id]) then
            Deep.clearTarget(slot)
        else
            if id and named.map == 2981 then slot.namedSpell = id end
            Deep.refreshName(slot, named, unit, API.SpellTargetName(unit), id or slot.namedSpell, spell, now)
        end
    end
end

function Deep.clearTarget(slot, stopped)
    local item = slot.namedItem
    -- 只记最后一条已收的姓名到原截止点。切走、失去姓名和切换设置仍可正常接回。
    if stopped and item then
        slot.stoppedUnit, slot.stoppedActor, slot.stoppedUntil = slot.namedUnit, slot.namedActor, slot.namedUntil
        slot.stoppedBar, slot.stoppedToken, slot.stoppedSpell = slot.namedBar, slot.namedToken, slot.namedSpell or item.id
    end
    slot.namedPeer = nil
    slot.namedActor, slot.namedFinish = nil, nil
    slot.namedSpell, slot.namedMissing, slot.namedNative = nil, nil, nil
    slot.namedItem, slot.namedUnit, slot.namedBar, slot.namedToken, slot.namedUntil = nil, nil, nil, nil, nil
    local view = HUD.RaidView
    if item and view and view.HideCastTarget then view:HideCastTarget(item) end
end

function Deep.target(pull, item, unit, bar, token, now, left, name, read, rawID, rawSpell, personal, actor, finish, peer)
    local view = HUD.RaidView
    if not (item and item.castTarget and pull.display[item] and not pull.dead and left and left > .05
        and view and view.ShowCastTarget) then return end
    local slot = item == pull.items.pierce and pull.pierceLabel or pull
    local hyjal = item.map == 2981 and item.targetSpans
    if slot.stoppedUntil and now < slot.stoppedUntil and SameIconCast(bar, token, slot.stoppedBar, slot.stoppedToken)
        and slot.stoppedSpell == (API.Number(rawID) or item.id)
        and SameTargetActor(unit, actor, slot.stoppedUnit, slot.stoppedActor) then return end
    if slot.namedItem == item and slot.namedUnit ~= unit and slot.namedUntil > now and bar and bar == slot.namedBar
        and AliasConflict(actor, token, finish, slot.namedActor, slot.namedToken, slot.namedFinish, unit, slot.namedUnit) then return end
    -- 直接事件优先。同一施法接管现有文字，保留原截止时间和动画。
    if slot.namedPeer and not peer then
        if slot.namedItem == item and slot.namedUntil > now and bar and bar == slot.namedBar
            and (actor and actor == slot.namedActor or not actor and not slot.namedActor and API.SameUnit(unit, slot.namedUnit)) then
            if not read then name = API.SpellTargetName(unit) end
            if not (_G.issecretvalue and _G.issecretvalue(name)) and not name then return true end
            slot.namedPeer, slot.namedUnit, slot.namedToken = nil, unit, token or slot.namedToken
            slot.namedNative = _G.issecretvalue and (_G.issecretvalue(rawID) or _G.issecretvalue(rawSpell))
            slot.namedSpell = API.Number(rawID)
            if personal then
                if view:RefreshCastTarget(item, unit, name, rawID, rawSpell, true) then return true end
                Deep.clearTarget(slot)
                return
            end
            Deep.refreshName(slot, item, unit, name, rawID, rawSpell, now)
            return slot.namedItem == item and not slot.namedMissing
        end
        Deep.clearTarget(slot)
    end
    if slot.namedItem == item and slot.namedUntil > now then
        -- 同一次开读可能先从当前目标到达，再从姓名板到达。只有单位与条号
        -- 都能核实才交接，不把同一秒的两只怪、不同条或过期的名字拼在一起。
        local plate = observedUnits[unit] == "inPlate" and slot.namedUnit ~= unit
            and not bossUnits[slot.namedUnit] and observedUnits[slot.namedUnit] ~= "inPlate"
            and bar and bar == slot.namedBar and actor == slot.namedActor
            and (actor or slot.namedUnit == "target" and API.IsTarget(unit))
            and not (token and slot.namedToken and token ~= slot.namedToken)
            and not (finish and slot.namedFinish and math.abs(finish - slot.namedFinish) > .35)
        if hyjal and bar and bar == slot.namedBar then
            -- 跨位置已由上面的 AliasConflict 确认同源。仅移交已显示的姓名，
            -- 同一位置换人或首次补字仍要求原身份不变。
            if actor ~= slot.namedActor and (unit == slot.namedUnit or slot.namedMissing)
                or token and slot.namedToken and token ~= slot.namedToken
                or finish and slot.namedFinish and math.abs(finish - slot.namedFinish) > .35 then return end
            if plate or (slot.namedMissing and unit == slot.namedUnit) or (bossUnits[unit] and not bossUnits[slot.namedUnit]) then
                local id = API.Number(rawID)
                if id and slot.namedSpell and id ~= slot.namedSpell then return end
                if slot.checkBar == bar and slot.checkData.labelUntil and slot.checkUnit == slot.namedUnit then
                    slot.checkUnit, slot.checkData.token = unit, token
                end
                slot.namedUnit, slot.namedToken = unit, token or slot.namedToken
                slot.namedActor = actor
                slot.namedSpell = id or slot.namedSpell
                if slot.namedMissing or view.RefreshCastTarget then
                    Deep.refreshName(slot, item, unit, API.SpellTargetName(unit), slot.namedSpell or rawID, rawSpell, now)
                end
            end
            return not slot.namedMissing
        end
        if plate or bar and bar == slot.namedBar and bossUnits[unit] and not bossUnits[slot.namedUnit] then
            slot.namedUnit, slot.namedToken = unit, token or slot.namedToken
            -- 同条转由首领单位接管，重新核对姓名，保留原截止时间和入场动画。
            if not personal and view.RefreshCastTarget then
                if not read then name = API.SpellTargetName(unit) end
                Deep.refreshName(slot, item, unit, name, rawID, rawSpell, now)
                return slot.namedItem == item
            end
        end
        if personal and view.RefreshCastTarget and not view:RefreshCastTarget(item, unit, name, rawID, rawSpell, true) then
            Deep.clearTarget(slot)
            return
        end
        return true
    end
    local visual = HUD.RaidSettings:Visual(item, false)
    local layout = hyjal and HUD.RaidSettings:Read(false).layout
    if not visual or visual.targetMode == "off" or layout and (not layout.alert.show or not layout.timeline.show) then
        if hyjal then Count("targetHidden") end
        return
    end
    if not read then name = API.SpellTargetName(unit) end
    -- 第二返回值只表示缺姓名。关闭、避重或画面冲突均不值得单独复查。
    local missing = not (_G.issecretvalue and _G.issecretvalue(name)) and not name
    -- 海山只保留公开条号、施法者与截止点。初次缺姓名，仍可由原条的转目标事件补字。
    if Context.capture and Context.Decision then
        if missing then Context:Decision(item, "targetMissing", now)
        elseif personal then Context:Decision(item, "targetSelf", now) end
    end
    if missing and not hyjal then return nil, left end
    local shown = not missing and view:ShowCastTarget(item, unit, left, name, rawID, rawSpell, personal)
    if Context.capture and Context.Decision and not missing then
        Context:Decision(item, not shown and "targetBlocked" or peer and "targetPeer"
            or _G.issecretvalue and _G.issecretvalue(name) and "targetPrivate" or "targetShown", now)
    end
    if hyjal then Count(shown and "targetShown" or "targetMissing") end
    if shown or missing and bar then
        slot.namedItem, slot.namedUnit, slot.namedBar, slot.namedToken = item, unit, bar, token
        slot.namedUntil, slot.namedSpell, slot.namedMissing = now + left, API.Number(rawID), missing or nil
        slot.namedActor, slot.namedFinish = actor, finish
        slot.namedPeer = peer
        slot.namedNative = _G.issecretvalue and (_G.issecretvalue(rawID) or _G.issecretvalue(rawSpell))
        if Context.capture and Context.Witness and shown and not peer and item == pull.items.fireball then
            Context:Witness("fireTarget", item.id)
        end
        if shown then return true end
    end
    if missing then return nil, left end
end

function Deep.targetEdge(slot, event, token, bar, id)
    local item = slot.namedItem
    -- 凝视引导中途可能重发开读并换号。等通过双蛛校验后再交接原行，不能先撤再画。
    if item.id == 1308207 and event == "UNIT_SPELLCAST_CHANNEL_START" and (not id or id == item.id) then return end
    local conflict = bar and slot.namedBar and bar ~= slot.namedBar
        or token and slot.namedToken and token ~= slot.namedToken
        or id and id ~= item.id and not (item.targetSpans and item.targetSpans[id]
            and (item.map ~= 2981 or not slot.namedSpell or id == slot.namedSpell))
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        if conflict then Deep.clearTarget(slot) end
    elseif not conflict and (bar and bar == slot.namedBar or token and token == slot.namedToken
        or id and not slot.namedBar and not slot.namedToken) then
        Deep.clearTarget(slot, true)
    end
end

-- 公开单体读条用目录身份。匿名时只接受本场机制可以区分的读条，
-- 同时保留客户端的真实法术文字。这个分支不向计时、光环或语音提供任何命中。
function Deep.castLabel(pull, unit, id, bar, token, now, finish, length, npc, guid, rawID, rawSpell)
    local b, items, d = pull.boss.boss, pull.items, pull.deep
    local item = id and pull.targetItems and pull.targetItems[id]
    if id and not item or guid and not npc or pull.dead then return end
    if b == 1084 then
        -- 守卫和黑龙经常同时读条。没有可绘制的法术身份时，不能凭三秒读条套用火球术。
        if id or d.flying == false or d.breathAt and now - d.breathAt < 6
            or length and math.abs(length - 3) > .2
            or npc and npc ~= 10184 or not npc and not API.HostileBoss(unit)
            or not (_G.issecretvalue and (_G.issecretvalue(rawID) or _G.issecretvalue(rawSpell))) then return end
        item = items.fireball
    elseif b == 3489 then
        if npc and npc ~= 259902 and npc ~= 271308 or not npc and not API.HostileBoss(unit) then return end
        if npc and (id == 1292327 and npc ~= 271308 or id == 1308194 and npc ~= 259902) then return end
        if not id then
            local spider = d.spiders[unit]
            if npc == 259902 or spider and spider.small then return end
            if not length or math.abs(length - 2) > .17 then return end
            item = items.pierce
        end
        if d[item == items.pierce and 271308 or 259902] then return end
    elseif pull.boss.map == 2981 then
        if b == 3347 then
            if npc and npc ~= 250083 then return end
            if not bossUnits[unit] and not API.HostileBoss(unit) then return end
        elseif npc and npc ~= pull.boss.npc or not npc and not API.HostileBoss(unit) then return end
        if not id then
            item = items.timeline
            if not (_G.issecretvalue and (_G.issecretvalue(rawID) or _G.issecretvalue(rawSpell))) then return end
            if length then
                if b == 3340 and math.abs(length - 2) > .2 and math.abs(length - 4) > .2 then return end
                if (b == 3341 or b == 3346) and math.abs(length - 1.5) > .2 then return end
                if b == 3347 and length < 2 then return end
            end
        end
    else
        if not id then
            if b == 3486 and (not length or math.abs(length - 3) <= .2) then item = items.timeline
            elseif b == 3487 and length and math.abs(length - 3.5) <= .17 then item = items.orb
            -- 半秒读条不唯一。只让客户端直接画出实际法术，绝不据此触发打击光环。
            elseif b == 3490 and length and math.abs(length - .5) <= .1 and _G.issecretvalue
                and (_G.issecretvalue(rawSpell) or _G.issecretvalue(rawID)) then item = items.strike
            else return end
        end
        if not Deep.deepsActor(pull, unit, npc) then return end
    end
    if not item or not pull.display[item] or API.ConfirmedDead(unit) then return end
    local span = finish and finish - now or length or item.duration or item.targetSpans and item.targetSpans[id]
        or (b == 3341 or b == 3346) and 1.5 or b == 3340 and 4 or (item == items.cocoon and 4)
        or (item == items.slam and 1) or (item == items.strike and .5) or 3
    if id then return Deep.target(pull, item, unit, bar, token, now, span, nil, false, id, nil, nil, guid, finish) end
    return Deep.target(pull, item, unit, bar, token, now, span, nil, false, rawID, rawSpell, nil, guid, finish)
end

-- 队友切空后收到的中断也约束直接回读，避免旧条从另一入口恢复。
local function rejectedPeerBar(s, bar, guid, now)
    return bar == s.blocked and guid == s.blockedActor and s.blockedUntil > now
        or bar == s.lostBar and now < s.lostUntil and (s.lostStopped or not guid or guid ~= s.lostActor)
end

-- 选回正在施法的敌人时客户端不一定重发开读。只补有明确截止点的目标文字，
-- 不把回读伪造成一次开读，不触发个人口令、图标、阶段或时间轴。
function Deep.resumeLabel(pull, unit, npc, guid, checked)
    if pull.dead or not (pull.targetItems or pull.items.fireball) then return end
    local now = API.Now()
    if pull.gazeLabel and pull.gazeLabel.detached then Deep.resumeGaze(pull, unit, now) end
    if pull.namedItem and pull.namedUntil > now and not pull.namedPeer
        and not (pull.peerSpec and observedUnits[unit] == "inPlate" and pull.namedActor and pull.namedBar
            and (pull.namedUnit == "target" or pull.namedUnit == "focus")) then return end
    if not checked then
        if not API.Hostile(unit) then return end
        npc, guid = API.NPC(unit)
    end
    if guid and not npc or not npc and not API.HostileBoss(unit) or API.ConfirmedDead(unit) then return end
    if npc and npc ~= pull.boss.npc and pull.boss.boss ~= 3347 and pull.boss.boss ~= 3489 then return end
    local id, finish, bar, name, length, active, spell = API.Cast(unit, false)
    if not active or not bar or not finish or finish <= now + .2 then return end
    local peer = pull.peerTargets
    if peer and rejectedPeerBar(peer, bar, guid, now) then return end
    if name and name ~= "" then
        local known = pull.castNames[name]
        if not id and not known or known and id and known ~= id then return end
        id = id or known
    end
    -- 明确的火球即使起点受限，仍可在重新选中后按公开截止点恢复文字。
    if not length and id == 18392 and pull.items.fireball and pull.deep.flying then length = 3 end
    if not length or finish - now >= length - .05 then return end
    if pull.items.fireball and id == 18392 then
        if pull.deep.flying == false or math.abs(length - 3) > .2 then return end
        Deep.target(pull, pull.items.fireball, unit, bar, nil, now, finish - now, nil, false, id, nil, nil, guid, finish)
    elseif (id and pull.targetItems and pull.targetItems[id]) or (not id and pull.items.fireball) then
        Deep.castLabel(pull, unit, id, bar, nil, now, finish, length, npc, guid, nil, spell)
    end
end

function Deep.plateLabel(pull, event, rawUnit)
    if Context.pull ~= pull or pull.dead then return end
    local unit = API.Public(rawUnit)
    if observedUnits[unit] ~= "inPlate" then return end
    if Context.capture then Deep.change(event, unit) end
    if pull.deep and pull.deep.sonya then Deep.sonyaPlate(pull, unit) end
    Deep.resumeLabel(pull, unit)
end

-- 队员目标仅用于找到施法单位。点谁仍由该单位的施法目标决定。
-- 不注入开读事件，不驱动时间轴、个人动作、减益、图标或声音。
do
    Deep.peerSpecs = {
        [1084] = {key="fireball", id=18392, span=3},
        [3347] = {key="timeline", id=1280472, span=3, npc=250083},
        [3487] = {key="orb", id=1295752, span=3.5},
        [3490] = {key="strike", id=1292387, span=.5},
    }
    local task = "raid.peer-target"
    local options = {moduleId=HUD.PRODUCT_ID, traceName="YHUD.Raid", units={}}
    local targets, slots = {}, {}
    for i=1,40 do
        local member = "raid"..i
        options.units[i], targets[member], slots[member] = member, member.."target", i
    end

    local function candidate(pull, member)
        local unit = targets[member]
        local identity = API.PeerIdentity(member)
        if not identity or not API.IsPeer(member) or API.ConfirmedDead(member) then return end
        local npc, guid = API.NPC(unit)
        if guid then
            if npc ~= (pull.peerSpec.npc or pull.boss.npc) then return end
        elseif API.Level(unit) ~= -1 or pull.boss.boss == 3347 and not API.UsesMana(unit) then return end
        if API.Hostile(unit) and not API.ConfirmedDead(unit) then return identity, guid end
    end

    local function release(pull, s)
        -- 失去最后一个观察位置时立即停查。原条到期前仍可用公开身份接收迟到的中断。
        if s.bar and s.ends then
            s.lostBar, s.lostActor, s.lostUntil = s.bar, s.actors[s.member], s.ends
            s.lostToken = s.token
            s.lostStopped = s.bar == s.blocked and s.lostActor == s.blockedActor
        end
        if pull.namedPeer then Deep.clearTarget(pull) end
        s.member, s.bar, s.token, s.at, s.ends, s.last = nil, nil, nil, nil, nil, nil
    end

    local function block(pull, s, bar, guid, now)
        s.blocked, s.blockedActor, s.blockedUntil = bar, guid, now+pull.peerSpec.span
    end

    local function update(pull, s, member, turning)
        local identity, guid = candidate(pull, member)
        if member == s.member and (not identity or identity ~= s.members[member]
            or guid ~= s.actors[member] or turning and not guid) then
            -- 名单或目标已经换了，读条接口仍可能返回原条。新单位必须给出新条号。
            if identity and s.bar then block(pull, s, s.bar, guid, API.Now()) end
            release(pull, s)
        end
        s.members[member], s.actors[member] = identity, guid
    end

    local function allowed(pull, now)
        local d = pull.deep
        if pull.boss.boss == 1084 then
            if not d.flying or d.breathAt and now - d.breathAt < 6 then return false end
            local fire = pull.latest[18392]
            if fire and fire.fireUntil and fire.fireUntil > now and fire.shown.fireball and not fire.away then return false end
        end
        return true
    end

    local function sample(pull, s, now, transfer)
        local member, spec = s.member, pull.peerSpec
        local identity, guid = candidate(pull, member)
        if not identity or identity ~= s.members[member] or guid ~= s.actors[member] then
            release(pull, s)
            s.members[member], s.actors[member] = nil, nil
            return
        end
        if pull.namedMissing and pull.namedItem == s.item and pull.namedUntil > now then transfer = true end
        if not allowed(pull, now) or not transfer and pull.namedItem and not pull.namedPeer and pull.namedUntil > now then
            if pull.namedPeer then Deep.clearTarget(pull) end
            s.bar, s.token, s.last = nil, nil, nil
            return
        end
        local unit = targets[member]
        local id, finish, bar, name, length, active, spell = API.Cast(unit, false)
        local previous, explicitStrike = s.last, id == 1292387
        s.last = now
        if active and name and name ~= "" then
            local known = pull.castNames[name]
            if not id then id = known or false
            elseif known and id ~= known then id = false end
        end
        local native = id == nil and _G.issecretvalue and _G.issecretvalue(spell)
        if not active or not bar or rejectedPeerBar(s, bar, guid, now)
            or id ~= spec.id and not native
            or length and math.abs(length-spec.span) > (spec.id == 1292387 and .1 or .2)
            or finish and (finish <= now+.05 or finish > now+spec.span+.2)
            or native and (spec.id == 1292387 or spec.id == 1295752 and not length) then
            if pull.namedPeer then Deep.clearTarget(pull) end
            s.bar, s.token = nil, nil
            if active then s.last = nil end
            return
        end
        if transfer then
            if not guid or guid ~= pull.namedActor or bar ~= pull.namedBar or id ~= spec.id
                or finish and math.abs(finish-pull.namedUntil) > .35 then return end
            -- 队员回读没有施法令牌。已由直接开读确认的令牌仍能排除其他条的中断。
            s.bar, s.token, s.at, s.ends = bar, pull.namedToken, now, pull.namedUntil
        end
        -- 新选中的单位可能已经在读。没有截止时间时必须亲眼见到起点，
        -- 且不允许换条、换人、长帧后把旧观察续给新条。
        if bar ~= s.bar then
            if pull.namedPeer then Deep.clearTarget(pull) end
            -- 下一次探测已进收条区时，只放行刚见过空闲、身份和起止均公开的半秒打击。
            local urgent = explicitStrike and guid and not s.bar and previous and now-previous < .4
                and finish and length and math.abs(length-spec.span) <= .05
                and finish-now <= .25 and finish-length >= previous-.01
            s.bar, s.at = bar, now
            s.token = bar == s.lostBar and guid and guid == s.lostActor and now < s.lostUntil and s.lostToken or nil
            s.ends = finish or previous and now-previous < .4 and previous+spec.span or nil
            if not urgent then return end
        end
        if not s.ends or now+.05 >= s.ends or finish and math.abs(finish-s.ends) > .35
            or not finish and (not previous or now-previous > .4) and not transfer then
            if pull.namedPeer then Deep.clearTarget(pull) end
            block(pull, s, bar, guid, now)
            return
        end
        -- 星歌还会读 1.5 秒的奥术愤怒。确认本人且同条截止点不变，才计入切入前已读时间。
        -- 仍只交给原生控件绘制真实法术名，不按时间猜技能。
        if native and spec.id == 1280472 and now-s.at < 1.8
            and not (guid and length and finish == s.ends and now-(finish-length) >= 1.8) then return end
        local target = API.SpellTargetName(unit)
        if not (_G.issecretvalue and _G.issecretvalue(target)) and not target then
            if pull.namedPeer then Deep.clearTarget(pull) end
            return
        end
        if id then spell = nil end
        if transfer then
            pull.namedPeer, pull.namedUnit = true, unit
            pull.namedNative, pull.namedSpell = nil, id
        end
        if pull.namedPeer then
            Deep.refreshName(pull, s.item, unit, target, id, spell, now)
        else
            Deep.target(pull, s.item, unit, bar, s.token, now, s.ends-now, target, true, id, spell, nil, guid, finish, true)
        end
        -- 新行和原位交接共用成功回执。每场只跟一个技能，匿名原生绘制不反推编号。
        if id == spec.id and pull.namedPeer and not pull.namedMissing and pull.peerWitness ~= id
            and Context.capture and Context.Witness then
            if Context.Decision then Context:Decision(s.item, "targetPeer", now) end
            Context:Witness("peerTarget", id)
            pull.peerWitness = id
        end
    end

    local wake
    local function arm(pull, s)
        s.member = s.member or next(s.members)
        if not s.member then
            if s.queued then YUI.Monitor:CancelTask(pull, task); s.queued = nil end
        elseif not s.queued then
            s.queued = YUI.Monitor:ScheduleTask(pull, task, API.Now()+.2, wake)
            if not s.queued and pull.namedPeer then Deep.clearTarget(pull) end
        end
    end

    -- 切走当前目标时原位交接，只允许已核实的同一个施法者、同一条、同一法术。
    local function rememberDirect(pull, s)
        if s and pull.namedItem == s.item and not pull.namedPeer and pull.namedActor and pull.namedBar
            and pull.namedUntil > API.Now() then
            s.lostBar, s.lostActor, s.lostUntil = pull.namedBar, pull.namedActor, pull.namedUntil
            s.lostToken, s.lostStopped = pull.namedToken, false
        end
    end

    function Deep.lostTarget(pull)
        local s = pull.peerTargets
        if s and s.member and pull.namedItem == s.item and pull.namedActor and pull.namedBar
            and not pull.dead and pull.namedUntil > API.Now()+.05 then
            sample(pull, s, API.Now(), true)
            arm(pull, s)
            if pull.namedPeer then return end
        end
        rememberDirect(pull, s)
        Deep.clearTarget(pull)
    end

    function Deep.peerStop(pull, unit, bar, id, token)
        local s = pull.peerTargets or pull.peerStops
        if id and id ~= pull.peerSpec.id then return end
        if not bar then
            bar = token and (token == pull.namedToken and pull.namedBar
                or token == s.token and s.bar or token == s.lostToken and s.lostBar)
            if not bar then return end
        end
        local label = bar == pull.namedBar and pull.namedItem == s.item
        local named = label and not (token and pull.namedToken and token ~= pull.namedToken)
        local current = s.member and (bar == s.bar or named and pull.namedPeer)
            and not (label and not named or token and s.token and token ~= s.token)
        local lost = bar == s.lostBar and s.lostActor and not s.lostStopped and API.Now() < s.lostUntil
            and not (token and s.lostToken and token ~= s.lostToken)
        if not current and not lost and not named then return end
        local _, guid = API.NPC(unit)
        -- 旧条的迟到收条不能覆盖另一条已经确认的中断。
        if lost and guid == s.lostActor then s.lostStopped = true end
        if named and guid and guid == pull.namedActor or current and (guid and guid == s.actors[s.member]
            or not guid and not s.actors[s.member] and API.SameUnit(unit, targets[s.member])) then
            block(pull, s, bar, guid, API.Now())
            -- 同单位的收尾仍由 targetEdge 处理，避免同一次派发清两次。
            if named and unit ~= pull.namedUnit and guid == pull.namedActor then Deep.clearTarget(pull, true) end
        end
    end

    local function resetTarget(pull, slot)
        if slot.namedItem then Deep.clearTarget(slot) end
        if slot.pendingTurn then
            YUI.Monitor:CancelTask(pull, slot.turnKey or "raid.icon-turn")
            slot.pendingTurn = nil
        end
        slot.turnFrame = nil
        local check = slot.checkData
        if slot.checkBar and check and (check.targetRecord or check.labelUntil) then ClearCheck(pull, slot) end
    end

    function Deep.resetGaze(pull)
        local slot = pull.gazeLabel
        resetTarget(pull, slot)
        slot.chaseAt, slot.chaseFinish, slot.chaseToken, slot.chaseActor = nil, nil, nil, nil
        slot.alias, slot.detached = nil, nil
        for unit in pairs(slot.leads) do slot.leads[unit] = nil end
    end

    function Context:ResetRaidTargets(pull)
        Deep.cancelOpening(pull)
        -- 不能将倒地前的匿名开读与复活后的成功拼成完整施法。
        if pull.deep and (pull.boss.boss == 3486 or pull.boss.boss == 1084) then
            for _, row in pairs(pull.deep.open) do
                if row.clock == 1302131 or row.key == "raid.dragon" then Deep.retire(pull, row) end
            end
        end
        if pull.lateFire then
            YUI.Monitor:CancelTask(pull, "raid.fire-target")
            pull.lateFire = nil
        end
        if pull.items.fireball and pull.deep then pull.deep.groundUnit = nil end
        if pull.items.squall and pull.latest[1302882] then pull.latest[1302882].squallStart = nil end
        Deep.cancelSquall(pull)
        local rules = YUI.Sound and YUI.Sound.RaidRules
        if pull.squallTicket and rules and rules.CancelPending then rules:CancelPending(pull.squallTicket) end
        rememberDirect(pull, pull.peerTargets)
        resetTarget(pull, pull)
        -- 匿名雪球尚无点名记录，通用回查与专项回查都不能跨过倒地。保留已确认的活跃条供新转向复核。
        if pull.items.snowball and pull.deep then
            if pull.checkBar and not pull.checkID and pull.checkEvent == "UNIT_SPELLCAST_START" then ClearCheck(pull) end
            for _, row in pairs(pull.deep.open) do
                if not row.id and not row.channel then Deep.retire(pull, row) end
            end
        end
        if pull.gazeLabel then
            Deep.resetGaze(pull)
            resetTarget(pull, pull.pierceLabel)
        end
    end

    local function probe(pull)
        local s = pull.peerTargets
        if Context.pull ~= pull or not s or pull.dead then return end
        s.queued = nil
        if s.member then sample(pull, s, API.Now()) end
        arm(pull, s)
    end
    wake = function(pull) HUD:GuardRaidCall(probe, pull) end

    local function change(pull, raw)
        local member, s = API.Public(raw), pull.peerTargets
        if Context.pull ~= pull or not s or pull.dead or not slots[member] or slots[member] > s.size then return end
        update(pull, s, member, true)
        arm(pull, s)
    end
    local function turn(pull, event, raw)
        HUD:GuardRaidCall(change, pull, raw)
    end

    local function enabled(pull, item)
        local settings = HUD.RaidSettings
        if pull.dead or not item or not item.castTarget or not pull.display[item]
            or item == pull.items.fireball and not (pull.deep and pull.deep.flying)
            or not (settings and settings.IsEnabled and settings:IsEnabled() and settings.Read and settings.Visual) then return end
        local config = settings:Read(false)
        local layout = config and config.layout
        if not (layout and layout.alert and layout.alert.show) then return end
        local row = settings:Visual(item, false)
        local group = row and row.on and row.targetMode ~= "off" and layout[row.view or item.kind]
        return group and group.show
    end

    function Context:RefreshPeerTargets(pull, roster)
        local spec, s = pull.peerSpec, pull.peerTargets
        local item = spec and pull.items[spec.key]
        if not enabled(pull, item) then
            if s then
                release(pull, s)
                if s.queued then YUI.Monitor:CancelTask(pull, task) end
                YUI.Event:Off(s.listener)
                pull.peerTargets = nil
                -- 倒地期间不保留名单和监听，只让迟到的打断否定同一条。重启仍要重新核对成员。
                s.members, s.actors, s.listener, s.queued = nil, nil, nil, nil
                if s.blocked or s.lostActor then pull.peerStops = s end
            end
            return
        end
        if not s then
            s = pull.peerStops or {item=item}
            pull.peerStops = nil
            s.members, s.actors, s.size = {}, {}, 0
            pull.peerTargets, pull.RaidPeerTurn = s, turn
            s.listener = YUI.Event:On("UNIT_TARGET", "RaidPeerTurn", pull, options)
        elseif not roster then return end
        -- 只在启用和合并后的名单变更时初始化。平时只处理变化的槽位，
        -- 所有候选共用一个任务，一次最多核对一个施法单位。
        local size = API.RaidSize()
        for i=1,size do update(pull, s, options.units[i]) end
        for i=size+1,s.size do
            local member = options.units[i]
            if s.member == member then release(pull, s) end
            s.members[member], s.actors[member] = nil, nil
        end
        s.size = size
        arm(pull, s)
    end

    function Deep.peerFlight(pull)
        if pull.peerSpec then Context:RefreshPeerTargets(pull) end
    end
end

-- 公开读条缺姓名时只补字，不重放开读、计时或语音。原截止点始终是上限。
function Deep.recheckLabel(pull, unit, id, bar, check)
    local now = API.Now()
    local slot = id == 1292327 and pull.pierceLabel or pull
    if now - check.at > .5 or now >= check.labelUntil then return end
    if pull.boss.map == 2981 then
        if not pull.dead and slot.namedMissing and slot.namedBar == bar and slot.namedUntil == check.labelUntil then
            Deep.iconTurn(pull, "UNIT_TARGET", slot.namedUnit)
        end
        return
    end
    if slot.namedItem and slot.namedUntil > now then return end
    local observed, finish, currentBar, name = API.Cast(unit, false)
    if currentBar ~= bar or observed and observed ~= id
        or name and name ~= "" and (not observed or pull.castNames[name]) and pull.castNames[name] ~= id
        or finish and check.finish and math.abs(finish - check.finish) > .35 then return end
    local npc, guid = API.NPC(unit)
    if guid ~= check.guid or not API.Hostile(unit) then return end
    Deep.castLabel(pull, unit, id, bar, check.token, now, math.min(finish or check.labelUntil, check.labelUntil), nil, npc, guid)
end

local function PracticeCaster(pull, unit, spell)
    local npc = API.NPC(unit)
    local allowed = pull.boss.creatures
    if npc then
        if not allowed[npc] or pull.encounter and allowed[npc] ~= pull.encounter then return nil, -1 end
        return npc, 1
    end
    if not pull.encounter then return nil, 0 end
    local name = API.Name(unit)
    if pull.encounterName and name and pull.encounterName ~= name then return nil, -1 end
    local named = pull.encounterName and name == pull.encounterName
    if not named and not API.Hostile(unit) then return nil, 0 end
    local expected = pull.casts[spell]
    -- A public encounter and exact spell can survive loss of unit identity.
    -- Never infer the spell from the encounter, or accept a contradictory NPC.
    if API.IsTarget(unit) and not named and expected and expected[1]
        and allowed[expected[1].npc] == pull.encounter then
        return expected[1].npc, 3
    end
    if named or unit == "boss1" then
        for creature, encounter in pairs(allowed) do
            if encounter == pull.encounter then return creature, 2 end
        end
    end
    return nil, 0
end

function Context:ResetTestCasts(pull)
    if pull.checkBar then ClearCheck(pull) end
    pull.buffState, pull.paintAt, pull.lastStartBar = nil, nil, nil
    pull.targetEncounter, pull.targetMode = nil, nil
    for _, item in ipairs(pull.boss.items) do
        if item.npc then
            pull.signals[item.key], pull.latest[item.id] = nil, nil
        end
    end
end

-- -2 no verified unit, -1 inaccessible, 0 no public match, 1 confirmed.
-- A spell success and an aura change may be seconds apart and on different
-- tokens. Both paths share the same per-test signal, never a health guess.
local function RecordPracticeBuff(pull, item, state)
    if pull.buffState ~= state then
        pull.buffState = state
        Trace("testBuff", item.id, state)
    end
end

local function ProbePracticeBuff(pull, item, unit)
    if PracticeCaster(pull, unit, item.id) ~= item.npc then return end
    local present = ReadAura(unit, item.ids)
    RecordPracticeBuff(pull, item, present == nil and -1 or present and 1 or 0)
    if present and not pull.signals[item.key] then
        Signal(pull, item, "bossAura", 3, API.Now())
    end
    return true
end

function Context:CheckStockadeBuff(pull)
    if pull ~= self.pull then return end
    local item, view = pull.boss.practiceBuffs[pull.encounter], HUD.RaidView
    if not item then return end
    local npc, mode = PracticeCaster(pull, "target", item.id)
    local enabled = npc == item.npc and not pull.signals[item.key]
    if view and view.SetPracticeTarget then pcall(view.SetPracticeTarget, view, enabled, item.id) end
    if mode ~= pull.targetMode or pull.targetEncounter ~= pull.encounter then
        pull.targetMode, pull.targetEncounter = mode, pull.encounter
        Trace("testTarget", pull.encounter, mode, API.Hostile("target") and 1 or 0)
    end
    if pull.buffState == 1 then return end
    if not (ProbePracticeBuff(pull, item, "target") or ProbePracticeBuff(pull, item, "boss1")
        or ProbePracticeBuff(pull, item, "focus")) then
        RecordPracticeBuff(pull, item, -2)
    end
end

local function PracticeAura(pull, event, rawUnit)
    if pull ~= Context.pull or pull.dead then return end
    if event == "PLAYER_TARGET_CHANGED" or event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
        Context:CheckStockadeBuff(pull)
    else
        local unit = API.Public(rawUnit)
        if event == "UNIT_AURA" and unit == "target" then pull.targetUpdates = (pull.targetUpdates or 0) + 1 end
        local item = pull.boss.practiceBuffs[pull.encounter]
        if item and pull.buffState ~= 1 and observedUnits[unit] then ProbePracticeBuff(pull, item, unit) end
    end
end

-- A display request is neither an identification nor a trigger. No mechanic,
-- deadline, sound, or personal target can be inferred from what was painted.
local function Generic(pull, unit, rawID, bar, success, seconds, now, practiceNPC)
    if pull.dead or not pull.genericCast or not (_G.issecretvalue and _G.issecretvalue(rawID)) then return end
    if not pull.boss.practice or not pull.encounter or not (practiceNPC or API.IsTarget(unit)) then return end
    if success and bar and bar == pull.lastStartBar or pull.paintAt and now - pull.paintAt < 1.25 then
        Count("paintLimited")
        return
    end
    local view = HUD.RaidView
    if not (view and view.ShowGenericCast) then return end
    pull.paintAt = now
    local ok, shown = pcall(view.ShowGenericCast, view, rawID, math.min(6, math.max(1, seconds or 2)))
    local painted = ok and shown == true
    Count(painted and "paintOK" or "paintFailed")
    Trace("castPaint", nil, painted and 1 or 0, success and 1 or 0)
end

-- Late identification may align the clock, never replay a missed voice.
local timings = {
    [3338] = {1315307}, [3341] = {1286114, 1271632, 1271352}, [3343] = {1285990},
    [3345] = {1263086}, [3347] = {1289129}, [3348] = {1270643, 1315237},
}

-- Narrow observation sets keep unrelated units and encounters off the extra
-- path. 1289916 and 1280634 remain survey evidence, not alert items.
-- 1289916 also corroborates the crystal phase after a yell.
local castSurveys = {
    [3337] = { [1250316]=true },
    [3338] = { [1306438]=true, [1271848]=true },
    [3345] = { [1263086]=true, [1263726]=true },
    [3346] = { [1270498]=true, [1269546]=true, [1289434]=true },
    [3341] = { [1271414]=true, [1294914]=true },
    [3342] = { [1289916]=true, [1286043]=true },
    [3347] = { [1289129]=true, [1280472]=true, [1280634]=true },
    [3348] = { [1270643]=true, [1270648]=true },
    [3339] = { [1291107]=true, [1291080]=true, [1291088]=true, [1291019]=true, [1291383]=true },
    [3349] = { [1269904]=true },
}
local phaseSpells = {
    [3345] = { [1263726]=true, [1263086]=true },
    [3341] = { [1271632]=true, [1288388]=true },
    [3342] = { [1286043]=true, [1289916]=true, [1293889]=true },
    [3343] = { [1288850]=true, [1288961]=true, [1285990]=true, [1294274]=true, [1294270]=true },
    [3347] = { [1289137]=true, [1289136]=true, [1289145]=true },
    [3348] = { [1270643]=true, [1270648]=true },
}

local function SurveyCast(pull, event, unit, id, token, bar, guid, read, current, seconds, retry, interrupted)
    local target
    local boss = pull.boss.boss
    if boss == 3342 or boss == 3338 or boss == 3339 then target = API.TargetPresent(unit) end
    Context:SampleCast(event, unit, id, token, bar, guid, read, current, seconds, retry, target, interrupted)
end

-- 月神之怒只看女猎手的普通开读。长者使用怒气，增援也不能凭五秒读条入选。
do
    local task = "raid.moon-wrath"
    local function huntress(unit, npc, guid, exact, handoff)
        local hostile = handoff and API.Attackable or API.Hostile
        if not hostile(unit) or API.ConfirmedDead(unit) then return false end
        if guid or npc then return npc == 254160 or npc == 254161 end
        local level = API.Level(unit)
        if level ~= -1 and not (exact and not level) then return false end
        local api = YUI.API and YUI.API.Unit
        local power = api and api.GetPowerType and API.Number(api.GetPowerType(unit))
        return power == 0 or exact and not power
    end

    local function sameCast(pull, r, now, strict, id, finish, bar, name, length, active)
        if not active or id and id ~= 1306794 or bar and r.bar and bar ~= r.bar
            or finish and (finish <= now or math.abs(finish - r.expires) > .35)
            or not r.exact and length and math.abs(length - 5) > .2
            or not id and name and name ~= "" and pull.castNames[name] ~= 1306794 then return false end
        -- 仍在读月神之怒就不因别的开读事件撤条，接手另一条则还要对上条号或结束时间。
        return bar and bar == r.bar or id == 1306794 and (not strict or finish ~= nil)
    end

    -- 隐藏时长仍按原时点复查。交接时核对另一条是否还在，不能只看缓存的截止时间。
    local function recheck(pull, r, now, handoff)
        local unit = r.unit
        local npc, guid = API.NPC(unit)
        if guid ~= r.guid or not huntress(unit, npc, guid, r.exact, handoff) then return end
        local snap = r.check and CaptureCast("UNIT_SPELLCAST_START", unit, nil, nil, r.bar, nil, true)
        local id, finish, bar, name, length, active = API.Cast(unit, false, CaptureRead, snap)
        if not sameCast(pull, r, now, true, id, finish, bar, name, length, active)
            or not id and not r.exact and (pull.thornsDown or API.HasSpellTarget(unit)) then return end
        if r.check then
            if bar ~= r.bar then return end
            r.check, r.exact, r.expires = nil, id == 1306794, finish or r.expires
        end
        return true
    end

    -- 单个画面优先显示最先读完的一条。不同单位同时读时，收条只交接剩余时间。
    local function refresh(pull)
        if Context.pull ~= pull or pull.dead then return end
        local now, item, first, due = API.Now(), pull.items.moonWrath
        local old = pull.moonShown
        local handoff = old and (not pull.moonWrath[old.unit] or old.expires <= now)
        for unit, r in pairs(pull.moonWrath) do
            local verify = r.check and r.check <= now or handoff and not r.check
            if not pull.display[item] or r.expires <= now or verify and not recheck(pull, r, now, handoff) then
                pull.moonWrath[unit] = nil
            else
                local at = r.check or r.expires
                if not due or at < due then due = at end
                if not r.check and (not first or r.expires < first.expires
                    or r.expires == first.expires and (r.exact and not first.exact
                        or r.exact == first.exact and r == old)) then first = r end
            end
        end
        if old and (not first or old.exact and not first.exact) then Context:Hide(item) end
        if first and (not old or first.expires ~= old.expires or first.exact ~= old.exact) then
            if first.exact then pull.signals.moonWrath = first.at end
            Context:Emit(item, first.exact and "cast" or "candidate", first.expires - now, true)
        end
        pull.moonShown = first
        if due ~= pull.moonDue then
            pull.moonDue = due
            if due then YUI.Monitor:ScheduleTask(pull, task, due, Deep.moonWake)
            else YUI.Monitor:CancelTask(pull, task) end
        end
    end

    function Deep.moonWake(pull)
        pull.moonDue = nil
        HUD:GuardRaidCall(refresh, pull)
    end

    -- 同一施法者可同时出现于目标、焦点和姓名板。换目标仅解除该别名的绑定。
    function Deep.moonForget(pull, unit)
        local rows = pull.moonWrath
        if not (rows[unit] or unit == "target" and rows.targettarget) then return end
        rows[unit] = nil
        if unit == "target" then rows.targettarget = nil end
        refresh(pull)
    end

    function Deep.moonEdge(pull, event, unit, id, token, bar, checked)
        local rows, r = pull.moonWrath, pull.moonWrath[unit]
        if not r or event == "UNIT_SPELLCAST_CHANNEL_STOP" then return end
        local conflict = bar and r.bar and bar ~= r.bar or token and r.token and token ~= r.token
        local starting = event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
        if starting then
            if not conflict and (not id or id == 1306794) and event == "UNIT_SPELLCAST_START" then return end
        elseif conflict or id and id ~= 1306794 or not (bar and bar == r.bar or token and token == r.token
            or id == 1306794 and (r.guid or not (r.bar or r.token))) then return end
        local _, guid = API.NPC(unit)
        if guid ~= r.guid then return Deep.moonForget(pull, unit) end
        -- 目录外开读和引导不经过下方的普通读条核对。迟到时原条仍在，不能撤掉它和别名。
        if starting and not checked and sameCast(pull, r, API.Now(), false, API.Cast(unit, false)) then return end
        local shown = pull.moonShown
        for alias, other in pairs(rows) do
            if (other.group or other) == (r.group or r) then rows[alias] = nil end
        end
        refresh(pull)
        if Context.capture and Context.Witness and event == "UNIT_SPELLCAST_INTERRUPTED"
            and (bar and bar == r.bar or token and token == r.token)
            and shown and (shown.group or shown) == (r.group or r) and pull.moonShown and pull.moonShown ~= shown then
            local nextCast = pull.moonShown
            if shown.guid and nextCast.guid and shown.guid ~= nextCast.guid and shown.exact and nextCast.exact then
                Context:Witness("huntress", pull.items.moonWrath.id)
            elseif Deep.distinctNova(shown, nextCast.unit, nextCast.npc, nextCast.guid) then
                Context:Witness("huntress", pull.items.moonWrath.id, 2)
            end
        end
    end

    function Deep.moonStart(pull, unit, id, token, bar, now, finish, length, npc, guid)
        local exact = id == 1306794
        if pull.dead or not pull.display[pull.items.moonWrath] then return end
        if not exact and (pull.thornsDown or length and math.abs(length - 5) > .2
            or finish and (finish > now + 5.35 or not length and finish < now + 4.65)) then return end
        if not huntress(unit, npc, guid, exact) or not exact and API.HasSpellTarget(unit) then return end
        local rows, prev = pull.moonWrath, pull.moonWrath[unit]
        if prev and prev.guid == guid and prev.expires > now and (prev.exact or not exact) then return true end
        local r = {unit=unit, guid=guid, npc=npc, token=token, bar=bar, at=now, expires=finish or now+5, exact=exact}
        for _, other in pairs(rows) do
            if other.expires > now and not (guid and other.guid and guid ~= other.guid)
                and not Deep.distinctNova(other, unit, npc, guid)
                and (guid and other.guid == guid or token and token == other.token or bar and bar == other.bar) then
                r.group, r.at, r.expires = other.group or other, other.at, other.expires
                break
            end
        end
        if exact and not r.group then Trace("start", 1306794, r.expires - now, bar and 1 or 0) end
        if not exact and not length then r.check = now + 1.25 end
        rows[unit] = r
        if Context.capture and Context.Witness and npc then Context:Witness("npc", pull.items.moonWrath.id) end
        refresh(pull)
        return true
    end
end

-- 碎魂在束缚引导约 5 秒后出现。只安排一次静音提示，实际转火口令仍等新碎魂。
local function SoulDue(pull)
    local due, now = pull.soulDue, API.Now()
    pull.soulDue = nil
    if Context.pull ~= pull or pull.dead or not due or now < due - .05 or now > due + .8 then return end
    local item = pull.items.souls
    if not pull.display[item] or not pull.tetherAt or pull.signals.souls and pull.signals.souls >= pull.tetherAt then return end
    Trace("castShape", item.id, now - pull.tetherAt, 8)
    Context:Emit(item, "candidate", 2.5, true)
end

local function SoulWake(pull)
    HUD:GuardRaidCall(SoulDue, pull)
end

local function CancelTether(pull, interrupted)
    YUI.Monitor:CancelTask(pull, "raid.souls")
    Timeline:Souls(pull, "cancel", nil, nil, interrupted)
    pull.soulDue, pull.tetherAt, pull.tetherUnit, pull.tetherBar = nil, nil, nil, nil
    pull.tetherEstimated, pull.tetherAliases, pull.tetherConfirmed = nil, nil, nil
end

local function Tether(pull, unit, bar, at, estimated, token, confirmed)
    if pull.dead or not pull.items.souls then return end
    local same = pull.tetherAt and math.abs(at - pull.tetherAt) < 20
    if same and (estimated or math.abs(at - pull.tetherAt) >= 1) then return end
    local _, guid = API.NPC(unit)
    local first = same and pull.tetherAliases and pull.tetherAliases[pull.tetherUnit]
    local wasEstimated = pull.tetherEstimated
    if first and (guid and first.guid and guid ~= first.guid
        or not wasEstimated and token and first.token and token ~= first.token) then return end
    if not same or wasEstimated then
        pull.tetherAliases = {}
        pull.tetherUnit, pull.tetherBar, pull.tetherEstimated = unit, bar, estimated
    end
    if pull.tetherAliases then pull.tetherAliases[unit] = {bar=bar, token=token, guid=guid} end
    local actor = confirmed and guid or nil
    if same then
        -- 前摇与引导的条号可以不同。引导已经建立时，后到的确认还须对应原条或令牌。
        if actor and first and actor == first.guid and not pull.tetherConfirmed
            and (wasEstimated or bar and bar == first.bar or token and token == first.token) then
            pull.tetherConfirmed = true
            Timeline:Souls(pull, "confirm", pull.tetherAt, actor)
        end
        return
    end
    pull.tetherAt, pull.tetherConfirmed = at, actor ~= nil
    Timeline:Souls(pull, "begin", at, actor)
    local monitor = YUI.Monitor
    if pull.display[pull.items.souls] and monitor and monitor.ScheduleTask and monitor.CancelTask
        and monitor:ScheduleTask(pull, "raid.souls", at + 5, SoulWake) then pull.soulDue = at + 5 end
end

-- Record a delayed observation of an ambiguous cast without feeding it back to
-- OnCast. Replacing the sample invalidates both the bar and the scheduled work.
local function SurveyCheck(pull)
    pull.surveyCheck = nil
    local s = pull.sample
    if Context.pull ~= pull or pull.dead or not s or not s.survey then return end
    local elapsed = API.Now() - s.at
    if elapsed > 2.85 then return end
    local _, guid = API.NPC(s.unit)
    if guid ~= s.guid or not API.HostileBoss(s.unit) or API.ConfirmedDead(s.unit) then return end
    local snapshot = pull.items.souls and CaptureCast("UNIT_SPELLCAST_START", s.unit, nil, nil, s.bar, nil, true)
    local id, ends, bar, name, length = API.Cast(s.unit, false, CaptureRead, snapshot)
    if Context.capture then
        SurveyCast(pull, "UNIT_SPELLCAST_START", s.unit, nil, s.token, s.bar, guid, id, bar, length, true)
    end
    if not pull.items.souls then return end
    if bar and bar ~= s.bar or id and id ~= 1270498
        or not id and name and name ~= "" and pull.castNames[name] ~= 1270498
        or length and math.abs(length - 3) > .2 or ends and math.abs(ends - s.at - 3) > .25 then
        pull.sample = nil
        return
    end
    if elapsed >= 2.3 and bar == s.bar then
        Trace("castShape", 1270498, elapsed, 10)
        local lead = pull.field and pull.field.open[s.unit]
        if lead and lead.boss and not lead.channel and not lead.stopped and lead.bar == bar
            and lead.at == s.at and lead.guid == guid and not lead.can and lead.show ~= true
            and lead.spellTarget ~= true and (lead.show == false or lead.spellTarget == false)
            and HUD.RaidField.Match(pull, lead, 1270498) then
            s.tetherChecked = true
        end
        Tether(pull, s.unit, s.bar, s.at + 3, true, s.token)
        -- 首次较晚的束缚可能在转引导前丢失视野。只借原位置复查通过的长条，
        -- 不把别处中途出现的匿名引导认作同一条，也不授权回场行动。
        if not pull.legacy82 and s.tetherChecked and lead.show == false and lead.spellTarget == false
            and lead.power == 1 and pull.tetherEstimated and pull.tetherUnit == s.unit
            and pull.tetherBar == s.bar and pull.tetherAt == s.at + 3 then
            Timeline:Souls(pull, "opening", pull.tetherAt)
        end
    end
end
local function SurveyWake(pull)
    HUD:GuardRaidCall(SurveyCheck, pull)
end

local function ClearSample(pull)
    local s = pull.sample
    if s and s.breathWait then Timeline:DreamBreath(pull, s, API.Now(), true) end
    if s and s.hint then Context:Hide(s.hint) end
    if pull.surveyCheck then
        YUI.Monitor:CancelTask(pull, "raid.observe-cast")
        pull.surveyCheck = nil
    end
    if pull.windCheck then
        YUI.Monitor:CancelTask(pull, "raid.wind-check")
        pull.windCheck = nil
    end
    pull.sample = nil
end

-- 无条号时，临时单位只能在连续可见的同一次绑定中复核。不能把两个别名拼成一条。
local function HyjalUnitChanged(pull, event, raw)
    if Context.pull ~= pull then return end
    local unit = event == "PLAYER_TARGET_CHANGED" and "target"
        or event == "PLAYER_SOFT_ENEMY_CHANGED" and "softenemy"
        or event == "PLAYER_FOCUS_CHANGED" and "focus" or API.Public(raw)
    if not unit then return end
    if pull.boss.boss == 3348 then
        -- 匿名单位只在连续绑定期间有效。切回同一槽也不能拼接开场两口和短入梦。
        local s = pull.sample
        if pull.breathSource == unit then pull.breathSource = nil end
        if pull.dreamOpener ~= unit and pull.dreamSource ~= unit and not (s and s.unit == unit and not s.guid) then return end
        if pull.dreamSource == unit then pull.dreamSource = nil end
        if pull.dreamOpener == unit then pull.dreamOpener, pull.dreamPairAt = nil, nil end
        if s and s.unit == unit and not s.guid then ClearSample(pull) end
        if Context.capture then Deep.change(event, unit) end
        return
    end
    if pull.moonWrath then Deep.moonForget(pull, unit) end
    if pull.namedUnit == unit then Deep.lostTarget(pull) end
    if pull.iconItem then Deep.dropIcon(unit) end
    if Context.capture then Deep.change(event,unit) end
    local sample = pull.sample
    if sample and (sample.unit == unit or sample.peer == unit or unit == "target" and sample.tide
        and (sample.needsPair or sample.unit == "targettarget")) then ClearSample(pull) end
    if unit == "target" and pull.tideUnit == "targettarget" then pull.tideAt, pull.tideActor, pull.tideUnit = nil, nil, nil end
    local pace = pull.tidePace
    if pace and pace.actor == unit then pace.actor, pace.interval = nil, nil end
    if pull.tideActor == unit then pull.tideAt, pull.tideActor = nil, nil end
    if pull.checkUnit == unit then ClearCheck(pull) end
    if pull.wild then
        pull.units[unit] = nil
        if unit == "target" and pull.wild.sequence then Deep.clearChain(pull) end
        if pull.wild.plateUnit == unit then pull.wild.crowded = true end
        if pull.wild.unit == unit then Deep.cancelWild(pull, API.Now()) end
    end
    if pull.throwActor == unit then
        pull.throwActor, pull.throwCompleted = nil, nil
        Timeline:LegionWindow(pull, nil, API.Now(), true)
    end
    if pull.hyjalBars then
        Deep.retireHyjal(pull, unit)
        if pull.throwSeed and pull.throwSeed.unit == unit then pull.throwSeed = nil end
    end
    if pull.tetherAt and pull.tetherUnit == unit then
        local ref = pull.tetherAliases and pull.tetherAliases[unit]
        if pull.tetherEstimated or not pull.tetherBar or ref and ref.forecast then CancelTether(pull) end
    end
    if unit == "target" or unit == "focus" then Deep.resumeLabel(pull, unit) end
end

-- 仅在本次战斗内关联阶段；匿名身份只允许稳定的首领槽，绝不冒充 GUID 写进采样。
function Deep.phaseActor(pull, unit, npc, guid, exactSpell)
    local boss = pull.boss.boss
    if guid then
        if npc and (npc == pull.boss.npc or boss == 3347 or boss == 3339) then return guid end
        return
    end
    if not npc and (unit == "boss1" or bossUnits[unit] and (boss == 3347 or boss == 3339)) then
        -- 明确法术允许等级不可读，公开的普通等级仍然是反证。
        if exactSpell then
            local level = API.Level(unit)
            if not level or level == -1 then return unit end
        elseif API.HostileBoss(unit) then return unit end
    elseif not npc and not bossUnits[unit] and (boss == 3342 or boss == 3348 or boss == 3343)
        and API.SameBoss(unit) then
        -- 临时单位只能在客户端明确认同首领槽时提供本体阶段信号。
        local level = API.Level(unit)
        if level == -1 or exactSpell and not level then return "boss1" end
    end
end

-- 单首领的临时目标只用于同条复核，不作跨读条、跨单位的稳定身份。
local function MatchesBoss(pull, unit, npc, current)
    if pull.boss.boss == 3347 then
        local actor = Deep.phaseActor(pull, unit, npc, current)
        return actor and actor == pull.hurricaneActor
    end
    if npc then return npc == pull.boss.npc end
    return not current and (unit == "boss1" or not bossUnits[unit])
end

local function ActorMatches(pull, unit, guid, read, npc, current)
    if not API.HostileBoss(unit) then return false end
    -- 当前派发的采样可能已读过身份，包括明确的不可读；后续回调必须重新核验。
    if not read then npc, current = API.NPC(unit) end
    if guid and current ~= guid then return false end
    return MatchesBoss(pull, unit, npc, current), current
end

-- 变形只维护本场的一条普通读条。灵体会单独施放凝视，不能用它证明首领变形。
do
    local FORM, SPIRIT = 1269150, 256654
    local formAura = { FORM }
    local beast = { [1268774]=true, [1268815]=true, [1268826]=true }
    Deep.beast = beast
    -- 不读取聊天正文或发送者。喊话只是一个时间参照，不能据此判定召唤成功。
    function Deep.spiritYell(pull)
        if Context.pull ~= pull or pull.dead or pull.recovered then return end
        local s, now = pull.wild, API.Now()
        if s.yell and now - s.yell < .2 then return end
        s.priorYell, s.yell = s.yell, now
        if Context.capture then Context:WildInput(22, "player", 0, now) end
    end
    local function oneWave(at, previous, period)
        return previous and math.abs(at - previous - period) <= .5
    end
    local function singlePlate(pull)
        if Context.pull ~= pull then return end
        local s = pull.wild
        local at, unit, actor = s.plateAt, s.plateUnit, s.plateActor
        s.plateAt, s.plateUnit, s.plateActor = nil, nil, nil
        if not at or pull.dead or pull.recovered or s.crowded then
            s.anonPair = nil
            return
        end
        local period = s.platePeriod
        local paired = oneWave(at, s.yell, period) or oneWave(at, s.priorYell, period)
        if actor then
            paired = paired or oneWave(at, s.knownAt, period)
            s.knownAt = at
        else
            local nextPlate = unit ~= s.anonUnit and oneWave(at, s.anonAt, period)
            -- 喊话、两块不同槽位的单板，或连续三波单板。只保留首次对齐的节拍，
            -- 后面偏离节拍的杂怪、重绑和喊话不能移动它，也不能据此指认目标。
            if not pull.legacy82 and API.Now() - at <= .5 then
                if not s.anonPhase and nextPlate and s.anonPair then s.anonPhase = s.anonAt end
                if s.anonPhase then
                    local slot = math.floor((at - s.anonPhase) / period + .5)
                    local phase = s.anonPhase + slot * period
                    if slot > (s.anonSlot or 0) and math.abs(at - phase) <= .5 then
                        s.anonSlot = slot
                        Timeline:SpiritPreview(pull, phase)
                    end
                end
                s.anonPair = paired or nextPlate
            else
                s.anonPair = nil
            end
            paired = paired or nextPlate
            s.anonUnit, s.anonAt = unit, at
        end
        local due = actor and Timeline:SpiritPlate(pull, at, actor, paired)
        if Context.capture and (paired or due) then
            Context:WildInput(24, unit, 0, API.Now(), nil, due, actor and SPIRIT, actor, due ~= nil)
        end
    end
    function Deep.spiritPlate(pull, _, rawUnit)
        if Context.pull ~= pull or pull.dead or pull.recovered then return end
        local unit = API.Public(rawUnit)
        if observedUnits[unit] ~= "inPlate" or not API.Hostile(unit) then return end
        local npc, guid = API.NPC(unit)
        local s = pull.wild
        if guid then
            if npc ~= SPIRIT or s.plates[guid] or s.plateCount >= 128 then return end
            s.plateCount = s.plateCount + 1
            s.plates[guid] = true
        elseif npc or API.Level(unit) ~= 60 or not API.UsesRage(unit) then return end
        if API.ConfirmedDead(unit) or not API.IdleAdd(unit) then return end
        local now = API.Now()
        if Context.capture then Context:WildInput(23, unit, 0, now, nil, nil, npc, guid) end
        if s.plateAt then
            s.crowded = true
            return
        end
        s.plateAt, s.plateUnit, s.plateActor, s.crowded = now, unit, guid, nil
        YUI.Monitor:ScheduleTask(pull, "raid.spirit", now + .2, singlePlate)
    end
    -- 普通变形和猛击都只接受 boss1 的同一根读条。目标、焦点和姓名板不持有这条预测。
    function Deep.beastBinding(pull, _, unit)
        local chain = pull.wild.chain
        local r = chain and chain.formDue and chain or pull.wild.forms
        if not r or not r.formDue or unit and API.Public(unit) ~= "boss1" then return end
        local npc, guid = API.NPC("boss1")
        if pull.dead or guid ~= r.formActor or npc ~= pull.boss.npc
            or not API.Hostile("boss1") or API.ConfirmedDead("boss1") then
            Timeline:BeastCancel(pull, API.Now(), nil, nil, r)
        end
    end

    function Deep.beastEdge(pull, event, id, bar, token)
        local chain = pull.wild.chain
        local r = chain and chain.formDue and chain or pull.wild.forms
        if token and token == pull.wild.forms.rejectedFormToken and (not id or beast[id]) then return true end
        if not r.formDue then return end
        Deep.beastBinding(pull)
        if not r.formDue then return r ~= chain and event == "UNIT_SPELLCAST_SUCCEEDED" and beast[id] end
        local conflict = bar and bar ~= r.formBar or token and token ~= r.formToken
        if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
            if conflict or id and id ~= r.formSpell or event == "UNIT_SPELLCAST_CHANNEL_START" then
                -- 迟到的旧开读不能撤掉当前条。只有回读也换条或同条编号冲突才撤。
                local current, _, currentBar = API.Cast("boss1", false)
                if currentBar ~= r.formBar or current and current ~= r.formSpell then
                    Timeline:BeastCancel(pull, API.Now(), nil, nil, r)
                end
            end
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            if r ~= chain and beast[id] and (conflict or id ~= r.formSpell) then return true end
        elseif not conflict and (bar or token) and (not id or id == r.formSpell) then
            local now = API.Now()
            if event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED"
                or event == "UNIT_SPELLCAST_STOP" and now < (r.formCastEnd or r.formDue) - .2 then
                Timeline:BeastCancel(pull, now, bar, token, r)
            end
        end
    end

    local function king(pull, unit, npc, guid)
        if npc then
            if npc == pull.boss.npc or npc == 256466 then return guid or unit end
        elseif not guid and (unit == "boss1" or not bossUnits[unit] and API.SameBoss(unit)) then
            local level = API.Level(unit)
            if not level or level == -1 then return "boss1" end
        end
    end
    function Deep.wildSource(pull, unit, id, npc, guid)
        if guid and not npc or not API.Hostile(unit) or API.ConfirmedDead(unit) then return end
        if id == 1327369 then
            if npc == SPIRIT or not npc and not bossUnits[unit] then return guid or unit end
            return
        end
        local actor = king(pull, unit, npc, guid)
        -- 明确编号可来自未绑定首领槽的敌对骷髅。匿名读条不能靠这个分支认形态。
        if actor then return actor end
        if id ~= FORM and not beast[id] and not npc and not bossUnits[unit] and API.HostileBoss(unit) then return unit end
    end
    local function clearWildProbe(pull, s)
        if s.probeAt then
            s.probeAt = nil
            YUI.Monitor:CancelTask(pull, "raid.wild-probe")
        end
    end
    local function clearWildStop(pull, s)
        clearWildProbe(pull, s)
        if not s.stopDue then return end
        s.stopDue = nil
        YUI.Monitor:CancelTask(pull, "raid.wild-stop")
    end
    local function finish(pull, now, actor)
        local s = pull.wild
        if s.closed then return end
        clearWildStop(pull, s)
        s.closed, s.unit, s.live = true, nil, nil
        Timeline:Phase(pull, "wild_end", FORM, now, actor, s.stoppedDue)
    end
    function Deep.cancelWild(pull, now)
        local s = pull.wild
        clearWildStop(pull, s)
        if s.live then
            Timeline:Interrupted(FORM, now)
            s.oldBar, s.oldToken = s.bar, s.token
            pull.latest[FORM] = nil
        end
        s.unit, s.live, s.completed, s.timed, s.known, s.span = nil, nil, nil, nil, nil, nil
        s.longChecked, s.slotOnly = nil, nil
        s.modelActor, s.modelAt = nil, nil
    end
    -- 只有停条、没有成功时释放临时预测。保留迟到的明确成功或新形态光环的确认机会。
    local function wildStopDue(pull, _, now)
        local s = pull.wild
        if Context.pull ~= pull or Timeline.pull ~= pull or not s.stopDue or now < s.stopDue then return end
        -- 仅用于剔除迟到成功时已经过期的首招，停条本身不确认变形。
        s.stoppedDue = s.ends or s.at + 15
        s.stopDue, s.live, s.unit, s.known = nil, nil, nil, nil
        HUD:GuardRaidCall(Timeline.Interrupted, Timeline, FORM, now)
    end
    local function begin(pull, at, actor, ends)
        local s = pull.wild
        if s.live or s.closed then return end
        s.live = true
        Timeline:Phase(pull, "wild_start", FORM, at, actor, ends)
    end
    function Deep.wildCast(pull, unit, id, token, bar, actor, at, ends, success)
        local s = pull.wild
        if s.closed then return end
        if success then
            if s.live and (s.actor ~= actor and s.actor ~= "boss1" and actor ~= "boss1"
                or s.token and token and s.token ~= token or s.unit == unit and s.bar and bar and s.bar ~= bar) then return end
            return finish(pull, at, actor)
        end
        clearWildProbe(pull, s)
        s.known = true
        if not s.live then
            s.completed, s.stoppedDue = nil, nil
            s.unit, s.actor, s.at, s.ends, s.bar, s.token = unit, actor, at, ends, bar, token
            s.span = nil
            begin(pull, at, actor, ends)
        end
    end
    -- 仅跟踪连续绑定的当前目标。短条和两根三秒条都须同条完读。
    -- 最后一次开读仅用于画参考，不认形态、猛击或命中。
    function Deep.clearChain(pull)
        local seq = pull.wild.sequence
        pull.wild.sequence = nil
        if seq and seq.preview then Timeline:ChainPreview(pull, seq.preview, true) end
    end
    local function earlyForm(s, elapsed, tolerance)
        local t = s.forms.spec.times
        return math.abs(elapsed-t[1]) <= tolerance or math.abs(elapsed-t[2]) <= tolerance
            or math.abs(elapsed-t[3]) <= tolerance
    end
    function Deep.chainStart(pull, at, bar, token, npc, guid, length, ends)
        local s = pull.wild
        if not s.chain or s.closed or s.live or pull.legacy83 or pull.dead or pull.recovered or not pull.clockOrigin then return end
        local elapsed, seq = at - pull.clockOrigin, s.sequence
        if seq and seq.bar == bar and seq.guid == guid and seq.token == token and at - seq.at < .3 then return end
        if seq and (seq.guid ~= guid or seq.preview or seq.bar or at - seq.at > 18) then
            Deep.clearChain(pull)
            seq = nil
        end
        if not seq and not earlyForm(s, elapsed + 6, 4) then return end
        -- 人形可能连读多根短条，只保留最近一次完读。时长不可读时在成功边沿区分。
        local short = seq and not seq.form and earlyForm(s, elapsed + 6, 4)
            and (length and math.abs(length - 2) <= .16 or ends and math.abs(ends - at - 2) <= .2)
        local span = seq and not short and 3 or 2
        if not bar or npc and npc ~= pull.boss.npc or guid and not npc
            or length and math.abs(length - span) > .16 or ends and math.abs(ends - at - span) > .2
            or not API.HostileBoss("target") or API.ConfirmedDead("target") then return Deep.clearChain(pull) end
        if not seq then
            seq = {guid=guid}
            s.sequence = seq
        elseif seq.slam then
            local gap = at - seq.form
            if gap < 20 or gap > 22.5 or at - seq.slam < 4 then return Deep.clearChain(pull) end
            seq.preview = at
            Timeline:ChainPreview(pull, at)
        elseif seq.form then
            if at - seq.form < 9 or at - seq.form > 14.5 then return Deep.clearChain(pull) end
        elseif not short and (at - seq.short < .2 or at - seq.short > 1.9) then
            return Deep.clearChain(pull)
        end
        seq.unknownSpan = not length and not ends
        seq.at, seq.bar, seq.token, seq.span = at, bar, token, span
    end
    function Deep.chainEdge(pull, event, bar, token, id)
        local seq = pull.wild.sequence
        if id or event == "UNIT_SPELLCAST_CHANNEL_START" then return Deep.clearChain(pull) end
        if not seq.bar or seq.bar ~= bar or seq.token and token and seq.token ~= token then return end
        local now = API.Now()
        local dt = now - seq.at - seq.span
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            local short = not seq.form and (seq.span == 2 or seq.unknownSpan)
                and math.abs(now - seq.at - 2) <= .16 and earlyForm(pull.wild, seq.at - pull.clockOrigin + 6, 4)
            if not short and math.abs(dt) > .16 or not API.HostileBoss("target") or API.ConfirmedDead("target")
                or seq.guid ~= select(2, API.NPC("target")) then return Deep.clearChain(pull) end
            seq.bar = nil
            if short then seq.short = now
            elseif not seq.form then
                if not earlyForm(pull.wild, now - pull.clockOrigin, 3) then return Deep.clearChain(pull) end
                seq.form = now
            elseif not seq.slam then seq.slam = now end
        elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED"
            or event == "UNIT_SPELLCAST_STOP" and dt < -.16 then Deep.clearChain(pull) end
    end
    local function nearChange(pull, at)
        local timer = Timeline.pull == pull and Timeline.linked and Timeline.linked.forms
        if not timer or timer.canceled or timer.paused or timer.unboundDue then return false end
        return timer.due and math.abs(timer.due - at) <= (timer.liveWindow or timer.spec.window)
            or timer.lastDue and math.abs(timer.lastDue - at) <= (timer.liveWindow or timer.spec.window)
    end
    -- 模型和成功的先后不固定。匿名三秒条也可能是猛击，只校准同一首领的通用变形。
    local function pairModel(pull, now)
        local s = pull.wild
        if not s.completed or not s.modelAt or s.modelActor ~= s.completedActor then return end
        local dt = math.abs(s.completed - s.modelAt)
        if s.short then
            if dt > .5 or s.beastAt and now - s.beastAt < 3 or not nearChange(pull, s.completed) then return end
            s.beastAt = now
            Timeline:Phase(pull, "beast_change", nil, now, s.completedActor)
        elseif dt <= 1 then
            finish(pull, now, s.completedActor)
        end
        s.completed = nil
    end
    -- 起止都隐藏时，只在普通变形和猛击的三秒读条已结束后回查一次。
    -- 未绑定首领槽的敌对骷髅只在原观察位跟踪，不借用别名、模型或首领身份。
    local function sameWildActor(pull, s, unit, npc, guid)
        if s.slotOnly then return not npc and not guid and unit == s.actor end
        return king(pull, unit, npc, guid) == s.actor
    end
    local function probeWild(pull, now)
        local s = pull.wild
        if Context.pull ~= pull or Timeline.pull ~= pull or not s or not s.probeAt or now < s.probeAt then return end
        s.probeAt = nil
        local unit = s.unit
        if not unit or s.live or s.closed or s.known or pull.dead or pull.recovered or now - s.at > 5 then return end
        local npc, guid = API.NPC(unit)
        if not sameWildActor(pull, s, unit, npc, guid) or not API.HostileBoss(unit) or API.ConfirmedDead(unit) then
            return Deep.cancelWild(pull, now)
        end
        local snapshot = CaptureCast("UNIT_SPELLCAST_START", unit, nil, nil, s.bar, nil, true)
        local id, ends, bar, name, length, active = API.Cast(unit, false, CaptureRead, snapshot)
        if not active or bar ~= s.bar or id and id ~= FORM
            or name and name ~= "" and pull.castNames[name] ~= FORM
            or length and math.abs(length - 15) > .2 or ends and math.abs(ends - s.at - 15) > .35 then
            return Deep.cancelWild(pull, now)
        end
        if snapshot then Deep.retainInput(snapshot, true) end
        -- 姓名板可能直接消失，没有 STOP 和成功。最晚只等同条完成的原有宽限。
        local deadline = ends or s.at + 15
        if not YUI.Monitor:ScheduleTask(pull, "raid.wild-stop", deadline + .55, wildStopDue) then return end
        s.stopDue, s.longChecked, s.span, s.ends = deadline + .55, true, 15, deadline
        begin(pull, s.at, s.actor, s.ends)
    end
    local function wildProbeDue(pull, _, now)
        HUD:GuardRaidCall(probeWild, pull, now)
    end
    -- 十五秒条的同条复查只开放预测。进入野性形态还需成功和模型，或公开身份。
    function Deep.wildRead(pull, unit, token, bar, npc, guid, now, ends, length, retry, snapshot)
        local s = pull.wild
        if s.closed or s.live or pull.dead then return end
        if length and math.abs(length - 15) > .2 and math.abs(length - 3) > .2 then return end
        if retry and not (length and ends) then return end
        if not retry and ends and math.abs(ends - now - 15) > .35 and math.abs(ends - now - 3) > .35 then return end
        local actor = king(pull, unit, npc, guid)
        local probe = not retry and bar and not (length or ends or pull.recovered or pull.legacyField or pull.legacy81)
            and pull.clockOrigin and s.forms and now >= pull.clockOrigin + s.forms.spec.times[2]
        local slotOnly = not actor and probe and not npc and not guid and not bossUnits[unit] and unit ~= "targettarget"
        if not (actor or slotOnly) or not API.HostileBoss(unit) or API.ConfirmedDead(unit) then return end
        if not retry then
            local span = length or ends and ends - now
            if span and math.abs(span - 15) > .35 and (math.abs(span - 3) > .2 or not nearChange(pull, now + 3)) then return end
            if ends and length and math.abs(ends - now - length) > .35 then return end
            if s.unit and s.unit ~= unit then
                if s.unit == "boss1" and now - s.at < .4 then return end
                -- 其他位置的匿名回声不能拖后原条复查。明确的长条仍可接管。
                if s.probeAt and probe and (s.unit == "boss1" or unit ~= "boss1" and (not s.slotOnly or slotOnly)) then return end
            end
            if s.probeAt and s.unit == unit and s.bar == bar and not (token and s.token and token ~= s.token) then return end
            clearWildProbe(pull, s)
            s.longChecked, s.slotOnly = nil, slotOnly
            s.completed, s.stoppedDue = nil, nil
            s.unit, s.actor, s.at, s.ends, s.bar, s.token = unit, actor or unit, now, ends, bar, token
            s.span = span
            s.timed = length ~= nil and ends ~= nil
            local monitor = YUI.Monitor
            if probe and monitor and monitor.ScheduleTask and monitor.CancelTask
                and monitor:ScheduleTask(pull, "raid.wild-probe", now + 4, wildProbeDue) then
                s.probeAt = now + 4
            end
            return
        end
        if s.unit ~= unit or s.actor ~= actor or s.bar ~= bar or token and s.token and token ~= s.token
            or math.abs(length - 15) > .2 or math.abs(ends - s.at - 15) > .35
            or s.ends and math.abs(ends - s.ends) > .2 then return end
        local target = API.TargetPresent(unit)
        if snapshot then snapshot[7] = target == true and 1 or target == false and 0 or -2 end
        if s.timed and target == true or s.modelActor == actor and math.abs(s.modelAt - s.at) < 1 then
            begin(pull, s.at, actor, ends)
        end
    end
    function Deep.wildEdge(pull, event, unit, id, token, bar, read, npc, guid)
        local s = pull.wild
        if s.closed or pull.dead then return end
        -- 旧开读也可能晚于重开。条号可复用，有公开令牌时优先排除已取消的那次。
        if (not id or id == FORM) and token and token == s.oldToken then return true end
        if id == FORM and event ~= "UNIT_SPELLCAST_START" and bar and bar == s.oldBar
            and not (token and token == s.token) then return true end
        if s.unit ~= unit then return end
        local same = not (bar and s.bar and bar ~= s.bar or token and s.token and token ~= s.token)
            and (bar and bar == s.bar or token and token == s.token or id == FORM)
        if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
            if not same or id and id ~= FORM or event == "UNIT_SPELLCAST_CHANNEL_START" then
                Deep.cancelWild(pull, API.Now())
            end
            return
        end
        if not same or event == "UNIT_SPELLCAST_CHANNEL_STOP" then return s.live and id == FORM end
        local now = API.Now()
        if id and id ~= FORM then
            if not s.known then Deep.cancelWild(pull, now) end
            return
        end
        if event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
            Deep.cancelWild(pull, now)
            return true
        end
        if event == "UNIT_SPELLCAST_STOP" then
            clearWildProbe(pull, s)
            local deadline = s.ends or s.at + (s.span or (s.live and 15 or 3))
            if now < deadline - .35 then
                Deep.cancelWild(pull, now)
                return true
            elseif s.live and not s.stopDue then
                -- 正常停条可先于成功，沿用同条完成的容差，只等一次。
                s.stopDue = math.max(deadline, now) + .55
                local monitor = YUI.Monitor
                if not (monitor and monitor.ScheduleTask and monitor.CancelTask
                    and monitor:ScheduleTask(pull, "raid.wild-stop", s.stopDue, wildStopDue)) then
                    s.stopDue = now
                    wildStopDue(pull, nil, now)
                end
            end
            return
        end
        if event ~= "UNIT_SPELLCAST_SUCCEEDED" or id then return end
        clearWildStop(pull, s)
        s.unit = nil
        if not read then npc, guid = API.NPC(unit) end
        if not sameWildActor(pull, s, unit, npc, guid) or not API.Hostile(unit) or API.ConfirmedDead(unit) then
            if s.live then Deep.cancelWild(pull, now) end
            return
        end
        if s.live and s.known then
            if math.abs(now - (s.ends or s.at + 15)) <= .55 then finish(pull, now, s.actor)
            else Deep.cancelWild(pull, now) end
            return
        end
        local elapsed = now - s.at
        local short = math.abs(elapsed - 3) <= .2
        if not short and math.abs(elapsed - 15) > .35 or s.span and math.abs(elapsed - s.span) > .35
            or not API.HostileBoss(unit) then
            if s.live then Deep.cancelWild(pull, now) end
            return
        end
        if not s.slotOnly then
            s.completed, s.completedActor, s.short = now, s.actor, short
            pairModel(pull, now)
        end
        if s.live and s.longChecked and not short and bar == s.bar then
            -- 同条完整成功只保留首招的静音预计，迟到的模型仍可独立确认。
            s.live = nil
            return Timeline:Phase(pull, "wild_preview", FORM, now, s.actor)
        end
        if s.live then
            -- 仍等模型作证，不阻止下一次可靠开读。
            s.live = nil
            Timeline:Interrupted(FORM, now)
        end
    end
    function Deep.wildModel(pull, unit, npc, guid, now)
        local s = pull.wild
        if s.closed then return end
        local actor = king(pull, unit, npc, guid)
        if not actor or API.ConfirmedDead(unit) then return end
        if s.modelActor == actor and now - s.modelAt < .4 and not (s.completed and now - s.completed <= 1) then return end
        s.modelActor, s.modelAt = actor, now
        local form = ReadAura(unit, formAura)
        if Context.capture and Context.WildInput then Context:WildInput(21, unit, nil, now, nil, nil, npc, guid, form) end
        if form == true then finish(pull, now, actor) else pairModel(pull, now) end
    end

    -- 同轮多个单位的命中、本人新增与施法成功合并。形态光环也只作一次成功校时。
    function Deep.wildHit(pull, id, now, edge, ends, actor)
        local last = pull.wild[id]
        if id == 1327369 then
            -- 同一波先到的可能是无来源的光环。明确成功仍交给时间轴登记灵魂身份。
            if actor or not last or now - last > 3 then
                if Timeline:Observe(id, now, edge, ends, actor) then pull.wild[id] = now end
            end
            return
        end
        if last and now - last <= 3 then return end
        pull.wild[id] = now
        if beast[id] then pull.wild.beastAt = now end
        Timeline:Observe(id, now, edge, ends, actor)
    end

    -- 只消费客户端明确给出的新增列表。不扫团员，不把补扫、刷新、受限值和当前图标当作新增。
    -- 凝视和重度撕裂的获得与施法完成已逐轮对齐。恶毒缺少此项依据，只收施法。
    function Deep.readable(v)
        v = API.Public(v)
        if type(v) ~= "table" then return end
        local security = YUI.API and YUI.API.Security
        if security and security.CanAccessTable and security.CanAccessTable(v) == false then return end
        return v
    end
    function Deep.wildAdded(pull, unit, update)
        update = Deep.readable(update)
        if not update or API.Public(update.isFullUpdate) ~= false then return end
        local added = Deep.readable(update.addedAuras)
        if not added then return end
        for i = 1, #added do
            local aura = Deep.readable(added[i])
            local id = aura and API.Number(aura.spellId)
            if unit == "boss1" then
                if (id == FORM or beast[id] or id == 1269047) and not pull.wild.closed and API.Hostile(unit) and not API.ConfirmedDead(unit) then
                    local npc, guid = API.NPC(unit)
                    local actor = king(pull, unit, npc, guid)
                    local r = pull.wild.forms
                    if beast[id] and r and r.formDue and guid ~= r.formActor then
                        Timeline:BeastCancel(pull, API.Now())
                        actor = nil
                    end
                    local now = API.Now()
                    if id == 1269047 then
                        -- 换绑时刚读到的旧光环不能当作刚召唤。与队友新增减益沿用同一时间核对。
                        local span, expiry = API.Number(aura.duration), API.Number(aura.expirationTime)
                        if npc ~= 250079 or not guid or pull.dead or API.Public(aura.isFromPlayerOrPlayerPet) == true
                            or API.Public(aura.isHarmful) == true or expiry and expiry > 0
                            and (expiry <= now or span and span > 0 and math.abs(expiry - span - now) >= .5) then
                            actor = nil
                        end
                    end
                    if actor then
                        if Context.capture and Context.WildInput then
                            Context:WildInput(20, unit, id, now, API.Number(aura.duration), API.Number(aura.expirationTime), npc, guid)
                        end
                        if id == 1269047 then Timeline:Observe(id, now, "auraAdded", nil, guid)
                        elseif id == FORM then finish(pull, now, actor)
                        else Deep.wildHit(pull, id, now, "auraAdded", nil, npc == pull.boss.npc and guid) end
                    end
                end
            elseif (id == 1327369 or id == 1269603) and API.Public(aura.isFromPlayerOrPlayerPet) ~= true
                and API.Public(aura.isHarmful) ~= false then
                local now = API.Now()
                local duration, ends = API.Number(aura.duration), API.Number(aura.expirationTime)
                local last = pull.wild[id]
                if (not last or now - last > 3) and (not ends or ends <= 0
                    or ends > now and (not duration or duration <= 0 or math.abs(ends - duration - now) < .5)) then
                    if Context.capture and Context.WildInput then Context:WildInput(20, unit, id, now, duration, ends) end
                    Trace("auraOn", id, ends and ends - now, unit == "player" and 1 or 0)
                    Deep.wildHit(pull, id, now, "auraAdded", ends)
                end
            end
        end
    end
end

-- 专项复查已经取得同条编号，复用这次读取走正常的来源、去重和中断处理。
local function VerifiedRead(pull, row, npc, id, finish)
    row.readNPC, row.readID, row.readEnd = npc, id, finish
    OnCast(pull, "UNIT_SPELLCAST_START", row.unit, nil, nil, row.bar, nil, true, row)
end

local function WindCheck(pull)
    local s = pull.sample
    pull.windCheck = nil
    if Context.pull ~= pull or not s or s.id ~= 1285990 or pull.dead then return end
    local now, clock = API.Now(), Timeline:Candidate(pull, s.id)
    local left = s.at + s.span - now
    if left < .45 or left > 1.81 then return end
    local npc, guid = API.NPC(s.unit)
    if not clock or clock.origin ~= s.phase or clock.due ~= s.slot or guid ~= s.guid
        or not ActorMatches(pull, s.unit, s.guid, true, npc, guid) then
        ClearSample(pull)
        return
    end
    local snapshot = CaptureCast("UNIT_SPELLCAST_START",s.unit,nil,nil,s.bar,nil,true)
    local id, finish, bar, name, length, active = API.Cast(s.unit, false, CaptureRead, snapshot)
    -- 两边都拿不到条号不能算作同条。此时另需客户端确认原单位仍有普通读条。
    if bar ~= s.bar or not s.bar and not active or id and id ~= s.id or name and name ~= "" and name ~= pull.riskName
        or length and math.abs(length - s.span) > .12
        or finish and math.abs(finish - s.at - s.span) > .35 then
        ClearSample(pull)
        return
    end
    -- 跨过短读条后只提示剩余时间。候选接管圆环，不确认武装，不重播语音。
    if snapshot then Deep.retainInput(snapshot, true) end
    if bar and id == s.id then return VerifiedRead(pull, s, npc, id, finish) end
    Trace("castShape", s.id, now - s.at, 3)
    if bar then s.checked = true end
    if not pull.display[pull.risk] then return end
    local verified = bar and finish and name and pull.castNames[name] == s.id
    local anchored = clock.anchor == 1294274 and clock.index <= clock.phaseLimit
    if verified or anchored or clock.preparedDue == s.slot or clock.sentVisual then
        if clock.sentVisual and clock.alert then Context:Hide(clock.alert) end
        clock.sentVisual, clock.sentSound = false, clock.sentSound or false
    end
    if verified or anchored then
        if Signal(pull, pull.risk, "cast", left, now, true) then s.hint = pull.risk end
    elseif pull.previewDue ~= s.slot then
        pull.previewDue, s.hint = s.slot, pull.risk
        Context:Emit(pull.risk, "candidate", left, true)
    end
end

local function WindRetry(pull)
    HUD:GuardRaidCall(WindCheck, pull)
end

-- 军团最多五个首领槽并发。复核任务与槽绑定，离开战斗由 pull 一并取消。
local legionKeys, legionUnits = {}, {}

function Deep.retireHyjal(pull, unit, bar)
    local slots = pull.hyjalBars
    local row = slots and slots[unit]
    if not row or bar and bar ~= row.bar then return end
    slots[unit] = nil
    if row.pending then
        row.pending = nil
        YUI.Monitor:CancelTask(pull, legionKeys[unit])
    end
    if pull.throwHint == row then
        pull.throwHint = nil
        Context:Hide(pull.items.boulder)
    end
    if pull.waveHint == row then
        pull.waveHint = nil
        Context:Hide(pull.items.avalanche)
    end
end

-- 匿名尝试与正式命中分开。每条规则只保留固定的八位，无逐事件数组。
local function CastRoute(pull, bit)
    if not Context.capture then return end
    local item = pull.items.starfall or pull.items.scream or pull.items.boulder
    if item then Context:RecordCastRoute(item, bit) end
end

-- 同条回读只排除明确冲突。名称或时长不可读时，仍接受已公开的技能编号。
function Deep.legionConflict(pull, row, id, name, length)
    local span = id == 1291080 and 2 or id == 1291107 and 4
    if not span then return false end
    local named = name and pull.castNames[name]
    local tolerance = span == 2 and .12 or .2
    local other = id == 1291080 and pull.items.avalanche or pull.items.boulder
    if named and named ~= id or name and name ~= "" and name == other.name then return true end
    -- 首次已有公开编号时，只有吻合另一招的时长才是反证。匿名条补认仍需符合自身时长。
    if not row then
        return length and math.abs(length - (span == 2 and 4 or 2)) <= (span == 2 and .2 or .12)
    end
    return length and math.abs(length - span) > tolerance
        or row.length and math.abs(row.length - span) > tolerance
end

-- 只接原条成功。公开终点和时长都能否定匹配，不从成功时间倒推出开读。
function Deep.closedCast(pull, row, now, span, tolerance)
    local ends = row.ends or row.finish
    return not (pull.dead or pull.recovered or not pull.clockOrigin or row.at < pull.clockOrigin)
        and math.abs(now - row.at - span) <= tolerance
        and (not row.length or math.abs(row.length - span) <= tolerance)
        and (not ends or math.abs(ends - now) <= tolerance)
        and (row.guid or bossUnits[row.unit] or observedUnits[row.unit] == "inPlate")
        and not API.ConfirmedDead(row.unit)
end

local LegionWake
local function CheckLegion(pull, key)
    local unit = legionUnits[key]
    local row = pull.hyjalBars and pull.hyjalBars[unit]
    if not row or not row.pending or Context.pull ~= pull then return end
    row.pending = nil
    local now = API.Now()
    if pull.dead or now < row.at + row.delay - .02 or now - row.at > (row.earlyWave and 3.5 or row.delay + .4)
        or row.earlyWave and (not pull.throwCompleted or pull.throwActor ~= (row.guid or unit)
            or API.ConfirmedDead(unit))
        or not API.HostileBoss(unit) then return Deep.retireHyjal(pull, unit) end
    local npc, guid = API.NPC(unit)
    if guid ~= row.guid or guid and not npc then
        CastRoute(pull, 4)
        return Deep.retireHyjal(pull, unit)
    end
    local snap = CaptureCast("UNIT_SPELLCAST_START",unit,nil,nil,row.bar,nil,true)
    local id, finish, current, name, length, active = API.Cast(unit, false, CaptureRead, snap)
    local target = API.TargetPresent(unit)
    local rage
    if row.bar and (target == false or row.wave or row.longCheck and not finish) then rage = API.UsesRage(unit) end
    -- 只记录两种公开状态，不记录首领目标是谁。旧记录 0/1 不提供能量信息。
    if snap and target ~= nil then
        snap[7] = (target and 1 or 0) + (rage and 2 or rage == false and 4 or 0)
    end
    if pull.castSurvey and Context.capture then
        Context:SampleCast("UNIT_SPELLCAST_START",unit,nil,row.token,row.bar,guid,id,current,length,true,target)
    end
    local spell = id or name and pull.castNames[name]
    if row.bar and current == row.bar and (spell == 1291080 or spell == 1291107)
        and not Deep.legionConflict(pull, row, spell, name, length) then
        local ends = finish or row.finish
        if spell == 1291080 and row.expected and now < row.at + 2
            and (not ends or math.abs(ends - row.at - 2) <= .25) then
            return VerifiedRead(pull, row, npc, spell, finish)
        elseif spell == 1291107 and (not ends or math.abs(ends - row.at - 4) <= .35) then
            -- 雪崩没有目录时长。仅给余时回退提供四秒上限，不把估计传成实测结束点。
            if not ends then row.finish = row.at + 4 end
            return VerifiedRead(pull, row, npc, spell, finish)
        end
    end
    -- 身份冲突、换条、目标不可读都不能当作丢目标。
    if current ~= row.bar or id or name and name ~= "" or not row.bar and not active then
        if current ~= row.bar or not active then CastRoute(pull, 4)
        elseif id ~= 1291080 then CastRoute(pull, 32) end
        return Deep.retireHyjal(pull, unit)
    end
    -- 无条号必须在开读时已读到完整两秒区间。复核时不得改用另一条的结束时间。
    if row.finish then
        if finish and math.abs(finish - row.finish) > .12 then
            CastRoute(pull, 32)
            return Deep.retireHyjal(pull, unit)
        end
        finish, length = finish or row.finish, length or row.length
    end
    if row.wave then
        if row.longCheck and not finish then finish = row.at + 4 end
        -- 旧单位可能没收到停条。只让仍在显示的候选占住本轮。
        local previous = pull.waveHint
        if target and rage and row.hadTarget and active and finish and finish - now >= .5
            and math.abs(finish - row.at - 4) <= .2 and (not length or math.abs(length - 4) <= .2)
            and (not previous or previous.waveEnd <= now) and pull.display[pull.items.avalanche] then
            pull.waveHint, row.waveEnd = row, finish
            Context:Emit(pull.items.avalanche, "candidate", finish - now, true)
            return
        end
        -- 目标条件只管候选提示。同条仍在读，保留起点等明确编号，不再安排复查。
        if row.bar and active and pull.display[pull.items.timeline] then return end
        return Deep.retireHyjal(pull, unit)
    end
    -- 已见过巨石后才靠持续时间排除短条。只在手动打开雪崩时复用本次任务。
    if row.longCheck and row.hadTarget and target and rage and not finish and not length then
        -- 同一怒气首领刚完整投过巨石，复查提前到短条结束后。仍是静音候选，不补喊击飞。
        row.earlyWave = pull.throwCompleted and pull.throwActor == (guid or unit)
            and row.at >= pull.throwCompleted and row.at - pull.throwCompleted <= 18
        row.delay, row.wave, row.measure = row.earlyWave and 2.3 or 3.25, true, true
        row.pending = YUI.Monitor:ScheduleTask(pull, key, row.at + row.delay, LegionWake)
        if row.pending then return end
        row.wave = nil
    end
    if not row.expected then
        return Deep.retireHyjal(pull, unit)
    end
    -- 开始时间隐藏时可用同条 START 对照结束点。两端都隐藏时仅保留一条待完读的记录。
    if finish and math.abs(finish - row.at - 2) > .25 or length and math.abs(length - 2) > .12 then
        CastRoute(pull, 32)
        return Deep.retireHyjal(pull, unit)
    end
    if not target then
        local lost = target == false and row.hadTarget and now - row.at <= .31
        -- 同一怒气首领刚丢目标，或在第一次观察前就丢了且读条确实为两秒。
        -- 不用“目标为空”单独出声，不推断落点或个人点名。
        if row.bar and target == false and rage and (lost or finish and length) then
            if not FirstThrow(pull, guid, now, unit) then return Deep.retireHyjal(pull, unit) end
            Timeline:HintNext(pull, 1291080, row.at, now)
            local hint = pull.throwHint
            row.confirmed = true
            pull.throwHint = row
            local left = (finish or row.at + 2) - now
            if hint and hint.bar == row.bar and hint.guid == guid and math.abs(row.at - hint.at) <= .25 then
                -- 目标和姓名板同见一条，另一入口先出了静音条，只补声音。
                pull.signals.boulder = now
                Context:Emit(pull.items.boulder, "derived", left, false, true)
            else
                Signal(pull, pull.items.boulder, "derived", left, now)
            end
            return
        end
        if not (row.bar and lost and rage == nil and finish and length) then
            CastRoute(pull, 8)
            if row.bar and active and pull.display[pull.items.timeline] then return end
            return Deep.retireHyjal(pull, unit)
        end
    end
    if not pull.display[pull.items.boulder] then
        if row.bar and active and pull.display[pull.items.timeline] then return end
        return Deep.retireHyjal(pull, unit)
    end
    if not finish then
        if not row.bar then return Deep.retireHyjal(pull, unit) end
        if not row.follow then
            CastRoute(pull, 64)
            row.measure = true
            return
        end
        finish = row.at + 2
    end
    if finish - now < .5 then return Deep.retireHyjal(pull, unit) end
    local last = pull.signals.boulder
    if last and now - last < 6 or pull.lastThrowHint and now - pull.lastThrowHint < 6 then
        CastRoute(pull, 128)
        return Deep.retireHyjal(pull, unit)
    end
    pull.throwHint, pull.lastThrowHint = row, now
    Trace("castShape", 1291080, length, 9)
    Context:Emit(pull.items.boulder, "candidate", finish - now, true)
end

LegionWake = function(pull, key)
    HUD:GuardRaidCall(CheckLegion, pull, key)
end

local function WatchLegion(pull, unit, token, bar, now, length, finish, read, npc, guid, snapshot)
    -- 临时单位可能换人，必须在开读和复查时都能关联同一条。无条号只允许固定首领槽。
    if not observedUnits[unit] or not bar and not bossUnits[unit] or not API.HostileBoss(unit) then return end
    local monitor = YUI.Monitor
    if not (monitor and monitor.ScheduleTask and monitor.CancelTask) then return end
    if not read then npc, guid = API.NPC(unit) end
    if guid and not npc then return end
    -- 非首领槽不为已知时长不符的竞争施法追加采样。
    local axis = pull.display[pull.items.timeline]
    local expected = (axis or Context:Observes(pull.items.boulder))
        and (not length or math.abs(length - 2) <= .12)
    local wave = bar and length and math.abs(length - 4) <= .2 and (axis or pull.display[pull.items.avalanche])
    local longCheck = bar and not length and not finish and pull.display[pull.items.avalanche]
        and pull.throwActor == (guid or unit) and pull.signals.boulder and now - pull.signals.boulder >= 2
    if not expected and not wave and not longCheck and not (bossUnits[unit] and pull.castSurvey and Context.capture) then
        if pull.throwSeed and pull.throwSeed.unit == unit then pull.throwSeed = nil end
        return
    end
    local slots = pull.hyjalBars
    if not slots then slots = {}; pull.hyjalBars = slots end
    if slots[unit] and slots[unit].bar == bar then return end
    Deep.retireHyjal(pull, unit)
    local delay = wave and 2.3 or (expected or not length or length <= 2.2) and .25 or 1.65
    local row = { unit=unit, at=now, delay=delay, guid=guid, token=token, bar=bar, expected=expected }
    if bar and (expected or wave or longCheck) then
        row.wave, row.longCheck = wave, longCheck
        row.hadTarget = API.TargetPresent(unit)
        if snapshot and row.hadTarget ~= nil then snapshot[7] = row.hadTarget and 1 or 0 end
    end
    if finish then row.finish, row.length = finish, length end
    local seed = pull.throwSeed
    if seed and seed.unit == unit then
        pull.throwSeed = nil
        -- 仅同一轮的紧邻下一条。无公开身份时只接受连续绑定的姓名板，不能借目标或焦点拼接。
        row.follow = bar and seed.bar ~= bar and guid == seed.guid and now - seed.at <= 6
    end
    slots[unit] = row
    if not legionKeys[unit] then
        local key = "raid.legion." .. unit
        legionKeys[unit], legionUnits[key] = key, unit
    end
    row.pending = monitor:ScheduleTask(pull, legionKeys[unit], now + delay, LegionWake)
    if not row.pending then slots[unit] = nil end
end

-- 喷吐和尖啸分别按开读后 15 秒、17.5 秒排除竞争。时间只够给候选，
-- 语音另需同一首领的三秒完读、当前完整两秒条和延后复查。
local function TideWindow(pull, actor, now, finish, length)
    local pace = pull.tidePace
    if not pace then return true end
    if pace.scream and now - pace.scream < 17.5 then return false end
    if not pace.spit or now - pace.spit >= 15 or not pull.tideAt or now < pull.tideAt
        or pull.tideActor ~= actor or pull.tideUnit == "targettarget" then return true end
    return true, true, pace.verified and finish and length and math.abs(length - 2) <= .12
        and math.abs(finish - now - 2) <= .25
end

-- 连续两个合理间隔后取较短值，不能由两秒候选反推喷吐节奏。
local function MeasureSpit(pull, s, now)
    local actor = s.guid or s.unit
    if actor == "targettarget" and not s.checked then return end
    if actor ~= "targettarget" then
        local pace = pull.tidePace
        if not pace then pace = {}; pull.tidePace = pace end
        local gap = pace.actor == actor and s.at - pace.at
        if gap and gap >= 18 and gap <= 21 then
            if pace.interval then pace.period, pace.learned = math.min(gap, pace.interval), now end
            pace.interval = gap
        else
            -- 观察中断后不跨空档量间隔。同源短间隔反证会撤掉已学节奏。
            if gap and gap < 18 then pace.period = nil end
            pace.interval = nil
        end
        pace.at, pace.actor = s.at, actor
        local measured = s.checked and s.unit ~= "targettarget" and (not pace.spit or s.at - pace.spit >= 15)
        -- 换号完读只给静音候选作旁证，不能取得下一条的行动口令资格。
        pace.reseen = measured and s.reseenAt and s.at or nil
        pace.verified = measured and not s.reseenAt
        pace.spit = s.at
        -- 同源三秒读完只排下一次喷吐。长空档、离场或临时单位不能把上一段节奏带回来。
        if (s.guid or s.unit == "boss1") and not (pull.phaseEvidence and pull.phaseEvidence.away)
            and pull.display[pull.items.timeline] and not pull.recovered then
            Timeline:HintNext(pull, 1263726, s.at, now, gap and gap >= 15 and gap <= 21 and gap or nil)
        end
    end
    pull.tideAt, pull.tideActor, pull.tideUnit = now, actor, s.unit
    Trace("castShape", nil, now - s.at, 16)
end

-- 仅在同一匿名首领姓名板上保留一次换号前的起点。两次都要回读原条，
-- 任一条明确结束、身份冲突或改成可辨认的别技，都不能再合并。
function Deep.tideRebind(pull, s, token, bar, now, read, npc, guid)
    if not s.checked or s.reseenAt or s.guid or s.token ~= token or s.finish or s.length
        or s.returned or s.returning or s.needsPair or s.call or pull.dead or pull.recovered
        or observedUnits[s.unit] ~= "inPlate" or pull.phaseEvidence and pull.phaseEvidence.away then return end
    local elapsed = now - s.at
    if elapsed < .1 or not (s.id == 1263726 and elapsed <= .55
        or s.id == 1263086 and s.hint and s.gap and elapsed <= 1.6) then return end
    local matched, current = ActorMatches(pull, s.unit, nil, read, npc, guid)
    if not matched or current or API.ConfirmedDead(s.unit) then return end
    s.oldBar, s.bar, s.reseenAt, s.checked = s.bar, bar, now, nil
    return true
end

-- 目标的目标可以提供短期的读条样本，不能独自证明首领身份。
-- 新条必须同时出现在稳定单位上，公开条号、可读令牌均无冲突；仍复查原单位。
local function TidePair(s, unit, bar, token, guid, now, finish, length)
    if not s.needsPair or s.unit == unit or now - s.at > .1 or not bar or bar ~= s.bar
        or s.token and token and token ~= s.token or guid and s.guid and guid ~= s.guid
        or length and math.abs(length - 2) > .12 or finish and math.abs(finish - s.at - 2) > .25 then return end
    if unit == "targettarget" or s.unit == "targettarget" then
        s.peer, s.peerToken = unit, token
    end
end

-- 首轮偏晚仍可用同条完读定位第二轮。后续不按固定周期续排治疗预警。
function Deep.tideSample(pull, unit, token, bar, now, finish, length, read, npc, current)
    if not bar or not pull.clockOrigin or Timeline.pull ~= pull or not Context:Observes(pull.items.scream) then return end
    local r = Timeline.byID[1263086][1]
    if r.native or r.unboundDue or r.paused or r.adjusted then return end
    local matched, guid = ActorMatches(pull, unit, nil, read, npc, current)
    local temporary = not guid and unit == "targettarget"
    if not matched or not (guid or temporary or unit == "boss1" or observedUnits[unit] == "inPlate") then return end
    if pull.sample then
        TidePair(pull.sample, unit, bar, token, guid, now, finish, length)
        return true
    end
    local phase, actor = pull.phaseEvidence, guid or unit
    local elapsed = now - pull.clockOrigin
    local pace = pull.tidePace
    local ready, exclusive, call = TideWindow(pull, actor, now, finish, length)
    local opening = not temporary and not pull.recovered and not r.canceled and not (phase and phase.leftAt)
        and elapsed > 13 and elapsed <= 14 and not r.lastObservation
    if r.due and not (opening or exclusive) and (r.projection or elapsed >= 15) then return end
    -- 首批有两种实测间隔，按本次首轮完成点对齐迟发的一组。不跨离场、不延续预警。
    local first = r.confirmedIndex == 1 and r.lastObservation or pace and pace.opener
    local opener = first and first - pull.clockOrigin
    local second = not temporary and not pull.recovered and not r.canceled and not pull.secondScream
        and not (phase and phase.leftAt) and opener and opener >= 13 and opener <= 16
        and (opener <= 15 and math.abs(elapsed - 45) <= .65 or math.abs(now - first - 33.2) <= .65)
    local gap = pull.tideAt and now - pull.tideAt
    local pending = pull.tideActor == "targettarget"
    local linked = gap and gap >= 0 and gap <= 15 and (pending or pull.tideActor == actor)
    -- 新条明显早于下次喷吐，且刚有新的三秒完读，才放宽一秒限制。
    local before = linked and pace and pace.period and now - pace.learned <= 90 and pace.period - gap - 3
    local repeated = pace and pace.short and now - pace.short >= 18 and now - pace.short <= 34
    local early = before and before >= 1.5 and before <= 5
    -- 临时目标只能作旁证。最近十秒有三秒完读、与前一两秒实测间隔吻合，
    -- 还须在本条同时取得稳定单位和目标的目标的同条凭据。
    -- GUID 可读时仍保留上一条的观察位置，不能丢失双单位核对，也不能跨个体。
    local paired = pull.tideUnit == "targettarget" and linked and gap <= 10 and repeated
    local returned = phase and phase.away and phase.away == actor and phase.returned
    local returning = phase and phase.away == actor and not returned and phase.leftAt
    local firstBack = returned and now - returned <= 8 and not phase.returnCast
    if phase and phase.away then
        if not (returned or returning) then return end
        if returned and not phase.returnCast then
            phase.returnCast = now
            Trace("castShape", nil, now - returned, 20)
        end
    end
    if Context.capture and pull.tideSeen and now - pull.tideSeen > 30 then
        Trace("castShape", nil, now - pull.tideSeen, 23)
    end
    pull.tideSeen = now
    -- 三场实测最长间隔 53.4 秒。只让同源完整两秒条借用近期完读，不把空档当作回场。
    local recent = not temporary and pace and pace.source == actor and pace.scream and now - pace.scream <= 55
    local two = ready and (opening or second or exclusive or paired or linked and (gap <= 1 or early)
        or length and finish and (elapsed >= 15 or firstBack or returning))
        and (not length or math.abs(length - 2) <= .12)
        and (not finish or math.abs(finish - now - 2) <= .25)
    if linked then pull.tideAt, pull.tideActor, pull.tideUnit = nil, nil, nil end
    if not two and (length and math.abs(length - 3) > .12
        or finish and math.abs(finish - now - 3) > .25) then return end
    if elapsed < 15 and not two then CastRoute(pull, 16) end
    pull.sample = {unit=unit, token=token, guid=guid, bar=bar, at=now, tide=true,
        id=two and 1263086 or 1263726, span=two and 2 or 3, gap=linked and gap or nil,
        opening=opening, finish=finish, length=length, returning=returning,
        observeOnly=two and not (opening or second or paired or linked or firstBack or recent),
        call=two and call and (guid or unit == "boss1") and unit ~= "targettarget",
        second=second, needsPair=two and (pending or paired) and not second, returned=returned, early=early and gap > 1}
    return true
end

local function StartSample(pull, unit, token, bar, now, finish, length, read, npc, guid, snapshot)
    if pull.dead then return end
    if not bar then
        -- 无条号的候选不能校时。只为已启用的专项视觉提示保留状态。
        local item = pull.items.souls or pull.items.wind or pull.items.scream or pull.items.boulder
        if not item or not pull.display[item] or unit == "targettarget" then return end
        if item == pull.items.boulder and (not length or math.abs(length - 2) > .12
            or not finish or math.abs(finish - now - 2) > .25) then return end
    end
    if pull.boss.boss == 3339 then return WatchLegion(pull, unit, token, bar, now, length, finish, read, npc, guid, snapshot) end
    -- 通用复查优先 boss1。同帧星落也从该槽重新取整条，不能把姓名板条号拼到首领槽。
    if pull.sample and pull.sample.id == 1286114 and pull.sample.unit ~= unit
        and unit == "boss1" and bar and pull.sample.at == now then
        pull.sample = nil
    end
    if pull.sample then
        if pull.sample.needsPair and bar and not pull.sample.peer then
            Deep.tideSample(pull, unit, token, bar, now, finish, length, read, npc, guid)
        end
        return
    end
    if pull.items.scream and pull.phaseEvidence then
        local s = pull.phaseEvidence
        if s.away and not (s.returned or bar) or s.spitUntil and now < s.spitUntil then
            CastRoute(pull, 16)
            if Context.capture and Context.PhaseSample then Context:PhaseSample(1263086, 4) end
            return
        end
    end
    local options = timings[pull.boss.boss]
    if not options then
        if pull.boss.boss == 3340 and pull.display[pull.items.timeline] then
            -- 只保留同条成功所需的开始点，不加轮询或复查任务。
            if not bar or not MatchesBoss(pull, unit, npc, guid) or not API.HostileBoss(unit) then return end
            local span = length or finish and finish - now
            if span and math.abs(span-2) > .2 and math.abs(span-4) > .2 then return end
            pull.sample = {unit=unit, token=token, guid=guid, bar=bar, at=now, span=span or 4, shot=true,
                shotSpan=span, finish=finish, length=length}
            return
        end
        -- Keep ambiguous long casts observational until they can be separated
        -- from other spells. A measured duration never issues a dodge call.
        local tether = pull.items.souls
        local crystal = pull.boss.boss == 3342 and pull.phaseEvidence
        local phaseCast = crystal and (crystal.yell or crystal.crystalActor) and not crystal.crystal
        if not (tether or pull.castSurvey and pull.boss.boss == 3342 or phaseCast) then return end
        if tether and (length and math.abs(length - 3) > .2 or finish and math.abs(finish - now - 3) > .25) then return end
        if not API.HostileBoss(unit) then return end
        if not read then npc, guid = API.NPC(unit) end
        if not MatchesBoss(pull, unit, npc, guid) then return end
        pull.sample = {unit=unit, token=token, guid=guid, bar=bar, at=now, span=tether and 3 or 10, survey=true}
        local monitor = YUI.Monitor
        if monitor and monitor.ScheduleTask and monitor.CancelTask and (not tether and pull.castSurvey
            or tether and bar and (pull.display[tether] or pull.display[pull.items.timeline]) and (not length or math.abs(length - 3) <= .2)) then
            pull.surveyCheck = monitor:ScheduleTask(pull, "raid.observe-cast", now + (tether and 2.35 or 1.65), SurveyWake)
        end
        return
    end
    local selected, phase, span, slot, wakeShort
    for _, id in ipairs(options) do
        local r, window, seconds = Timeline:Candidate(pull, id, now)
        local short = r and r.wakeAt and not (r.closed or r.early or r.lightning)
            and now >= r.wakeAt + 9.7 and now <= r.wakeAt + 11.5
            and (not finish or math.abs(finish - now - 2) <= .12)
            and (not length or math.abs(length - 2) <= .12)
        if r and window and seconds and (short or math.abs(r.due - now - seconds) <= window
            and (not finish or math.abs(finish - now - seconds) < .35)
            and (not length or math.abs(length - seconds) <= .12))
            and (id ~= 1285990 or r.anchor == 1294274 and now - r.origin < 46
                or not r.anchor and not r.projection and bar and r.index <= 4
                or math.abs(r.due - now - seconds) <= 1) then
            if selected then return end
            selected, phase, span, slot = id, r.origin, seconds, r.due
            wakeShort = short
        end
    end
    if not selected then
        if pull.items.scream and Deep.tideSample(pull, unit, token, bar, now, finish, length, read, npc, guid) then return end
        if pull.items.starfall or pull.items.scream then
            local span = pull.items.starfall and 2.5 or 2
            local conflict = length and math.abs(length - span) > .12 or finish and math.abs(finish - now - span) >= .35
            CastRoute(pull, conflict and 32 or 16)
        end
        return
    end
    local matched
    matched, guid = ActorMatches(pull, unit, nil, read, npc, guid)
    if not matched then return end
    local hint, tideCall, tideGap
    if selected == 1263086 then
        local tide = pull.phaseEvidence
        local last = pull.signals.scream
        local ready, exclusive, verified = TideWindow(pull, guid or unit, now, finish, length)
        if not ready then return end
        tideCall = bar and verified and (guid or unit == "boss1") and unit ~= "targettarget"
        if exclusive then
            tideGap = now - pull.tideAt
            pull.tideAt, pull.tideActor, pull.tideUnit = nil, nil, nil
        end
        -- 首轮/回船时间窗之外不猜。时间受限时必须另有同一首领的喷吐作锚。
        local spit = tide and tide.spitUntil and tide.spitActor and tide.spitActor == (guid or unit)
            and math.abs(now + span - (tide.spitUntil - 3) - (tide.gap or 6)) <= 1
        if not tideCall and pull.display[pull.items.scream] and (finish and length or spit or exclusive) and (not last or now - last > span)
            and (not finish or finish - now > .2) then
            hint = pull.items.scream
        elseif not bar then
            -- 同帧的无锚目标不能占住后到的喷吐施法者。
            return
        end
    end
    pull.sample = {unit=unit, token=token, guid=guid, bar=bar, at=now, id=selected, span=span, phase=phase, hint=hint, slot=slot, finish=finish}
    if selected == 1315237 then
        pull.sample.wakeShort = wakeShort
        Timeline:DreamBreath(pull, pull.sample, now)
    end
    if tideCall then pull.sample.call, pull.sample.gap = true, tideGap end
    if selected == 1286114 then pull.sample.starLength = length end
    local monitor = YUI.Monitor
    if hint then
        Trace("castShape", selected, length, 3)
        Context:Emit(hint, "candidate", finish and finish - now or span, true)
    end
    if selected == 1285990 and monitor and monitor.ScheduleTask and monitor.CancelTask
        and (pull.display[pull.risk] or bar and pull.phaseEvidence and pull.phaseEvidence.arrowAt
            and Context:Observes(pull.items.windPrep)) then
        pull.windCheck = monitor:ScheduleTask(pull, "raid.wind-check", now + 1.2, WindRetry)
    end
end

-- 星落借用同条复查。月相内按轮次出候选，补音另核公开时长和首领身份。
local function CheckStarfall(pull, s, now, finish, read, npc, guid)
    local item = pull.items.starfall
    if not item or s.hint or pull.dead or now - s.at > .5 or not Context:Observes(item) then return end
    local r, window = Timeline:Candidate(pull, s.id)
    if not r or r.origin ~= s.phase or r.due ~= s.slot or math.abs(r.due - s.at - s.span) > window then
        CastRoute(pull, 16)
        return
    end
    if not ActorMatches(pull, s.unit, s.guid, read, npc, guid) then
        CastRoute(pull, 4)
        ClearSample(pull)
        return
    end
    -- 双火有明确施法目标。接口不可用、受限或没有目标均不改变原判据。
    if API.HasSpellTarget and API.HasSpellTarget(s.unit) then
        ClearSample(pull)
        return
    end
    local last = pull.signals.starfall
    if last and now - last < s.span or pull.previewDue == s.slot then CastRoute(pull, 128); return end
    local moon = Timeline.byID[1271351][1]
    local lunar = moon.lastObservation and (moon.lastEdge == "success" or moon.lastEdge == "auraAdded")
        or r.lastEdge == "success" and r.lastObservation == r.lastDue
    local left = (finish or s.finish or s.at + s.span) - now
    if s.starLength and finish and math.abs(finish - s.finish) <= .12
        and (s.guid or s.unit == "boss1" and lunar) then
        pull.previewDue, s.hint, s.starCue = s.slot, item, true
        if Context.capture and Context.Witness and not s.guid then Context:Witness("slot", item.id) end
        Signal(pull, item, "derived", left, now)
    elseif pull.display[item] then
        pull.previewDue, s.hint = s.slot, item
        Context:Emit(item, "candidate", left, true, false, 14)
    end
end

local function CheckForecast(pull, s, now, finish, read, npc, guid)
    if s.id == 1286114 then return CheckStarfall(pull, s, now, finish, read, npc, guid) end
    local item = s.id == 1263086 and pull.items.scream
    if not item or s.observeOnly or s.hint or pull.dead or now - s.at > .5 or not Context:Observes(item) then return end
    local r = Timeline:Candidate(pull, s.id)
    local tide = pull.phaseEvidence
    if s.tide then
        local current = Timeline.pull == pull and Timeline.byID[s.id][1]
        if not current or current.due and not (s.opening or current.projection and s.call) or current.native or current.unboundDue
            or current.paused or current.adjusted then return end
    elseif s.call then
        if not r or r.origin ~= s.phase or r.due ~= s.slot then return end
    elseif not r or r.origin ~= s.phase or r.due - s.at - s.span > .65
        or r.projection or r.origin ~= pull.clockOrigin then
        CastRoute(pull, 16)
        return
    end
    if s.needsPair and not s.peer then CastRoute(pull, 4); return end
    if s.returned and (not tide or tide.returned ~= s.returned or tide.away ~= (s.guid or s.unit)) then
        ClearSample(pull)
        return
    end
    if s.id == 1263086 and tide and (tide.away and not s.returned or tide.spitUntil and s.at < tide.spitUntil) then
        CastRoute(pull, 16)
        return
    end
    if not ActorMatches(pull, s.unit, s.guid, read, npc, guid) then
        CastRoute(pull, 4)
        ClearSample(pull)
        return
    end
    local last = pull.signals[item.key]
    if last and now - last < s.span or r and pull.previewDue == r.due then
        CastRoute(pull, 128)
        return
    end
    if s.call and finish and math.abs(finish - s.finish) <= .12 then
        s.tideCue, s.hint = true, item
        Trace("castShape", s.id, s.gap, 15)
        Signal(pull, item, "derived", finish - now, now)
        return
    end
    if not pull.display[item] then return end
    s.hint = item
    local code = 14
    if s.tide then
        if s.second then pull.secondScream = true end
        code = s.second and 17 or s.peer and 19 or s.returned and 21 or s.early and 18 or s.gap and 15 or 14
        if code ~= 14 then Trace("castShape", s.id, s.gap or s.at - pull.clockOrigin, code) end
    else
        pull.previewDue = r.due
    end
    Context:Emit(item, "candidate", (finish or s.at + s.span) - now, true, false, code)
end

local function MistWave(pull, now)
    if pull.mistCast and pull.horrorAt and math.abs(pull.mistCast - pull.horrorAt) <= 1.25 then
        Trace("castShape", 1315307, now - pull.mistCast, 4)
        Timeline:Calibrate(pull, 1315307, pull.mistStart, pull.mistCast)
        pull.mistCast, pull.horrorAt = nil, nil
        return true
    end
end

-- 同一施法可以从多个单位收到。条号可能只在各自的单位上有效，不能独自推翻另一根条。
local function DreamAlias(s, unit, token, bar, read, npc, guid)
    local sameToken = token and token == s.token
    if token and s.token and not sameToken or not sameToken and not (s.guid and bar and bar == s.bar) then
        return false
    end
    if not read then npc, guid = API.NPC(unit) end
    if guid and s.guid and guid ~= s.guid then return false end
    return sameToken or guid and guid == s.guid
end

local function SampleEvent(pull, unit, token, bar, id, event, read, npc, guid)
    if pull.hyjalBars then
        if pull.throwSeed and pull.throwSeed.unit == unit and starts[event]
            and (id or event ~= "UNIT_SPELLCAST_START" or not bar) then pull.throwSeed = nil end
        local row = pull.hyjalBars[unit]
        if row then
            local opening = event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
            local same = bar and bar == row.bar and (not token or not row.token or token == row.token)
                or not bar and token and token == row.token
                or not row.bar and not bar and (not opening or API.Now() - row.at < .1)
                    and not (token and row.token and token ~= row.token)
            if opening and (not same or id or event == "UNIT_SPELLCAST_CHANNEL_START") or not opening and same then
                if same and row.confirmed and id == 1291080 and event == "UNIT_SPELLCAST_START"
                    and (not read or row.guid == guid) then return true end
                if same and row.confirmed and not pull.legacy81 and (event == "UNIT_SPELLCAST_INTERRUPTED"
                    or event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_STOP" and API.Now()-row.at < 1.88) then
                    Timeline:LegionWindow(pull, row.at, API.Now(), true)
                    if pull.throwActor == (row.guid or unit) then pull.throwActor, pull.throwCompleted = nil, nil end
                end
                if pull.checkUnit == unit and pull.checkBar == row.bar then ClearCheck(pull) end
                if same and bar and event == "UNIT_SPELLCAST_SUCCEEDED" and (id == 1291080 or id == 1291107)
                    and pull.display[pull.items.timeline] and API.HostileBoss(unit) then
                    local now = API.Now()
                    local source, current = API.NPC(unit)
                    if current == row.guid and (not current or source == 250080)
                        and Deep.closedCast(pull, row, now, id == 1291080 and 2 or 4, id == 1291080 and .12 or .2) then
                        Timeline:HintNext(pull, id, row.at, now, nil, true)
                    end
                end
                if same and bar and not id and event == "UNIT_SPELLCAST_SUCCEEDED" then
                    local now = API.Now()
                    local elapsed = now - row.at
                    Trace("castShape", nil, elapsed, 7)
                    if row.confirmed and row.hadTarget and not pull.legacy81 and pull.throwActor == (row.guid or unit)
                        and Deep.closedCast(pull, row, now, 2, .12) and API.HostileBoss(unit) then
                        local source, current = API.NPC(unit)
                        if current == row.guid and (not current or source == 250080) then
                            pull.throwCompleted = now
                            if pull.display[pull.items.timeline] then Timeline:LegionWindow(pull, row.at, now) end
                        end
                    elseif not pull.legacy82 and row.earlyWave and pull.waveHint == row and pull.throwCompleted
                        and pull.throwActor == (row.guid or unit) and row.at >= pull.throwCompleted
                        and Deep.closedCast(pull, row, now, 4, .2) and API.HostileBoss(unit) then
                        -- 维持目标的同源长条确实读完，只用来解释两组巨石的间隔，不确认击飞。
                        local source, current = API.NPC(unit)
                        if current == row.guid and (not current or source == 250080) then pull.throwWaveEnd = now end
                    elseif row.measure and not pull.dead and math.abs(elapsed - 2) <= .12
                        and (row.guid or observedUnits[unit] == "inPlate") and API.HostileBoss(unit) then
                        local _, guid = API.NPC(unit)
                        if guid == row.guid then pull.throwSeed = row end
                    end
                end
                Deep.retireHyjal(pull, unit)
            end
        end
        return
    end
    local s = pull.sample
    if not s then return end
    local now = API.Now()
    if event == "UNIT_SPELLCAST_START" and (s.starCue or s.tideCue or s.id == 1285990 and s.checked)
        and (not id or id == s.id) and bar and now < (s.finish or s.at + s.span)
        and not (token and s.token and token ~= s.token)
        and (bar == s.bar or unit ~= s.unit and token and token == s.token) then
        -- 等本次派发已有的回读核对身份和终点，匿名回声不提前清掉原条。
        return
    end
    if s.unit ~= unit then
        if pull.boss.boss == 3348 and (s.id == 1270643 or s.id == 1315237 or s.wakeShort) then
            if now - s.at > s.span + .4 or (id or event == "UNIT_SPELLCAST_FAILED"
                or event == "UNIT_SPELLCAST_INTERRUPTED")
                and DreamAlias(s, unit, token, bar, read, npc, guid) then
                ClearSample(pull)
            end
            return
        end
        if s.peer == unit and (id or token and s.peerToken and token ~= s.peerToken
            or starts[event] and bar ~= s.bar or bar == s.bar and (event == "UNIT_SPELLCAST_FAILED"
                or event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_STOP")) then
            ClearSample(pull)
            return
        end
        if now - s.at > s.span + .4 or id and id == s.id then ClearSample(pull) end
        return
    end
    -- 成功也是结束边沿。旧条迟到的成功、同条号旧令牌的打断均不能清掉当前样本。
    if s.reseenAt and bar == s.oldBar and not (token and s.token and token ~= s.token)
        and (event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED"
            or event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_SUCCEEDED") then
        -- 旧条也有独立的结束边沿，两条不再能共用起点。
        ClearSample(pull)
        return
    end
    if event ~= "UNIT_SPELLCAST_START" and event ~= "UNIT_SPELLCAST_CHANNEL_START"
        and (bar and s.bar and bar ~= s.bar or token and s.token and token ~= s.token) then return end
    if pull.boss.boss == 3348 and s.id == 1315237 and s.bar and bar == s.bar and not pull.legacy81 and not id then
        -- 同一绑定、原条号的匿名开读回声沿用最早时刻。仍由本次派发的回读排除冲突。
        if event == "UNIT_SPELLCAST_START" and now < s.at + s.span
            and not (token and s.token and token ~= s.token) then
            if not read and now - s.at >= .1 then npc, guid = API.NPC(unit); read = true end
            if read and guid ~= s.guid then ClearSample(pull) else s.token = s.token or token end
            return
        end
        -- 同条完读直接交给校时，避免先撤当前行再添下一行。
        if s.breathWait and event == "UNIT_SPELLCAST_SUCCEEDED" and math.abs(now - s.at - s.span) <= .12 then
            s.breathWait = nil
        end
    end
    if event == "UNIT_SPELLCAST_START" and bar == s.bar and not id
        and (now - s.at < (s.tide and .35 or .1) or bar and token and token == s.token and now < s.at + s.span)
        and not (token and s.token and token ~= s.token) then
        if s.tide and now - s.at >= .1 then Trace("castShape", nil, now - s.at, 24) end
        return
    end
    ClearSample(pull)
    if event == "UNIT_SPELLCAST_SUCCEEDED" and API.ConfirmedDead(unit) then
        if pull.tetherEstimated and pull.tetherUnit == unit then CancelTether(pull) end
        return
    end
    if s.id == 1315237 and bar and bar == s.bar and not (token and s.token and token ~= s.token) then
        -- 醒来后可能先读两秒闪电。短条结束只否定该条身份，不能撤销另一条吐息预计。
        local broken = (event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED")
            and (not id or id == s.id)
        local mismatch = event == "UNIT_SPELLCAST_STOP" and now < s.at + s.span - .12
            or event == "UNIT_SPELLCAST_SUCCEEDED" and (id and id ~= s.id or math.abs(now - s.at - s.span) > .12)
        if (broken or mismatch and s.dreamEnd) and ActorMatches(pull, unit, s.guid, read, npc, guid) then
            Timeline:DreamBreath(pull, s, now, true)
        end
    end
    if s.shot then
        if event ~= "UNIT_SPELLCAST_SUCCEEDED" or bar ~= s.bar
            or token and s.token and token ~= s.token or pull.dead then return end
        local elapsed = now - s.at
        local shot = math.abs(elapsed-2) <= .15 and 1272758 or math.abs(elapsed-4) <= .15 and 1272771
        if not shot or id and (id ~= shot or not Deep.closedCast(pull, s, now, shot == 1272758 and 2 or 4, .15))
            or s.shotSpan and math.abs(s.shotSpan-elapsed) > .35 or not API.HostileBoss(unit) then return end
        if not read then npc, guid = API.NPC(unit) end
        if guid == s.guid and MatchesBoss(pull, unit, npc, guid) then
            -- 已由原条完读接手，迟到的普通射击不能再排回场首轮。
            pull.shotActor = nil
            Timeline:HintNext(pull, shot, s.at, now, nil, true, guid)
        end
        return
    end
    if s.survey then
        if not read then npc, guid = API.NPC(unit) end
        if not API.HostileBoss(unit) or guid ~= s.guid or not MatchesBoss(pull, unit, npc, guid) then
            if pull.tetherEstimated and pull.tetherUnit == unit then CancelTether(pull) end
            return
        end
        local elapsed = now - s.at
        if pull.items.souls and math.abs(elapsed - 3) <= .2 then
            if event == "UNIT_SPELLCAST_CHANNEL_START" and (not id or id == 1270498) then
                -- 前摇只作出魂预计。复用本次引导回读，公开五秒鬼影不能接成三十秒束缚。
                local live = pull.field and pull.field.open[unit]
                if API.ConfirmedDead(unit) or not id and live and live.channel and live.bar == bar
                    and (live.length and math.abs(live.length - 30) > .2
                        or live.finish and math.abs(live.finish - now - 30) > .25) then
                    if pull.tetherEstimated and pull.tetherUnit == unit then CancelTether(pull) end
                    return
                end
                local checked = s.tetherChecked and pull.tetherEstimated and pull.tetherUnit == unit
                    and pull.tetherBar == s.bar and bar and live and live.channel and live.bar == bar
                    and live.at == now and live.guid == s.guid and live.boss and not live.can
                    and live.show ~= true and live.spellTarget ~= true and (live.show == false or live.spellTarget == false)
                    and HUD.RaidField.Match(pull, live, 1270498)
                Tether(pull, unit, bar, now, false, token, id == 1270498)
                if checked and not pull.tetherEstimated and not pull.tetherConfirmed and pull.tetherBar == bar then
                    pull.tetherAliases[unit].forecast = Timeline:Souls(pull, "estimate", pull.tetherAt)
                end
                Trace("castShape", 1270498, elapsed, 5)
            elseif bar == s.bar and (not token or not s.token or token == s.token)
                and (event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_SPELLCAST_STOP")
                and (not id or id == 1270498) then
                pull.sample = s
            end
        elseif not id and event == "UNIT_SPELLCAST_SUCCEEDED" and bar == s.bar
            and (not token or not s.token or token == s.token) and elapsed >= 1.5 and elapsed <= 10 then
            Trace("castShape", nil, elapsed, pull.thornsDown and 6 or 7)
            if pull.boss.boss == 3342 and s.bar and math.abs(elapsed - 2) <= .12 and not pull.thornsDown then
                Timeline:Phase(pull, "crystalCast", nil, now, Deep.phaseActor(pull, unit, npc, guid))
            end
        end
        return
    end
    if s.reseenAt then
        -- 尖啸仅续显原有候选至原终点。喷吐只有新条复核后正常成功，才可保留三秒旁证。
        if s.id ~= 1263726 or not s.checked or id or event ~= "UNIT_SPELLCAST_SUCCEEDED"
            or math.abs(now - s.at - 3) > .12 then return end
        if not read then npc, guid = API.NPC(unit); read = true end
        if guid then return end
    end
    -- 迟到的喷吐编号只支持下一条。不能借此解除离场或提升后续尖啸的声音资格。
    if id == 1263726 and s.tide and event == "UNIT_SPELLCAST_SUCCEEDED" and bar and bar == s.bar
        and not (token and s.token and token ~= s.token) and (s.guid or unit == "boss1")
        and unit ~= "targettarget" and pull.display[pull.items.timeline] then
        local phase = pull.phaseEvidence
        if phase and (phase.away or phase.spitUntil and s.at < phase.spitUntil) then return end
        if not read then npc, guid = API.NPC(unit) end
        if guid == s.guid and MatchesBoss(pull, unit, npc, guid) and API.HostileBoss(unit)
            and Deep.closedCast(pull, s, now, 3, .12) then
            Timeline:HintNext(pull, id, s.at, now)
        end
        return
    end
    -- 目标和姓名板可能只有一个收到成功。自然停条只佐证驱散准备，不参与校时。
    local stopped = event == "UNIT_SPELLCAST_STOP" and pull.items.dispel and s.checked
    if (not stopped and event ~= "UNIT_SPELLCAST_SUCCEEDED") or id and not (s.wakeShort and id == 1296416) or not bar or bar ~= s.bar
        or token and s.token and token ~= s.token or not ActorMatches(pull, unit, s.guid, read, npc, guid) then return end
    local elapsed = now - s.at
    if s.wakeShort and (id == 1296416 or math.abs(elapsed - 2) <= .12) then
        Timeline:WakeLightning(pull, s, now)
        return
    end
    if s.tide or s.id == 1263086 then
        local phase = pull.phaseEvidence
        if pull.dead or phase and (phase.away and not (s.returned or s.returning) or phase.spitUntil and s.at < phase.spitUntil)
            or s.finish and math.abs(now - s.finish) > .25 then return end
        local short = math.abs(elapsed - 2) <= .12
        local long = math.abs(elapsed - 3) <= .12
        if (s.returned or s.returning) and (short or long) then
            -- 回场事件可能缺失。首条只留样，首尾均能攻击且复查过原条才解除离场。
            if not phase or phase.away ~= (s.guid or unit) or s.returned and phase.returned ~= s.returned
                or s.returning and (not s.checked or phase.leftAt ~= s.returning) then return end
            if long and s.checked and s.returned and phase.returnCast == s.at and not s.returning
                and (s.guid or unit == "boss1") and unit ~= "targettarget" and pull.display[pull.items.timeline] then
                Timeline:Phase(pull, "returnSpit", nil, now, s.guid or unit)
            end
            phase.away = nil
            Timeline:Returned(pull, now)
            Trace("castShape", nil, elapsed, 22)
        end
        -- 起读不明时，按同源同条成功的耗时补判。只影响下一条，不能追喊。
        if long then
            MeasureSpit(pull, s, now)
        elseif short and unit ~= "targettarget" and not s.needsPair and (s.span == 2 or s.at - pull.clockOrigin >= 15) then
            local pace = pull.tidePace or {}
            if pace.scream and s.at - pace.scream < 17.5 then return end
            pull.tidePace = pace
            pace.scream, pace.source = s.at, s.guid or unit
            if s.opening then pace.opener = now end
            if s.span == 2 and s.checked then pace.short = s.at end
            if s.tide and s.span == 2 and s.checked and s.gap and not s.guid and not s.peer
                and observedUnits[unit] == "inPlate" and pull.display[pull.items.timeline] then
                Timeline:Phase(pull, "pairedSpit", nil, now, unit)
            end
        end
        if s.tide then return end
    end
    Trace("castShape", s.id, elapsed, 2)
    if math.abs(elapsed - s.span) > .12 and not (s.id == 1270643 and pull.dreamPairAt
        and (not s.finish or math.abs(s.finish - now) <= .200001)) then return end
    local index = Timeline.pull == pull and Timeline.byID[s.id]
    local r = index and index[1]
    if not r or r.origin ~= s.phase or r.native or r.canceled or r.adjusted then return end
    if s.id == 1315237 or s.id == 1270643 then
        -- 仅已核验的同条成功到达这里。受限时只关联连续绑定的单位，目标的目标不跨条关联。
        return Timeline:Calibrate(pull, s.id, s.at, now, s.guid or unit ~= "targettarget" and unit)
    end
    if s.id == 1285990 and not r.anchor then
        if s.checked then Timeline:PrepareWind(pull, s, now) end
        return
    end
    if stopped or s.id == 1271632 or s.id == 1271352 then
        Timeline:PrepareDispel(pull, s, now)
    elseif s.id == 1315307 then
        Timeline:PrepareMist(pull, s, now)
        pull.mistStart, pull.mistCast = s.at, now
        MistWave(pull, now)
    else
        return Timeline:Calibrate(pull, s.id, s.at, now)
    end
end

-- 仅接管已提示的星落、尖啸和已复核的风。不同单位条号不同时必须共用施法令牌。
local function MatchHyjalCue(pull, s, unit, token, bar, npc, guid, id, name, finish, length, now)
    local sameUnit = unit == s.unit
    local endAt = s.finish or s.at + s.span
    local sameToken = token and token == s.token
    if now >= endAt or not bar or npc and npc ~= pull.boss.npc or guid and not npc
        or id and id ~= s.id or name and name ~= "" and pull.castNames[name] ~= s.id
        or token and s.token and not sameToken or guid and s.guid and guid ~= s.guid
        or bar ~= s.bar and (sameUnit or not sameToken)
        or not sameUnit and not (sameToken or guid and guid == s.guid)
        or length and math.abs(length - s.span) > .12 or finish and math.abs(finish - endAt) > .12 then
        if sameUnit then ClearSample(pull) end
        return
    end
    if not id then return true end
    -- 保留最初单位的收条关联。明确开读仍由正常路径确认、校时，不再重复提示。
    local record = {id=id, at=s.at, token=token or s.token, bar=bar, bars={[s.unit]=s.bar}, shown={}}
    if s.hint then record.shown[s.hint.key] = true end
    pull.latest[id], pull.units[s.unit] = record, record
    s.hint = nil
    ClearSample(pull)
end

-- Only encounter-specific channels have a unique signature. An anonymous
-- cast of the right length can enter StartSample, never the cast/voice path.
local function ChannelSignature(pull, unit, bar, currentBar, name, finish, length, now)
    local item = pull.risk
    if not UniqueChannel(item) then return end
    if name and name ~= "" and name ~= pull.riskName then return end
    if finish and finish <= now then return end
    if not API.HostileBoss(unit) then return end
    local npc = API.NPC(unit)
    if npc and pull.boss.npc and npc ~= pull.boss.npc then return end
    if item.key == "putrefaction" and not npc and unit ~= "boss1"
        and (not bar or currentBar ~= bar) then return end
    -- A restarted channel may expose only its remaining duration.
    local r = pull.latest[item.id]
    local rest = r and r.channel and not r.done and r.ends and r.ends - now
    if item.key == "treants" then
        if not bar or currentBar ~= bar then return end
    elseif length and math.abs(length - item.duration) > .35
        and not (rest and math.abs(length - rest) < .35) then return end
    if item.key ~= "treants" and item.duration and finish and finish - now > item.duration + .35 then return end
    Count("shapeHit")
    Trace("castShape", item.id, length, 1)
    return item.id
end

-- Supplemental paths are pull-local. They share the dispatch's cast read;
-- predictions have no access to the sound path or to confirmed signal timestamps.
do
    local observed = {
        [3489] = { [1292327]=true, [1308194]=true, [1308207]=true, [1292328]=true },
        [3486] = { [1298801]=true, [1302496]=true, [1302131]=true, [1301177]=true },
        [3491] = { [1302882]=true, [1302770]=true, [1302766]=true, [1302987]=true, [1305105]=true,
            [1304936]=true, [1302623]=true },
        [3483] = { [1293400]=true, [1293401]=true, [1293569]=true, [1293599]=true, [1311134]=true },
        [3484] = { [1305127]=true, [1305867]=true, [1322304]=true, [1304518]=true },
        [3487] = { [1295752]=true, [1296873]=true, [1296945]=true, [1297898]=true, [1297966]=true, [1297971]=true },
        [3485] = { [1293180]=true, [1292465]=true, [1292397]=true, [1292407]=true, [1292375]=true, [1292376]=true },
        [3488] = { [1295903]=true, [1295719]=true, [1296016]=true, [1295984]=true, [1295983]=true,
            [1296468]=true, [1296469]=true, [1301741]=true, [1304890]=true, [1304892]=true },
        [3490] = { [1292753]=true, [1292387]=true, [1292467]=true, [1292396]=true, [1292989]=true,
            [1305053]=true, [1305343]=true, [1308915]=true, [1310753]=true, [1308908]=true, [1295565]=true },
        [1084] = { [1297517]=true, [1298428]=true, [18392]=true, [22686]=true,
            [18431]=true, [18435]=true, [1298427]=true, [1298437]=true, [18500]=true },
    }
    local own = { [3489]={{1292328}}, [3486]={{1301177}}, [3491]={{1302609},{1305338}}, [3483]={{1293537}}, [3484]={{1303673}},
        [3487]={{1295651},{1298674}}, [3485]={{1292397,1292407},{1292375,1292376}},
        [3490]={{1305343},{1292387},{1310753,1308908},{1293002},{1292396}}, [1084]={{22686}},
        [3488]={{1295704},{1295767},{1295809},{1295687},{1295722}} }
    local function sample(pull, id, kind, a, b, c)
        if pull.deep and pull.deep.collect and Context.capture then
            Context:SampleEncounter(id, kind, a, b, c)
        end
    end
    Deep.sample = sample
    local function ms(span)
        return span and span >= 0 and math.floor(span * 1000 + .5) or -1
    end
    local function proof(pull, id, code, value, span)
        sample(pull, id, "proof", code, value or -1, ms(span))
    end
    Deep.proof = proof

    function Deep.aura(pull, unit, id, verdict, data)
        local d = pull.deep
        if id == 22686 and unit == "player" and d.collect then
            if verdict == 1 and not d.feared then proof(pull, id, 14, 1) end
            if verdict >= 0 then d.feared = verdict == 1 end
            return
        end
        if not d.collect or not (id == 1293537 or id == 1302609 or id == 1305338 or id == 1292328
            or id == 1301177 or id == 1303673 or id == 1295651 or id == 1298674
            or id == 1292397 or id == 1292407 or id == 1292375 or id == 1292376
            or id == 1305343 or id == 1292387 or id == 1310753 or id == 1308908 or id == 1293002 or id == 1292396
            or id == 1295704 or id == 1295767 or id == 1295809 or id == 1295687 or id == 1295722) then return end
        local who = unit == "player" and 1 or id == 1303673 and 3 or 2
        local stacks = data and API.Number(data.applications) or -1
        local state = verdict < 0 and -1 or verdict
        -- Retain only transitions per token. Do not store names, GUIDs or roster slots.
        local v = state == 1 and stacks + 3 or state
        local key = unit == "player" and id or unit
        if d.auraStates[key] == v then return end
        d.auraStates[key] = v
        sample(pull, id, "aura", who, state, stacks)
    end

    local function edge(pull, unit, id, code, span)
        local d = pull.deep
        if not d.collect or id and not d.allowed[id] then return end
        local source = bossUnits[unit] and 1 or unit == "target" and 2 or observedUnits[unit] == "inPlate" and 3 or 4
        sample(pull, id or 0, "edge", code, ms(span), source)
    end
    Deep.edge = edge
    local function clock(pull, id, started, at, kind, previousPierce, pairedAttune, actor)
        if not Timeline.DeepEvidence then return end
        local applied, resolved, recovered, shifted = Timeline:DeepEvidence(pull, id, started, at, kind, previousPierce, pairedAttune, actor)
        if applied then
            proof(pull, resolved or id, 5, nil, at - started)
            if recovered then proof(pull, id, 18, 7, at - started) end
            if shifted then proof(pull, 1292328, 18, 8, at - started) end
            if kind == "batch" and Timeline.deep and Timeline.deep.earlyBatch == at then
                proof(pull, id, 13, 1)
            end
            return true, resolved, recovered
        elseif id == 1292327 or id == 1308207 then
            proof(pull, id, 18, 6, at - started)
        end
    end

    -- 同一新星只有一条可见读条。另一施法者经过自己的验证后保留原截止时间，
    -- 当前条结束才接力。别名不接力，换条不重新计时或发声。
    function Deep.distinctNova(a, unit, npc, guid)
        if a.unit == unit then return false end
        if a.guid and guid then return a.guid ~= guid end
        if a.npc and npc and a.npc ~= npc then return true end
        return bossUnits[a.unit] and bossUnits[unit]
            or observedUnits[a.unit] == "inPlate" and observedUnits[unit] == "inPlate"
    end
    local function queueNova(pull, row, item, now, left, confirmed)
        local owner = pull.deep.hints[item]
        if owner and owner.expires > now then
            local distinct = Deep.distinctNova(owner, row.unit, row.npc, row.guid)
            if confirmed and not owner.novaConfirmed then
                -- 确认信息可以替代候选。同一施法者的旧候选不能在收条时复活。
                if not distinct then owner.hint = nil end
                row.novaOverlap = distinct or owner.novaOverlap
                return false
            end
            if distinct then
                owner.novaOverlap = true
                row.hint, row.expires, row.novaConfirmed = item, now + left, confirmed
            end
            return true
        end
        return false
    end
    -- 只在交接时重读一次。另一只守卫可能已换条、离远或不再占用原单位。
    function Deep.guardContinues(pull, r)
        local unit = r.unit
        local npc, guid = API.NPC(unit)
        if r.guid and r.guid ~= guid or npc and npc ~= 267197 or not API.Hostile(unit)
            or API.ConfirmedDead(unit) then return false end
        if r.guard and not r.guid then
            local kind = Deep.guardKind(pull, unit, npc, r.id == 1298428)
            if not kind or kind < r.guard then return false end
        end
        local id, ends, bar, name, _, active = API.Cast(unit, false)
        if not active or r.bar and bar ~= r.bar or not r.bar and id ~= 1298428
            or id and id ~= 1298428 or not id and name and name ~= "" and pull.castNames[name] ~= 1298428
            or ends and math.abs(ends - r.ends) > .25 then return false end
        return not r.guard or API.GuardRange(unit) ~= 2
    end
    local function passionContinues(pull, r)
        local unit = r.unit
        local npc, guid = API.NPC(unit)
        if r.guid and guid ~= r.guid or npc and npc ~= pull.boss.npc and npc ~= 259906
            or not API.Hostile(unit) or API.ConfirmedDead(unit) then return false end
        local id, ends, bar, name, _, active = API.Cast(unit, false)
        -- 已经延迟复查过的匿名长条可能始终没有编号。仍在读且没有矛盾时沿用原截止时刻。
        return active and (not r.bar or bar == r.bar) and (r.bar or id == 1293180 or r.sustained or r.id == 1293180)
            and (not id or id == 1293180)
            and (not name or name == "" or pull.castNames[name] == 1293180)
            and (not ends or math.abs(ends - r.expires) <= .25)
    end
    local function resumeNova(pull, row, item)
        local d, now, nextRow = pull.deep, API.Now()
        for _, other in pairs(d.open) do
            if other.hint == item and other.expires > now + .2 and (not nextRow or other.expires < nextRow.expires) then
                if item == pull.items.nova and not Deep.guardContinues(pull, other)
                    or item == pull.items.passion and not passionContinues(pull, other) then
                    other.hint = nil
                else
                    nextRow = other
                end
            end
        end
        if not nextRow then return end
        d.hints[item], nextRow.novaOverlap = nextRow, true
        -- 两只守卫共用本波口令。只交接原来的播报，不能让未确认的候选继承语音。
        if item == pull.items.nova and row.novaConfirmed and nextRow.novaConfirmed
            and row.soundTicket and not nextRow.soundTicket then
            nextRow.soundTicket, row.soundTicket = row.soundTicket, nil
        end
        if math.abs(nextRow.expires - row.expires) > .05 or nextRow.novaConfirmed ~= row.novaConfirmed then
            local left = nextRow.expires - now
            if not nextRow.novaConfirmed then proof(pull, item.id, 1, nil, left) end
            Context:Emit(item, nextRow.novaConfirmed and "cast" or "candidate", left, true)
        end
        return true
    end
    local function withdraw(pull, row)
        local d = pull.deep
        local item = row and row.hint
        local owner = item and d.hints[item] == row
        local resumed = owner and row.novaOverlap and not pull.dead
            and d.flying ~= false and resumeNova(pull, row, item)
        Deep.withdrawSound(row)
        if owner and not resumed then
            d.hints[item] = nil
            Context:Hide(item)
            proof(pull, item.id or 267197, 3)
        end
    end
    local function suggest(pull, row, item, now, duration)
        if not item or not pull.display[item] or duration <= .2 or pull.dead then return end
        local d = pull.deep
        if item == pull.items.passion then
            if queueNova(pull, row, item, now, duration) then return end
        elseif pull.signals[item.key] and now - pull.signals[item.key] < (item.duration or 4) then return end
        local active = d.hints[item]
        if active and active.expires > now then return end
        row.hint, row.expires = item, now + duration
        d.hints[item] = row
        proof(pull, item.id or 267197, 1, nil, duration)
        Context:Emit(item, "candidate", duration, true)
    end

    local function air(pull, flying)
        local d = pull.deep
        -- 同为空中也可能刚收到新的火球。旧 STOP 不能再用随后出现的恐惧判落地。
        if d.roarStop then
            d.roarStop = nil
            YUI.Monitor:CancelTask(pull, "raid.roar")
        end
        if d.flying ~= flying then
            proof(pull, 1297517, 7, flying and 1 or 0)
            d.flying = flying
            if Deep.peerFlight then Deep.peerFlight(pull, flying) end
            local probe = d.pending["raid.dragon"]
            if probe then Deep.retire(pull, probe) end
            if Context.capture and Context.Witness then Context:Witness("airPhase", 1297517, flying and 1 or 2) end
            Timeline:Dragon(pull, flying and "air" or "land", API.Now())
            if not flying then
                Deep.dropIcon()
                if pull.namedItem then Deep.clearTarget(pull) end
                withdraw(pull, d.hints[pull.items.breath])
                withdraw(pull, d.hints[pull.items.nova])
                for _, cast in pairs(d.open) do
                    if cast.guard or cast.id == 1298428 then Deep.retire(pull, cast) end
                end
            end
        end
    end

    local function actor(pull, unit, npc)
        if npc then return npc == pull.boss.npc end
        return (unit == "boss1" or pull.boss.boss == 1084 and unit ~= "targettarget")
            and API.HostileBoss(unit)
    end

    function Deep.emote(pull, restricted)
        local d = pull.deep
        if restricted then proof(pull, 1297517, 9, d.flying and 1 or 0) end
        if pull.dead then return end
        if d.flying == false then
            if Context.capture and Context.Witness then Context:Witness("airPhase", 1297517, 3) end
            return
        end
        d.breathAt = API.Now()
        Deep.dropIcon()
        if pull.namedItem and pull.namedItem == pull.items.fireball then Deep.clearTarget(pull) end
        if not d.breathSeen and not d.flying then Timeline:Dragon(pull, "air", API.Now()) end
        d.breathSeen = true
        local breath = pull.items.breath
        if breath and Signal(pull, breath, "phase", breath.duration or 5, API.Now()) then
            proof(pull, 1297517, 10, restricted and 1 or 0)
        end
    end

    -- Record the two cast identities separately. The first roar is never
    -- its own landing anchor. Merge aliases before computing intervals.
    local function dragonCast(pull, id, now)
        local d = pull.deep
        if id == 18392 or id == 1297517 then
            if id == 1297517 then d.breathAt = now end
            if d.flying ~= false then air(pull, true) end
        elseif id == 18435 and (d.flying or d.flying == nil and d.breathSeen) then
            d.landingAt = now
            air(pull, false)
        elseif id == 22686 or id == 18431 then
            if id == 22686 then air(pull, false) end
            if not d.collect then return end
            local previous = d[id]
            if previous and now - previous.at < 1 then return end
            if not previous then
                previous = {count=0}
                d[id] = previous
                if d.landingAt then proof(pull, id, 13, 18435, now - d.landingAt) end
            end
            previous.count = previous.count + 1
            proof(pull, id, 12, previous.count, previous.at and now - previous.at)
            previous.at = now
        end
    end
    -- 起读可能完全受限。同条完成不能再次提交提醒或移动咆哮锚点。
    function Deep.dragonSuccess(pull, unit, id, now)
        local d = pull.deep
        if pull.dead or not (id == 18392 or id == 1297517 or id == 18435 or id == 22686)
            or d.flying == false or d.flying and not d.roarStop and (id == 18392 or id == 1297517) then return end
        local npc, guid = API.NPC(unit)
        if guid and not npc or not actor(pull, unit, npc) or API.ConfirmedDead(unit) then return end
        if id == 18435 and not d.flying and not d.breathSeen then
            -- 只有本体公开成功。按两秒施法反推开场参考，不登记为实测起读。
            if npc == 10184 and API.Hostile(unit) then Timeline:Dragon(pull, "flameSuccess", now, now-2, guid) end
            return
        end
        dragonCast(pull, id, now)
    end

    -- 同一条可能同时来自目标、焦点和姓名板。只让第一个有效来源安排一次复查。
    -- 目标姓名是否可展示只作正向旁证，不能据此确认谁被点名。
    local function dragonSource(pull, r)
        local npc, guid = API.NPC(r.unit)
        return npc == r.npc and guid == r.guid and not (guid and not npc)
            and actor(pull, r.unit, npc) and API.Hostile(r.unit) and not API.ConfirmedDead(r.unit)
    end

    -- 从地面完读连续跟到第一次带目标的开读，才给守卫计时提供起点。
    -- 目标切走、先见守卫或已有空中证据时，不拿迟见的火球补首轮。
    local function firstBall(pull, unit, guid, at, now, readBack)
        local d = pull.deep
        if d.flying ~= nil and not (readBack and d.flying) or d.breathSeen or d.ballSent or d.weakGuardAt or (pull.addSlot or 0) > 0 or pull.signals.guard
            or pull.recovered or pull.dead or not pull.clockOrigin or not d.groundAt
            or d.groundUnit ~= unit or d.groundActor ~= guid or d.ballAt and d.ballAt ~= at
            or at - d.groundAt < 30 or at - d.groundAt > 50 then return end
        d.ballSent = true
        air(pull, true)
        Timeline:Dragon(pull, "firstBall", now, at)
    end

    local function dragonCheck(pull, key)
        if Context.pull ~= pull then return end
        local d = pull.deep
        local r = d.pending[key]
        d.pending[key] = nil
        if not r or pull.dead or d.open[r.unit] ~= r or d.flying ~= r.flight
            or d.breathAt ~= r.breath or not dragonSource(pull, r) then return end
        local now = API.Now()
        local elapsed = now - r.at
        if now < r.at + r.delay or elapsed >= r.limit then return end
        local id, ends, bar, name, length, active = API.Cast(r.unit, false)
        if not active or bar ~= r.bar or ends and ends <= now
            or ends and r.ends and math.abs(ends-r.ends) > .15 then return end
        if r.fastFlame and not id and (not ends or math.abs(ends-r.ends) > .05) then return end
        if name and name ~= "" and pull.castNames[name] ~= id then return end
        if id == 18435 and r.flight == nil and not r.landing then
            -- 匿名起读没有可供通用中断撤回的公开记录。等同条成功后再按原起点校时。
            if r.targeted then return end
            r.flame = true
        elseif id then
            if id == 18392 or id == 18435 or id == 22686 or id == 1297517 then
                if id == 18392 and r.targeted and API.HasSpellTarget(r.unit)
                    and (not length or math.abs(length-3) <= .15) and (not ends or math.abs(ends-r.at-3) <= .15) then
                    firstBall(pull, r.unit, r.guid, r.at, now)
                end
                dragonCast(pull, id, now)
                if id == 22686 and (not ends or ends > now + .2) and elapsed < 1.3
                    and not r.targeted and (not (length or r.length) or math.abs((length or r.length)-1.5) <= .12) then
                    Deep.cueCast(pull, r.unit, "UNIT_SPELLCAST_START", id, bar, id, ends, bar)
                end
                if id == 18435 then Timeline:Observe(id, r.at, "start", ends, r.npc == 10184 and r.guid) end
            end
            return
        end
        if (not id and name and name ~= "") or API.HasSpellTarget(r.unit) ~= r.targeted then return end
        -- 不显示姓名仍可能有公开法术目标。不能把这种匿名条当成地面吐息或落地首吼。
        if not r.targeted and not pull.legacy77 and (r.targetConflict or API.CastTargetPresent(r.unit)) then return end
        local span = length or r.length or ends and ends - r.at
        if r.roarProbe then
            -- 落地后咆哮只有 1.5 秒。先给仍在读的公开编号一次机会，
            -- 完全匿名的条仍需等短读结束才能按两秒火息处理。
            r.roarProbe = nil
            if not pull.display[pull.items.timeline] or span and math.abs(span-2) > .15 then return end
            if elapsed < 1.6 then
                if YUI.Monitor:ScheduleTask(pull, key, r.at+1.6, dragonCheck) then
                    r.delay, d.pending[key] = 1.6, r
                end
                return
            end
        end
        if r.roarRestart and span then return end
        if span and math.abs(span-r.limit) > .15 and not (r.landing and math.abs(span-1.5) <= .12) then return end
        if span and ends and math.abs(ends - r.at - span) > .15 then return end
        r.checked, r.length = true, span
        if r.flame then
            Timeline:Dragon(pull, "holdFlame", now, r.at)
        elseif r.targeted then
            if span then
                firstBall(pull, r.unit, r.guid, r.at, now)
                air(pull, true)
            end
        elseif r.landing and elapsed < 1.5 and (not span or span < 1.7) then
            -- 先确认身上原本没有恐惧。旧光环、受限返回都不能替代本条的成功。
            r.fearAbsent = API.Aura("player", own[1084][1]) == false
        elseif r.flight == false then
            Timeline:Dragon(pull, "flame", now, r.at)
        end
    end

    local function dragonProbe(pull, r)
        local d, at = pull.deep, r.at
        if not API.Hostile(r.unit) or API.ConfirmedDead(r.unit) then return end
        local target = API.HasSpellTarget(r.unit)
        if target then d.ballAt = d.ballAt or at end
        local landing = d.flying or d.breathSeen and d.flying ~= false
        if target and (d.flying ~= nil or at-pull.clockOrigin < 30)
            or not target and not landing and not pull.display[pull.items.timeline]
                and not (d.flying == false and Context:Observes(pull.items.cue22686)) then return end
        local limit = target and 3 or 2
        local span = r.length or r.ends and r.ends-at
        r.roarProbe = d.flying == false and not target and Context:Observes(pull.items.cue22686)
            and (not span or math.abs(span-1.5) <= .12)
        if span and math.abs(span-limit) > .15 and not (landing and not target and math.abs(span-1.5) <= .12)
            and not r.roarProbe then return end
        -- 落地后的两秒无目标条与一秒半的恐惧分开。起点和终点都能核对时
        -- 提早同一次复查，时间受限时仍等短条先结束。只画当前一条。
        r.fastFlame = not target and d.flying == false and r.npc == 10184 and r.bar
            and r.ends and r.length and math.abs(r.length-2) <= .05 and math.abs(r.ends-at-2) <= .05
        local delay = target and 2.3 or (r.fastFlame or r.roarRestart or r.roarProbe) and .35 or d.flying == false and 1.6 or 1.15
        if YUI.Monitor:ScheduleTask(pull, "raid.dragon", at+delay, dragonCheck) then
            local field = pull.field and pull.field.open[r.unit]
            if field and field.bar == r.bar and field.at == at then
                if target and d.groundAt and d.ballAt == at then
                    -- 早期回读可能先确认升空并撤掉匿名复查。原条成功时仍按最初开读校时。
                    field.firstBall = firstBall
                elseif not target then
                    r.targetConflict = field.spellTarget
                end
            end
            r.key, r.delay, r.limit, r.targeted = "raid.dragon", delay, limit, target
            r.flight, r.breath, r.landing = d.flying, d.breathAt, landing
            d.open[r.unit], d.pending[r.key], d.probedAt = r, r, at
        end
    end

    local function roarCheck(pull)
        if Context.pull ~= pull then return end
        local d = pull.deep
        local r = d.roarStop
        d.roarStop = nil
        if r and not pull.dead and d.flying == r.flight and d.breathAt == r.breath and API.Now()-r.stopped <= .45
            and not d.open[r.unit] and dragonSource(pull, r) and API.Aura("player", own[1084][1]) then
            air(pull, false)
        end
    end

    local function dragonEnd(pull, r, at, elapsed, success, normalStop)
        local d = pull.deep
        if not r.checked or d.flying ~= r.flight or d.breathAt ~= r.breath or not dragonSource(pull, r)
            or r.length and math.abs(elapsed-r.length) > .15 or not r.targeted and API.HasSpellTarget(r.unit) then return end
        if r.targeted then
            if success and math.abs(elapsed-3) <= .15 then
                firstBall(pull, r.unit, r.guid, r.at, at)
                air(pull, true)
            end
        elseif r.roarRestart then
            -- 新条单独复查。原起点只限制核对恐惧的窗口，不继承旧条成功、身份或防恐资格。
            if r.fearAbsent and (success or normalStop) and math.abs(at-r.roarRestart-1.5) <= .10
                and YUI.Monitor:ScheduleTask(pull, "raid.roar", at+.12, roarCheck) then
                r.stopped, d.roarStop = at, r
            end
        elseif r.landing and math.abs(elapsed-1.5) <= .10 then
            -- 首吼可能只收到 STOP。此时另查本人真实恐惧，单独停止不能证明落地。
            if success then air(pull, false)
            elseif normalStop and r.fearAbsent and YUI.Monitor:ScheduleTask(pull, "raid.roar", at+.12, roarCheck) then
                r.stopped, d.roarStop = at, r
            end
        elseif success and math.abs(elapsed-2) <= .12 and r.flight == nil and not r.landing then
            d.groundAt, d.groundUnit, d.groundActor, d.ballAt = r.at, r.unit, r.guid, nil
            Timeline:Dragon(pull, r.flame and "checkedFlame" or "flame", at, r.at, r.npc == 10184 and r.guid,
                r.bar and (r.npc == 10184 or not r.npc and API.HostileBoss(r.unit)))
        elseif success and r.landing and math.abs(elapsed-2) <= .12 then
            -- 漏掉首吼后，本体无目标两秒条完整成功也能结束空中阶段，不补喊防恐。
            d.landingAt = r.at
            air(pull, false)
        end
    end

    -- A public NPC/name confirms the guard. An anonymous 61 only qualifies
    -- for a second observation, never a spoken instruction by itself.
    function Deep.guardKind(pull, unit, npc, publicNova)
        if pull.deep.flying == false or not unit then return end
        -- 目标的目标只为明确的新星核对守卫身份，不能据此猜匿名施法或认新刷。
        if unit == "targettarget" and not (publicNova and npc) then return end
        if npc then return npc == 267197 and 2 or nil end
        local level = API.Level and API.Level(unit)
        if level and level ~= 61 then return end
        local name = pull.add and API.Name(unit)
        if name and name ~= "" then
            for _, expected in ipairs(pull.add.npcNames) do
                if name == expected then return 2 end
            end
            return
        end
        if level == 61 then return 1 end
    end

    -- 每只守卫借用自己的在读记录。断条、换条、丢失观察单位和落地沿用原有撤销路径。
    function Deep.ignite(pull, unit, npc, guid, bar, token, success)
        local d = pull.deep
        if not bar or pull.dead or pull.recovered or d.flying == false or guid and not npc
            or Deep.guardKind(pull, unit, npc) ~= 2 or not API.Hostile(unit) or API.ConfirmedDead(unit) then return end
        local r, now = d.open[unit], API.Now()
        if success then
            if r and r.id == 1298437 and r.bar == bar and r.guid == guid and r.npc == npc
                and not (token and r.token and token ~= r.token) and math.abs(now - r.at - 2) <= .17 then
                Timeline:Dragon(pull, "ignite", now, r.at)
            end
        elseif not r then
            d.open[unit] = {unit=unit, id=1298437, guard=2, npc=npc, guid=guid, bar=bar, token=token, at=now}
        end
    end

    local function novaMuted(pull, now)
        local last, d = pull.signals.nova, pull.deep
        return last and now - last < 5 or d.novaChimed and d.novaHintUntil > now
    end

    local function confirmedNova(pull, r, item, left, now)
        local d = pull.deep
        if queueNova(pull, r, item, now, left, true) then return end
        -- 这五秒只限制声音。打断后的新读条立即恢复画面，不推迟下次可播时间。
        if item == pull.items.nova and novaMuted(pull, now) then
            Context:Emit(item, "cast", left, true)
        else
            local sent, ticket = Signal(pull, item, "cast", left, now)
            if not sent then
                if item ~= pull.items.passion then return end
                Context:Emit(item, "cast", left, true)
            else
                r.soundTicket = ticket
            end
        end
        r.hint, r.expires, r.novaConfirmed, d.hints[item] = item, now + left, true, r
    end

    -- Unidentified casts are never promoted to a spell ID. A confirmed
    -- guard with an independently measured full bar is the one exception
    -- for speech. Otherwise a near, still-running cast may only chime.
    local function guardCue(pull, r, left, now, range)
        local d, item = pull.deep, pull.items.nova
        if not item or left <= .2 or range == 2 then return end
        if r.strong then Timeline:Dragon(pull, "guardBar", now) end
        if r.strong or r.filtered then
            return confirmedNova(pull, r, item, left, now)
        end
        if not d.novaHintUntil or d.novaHintUntil <= now then
            d.novaHintUntil = now + left
            d.novaChimed = nil
        end
        local chime = range == 1 and not d.novaChimed and not novaMuted(pull, now)
        local queued = queueNova(pull, r, item, now, left)
        if queued and not chime then return end
        if not queued then
            r.hint, r.expires, d.hints[item] = item, now + left, r
            proof(pull, item.id, 1, nil, left)
        end
        local sent, ticket = Context:Emit(item, chime and "novaTone" or "candidate", left, not chime, queued)
        if chime and sent then
            d.novaChimed, r.soundTicket = true, ticket
        end
        proof(pull, item.id, 17, chime and sent and 2 or 3, left)
    end

    -- Only one delayed read per anonymous guard or cocoon cast. Bind the
    -- callback to the pull, and validate both the public actor and bar again.
    local function verify(pull, key)
        if Context.pull ~= pull or pull.dead then return end
        local d = pull.deep
        local r = d.pending[key]
        d.pending[key] = nil
        if not r or d.open[r.unit] ~= r then return end
        local now = API.Now()
        if now >= r.ends or now < r.at + 2 or not API.Hostile(r.unit) then
            if r.guard then proof(pull, 1298428, 16, 2) end
            return
        end
        -- 复查发现冲突时，不能再凭开读时的四秒时长认定结茧。
        if r.directCocoon then r.checkedCocoon = false end
        local npc, guid = API.NPC(r.unit)
        if r.guard then
            local kind = Deep.guardKind(pull, r.unit, npc, r.id == 1298428)
            if not kind or r.guid and guid ~= r.guid or r.guard == 2 and kind ~= 2 then
                proof(pull, 1298428, 16, 3)
                return
            end
        elseif guid ~= r.guid or npc ~= r.npc
            or r.spider and (d.spiders[r.unit] ~= r.spider or not npc and not API.HostileBoss(r.unit)) then return end
        local snapshot = CaptureCast("UNIT_SPELLCAST_START", r.unit, nil, nil, r.bar, nil, true)
        local id, finish, bar, name, _, _, rawSpell = API.Cast(r.unit, false, CaptureRead, snapshot)
        local item = r.guard and pull.items.nova or pull.items.cocoon
        if d[259902] or API.ConfirmedDead(r.unit) or not item or bar ~= r.bar or finish and math.abs(r.ends - finish) > .25
            or id and id ~= item.id or name and name ~= "" and pull.castNames[name] ~= item.id then
            if r.guard then proof(pull, 1298428, 16, bar ~= r.bar and 2 or 4)
            else proof(pull, r.candidate, 4) end
            return
        end
        local left = (finish or r.ends) - now
        if r.guard then
            local range = API.GuardRange(r.unit)
            if r.filtered then
                proof(pull, item.id, 11, range == 2 and 3 or 4)
                if r.filtered.done then return end
            else
                proof(pull, item.id, 11, range)
            end
            return guardCue(pull, r, left, now, range)
        end
        r.checkedCocoon = true
        if r.cocoonClockOnly then return end
        if Deep.target(pull, item, r.unit, bar, r.token, now, left, nil, false, nil, rawSpell, nil, guid, finish) then return end
        suggest(pull, r, item, now, left)
    end
    local function delayed(pull, key)
        HUD:GuardRaidCall(verify, pull, key)
    end
    local function schedule(pull, r)
        -- Aliases of a creature share one pending verification. Prefer a
        -- stable boss/plate token to a mutable selection.
        for key, old in pairs(pull.deep.pending) do
            if old.guid == r.guid and (r.guid or old.bar == r.bar and not r.guard) and math.abs(r.at - old.at) < .25 then
                if old.filtered and not r.filtered then return end
                if bossUnits[r.unit] or observedUnits[r.unit] == "inPlate" then
                    old.key, r.key, pull.deep.pending[key] = nil, key, r
                end
                return
            end
        end
        -- 姓名板接过目标的复查后，目标可以马上换到另一名守卫。
        local key = "raid.verify." .. (r.guard and r.guid or r.unit)
        local monitor = YUI.Monitor
        if monitor and monitor.ScheduleTask and monitor:ScheduleTask(pull, key, r.at + 2.4, delayed) then
            r.key, pull.deep.pending[key] = key, r
        end
    end

    function Deep.publicNova(pull, unit, record, now, item)
        -- 新星由各自的单位负责收条，避免通用的“最近一次施法”关闭另一条。
        local r, prior = pull.deep.open[unit], record.nova
        if pull.dead or not r or r.id ~= item.id then return end
        if prior then
            -- 同一守卫的姓名板晚到，沿用原定时刻复查，避免临时目标切走后漏掉靠近。
            if prior.filtered and observedUnits[prior.unit] ~= "inPlate" and observedUnits[unit] == "inPlate"
                and r.guid and r.guid == prior.guid and r.guard and r.bar and r.bar == prior.bar
                and prior.key and pull.deep.pending[prior.key] == prior and math.abs(r.at - prior.at) < .25 then
                r.candidate, r.filtered, r.ends = item.id, record, r.ends or prior.ends
                schedule(pull, r)
                record.nova = r
            end
            return
        end
        record.nova = r
        if r.hint or r.filtered then return end
        if not r.ends then r.ends, r.estimatedEnd = record.at + item.duration, true end
        if item == pull.items.nova then
            if Context.capture and Context.Witness and r.guard == 2 and not r.npc then Context:Witness("unitName", item.id) end
            local range = r.guard and API.GuardRange(unit) or 0
            proof(pull, item.id, 11, range)
            if range == 2 then
                r.candidate, r.filtered = item.id, record
                if r.bar and r.ends > now + 2.4 then schedule(pull, r) end
                return
            end
        end
        confirmedNova(pull, r, item, r.ends - now, now)
    end

    local function retire(pull, r)
        local d = pull.deep
        if r.blockDue then Timeline:SpiderBlock(pull, r, true) end
        if r.checked and r.flight == false then Timeline:Dragon(pull, "stopFlame", API.Now(), r.at) end
        if r.veilCast then Timeline:SonyaCast(pull, r, API.Now(), true) end
        if r.key and d.pending[r.key] == r then
            if r.guard then proof(pull, 1298428, 16, 5, API.Now() - r.at) end
            d.pending[r.key] = nil
            if YUI.Monitor and YUI.Monitor.CancelTask then YUI.Monitor:CancelTask(pull, r.key) end
        end
        d.open[r.unit] = nil
        withdraw(pull, r)
    end
    Deep.retire = retire

    -- 仅在原条仍有效且新条独立证实同一施法时换绑。沿用原终点、复查任务和声音资格。
    -- 没有可比对的身份或终点时按普通换条处理，不能把另一只守卫的读条接过来。
    function Deep.rebindCast(pull, r, id, token, bar, observed, finish, name, length)
        local unit, now = r.unit, API.Now()
        local npc, guid = API.NPC(unit)
        if not finish or finish <= now + .2 or not r.ends or r.estimatedEnd or math.abs(finish-r.ends) > .05
            or r.guid ~= guid or r.npc ~= npc or not guid and not (token and token == r.token)
            or token and r.token and token ~= r.token or not API.Hostile(unit) or API.ConfirmedDead(unit)
            or length and math.abs(finish-length-r.at) > .15 then return end
        if r.key == "raid.dragon" then
            if id or observed or name and name ~= "" or not r.landing or r.targeted
                or not dragonSource(pull, r) or API.HasSpellTarget(unit) then return end
        else
            local item = r.hint
            if not item or not r.expires or r.expires <= now + .2 or math.abs(finish-r.expires) > .15
                or id and id ~= item.id or observed and observed ~= item.id
                or name and name ~= "" and pull.castNames[name] ~= item.id then return end
            if item == pull.items.nova then
                local kind = Deep.guardKind(pull, unit, npc, r.id == 1298428)
                if not kind or r.guard and kind < r.guard or API.GuardRange(unit) == 2 then return end
            elseif item ~= pull.items.passion or not Deep.deepsActor(pull, unit, npc) then return end
        end
        local record = pull.units[unit]
        if record and record.nova == r and record.bars[unit] == r.bar then
            record.bars[unit] = bar
            if record.bar == r.bar then record.bar = bar end
        end
        r.bar, r.token = bar, token or r.token
        return true
    end

    -- 寒嚎的匿名条还没有 latest 记录。只核对本场仍在读的其他入口，
    -- 同条中断或明确的白霜猛击都应取消雪球复查，不用预计时刻认人。
    function Deep.snowAlias(pull, unit, guid, token, bar, id, stopping)
        local open = pull.deep.open
        for other, r in pairs(open) do
            local reject = not stopping and not id and r.id == 1302623 and (not r.ends or r.ends > API.Now())
            local retireAlias = not r.id and (stopping or id == 1302623)
                or stopping and r.id == 1302770 and (not id or id == r.id)
            if (reject or retireAlias) and other ~= unit and not r.channel and SameIconCast(bar, token, r.bar, r.token) then
                if stopping and not guid then guid = select(2, API.NPC(unit)) end
                if SameTargetActor(unit, guid, other, r.guid) then
                    if reject then return true end
                    if pull.checkUnit == other and pull.checkBar == r.bar then ClearCheck(pull) end
                    retire(pull, r)
                end
            end
        end
    end

    -- 丢失观察位置与施法中断分开处理。只有同一守卫的同一条仍可见时才原样移交。
    function Deep.forgetGuard(pull, unit)
        local d, item = pull.deep, pull.items.nova
        local r, record = d.open[unit], pull.units[unit]
        if record and record.id == 1298428 then pull.units[unit] = nil end
        if not r or not (r.guard or r.id == 1298428) then return end
        local successor
        local pending = r.key and d.pending[r.key] == r
        if r.guid and r.bar and (pending or r.hint == item and r.expires > API.Now() + .2) then
            for _, other in pairs(d.open) do
                if other ~= r and other.guard and other.guid == r.guid and other.bar == r.bar
                    and (other.id == 1298428 or other.candidate == 1298428)
                    and (not other.ends or math.abs(other.ends - r.ends) <= .25) then
                    other.ends = r.ends
                    if pending then
                        -- 仍由原任务核对身份、条号和距离，不能因为切换观察单位提前提示。
                        other.key, other.at, other.filtered = r.key, r.at, r.filtered
                        d.pending[r.key], r.key = other, nil
                        successor = other
                        break
                    elseif Deep.guardContinues(pull, other) then
                        other.hint, other.expires = item, r.expires
                        other.novaConfirmed, other.novaOverlap = r.novaConfirmed, r.novaOverlap
                        other.soundTicket, r.soundTicket = r.soundTicket, nil
                        if d.hints[item] == r then d.hints[item] = other end
                        successor = other
                        break
                    end
                end
            end
        end
        -- 保留原波次和起点，不能让已撤销的单位拦住随后重见的同一条。
        if record and record.nova == r then record.nova = successor end
        retire(pull, r)
    end

    -- 仅双首领场次接纳第二个成员和第二个首领槽。
    local function deepsActor(pull, unit, npc)
        local pair = pull.boss.boss == 3485
        if npc then return npc == pull.boss.npc or pair and npc == 259906 end
        return (unit == "boss1" or pair and unit == "boss2" or unit == "target" or unit == "focus" or observedUnits[unit] == "inPlate")
            and API.HostileBoss(unit)
    end
    Deep.deepsActor = deepsActor

    -- 歌木的瞬发推进可能整场都没有公开编号。同单位的普通开读和成功仍可实测
    -- 宝珠的 3.5 秒跨度。只提交给静音续排，绝不把匿名成功改写成明确的法术。
    function Deep.orbEnd(pull, event, unit, id, bar, token)
        local reads = pull.deep.orbReads
        local record = reads[unit]
        if not record then return end
        -- 新开读替换旧记录，其他条的迟到收尾不能消费当前条。
        if event ~= "UNIT_SPELLCAST_START" and event ~= "UNIT_SPELLCAST_CHANNEL_START"
            and (bar and record.bar and bar ~= record.bar or token and record.token and token ~= record.token) then return end
        reads[unit] = nil
        local stop = event == "UNIT_SPELLCAST_STOP"
        if pull.dead or pull.recovered or not stop and event ~= "UNIT_SPELLCAST_SUCCEEDED"
            or id and not (stop and id == 1295752) then return end
        local matched = bar and bar == record.bar or token and token == record.token
        if (stop or record.stopped) and not matched then return end
        local now = API.Now()
        local span = now - record.at
        local portal = pull.clockOrigin and record.at >= pull.clockOrigin + 120 and math.abs(span - 5) <= .17
        if not portal and math.abs(span - 3.5) > .17 then return end
        local npc, guid = API.NPC(unit)
        if guid ~= record.guid or npc ~= record.npc or not deepsActor(pull, unit, npc)
            or API.ConfirmedDead(unit) then return end
        -- 正常收条可能先到。只在完读窗口内保留原条，仍须等同条成功。
        if stop then
            record.stopped, reads[unit] = true, record
            return
        end
        Timeline:OrbPair(pull, now, portal, record.known and matched)
    end

    local function deepsTimer(pull, id)
        local records = Timeline.pull == pull and Timeline.byID and Timeline.byID[id]
        local timer = records and records[1]
        if timer and not (timer.canceled or timer.paused or timer.unboundDue) then return timer end
    end

    local function nearSlot(timer, at, margin)
        if not timer then return false end
        return timer.due and math.abs(at - timer.due) <= margin
            or timer.lastDue and math.abs(at - timer.lastDue) <= margin
                and not (timer.lastObservation and timer.lastObservation >= timer.lastDue - margin)
    end

    -- 每个单位只留一条公开读条记录。先有成功的半秒短条，才能辨认紧跟的打击或笼罩。
    function Deep.sonyaStart(pull, unit, id, bar, token, now, finish, length, npc, guid)
        local slots = pull.deep.sonya
        local s = slots[unit]
        if not s then s = {}; slots[unit] = s end
        s.opener = nil
        if s.bar == bar and s.guid == guid and not (token and s.token and s.token ~= token) then return end
        s.stoppedVeil = nil
        if s.guid ~= guid then s.firstFanAt = nil end
        local blink = s.blinkAt
        s.blinkAt = nil
        -- 首条和后续短读都要排除只看到长条最后半秒的情况。
        local short = (not length or math.abs(length - .5) <= .1)
            and (not finish or math.abs(finish - now - .5) <= .1)
        if blink and not id and short and s.guid == guid and math.abs(now - blink - .5) <= .1 then
            Timeline:SonyaBlink(pull, blink, now)
        end
        local gap = s.completed and s.guid == guid and now - s.completed
        local lead = gap and gap >= .45 and gap <= (s.second and 14 or 8)
            and (s.second and "strike" or "short")
        if lead == "strike" and not id and not blink and s.firstFanAt and bar ~= s.bar
            and (not length or length > 1) and (not finish or finish - now > 1) then
            Timeline:SonyaConflict(pull, s.firstFanAt, now)
        end
        -- 刀扇后约 0.21 或 0.62 秒可能是踢击。打击实测 0.684 至 0.737 秒，低帧时可延至 0.767 秒。
        local paired = gap and not s.second and not s.fan and not id and short
            and (math.abs(gap - .3) <= .04 or gap >= .66 and gap <= .78 or math.abs(gap - 1.11) <= .1)
        -- 末段刀扇只能用同一来源的连续短条辅助核对。不能把打击组合自身当成刀扇。
        s.afterStrike = gap and s.second and not id and short
            and (gap >= 3.4 and gap <= 5.6 or gap >= 12.8 and gap <= 15.6)
        -- 只把上一条已完成的短读带到下一条，换条、换单位或缺成功都不能复用。
        local between = gap and s.shortAt and now - s.shortAt
        s.kickStart = between and between >= 1.11 and between <= 1.31 and not id and not s.fan
            and short and s.shortAt or nil
        s.shortAt = nil
        s.at, s.bar, s.token, s.guid, s.id = (id or short) and now or nil, bar, token, guid, id
        s.second, s.fan, s.completed = paired or id == 1292387, id == 1292396, nil
        if paired then
            -- 只复用本人目标原生透明度，不推断命中、点名文字、计时或语音。
            Deep.iconStart(pull, unit, 1292387, false, bar, token, now, finish or now + .5, npc, guid)
        end
        if not paired then return lead end
    end

    local function sonyaStop(pull, r, id, success, normalStop)
        if pull.dead or id and id ~= 1292989 and id ~= 1305053 then return end
        local timer = deepsTimer(pull, 1305053)
        if not timer or timer.native then return end
        local at = API.Now()
        if math.abs(at - r.at - 3) > .2 or r.ends and math.abs(at - r.ends) > .2 then return end
        local npc, guid = API.NPC(r.unit)
        if guid ~= r.guid or npc ~= r.npc or not deepsActor(pull, r.unit, npc) or API.ConfirmedDead(r.unit) then return end
        -- 收条有时先于成功。同一单位只保留已复核的匿名笼罩，成功时仍须通过原来的时限和身份检查。
        if normalStop and not id and r.veilMatched and r.bar and r.sonyaStep == 0 then
            local slot = pull.deep.sonya[r.unit]
            if slot and slot.bar == r.bar and slot.guid == r.guid then slot.stoppedVeil = r end
        end
        -- 复查时已被排除的喊话，不能因成功事件稍晚跨进下一阶段再生效。
        if r.sonyaLead and success and not id and r.sonyaStep == 0 and r.bar
            and (r.sonyaLead ~= "yell" or r.veilMatched) then
            if Timeline:SonyaWave(pull, at, true, r.sonyaLead, nil, r.veilMatched) and r.veilMatched then
                if observedUnits[r.unit] == "inPlate" then pull.deep.sonyaBody = r.unit end
                Deep.veilImpact(pull, at)
            end
        end
        if timer.sonyaAt or timer.firstBarrage then return end
        -- 仅作为下一条的静音候选依据，不确认身份、不修改时间轴。
        local d = pull.deep
        d.sonyaAt, d.sonyaActor, d.sonyaStep = at, guid or r.unit, r.sonyaStep
        -- 后两发才读到公开编号也不能重开一组。
        if r.sonyaStep > 0 and not d.sonyaUntil then
            d.sonyaUntil = at + (3 - r.sonyaStep) * 6.05 + .65
        end
    end

    function Deep.sonyaEnd(pull, unit, id, bar, token, event)
        local s = pull.deep.sonya[unit]
        -- 在 finish 释放原条前核对。普通收条可先到，但本身不算成功，不能借用匿名补全。
        local opener = s and s.opener
        if opener and Timeline.pull == pull then
            -- 冲突的结束通知也使本次配对失效，迟到的成功不能复用原条。
            s.opener = nil
            if pull.deep.stoppedVeilUnit == unit then pull.deep.stoppedVeilUnit = nil end
            local now = API.Now()
            if id == 1292989 and bar == opener.bar and token == opener.token and unit == opener.unit
                and s.bar == bar and s.token == token and s.guid == opener.guid and s.id == id
                and not pull.dead and math.abs(now - opener.ends) <= .15 and math.abs(now - opener.at - 3) <= .15
                and (event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_SPELLCAST_STOP") then
                local npc, guid = API.NPC(unit)
                if npc == 259912 and guid == opener.guid and not API.ConfirmedDead(unit)
                    and (bossUnits[unit] or API.Hostile(unit)) then
                    if event == "UNIT_SPELLCAST_STOP" and pull.deep.open[unit] == opener then
                        s.opener, opener.stopped = opener, true
                        pull.deep.stoppedVeilUnit = unit
                    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
                        Timeline:SonyaWave(pull, now, false, nil, opener)
                    end
                end
            end
        elseif token and (event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED") then
            -- 同一次施法也能从目标或姓名板收到打断。不同单位的条号不能单独证明同条。
            local veil = deepsTimer(pull, 1292989)
            local r = veil and veil.pendingCast
            -- 正常收条后排程器可能已释放读条，仍须撤销等待成功的同一次施法。
            local stopped = pull.deep.stoppedVeilUnit
            local slot = stopped and pull.deep.sonya[stopped]
            if slot and slot.opener and slot.opener.stopped and slot.opener.token == token then
                slot.opener, pull.deep.stoppedVeilUnit = nil, nil
            end
            if r and r.confirmedOpener and r.token == token and r.unit ~= unit then
                local source = pull.deep.sonya[r.unit]
                if source and source.opener == r then source.opener = nil end
            end
        end
        if event == "UNIT_SPELLCAST_SUCCEEDED" and Timeline.pull == pull then
            if id == 1292467 then
                if API.NPC(unit) == 259912 and not API.ConfirmedDead(unit) then
                    local now = API.Now()
                    Timeline:SonyaBlink(pull, now, now)
                end
            elseif not id and s and s.firstFanAt and s.second and s.completed and not s.at
                and bar and bar ~= s.bar and not s.blinkAt then
                -- 同来源首刀、下一组打击，再到独立瞬发。单独的成功事件不能报刀扇。
                local now = API.Now()
                local gap = s.completed - s.firstFanAt
                if gap >= 14.5 and gap <= 18 and math.abs(now - s.firstFanAt - 29.5) <= 1 then
                    local npc, guid = API.NPC(unit)
                    if guid == s.guid and deepsActor(pull, unit, npc) and not API.ConfirmedDead(unit) then
                        s.blinkAt = now
                    end
                end
            end
        end
        -- 公开的召唤、吸收只认本体成功。匿名化身另走第三轮窗口。
        if event == "UNIT_SPELLCAST_SUCCEEDED" and id == 1292832 and API.NPC(unit) == 259912 then
            Timeline:SonyaWeakness(pull, API.Now())
        end
        if event == "UNIT_SPELLCAST_SUCCEEDED" and (id == 1295565 or id == 1305053 or id == 1292753) and Timeline.pull == pull then
            local npc, guid = API.NPC(unit)
            if (npc == 259912 or id == 1305053 and not guid and deepsActor(pull, unit, npc))
                and not API.ConfirmedDead(unit) then
                if id == 1295565 and not pull.legacySonya then
                    Deep.sonyaAvatar(pull, API.Now(), 12)
                else
                    Timeline:SonyaSuccess(pull, id, API.Now(), guid)
                end
            end
        end
        if s and s.stoppedVeil and (not bar or s.bar == bar) then
            local r = s.stoppedVeil
            s.stoppedVeil = nil
            if event == "UNIT_SPELLCAST_SUCCEEDED" and bar == r.bar and not id
                and not (token and r.token and token ~= r.token) then
                sonyaStop(pull, r, nil, true)
            end
        end
        if not s or not bar or bar ~= s.bar or token and s.token and token ~= s.token then return end
        if event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
            s.at, s.completed = nil, nil
            return
        end
        local at = s.at
        if not at then return end
        s.at = nil
        if pull.dead or id and s.id and id ~= s.id then return end
        local now = API.Now()
        if math.abs(now - at - .5) > .1 then return end
        -- 匿名短条可能先停后成功。只保留原起点，成功仍须独立通过同一时间窗与身份核对。
        if event == "UNIT_SPELLCAST_STOP" and not s.id then
            s.at, s.id, s.token = at, id, token or s.token
            return
        end
        if event ~= "UNIT_SPELLCAST_SUCCEEDED" then return end
        id = id or s.id
        if id and id ~= 1292753 and id ~= 1292387 and id ~= 1292396 then return end
        local npc, guid = API.NPC(unit)
        if s.guid ~= guid or not deepsActor(pull, unit, npc) or API.ConfirmedDead(unit) then return end
        s.completed, s.token = now, token or s.token
        if not id and not pull.legacySonya then
            if s.kickStart then Timeline:SonyaPair(pull, s.kickStart, now) end
            s.shortAt = at
        end
        if id then s.second, s.fan = id == 1292387, id == 1292396 end
        if id == 1292396 or not id and s.afterStrike or s.second then
            if not s.second then s.firstFanAt = now end
            Timeline:SonyaFan(pull, now, not id, s.second)
        end
    end

    function Deep.sonyaRecheck(pull, unit, id, bar, token, guid)
        local s = pull.deep.sonya[unit]
        if not s or not s.at or not s.second or s.id or s.guid ~= guid or s.bar ~= bar
            or token and s.token and token ~= s.token then return end
        s.id, s.second, s.fan = id, false, id == 1292396
        local icon = HUD.RaidView and HUD.RaidView.targetIcon
        if icon and icon.item == pull.items.strike and icon.unit == unit and icon.bar == bar
            and not (token and icon.token and token ~= icon.token) then
            HUD.RaidView:HideTargetIcon()
        end
    end

    function Context:ClearSonyaCasts(pull)
        local d = pull.deep
        Deep.clearAvatar(pull)
        d.sonyaBody = nil
        for _, row in pairs(d.open) do retire(pull, row) end
        d.stoppedVeilUnit = nil
        for unit in pairs(d.sonya) do d.sonya[unit] = nil end
        d.sonyaAt, d.sonyaActor, d.sonyaStep, d.sonyaUntil = nil, nil, nil, nil
        ClearCheck(pull)
    end

    -- 首条匿名三秒施法也可能是弹幕。0 只保留待核对的读条，不给技能名。
    local function sonyaBarrage(pull, r)
        local d, at = pull.deep, r.at + 3
        local timer = deepsTimer(pull, 1305053)
        if not timer then return 0 end
        if timer.sonyaAt or timer.native then
            return nearSlot(timer, at, timer.sonyaAt and 1.15 or .65) and timer.index or 0
        end
        if timer.firstBarrage then
            local gap = at - timer.firstBarrage
            if math.abs(gap - 6.05) <= .35 then return 2 end
            if math.abs(gap - 12.1) <= .5 then return 3 end
            return 0
        end
        -- 只和同一施法者的上一条完整读条配对。笼罩到首发约 7.2 秒，
        -- 弹幕间约 6 秒。漏掉笼罩时第一对弹幕至多再接一发。
        if not d.sonyaAt or d.sonyaActor ~= (r.guid or r.unit) then return 0 end
        local gap, previous = at - d.sonyaAt, d.sonyaAt - pull.clockOrigin
        if d.sonyaStep == 0 and previous <= 60 and math.abs(gap - 7.2) <= .55 then return 1 end
        if previous >= 43 and math.abs(gap - 6.05) <= .35 then
            if d.sonyaStep == 2 then return 3 end
            if d.sonyaStep <= 1 and previous <= 63.75 then return 2 end
        end
        return 0
    end

    function Deep.veilImpact(pull, now)
        local d = pull.deep
        -- 成功、单位别名和本人暗影渐深共用一次落地。黑暗持续约 22 秒。
        if pull.dead or d.veilImpact and now - d.veilImpact < 22 then return end
        d.veilImpact = now
        Context:Emit(pull.items.veil, "success", 2.5)
    end

    local function sameChaser(d, other)
        if d[259902] or not other.small or d.spiders[other.unit] ~= other then return false end
        local npc, guid = API.NPC(other.unit)
        return guid == other.guid and (npc == 259902 or not npc and API.HostileBoss(other.unit))
            and not API.ConfirmedDead(other.unit)
    end

    -- 只记本场这几种已交叉核实的读条。迟到的公开编号仍走原校时路径。
    local function deepCue(pull, row, item, now, left)
        local d, last = pull.deep, pull.signals[item.key]
        if pull.dead or last and now - last < (item.duration or 2) or not Context:Observes(item) then return end
        local finish = left and now + left or now
        if left and left <= .2 then return end
        local punch = item == pull.items.breaker and Timeline.pull == pull and Timeline.deep[1322304]
        local warned = punch and punch.warnedDue and math.abs(punch.warnedDue - finish) <= (punch.spec.tolerance or 2)
        if not Signal(pull, item, "cast", left, now, warned) then return end
        d.calls = d.calls or {}
        d.calls[item] = row
        row.calledUntil = left and finish or now + 2
        if left then
            row.hint, row.expires, d.hints[item] = item, finish, row
        end
    end

    -- 条号属于各自的单位。跨单位合并须有同一施法者或同一次施法的公开证据。
    function Deep.sameCall(called, unit, guid, token, bar, ends, now)
        if not called or called.closed or now > called.calledUntil
            or guid and called.guid and guid ~= called.guid
            or ends and math.abs(ends - called.calledUntil) > .2 then return false end
        if unit == called.unit then
            if bar and called.bar and bar ~= called.bar or token and called.token and token ~= called.token then return false end
            if bar and bar == called.bar then return true end
        end
        return guid and guid == called.guid or token and token == called.token
    end

    -- 技能名受限时，只用同一敌对首领的配对事件。匿名短读必须接引导，
    -- 不能只靠预计时间判定下雨。挥砍须等同条成功，延迟看见的半截读条不校时。
    local function umbrinothCast(pull, r, prior, now)
        if r.channel then
            if not prior or prior.channel or prior.guid ~= r.guid or prior.npc ~= r.npc
                or prior.id and prior.id ~= 1295719 or math.abs(now - prior.at - .5) > .13
                or prior.length and math.abs(prior.length - .5) > .13
                or r.length and math.abs(r.length - 6) > .25 then return end
            -- 同次施法在另一入口已经明确是别招时，既不校时也不发声。
            if r.token and r.guid then
                for other, seen in pairs(pull.units) do
                    if other ~= r.unit and seen.token == r.token and seen.actor == r.guid
                        and seen.id ~= 1295719 and not seen.done and not seen.success
                        and (not seen.ends or seen.ends > now) then return end
                end
            end
            Timeline:Umbrinoth(1295719, now, "estimate")
            -- 仅同一单位的半秒短读明确成功，且新引导也核对过当前条号。普通停条仅保留候选。
            if prior.completedAt and now >= prior.completedAt and now - prior.completedAt <= .13
                and not pull.recovered and (not r.ends or r.ends - now > .2) then
                deepCue(pull, r, pull.items.rain, now, r.ends and r.ends - now or 6)
                return
            end
            suggest(pull, r, pull.items.rain, now, r.ends and r.ends - now or 6)
        elseif r.length and r.ends and math.abs(r.ends - now - r.length) < .25 then
            local item = math.abs(r.length - 1.5) <= .12 and pull.items.slash
                or math.abs(r.length - 3) <= .12 and pull.items.portal
                or math.abs(r.length - 4) <= .12 and pull.items.cave
            if item then suggest(pull, r, item, now, r.ends - now) end
        end
    end

    -- 井的匿名证据只校下一格。到成功时本格可能刚走完，仍按开读对槽。
    -- 不写 powerAt、powerBar、floodAt 或 floodPeriod，也不把整波小怪当作召唤成功。
    local function wellSlot(pull, id, start, margin)
        if pull.recovered or not pull.clockOrigin or start < pull.clockOrigin then return end
        local timer = deepsTimer(pull, id)
        if not timer or timer.native or timer.adjusted or not timer.observedPeriod or timer.alert
            or timer.lastObservation and start <= timer.lastObservation + 2 then return end
        local early, late = margin, margin
        if not margin then
            local spec = timer.spec
            local first = timer.origin == pull.clockOrigin and not timer.lastObservation
            early = first and spec.firstEarly or spec.repeatEarly
            late = first and spec.firstLate or spec.repeatLate
        end
        local due = timer.due
        if not due or start < due - early then
            due = timer.lastDue
            if due and timer.lastObservation and timer.lastObservation >= due - early then return end
        end
        if due and start >= due - early and start <= due + late then return timer, due end
    end

    -- 旧提示仍按原表判断。静音条既不能放开旧排除窗，也不能挡住原本可报的洪流。
    local function wellCueSlot(d, timer, at, margin)
        if not timer then return false end
        if timer.spec.id == 1311134 and timer.markPlan and timer.due == d.wellPowerDue then
            return math.abs(at - timer.markPlan) <= margin
                or timer.lastDue and math.abs(at - timer.lastDue) <= margin
                    and not (timer.lastObservation and timer.lastObservation >= timer.lastDue - margin)
        end
        if timer.spec.id == 1293400 and d.wellTearsDue and not timer.lastObservation
            and (timer.due == d.wellTearsDue or timer.lastDue == d.wellTearsDue) then
            return math.abs(at - d.wellTearsPlan) <= margin
        end
        return nearSlot(timer, at, margin)
    end

    -- 预计失效后用两次独立完读找回节奏。单条匿名记录不够，配对后也只预告下一轮。
    local function floodPair(pull, r, known)
        local d, start = pull.deep, r.at
        local timer = deepsTimer(pull, 1293569)
        if not timer or timer.native or timer.adjusted or not r.lateClock then return end
        local actor = r.guid or r.unit == "boss1" and r.unit
        if not actor then return end
        if not known and (wellCueSlot(d, deepsTimer(pull, 1311134), start, 1.6)
            or wellCueSlot(d, deepsTimer(pull, 1293400), start, 2)) then return end
        local gap = actor == d.floodActor and d.floodSample and start - d.floodSample
        if gap and gap < 2 then return end
        d.floodSample, d.floodActor = start, actor
        return gap and gap >= 22 and gap <= 32
    end

    local function wellSuccess(pull, r, at, elapsed, known)
        local start, d = r.at, pull.deep
        -- 原有隐时长分支可用仍在原窗口的临时目标。新增的跨窗恢复另需稳定来源。
        if not known and not r.length and not r.ends and math.abs(elapsed - 2) <= .12
            or Deep.closedCast(pull, r, at, 2, .12) then
            local power = deepsTimer(pull, 1311134)
            if power and power.lastObservation and power.lastObservation >= start - .2 then return end
            local paired = floodPair(pull, r, known)
            if not known and not paired and not wellSlot(pull, 1293569, start) then return end
            Timeline:HintNext(pull, 1293569, start, at, nil, known == 1293569 or paired, r.guid or r.unit)
        elseif not known and not r.length and not r.ends and math.abs(elapsed - 3) <= .12 then
            local power = wellSlot(pull, 1311134, start, 1.5)
            local plan = power and power.due
            if not plan or plan <= at or d.wellPowerDue == plan then return end
            local flood = deepsTimer(pull, 1293569)
            if flood and flood.lastObservation and flood.lastObservation >= start - .2 then return end
            if Timeline:WellPower(pull, start, at) then
                d.wellPowerDue = power.due
            end
        end
    end

    function Deep.finish(pull, unit, id, token, bar, canceled, success, normalStop)
        local d = pull.deep
        local r = d.open[unit]
        -- 已收起的匿名条只等原条成功。晚到明文仍走原来的公开事件路径。
        if r and r.stoppedAt then
            if bar and bar ~= r.bar or token and r.token and token ~= r.token then return end
            if normalStop and bar == r.bar and not id then return end
            d.open[unit] = nil
            if not success or id or bar ~= r.bar or pull.dead or API.Now() - r.stoppedAt > .35
                or r.stopField and r.stopField ~= pull.field then return end
        end
        -- 两个观察位置可以指向同一只怪。仅在明确同一施法者、同一条且令牌不冲突时撤下别名。
        if not success and (id == 1293180 or id == 1298428) and (token or bar) then
            local _, guid = API.NPC(unit)
            if guid then
                for _, other in pairs(d.open) do
                    if other ~= r and other.guid == guid and (other.id == id or other.candidate == id)
                        and (bar and other.bar == bar or not bar and token == other.token)
                        and not (token and other.token and token ~= other.token) then
                        retire(pull, other)
                    end
                end
            end
        end
        if r and (r.id == 1293180 or r.id == 1298428 or r.candidate == 1298428) then
            if token and r.token and token ~= r.token or id and r.id and id ~= r.id then return end
            if not bar and (id and id == r.id or token and token == r.token or canceled or not success and not r.bar) then
                return retire(pull, r)
            end
        end
        if r and pull.boss.map == 3052 and token and r.token and token ~= r.token then return end
        if r and (r.calledUntil or r.priorCall) and (bar == r.bar or canceled and not bar) then
            local called = r.priorCall or r
            called.closed = true
            if called ~= r then withdraw(pull, called) end
        end
        if r and pull.boss.boss == 3490 and r.sonyaStep ~= nil and not canceled and bar == r.bar and (bar or not success) then
            sonyaStop(pull, r, id, success, normalStop)
        end
        if r and r.sustained and not bar then
            -- 无公开条号时，STOP/中断可撤销候选，不能把成功事件当成身份或校时依据。
            if not success then
                edge(pull, unit, nil, canceled and 5 or 7, API.Now() - r.at)
                retire(pull, r)
            end
            return
        end
        if not r or not bar or r.bar ~= bar then
            if r and r.clock == 1292327 and (success or canceled) then proof(pull, 1292327, 18, 1) end
            if r and canceled and not bar then retire(pull, r) end
            if id and not success then edge(pull, unit, id, canceled and 5 or 4) end
            return
        end
        local at = API.Now()
        local elapsed = at - r.at
        local known = id or r.id
        if not success then edge(pull, unit, known, canceled and 5 or known and 4 or 7, elapsed) end
        if success and r.channel then return end
        -- 短读有时先报成功和收条，再开始引导。只留这条的起点供紧邻的引导配对。
        if pull.boss.boss == 3488 and not known and not canceled and not pull.dead and not r.channel
            and not r.hint and math.abs(elapsed - .5) <= .13 then
            local npc, guid = API.NPC(unit)
            if npc ~= r.npc or guid ~= r.guid or not deepsActor(pull, unit, npc) or API.ConfirmedDead(unit) then
                retire(pull, r)
                return
            end
            r.windup = true
            if success and not r.completedAt then r.completedAt = at end
            return
        end
        if not r.stoppedAt then retire(pull, r) end
        if pull.dead or r.windup or id and r.id and id ~= r.id or token and r.token and r.token ~= token then return end
        -- 保留到同槽的下一次事件，不保留画面或复查任务。只有原本需要成功的分支补证。
        if normalStop and not known and not r.channel and not pull.recovered
            and (r.chainBar and math.abs(elapsed - 3) <= .17
                or r.clock == "well" and not r.wellRestart and not r.wellConflict
                    and (math.abs(elapsed - 2) <= .12 or math.abs(elapsed - 3) <= .12)
                or r.clock == 1292327 and math.abs(elapsed - 2) <= .17
                or r.crystalBar and math.abs(elapsed - 1.9) <= .15
                or pull.boss.boss == 3488 and math.abs(elapsed - 1.5) <= .14) then
            local npc, guid = API.NPC(unit)
            if npc == r.npc and guid == r.guid and not API.ConfirmedDead(unit) then
                r.stoppedAt, r.stopField, d.open[unit] = at, pull.field, r
            end
        end
        if pull.boss.boss == 3488 then
            if (not known or known == 1295903) and success and not canceled and not r.channel
                and (not r.length or math.abs(r.length - 1.5) <= .14)
                and (math.abs(elapsed - 1.5) <= .14
                or r.opened and math.abs(at - r.opened - 1.5) <= .14) then
                local npc, guid = API.NPC(unit)
                if npc == r.npc and guid == r.guid and deepsActor(pull, unit, npc) and not API.ConfirmedDead(unit) then
                    if not known then
                        local matched = bar and bar == r.bar and not r.opened
                            and (not r.ends or math.abs(at - r.ends) <= .15)
                        Timeline:Umbrinoth(1295903, at, "estimate", nil, matched)
                    end
                end
            end
            return
        end
        -- A chase ending early can be exactly what precedes a cocoon. Its
        -- stop is context only, never proof that the next cast succeeded.
        if r.gaze then
            local s = r.spider
            if s and d.spiders[unit] == s and s.gazeAt == r.at then
                s.gazeAt = nil
                if canceled or elapsed < 19.5 and (not r.ends or at < r.ends - .35) then
                    Timeline:ChaseLost(pull, s)
                end
                if elapsed >= 0 and elapsed <= 20.5 and (not id or id == 1308207) then
                    s.ended = at
                    s.direct = not canceled and elapsed > 0
                    -- 收条仍可衔接绞索。只有公开截止时间能证明提前停追，留出收条误差。
                    s.endedEarly = Context.capture and r.ends and elapsed > 0 and at < r.ends - .35
                end
            end
            return
        end
        if r.clock == 1292327 and (canceled or not known and success and math.abs(elapsed - 2) > .17) then
            proof(pull, 1292327, 18, canceled and 4 or 5, elapsed)
        end
        if canceled or elapsed <= 0 or elapsed > 15 or r.ends and math.abs(at - r.ends) > .36 then return end
    -- 编号到成功事件才公开时，仍须核对原条。不能把已复查过的起点丢给仅见成功的兜底。
    if r.key == "raid.dragon" and success and known == 18435 and r.checked and not r.targeted
        and r.flight == nil and not r.landing then
        r.flame = true
        return dragonEnd(pull, r, at, elapsed, success, normalStop)
    end
    if known == 18435 and success and pull.boss.boss == 1084 and d.flying == nil and not r.channel
            and math.abs(elapsed-2) <= .12 and dragonSource(pull, r) then
            d.groundAt, d.groundUnit, d.groundActor, d.ballAt = r.at, unit, r.guid, nil
        end
        if r.key == "raid.dragon" and not known then
            return dragonEnd(pull, r, at, elapsed, success, normalStop)
        end
        if known == 1308194 and success and r.spider and r.spider.small and d.spiders[unit] == r.spider then
            r.spider.cocoonAt = at
        end
        if r.waitPair then
            -- 只留同一敌对首领姓名板的同条成功。收条、打断或仅时长相近都不能启动计时。
            if success and not known and not d[271308] and not d[259902] and not pull.recovered
                and math.abs(elapsed - 2) <= .17 and d.spiders[unit] == r.spider
                and not r.spider.small and API.HostileBoss(unit) and not API.ConfirmedDead(unit) then
                local currentNPC, currentGUID = API.NPC(unit)
                if not currentNPC and not currentGUID then
                    r.done, d.waitPair = at, r
                end
            end
            return
        end
        if not r.clock and not r.directCocoon and not r.lateClock then return end
        local npc, guid = API.NPC(unit)
        if guid ~= r.guid or npc ~= r.npc or API.ConfirmedDead(unit)
            or not npc and not API.HostileBoss(unit)
            or r.paired and not r.spider.large and not sameChaser(d, r.paired) then
            if r.clock == 1292327 then proof(pull, 1292327, 18, 3, elapsed) end
            return
        end
        if r.directCocoon then
            if not known and not d[259902] and d.spiders[unit] == r.spider and r.spider.small
                and (r.checkedCocoon or r.checkedCocoon == nil and r.length) and math.abs(elapsed - 4) <= .17 then
                Timeline:Observe(1308194, at, "success")
                r.spider.cocoonAt = at
                if not r.cocoonClockOnly then deepCue(pull, r, pull.items.cocoon, at) end
            end
            return
        end
        if r.clock == "well" then
            if at < r.at + .4 or r.wellRestart and not known then return end
            if known == 1311134 then
                d.powerAt = r.at
            elseif known == 1293569 or not known and r.floodWindow and math.abs(elapsed - 2) <= .15
                and (not r.length or math.abs(r.length - 2) <= .15) then
                local gap = d.floodAt and r.at - d.floodAt
                if gap and gap < 2 then return end
                d.floodPeriod = gap and gap >= 22 and gap <= 32 and gap or nil
                d.floodAt = r.at
            elseif not known and wellCueSlot(d, deepsTimer(pull, 1311134), r.at, 1.5) then
                -- An observed opener in the empower window is context only.
                d.powerBar = r.at
            end
            -- 先完整保留旧版的同条语音上下文，再独立判断是否只校下一格。
            if success and not r.wellConflict and not r.wellRestart
                and (not known and not r.length and not r.ends
                    or r.lateClock and (known == 1293569 or not known and r.length and r.ends)) then
                wellSuccess(pull, r, at, elapsed, known)
            end
            return
        end
        if r.lateClock and known == r.lateClock and success then
            if known == 1302623 and Deep.closedCast(pull, r, at, 1, .12) then
                Timeline:HintNext(pull, known, r.at, at)
            elseif known == 1302131 and Deep.closedCast(pull, r, at, 3, .17) then
                clock(pull, known, r.at, at, "measured", nil, nil, true)
            end
            return
        end
        if not r.clock then return end
        if r.clock == "crystal" and success and not r.channel and (not known or known == 1305867)
            and math.abs(elapsed - 1.9) <= .15 and (not r.length or math.abs(r.length - 1.9) <= .15)
            and (not r.ends or math.abs(at - r.ends) <= .15) and deepsActor(pull, unit, npc) then
            Deep.afterPulse(pull, r, at)
            -- 停条已校过这一格。成功只补同源脉冲依据，不再推进一次时间轴。
            if r.stoppedAt and d.pulseAt == r.stoppedAt then
                d.pulseUnit, d.pulseGUID, d.pulsePair = unit, guid, r.stoppedPair
                return
            end
        end
        if r.clock == 1292327 and known == 1292327 and math.abs(elapsed - 2) <= .17 then
            r.spider.pierceAt = at
        elseif r.clock == "crystal" and (known == 1305867 or known == 1322304)
            and math.abs(elapsed - (known == 1305867 and 1.9 or 1)) <= .17 then
            d.shortID, d.shortAt = known, at
        end
        if not known then
            local candidate = r.clock
            if candidate == "crystal" then
                if math.abs(elapsed - 1) <= .12 then candidate = 1322304
                elseif math.abs(elapsed - 1.9) <= .17 then candidate = 1305867
                elseif math.abs(elapsed - 3) <= .17 then candidate = 0
                else return end
            end
            -- A delayed STOP must not turn a different public duration into a match.
            if r.length then
                local expected = candidate == 1322304 and 1 or candidate == 1305867 and 1.9 or candidate == 1292327 and 2 or 3
                if math.abs(r.length - expected) > .17 or math.abs(elapsed - r.length) > .32 then return end
            end
            -- 迟到的短条只能由同一只已识别大蜘蛛的同条成功接回。普通收条仍走原来的时间窗。
            local previousPierce = candidate == 1292327 and success and bar and bar == r.bar
                and r.spider and r.spider.large and d.spiders[unit] == r.spider and r.spider.pierceAt
            local source
            if r.crystalBar and success and not pull.recovered and (candidate == 1305867 or candidate == 0) then
                local npc, guid = API.NPC(unit)
                if npc == r.npc and guid == r.guid and deepsActor(pull, unit, npc) and not API.ConfirmedDead(unit) then
                    source = unit
                end
            end
            local pairedAttune = source and source == d.pulseUnit and r.guid == d.pulseGUID
                and (candidate == 1305867 or candidate == 0 and d.pulsePair) and d.pulseAt
            local actor = candidate == 1292327 and success and bar and bar == r.bar
                and not d[271308] and r.spider and not r.spider.small and d.spiders[unit] == r.spider
                and (npc == 271308 or previousPierce or r.opposite and r.paired and not d[259902]) and r.spider or nil
            if candidate == 1302131 and r.chainBar and success and bar and bar == r.bar then
                local currentNPC, currentGUID = API.NPC(unit)
                actor = currentNPC == r.npc and currentGUID == r.guid and deepsActor(pull, unit, currentNPC)
                    and not API.ConfirmedDead(unit)
            end
            local applied, resolved, recovered = clock(pull, candidate, r.at, at, "measured", previousPierce, pairedAttune, actor)
            -- 只给实际参与校时且已留样的同条成功升权，不分配条号，也不补录已丢失的事件。
            local c = applied and success and (r.crystalBar or candidate == 1302131) and Context.capture
            if c and c.inputWeights and c.bars and bar then
                local key = c.bars.byKey[bar]
                local rows = c.run.visibility.rows
                local last = rows[#rows]
                if key and last and last[2] == 3 and last[6] == key then c.inputWeights[key] = 4 end
            end
            if applied and resolved == 1305867 then
                local pulse = deepsTimer(pull, 1305867)
                if r.stoppedAt then
                    r.stoppedPair = unit == d.pulseUnit and r.guid == d.pulseGUID and d.pulseAt
                        and pulse and math.abs(at - d.pulseAt - pulse.spec.intervals[1]) <= 2
                end
                d.pulsePair = source and source == d.pulseUnit and r.guid == d.pulseGUID and d.pulseAt
                    and pulse and math.abs(at - d.pulseAt - pulse.spec.intervals[1]) <= 2
                d.pulseUnit, d.pulseGUID, d.pulseAt = source, r.guid, at
            end
            if applied and r.spider and not recovered then
                r.spider.large, r.spider.pierceAt = true, at
            elseif applied and resolved == 1304518 and success and (not d.moveAt or at - d.moveAt >= 3) then
                -- 有前序脉冲、同条成功、时长与调谐窗口四项依据才补静音小字。
                local item = pull.items.attunement
                d.moveAt = at
                if item and pull.display[item] then
                    Context:Emit(item, "moveHint", 2.5, true)
                    if Context.capture and Context.Witness then Context:Witness("attuneMove", item.id, 2) end
                end
            end
        end
    end

    local function floodWindow(pull, at)
        local d = pull.deep
        local power = deepsTimer(pull, 1311134)
        local tears = deepsTimer(pull, 1293400)
        if wellCueSlot(d, power, at, 1.6) or wellCueSlot(d, tears, at, 2)
            or power and power.lastObservation and math.abs(at - power.lastObservation) <= 1.6
            or tears and tears.lastObservation and math.abs(at - tears.lastObservation) <= 2 then return false end
        if d.floodAt then
            local since = at - d.floodAt
            if since < 22 then return false end
            if since <= 32 then return true end
        end
        local prior = power and power.lastObservation or d.powerBar
        return prior and at - prior >= 10 and at - prior <= 16
    end

    local function floodReady(d, at, span)
        local power = d.powerAt and at - d.powerAt >= 10 and at - d.powerAt <= 16
        local gap = d.floodAt and at - d.floodAt
        local repeatCast = gap and gap >= 22 and gap <= 32
        if span then return math.abs(span - 2) <= .15 and (power or repeatCast) end
        -- 缺时长时，同条复查还需上一轮与本轮强化相互印证，或连续两轮实测的间隔。
        return repeatCast and (power or d.floodPeriod and math.abs(gap - d.floodPeriod) <= 1)
    end

    local function crystalHint(pull, at, span)
        local s = Timeline.pull == pull and Timeline.deep
        if not s or not s[1304518] then return end
        -- The two transitions both take three seconds. Only a pulse in this
        -- half, followed by a distinct long cast near its split, can be attune.
        if (not span or math.abs(span - 3) <= .17) and s.phase == 1305867 and s.previous == s.phase
            and s.previousAt and at >= s.previousAt and at + 3 - s.previousAt <= 17
            and nearSlot(deepsTimer(pull, 1304518), at + 3, 2)
            and not nearSlot(deepsTimer(pull, 1305127), at + 3, 3) then
            return pull.items.attunement, .4
        end
        if not span or math.abs(span - 1.9) <= .17 then
            if Timeline:DeepDue(pull, 1305867, at + 1.9) then return pull.items.pulse, .38 end
        end
        if not span or math.abs(span - 1) <= .12 then
            if Timeline:DeepDue(pull, 1322304, at + 1) then return pull.items.breaker, .25 end
            -- A measured split can support the projected first punch only.
            -- It must not promote a phase, advance a timer or arm early audio.
            local b = deepsTimer(pull, 1322304)
            if not s.phase and s.phaseAt and s[1304518].estimateAt == s.phaseAt
                and b and b.origin == s.phaseAt and b.index == 1 and b.due
                and math.abs(at + 1 - b.due) <= 1.5 then return pull.items.breaker, .25 end
        end
    end

    local function crystalReady(pull, item, at, span)
        if not item or item ~= pull.items.pulse and item ~= pull.items.breaker then return false end
        local s, d, id = Timeline.deep, pull.deep, item.id
        local r = deepsTimer(pull, id)
        if not r or r.index ~= 2 or r.adjusted or r.native or r.stopAfter or not r.lastDue
            or s.phase ~= id or s.previous ~= id or s.previousAt ~= r.lastDue
            or math.abs(at + item.duration - r.lastDue - r.spec.intervals[1]) > .75 then return false end
        -- 必须有同阶段首条的真实完成，不能把时间轴自然过期算成一轮。
        if r.estimateAt ~= r.lastDue and not (r.lastEdge == "success" and r.lastObservation == r.lastDue)
            and not (d.shortID == id and math.abs(d.shortAt - r.lastDue) <= .17) then return false end
        if span then return true end
        -- 本条时长也隐藏时，另需实际切段的长条与第一条短读条配对。
        local split = s[id == 1305867 and 1305127 or 1304518]
        return r.origin and (split.estimateAt == r.origin or s.switchedAt == r.origin)
            and math.abs(r.lastDue - r.origin - r.spec.anchorDelay) <= 1
    end

    local function snowWindow(pull, at)
        local toss = pull.deep.tossAt
        local slam = deepsTimer(pull, 1302623)
        return toss and math.abs(at - toss) <= .35
            or nearSlot(deepsTimer(pull, 1302770), at, 1.2)
                and not nearSlot(slam and not slam.projection and slam, at, 1)
    end

    local function pierceReady(pull, row, span)
        local d, s, other = pull.deep, row.spider, row.paired
        if d[271308] or s.small or d.spiders[row.unit] ~= s then return false end
        -- 同单位上一轮在窗口内正常读完，或另一只蜘蛛仍在追击且本条确为两秒。
        if s.pierceAt and row.at > s.pierceAt then return true end
        if not span or not other or not other.gazeAt then return false end
        local chase = d.open[other.unit]
        return chase and chase.gaze and chase.spider == other and row.at - other.gazeAt <= 20.5
            and (not chase.ends or chase.ends > row.at) and sameChaser(d, other)
    end

    local function snowMine(pull, row, now, left, length, id, name)
        local item = pull.items.snowball
        if Deep.disputedTarget(pull, row.unit, item.id, row.bar, row.token, row.guid, now) then
            if Context.capture and Context.Decision then Context:Decision(item, "targetDispute", now) end
            return
        end
        -- 匿名条即使目标是本人，也不能证明这次读的是雪球。只认同条复查到的明确技能。
        if Context.capture and Context.Witness and row.bar
            and (id == item.id or name and pull.castNames[name] == item.id) then
            Context:Witness("mine", item.id)
        end
        -- 只接收实际施法目标。无时长时还需同条持续超过猛击或有投掷前导。
        local toss = pull.deep.tossAt
        if snowWindow(pull, row.at) and (length and math.abs(length - 1.5) <= .12
            or now - row.at >= 1.12 or toss and math.abs(row.at - toss) <= .35) then
            deepCue(pull, row, item, now, left)
        else
            suggest(pull, row, item, now, left)
        end
    end

    local function wantsFollow(pull, item)
        if item == pull.items.barrage and pull.items.veil and Context:Observes(pull.items.veil) then return true end
        return pull.display[item] or (item == pull.items.orb or item == pull.items.barrage)
            and pull.display[pull.items.timeline] or (item == pull.items.pierce or item == pull.items.snowball
            or item == pull.items.flood or item == pull.items.pulse or item == pull.items.breaker or item == pull.items.passion)
            and Context:Observes(item)
    end

    -- 同条别名共用一次可取消复查，双首领的激情新星可以各有一条。
    local followKey = "raid.deeps.follow"
    local passionKey = "raid.deeps.passion"
    local checkLater
    local function follow(pull, key)
        if Context.pull ~= pull then return end
        local d = pull.deep
        local r = d.pending[key]
        d.pending[key] = nil
        if not r or pull.dead or d.open[r.unit] ~= r then return end
        local now, item, unit = API.Now(), r.followItem, r.unit
        if item == pull.items.snowball and (r.snowAway or r.calledUntil) then return end
        local elapsed = now - r.at
        if now < r.at + r.delay or elapsed >= item.duration - .2 or not wantsFollow(pull, item) then return end
        local npc, guid = API.NPC(unit)
        if r.guid ~= guid or r.npc ~= npc or API.ConfirmedDead(unit)
            or r.paired and (d[259902] or not r.paired.small or d.spiders[r.paired.unit] ~= r.paired)
            or r.spider and (d[271308] or d.spiders[unit] ~= r.spider or r.spider.small
                or not npc and not API.HostileBoss(unit))
            or not r.spider and not deepsActor(pull, unit, npc) then
            proof(pull, item.id, 4, npc, elapsed)
            return
        end
        local snapshot = CaptureCast("UNIT_SPELLCAST_START", unit, nil, nil, r.bar, nil, true)
        local id, finish, bar, name, length, casting, rawSpell = API.Cast(unit, false, CaptureRead, snapshot)
        if pull.boss.boss == 3490 and (id == 1292989 or name and pull.castNames[name] == 1292989) then
            item = pull.items.veil
        end
        if r.sustained and not casting or bar ~= r.bar or id and id ~= item.id or name and name ~= "" and pull.castNames[name] ~= item.id
            or length and math.abs(length - item.duration) > .17
            or finish and math.abs(finish - r.at - item.duration) > .2
            or item == pull.items.flood and not floodWindow(pull, r.at)
            or item == pull.items.pierce and not Timeline:DeepDue(pull, item.id, r.at + 2)
            or pull.boss.boss == 3484 and crystalHint(pull, r.at, length) ~= item then
            -- 早复查已否决这颗宝珠，晚复查即使重新受限也不能再喊或续排。
            if item == pull.items.orb and d.orbReads then
                local read = d.orbReads[unit]
                if read and read.at == r.at and read.bar == r.bar then d.orbReads[unit] = nil end
                local live = pull.field and pull.field.open[unit]
                if live and live.bar == r.bar and live.guid == r.guid
                    and not (live.token and r.token and live.token ~= r.token) then live.orbCandidate = nil end
            end
            proof(pull, item.id, 4, nil, elapsed)
            retire(pull, r)
            return
        end
        local left = (finish or r.ends or r.at + item.duration) - now
        -- 匿名条的延迟复查可能才读到公开身份。只留同条身份，等真实成功再校时。
        if r.sustained and bar and (item == pull.items.orb or item == pull.items.barrage or item == pull.items.veil)
            and (id == item.id or name and pull.castNames[name] == item.id) then
            r.readSpell, r.readEnd = item.id, finish or r.ends or r.at + item.duration
            -- 复查才公开的宝珠仍在读条时，沿用开读校验和同一限频，禁止按时长补喊。
            if item == pull.items.orb and not pull.legacyOrb and pull.cueRules and now - r.at <= .75 then
                local read = d.orbReads and d.orbReads[unit]
                if read and read.bar == bar then read.known = true end
                Deep.cueCast(pull, unit, "UNIT_SPELLCAST_START", item.id, bar, item.id, r.readEnd, bar)
            end
        end
        if r.verifyOnly and not r.readSpell and not r.sonyaLead then return end
        if item == pull.items.pierce or item == pull.items.orb then
            if id or length or finish or r.length or r.ends or _G.issecretvalue and _G.issecretvalue(rawSpell) then
                Deep.target(pull, item, unit, bar, r.token, now, left, nil, false, nil, rawSpell, nil, guid, finish)
            end
            -- 实测 126 秒已有五秒传送门。只限制完全匿名的估计，仍允许回读真实身份和时长。
            if item == pull.items.orb and not (r.readSpell or length or finish or r.length or r.ends)
                and (not pull.clockOrigin or r.at - pull.clockOrigin >= 120) then return end
        end
        if pull.boss.boss == 3490 then
            r.sonyaStep = item == pull.items.veil and 0 or sonyaBarrage(pull, r)
            if r.sonyaStep == 0 then
                if r.sonyaLead and not id and bar and (not name or name == "") then
                    -- 喊话必须始终没有目标。短读、打击组合另有依据，不能用目标可显示来否定。
                    if r.sonyaLead == "yell" and API.HasSpellTarget(unit) then return retire(pull, r) end
                    r.veilCast = true
                    Timeline:SonyaCast(pull, r, now)
                end
                if r.veilMatched or r.readSpell == 1292989 then
                    -- 复查迟到时不把准备语音挤到落地音上。
                    if left >= 1.25 then deepCue(pull, r, pull.items.veil, now, left) end
                    return
                end
                if not (id or name and name ~= "") then return end
                if item == pull.items.barrage then r.sonyaStep = 1 end
            end
        end
        if item == pull.items.pierce and pierceReady(pull, r, length)
            or item == pull.items.flood and floodReady(d, r.at, length)
            or pull.boss.boss == 3484 and crystalReady(pull, item, r.at, length) then
            return deepCue(pull, r, item, now, left)
        end
        if item == pull.items.snowball then
            if r.channel or r.delay < 1 and not snowWindow(pull, r.at) then return end
            local mine, known, targetName = API.TargetsPlayer(unit)
            if Context.capture then Deep.targetResult(item, mine, known, now) end
            if snapshot and known then snapshot[7] = mine and 1 or 0 end
            sample(pull, item.id, "target", mine and 1 or known and 0 or -1, 1, 0)
            if not mine and (id or length or elapsed >= 1.12 or r.at == d.tossAt)
                and Deep.target(pull, item, unit, bar, r.token, now, left, targetName, true, nil, rawSpell, nil, guid, finish) then return end
            if known and not mine then return withdraw(pull, r) end
            if mine then
                snowMine(pull, r, now, left, length, id, name)
                if not length and r.delay < 1 and elapsed < 1.12 and not r.calledUntil then
                    return checkLater(pull, r, item, 1.12)
                end
                return
            end
            -- 窗口内读不到目标，沿用窗口外的同条复查。超过猛击时长才给通用静音提示。
            if r.delay > 1 or elapsed >= 1.12 then
                if not (d.hints[item] and d.hints[item].expires > now)
                    and Deep.snowHint(pull, now, left) then
                    r.hint, r.expires, d.hints[item] = item, now + left, r
                    proof(pull, item.id, 1, 1, elapsed)
                    if Context.capture and Context.Witness then Context:Witness("snowLead", item.id, 2) end
                end
                return
            end
            return checkLater(pull, r, item, 1.12)
        end
        if item == pull.items.passion and r.bar and r.sustained and not r.channel and not pull.recovered
            and pull.clockOrigin and r.at >= pull.clockOrigin + 14 and left >= .85
            and (npc or not guid and API.HostileBoss(unit)) and pull.cueLast then
            -- 本场两名首领的迷醉是瞬发。敌对首领同条普通施法在 0.7 秒后仍持续，
            -- 且时长、名字和身份均无冲突时才报准备。与已识别开读共用同一波的去重。
            Deep.cueCall(pull, item, now, pull.cueRules[item.id].gap, 3)
        end
        suggest(pull, r, item, now, left)
    end
    local function runFollow(pull, key)
        HUD:GuardRaidCall(follow, pull, key)
    end
    checkLater = function(pull, row, item, delay, key)
        if not item or not wantsFollow(pull, item) or not item.duration or row.ends
            and math.abs(row.ends - row.at - item.duration) > .2 then return end
        local d, monitor = pull.deep, YUI.Monitor
        key = key or followKey
        local old = d.pending[key]
        if old and (bossUnits[old.unit] or not bossUnits[row.unit]) then return end
        if monitor and monitor.ScheduleTask and monitor:ScheduleTask(pull, key, row.at + delay, runFollow) then
            row.key, row.followItem, row.delay = key, item, delay
            d.pending[key] = row
        end
    end

    -- 复用本次开读快照。仅有时长和预计时刻的读条仍只给候选画面。
    local function castHint(pull, row, boss, pierce, now, snapshot)
        local span = row.length
        if boss == 3483 then
            row.floodWindow = floodWindow(pull, row.at)
            if span and not row.floodWindow and (wellCueSlot(pull.deep, deepsTimer(pull, 1311134), row.at, 1.6)
                or wellCueSlot(pull.deep, deepsTimer(pull, 1293400), row.at, 2)) then return end
        end
        if not span or not row.ends then
            if boss == 3484 then
                local item, delay = crystalHint(pull, row.at, span)
                checkLater(pull, row, item, delay)
            elseif boss == 3483 and row.floodWindow then
                checkLater(pull, row, pull.items.flood, 1.1)
            elseif boss == 3491 and snowWindow(pull, row.at) then
                checkLater(pull, row, pull.items.snowball, .32)
            elseif boss == 3491 and not row.channel and (not span or math.abs(span - 1.5) <= .12) then
                checkLater(pull, row, pull.items.snowball, 1.12)
            end
            return
        end
        local left = row.ends - now
        if left <= .2 or left > span + .1 or span - left > .4 then return end
        local item
        if pierce and math.abs(span - 2) <= .17 then
            item = pull.items.pierce
        elseif boss == 3484 then
            local crystal = crystalHint(pull, row.at, span)
            if crystalReady(pull, crystal, row.at, span) then return deepCue(pull, row, crystal, now, left) end
            suggest(pull, row, crystal, now, left)
        elseif boss == 3483 and math.abs(span - 2) <= .15 then
            if row.floodWindow and floodReady(pull.deep, row.at, span) then
                return deepCue(pull, row, pull.items.flood, now, left)
            end
            suggest(pull, row, pull.items.flood, now, left)
        elseif boss == 3491 and math.abs(span - 1.5) <= .12 and Context:Observes(pull.items.snowball) then
            local mine, known, targetName = API.TargetsPlayer(row.unit)
            if Context.capture then Deep.targetResult(pull.items.snowball, mine, known, now) end
            if snapshot and known then snapshot[7] = mine and 1 or 0 end
            sample(pull, 1302770, "target", mine and 1 or known and 0 or -1, row.targetPending and 1 or 0, 0)
            row.targetPending = not known and not row.targetPending
            if mine then
                snowMine(pull, row, now, left, span)
            elseif not Deep.target(pull, pull.items.snowball, row.unit, row.bar, row.token, now, left, targetName, true,
                nil, nil, nil, row.guid, row.ends)
                and not known and (row.targetPending == false or pull.deep.tossAt and math.abs(row.at - pull.deep.tossAt) <= .35) then
                local d, snow = pull.deep, pull.items.snowball
                local previous = d.snowHintAt
                Deep.snowHint(pull, now, left)
                if d.snowHintAt ~= previous then
                    row.hint, row.expires, d.hints[snow] = snow, row.ends, row
                    if Context.capture and Context.Witness and row.targetPending then Context:Witness("snowLead", snow.id) end
                end
            end
        end
        if item and Timeline.DeepDue and Timeline:DeepDue(pull, item.id, row.ends) then
            if pierceReady(pull, row, span) then deepCue(pull, row, item, now, left)
            else suggest(pull, row, item, now, left) end
        end
    end

    -- 只给目标小字保留同一观察位置的前摇。另一只蜘蛛的开读、换绑或失败不能给引导续时。
    local function gazeLead(slot, r, currentBar)
        if not slot.chaseAt or r.channel then return end
        local match = not r.spider.large and (r.id == 1308207 or not r.id and r.bar == currentBar)
            and (not r.length or math.abs(r.length - 1) <= .2)
            and (not r.ends or math.abs(r.ends - r.at - 1) <= .2)
        slot.leads[r.unit] = match and r or nil
    end

    local function gazeEnabled(item)
        local settings = HUD.RaidSettings
        local visual = settings:Visual(item, false)
        local layout = settings:Read(false).layout
        return visual.targetMode ~= "off" and layout.alert.show and layout[visual.view or item.kind].show
    end

    local function gazeTarget(pull, unit, now, bar, token, guid, finish, resume)
        local slot, view, item = pull.gazeLabel, HUD.RaidView, pull.items.fixate
        if not pull.display[item] or not view or not view.ShowGazeTarget then return end
        local at, lead = slot.chaseAt, slot.leads[unit]
        slot.leads[unit] = nil
        if finish and slot.chaseFinish and finish < slot.chaseFinish - .35 then return end
        -- 引导约二十秒，文字只有开头三秒。条号按单位分配，换号、换板都不能单独证明新一轮。
        local recast = lead and lead.at > at and lead.guid == guid and lead.spider == pull.deep.spiders[unit]
            and math.abs(now - lead.at - 1) <= .2
        local newToken = token and slot.chaseToken and token ~= slot.chaseToken
            and (not slot.namedItem or not finish or not slot.chaseFinish or finish > slot.chaseFinish + .35)
        local fresh = not resume and (not at or newToken or (not token or token ~= slot.chaseToken)
            and (recast or now >= (slot.chaseFinish or at + 20)))
        local missing
        if fresh then
            if slot.namedItem then Deep.clearTarget(slot) end
            if not view:ShowGazeTarget(item, unit) then
                -- 目标可能晚于开读。仅借已有转向事件补字，不给关闭的点名安排回读。
                if not gazeEnabled(item) then return end
                missing = true
            end
            slot.chaseAt, slot.chaseFinish, slot.chaseToken, slot.chaseActor = now, finish, token, guid
            slot.alias = nil
        else
            if now >= at + 3 or guid and slot.chaseActor and guid ~= slot.chaseActor
                or finish and slot.chaseFinish and math.abs(finish - slot.chaseFinish) > .35 then return end
            if slot.namedItem then
                local old = slot.namedUnit
                if not resume and old ~= unit and not slot.namedMissing and (bossUnits[old]
                    or not bossUnits[unit] and observedUnits[unit] ~= "inPlate") then
                    slot.alias = unit
                    return
                end
                if old == unit and slot.namedBar == bar and not slot.namedMissing then return end
                if not gazeEnabled(item) then return end
                local name = API.SpellTargetName(unit)
                if old ~= unit and not slot.namedMissing and not (_G.issecretvalue and _G.issecretvalue(name)) and not name then return end
                if old ~= unit then slot.alias = not resume and old or nil end
                slot.namedUnit, slot.namedBar, slot.namedToken = unit, bar, token
                slot.namedActor, slot.namedFinish = guid, finish
                if view.RefreshCastTarget then
                    Deep.refreshName(slot, item, unit, name, item.id, nil, now)
                end
                return
            end
            -- 失去观察位置只允许补回原行的余时。收条、打断和切换机制不走此路径。
            if not slot.detached or not view.ShowCastTarget or not gazeEnabled(item) then return end
            if not view:ShowCastTarget(item, unit, at + 3 - now, API.SpellTargetName(unit)) then missing = true end
        end
        slot.namedItem, slot.namedUnit, slot.namedBar, slot.namedToken = item, unit, bar, token
        slot.namedUntil, slot.namedMissing, slot.detached = slot.chaseAt + 3, missing, nil
        slot.namedActor, slot.namedFinish = guid, finish
        if not missing and Context.capture and Context.Witness then Context:Witness("gazeTarget", item.id) end
    end

    -- 换板未必重发引导。只在失去原入口后的余时内核对当前引导，不合成开读事件。
    function Deep.resumeGaze(pull, unit, now)
        local slot, d = pull.gazeLabel, pull.deep
        if now >= slot.chaseAt + 3 - .05 or slot.chaseFinish and slot.chaseFinish <= now then
            slot.detached = nil
            return
        end
        if d[259902] or not pull.display[pull.items.fixate]
            or slot.leads[unit] or d.spiders[unit] and d.spiders[unit].large then return end
        local prior = d.open[unit]
        if slot.namedItem and (not prior or not prior.gaze or prior.at < slot.chaseAt) then return end
        local npc, guid = API.NPC(unit)
        if guid and npc ~= 259902 or not API.HostileBoss(unit) or API.ConfirmedDead(unit) then return end
        local id, finish, bar, name, length, active = API.Cast(unit, true)
        if not active or not bar or id and id ~= 1308207 or not id and name and name ~= ""
            or prior and (not prior.gaze or prior.bar ~= bar or prior.guid ~= guid)
            or length and math.abs(length - 20) > .35
            or finish and (finish <= now or math.abs(finish - (slot.chaseFinish or slot.chaseAt + 20)) > .35) then return end
        gazeTarget(pull, unit, now, bar, prior and prior.token, guid, finish, true)
    end

    -- Keep behavior on a single unit for this pull. Only two distinct
    -- boss slots or two different plates can establish the opposite spider.
    local function spiderCast(pull, r, currentBar)
        local d, unit, now, id = pull.deep, r.unit, r.at, r.id
        local npc = r.npc
        local group = observedUnits[unit]
        local s = d.spiders[unit]
        local pending = d.waitPair
        if pending and (pending.unit == unit or now - pending.done >= 9) then
            d.waitPair, pending = nil, nil
        end
        if not s or s.guid ~= r.guid then
            if s then Timeline:ChaseLost(pull, s) end
            s = { guid = r.guid, unit = unit }
            d.spiders[unit] = s
        end
        r.spider = s
        if npc == 271308 or id == 1292327 or id == 1292328 then
            if s.small then Timeline:ChaseLost(pull, s) end
            s.cocoonAt = nil
            s.large, s.small, s.gazeAt, s.ended = true, nil, nil, nil
            if id == 1292327 and not r.channel then r.clock = 1292327 end
        elseif npc == 259902 or id == 1308207 or id == 1308194 then
            s.large, s.small, s.pierceAt = nil, true, nil
        end
        gazeLead(pull.gazeLabel, r, currentBar)
        if r.channel then
            if d[259902] or s.large or id and id ~= 1308207 or not id and currentBar ~= r.bar then return end
            local actor = not id and s.small and r.bar and currentBar == r.bar
                and (not r.length or math.abs(r.length - 20) <= .35) and not API.ConfirmedDead(unit) and s or nil
            r.gaze, s.small, s.gazeAt, s.ended = true, true, now, nil
            if group == "inBoss" or group == "inPlate" then d.smallByGroup[group] = unit end
            if not id then clock(pull, 1308207, now, now, "gaze", nil, nil, actor) end
            if pending and group == "inPlate" and r.bar and r.bar == currentBar and not d[271308]
                and (not r.length or math.abs(r.length - 20) <= .35) then
                d.waitPair = nil
                local prior = pending.spider
                if d.spiders[pending.unit] == prior and not prior.small and sameChaser(d, s)
                    and API.HostileBoss(pending.unit) and not API.ConfirmedDead(pending.unit) then
                    local oldNPC, oldGUID = API.NPC(pending.unit)
                    if not oldNPC and not oldGUID and Timeline:PairPierce(pull, pending, now) then
                        proof(pull, 1292327, 18, 7, pending.done - pending.at)
                    end
                end
            end
            gazeTarget(pull, unit, now, r.bar, r.token, r.guid, r.ends)
            return
        end
        if s.small then
            local chasing = s.gazeAt and now - s.gazeAt <= 20.5 or s.ended and now - s.ended < 3
            local stoppedEarly = s.ended and s.endedEarly
            local direct = s.gazeAt and now > s.gazeAt or s.ended and s.direct and now - s.ended <= .5
            s.gazeAt, s.ended, s.direct, s.endedEarly = nil, nil, nil, nil
            if d[259902] then return end
            -- 救人受职责和开关限制。只开时间轴时沿用同一次复查，不能发候选、点名或救人提醒。
            if not Context:Observes(pull.items.cocoon) then
                if id or not direct or not r.bar or currentBar ~= r.bar or pull.recovered or pull.dead
                    or not pull.display[pull.items.timeline] or r.length and math.abs(r.length - 4) > .17 then return end
                r.cocoonClockOnly = true
            end
            if id == 1308194 then
                if not (pull.namedItem == pull.items.cocoon and pull.namedUntil > now) then
                    suggest(pull, r, pull.items.cocoon, now, r.ends and r.ends - now or 4)
                end
            elseif not id and chasing and (not r.length or math.abs(r.length - 4) <= .35) then
                r.ends, r.candidate = r.ends or now + 4, 1308194
                r.directCocoon = direct and currentBar == r.bar and (not r.length or math.abs(r.length - 4) <= .17)
                schedule(pull, r)
                if Context.capture and Context.Witness and stoppedEarly then
                    Context:Witness("chaseBreak", 1308194, r.directCocoon and 1 or 2)
                end
            end
            return
        end
        if id or d[271308] or currentBar ~= r.bar then return end
        local other = d.smallByGroup[group]
        local paired = not d[259902] and other and other ~= unit and d.spiders[other] and d.spiders[other].small
        if r.length and math.abs(r.length - 2) > .17 then return end
        if not (s.large or paired or r.length) then
            r.waitPair = not d[259902] and group == "inPlate" and not pull.recovered and r.bar ~= nil
            if d.collect and not r.channel then proof(pull, 1292327, 18, 2) end
            return
        end
        if paired and not s.pierceAt then r.paired = d.spiders[other] end
        r.clock = 1292327
        local chase = r.paired and d.open[other]
        r.opposite = chase and chase.gaze and chase.spider == r.paired and now - chase.at <= 20.5
            and (not chase.ends or chase.ends > now) and sameChaser(d, r.paired)
        if (s.large and (s.pierceAt or npc == 271308) or r.opposite) and not API.ConfirmedDead(unit) then
            Timeline:SpiderBlock(pull, r)
        end
        if r.ends and r.length then
            castHint(pull, r, 3489, true, now)
        elseif (s.large or paired) and Timeline.DeepDue and Timeline:DeepDue(pull, 1292327, r.ends or now + 2) then
            -- A chase on the opposite unit narrows the actor. When there
            -- is no duration, also require a second sighting of this bar.
            checkLater(pull, r, pull.items.pierce, .35)
        end
    end

    function Deep.start(pull, unit, id, token, bar, currentBar, channel, now, finish, length, name, npc, guid, retry, snapshot, replacedAt)
        local d, boss = pull.deep, pull.boss.boss
        local existing = d.open[unit]
        if existing and existing.stoppedAt then
            if retry then return end
            existing, d.open[unit] = nil, nil
        end
        if d.pendingVoice and not channel and (not id or id == d.pendingVoice.id)
            and d.voiceAt - now <= 1 and (npc == pull.boss.npc or not npc and API.HostileBoss(unit))
            and (id or length and math.abs(length - d.pendingVoice.duration) <= .15) then
            -- 已经在读这一轮，取消尚未提交的预告，仍等真正的现场识别。
            YUI.Monitor:CancelTask(pull, "raid.opening")
            d.pendingVoice = nil
        end
        if d.checkOpening and length and (npc == pull.boss.npc or not npc and API.HostileBoss(unit)) then
            local t = now - pull.clockOrigin
            if t >= 5 and t <= 6.5 and math.abs(length - 1.9) > .15 then
                d.contradicted = true
            end
        end
        if boss == 3491 and not channel and (not id or id == 1302623) and bar and bar == currentBar
            and Deep.snowAlias(pull, unit, guid, token, bar, id, false) then
            if pull.checkUnit == unit and pull.checkBar == bar then ClearCheck(pull) end
            return
        end
        if boss == 3488 then
            if retry or not bar or currentBar ~= bar or id and id ~= 1295719 and id ~= 1295903 or not id and name and name ~= ""
                or guid and not npc or not deepsActor(pull, unit, npc) or API.ConfirmedDead(unit) then
                if existing and (not retry or id or currentBar and currentBar ~= existing.bar) then retire(pull, existing) end
                return
            end
            if existing and existing.bar == bar and existing.guid == guid and existing.channel == channel then return end
            if existing then retire(pull, existing) end
            local row = { unit=unit, bar=bar, token=token, id=id, npc=npc, guid=guid, at=now, ends=finish,
                length=length, channel=channel }
            row.changed = replacedAt ~= nil or existing and existing.bar ~= bar
            -- 首刀可能在开读后换条号。只接续开场窗口内同一单位的一次重开，仍须新条成功。
            if existing and not id and not channel and not existing.channel and not existing.id and not existing.opened and not existing.windup
                and existing.guid == guid and existing.npc == npc and now - existing.at <= .45
                and pull.clockOrigin and math.abs(existing.at - pull.clockOrigin - 10.85) <= .35 then
                row.opened = existing.at
            end
            d.open[unit] = row
            if not id then umbrinothCast(pull, row, existing, now) end
            return
        end
        -- 同条雪球已按本人目标提醒。只补公开身份，保留原到期点和画面，目标仍由本次事件核对。
        if id == 1302770 and not channel and existing and existing.calledUntil
            and Deep.sameCall(existing, unit, guid, token, bar, finish, now) then
            existing.id, existing.token = id, token or existing.token
            return
        end
        if existing and existing.bar == bar and existing.guid == guid and (not id or existing.id == id)
            and not (not bar and (id == 1293180 or id == 1298428) and existing.ends and existing.ends <= now)
            and not (existing.sustained and not bar and now - existing.at >= existing.followItem.duration) then
            if existing.clock == "well" and not existing.id and (channel or currentBar and currentBar ~= bar
                or name and name ~= "" or length and not existing.length or finish and not existing.ends) then
                existing.wellConflict = true
            end
            -- Reuse the normal delayed cast read for a late spell target.
            if retry and existing.targetPending and not id and bar == currentBar and not pull.dead
                and existing.npc == npc and (not name or name == "") then
                castHint(pull, existing, boss, false, now, snapshot)
            end
            return
        end
        if existing then retire(pull, existing) end
        if id and not d.allowed[id] or pull.dead then return end
        local guard
        if boss == 1084 and id == 1298428 and (channel or d.flying == false) then return end
        if boss == 1084 and not channel and (not id or id == 1298428 or id == 1298437) then
            guard = Deep.guardKind(pull, unit, npc, id == 1298428)
        end
        if guard and API.ConfirmedDead(unit) then return end
        if guard and not bar then proof(pull, 1298428, 16, 1) end
        local spiders = d.spiders
        if spiders and (npc and npc ~= 259902 and npc ~= 271308 or guid and not npc) then return end
        local main
        if not spiders then
            if pull.boss.map == 3052 then
                main = not (guid and not npc) and deepsActor(pull, unit, npc)
            else
                main = not (boss == 1084 and guid and not npc) and actor(pull, unit, npc)
            end
        end
        if not (main or guard or spiders or bossUnits[unit] or id == 1298428) then return end
        edge(pull, unit, id, id and (channel and 2 or 1) or (channel and 8 or 6), length)
        if Context.capture and Context.Witness and npc and id and (main or guard == 2 or spiders) then
            local list = pull.casts[id]
            local item = list and list[1]
            if item then Context:Witness("npc", item.id) end
        end
        if guard and not retry and unit ~= "targettarget" then Deep.guard(pull, unit, npc, guid, guard, true) end
        -- 即使最初的空中条缺编号、条号或复查失败，也不能把随后一发当成首发。
        if boss == 1084 and main and not guard and not retry and not channel and not d.flying
            and d.groundAt and not d.ballAt and now - d.groundAt >= 30 and (not id or id == 18392) then
            d.ballAt = now
        end
        if boss == 1084 and main and id and not channel and not API.ConfirmedDead(unit) then
            if id == 18392 and not retry and bar and currentBar == bar and API.Hostile(unit)
                and (not finish or math.abs(finish-now-3) <= .15) and (not length or math.abs(length-3) <= .15) then
                firstBall(pull, unit, guid, now, now)
            end
            dragonCast(pull, id, now)
        end
        if spiders then
            if channel and id == 1308207 and not bar and not d[259902] then gazeTarget(pull, unit, now, nil, token, guid, finish) end
            if unit == "softenemy" or unit == "targettarget" then return end
            if not npc and not id and (not bar or currentBar ~= bar or not API.HostileBoss(unit)) then
                if d.collect and not retry and (not bar or currentBar ~= bar) and API.HostileBoss(unit) then
                    proof(pull, channel and 1308207 or 1292327, 18, 1)
                end
                return
            end
        end
        local sonyaLead
        if d.orbReads and not retry and main and not channel and not pull.dead and not pull.recovered
            and (id == 1295752 or not id and (not name or name == "" or pull.castNames[name] == 1295752))
            and (not bar or not currentBar or currentBar == bar) and (not length or math.abs(length - 3.5) <= .17)
            and (not finish or math.abs(finish - now - 3.5) <= .2) and not API.ConfirmedDead(unit) then
            d.orbReads[unit] = {at=now, bar=bar, token=token, guid=guid, npc=npc, known=id == 1295752}
        end
        if d.sonya and not retry then
            if main and not channel and bar and bar == currentBar and (id or not name or name == "")
                and not API.ConfirmedDead(unit) then
                sonyaLead = Deep.sonyaStart(pull, unit, id, bar, token, now, finish, length, npc, guid)
            else
                d.sonya[unit] = nil
            end
        end
        if (d.sustained or boss == 3490) and not id then
            -- 无条号、无技能 ID 的开读。只允许敌对首领的普通读条，
            -- 用一次延迟复查排除瞬发、转引导与短暂切目标。候选只画静音估计。
            local item, verifyOnly = d.sustained
            if boss == 3490 then
                if not pull.clockOrigin or pull.recovered or not main or channel or retry then return end
                -- 后续轮只接受新证据。雕像也读三秒，不能凭时长给出技能名。
                local hit = now + 3 - pull.clockOrigin
                if hit < 35 then return end
                if hit > 80 or d.sonyaUntil and now + 3 > d.sonyaUntil then
                    local timer = deepsTimer(pull, 1305053)
                    -- 新的笼罩已成功才恢复匿名弹幕候选。雕像、旧组余波只复查身份。
                    if not (timer and timer.sonyaAt and nearSlot(timer, now + 3, 1.15)) then
                        if not bar or not timer then return end
                        verifyOnly = true
                    end
                end
                item = pull.items.barrage
            end
            if boss == 3487 and not length and not finish and not bar
                and (not pull.clockOrigin or now - pull.clockOrigin >= 120) then return end
            if not main or retry or channel or not (pull.display[item] or bar and wantsFollow(pull, item)) or name and name ~= ""
                or bar ~= currentBar or length and math.abs(length - item.duration) > .17
                or finish and math.abs(finish - now - item.duration) > .2
                or API.ConfirmedDead(unit) then return end
            local active, pending, key = d.hints[item], d.pending[followKey], followKey
            if boss == 3485 then
                -- 两个首领各至多一次复查。目标、焦点和姓名板的同源事件共用一次。
                local second = d.pending[passionKey]
                if pending and second or pending and not Deep.distinctNova(pending, unit, npc, guid)
                    or second and not Deep.distinctNova(second, unit, npc, guid)
                    or active and active.expires > now and not Deep.distinctNova(active, unit, npc, guid) then return end
                if pending then key = passionKey end
            elseif active and active.expires > now or pending then return end
            local row = {unit=unit, bar=bar, token=token, npc=npc, guid=guid, at=now,
                ends=finish, length=length, sustained=true, verifyOnly=verifyOnly, sonyaLead=sonyaLead}
            checkLater(pull, row, item, boss == 3487 and .25 or .70, key)
            if row.key then d.open[unit] = row end
            return
        end
        local snow = id == 1302770 and not channel and d.calls and d.calls[pull.items.snowball]
        if snow then
            if not Deep.sameCall(snow, unit, guid, token, bar, finish, now) then snow = nil
            elseif not bar and snow.unit == unit then bar = snow.bar end
        end
        if not bar and id ~= 1293180 and id ~= 1298428
            or not id and (retry or currentBar and currentBar ~= bar or name and name ~= "") then return end
        if pull.boss.map == 3052 and not id and API.ConfirmedDead(unit) then return end
        if not id and not (guard or main or spiders) then return end
        if boss == 1084 and not id and main and not guard then
            if channel or currentBar ~= bar or pull.recovered or not pull.clockOrigin
                or d.pending["raid.dragon"] or d.probedAt and now - d.probedAt < 1 and not replacedAt
                or d.breathAt and now - d.breathAt < 6 then return end
            return dragonProbe(pull, {unit=unit, bar=bar, token=token, npc=npc, guid=guid, at=now,
                ends=finish, length=length, roarRestart=replacedAt})
        end
        local r = { unit=unit, bar=bar, token=token, id=id, npc=npc, guid=guid, at=now, ends=finish,
            length=length, channel=channel }
        if snow then
            -- 编号迟到不改变雪球起点，也不重置已发生的转目标。
            r.at, r.ends, r.priorCall = snow.at, snow.calledUntil, snow
            r.turned, r.snowAway = snow.turned, snow.snowAway
        end
        if replacedAt and main and not id and now >= replacedAt and now - replacedAt <= 3.5 then
            if boss == 3483 and not (finish and length and math.abs(finish - now - length) <= .12) then
                r.wellRestart = true
            end
            if d.collect and Context.capture and observedUnits[unit] == "inPlate" and bar == currentBar then
                edge(pull, unit, nil, 10, now - replacedAt)
                if snapshot then Deep.retainInput(snapshot, true) end
            end
        end
        r.guard = guard
        d.open[unit] = r
        if main and boss == 3490 and id == 1292989 and not channel then
            r.veilCast = true
            return r
        end
        if spiders then return spiderCast(pull, r, currentBar) end
        if main and boss == 3483 and not channel and (not id or id == 1293569 or id == 1311134) then r.clock = "well" end
        if main and boss == 3484 and not channel then
            r.changed = retry or replacedAt ~= nil or not bar or bar ~= currentBar
            if id == 1305867 or id == 1322304 then r.clock = "crystal" end
        end
        if channel or id or retry or r.wellRestart then return end
        if main and bar and bar == currentBar and not replacedAt then
            if boss == 3486 then r.lateClock = 1302131
            elseif boss == 3483 then r.lateClock = 1293569
            elseif boss == 3491 then r.lateClock = 1302623 end
        end
        if main and bar == currentBar and (pull.boss.map == 3052 or finish and length) then
            castHint(pull, r, boss, false, now, snapshot)
        end
        if main and boss == 3486 and pull.clockOrigin and not channel then
            if now - pull.clockOrigin <= 7 then
                r.clock = 1302131
            elseif bar and bar == currentBar and not retry and not pull.recovered and not replacedAt then
                r.clock, r.chainBar = 1302131, true
            end
        elseif main and boss == 3484 then
            r.clock, r.crystalBar = "crystal", bar and currentBar == bar
        elseif guard and d.flying ~= false and (not length or math.abs(length - 5) <= .35) then
            if not pull.items.nova or not Context:Observes(pull.items.nova) then return end
            r.ends, r.candidate, r.estimatedEnd = finish or now + 5, 1298428, not finish
            if Context.capture and Context.Witness and guard == 2 then
                if npc then Context:Witness("npc", 1298428) else Context:Witness("unitName", 1298428) end
            end
            if guard == 2 and length and finish and bar == currentBar and math.abs(finish - now - length) < .35 then
                r.strong = true
                local range = API.GuardRange(unit)
                proof(pull, 1298428, 17, 4, length)
                proof(pull, 1298428, 11, range)
                if range ~= 2 then return guardCue(pull, r, finish - now, now, range) end
            else
                proof(pull, 1298428, 17, 1)
            end
            schedule(pull, r)
        end
    end

    function Deep.remember(pull, guid)
        local index = (pull.addSlot or 0) % 64 + 1
        local expired = pull.addOrder[index]
        if expired then pull.seenAdds[expired] = nil end
        pull.addSlot, pull.addOrder[index], pull.seenAdds[guid] = index, guid, true
    end

    function Deep.guard(pull, unit, npc, guid, kind, casting)
        local item, d = pull.add, pull.deep
        if not item or d.flying == false or guid and pull.seenAdds[guid] then return end
        if not API.Hostile(unit) or API.ConfirmedDead(unit) then return end
        kind = kind or Deep.guardKind(pull, unit, npc)
        if not kind then return end
        local now = API.Now()
        if kind == 1 then
            -- A lone level-61 plate is not a spawn. A cast or a second
            -- distinct new plate supports a quiet sighting before first breath.
            -- 弱证据无法区分刷新和同批重见。整段空中只标一次，明确新身份仍走独立接怪规则。
            if d.weakGuardAt or (pull.addSlot or 0) > 0 or pull.signals.guard then return end
            if not casting then
                if observedUnits[unit] ~= "inPlate" then return end
                if not d.flying and not d.breathSeen and not (d.plateAt and d.plateUnit ~= unit and now - d.plateAt < 5) then
                    d.plateAt, d.plateUnit = now, unit
                    return
                end
            end
            d.weakGuardAt = now
            proof(pull, 267197, 17, casting and 5 or 6)
        else
            if guid then Deep.remember(pull, guid) end
            proof(pull, 267197, 6, npc)
            if Context.capture and Context.Witness then
                if npc then Context:Witness("npc", 267197) else Context:Witness("unitName", 267197) end
            end
        end
        suggest(pull, {}, item, now, 2)
    end

    -- 名单刷新可能晚于光环或受伤。只在确认换人时释放原成员的光环和滑动去重。
    function Deep.resetRescuePeer(pull, obs, unit, current)
        local previous = obs.actors[unit]
        if not current or not previous or current == previous then return end
        obs.actors[unit], obs.seen[unit] = nil, nil
        if obs.nextStudy then obs.nextStudy[unit] = nil end
        local deep = pull.deep
        if deep and deep.water then deep.water[unit] = nil end
        if deep and deep.lastPeer then deep.lastPeer[unit] = nil end
        return true
    end

    -- 小队别名没有独立的去重窗口。仅在长者战斗、纯冰霜受击时核实对应的十人团位置。
    local waterUnits = { moduleId=HUD.PRODUCT_ID, traceName="YHUD.Raid",
        units={"raid1","raid2","raid3","raid4","raid5","raid6","raid7","raid8","raid9","raid10",
            "party1","party2","party3","party4"} }
    local function waterMember(alias)
        local member
        for i=1,10 do
            local unit = waterUnits.units[i]
            if API.SameUnit(alias, unit) then
                if member then return end
                member = unit
            end
        end
        return member
    end

    -- 尼苏斯和长者的现场提醒只补公开的新增光环。完整刷新、过期、玩家来源和异怪均不作证。
    function Deep.summitAdded(update, id, npc)
        update = Deep.readable(update)
        local added = update and API.Public(update.isFullUpdate) == false and Deep.readable(update.addedAuras)
        if not added then return end
        for i = 1, #added do
            local aura = Deep.readable(added[i])
            if aura and API.Number(aura.spellId) == id then
                if API.Public(aura.isFromPlayerOrPlayerPet) == true then return end
                if id == 1271000 and (API.Public(aura.isHelpful) == true or API.Public(aura.isHarmful) == false) then return end
                local source = API.Public(aura.sourceUnit)
                if source then
                    if source == "player" or peers[source] then return end
                    local actual, guid = API.NPC(source)
                    if guid and actual ~= npc then return end
                end
                local expiry, span = API.Number(aura.expirationTime), API.Number(aura.duration)
                if expiry and expiry > 0 then
                    local now = API.Now()
                    if expiry <= now or span and span > 0 and math.abs(expiry - span - now) >= .5 then return end
                end
                return aura
            end
        end
    end

    -- 查询不可读时，只接受公开的新获怒涛碾压。不要从水泡姓名板、施法或受限字段猜测被困者。
    function Deep.waterAdded(update)
        update = Deep.readable(update)
        local added = update and API.Public(update.isFullUpdate) == false and Deep.readable(update.addedAuras)
        if not added then return end
        for i=1,#added do
            local aura = Deep.readable(added[i])
            if aura and API.Number(aura.spellId) == 1301177 and API.Public(aura.isHarmful) ~= false
                and API.Public(aura.isHelpful) ~= true and API.Public(aura.isFromPlayerOrPlayerPet) ~= true then
                local source = API.Public(aura.sourceUnit)
                if source then
                    local npc, guid = API.NPC(source)
                    if source == "player" or peers[source] or guid and npc ~= 267488 then return end
                end
                local expiry, span = API.Number(aura.expirationTime), API.Number(aura.duration)
                if expiry and expiry > 0 then
                    local now = API.Now()
                    if expiry <= now or span and span > 0 and math.abs(expiry - span - now) >= .5 then return end
                end
                return aura
            end
        end
    end

    function Deep.rescue(pull, unit, frost, actor, partyHit)
        local d, item, now = pull.deep, pull.items.rescue, API.Now()
        local obs = pull.rescueObserver
        if frost and obs and API.PeerIdentity then
            local current = API.PeerIdentity(unit)
            if actor and current and current ~= actor then return end
            actor = current or actor
            if actor and actor == API.PeerIdentity("player") then return end
            Deep.resetRescuePeer(pull, obs, unit, actor)
            if actor then obs.actors[unit] = actor end
        end
        if frost and not d.frostSeen then
            d.frostSeen = true
            proof(pull, 1301177, 7, 16)
        end
        local prior = d.water[unit]
        -- 同一队员换团位时，原槽可能先清空。十人本只保留最近十位公开身份，匿名时仍按原槽合并。
        if actor then
            local recent = d.waterPeers
            local at = recent[actor]
            if not at then
                local slot = (d.waterSlot or 0) % 10 + 1
                if recent[slot] then recent[recent[slot]] = nil end
                recent[slot], d.waterSlot = actor, slot
            elseif not prior or at > prior then
                prior = at
            end
            recent[actor] = now
        end
        -- 每 1.5 秒一跳，实测吸收后相邻伤害最多隔约 4.5 秒。与光环共用本次受困。
        d.water[unit] = now
        if prior and now - prior < 7 then
            if Context.capture and Context.Decision then Context:Decision(item, "repeatCue", now) end
            return
        end
        if Context:Observes(item) then
            -- 只记录实际采用过的受击来源。沿用队友步骤，每场每种来源最多一条，不保存队员身份。
            if frost and Context.capture and Context.Witness then Context:Witness("peer", item.id, partyHit and 3 or 4) end
            if Context.capture and Context.Decision then Context:Decision(item, frost and "waterFrost" or "waterAura", now) end
            Signal(pull, item, "derived", item.duration, now, false, frost and 2 or 1)
        end
    end
    local function waterHit(pull, _, unit, action, flags, amount, school)
        if Context.pull ~= pull or pull.dead then return end
        local d = pull.deep
        if d.collect and not d.combatSeen then
            d.combatSeen = true
            proof(pull, 1301177, 12, API.Number(school) and 1 or 0)
        end
        if API.Number(school) ~= 16 or API.Public(action) ~= "WOUND" then return end
        unit = API.Public(unit)
        if not unit or not API.IsPeer(unit) or API.ConfirmedDead(unit) then return end
        local actor, partyHit = nil, not peers[unit]
        if partyHit then
            -- 只会收到上述四个小队别名。不要缓存换人前的槽位，也不接收未能认领的受击。
            local member = waterMember(unit)
            if not member or not API.IsPeer(member) or API.ConfirmedDead(member) then return end
            actor, unit = API.PeerIdentity(unit), member
        end
        Deep.rescue(pull, unit, true, actor, partyHit)
    end

    local totemNPC = { [267484]=true, [267487]=true, [267488]=true, [267489]=true }
    local function wave(pull, now)
        local d = pull.deep
        local item = pull.items.totems
        if not item or not d.cluster or now - d.cluster > 2.5 then return end
        local paired = d.shoutPair and math.abs(d.shoutPair - d.cluster) <= 2.5
        if pull.signals.totems and now - pull.signals.totems < item.dedupe then return end
        if not paired and not d.namedPair then
            -- A single yell is weaker than the normal pair. Require two
            -- distinct near-simultaneous plates and a corroborated slot.
            local timer = deepsTimer(pull, 1298801)
            local state = Timeline.pull == pull and Timeline.deep
            if d.shout and math.abs(d.shout - d.cluster) <= 1 and d.cluster - d.batch <= .4
                and timer and (timer.native or timer.lastObservation or state and state.opener)
                and nearSlot(timer, d.cluster, 1.5) then
                suggest(pull, {}, item, now, item.duration)
            end
            return
        end
        -- 两种明确图腾同时出现足以确认补召，只有窗内证据可以移动下一轮。
        local timed = clock(pull, 1298801, d.cluster, now, "wave")
        if timed or d.namedPair or paired and d.identified then
            local evidence = not paired and (timed and 3 or 8) or d.identified and 4 or 5
            if Context.capture and Context.Witness and paired and not d.namedPair then Context:Witness("pairedYell", item.id, 2) end
            d.shoutPair, d.cluster, d.namedPair = nil, nil, nil
            Signal(pull, item, "cast", item.duration, now, false, evidence)
        end
    end

    local function independentWave(pull, now, source)
        local d, item = pull.deep, pull.items.totems
        local last = pull.signals.totems
        if not item or last and now - last < (source == 6 and 35 or 4.6) then return end
        d.shoutPair, d.shout, d.cluster, d.namedPair, d.idleUnit = nil, nil, nil, nil, nil
        clock(pull, 1298801, now, now, source == 7 and "batch" or "wave")
        Signal(pull, item, "cast", item.duration, now, false, source)
        if Context.capture and Context.Witness and source == 6 then Context:Witness("pairedYell", item.id) end
    end

    local function shout(pull)
        if pull ~= Context.pull or pull.dead then return end
        -- 无来源的时间戳。借用不查询身份的槽位，不读取喊话或发送人。
        if Context.capture then Deep.change("CHAT_MSG_MONSTER_YELL", "player") end
        local d, now = pull.deep, API.Now()
        proof(pull, 1298801, 8, nil, d.shout and now - d.shout)
        local gap = d.shout and now - d.shout
        if gap and gap >= .3 and gap <= 1.8 then
            d.shoutPair, d.shout = now, nil
            wave(pull, now)
            -- 开场台词和紧邻上轮的喊话不能单独报。保留较宽的组合窗口处理补召。
            if gap >= .4 and gap <= 1.5 and now - d.listenFrom >= 10 then
                independentWave(pull, now, 6)
            end
        else
            d.shout = now
            if d.cluster then wave(pull, now) end
        end
    end

    -- The three adds and the summon success can arrive in either order.
    -- After a reload, existing plates cannot establish a fresh summon.
    function Deep.tears(pull, now, fromPlate)
        local item, last = pull.items.tears, pull.signals.tears
        if not item or fromPlate and pull.recovered and not last then return end
        -- A late first sighting can belong to the same summon. Reserve the
        -- last 10 s of the 40 s cycle for fresh plates. A real success wins sooner.
        if fromPlate and last and now - last < 30 then return end
        if last and now - last < (item.dedupe or 8) then return end
        Timeline:Observe(1293400, now, "success")
        Signal(pull, item, "cast", item.duration, now)
        if Context.capture and Context.Witness then
            Context:Witness("tearWave", item.id, fromPlate and 2 or 1)
            if fromPlate then Context:Witness("npc", item.id) end
        end
    end

    local function wellPlate(unit)
        if not unit or API.Level(unit) ~= 62 or not API.Hostile(unit) or API.ConfirmedDead(unit) then return false end
        local npc, guid = API.NPC(unit)
        return not npc and not guid
    end

    local function wellDeath(pull)
        local d = pull.deep
        d.floodSample, d.floodActor = nil, nil
        for _, row in pairs(d.open) do
            if row.clock == "well" and not row.id then retire(pull, row) end
        end
        d.batch, d.firstPlate, d.secondPlate, d.cluster = nil, nil, nil, nil
    end

    -- Never promote a level or even a cluster of plates to a summon
    -- success. The exact event can still notify the tank and reset the clock.
    local function tearPlate(pull, unit, now)
        local d, last = pull.deep, pull.signals.tears
        if pull.recovered and not last or last and now - last < 30 or API.Level(unit) ~= 62 then return end
        if not d.batch or now - d.batch > 1 then
            d.batch, d.firstPlate, d.secondPlate, d.cluster = now, unit, nil, nil
        elseif d.cluster or d.firstPlate == unit or d.secondPlate == unit then
            return
        elseif not d.secondPlate then
            d.secondPlate = unit
        else
            d.cluster = now
        end
        proof(pull, 1293400, 6, nil, now - d.batch)
        if not d.cluster then return end
        local timer = deepsTimer(pull, 1293400)
        if wellCueSlot(d, timer, now, 3) then suggest(pull, {}, pull.items.tears, now, 2) end
        -- 仅第三块不同的活敌板到齐才回查前两块。用首块的时刻，不能用晚到的第三块拖后整轮。
        local slot, plan = wellSlot(pull, 1293400, d.batch, 3)
        if slot and wellPlate(d.firstPlate) and wellPlate(d.secondPlate) then
            local original = plan == d.wellTearsDue and d.wellTearsPlan or plan
            Timeline:HintNext(pull, 1293400, d.batch, now)
            if slot.projection and slot.due then d.wellTearsPlan, d.wellTearsDue = original, slot.due end
        end
    end

    local function plate(pull, event, raw)
        if Context.capture then Deep.change(event,API.Public(raw)) end
        local unit = API.Public(raw)
        if pull ~= Context.pull or pull.dead or observedUnits[unit] ~= "inPlate" or not API.Hostile(unit) then return end
        local npc, guid = API.NPC(unit)
        local d = pull.deep
        local elder = d.plates == 1298801
        if elder then Deep.resumeLabel(pull, unit, npc, guid, true) end
        if npc == pull.boss.npc or guid and d.seen[guid] or API.ConfirmedDead(unit) then return end
        if not npc and guid then return end
        if not npc and not elder then return tearPlate(pull, unit, API.Now()) end
        if not elder and npc ~= 264891 then
            -- Keep unrelated sightings diagnostic-only, outside the tear GUID ring.
            if d.collect then proof(pull, d.plates, 6, npc, d.batch and API.Now() - d.batch) end
            return
        end
        if guid then
            local slot = (d.next or 0) % 48 + 1
            local old = d.order[slot]
            if old then d.seen[old] = nil end
            d.seen[guid], d.next, d.order[slot] = true, slot, guid
        end
        local now = API.Now()
        if not guid and d.batch and now - d.batch <= 1.6
            and (unit == d.firstPlate or unit == d.secondPlate or not elder and d.cluster) then return end
        proof(pull, d.plates, 6, npc, d.batch and now - d.batch)
        if not elder then
            if not d.batch or now - d.batch > 1.6 then d.batch = now end
            Deep.tears(pull, now, true)
            return
        end
        if npc and not totemNPC[npc] then return end
        -- 进战状态不公开时仍可走喊话或实名分支。首领、已进战的召唤物不进独立计数。
        if (not pull.signals.totems or now - pull.signals.totems >= 4.6) and API.IdleAdd(unit) then
            if d.idleUnit and d.idleUnit ~= unit and now - d.idleAt <= .3 then
                independentWave(pull, now, 7)
                return
            end
            d.idleUnit, d.idleAt = unit, now
        end
        -- 实名配对独立于双喊使用的前两块姓名板。匿名单位既不能占位，也不能延长 0.4 秒窗口。
        d.namedPair = npc and d.identifiedTotem and d.identifiedTotem ~= npc
            and d.totemUnit ~= unit and now - d.totemAt <= .4
        if d.namedPair then
            d.batch, d.firstPlate, d.secondPlate = d.totemAt, d.totemUnit, unit
            d.identifiedTotem, d.identified, d.cluster = nil, npc, now
            wave(pull, now)
            return
        end
        if npc then d.identifiedTotem, d.totemUnit, d.totemAt = npc, unit, now end
        if not d.batch or now - d.batch > 1.6 then
            d.batch, d.firstPlate, d.identified = now, unit, npc
            d.namedPair, d.cluster, d.secondPlate = nil, nil, nil
        elseif unit ~= d.firstPlate and not d.cluster then
            d.identified, d.cluster, d.secondPlate = d.identified or npc, now, unit
            wave(pull, now)
        end
    end

    -- A public throw with no readable target may request a single quiet
    -- dodge cue. Do not consume the personal trigger or its voice throttle.
    function Deep.snowHint(pull, now, left)
        local d, item = pull.deep, pull.items.snowball
        if not item or not pull.display[item] or pull.dead or left <= .2
            or d.snowHintAt and now - d.snowHintAt < 3
            or d.turnAt and now - d.turnAt < 3
            or pull.signals.snowball and now - pull.signals.snowball < 3 then return end
        d.snowHintAt = now
        Context:Emit(item, "snowHint", left, true)
        return true
    end

    function Deep.snowAway(pull, r, item)
        if r.snowAway then return end
        local d = pull.deep
        r.snowAway = true
        if d.hints[item] then withdraw(pull, d.hints[item])
        elseif pull.signals.snowball and pull.signals.snowball >= r.at
            or d.snowHintAt and d.snowHintAt >= r.at then Context:Hide(item) end
    end

    -- Only a target change during the same live cast may drive the native
    -- visual. The selected unit alone never confirms a victim or plays audio.
    local function snowTurn(pull, _, raw)
        if Context.pull ~= pull or pull.dead then return end
        local unit, d = API.Public(raw), pull.deep
        local r = unit and d.open[unit]
        if not r or r.channel or r.id and r.id ~= 1302770 then return Deep.iconTurn(pull, nil, raw) end
        local record = pull.latest[1302770]
        if record and record.done and r.guid == record.actor and SameIconCast(r.bar, r.token, record.bars[unit], record.token) then
            return retire(pull, r)
        end
        local now, item = API.Now(), pull.items.snowball
        local elapsed = now - r.at
        if not item or elapsed < .05 or elapsed > 1.25 or not Context:Observes(item)
            or d.turnAt and now - d.turnAt < 3 and not r.turned then return Deep.iconTurn(pull, nil, raw) end
        local view = HUD.RaidView
        local icon = view and view.targetIcon
        -- 其他敌对槽没有首领身份证据时仍可核对已确认的原条，只更新画面。
        if not r.guid and unit ~= "boss1" and unit ~= "target" and unit ~= "focus"
            and observedUnits[unit] ~= "inPlate" then return Deep.iconTurn(pull, nil, raw) end
        if icon and icon.unit ~= unit then icon = nil end
        if (icon or pull.namedUnit == unit and pull.namedUntil > now) and Deep.deferTurn(pull, icon, now, snowTurn) then return end
        if not r.id and (r.length and math.abs(r.length - 1.5) > .12
            or not r.length and not snowWindow(pull, r.at)) then return end
        local npc, guid = API.NPC(unit)
        if r.guid ~= guid or not deepsActor(pull, unit, npc) or API.ConfirmedDead(unit) then
            if icon and icon.unit == unit then view:HideTargetIcon() end
            if pull.namedUnit == unit then Deep.clearTarget(pull) end
            return
        end
        local snapshot = Context.capture and Deep.change("UNIT_TARGET", unit)
        local id, finish, bar, name, length = API.Cast(unit, false, CaptureRead, snapshot)
        finish = finish or r.ends or r.at + 1.5
        if bar and bar ~= r.bar or id and id ~= item.id
            or name and name ~= "" and (not id or pull.castNames[name]) and pull.castNames[name] ~= item.id then
            if icon and icon.bar == r.bar then view:HideTargetIcon() end
            if pull.namedUnit == unit and pull.namedBar == r.bar then Deep.clearTarget(pull) end
            return
        end
        if not bar or finish - now <= .2 or math.abs(finish - r.at - 1.5) > .2
            or length and not (r.priorCall or r.id and r.calledUntil) and math.abs(length - 1.5) > .12
            or r.ends and math.abs(finish-r.ends) > .2 then return end
        local left = finish - now
        if icon and icon.unit == unit and icon.bar == bar then
            view:RefreshTargetIcon()
        end
        local mine, known, targetName = API.TargetsPlayer(unit)
        if Context.capture then Deep.targetResult(item, mine, known, now) end
        if snapshot and known then snapshot[7] = mine and 1 or 0 end
        if not known and not r.turned and pull.signals.snowball and pull.signals.snowball >= r.at then
            r.turned, d.turnAt, r.targetPending = true, now, nil
            sample(pull, item.id, "target", -1, 0, 1)
        end
        if r.turned and not known then
            -- 不能沿用上一次公开目标，也不能把这次受限结果当作本人语音依据。
            if pull.namedUnit == unit and pull.namedItem == item and view.RefreshCastTarget then
                Deep.refreshName(pull, item, unit, targetName, item.id, nil, now)
            elseif pull.signals.snowball and pull.signals.snowball >= r.at then
                Deep.snowAway(pull, r, item)
                Deep.target(pull, item, unit, bar, r.token, now, left, targetName, true, nil, nil, nil, guid, finish)
            elseif view and view.RefreshSnowballTarget and d.hints[item] == r then
                view:RefreshSnowballTarget(unit)
            end
            return
        end
        r.turned, d.turnAt, r.targetPending = true, now, nil
        sample(pull, item.id, "target", mine and 1 or known and 0 or -1, 0, 1)
        -- 等大模式下点名行就是本人的行动提示。仍点本人时保留原行和到期点。
        if pull.namedItem == item and pull.namedUntil > now and not r.snowAway and (mine or not known)
            and pull.signals.snowball and pull.signals.snowball >= r.at then return end
        if pull.namedItem == item then Deep.clearTarget(pull) end
        if known and not mine then
            Deep.snowAway(pull, r, item)
            return Deep.target(pull, item, unit, bar, r.token, now, left, targetName, true, nil, nil, nil, guid, finish)
        end
        local returning = r.snowAway and mine
        if mine then r.snowAway = nil end
        if pull.signals.snowball and now - pull.signals.snowball < 3 then
            if returning and pull.signals.snowball >= r.at and pull.display[item] then
                Context:Emit(item, "cast", left, true)
                r.hint, r.expires, d.hints[item] = item, finish, r
            end
            return
        end
        if mine and (r.id or id) then
            if Deep.disputedTarget(pull, unit, item.id, bar, r.token, guid, now) then
                if Context.capture and Context.Decision then Context:Decision(item, "targetDispute", now) end
                return
            end
            if Context.capture and Context.Witness then Context:Witness("mine", item.id) end
            Signal(pull, item, "cast", left, now)
        elseif mine then
            snowMine(pull, r, now, left, length or r.length, id, name)
        elseif not known and pull.display[item] and not (d.hints[item] and d.hints[item].expires > now) then
            if Deep.target(pull, item, unit, bar, r.token, now, left, targetName, true, nil, nil, nil, guid, finish) then return end
            local ok, painted = false, false
            if view and view.ShowSnowballTarget then
                ok, painted = pcall(view.ShowSnowballTarget, view, item, unit, left)
            end
            if ok and painted then
                r.hint, r.expires, d.hints[item] = item, finish, r
                if Context.capture then Context:Trace("candidate", item.id, left, Context.capture.indices[item]) end
            else
                d.turnAt = nil
                if r.id or id then Deep.snowHint(pull, now, left) end
            end
        end
    end

    local function recover(pull, event, raw)
        if Context.capture and event == "NAME_PLATE_UNIT_ADDED" then Deep.change(event,API.Public(raw)) end
        if pull ~= Context.pull or pull.dead then return end
        local d, now = pull.deep, API.Now()
        if event == "PLAYER_TARGET_CHANGED" then
            Deep.dropIcon("target")
            if pull.namedUnit == "target" then Deep.clearTarget(pull) end
            if pull.checkUnit == "target" then ClearCheck(pull) end
            if d.open.target then retire(pull, d.open.target) end
        end
        local unit = event == "PLAYER_TARGET_CHANGED" and "target"
            or event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" and "boss1" or API.Public(raw)
        if not observedUnits[unit] then return end
        local r = pull.latest[1302882]
        if r and r.squallStart and unit == r.squallUnit and r.squallActor then
            local _, actor = API.NPC(unit)
            if actor ~= r.squallActor then
                r.squallStart = nil
                Deep.cancelSquall(pull)
            end
        end
        if r and r.channel and now - r.at < 12 then return end
        if d.nextProbe and now < d.nextProbe then return end
        local npc, guid = API.NPC(unit)
        if npc and npc ~= pull.boss.npc or not API.HostileBoss(unit) then return end
        d.nextProbe = now + .2
        local id, finish, bar, name, length = API.Cast(unit, true)
        local item = pull.items.squall
        if not item or not bar or not finish or finish <= now or finish - now >= item.duration - .1
            or id and id ~= item.id or name and name ~= "" and name ~= pull.riskName then return end
        if not id and not (name and name == pull.riskName) and (not length or math.abs(length - item.duration) > .3) then return end
        -- A late observation never invents a new start or plays the opener.
        r = { id=item.id, at=now, bar=bar, bars={[unit]=bar}, tokens={}, firstUnit=unit, channel=true,
            ends=finish, actor=guid, shown={squall=true}, observedChannel=true }
        pull.latest[item.id], pull.units[unit] = r, r
        proof(pull, item.id, 12, npc, finish - now)
        Context:Emit(item, "channel", finish - now + (item.impactDelay or 0), true)
        if Context.capture and Context.Witness then Context:Witness("squallReturn", item.id) end
    end

    local function focus(pull)
        if Context.pull ~= pull or pull.dead then return end
        if pull.deep.groundUnit == "focus" then pull.deep.groundUnit = nil end
        Deep.forgetGuard(pull, "focus")
        Deep.dropIcon("focus")
        if pull.namedUnit == "focus" then Deep.lostTarget(pull) end
        if pull.checkUnit == "focus" then ClearCheck(pull) end
        local r = pull.deep.open.focus
        if r then retire(pull, r) end
        local npc, guid = API.NPC("focus")
        Deep.guard(pull, "focus", npc, guid)
        Deep.resumeLabel(pull, "focus")
    end

    local function forgetTarget(pull, unit)
        Deep.dropIcon(unit)
        local slot = TargetUnit(pull, unit)
        if pull.gazeLabel then
            local gaze = pull.gazeLabel
            gaze.leads[unit] = nil
            if gaze.alias == unit then gaze.alias = nil end
            if slot == gaze then
                if gaze.alias then Deep.resumeGaze(pull, gaze.alias, API.Now()) end
                if gaze.namedUnit == unit then gaze.detached = true else slot = nil end
            end
        end
        if slot then Deep.lostTarget(slot) end
        if pull.pierceLabel and pull.pierceLabel.checkUnit == unit then ClearCheck(pull, pull.pierceLabel) end
    end

    local function removed(pull, _, raw)
        if Context.pull ~= pull then return end
        local unit = API.Public(raw)
        if unit and pull.deep.groundUnit == unit then pull.deep.groundUnit = nil end
        if unit and pull.items.nova then Deep.forgetGuard(pull, unit) end
        if unit and pull.deep.plateUnit == unit then pull.deep.plateUnit, pull.deep.plateAt = nil, nil end
        if unit then forgetTarget(pull, unit) end
        if unit and pull.deep.spiders then
            if pull.checkUnit == unit then ClearCheck(pull) end
            if pull.deep.waitPair and pull.deep.waitPair.unit == unit then pull.deep.waitPair = nil end
            Timeline:ChaseLost(pull, pull.deep.spiders[unit])
            pull.deep.spiders[unit] = nil
        end
        local r = pull.deep.open[unit]
        if r then retire(pull, r) end
    end

    local function changed(pull, event)
        if Context.pull ~= pull then return end
        local unit = event == "PLAYER_FOCUS_CHANGED" and "focus" or "target"
        forgetTarget(pull, unit)
        local r = pull.deep.open[unit]
        if pull.checkUnit == unit then ClearCheck(pull) end
        Timeline:ChaseLost(pull, pull.deep.spiders[unit])
        pull.deep.spiders[unit] = nil
        if r then retire(pull, r) end
        Deep.resumeLabel(pull, unit)
    end

    local function checkWell(pull)
        if pull ~= Context.pull or not Context.capture or pull.dead then return end
        local d = pull.deep
        local npc = API.NPC("boss1")
        local visible = npc == pull.boss.npc or not npc and API.HostileBoss("boss1")
        if d.visible ~= visible then
            d.visible = visible
            proof(pull, 1293569, visible and 12 or 10, npc)
        end
    end

    local function forgetDeepsUnit(pull, event, raw)
        if pull ~= Context.pull then return end
        local d = pull.deep
        local unit = event == "PLAYER_TARGET_CHANGED" and "target"
            or event == "PLAYER_FOCUS_CHANGED" and "focus" or API.Public(raw)
        if not unit then return end
        if pull.iconItem then Deep.dropIcon(unit) end
        if pull.namedUnit == unit then Deep.lostTarget(pull) end
        if pull.checkUnit == unit then ClearCheck(pull) end
        if d.orbReads then d.orbReads[unit] = nil end
        if pull.boss.boss == 3487 or pull.boss.boss == 3490 or pull.boss.boss == 3488 then pull.units[unit] = nil end
        if Context.capture then Deep.change(event,unit) end
        if d.open[unit] then retire(pull, d.open[unit]) end
        if d.pulseUnit == unit then d.pulseUnit, d.pulsePair = nil, nil end
        if pull.boss.boss == 3490 and d.sonyaActor == unit then d.sonyaActor = nil end
        if d.sonyaBody == unit then d.sonyaBody = nil end
        if d.avatarCandidate == unit or pull.avatarHealth == unit then Deep.clearAvatar(pull) end
        if d.sonya then d.sonya[unit] = nil end
        if d.idleUnit == unit then d.idleUnit = nil end
        if unit == "target" or unit == "focus" then Deep.resumeLabel(pull, unit) end
        if d.totemUnit == unit then d.identifiedTotem = nil end
        if d.plates and (d.firstPlate == unit or d.secondPlate == unit) then
            d.batch, d.cluster, d.firstPlate, d.secondPlate, d.identified, d.namedPair = nil, nil, nil, nil, nil, nil
        end
    end

    -- 喊话只补本条的前序证据，不留给下一条。仍由原来的延迟复查核对首领、条号和时长。
    -- 只有三次连续成功才有匿名化身窗口。独立保存第三轮起点，避免预计到点后丢掉现场依据。
    function Deep.avatarDue(pull)
        if pull.dead or pull.recovered or pull.legacySonya then return end
        local avatar, veil = deepsTimer(pull, 1292836), deepsTimer(pull, 1292989)
        if avatar and avatar.veilCount == 3 and veil and not veil.pendingCast and not veil.avatarAt and veil.phaseAt then
            return veil.phaseAt + avatar.spec.first
        end
    end

    function Deep.sonyaAvatar(pull, now, evidence)
        if pull.dead or pull.recovered or pull.legacySonya then return end
        local veil = deepsTimer(pull, 1292989)
        if not veil or veil.avatarAt then return end
        Timeline:SonyaSuccess(pull, 1295565, now)
        if veil.avatarAt == now then Deep.cueCall(pull, pull.items.cue1292836, now, 10, evidence) end
    end

    function Deep.clearAvatar(pull)
        local d = pull.deep
        if d.avatarCandidate then YUI.Monitor:CancelTask(pull, "raid.avatar") end
        if pull.avatarHealth then Context:WatchAvatarHealth(pull) end
        d.avatarCandidate, d.avatarGUID, d.avatarSeen = nil, nil, nil
    end

    local function avatarHealth(pull, _, rawUnit)
        local unit = API.Public(rawUnit)
        if Context.pull ~= pull or pull.dead or not unit or unit ~= pull.avatarHealth or not API.ConfirmedDead(unit) then return end
        local d, now = pull.deep, API.Now()
        local npc, guid = API.NPC(unit)
        local veil = deepsTimer(pull, 1292989)
        if veil and veil.avatarAt and guid == d.avatarGUID
            and (npc == 261108 or not guid and now >= veil.avatarAt + 15) then
            Timeline:SonyaWeakness(pull, now)
        end
        Deep.clearAvatar(pull)
    end

    local function confirmPlate(pull)
        if Context.pull ~= pull or pull.dead then return end
        local d, now = pull.deep, API.Now()
        local unit = d.avatarCandidate
        if not unit then return end
        d.avatarCandidate = nil
        local npc, guid = API.NPC(unit)
        if d.avatarConflict or guid ~= d.avatarGUID or now - d.avatarSeen > 1 or API.ConfirmedDead(unit) then return end
        if npc ~= 261108 then
            -- 隐藏身份时需要本体姓名板仍在，避免本体回到视野被当成增援。
            local body = d.sonyaBody
            if guid or not body or body == unit or not API.HostileBoss(body) or API.ConfirmedDead(body)
                or API.SameBoss(unit) or not API.LiveSkullElite(unit) then return end
        elseif not API.Hostile(unit) then return end
        Deep.sonyaAvatar(pull, now, 10)
        local veil = deepsTimer(pull, 1292989)
        if veil and veil.avatarAt and now - veil.avatarAt <= 4 then
            Context:WatchAvatarHealth(pull, unit, avatarHealth)
        end
    end

    local function avatarWake(pull) HUD:GuardRaidCall(confirmPlate, pull) end

    function Deep.sonyaPlate(pull, unit)
        local d = pull.deep
        if pull.legacySonya or pull.recovered or d.avatarConflict or d.sonyaBody == unit then return end
        local veil = deepsTimer(pull, 1292989)
        local now, due = API.Now(), Deep.avatarDue(pull)
        if not veil or not (due and math.abs(now - due) <= 1.5
            or veil.avatarAt and now - veil.avatarAt <= 3) then return end
        local npc, guid = API.NPC(unit)
        if npc ~= 261108 and (guid or d.sonya[unit] or API.SameBoss(unit) or not API.HostileBoss(unit)) then return end
        if unit == d.avatarCandidate or unit == pull.avatarHealth then return end
        if d.avatarCandidate or pull.avatarHealth then
            d.avatarConflict = true
            return Deep.clearAvatar(pull)
        end
        d.avatarCandidate, d.avatarGUID, d.avatarSeen = unit, guid, now
        YUI.Monitor:ScheduleTask(pull, "raid.avatar", now + .35, avatarWake)
    end

    function Deep.sonyaYell(pull, event, rawText, rawSender, ...)
        if pull ~= Context.pull or pull.dead then return end
        local d = pull.deep
        local due = Deep.avatarDue(pull)
        if due and math.abs(API.Now() - due) <= 1.5 then
            local sender, message = API.Public(rawSender), API.Public(rawText)
            local known = sender and sender ~= ""
            local phrase = pull.boss.avatarYell
            if (not known or sender == pull.boss.name) and (known or type(message) == "string"
                and phrase and message:find(phrase, 1, true)) then
                if Context.capture then Deep.change(event, "player") end
                Deep.sonyaAvatar(pull, API.Now(), 12)
                return
            end
        end
        local r = d.pending[followKey]
        if not r or not r.bar or d.open[r.unit] ~= r or r.sonyaLead == "yell" then return end
        local gap = API.Now() - r.at
        if gap <= 0 or gap >= .5 then return end
        -- 不读正文。公开的喊话人只能排除冲突，临时单位还须能确认为本体。
        local sender, guid = API.Public(rawSender), API.Public(select(10, ...))
        if type(guid) == "string" and guid ~= "" and guid ~= r.guid
            or type(sender) == "string" and sender ~= "" and sender ~= pull.boss.name and sender ~= API.Name(r.unit)
            or not r.npc and r.unit ~= "boss1" and not API.SameBoss(r.unit)
            or API.HasSpellTarget(r.unit) then return end
        r.sonyaLead = "yell"
        if Context.capture then Deep.change(event, "player") end
    end

    function Deep.attach(pull, on)
        local boss = pull.boss.boss
        local allowed = observed[boss]
        if not allowed or pull.boss.practice then return end
        local d = { allowed=allowed, open={}, hints={}, pending={}, collect=Context.capture and Context.SampleEncounter ~= nil }
        pull.deep = d
        if boss == 3487 then
            d.sustained, d.orbReads = pull.items.orb, {}
            -- 风暴成功与本人新获符文都只校正本轮推进，不增加施法提醒或光环查询。
            Index(pull, 1296873)
            Index(pull, 1297966)
            Index(pull, 1297971)
            pull.gainSpells, pull.gains = { [1295651]=true }, {}
        elseif boss == 3485 then d.sustained = pull.items.passion end
        if d.collect then
            d.auraStates, d.lastPeer = {}, {}
            pull.playerSamples = own[boss]
            if pull.playerSamples then pull.personalReads = {} end
            if boss == 3483 then
                on(pull, "INSTANCE_ENCOUNTER_ENGAGE_UNIT", checkWell)
                checkWell(pull)
            end
        end
        if pull.boss.map == 3052 and boss ~= 3489 then
            on(pull, "NAME_PLATE_UNIT_REMOVED", forgetDeepsUnit)
            on(pull, "PLAYER_FOCUS_CHANGED", forgetDeepsUnit)
            if boss ~= 3491 then on(pull, "PLAYER_TARGET_CHANGED", forgetDeepsUnit) end
        end
        if boss == 3486 or boss == 3483 then
            d.plates, d.order, d.seen = boss == 3483 and 1293400 or 1298801, {}, {}
            on(pull, "NAME_PLATE_UNIT_ADDED", plate)
            if boss == 3483 then on(pull, "PLAYER_DEAD", wellDeath) end
            if boss == 3486 then
                d.listenFrom = pull.clockOrigin or API.Now()
                if pull.items.rescue then
                    d.water, d.waterPeers = {}, {}
                    on(pull, "UNIT_COMBAT", waterHit, waterUnits)
                end
                Index(pull, 1302131)
                on(pull, "CHAT_MSG_MONSTER_YELL", shout)
            else
                Index(pull, 1311134) -- timing only, never the personal aura
            end
        elseif boss == 3491 then
            Index(pull, 1302766)
            on(pull, "UNIT_TARGET", snowTurn)
            on(pull, "INSTANCE_ENCOUNTER_ENGAGE_UNIT", recover)
            on(pull, "PLAYER_TARGET_CHANGED", recover)
            on(pull, "NAME_PLATE_UNIT_ADDED", recover)
        elseif boss == 3490 then
            d.sonya = {}
            Index(pull, 1295565)
            Index(pull, 1292832)
            if pull.clockOrigin and not pull.recovered then on(pull, "CHAT_MSG_MONSTER_YELL", Deep.sonyaYell) end
        elseif boss == 3489 then
            d.spiders, d.smallByGroup = {}, {}
            pull.gazeLabel = { turnKey = "raid.gaze-turn", leads = {} }
            pull.pierceLabel = { turnKey = "raid.pierce-turn", checkKey = "raid.pierce-check" }
            Index(pull, 1308207)
            Index(pull, 1292328)
            on(pull, "PLAYER_TARGET_CHANGED", changed)
            on(pull, "PLAYER_FOCUS_CHANGED", changed)
        elseif boss == 1084 then
            on(pull, "PLAYER_FOCUS_CHANGED", focus)
            on(pull, "PLAYER_SOFT_ENEMY_CHANGED", Deep.forgetFireAlias)
        end
        if boss == 3489 or boss == 1084 then on(pull, "NAME_PLATE_UNIT_REMOVED", removed) end
    end

    function Deep.initial(pull)
        Deep.opening(pull)
        if pull.boss.boss == 3491 and pull.recovered then recover(pull, "INSTANCE_ENCOUNTER_ENGAGE_UNIT") end
    end

    function Deep.spiderDeath(pull, unit)
        local d = pull.deep
        local npc, guid = API.NPC(unit)
        if not npc and not guid then
            -- UNIT_HEALTH already established death. Only a learned identity
            -- on this very slot can stop its forecasts. Never infer a death
            -- from a disappearing plate, slot number or the other slot alone.
            local self = d.spiders[unit]
            if not self then return end
            local other = d.spiders[unit == "boss1" and "boss2" or "boss1"]
            if self.small and not (other and other.small) then npc = 259902
            elseif self.large and not (other and other.large) then npc = 271308 end
        end
        if (npc ~= 259902 and npc ~= 271308) or d[npc] then return end
        d[npc] = true
        for _, r in pairs(d.open) do
            if r.npc == npc or npc == 259902 and r.spider and r.spider.small
                or npc == 271308 and r.clock == 1292327 then retire(pull, r) end
        end
        local now = API.Now()
        clock(pull, npc, now, now, "death")
        if npc == 259902 then
            Deep.dropIcon()
            Deep.resetGaze(pull)
            Deep.clearTarget(pull)
            if pull.checkID == 1308194 then ClearCheck(pull) end
            withdraw(pull, d.hints[pull.items.cocoon])
        else
            Deep.cancelOpening(pull)
            Deep.clearTarget(pull.pierceLabel)
            if pull.pierceLabel.checkBar then ClearCheck(pull, pull.pierceLabel) end
            withdraw(pull, d.hints[pull.items.pierce])
        end
    end
end

-- 结束时间在复查时受限。只补普通、明确编号的开读提示，不给阶段、引导、别名
-- 或成功边沿补时间。无目录时长沿用提示层的三秒上限，绝不回写成实际结束点。
local function RetryRemaining(pull, check, id, name, now)
    if not check or not check.at or now < check.at or pull.dead then return end
    local group = id and pull.casts[id]
    local item = group and group[1]
    if not item or item.id ~= id or item.source ~= "cast" or item.edge and item.edge ~= "start"
        or name and name ~= "" and pull.castNames[name] ~= id then return end
    if check.finish and item.duration and math.abs(check.finish - check.at - item.duration) > .35 then return end
    local left = (check.finish or check.at + (item.duration or 3)) - now
    if left > 0 then return left end
end

-- 同一轮可能从首领、目标和姓名板同时到达。只在对应战斗检查已确认的法术，
-- 不把时间轴猜测、匿名同长读条或施法结束补成开读。冷却只管口令，不合并画面。
do
    local rules = {
        [3491] = { [1302623]={key="cue1302623", gap=3} },
        [3484] = { [1304518]={key="attunement", gap=4} },
        [3487] = {
            [1295752]={key="orb", gap=4},
            [1296945]={key="cue1296945", success=true, gap=12},
        },
        [3485] = { [1293180]={key="passion", other=259906, gap=11} },
        [3490] = {
            [1305053]={key="barrage", gap=3},
            [1292836]={key="cue1292836", success=true, gap=10},
        },
        [3488] = {
            [1295984]={key="portal", success=true, gap=5},
            [1296468]={key="portal", success=true, gap=5},
            [1296469]={key="portal", success=true, gap=5},
            [1301741]={key="portal", success=true, gap=5},
            [1304890]={key="portal", success=true, gap=5},
            [1304892]={key="portal", success=true, gap=5},
            [1296695]={key="cue1296695", interrupt=true, add=true, channel=true, gap=5},
        },
        [3345] = { [1287664]={key="cue1287664", success=true, gap=10} },
        [3346] = {
            [1269872]={key="cue1269872", gap=4},
            [1269404]={key="cue1269404", gap=2},
        },
        [3344] = { [1258747]={key="cue1258747", success=true, gap=3} },
        [3340] = {
            [1272758]={key="cue1272758", gap=3},
            [1272771]={key="cue1272771", gap=4},
        },
        [3341] = {
            [1288388]={key="cue1288388", channel=true, gap=6},
            [1293989]={key="cue1293989", gap=4},
        },
        [3342] = {
            [1306794]={key="moonWrath", npc=254160, other=254161, gap=5},
            [1331089]={key="cue1331089", success=true, npc=270765, gap=10},
        },
        [3343] = { [1288961]={key="cue1288961", channel=true, success=true, gap=5} },
        [3347] = {
            [1280634]={key="cue1280634", npc=250085, interrupt=true, gap=1.5},
            [1289143]={key="cue1289143", npc=250084, success=true, gap=8},
        },
        [3348] = { [1270643]={key="cue1270643", gap=5} },
        [3349] = { [1268815]={key="cue1268815", success=true, gap=8} },
        [1084] = {
            [1298437]={key="cue1298437", npc=267197, gap=5},
            [22686]={key="cue22686", gap=4},
        },
    }
    -- 只检查确实学过的打断和解疾病技能，不拿职责或职业名代替技能书。
    local interrupts = { 6552, 72, 1766, 2139, 8042, 19647, 19244, 16979, 15487, 34490, 57994 }
    local cures = { 528, 552, 1152, 4987, 2870, 8170 }
    local function knows(ids)
        local spell = YUI.API and YUI.API.Spell
        if not (spell and spell.IsKnown) then return false end
        for i=1,#ids do
            if API.Public(spell.IsKnown(ids[i])) == true then return true end
        end
        return false
    end

    function Deep.attachCues(pull)
        if pull.boss.practice then return end
        local set = rules[pull.boss.boss]
        if not set then return end
        pull.cueRules, pull.cueLast, pull.cueOnly = set, {}, {}
    -- 仅记本场是否具备相应能力，不记录玩家法术书。实际出声前仍重新判断。
    local boss = pull.boss.boss
    if Context.capture and (boss == 3344 or boss == 3488 or boss == 3347 or boss == 3348) then
        local able = boss == 3344 and knows(cures) or boss == 3348 and API.UsesMana("player")
            or (boss == 3488 or boss == 3347) and knows(interrupts)
        Count(able and "fieldAble" or "fieldUnavailable")
    end
        for _, rule in pairs(set) do
            local item = pull.items[rule.key]
            if item then pull.cueOnly[item] = true end
        end
    end

    local function cueOnCooldown(pull, item, now, gap, confirmedStart)
        local previous = pull.cueLast[item]
        if not previous or now - previous >= gap then return false end
        -- 同波只允许明确开读接替已失效的匿名新星提醒。等待或播完的申请仍参与去重。
        local ticket = confirmedStart and item == pull.items.passion and pull.passionAdvance
        return not (ticket and ticket.failure and (not ticket.started or ticket.failure == "preempted"))
    end

    -- 实际触发独立于图标开关。同次转目标、同波第二名施法者不再排队。
    local function call(pull, item, now, gap, evidence, generic, groupOverride)
        if not item or pull.dead or not Context:Observes(item) then return end
        if cueOnCooldown(pull, item, now, gap, evidence == 13) then return end
        local group
        if item.id == 1295752 and groupOverride ~= "soak" then
            group = groupOverride or Timeline:OrbGroup(pull, now + item.duration)
        end
        local sent, ticket = Context:Emit(item, generic and "avoidPair" or "confirmedCue", nil, false, true, evidence, nil, group)
        if sent then
            pull.cueLast[item] = now
            if item == pull.items.passion then pull.passionAdvance = evidence == 3 and ticket or nil end
        end
        return sent, ticket
    end

    Deep.cueCall = call

    local function nativeCue(item)
        local sound = YUI.Sound and YUI.Sound.RaidRules
        if not (item and sound and sound.BindingStatus) then return false end
        local _, registered = sound:BindingStatus(item.uid)
        return registered and registered > 0
    end

    -- 全团感染与本人新增通常同批到达。只在个人疾病由原生接管时合并。
    local function disease(pull)
        local at = pull.diseaseAt
        pull.diseaseAt = nil
        if not at or Context.pull ~= pull or pull.dead or API.Now() - at > .6 then return end
        local mine = pull.cueLast[pull.items.mycosis]
        if not mine or mine < at - .2 then call(pull, pull.items.cue1258747, API.Now(), 3, 12) end
    end
    local function diseaseWake(pull) HUD:GuardRaidCall(disease, pull) end

    function Deep.claw(pull, guid)
        if not guid or pull.seenAdds[guid] then return end
        Deep.remember(pull, guid)
        call(pull, pull.items.cue1331089, API.Now(), 10, 8)
    end

    local function cueActor(pull, rule, unit, npc, guid)
        if not API.Hostile(unit) or API.ConfirmedDead(unit) then return false end
        if rule.add then return npc and npc ~= pull.boss.npc and not bossUnits[unit] end
        if npc then return npc == (rule.npc or pull.boss.npc) or npc == rule.other end
        -- 可见的错误身份直接否定；成员、增援和守卫不能从单个首领槽猜出。
        if guid or rule.npc or not bossUnits[unit] then return false end
        return (unit == "boss1" or rule.other and unit == "boss2") and API.HostileBoss(unit)
    end

    -- 穿透哀嚎和重新附身都会使旧预告失效。独立于输出职责与现场语音开关。
    function Deep.endAway(pull, unit, id, success, snapshot)
        if not Timeline.CancelReturnPreparation or pull.boss.boss ~= 3345 then return end
        local npc, guid = API.NPC(unit)
        if npc ~= (id == 1287735 and 254472 or 250075) then return end
        local now, phase = API.Now(), pull.phaseEvidence
        Timeline:CancelReturnPreparation(pull, now)
        -- 附身与可攻击变化未必同刻。漏掉回场事件时，仅由本体公开成功和当前可攻击共同补证。
        if success and id == 1287664 and guid and phase and phase.away == guid and not phase.returned
            and phase.leftAt and now > phase.leftAt and phase.leftAt ~= phase.interruptedAway
            and not (pull.dead or pull.recovered or pull.previousPlans or pull.legacyTimeline)
            and Timeline.pull == pull and API.Attackable(unit) and not API.ConfirmedDead(unit) then
            if snapshot then Deep.retainInput(snapshot, true) end
            Timeline:Phase(pull, "return", nil, now, guid)
        end
    end

    local function emitCue(pull, rule, item, id, now, unit, bar, finish, evidence, option)
        if id == 1298437 and pull.deep and pull.deep.flying == false then return end
        if id == 1270643 and not API.UsesMana("player") then return end
        if id == 1258747 then
            if pull.diseaseAt or not knows(cures) then return end
            if nativeCue(pull.items.mycosis) then
                pull.diseaseAt = now
                YUI.Monitor:ScheduleTask(pull, "raid.disease", now+.15, diseaseWake)
                return
            end
        end
        if rule.interrupt and not knows(interrupts) then return end
        if id == 1304518 and API.IsOtherTank(unit .. "target") then return end
        if id == 1305053 then
            local pool = pull.cueLast[pull.items.pool]
            if pool and now - pool < 2 then return end
        end
        local sent, ticket = call(pull, item, now, rule.gap, evidence, option == "generic", option)
        if sent and rule.interrupt and ticket and not ticket.started then
            ticket.startBefore = math.min(finish or now + .75, now + .75)
            pull.interruptCue, pull.interruptBar, pull.interruptUnit, pull.interruptSpell = ticket, bar, unit, id
        end
        return sent, ticket
    end

    -- 匿名识别只提交对应声音，不能向时间轴、目标和光环分支注入虚构的明文事件。
    HUD.RaidField = { Capture=CaptureCast, Read=CaptureRead, Retain=Deep.retainInput, Change=Deep.change, Count=Count }
    function HUD.RaidField.Cue(pull, r, id, now, option)
        if Context.pull ~= pull or pull.dead or pull.legacyField or not pull.field then return end
        local rule = pull.cueRules[id]
        local item = rule and pull.items[rule.key]
        if not item or not Context:Observes(item) or cueOnCooldown(pull, item, now, rule.gap) then return end
        if rule.interrupt and (not r or not r.can or not r.bar or r.stopped or pull.field.open[r.unit] ~= r
            or r.finish and r.finish <= now or id == 1296695 and not r.channel) then return end
        if id == 1288388 or id == 1293989 then
            local last = pull.cueLast[pull.items[id == 1288388 and "cue1293989" or "cue1288388"]]
            if last and now - last < 4 then return end
        end
        return emitCue(pull, rule, item, id, now, r and r.unit, r and r.bar, r and r.finish,
            r and (r.channel and 7 or 14) or 3, option)
    end

    function Deep.cueCast(pull, unit, event, id, bar, observed, finish, currentBar, interruptible)
        local rule = pull.cueRules[id]
        if not rule or pull.dead then return end
        local success = event == "UNIT_SPELLCAST_SUCCEEDED"
        local channel = event == "UNIT_SPELLCAST_CHANNEL_START"
        if not pull.legacyField and id == 1296695 and not channel then return end
        if success and not rule.success or channel and not (rule.channel or id == 1280634 and not pull.legacyField)
            or not (success or channel) and rule.success and not rule.channel then return end
        local item = pull.items[rule.key]
        if not item or not Context:Observes(item) then return end
        local now = API.Now()
        if cueOnCooldown(pull, item, now, rule.gap, not (success or channel)) then return end
        local generic
        if id == 1288388 or id == 1293989 then
            local other = id == 1288388 and 1293989 or 1288388
            local twin = pull.items[pull.cueRules[other].key]
            local prior = pull.cueLast[twin]
            if prior and now - prior < 4 then return end
            -- 同一条的两个公开信号都要求避让，但方向互斥。不能从匿名读条猜方向。
            generic = observed == other and bar and currentBar == bar and Context:Observes(twin)
        end
        if not success and (observed and observed ~= id and not generic or bar and currentBar and bar ~= currentBar
            or finish and finish <= now) then return end
        local npc, guid = API.NPC(unit)
        if id == 22686 and not guid and not npc and bar and bar == currentBar and observed == id then
            if not API.HostileBoss(unit) or API.ConfirmedDead(unit) then return end
        elseif not cueActor(pull, rule, unit, npc, guid) then return end
        if id == 1292836 and not pull.legacySonya then return Deep.sonyaAvatar(pull, now, 12) end
        if id == 1331089 then return Deep.claw(pull, guid) end
        if rule.interrupt and (not interruptible or observed ~= id) then return end
        return emitCue(pull, rule, item, id, now, unit, bar, finish, success and 12 or channel and 7 or 13,
            generic and "generic" or nil)
    end

    -- 仅响应真实新增，不重放进战前就存在的光环。双首领的两个点名可同帧抵达，
    -- 等这批事件完成再检查本人和受控队友，绝不从全团施法推断有人需要救。
    local function rescue(pull)
        local peer, at = pull.charmedPeer, pull.charmAt
        pull.charmedPeer, pull.charmAt = nil, nil
        if Context.pull ~= pull or pull.dead or not peer or not at or API.Now()-at > .6
            or not API.IsPeer(peer) or API.ConfirmedDead(peer) then return end
        local ids = pull.items.attraction.ids
        if ReadAura("player", ids) == false and ReadAura(peer, ids) == true then
            call(pull, pull.items.cue1292375, API.Now(), 5, 11)
        end
    end
    local function rescueWake(pull) HUD:GuardRaidCall(rescue, pull) end

    local function raven(pull, lock, actor)
        local now = API.Now()
        if lock then
            if pull.ravenAt and now - pull.ravenAt < (pull.items.raven.lockThrottle or 5) then
                if not pull.ravenSource then pull.ravenSource = actor end
                return
            end
            pull.ravenAt, pull.ravenSource = now, actor
            pull.ravenRound = (pull.ravenRound or 0) + 1
        end
        local same = lock or actor and actor == pull.ravenSource and pull.ravenAt and now - pull.ravenAt < 15
        Context:Emit(pull.items.raven, lock and "lock" or "hit", nil, false, true, 11, nil,
            same and pull.ravenRound or nil)
    end

    function Deep.ravenStart(pull, unit, bar, observed, currentBar, finish)
        if not bar or currentBar ~= bar or observed and observed ~= 1308915
            or finish and finish <= API.Now() or not API.Hostile(unit) or API.ConfirmedDead(unit) then return end
        local npc, guid = API.NPC(unit)
        if (npc == 272552 or npc == 272553) and API.TargetsPlayer(unit) then raven(pull, true, guid) end
    end

    local function auraCue(pull, unit, id, aura)
        local boss = pull.boss.boss
        if boss == 3485 and peers[unit] and (id == 1292375 or id == 1292376) then
            if not pull.charmedPeer and Context:Observes(pull.items.cue1292375) and API.IsPeer(unit) then
                pull.charmedPeer, pull.charmAt = unit, API.Now()
                YUI.Monitor:ScheduleTask(pull, "raid.attraction", pull.charmAt+.12, rescueWake)
            end
        elseif boss == 3490 and unit == "player" then
            if id == 1305343 then
                local now, pool = API.Now(), pull.items.pool
                local barrage = pull.cueLast[pull.items.barrage]
                if nativeCue(pool) then
                    pull.cueLast[pool] = now
                elseif not barrage or now - barrage >= 2 then
                    call(pull, pool, now, 2, 11)
                end
            elseif id == 1308908 or id == 1310753 then
                -- 新增载荷可能公开，保留实际命中的分路。原生注册本身不写成本人获得。
                if Context.capture then Deep.aura(pull, unit, id, 1, aura) end
                local source = API.Public(aura.sourceUnit)
                local actor
                if source and observedUnits[source] then
                    local npc, guid = API.NPC(source)
                    if npc == 272552 or npc == 272553 then actor = guid end
                end
                raven(pull, id == 1308908, actor)
            end
        elseif boss == 3344 and unit == "player" and id == 1258971 and nativeCue(pull.items.mycosis) then
            pull.cueLast[pull.items.mycosis] = API.Now()
        elseif boss == 3348 and unit == "player" and id == 1270810 and API.UsesMana("player") then
            call(pull, pull.items.dream, API.Now(), 4, 11)
        elseif boss == 3344 and id == 1258971 and peers[unit] and API.IsPeer(unit) and not pull.legacyField then
            if Context.capture then Context.CaptureAura(unit, id, 1, aura, not API.Number(aura.spellId)) end
            local now = API.Now()
            Timeline:PeerInfection(pull, now)
            HUD.RaidField.Cue(pull, nil, 1258747, now)
        elseif boss == 3488 and id == 1296695 and (API.NPC(unit) == 259913 or
            pull.field and not pull.legacyField and not API.NPC(unit) and API.HostileBoss(unit)) then
            -- 增益本身不保证小怪还在引导，须回读当前施法者。
            local source = API.Public(aura.sourceUnit)
            if pull.field and not pull.legacyField then
                if Context.capture then
                    Context.CaptureAura(unit, id, 1, aura, not API.Number(aura.spellId), observedUnits[source] and source)
                end
                pull.field.handle(pull, pull.field, "infusion", {unit=unit, source=observedUnits[source] and source}, API.Now())
            end
            if source and observedUnits[source] and not bossUnits[source] then
                local spell, ends, bar, _, _, active, _, can = API.Cast(source, true)
                if active and spell == id and can then
                    Deep.cueCast(pull, source, "UNIT_SPELLCAST_CHANNEL_START", id, bar, spell, ends, bar, can)
                end
            end
        elseif bossUnits[unit] and (boss == 3345 and id == 1287664 or boss == 3347 and id == 1289143
            or boss == 3349 and id == 1268815 or boss == 3490 and id == 1292836) then
            if id == 1287664 then Deep.endAway(pull, unit, id) end
            Deep.cueCast(pull, unit, "UNIT_SPELLCAST_SUCCEEDED", id)
        end
    end

    local auraIDs = {
        [3485]={[1292375]=true,[1292376]=true}, [3488]={[1296695]=true},
        [3490]={[1305343]=true,[1308908]=true,[1310753]=true,[1292836]=true},
        [3344]={[1258971]=true}, [3345]={[1287664]=true}, [3347]={[1289143]=true},
        [3348]={[1270810]=true}, [3349]={[1268815]=true},
    }
    function Deep.cueAura(pull, unit, update)
        local b = pull.boss.boss
        if not (b == 3485 and peers[unit] or b == 3344 and peers[unit] and pull.field and not pull.legacyField
            or (b == 3490 or b == 3348 or b == 3344) and unit == "player"
            or (b == 3490 or b == 3345 or b == 3347 or b == 3349) and bossUnits[unit]
            or b == 3488 and (unit == "target" or bossUnits[unit])) then return end
        update = Deep.readable(update)
        local added = update and API.Public(update.isFullUpdate) == false and Deep.readable(update.addedAuras)
        if not added then return end
        for i=1,#added do
            local aura = Deep.readable(added[i])
            local id = aura and API.Number(aura.spellId)
            if b == 3344 and peers[unit] or b == 3488 then
                if Context.capture then Count(id and "fieldAuraRead" or "fieldAuraUnknown") end
                -- 仅匹配本场新增且类型相符的公开本地化名。不能把任意疾病或回血增益当作机制。
                if not id and aura and not pull.legacy77 and not pull.legacyField and pull.fieldAuraName
                    and API.Public(aura.name) == pull.fieldAuraName then
                    if b == 3344 and API.Public(aura.dispelName) == "Disease" and API.Public(aura.isHelpful) ~= true then
                        id = 1258971
                    elseif b == 3488 and API.Public(aura.isHelpful) == true and API.Public(aura.isHarmful) ~= true then
                        id = 1296695
                    end
                    if id then Count("fieldAuraNamed") end
                end
            end
            if id and auraIDs[b][id] then
                local ends, span = API.Number(aura.expirationTime), API.Number(aura.duration)
                if not ends or ends == 0 or ends > API.Now() and (not span or span == 0 or ends-span >= API.Now()-1) then
                    auraCue(pull, unit, id, aura)
                end
            end
        end
    end

    function Deep.stopCue(pull, unit, id, bar)
        if unit ~= pull.interruptUnit or id and id ~= pull.interruptSpell
            or bar and pull.interruptBar and bar ~= pull.interruptBar then return end
        local sound = YUI.Sound and YUI.Sound.RaidRules
        if sound and sound.CancelPending then sound:CancelPending(pull.interruptCue) end
        pull.interruptCue, pull.interruptBar, pull.interruptUnit, pull.interruptSpell = nil, nil, nil, nil
    end
end

-- 普通射击在开场也会连发。赐福成功只记一次来源，过场后由同一个本体的首发成功接回。
function Deep.resumeShots(pull, unit, snapshot)
    if pull.dead or pull.recovered or pull.previousPlans or pull.legacyTimeline or Timeline.pull ~= pull
        or not pull.display[pull.items.timeline] then return end
    local npc, guid = API.NPC(unit)
    if npc ~= pull.boss.npc or guid ~= pull.shotActor then return end
    local now = API.Now()
    local gap = now - pull.shotBlessingAt
    -- 已见间隔约 32～106 秒。时间只排除紧随赐福的旧事件和过期依据。
    if gap < 20 then return end
    pull.shotActor = nil
    if gap > 120 or API.ConfirmedDead(unit) or not API.Attackable(unit) then return end
    local s = pull.sample
    if s and s.shot and (s.guid == guid or not s.guid and s.unit == unit) and now <= s.at + s.span + .2 then return end
    if snapshot then Deep.retainInput(snapshot, true) end
    Timeline:ResumeShots(pull, now, guid)
    return true
end

-- 只有同一施法者、条号和令牌都公开且一致，才能跨观察位置认领打断。
local function ConfirmedAlias(pull, r, unit, bar, token)
    local owner = r.confirmedUnit
    if owner and owner ~= unit and pull.units[owner] == r and r.actor and bar and token
        and bar == r.bars[owner] and token == (r.tokens and r.tokens[owner] or r.token)
        and r.actor == select(2, API.NPC(unit)) then return owner end
end

OnCast = function(pull, event, rawUnit, rawToken, rawID, fourth, fifth, retry, check)
    if Context.pull ~= pull then return end
    local unit = API.Public(rawUnit)
    local publicID = observedUnits[unit] and API.Number(rawID)
    local input = starts[event]
    if input and not retry and Context.capture then
        Count(observedUnits[unit] or (unit and "inSkip" or "inHidden"))
        if observedUnits[unit] then
            Count(input)
            Count(publicID and "publicID" or "opaqueID")
        end
    end
    if not observedUnits[unit] then
        if not unit then Trace("unitMiss") end
        return
    end
    local cached = check and check.readID
    local snapshot
    if not cached then snapshot = CaptureCast(event,unit,rawToken,rawID,fourth,fifth,retry) end
    local id, token = publicID, check and check.token or API.Public(rawToken)
    if type(token) ~= "string" or token == "" then token = nil end
    local channelStop = event == "UNIT_SPELLCAST_CHANNEL_STOP"
    local interrupted = event == "UNIT_SPELLCAST_INTERRUPTED"
    local bar
    if channelStop or interrupted then bar = API.Bar(fifth) else bar = API.Bar(fourth) end
    if event == "UNIT_SPELLCAST_SUCCEEDED" and publicID and not retry then
        local r = pull.latest[publicID]
        if r and r.canceledAt and ConfirmedAlias(pull, r, unit, bar, token) then return end
        if r and r.confirmed and not r.channel and not r.success and pull.units[unit] == r then
            local prior = r.tokens and r.tokens[unit] or r.token
            -- 明确取消后迟到的同条成功不能复活排期。旧条的成功也不能抢走正在读的新条。
            if r.canceledAt and SameIconCast(bar, token, r.bars[unit], prior)
                and (token and token == prior or API.Now() <= (r.ends or r.canceledAt) + .6) then return end
            if not r.done and r.ends and (bar and r.bars[unit] and bar ~= r.bars[unit]
                or token and prior and token ~= prior) and API.Now() < r.ends then return end
        end
    end
    local observed, finish, currentBar, name, length, active, rawSpell, interruptible, knownInterrupt
    if not retry and bar and pull.deep and event == "UNIT_SPELLCAST_START" and not pull.dead then
        local prior = pull.deep.open[unit]
        if prior and prior.bar and bar ~= prior.bar and (prior.landing and prior.key == "raid.dragon"
            or prior.hint and (prior.hint == pull.items.passion or prior.hint == pull.items.nova)) then
            observed, finish, currentBar, name, length, active, rawSpell, interruptible, knownInterrupt =
                API.Cast(unit, false, CaptureRead, snapshot)
            active = active or false
            if active and currentBar == bar and Deep.rebindCast(pull, prior, id, token, bar, observed, finish, name, length) then
                return
            end
        end
    end
    if not retry and pull.deep and pull.deep.orbReads and pull.deep.orbReads[unit] then
        Deep.orbEnd(pull, event, unit, id, bar, token)
    end
    if not retry and pull.deep and pull.deep.checkOpening then Deep.opposing(pull, unit, event, id, bar, token) end
    if event == "UNIT_SPELLCAST_SUCCEEDED" and pull.boss.boss == 3484 and API.ConfirmedDead(unit) then
        Count("dropActor")
        return
    end
    if pull.items.squall and not retry then Deep.checkSquall(pull, event, unit, id, token, bar) end
    local namedSlot = not retry and (pull.namedItem or pull.gazeLabel) and TargetUnit(pull, unit)
    if (pull.iconItem or namedSlot) and not retry and input and event ~= "UNIT_SPELLCAST_SUCCEEDED" then
        local icon = HUD.RaidView and HUD.RaidView.targetIcon
        -- 先核对仍在显示的读条，再撤图、清点名或结束旧记录。后续沿用本次回读。
        if active == nil and (icon and icon.unit == unit or namedSlot) then
            observed, finish, currentBar, name, length, active, rawSpell, interruptible, knownInterrupt =
                API.Cast(unit, event == "UNIT_SPELLCAST_CHANNEL_START", CaptureRead, snapshot)
            if bar and currentBar and bar ~= currentBar or observed and id and observed ~= id
                or finish and finish <= API.Now() then Count("dropStale"); return end
            active = active or false
        end
    end
    if not retry and pull.cueRules and not pull.dead then
        if publicID == 1287735 and event == "UNIT_SPELLCAST_SUCCEEDED" and pull.boss.boss == 3345 then
            Deep.endAway(pull, unit, publicID)
        elseif event == "UNIT_SPELLCAST_START" and publicID == 1308915 and pull.items.raven then
            if active == nil then
                observed, finish, currentBar, name, length, active, rawSpell, interruptible, knownInterrupt =
                    API.Cast(unit, false, CaptureRead, snapshot)
                active = active or false
            end
            Deep.ravenStart(pull, unit, bar, observed, currentBar, finish)
        elseif input and publicID and pull.cueRules[publicID] and (event == "UNIT_SPELLCAST_SUCCEEDED"
            or not pull.cueRules[publicID].success or pull.cueRules[publicID].channel) then
            if publicID == 1287664 and event == "UNIT_SPELLCAST_SUCCEEDED" then
                Deep.endAway(pull, unit, publicID, true, snapshot)
            end
            if event ~= "UNIT_SPELLCAST_SUCCEEDED" and active == nil then
                observed, finish, currentBar, name, length, active, rawSpell, interruptible, knownInterrupt =
                    API.Cast(unit, event == "UNIT_SPELLCAST_CHANNEL_START", CaptureRead, snapshot)
                active = active or false
            end
            if publicID ~= 22686 or not (name and pull.castNames[name] and pull.castNames[name] ~= publicID) then
                Deep.cueCast(pull, unit, event, publicID, bar, observed, finish, currentBar, interruptible)
            end
        elseif not input and pull.interruptCue then
            Deep.stopCue(pull, unit, id, bar)
        end
    end
    local npc, guid, actorRead
    if pull.field and not retry and not pull.dead and not pull.legacyField then
        if (event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START")
            and (bar or event == "UNIT_SPELLCAST_CHANNEL_START") and HUD.RaidField.Wants(pull, unit) then
            if active == nil then
                observed, finish, currentBar, name, length, active, rawSpell, interruptible, knownInterrupt =
                    API.Cast(unit, event == "UNIT_SPELLCAST_CHANNEL_START", CaptureRead, snapshot)
                active = active or false
            end
            npc, guid, actorRead = HUD.RaidField.Start(pull, event, unit, token, publicID, bar, observed, finish, currentBar,
                name, length, active, interruptible, snapshot, knownInterrupt)
        elseif pull.field.open[unit] then
            npc, guid, actorRead = HUD.RaidField.End(pull, event, unit, token, publicID, bar, fourth, snapshot)
        end
    end
    if (pull.peerTargets or pull.peerStops) and not retry and (bar or token) and (not input or event == "UNIT_SPELLCAST_SUCCEEDED") then
        Deep.peerStop(pull, unit, bar, id, token)
    end
    if not input and not channelStop and (bar or token) and (pull.targetItems or pull.iconItem) then
        StopTargetAlias(pull, unit, token, bar, id, event)
    end
    if pull.gazeLabel and (interrupted or event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_STOP") then
        local lead = pull.gazeLabel.leads[unit]
        if lead and (not bar and not token or SameIconCast(bar, token, lead.bar, lead.token))
            and (event ~= "UNIT_SPELLCAST_STOP" or API.Now() - lead.at < .8) then
            pull.gazeLabel.leads[unit] = nil
        end
    end
    if namedSlot then Deep.targetEdge(namedSlot, event, token, bar, id) end
    if pull.iconItem and not retry then Deep.iconEdge(pull, event, unit, token, bar, id, fourth) end
    if pull.deep and pull.deep.sonya and not retry then
        if not input or event == "UNIT_SPELLCAST_SUCCEEDED" then
            Deep.sonyaEnd(pull, unit, id, bar, token, event)
        elseif event == "UNIT_SPELLCAST_CHANNEL_START" or id and not pull.casts[id] and id ~= 1292753 then
            pull.deep.sonya[unit] = nil
        end
    end
    if pull.tetherAt and pull.tetherAliases and pull.tetherAliases[unit] and not retry then
        local ref = pull.tetherAliases[unit]
        local same = not bar or not ref.bar or bar == ref.bar
        local ending = interrupted or channelStop or event == "UNIT_SPELLCAST_FAILED"
            or event == "UNIT_SPELLCAST_STOP" and API.Now() < pull.tetherAt - .2
        if ending or event == "UNIT_SPELLCAST_CHANNEL_START" and (id and id ~= 1270498
                or ref.forecast and (not same or token and ref.token and token ~= ref.token))
            or event == "UNIT_SPELLCAST_START" and (not same or not ref.bar or id and id ~= 1270498) then
            local _, actor = API.NPC(unit)
            if ref.guid and actor and actor ~= ref.guid then
                if ref.forecast then CancelTether(pull, true) else pull.tetherAliases[unit] = nil end
            elseif ending then
                if same and not (token and ref.token and token ~= ref.token) and (not id or id == 1270498) then
                    CancelTether(pull, not pull.legacy81 and (interrupted or event == "UNIT_SPELLCAST_FAILED"
                        or channelStop and not API.IsClearInterrupt(fourth)))
                end
            elseif unit == pull.tetherUnit then CancelTether(pull) end
        end
    end
    local survey = not cached and pull.castSurvey and Context.capture and (not id and pull.boss.boss ~= 3341 or pull.castSurvey[id])
        and (bossUnits[unit] or API.HostileBoss(unit))
    if cached then npc, guid, actorRead = check.readNPC, check.guid, true end
    if survey then
        if not actorRead then npc, guid = API.NPC(unit) end
        actorRead = true
        if not starts[event] or event == "UNIT_SPELLCAST_SUCCEEDED" or id and not pull.casts[id] then
            SurveyCast(pull, event, unit, id, token, bar, guid, nil, nil, nil, retry, interrupted)
        end
    end
    if pull.wild and pull.wild.sequence and unit == "target" and not retry then
        Deep.chainEdge(pull, event, bar, token, publicID)
    end
    if pull.wild and pull.wild.forms and unit == "boss1" and not retry
        and Deep.beastEdge(pull, event, id, bar, token) then return end
    if snapshot and pull.wild and pull.wild.longChecked and unit == pull.wild.unit and bar == pull.wild.bar then
        Deep.retainInput(snapshot, true)
    end
    if pull.wild and not retry and (pull.wild.unit == unit or id == 1269150)
        and Deep.wildEdge(pull, event, unit, id, token, bar, actorRead, npc, guid) then
        if pull.checkUnit == unit and pull.checkBar == bar then ClearCheck(pull) end
        return
    end
    -- 束缚的引导边沿须先检查回读，避免事件编号隐藏、实际引导却是另一个法术。
    if snapshot and pull.boss.map == 2981 and bar then
        local sample = pull.sample
        if sample and (sample.id or sample.openSurvey) and sample.bar == bar and sample.unit == unit
            and (retry or event == "UNIT_SPELLCAST_SUCCEEDED" or interrupted) then
            Deep.retainInput(snapshot, event == "UNIT_SPELLCAST_SUCCEEDED" or sample.hint or sample.openSurvey
                or retry and sample.id == 1263086)
        elseif channelStop or interrupted then
            local running = pull.units[unit]
            if running and running.channel and not running.done and running.firstUnit == unit
                and running.bar == bar then Deep.retainInput(snapshot,true) end
        end
    end
    if publicID == 1272941 and pull.shotActor and event == "UNIT_SPELLCAST_SUCCEEDED" and not retry
        and Deep.resumeShots(pull, unit, snapshot) then return end
    local tetherChannel = pull.items.souls and event == "UNIT_SPELLCAST_CHANNEL_START" and not retry
    if pull.sample and pull.sample.tide and not retry and not pull.legacy81 and event == "UNIT_SPELLCAST_START"
        and not id and bar and pull.sample.unit == unit and bar ~= pull.sample.bar then
        if active == nil then
            observed, finish, currentBar, name, length, active, rawSpell, interruptible =
                API.Cast(unit, false, CaptureRead, snapshot)
            active = active or false
        end
        if active and currentBar == bar and not (observed or finish or length or name and name ~= "")
            and Deep.tideRebind(pull, pull.sample, token, bar, API.Now(), actorRead, npc, guid) then
            if snapshot then Deep.retainInput(snapshot) end
            Defer(pull, unit, event, nil, bar, pull.sample.reseenAt, true, nil, token)
            return
        end
    end
    if (pull.sample or pull.hyjalBars) and not retry and not tetherChannel
        and SampleEvent(pull, unit, token, bar, id, event, actorRead, npc, guid) then return end
    if pull.moonWrath and not retry then
        -- 新开读先等下方核对当前条号，避免迟到的旧开读收起新条。
        if pull.moonWrath[unit] and (event ~= "UNIT_SPELLCAST_START" or id and not pull.casts[id]) then
            Deep.moonEdge(pull, event, unit, id, token, bar)
        end
        if id == 1306794 and event ~= "UNIT_SPELLCAST_START" then return end
    end
    local checkSlot = pull.pierceLabel and pull.pierceLabel.checkUnit == unit and pull.pierceLabel or pull
    if channelStop or interrupted or event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_FAILED" then
        if unit == checkSlot.checkUnit and checkSlot.checkBar and (not bar or checkSlot.checkBar == bar)
            and not (checkSlot.checkData.targetRecord and (token and checkSlot.checkData.token and token ~= checkSlot.checkData.token
                or id and checkSlot.checkID and id ~= checkSlot.checkID)) then ClearCheck(pull, checkSlot) end
        local cancel = interrupted or event == "UNIT_SPELLCAST_FAILED"
            or (channelStop and not API.IsClearInterrupt(fourth))
        if pull.deep then
            local d = pull.deep
            if pull.items.snowball and not channelStop and (bar or token) and next(d.open) then
                Deep.snowAlias(pull, unit, nil, token, bar, id, true)
            end
            if cancel and d.snowHintAt and d.open[unit] and d.open[unit].bar == bar
                and d.open[unit].id == 1302770 and d.snowHintAt >= d.open[unit].at then
                Context:Hide(pull.items.snowball)
                d.snowHintAt = nil
            end
            Deep.finish(pull, unit, id, token, bar, cancel, false, event == "UNIT_SPELLCAST_STOP")
        end
        if pull.units[unit] then
            OnFinish(pull, unit, id, token, bar, API.Now(), cancel, channelStop)
        end
        if cancel and not channelStop and id then
            local r = pull.latest[id]
            if r and (not r.done or r.stoppedAt) and not r.success and pull.units[unit] ~= r then
                local owner = ConfirmedAlias(pull, r, unit, bar, token)
                if owner then OnFinish(pull, owner, id, token, bar, API.Now(), true, false) end
            end
        end
        return
    end
    local success, channel = event == "UNIT_SPELLCAST_SUCCEEDED", event == "UNIT_SPELLCAST_CHANNEL_START"
    -- 暮歌无条号时只允许显示游戏给出的实际点名，不用于射击校时。
    if pull.boss.boss == 3340 and (not pull.display[pull.items.timeline] or channel) then return end
    local deep, replacedAt = pull.deep, nil
    if deep and not retry then
        local r = deep.open[unit]
        if success and not id and r and r.readSpell and r.bar == bar and not pull.dead
            and not (token and r.token and token ~= r.token) and math.abs(API.Now() - r.readEnd) <= .35 then
            npc, guid = API.NPC(unit)
            actorRead = true
            if npc == r.npc and guid == r.guid and Deep.deepsActor(pull, unit, npc)
                and not API.ConfirmedDead(unit) then id = r.readSpell end
        end
        if not success and r and (r.sustained and (r.followItem ~= pull.items.passion or channel)
            or r.bar ~= bar or id and id ~= r.id or token and r.token and token ~= r.token) then
            if r.landing and not r.targeted and not r.roarRestart and r.key == "raid.dragon"
                and not channel and not id and not observed and not finish and not r.ends and not r.length
                and active and bar and bar == currentBar and bar ~= r.bar and not (name and name ~= "")
                and not (token and r.token and token ~= r.token) and not API.HasSpellTarget(unit)
                and (r.guid or bossUnits[unit] or observedUnits[unit] == "inPlate") then
                local elapsed = API.Now()-r.at
                local source, actor = API.NPC(unit)
                if elapsed >= .1 and elapsed <= .55 and source == r.npc and actor == r.guid then replacedAt = r.at end
            end
            -- 旧条未收尾就换号，尾段可能碰巧等长。清理前仅保留开始时间供本次检查。
            if not channel and not r.channel and r.bar and bar and r.bar ~= bar
                and ((pull.boss.boss == 3483 or pull.boss.boss == 3491) and not id
                    or pull.boss.boss == 3484 or pull.boss.boss == 3488) then replacedAt = r.at end
            -- 先让 Deep.start 用本次读取的施法者与终点核验，避免同条先撤图再重画。
            if not (pull.boss.boss == 3488 and not id and bar)
                and not (id == 1302770 and not channel and r.calledUntil and (not bar or bar == r.bar)
                and not (token and r.token and token ~= r.token)) then Deep.retire(pull, r) end
        end
        if id and not pull.casts[id] and deep.allowed[id] and (bossUnits[unit] or API.Hostile(unit)) then
            Deep.edge(pull, unit, id, success and 3 or channel and 2 or 1)
            if id == 1292753 and deep.sonya and not success and not channel and bar and not pull.dead then
                local source, identity = API.NPC(unit)
                if Deep.deepsActor(pull, unit, source) and not API.ConfirmedDead(unit) then
                    Deep.sonyaStart(pull, unit, id, bar, token, API.Now(), nil, nil, source, identity)
                end
            end
            if id == 1298427 or id == 1298437 then
                npc, guid = API.NPC(unit)
                Deep.guard(pull, unit, npc, guid)
                if pull.boss.boss == 1084 and id == 1298437 and not channel then
                    Deep.ignite(pull, unit, npc, guid, bar, token, success)
                end
            end
        end
        if success and not id and r and r.id == 1298437 and pull.boss.boss == 1084 then
            npc, guid = API.NPC(unit)
            Deep.ignite(pull, unit, npc, guid, bar, token, true)
        end
        if success and r then Deep.finish(pull, unit, id, token, bar, false, true) end
    end
    if not pull.boss.practice and not retry then
        local running = pull.units[unit]
        local runningToken = running and (running.tokens and running.tokens[unit] or running.token)
        if running and not running.channel and (not success or not MovementCast(running.id) and bar and bar == running.bars[unit]
            and (id and id ~= running.id or token and runningToken and token ~= runningToken)) then
            if not success and not running.done and (MovementCast(running.id)
                or (running.id == 18392 or running.id == 1302770) and bar and currentBar == bar
                    and bar ~= running.bars[unit])
                and (id and id ~= running.id or bar and bar ~= running.bars[unit]
                    or token and runningToken and token ~= runningToken) then
                -- 同单位换条时旧 STOP 可能迟到，先收起旧圆环，不能让它关闭新一轮。
                -- 已自然到期的旧雪球只收画面。此时换条不是打断，不能撤掉下一颗倒数。
                local now = API.Now()
                local expired = running.id == 1302770 and running.ends and running.ends <= now
                OnFinish(pull, unit, running.id, runningToken, running.bars[unit], now, not expired, false)
            end
            if running.id == 1270643 and (id and id ~= running.id or bar and bar ~= running.bars[unit]) then
                Timeline:Phase(pull, "cancel", running.id, API.Now())
            end
            -- 同条重复开读仍须保留收尾入口。组内只报首发的技能可能在下方直接返回。
            if success or channel or id ~= running.id or not bar or bar ~= running.bars[unit]
                or token and runningToken and token ~= runningToken then pull.units[unit] = nil end
        end
    end
    if unit == checkSlot.checkUnit and checkSlot.checkBar and (not success or checkSlot.checkBar == bar) then
        local pending = checkSlot.checkData
        local targetCheck = pending.targetRecord or pending.labelUntil and pull.boss.map == 2981
        if not (targetCheck and not success and not channel and bar == checkSlot.checkBar and (not id or id == checkSlot.checkID)
            and not (token and pending.token and token ~= pending.token)) then ClearCheck(pull, checkSlot) end
    end
    if success and unit == "boss1" and pull.items.mycosis and id == 1258747 then
        Trace("fungusCast", id)
        -- 只有古树本体的公开成功才续排全团倒数，不把队员的感染或刷新当成新一轮。
        if publicID == id and Timeline.pull == pull and not (pull.dead or pull.recovered) then
            local actor = RotActor(pull, unit)
            if actor then Timeline:Observe(id, API.Now(), "success", nil, actor) end
        end
    end
    local practiceNPC, mode
    if pull.boss.practice then
        if unit == "target" and success then
            pull.targetCasts = (pull.targetCasts or 0) + 1
            if id then pull.targetPublic = (pull.targetPublic or 0) + 1 end
        end
        practiceNPC, mode = PracticeCaster(pull, unit, id)
        if not practiceNPC and (mode == -1 or id or not pull.encounter or not API.Hostile(unit)) then
            if id and pull.casts[id] then Trace("testUnverified", id) end
            Count("dropActor")
            return
        end
        if id and practiceNPC then Trace("testSpell", id, practiceNPC, success and 1 or 0) end
    end
    if pull.wild and id == 1269047 and success and not retry and not pull.dead then
        -- 召唤来自首领，凝视来自野性之魂。不能借其他敌人的同名技能校准。
        if not actorRead then npc, guid = API.NPC(unit) end
        if npc == 250079 and guid and API.Hostile(unit) and not API.ConfirmedDead(unit) then
            Timeline:Observe(id, API.Now(), "success", nil, guid)
        end
        return
    end
    if id and not pull.casts[id] then
        -- 公开闪电也走同条核验。该技能只用于首口校时，不开新监控或轮询。
        if id == 1296416 and pull.boss.boss == 3348 and event == "UNIT_SPELLCAST_START"
            and bar and not retry and not pull.sample and not pull.dead then
            local s = Timeline:Candidate(pull, 1315237)
            local t = API.Now()
            if s and s.wakeAt and not (s.closed or s.lightning or s.early)
                and t >= s.wakeAt + 9.7 and t <= s.wakeAt + 11.5 then
                local matched, actor = ActorMatches(pull, unit, nil, actorRead, npc, guid)
                if matched then
                    pull.sample = {unit=unit, token=token, guid=actor, bar=bar, at=t, span=2, id=1296416,
                        wakeShort=true, phase=s.origin, slot=s.due}
                    if snapshot then Deep.retainInput(snapshot) end
                end
            end
        end
        if tetherChannel and pull.sample and pull.sample.unit == unit then ClearSample(pull) end
        if not success and pull.phaseEvidence and pull.phaseEvidence.away and API.Hostile(unit) then
            local source, identity = API.NPC(unit)
            local actor = Deep.phaseActor(pull, unit, source, identity)
            if actor == pull.phaseEvidence.away then Timeline:Phase(pull, "start", id, API.Now(), actor) end
        end
        Count("dropSpell")
        return
    end
    if not practiceNPC and not bossUnits[unit] and not API.Hostile(unit) then
        Count("dropActor"); return
    end
    local now, ends, confirmed, matchedBar, retryLeft, labelUntil = API.Now()
    local byName
    -- Identity belongs to this dispatch only. A later completion or retry
    -- must check the actor again, even for the same unit and cast bar.
    if success and not id and not pull.boss.practice then
        id, npc, guid = KnownCompletion(pull, unit, token, bar, now, actorRead, npc, guid)
        actorRead = id ~= nil
    end
    if deep and success and (id or bossUnits[unit]) then
        -- 错源成功也不能占用同技能去重记录，否则会吞掉紧随其后的本体开读。
        if pull.boss.boss == 1084 and id == 18435 then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            if not (npc == 10184 or not npc and not guid and API.HostileBoss(unit)) or API.ConfirmedDead(unit) then return end
        end
        if pull.boss.boss == 3487 and (id == 1296873 or id == 1296945 or id == 1297966 or id == 1297971) then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            if guid and not npc or not Deep.deepsActor(pull, unit, npc) or API.ConfirmedDead(unit) then
                Count("dropActor")
                return
            end
        end
        if pull.boss.boss == 3488 and id then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            if guid and not npc or not Deep.deepsActor(pull, unit, npc) or API.ConfirmedDead(unit) then
                Count("dropActor")
                return
            end
        end
        Deep.edge(pull, unit, id, id and 3 or 9)
        -- 只拿首领本人的明确成功校正吸引。另一编号和玩家光环都不能重排。
        if pull.boss.boss == 3485 and id == 1292375 then
            if not actorRead then npc, guid = API.NPC(unit) end
            if guid and npc == 259905 and not API.ConfirmedDead(unit) then
                Timeline:Observe(id, now, "success", nil, guid)
            end
            return
        end
        if deep.spiders and id then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            local caster = (id == 1292327 or id == 1292328) and 271308 or 259902
            if deep[caster] or npc and npc ~= caster or id == 1308194 and (guid and not npc or API.ConfirmedDead(unit)) then
                Deep.proof(pull, id, 4, npc)
                Count("dropActor")
                return
            end
        elseif id == 1298801 or id == 1302496 or id == 1302131 or id == 1304518 or id == 1305127 or id == 1293400
            or id == 1295752 or id == 1292989 or id == 1305053 or id == 1302766 or id == 1302770 or id == 1302623
            or id == 1293569 or id == 1305867 or id == 1322304 then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            if npc and npc ~= pull.boss.npc or (id == 1295752 or id == 1292989 or id == 1305053)
                and (guid and not npc or not npc and unit ~= "boss1" and not API.HostileBoss(unit)
                    or API.ConfirmedDead(unit)) then
                Deep.proof(pull, id, 4, npc)
                Count("dropActor")
                return
            end
        end
    end
    if not success and bar and (unit == "boss1" or unit == "target" or unit == "softenemy") then
        pull.lastStartBar = bar
    end
    if not success then
        if cached then
            observed, finish, currentBar = cached, check.readEnd, check.bar
        elseif active == nil then
            observed, finish, currentBar, name, length, active, rawSpell, interruptible = API.Cast(unit, channel, CaptureRead, snapshot)
        end
        if observed and observed ~= id and pull.deep and pull.deep.checkOpening then
            Deep.opposing(pull, unit, event, observed, currentBar, token)
        end
        matchedBar = bar and bar == currentBar
        -- 开读不能来自已确认死亡的单位。收条、成功、未知状态仍沿用各机制自己的判断。
        if not pull.boss.practice and (id or observed or matchedBar) and API.ConfirmedDead(unit) then
            Count("dropActor")
            return
        end
        -- 同条的公开名称只能否定明确冲突。重名、未知名、同一监控的不同编号不作为反证。
        local spell = id or observed
        local named = matchedBar and name and pull.castNames[name]
        if spell and named and named ~= spell and not pull.boss.practice then
            local a, b = pull.casts[spell], pull.casts[named]
            if not (a and b and a[1] and a[1] == b[1]) then
                Count("dropStale")
                return
            end
        end
        if spell and deep and deep.spiders and (spell == 1292327 or spell == 1292328) and deep[271308] then return end
        if not retry and not publicID and matchedBar and observed and observed ~= 22686 and pull.cueRules and pull.cueRules[observed] then
            Deep.cueCast(pull, unit, event, observed, bar, observed, finish, currentBar, interruptible)
        end
        if pull.items.boulder and matchedBar and (spell == 1291080 or spell == 1291107) then
            if Deep.legionConflict(pull, nil, spell, name, length) then CastRoute(pull, 32); return end
            local opposite = pull.latest[spell == 1291080 and 1291107 or 1291080]
            if opposite and token and token == opposite.token and not opposite.done and not opposite.success
                and (not opposite.ends or opposite.ends > now) and opposite.actor then
                if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
                if guid == opposite.actor then Count("dropStale"); return end
            end
        end
        if pull.wild and not pull.wild.closed and not channel then
            local s = pull.wild
            if unit == "target" and s.sequence and (id or observed or name and name ~= "" or not matchedBar) then
                Deep.clearChain(pull)
            end
            -- 只复用本次公开回读。不能拿三秒时长或事后成功倒推一次猛击。
            local chain = s.chain
            if chain and observed == chain.spec.blockCast and unit == "boss1" and not retry
                and (not publicID or publicID == observed) and active and matchedBar and token
                and not s.forms.formDue and length and math.abs(length - chain.spec.blockSpan) <= .2 then
                if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
                if npc == pull.boss.npc and guid and API.Hostile(unit) and not API.ConfirmedDead(unit) then
                    Timeline:ChainBlock(pull, now, finish, guid, bar, token)
                end
            end
            -- 复查已经读到身份、换条或时长冲突，原匿名候选不能再和随后的模型事件配对。
            if retry and s.unit == unit and s.bar == bar and not s.live
                and (id or observed or name and name ~= "" or currentBar and not matchedBar
                    or length and s.span and math.abs(length - s.span) > .35
                    or finish and s.ends and math.abs(finish - s.ends) > .35) then
                Deep.cancelWild(pull, now)
            elseif matchedBar and not (id or observed or name and name ~= "") then
                if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
                if unit == "target" and not retry then Deep.chainStart(pull, now, bar, token, npc, guid, length, finish) end
                Deep.wildRead(pull, unit, token, bar, npc, guid, now, finish, length, retry, snapshot)
            end
        end
        if survey then SurveyCast(pull, event, unit, id, token, bar, guid, observed, currentBar, length, retry) end
        if tetherChannel then
            local conflict = id and id ~= 1270498 or observed and observed ~= 1270498
                or not (id or observed) and name and name ~= "" and pull.castNames[name] ~= 1270498
                or bar and currentBar and bar ~= currentBar or finish and finish <= now
            if conflict then
                if pull.sample and pull.sample.unit == unit then ClearSample(pull) end
                if pull.tetherAt and pull.tetherUnit == unit then CancelTether(pull) end
            elseif pull.sample and pull.sample.unit == unit then
                if id then ClearSample(pull) else SampleEvent(pull, unit, token, bar, observed, event, actorRead, npc, guid) end
            end
        end
        local sample = pull.sample
        local legion = pull.hyjalBars and pull.hyjalBars[unit]
        if legion and bar and legion.bar == bar and currentBar == bar and not channel then
            local spell = observed or name and pull.castNames[name]
            if Deep.legionConflict(pull, legion, spell, name, length) then
                CastRoute(pull, 32)
                Deep.retireHyjal(pull, unit, bar)
                return
            end
            -- 事件编号仍隐藏、回读才公开时，与同条公开开读一样保留已提示的巨石。
            if legion.confirmed and spell == 1291080 and (not finish or finish > now)
                and (not actorRead or guid == legion.guid) then return end
        end
        if legion and legion.bar == bar and (observed or name and name ~= "" or currentBar and currentBar ~= bar
            or finish and finish <= now or legion.expected and length and math.abs(length - 2) > .12) then
            if currentBar and currentBar ~= bar then CastRoute(pull, 4)
            elseif observed ~= 1291080 and name ~= pull.items.boulder.name then CastRoute(pull, 32) end
            Deep.retireHyjal(pull, unit, bar)
        end
        local pending = retry and deep and deep.open[unit]
        if pending and pending.bar == bar and not pending.id and (pending.hint or pending.targetPending)
            and (currentBar and currentBar ~= bar or observed or name and name ~= ""
                or length and pending.length and math.abs(length - pending.length) > .12
                or finish and pending.ends and math.abs(finish - pending.ends) > .35) then
            -- Withdraw before the early stale/unknown-spell exits. A recognized
            -- spell below may replace this cue once, under its own rule.
            -- 复查才公开的同条雪球也沿用已确认的本人提示；条号、时长或终点冲突仍撤销。
            if not (pending.calledUntil and matchedBar and not channel and observed == 1302770
                and (not length or math.abs(length - 1.5) <= .12)
                and Deep.sameCall(pending, unit, guid, token, bar, finish, now)) then
                Deep.retire(pull, pending)
            end
        end
        if sample and pull.boss.boss == 3348 and unit ~= sample.unit and matchedBar and
            (observed and observed ~= sample.id or name and name ~= "" and pull.castNames[name] ~= sample.id)
            and DreamAlias(sample, unit, token, bar, actorRead, npc, guid) then
            ClearSample(pull)
        end
        if sample and unit == sample.unit and bar == sample.bar and not tetherChannel and (currentBar and currentBar ~= bar
            or observed and observed ~= sample.id or name and name ~= "" and pull.castNames[name] ~= sample.id
            or length and math.abs(length - sample.span) > .12
            or finish and math.abs(finish - sample.at - sample.span) > .35) then
            CastRoute(pull, currentBar and currentBar ~= bar and 4 or 32)
            ClearSample(pull)
        end
        if retry and sample and sample.reseenAt and pull.sample == sample and sample.unit == unit and bar == sample.bar then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            if not matchedBar or guid or not ActorMatches(pull, unit, nil, true, npc, guid)
                or observed or name and name ~= "" or now - sample.reseenAt > .5 then
                ClearSample(pull)
            else
                sample.checked = true
            end
        end
        if retry and sample and pull.sample == sample and sample.unit == unit and bar and sample.bar == bar
            and not id and not observed and (not name or name == "") and currentBar == bar and not channel then
            if (pull.items.dispel or sample.tide) and now - sample.at <= .5 then sample.checked = true end
            CheckForecast(pull, sample, now, finish, actorRead, npc, guid)
        end
        if retry and matchedBar and check and check.at and (id or observed) then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            if guid ~= check.guid or guid and not npc
                or not finish and not guid and (bossUnits[unit] and not API.Hostile(unit)
                    or not bossUnits[unit] and API.Level(unit) ~= -1)
                or check.finish and (check.finish <= now or finish and math.abs(check.finish - finish) > .35) then
                Count("dropStale")
                return
            end
            if deep and deep.sonya and not id and (observed == 1292753 or observed == 1292396) then
                Deep.sonyaRecheck(pull, unit, observed, bar, token, guid)
            end
            if not finish then
                retryLeft = RetryRemaining(pull, check, id or observed, name, now)
                if observed == 22686 and pull.boss.boss == 1084 and not channel and now-check.at <= .5 then
                    retryLeft = 1.5 - (now-check.at)
                end
                if pull.wild and not retryLeft and now - check.at <= .5 and not channel and
                    (observed == 1269150 or observed == 1327369) then
                    retryLeft = (observed == 1269150 and 15 or 1) - (now - check.at)
                end
            end
        end
        -- 目标可能比开读迟一帧，结束时间仍不可读。复用已安排的同条回查，仅交给原生文字。
        if retry and matchedBar and active and not channel and not finish and not retryLeft and not id and not observed
            and check and check.at and now >= check.at and now - check.at <= .5 and (not check.finish or check.finish > now)
            and (pull.targetItems or pull.items.fireball) and (not name or name == "") then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            local slot = pull.pierceLabel or pull
            if guid == check.guid and (not slot.namedItem or slot.namedUntil <= now or slot.namedMissing and slot.namedBar == bar) then
                Deep.castLabel(pull, unit, nil, bar, token, now, check.finish, nil, npc, guid, nil, rawSpell)
            end
            return
        end
        if observed and id and observed ~= id or bar and currentBar and bar ~= currentBar
            or finish and finish <= now
            or retry and (not matchedBar or not (finish or retryLeft)) then
            Count("dropStale")
            Trace("castStale", id, channel and 1 or 0)
            return
        end
        local risk = pull.risk
        if not id and observed and (not bar or currentBar ~= bar) then
            Count("dropStale")
            Trace("castStale", nil, channel and 1 or 0)
            return
        end
        if pull.moonWrath then
            local spell = id or observed
            if not retry and not channel and pull.moonWrath[unit] then
                Deep.moonEdge(pull, event, unit, spell, token, bar or currentBar, true)
            end
            local named = not spell and name and pull.castNames[name] == 1306794
            if not channel and (spell == 1306794 and (not retry or check.at)
                or not spell and not retry and matchedBar and (not name or name == "" or named)) then
                if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
                if Deep.moonStart(pull, unit, spell, token, bar or currentBar, retry and check.at or now,
                    finish, length, npc, guid) then return end
            end
            -- 同名的后续伤害不提供开读证据，也不能落入通用名称匹配。
            if spell == 1306794 or named then return end
        end
        if not id and not observed and not pull.boss.practice then
            if Context.capture and not retry and not channel and (not name or name == "")
                and (pull.items.boulder or pull.items.starfall or pull.items.scream)
                and (survey and not bossUnits[unit] or API.HostileBoss(unit)) then
                if not length then CastRoute(pull, 2) end
                if not bar or bar ~= currentBar then CastRoute(pull, 4) end
                if pull.items.boulder and length and math.abs(length - 2) > .12 then CastRoute(pull, 32) end
            end
            local named = name and pull.castNames[name]
            if pull.wild and named == 1327369 and not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            if named == 1298428 and deep and pull.boss.boss == 1084 and not channel and bar and currentBar == bar and finish then
                if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
                if Deep.guardKind(pull, unit, npc) then
                    id = named
                    Trace("castName", id, finish - now, 0)
                    byName = true
                end
            elseif named and bar and currentBar == bar and finish and (unit == "boss1" or API.HostileBoss(unit)
                or pull.wild and named == 1327369 and npc == 256654)
                and (not risk or named ~= risk.id or channel == UniqueChannel(risk)) then
                if risk and named == risk.id and pull.boss.map == 2981 then
                    if not actorRead then npc, guid = API.NPC(unit) end
                    actorRead = true
                    if npc and npc ~= pull.boss.npc then Count("dropActor"); return end
                end
                id = named
                Trace("castName", id, finish - now, channel and 1 or 0)
                byName = true
            elseif risk and channel then
                id = ChannelSignature(pull, unit, bar, currentBar, name, finish, length, now)
            end
            if pull.boss.map == 2981 and not id and not retry and not channel and (not name or name == "")
                and (not (bar or currentBar) or pull.items.souls and not (bar and currentBar)) then
                -- 无条号仅走有额外证据的分支。碎魂等转引导，风等冰阶段复核，尖啸另核窗口。
                StartSample(pull, unit, token, nil, now, finish, length, actorRead, npc, guid)
            end
            if not id and not retry and bar and not named and (not name or name == "")
                and not (deep and deep.sustained)
                and (unit == "boss1" or API.HostileBoss(unit)) then
                if matchedBar and not channel and not actorRead then npc, guid = API.NPC(unit); actorRead = true end
                if Timeline.Candidate and not channel and currentBar == bar then
                    -- 原条已经核过，匿名回声不重新安排复查，也不伪造已确认的施法记录。
                    if sample and pull.sample == sample and (sample.starCue or sample.tideCue or sample.id == 1285990 and sample.checked)
                        and MatchHyjalCue(pull, sample, unit, token, bar, npc, guid, nil, name, finish, length, now) then return end
                    StartSample(pull, unit, token, bar, now, finish, length, actorRead, npc, guid, snapshot)
                    local s = pull.sample
                    if snapshot and s and s.at == now and s.unit == unit and s.bar == bar then
                        -- 尖啸往往在复查前已被打断。只在开场保留同条起止，不据此发声。
                        s.openSurvey = s.survey and pull.boss.boss == 3346 and pull.clockOrigin
                            and now - pull.clockOrigin <= 10
                        if s.id or s.openSurvey then Deep.retainInput(snapshot, s.openSurvey) end
                    end
                end
                -- 同一轮风的专项复核已覆盖当前条和同帧别名，不再排一次通用复查。
                if not pull.windCheck and pull.boss.boss ~= 3340 then
                    Defer(pull, unit, event, nil, bar, now, matchedBar, guid, token, finish)
                end
            end
        end
        if not id and observed and pull.casts[observed] then
            Count("readBack")
            Trace("castRead", observed, retry and 1 or 0)
            if pull.boss.practice then practiceNPC = PracticeCaster(pull, unit, observed) end
        end
        confirmed = observed or publicID or name and pull.castNames[name] == id
        if sample and pull.sample == sample and not channel and (matchedBar or publicID and bar and not currentBar)
            and (id or observed) == sample.id
            and (sample.starCue or sample.tideCue or sample.id == 1285990 and sample.checked) then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            MatchHyjalCue(pull, sample, unit, token, bar, npc, guid, id or observed, name, finish, length, now)
        end
        id, bar, ends = id or observed, bar or currentBar, finish
        if id == 22686 and not publicID and matchedBar and not channel and pull.boss.boss == 1084
            and (observed == id or named == id) and (not finish or finish > now + .2)
            and (not retry or check and check.at and now-check.at <= .5) then
            Deep.cueCast(pull, unit, event, id, bar, id, finish, bar)
        end
        if id and (pull.targetItems and pull.targetItems[id] or pull.iconItem and pull.iconItem.id == id) then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            local known = name and pull.castNames[name]
            if known and known ~= id or TargetConflict(pull, unit, id, bar, token, finish, guid, now) then
                Count("dropStale")
                return
            end
        end
        -- 只接受本场已核实的同号单体读条。匿名时长、多人印记和地面技能不接管个人图标。
        if pull.iconItem and pull.iconItem.targetDebuffs and pull.iconItem.targetDebuffs[id]
            and not channel and active and matchedBar and confirmed == id then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            Deep.iconStart(pull, unit, id, false, bar, token, now, finish, npc, guid, retry)
        end
        if not channel and (pull.targetItems or pull.items.fireball) then
            local labelID = id or matchedBar and name and pull.castNames[name]
            if labelID and pull.targetItems and pull.targetItems[labelID]
                or not id and (matchedBar or not bar and bossUnits[unit]) and active and (not name or name == "") then
                if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
                local _, missing = Deep.castLabel(pull, unit, labelID, bar, token, now, finish, length, npc, guid, rawID, rawSpell)
                if missing and missing > .2 and not retry and matchedBar and not id and pull.boss.boss == 3340
                    and not pull.checkBar and (guid or bossUnits[unit] or observedUnits[unit] == "inPlate") then
                    -- 暮歌匿名条没有机制复查。只补一次点名，不重走开读或校时。
                    Defer(pull, unit, event, nil, bar, now, true, guid, token, finish, nil, pull.namedUntil)
                elseif missing and missing > .2 and not retry and matchedBar and id and confirmed == id
                    and (not pull.checkBar or pull.pierceLabel) and (guid or bossUnits[unit])
                    and HUD.RaidSettings:Read(false).layout.alert.show then
                    labelUntil = now + missing
                end
            end
        end
        if deep and (not id or deep.allowed[id]) then
            if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
            if id == 1292989 and (channel or guid and not npc or not Deep.deepsActor(pull, unit, npc)
                or API.ConfirmedDead(unit)) then
                Count("dropActor")
                return
            end
            if pull.boss.boss == 3488 and id and (guid and not npc or not Deep.deepsActor(pull, unit, npc)
                or API.ConfirmedDead(unit) or channel and id ~= 1295719) then
                Count("dropActor")
                return
            end
            if id == 18392 and pull.items.fireball or id == 18435 and pull.boss.boss == 1084 then
                local dragon = npc == 10184 or not npc and not guid and API.HostileBoss(unit)
                if channel or not dragon or API.ConfirmedDead(unit) then return end
            end
            if deep.sustained and id == deep.sustained.id and (channel or guid and not npc
                or not Deep.deepsActor(pull, unit, npc)) then
                Count("dropActor")
                return
            end
            if id == 1302770 and (guid and not npc or API.ConfirmedDead(unit)) then Count("dropActor"); return end
            if npc and ((id == 1292327 or id == 1292328) and npc ~= 271308
                or (id == 1308194 or id == 1308207) and npc ~= 259902
                or id == 1298428 and npc ~= 267197 or id == 1297517 and npc ~= 10184
                or (id == 1292989 or id == 1305053
                    or id == 1305127 or id == 1304518 or id == 1305867 or id == 1302131 or id == 1302882
                    or id == 1302770 or id == 1302623 or id == 1302766 or id == 1311134
                    or id == 1293400 or id == 1293569 or id == 1322304)
                    and npc ~= pull.boss.npc) then
                Deep.proof(pull, id, 4, npc)
                Count("dropActor")
                return
            end
            if pull.iconItem then
                Deep.iconStart(pull, unit, id or matchedBar and name and pull.castNames[name], channel,
                    bar, token, now, finish or retryLeft and now + retryLeft, npc, guid, retry)
            end
            local opened = Deep.start(pull, unit, id, token, bar, currentBar, channel, retryLeft and check.at or now,
                finish, length, name, npc, guid, retry, snapshot, replacedAt)
            if id == 1292989 and deep.sonya and opened then
                -- 普通名称匹配仍走原来的窗口。首波校时另需明确编号和本次开读的同条终点。
                Timeline:SonyaCast(pull, opened, opened.at, false, not retry and matchedBar and confirmed == id
                    and (not name or not pull.castNames[name] or pull.castNames[name] == id))
                if opened.confirmedOpener and deep.sonya[unit] then deep.sonya[unit].opener = opened end
            end
        end
    end
    if not id then
        Count("dropUnknown")
        if bossUnits[unit] or unit == "target" or unit == "softenemy" then
            Trace("castMiss", nil, success and 2 or channel and 1 or 0, bar and 1 or 0)
        end
        if not retry and pull.boss.practice then Generic(pull, unit, rawID, bar, success, ends and ends - now, now, practiceNPC) end
        Context.ignored = Context.ignored + 1
        return
    end
    local list = id and pull.casts[id]
    if not list then Count("dropSpell"); Context.ignored = Context.ignored + 1; return end
    if id == 1258974 and channel and pull.boss.boss == 3344 then
        if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
        if (guid or npc) and npc ~= pull.boss.npc or API.ConfirmedDead(unit) then
            Count("dropActor")
            return
        end
    end
    local wildActor
    if pull.wild then
        if channel or pull.dead then return end
        if not actorRead then npc, guid = API.NPC(unit); actorRead = true end
        wildActor = Deep.wildSource(pull, unit, id, npc, guid)
        if not wildActor then Count("dropActor"); return end
        local forms = pull.wild.forms
        if forms and success and Deep.beast[id] then
            -- 别名迟到的成功也不能覆盖当前条或复活已中断的形态。
            if token and token == forms.rejectedFormToken or forms.formDue and
                (guid ~= forms.formActor or id ~= forms.formSpell or token and token ~= forms.formToken) then return end
        end
    end
    if pull.sample and (pull.sample.unit == unit and pull.sample.bar == bar
        or pull.sample.hint and pull.sample.id == id and pull.sample.unit ~= unit) then ClearSample(pull) end
    local crystal = id == 1293889 and pull.boss.boss == 3342
    local wake = id == 1270648 and pull.items.wake
    local movement = MovementCast(id)
    if movement and channel then return end
    local boulder = id == 1291080 and pull.items.boulder and not success
    local hurricane = id == 1289129 and pull.boss.boss == 3347
    local phase = pull.phaseSpells and pull.phaseSpells[id]
    local hyjal = pull.boss.map == 2981
    local singleCast = hyjal and (id == 1269546 or id == 1269904 and not pull.wild or id == 1250316 or id == 1263086
        or id == 1270498 and channel or pull.boss.boss == 3340 or id == 1269872)
    if not actorRead and (crystal or wake or boulder or hurricane or phase or singleCast or movement and not success) then
        npc, guid = API.NPC(unit)
        actorRead = true
    end
    local phaseActor = (phase or hurricane or singleCast or crystal or wake)
        and Deep.phaseActor(pull, unit, npc, guid, true)
    -- 出梦会触发团队爆发；无稳定槽的临时目标不能凭一次成功事件开启窗口。
    if (wake or crystal) and not phaseActor then Count("dropActor"); return end
    if hurricane or phase and pull.boss.boss == 3347 then
        -- 飓风和变形分属两位成员。不能把最早看见的任意单位固定成本场来源。
        if npc and npc ~= (hurricane and 250082 or 250084) then Count("dropActor"); return end
        local member
        if hurricane then member = pull.hurricaneActor
        elseif pull.phaseEvidence then member = pull.phaseEvidence.member end
        -- 同一身份类型才可比较。实名成员与匿名槽不能互相否认。
        if not phaseActor or member and member ~= phaseActor and bossUnits[member] == bossUnits[phaseActor] then
            Count("dropActor")
            return
        end
    end
    if singleCast or crystal or wake or phase and pull.boss.boss ~= 3347 then
        if npc and npc ~= pull.boss.npc or not npc and (guid or not (phaseActor or API.HostileBoss(unit))) then
            Count("dropActor")
            return
        end
    end
    -- 公开施法号或同条回读才允许闪电链；完成/中断仅用于观察。非引导技能不接受引导边沿。
    if hyjal and (id == 1269904 and not success and confirmed ~= id
        or channel and (id == 1269546 or id == 1269904 or id == 1291107 or id == 1263086 or id == 1263726)) then return end
    if movement and npc and pull.boss.npc and npc ~= pull.boss.npc then Count("dropActor"); return end
    if phase and pull.boss.boss == 3345 then
        if pull.phaseEvidence and pull.phaseEvidence.away
            and (phaseActor ~= pull.phaseEvidence.away or not API.Hostile(unit)) then return end
        if not success then
            pull.tideAt, pull.tideActor = nil, nil
            if pull.sample then ClearSample(pull) end
        end
    end
    if hurricane and phaseActor then pull.hurricaneActor = phaseActor end
    if hyjal and npc and npc == pull.boss.npc and Context.capture and Context.Witness
        and (singleCast or movement or crystal or wake or wildActor) then
        -- 只记已经核对过本体的目录技能，不把首领引导当作小怪已经出现。
        local item = list[1] or wake or crystal and pull.items.crystal
        if item and item.id == id then Context:Witness("npc", id) end
    end
    if boulder then
        if channel or not FirstThrow(pull, guid, now, unit) then return end
        -- 新一轮明确施法已经接管，旧条的迟到结束不能收起新提醒。
        pull.throwHint = nil
    elseif id == 1291107 and not success and pull.items.avalanche then
        pull.waveHint = nil
    end
    if id == 1293889 and success then pull.thornsDown = true end
    if id == 1270498 and channel then Tether(pull, unit, bar, now, false, token, publicID == id and npc == pull.boss.npc) end
    if pull.boss.practice and (not practiceNPC or not list[1] or list[1].npc ~= practiceNPC) then Count("dropActor"); return end
    local record = pull.latest[id]
    local pooled = pull.risk and pull.risk.id == id and UniqueChannel(pull.risk)
    if pooled and record and record.channel and now - record.at < 12 then
        -- Only one channel per wave. Alias changes cannot move its deadline
        -- or clear a cancellation. Keep the original as well as the current bar.
        if channel and not record.done then
            pull.units[unit], record.bars[unit], record.tokens[unit] = record, bar, token
        end
        Count("dropRepeat")
        Context.duplicates = Context.duplicates + 1
        return
    end
    local same = (success or id ~= 1291080) and SameCast(record, token, bar, now)
    if pull.iconItem and pull.iconItem.personal and id == pull.iconItem.id then
        if success and record and record.start and not record.done and not same then return end
        if not success and deep and EndedTarget(deep, unit, guid, id, bar, token) then return end
        if same and not success and record.success and SameIconCast(bar, token, record.bar, record.token) then return end
    end
    -- 同一个施法令牌也可能跨过短读和引导，收条必须由引导接管。
    if id == 1295719 and channel and record and not record.channel then same = false end
    if same and not success and (id == 18392 or id == 1302770) and record.done
        and bar and record.bars[unit] and bar ~= record.bars[unit] then same = false end
    -- 同一条可能先从别名公开。复查沿用该记录，不能因任务延后或单位令牌不同再次出声。
    if retryLeft and record and record.confirmed and record.at == check.at and record.bar == bar
        and record.actor == guid and not record.bars[unit] and id ~= 1298428 then same = true end
    -- 单首领的星落、大风可同帧从多个单位上报。只合并尚未终止且无冲突的别名；
    -- 每个单位保留自己的令牌，不能让旧别名的中断关闭下一条。
    if movement and record and record.start and not record.done and not record.success then
        local alias = record.tokens and record.tokens[unit]
        if token and alias and token == alias and (not bar or not record.bars[unit] or bar == record.bars[unit])
            or success and bar and record.bars[unit] == bar and not token and pull.units[unit] == record then
            same = true
        elseif not success and not same and not alias and unit ~= record.firstUnit and now == record.at
            -- 同一公开施法者的不同单位可使用不同条号，仅起止都对齐时合并。
            and (not (bar and record.bar and bar ~= record.bar)
                or guid and guid == record.actor and ends and record.ends)
            and not (guid and record.actor and guid ~= record.actor)
            and not (ends and record.ends and math.abs(ends - record.ends) > .12) then
            same = true
        end
    end
    if movement and record and bar and record.bar and bar ~= record.bar and bar ~= record.bars[unit]
        and not (token and token == record.token) then
        if success and not record.done then return end
        if record.done then same = false end
    end
    if (id == 1298428 or id == 1293180) and same and not success then
        local prior = record.nova
        -- 条号和令牌都受限时，已收条的单位再次开读不能被通用的 0.2 秒合并吞掉。
        if prior and (Deep.distinctNova(prior, unit, npc, guid)
            or prior.unit == unit and deep.open[unit] ~= prior
                and not (bar and bar == prior.bar or token and token == prior.token))
            or guid and record.actor and guid ~= record.actor then same = false end
    end
    if success and record and not (token and record.token and token ~= record.token)
        and not (bar and record.bar and bar ~= record.bar)
        and record.ends and math.abs(now - record.ends) < 0.5 then same = true end
    -- 迟到的成功事件不能覆盖仍在等 STOP / INTERRUPTED 的新一轮读条。
    if movement and success and not same and record and record.start and not record.done then return end
    if not same then
        -- 连发火球可能比上条预计终点早几毫秒。仅为已经确认的新条腾出上一条本人提示的位置。
        if id == 18392 and not success and not channel and record and (record.done or record.success)
            and record.shown.fireball and not record.away and record.fireUntil and record.fireUntil > now
            and matchedBar and confirmed == id and bar ~= record.bar and pull.items.fireball then
            Context:Hide(pull.items.fireball)
        end
        if id == 18392 then Deep.withdrawSound(record) end
        record = { id = id, at = retryLeft and check.at or now, token = token, bar = bar, bars = {}, shown = {} }
        pull.latest[id] = record
    end
    if not success then
        if record.done or movement and record.success then return end
        pull.units[unit], record.bars[unit] = record, bar
        record.channel, record.ends = channel, ends or record.ends
        if id == 18392 or id == 1302770 then record.targetUnit = unit end
        if id == 18392 and not channel and bar and matchedBar and confirmed == id
            and (not record.fireUnit or bossUnits[unit] and not bossUnits[record.fireUnit]) then
            record.fireUnit = unit
            record.fireUntil = record.fireUntil or ends or record.at + 3
        end
        if pooled and channel then
            record.firstUnit, record.tokens = unit, { [unit] = token }
        elseif movement then
            record.firstUnit = record.firstUnit or unit
            record.actor = record.actor or guid
            if token then
                record.tokens = record.tokens or {}
                record.tokens[unit] = token
            end
        end
        if confirmed and not channel and not pull.boss.practice
            and (bar or token and (pull.wild or id == 1295752 or id == 1292989 or id == 1305053)) then
            if not actorRead then npc, guid = API.NPC(unit) end
            record.confirmed, record.actor, record.confirmedUnit = true, guid, unit
        end
    end
    if labelUntil and (not record.start or pull.pierceLabel and record.targetChecked) then
        Defer(pull, unit, event, id, bar, now, true, guid, token, ends, record, labelUntil)
    end
    local edge = success and "success" or (channel and "channel" or "start")
    local observedEdge = channel and "observedChannel" or edge
    if not record[observedEdge] then
        if Context.capture and Context.Witness and byName then
            local timer = Timeline.pull == pull and Timeline.byID and Timeline.byID[id]
            local target = list[1] or timer and timer[1] and timer[1].spec
            if target and target.id then Context:Witness("name", target.id, list[1] and 1 or 2) end
        end
        if snapshot and channel and pooled and hyjal then Deep.retainInput(snapshot) end
        Trace(edge, id, ends and ends - now, bar and 1 or 0)
        if survey and id == 1270498 and channel and Context.SampleSignal then
            Context:SampleSignal("phase", unit, id, guid)
        end
        if success and pull.boss.boss == 1084 and not record.start then Deep.dragonSuccess(pull, unit, id, now) end
        if phase and phaseActor then
            if pull.sample and pull.sample.id == 1285990 and (id == 1294270 and success or id == 1288961) then
                ClearSample(pull)
            end
            -- 公开入梦只拿开读与同首领模型配对。时间或条号隐藏不否定公开编号。
            if id ~= 1270643 or success or edge == "start" and (not ends or math.abs(ends - now - 5) < .4) then
                Timeline:Phase(pull, edge, id, now, phaseActor)
            end
        end
        if pull.wild and id == 1269150 then
            Deep.wildCast(pull, unit, id, token, bar, wildActor, retry and check.at or now, ends, success)
        elseif deep and id == 1293400 and pull.boss.boss == 3483 then
            if success then
                record.shown.tears = true
                Deep.tears(pull, now, false)
            end
        elseif deep and id == 1302766 and success and pull.boss.boss == 3491 then
            -- The precursor calibrates the launch only. It has no personal target.
            deep.tossAt = now
            Timeline:Observe(1302770, now, "start")
        elseif pull.wild then
            local forms = pull.wild.forms
            if forms and Deep.beast[id] and not success and not retry and unit == "boss1" and matchedBar
                and token and npc == pull.boss.npc and guid and active and observed == id
                and (not publicID or publicID == id) and length and ends and forms.spec.formCast
                and math.abs(length - forms.spec.formCast) <= .2 and math.abs(ends - now - forms.spec.formCast) <= .2 then
                Timeline:BeastStart(pull, id, now, guid, bar, token)
            end
            if success then
                local actor = (id == 1327369 and npc == 256654 or id ~= 1327369 and npc == pull.boss.npc) and guid
                Deep.wildHit(pull, id, now, edge, nil, actor or nil)
            end
        elseif id == 1258572 and success or id == 1258974 and channel then
            local source = (success and publicID == id or channel and matchedBar and confirmed == id)
                and RotActor(pull, unit, actorRead, npc, guid)
            if channel and source then record.rotActor = source
            elseif channel and matchedBar and not pull.legacy77 and not pull.legacyField then
                record.fieldRotUnit, record.fieldRotGuid = unit, guid
                Count("fieldRotObserved")
            end
            Timeline:Observe(id, retryLeft and check.at or now, edge, ends, source)
        else
            local blessing = id == 1272794 and success and publicID == id and npc == pull.boss.npc and guid
            if blessing and pull.boss.boss == 3340 and Timeline.pull == pull and pull.clockOrigin
                and now >= pull.clockOrigin + 20 and not (pull.dead or pull.recovered or pull.previousPlans or pull.legacyTimeline
                    or API.ConfirmedDead(unit)) then
                if not pull.shotBlessingAt then
                    pull.shotBlessingAt, pull.shotActor = now, guid
                    if snapshot then Deep.retainInput(snapshot, true) end
                elseif pull.shotActor ~= guid or now - pull.shotBlessingAt > 2 then
                    -- 同一过场的别名不移动起点。来源或阶段冲突时放弃首轮，等实际开读。
                    pull.shotActor = nil
                end
            elseif (id == 1272758 or id == 1272771) and pull.shotActor then
                pull.shotActor = nil
            end
            -- 同条复查已有公开终点时也沿用开读时刻，不能把复查延迟计入下一轮。
            local timed = retry and matchedBar and check and check.at and finish and edge == "start"
                and (id == 1263726 or id == 1291080 or id == 1291107 or id == 1302131
                    or id == 1293569 or id == 1302623 or id == 18435)
            Timeline:Observe(id, (retryLeft or timed) and check.at or now, edge, ends,
                blessing or matchedBar and confirmed == id and npc == pull.boss.npc and record.confirmed and record.actor)
        end
        record[observedEdge] = true
        if success and id == 1292989 and deep and deep.sonya then Deep.veilImpact(pull, now) end
        if deep and id == 1304518 and success and not pull.dead and not record.done
            and (not deep.moveAt or now - deep.moveAt >= 3) then
            local item = pull.items.attunement
            deep.moveAt = now
            if item and pull.display[item] then
                Context:Emit(item, "moveHint", 2.5, true)
                if Context.capture and Context.Witness then Context:Witness("attuneMove", item.id) end
            end
        end
    end
    if movement and success and same and pull.units[unit] == record then
        OnFinish(pull, unit, id, token, bar, now, false, false)
    end
    for _, item in ipairs(list) do
        local onSuccess = item.edge == "success"
        local qualifies = onSuccess and success or not onSuccess and not success
        if practiceNPC and item.testTargetAura and (pull.boss.practiceBuffs[pull.encounter] ~= item
            or pull.signals[item.key]) then qualifies = false end
        if (item.key == "putrefaction" or item.edge == "channel") and not channel then qualifies = false end
        if qualifies and deep and (id == 1298428 or id == 1293180) then
            Deep.publicNova(pull, unit, record, now, item)
            qualifies = false
        end
        local targetOnly
        if qualifies and id == 1292989 and deep and deep.veilImpact and now - deep.veilImpact < 22 then
            qualifies = false
        end
        if qualifies and not record.shown[item.key] and item.personal then
            if pull.dead or not Context:Observes(item) or channel then return end
            local mine, known, targetName = API.TargetsPlayer(unit)
            if Context.capture then Deep.targetResult(item, mine, known, now) end
            if mine and Deep.disputedTarget(pull, unit, id, bar, token, guid, now) then
                if Context.capture and Context.Decision then Context:Decision(item, "targetDispute", now) end
                -- 复用目标迟到的唯一一次补查，矛盾未解除时不占本条去重。
                if not retry and (unit == "boss1" or API.HostileBoss(unit)) then
                    Defer(pull, unit, event, id, bar, now, matchedBar and confirmed == id, guid, token, ends, record)
                end
                return
            end
            qualifies = mine
            if Context.capture and Context.Witness and mine then Context:Witness("mine", item.id) end
            if deep and id == 1302770 then
                local current = deep.open[unit]
                if current and current.id == id and current.calledUntil then
                    if mine then current.snowAway = nil else Deep.snowAway(pull, current, item) end
                end
                if snapshot and known then snapshot[7] = mine and 1 or 0 end
                Deep.sample(pull, id, "target", mine and 1 or known and 0 or -1, retry and 1 or 0, 0)
            end
            local named
            if mine and pull.display[item] and HUD.RaidSettings:Visual(item, false).targetMode == "all" then
                targetOnly = Deep.target(pull, item, unit, bar, token, now, ends and ends - now or retryLeft or item.duration,
                    targetName, true, nil, nil, true, guid, ends)
            elseif mine and pull.namedItem == item then Deep.clearTarget(pull)
            elseif not mine and item.castTarget then
                named = Deep.target(pull, item, unit, bar, token, now, ends and ends - now or retryLeft or item.duration,
                    targetName, true, nil, nil, nil, guid, ends)
            end
            if id == 18392 and snapshot and known then snapshot[7] = mine and 1 or 0 end
            Trace("target", id, mine and 1 or known and 0 or -1)
            -- 能画受限姓名不代表已确认本人。语音复查独立于点名显示和避重。
            if not known and not retry and not success and bar and (unit == "boss1" or API.HostileBoss(unit)) then
                Defer(pull, unit, event, id, bar, now, matchedBar and confirmed == id, guid, token, ends, record)
            elseif not known and retry and id == 18392 and record.fireUnit == unit and record.targetChecked
                and matchedBar and observed == id and now < record.at + .45 and record.fireUntil > record.at + .7
                and YUI.Monitor:ScheduleTask(pull, "raid.fire-target", record.at + .45, Deep.lateFire) then
                pull.lateFire = record
            elseif known and pull.checkBar and pull.checkData.targetRecord == record then ClearCheck(pull) end
            if deep and id == 1302770 and not known and not named and (retry or not pull.checkBar) then
                Deep.snowHint(pull, now, ends and ends - now or retryLeft or item.duration)
            end
        end
        if qualifies and deep and deep.calls and deep.calls[item] then
            local called = deep.calls[item]
            if item == pull.items.cocoon and now <= called.calledUntil
                or Deep.sameCall(called, unit, guid, token, bar, ends, now) then
                local current = deep.open[unit]
                if current and current ~= called and current.id == id then current.priorCall = called end
                -- 公开身份迟到仍校时。雪球重新确认本人后才接回画面，整条只喊一次。
                if not record.shown[item.key] and item ~= pull.items.cocoon
                    and not deep.hints[item] and now < called.calledUntil then
                    Context:Emit(item, "cast", called.calledUntil - now, true)
                end
                record.shown[item.key], qualifies = true, false
            end
        end
        if qualifies and not record.shown[item.key] then
            record.shown[item.key] = true
            if item.key == "putrefaction" then
                local first = pull.signals.putrefaction
                if first and now - first < 12 then ends = math.min(ends or first + 8, first + 8) end
            end
            local duration = ends and ends > now and ends - now or retryLeft or item.duration
            if id == 1295719 and not channel then
                duration = item.duration + (ends and ends > now and ends - now or retryLeft or .5)
            end
            if channel and duration then
                record.ends = now + duration
                if item.impactDelay then duration = duration + item.impactDelay end
            end
            local evidence = id == 1298801 and 1 or id == 1302496 and 2 or nil
            local warned = id == 1322304 and edge == "start" and Timeline:BreakerWarned(pull, retryLeft and check.at or now) == true
            if id == 1302882 and channel and item == pull.items.squall then
                Deep.cancelSquall(pull)
                warned = pull.squallSpoken and now - pull.squallSpoken < 12 and Deep.keepAdvance(pull.squallTicket)
                pull.squallSpoken, pull.squallTicket = nil, nil
                if not pull.dead and not retry and API.HostileBoss(unit) then
                    local source, actor = API.NPC(unit)
                    record.squallStart = (not source or source == pull.boss.npc)
                        and (not length or math.abs(length - 10) <= .35)
                    record.squallUnit, record.squallActor = unit, actor
                end
            end
            local sent = Signal(pull, item, "cast", duration, now, warned, evidence, targetOnly)
            -- 新条明确再次点本人时仍需显示，短间隔去重只压住重复语音。
            if not sent and item.personal and item.castTarget and not targetOnly and pull.display[item]
                and not same and bar and matchedBar and confirmed == id then
                Context:Emit(item, "cast", duration, true)
            end
        end
    end
    if same then Count("dropRepeat"); Context.duplicates = Context.duplicates + 1 end
end

local function CheckAura(pull, observer, unit, actor, burstUpdate)
    local item = observer.item
    local selfAura = observer.personal
    if selfAura and VisualKind(item) == "aura" then return end
    local present, expiry, stacks, instance, _, reason = ReadAura(unit, observer.ids)
    if burstUpdate and present == nil and not reason and not pull.legacy81 and (item == pull.items.crystal or item == pull.items.wake) then
        local gain = Deep.summitAdded(burstUpdate, item.id, pull.boss.npc)
        if gain then
            present, expiry, instance = true, API.Number(gain.expirationTime), API.Number(gain.auraInstanceID)
        elseif observer.present and observer.instance and actor == observer.actor
            and Deep.readable(burstUpdate) and API.Public(burstUpdate.isFullUpdate) == false then
            -- 只用同一本体明确移除的原实例撤状态，受限查询和全量刷新不等于移除。
            local removed = Deep.readable(burstUpdate.removedAuraInstanceIDs)
            if removed then
                for i = 1, #removed do
                    if API.Number(removed[i]) == observer.instance then present = false; break end
                end
            end
        end
    end
    if selfAura and pull.gainSpells then Context:ObserveGain(pull, item.id, present, pull.attaching) end
    local soul = selfAura and item == pull.items.soul
    -- 身份已知但剩余时间受限时，同样交给原生图标，不能从发现时刻重算五秒。
    if soul and present and not (expiry and expiry > 0) then present = nil end
    if soul and HUD.RaidView and HUD.RaidView.SetSoulPresence then
        HUD.RaidView:SetSoulPresence(present)
    end
    if present == nil then
        if not observer.unknown then
            Trace("auraMiss", item.id, selfAura and 1 or 0)
            -- 共享槽不能延续个人点名。保留原截止时间，未知不记作移除。
            if soul and observer.present then Context:Hide(item) end
        end
        observer.unknown = true
        return
    end
    local resume = soul and observer.unknown
    observer.unknown = nil
    if item.stacks and present then
        if not stacks then return end
        present = stacks >= item.stacks
    end
    local burst = item == pull.items.wake or item == pull.items.crystal
    local now
    if present and not selfAura and API.ConfirmedDead(unit) then return end
    if present and (soul or burst or not selfAura) and expiry and expiry > 0 then
        now = API.Now()
        if expiry <= now then present = false end
    end
    -- 同一首领可能先由目标命中，再由 boss1 报告移除。跨单位必须核对公开身份。
    if not present and observer.unit ~= unit and not (burst and actor and actor == observer.actor) then return end
    local same = present and observer.present and (not instance or observer.instance == instance
        or soul and not observer.instance)
    if same then
        if not soul then return end
        -- 补齐刚公开的身份或更短的截止时间，不把恢复可读记成新一轮。
        if instance and not observer.instance then observer.instance = instance end
        if expiry and expiry > 0 and expiry < observer.ends then
            observer.ends = expiry
        elseif not resume then return end
        local left = observer.ends - (now or API.Now())
        if left > 0 and pull.display[item] and HUD.RaidView then HUD.RaidView:Show(item, item.kind, left) end
        return
    end
    now = now or API.Now()
    if present then
        local seconds = expiry and expiry > now and expiry - now or item.duration
        if soul then
            seconds = math.min(seconds, item.duration)
            expiry = now + seconds
        end
        Trace("auraOn", item.id, expiry and expiry - now, selfAura and 1 or 0)
        if item.key == "crystal" then pull.thornsDown = true end
        if burst then
            observer.actor = actor
            if Context.capture and Context.Witness then
                if actor == "boss1" then Context:Witness("slot", item.id)
                elseif actor then Context:Witness("npc", item.id) end
            end
            Timeline:Phase(pull, "bossAura", item.id, now, actor)
        end
        observer.unit, observer.ends, observer.instance, observer.at = unit, expiry, instance, now
        Signal(pull, item, selfAura and "aura" or "bossAura", seconds, now, selfAura)
        if not selfAura then
            local source = item.id == 1258974 and RotActor(pull, unit)
            if item.id == 1258974 then observer.actor = source end
            Timeline:Observe(item.id, now, "auraAdded", expiry, source or nil)
        end
    elseif observer.present then
        Trace("auraOff", item.id, now - observer.at, selfAura and 1 or 0)
        if item.id == 1258974 and not selfAura and observer.actor and observer.actor == RotActor(pull, unit) then
            Timeline:RotReleased(pull, observer.actor, observer.at, now, observer.ends)
        end
        if item == pull.items.wake then CancelWakeVoice(pull) end
        if not resume then Context:Hide(item) end
        observer.unit, observer.ends, observer.instance, observer.actor = nil, nil, nil, nil
    end
    observer.present = present
end

local function TankRoute(obs, code, index, reason)
    local c = Context.capture
    if c and Context.RecordTankRoute then
        local slot = obs.slots[index]
        if slot.route ~= code then
            slot.route = code
            pcall(Context.RecordTankRoute, Context, obs.item, code, index, slot.token, nil, reason)
        end
    end
end
local function TankHost(obs, token, index)
    local view = HUD.RaidView
    if view and view.SetTankFallback then return view:SetTankFallback(obs.item, token, index) end
    return 16
end

function Context:ClearTank(obs, reason, index)
    for i = index or 1, index or 2 do
        local slot = obs.slots[i]
        local token = slot.token
        if token then
            if slot.unknown then TankHost(obs, nil, i) end
            if obs.seen[token] then
                obs.seen[token] = nil
                if not slot.unknown then self:Hide(obs.item, i) end
            end
        end
        if reason and (token or i == 1) then TankRoute(obs, reason, i) end
        slot.token, slot.unknown, slot.identity, slot.expiry, slot.count = nil, nil, nil, nil, nil
        slot.reviveUnit, slot.retryAt = nil, nil
        if token then slot.route = nil end
    end
end

-- 战复可能先于身份或可见性恢复。下一次血量允许立即复核，持续不可读时限频。
local function RetryRevive(slot, unit)
    slot.reviveUnit = unit
    slot.retryAt = slot.retryAt and API.Now() + .12 or 0
end

local function CheckTank(pull, obs, slot, unit, healthOnly, update)
    local index = slot.tankSlot
    local auraEvent = unit and not healthOnly and obs.health1 and slot.token
    unit = unit or slot.token
    -- 死亡与光环移除可能乱序。普通血量变化只读死亡标志，战复时才重新验证职责和光环。
    if obs.health1 then
        if API.ConfirmedDead(unit) then
            if slot.token then
                if Context.capture and Context.Decision then Context:Decision(obs.item, "tankLost") end
                TankRoute(obs, 32, index, "dead")
                Context:ClearTank(obs, nil, index)
            end
            slot.reviveUnit, slot.retryAt = unit, nil
            return
        end
        if healthOnly and (slot.reviveUnit ~= unit or slot.retryAt and API.Now() < slot.retryAt) then return end
    end
    if not API.IsOtherTank(unit) then
        local reviving = slot.reviveUnit == unit
        if slot.token then Context:ClearTank(obs, 32, index) end
        if reviving then RetryRevive(slot, unit) end
        return
    end
    if not slot.token then
        slot.token = unit
        slot.identity = API.PeerIdentity and API.PeerIdentity(unit)
    end
    local item = obs.item
    local present, expiry, count, key, _, why = ReadAura(unit, item.ids)
    if slot.reviveUnit then
        if slot.reviveUnit == unit and why == "notVisible" then RetryRevive(slot, unit)
        else
            if slot.reviveUnit == unit and present ~= nil and Context.capture and Context.Decision then
                Context:Decision(item, "tankReturn")
            end
            slot.reviveUnit, slot.retryAt = nil, nil
        end
    end
    if why and item.id == 1303673 and pull.deep then Deep.aura(pull, unit, item.id, -1) end
    local previous = obs.seen[unit]
    local now = present and expiry and expiry > 0 and API.Now()
    if now and expiry <= now then present = false end
    -- 整栏刷新或名单变动时，同槽新人也可能有完全相同的实例、层数和到期点。
    -- 普通增量仍走快速路径，不为未变化的光环额外查询身份。
    local unchanged = present and previous and not slot.unknown and (not key or key == previous)
        and expiry == slot.expiry and count == slot.count
    if unchanged and not (auraEvent and (Context.room and Context.room.rosterPending
        or Deep.readable(update) and API.Public(update.isFullUpdate) == true)) then return end
    if auraEvent and (present or present == nil and not slot.unknown) and API.PeerIdentity then
        local identity = API.PeerIdentity(unit)
        if identity and slot.identity and identity ~= slot.identity then
            if Context.capture and Context.Decision then Context:Decision(item, "tankChanged") end
            Context:ClearTank(obs, nil, index)
            slot.token, previous, unchanged = unit, nil, false
        end
        if identity then slot.identity = identity end
    end
    if unchanged then return end
    if present == nil then
        -- 未知不代表移除。只撤下这一位的公开图标，保留实例去重。
        if previous and not slot.unknown then Context:Hide(item, index) end
        if not slot.unknown and Context.capture and Context.Decision then Context:Decision(item, "guarded") end
        slot.unknown = why or true
        if why == "notVisible" then
            TankHost(obs, nil, index)
            TankRoute(obs, 64, index)
        elseif obs.aura then
            TankRoute(obs, TankHost(obs, unit, index), index)
        else
            TankRoute(obs, 128, index)
        end
        return
    end
    local resume = slot.unknown
    if resume then TankHost(obs, nil, index); slot.unknown = nil end
    if not present then
        if previous then
            obs.seen[unit], slot.expiry, slot.count = nil, nil, nil
            if not resume then Context:Hide(item, index) end
        end
        TankRoute(obs, 2, index)
        return
    end
    TankRoute(obs, 1, index)
    slot.expiry, slot.count = expiry, count
    local duration = now and expiry - now or nil
    if not previous or key and key ~= previous then
        obs.seen[unit] = key or true
        if Context.capture and Context.Decision then Context:Decision(item, "tankSeen") end
        if Context.capture and Context.Witness then Context:Witness("peer", item.id) end
        if pull == Context.pull then Context:Emit(item, "derived", duration, true, nil, nil, index) end
    elseif HUD.RaidView then
        HUD.RaidView:Show(item, item.kind, duration, slot)
    end
end
local function TankHealth(pull, _, rawUnit)
    if pull ~= Context.pull then return end
    local obs, unit = pull.swapObserver, API.Public(rawUnit)
    if not unit or not obs.enabled then return end
    local index = unit == obs.health1 and 1 or unit == obs.health2 and 2
    if index then CheckTank(pull, obs, obs.slots[index], unit, true) end
end
-- Sample at attachment and after an actual context change. Subsequent
-- notifications reuse the same verdict for capture, display and fallback.
function Context:RefreshTank(pull, rosterOnly)
    local obs, snapshot = pull.swapObserver, self.snapshot
    local tanks = snapshot.otherTanks
    local view = VisualKind(obs.item)
    local profile = HUD.RaidSettings and HUD.RaidSettings.Read and HUD.RaidSettings:Read(false)
    local layout = profile and profile.layout and profile.layout[view]
    obs.enabled = not pull.dead and snapshot.role == "T" and pull.display[obs.item]
        and (not layout or layout.show) and #tanks > 0
    -- 所有换坦项都要处理没有伴随光环变化的死亡和战复。只绑定名单里的两位坦克。
    if self.WatchTankHealth then
        self:WatchTankHealth(pull, TankHealth)
    end
    if not obs.enabled then
        self:ClearTank(obs, snapshot.role == "T" and #tanks == 0 and 32 or 128)
        return
    end
    -- 先释放旧绑定，再读取新名单。两个位置互换时不能误清另一人的新实例。
    local aura = view == "aura"
    for i = 1, 2 do
        local slot, token = obs.slots[i], tanks[i]
        local identity = token and API.PeerIdentity and API.PeerIdentity(token)
        local same = token and slot.token == token and identity and identity == slot.identity and obs.aura == aura
        local prior = slot.token or slot.reviveUnit
        if prior and (prior ~= token or obs.aura ~= aura
            or identity and slot.identity and slot.identity ~= identity) then self:ClearTank(obs, nil, i) end
        slot.token, slot.identity = token, identity or slot.identity
        slot.check = token and not (rosterOnly and same and slot.unknown ~= "notVisible")
    end
    obs.aura = aura
    for i = 1, 2 do
        local slot = obs.slots[i]
        if slot.check then CheckTank(pull, obs, slot)
        elseif slot.token and obs.health1 then CheckTank(pull, obs, slot, nil, true) end
    end
end

local function CheckPeers(pull, unit, rescueIdentity, update)
    for _, obs in ipairs(pull.peerAuras) do
        local item = obs.item
        if item.source == "otherTank" then
            if obs.enabled and not rescueIdentity then
                for i = 1, 2 do
                    local slot = obs.slots[i]
                    -- 身份短暂不可读会撤下绑定。名单只用于定位，恢复前仍须实时核对双方职责和身份。
                    if unit == slot.token or not slot.token and unit == Context.snapshot.otherTanks[i] then
                        CheckTank(pull, obs, slot, unit, nil, update)
                        break
                    end
                end
            end
        else
            local wants = Context:Observes(item)
            local collect = pull.deep and pull.deep.collect and Context.capture
            if (wants or collect or pull.playerSamples and Context.capture and item.key == "rescue") and API.IsPeer(unit) then
                if not wants and (collect or obs.nextStudy) then
                    local now = API.Now()
                    -- 只有未启用救人提醒的专项采样限流。启用后即使同刻切换也立即查。
                    local after = collect and pull.deep.lastPeer or obs.nextStudy
                    if now < (after[unit] or 0) then return end
                    after[unit] = now + (collect and .35 or .75)
                end
                local present, expiry, _, key, _, reason, span = ReadAura(unit, item.peerAuraIDs or item.ids, item.boss == 3348)
                local added
                if present == nil and not reason and wants and item.id == 1301177 then
                    added = Deep.waterAdded(update)
                    if added then
                        present, key = true, API.Number(added.auraInstanceID)
                    end
                elseif item.boss == 3348 and item.id == 1271000 and wants and present == nil and not reason and not pull.legacy81 then
                    local gain = Deep.summitAdded(update, item.id, pull.boss.npc)
                    local units = YUI.API.Unit
                    if gain and units and units.GetAssistTargetState and units.GetAssistTargetState(unit) == true then
                        added, present, key = gain, true, API.Number(gain.auraInstanceID)
                        expiry, span = API.Number(gain.expirationTime), API.Number(gain.duration)
                    end
                end
                if collect and reason then Deep.aura(pull,unit,item.id,-1) end
                if not present and item.key == "rescue" and Context.capture and Context.Decision then
                    Context:Decision(item, present == nil and "rescueBlocked" or "rescueAbsent")
                end
                if present and item.key == "rescue" and API.ConfirmedDead(unit) then
                    if Context.capture and Context.Decision then Context:Decision(item, "invalidTarget") end
                    return
                end
                local actor
                if present and wants and obs.actors and API.PeerIdentity then
                    actor = rescueIdentity or API.PeerIdentity(unit)
                    if actor and actor == API.PeerIdentity("player") then
                        if Context.capture and Context.Decision then Context:Decision(item, "rescueSelf") end
                        return
                    end
                    Deep.resetRescuePeer(pull, obs, unit, actor)
                    if actor then obs.actors[unit] = actor end
                end
                if present and wants and (not obs.seen[unit] or key and key ~= obs.seen[unit] or added and not key) then
                    local now = API.Now()
                    if expiry and expiry > 0 and expiry <= now then return end
                    obs.seen[unit] = key or true
                    -- 可读的旧荆棘不应在重载或更换成员后抢占苏醒音。未知时长不视为旧效果。
                    if item.boss == 3348 and span and span > 0 and expiry and expiry > 0 then
                        local applied = expiry - span
                        if now - applied > item.dedupe or pull.clockOrigin and applied < pull.clockOrigin - .2 then
                            if Context.capture and Context.Decision then Context:Decision(item, "staleAura", now) end
                            return
                        end
                    end
                    if Context.capture and Context.Witness then Context:Witness("peer", item.id, added and 2 or nil) end
                    if pull.deep and pull.deep.water and item == pull.items.rescue then
                        Deep.rescue(pull, unit, false, actor)
                    else
                        if Context.capture and Context.Decision then Context:Decision(item, "peerAura", now) end
                        Signal(pull, item, "derived", item.duration, now, false)
                    end
                elseif present == false then
                    obs.seen[unit] = nil
                    if obs.actors and not (pull.deep and pull.deep.water) then obs.actors[unit] = nil end
                end
            end
        end
    end
end

-- 只复核已经命中过的队伍槽。身份暂时不可读时保留原先去重，确认换人才重新判断。
function Context:RefreshRescuePeers(pull)
    local obs = pull.rescueObserver
    for unit in pairs(obs.actors) do
        local current = API.PeerIdentity(unit)
        if Deep.resetRescuePeer(pull, obs, unit, current) then
            CheckPeers(pull, unit, current)
        end
    end
end

-- 匿名锚点只接受同一首领槽上连续的可读有→无。换目标、身份变化或中间不可读均断链。
local function CheckAnchors(pull, unit, actor, guid)
    for _, obs in ipairs(pull.auraAnchors) do
        if not obs.done then
            if obs.seen[unit] ~= actor then obs.seen[unit] = nil end
            if actor then
                local present = ReadAura(unit, obs.ids)
                if present then
                    obs.seen[unit] = actor
                elseif present == nil and not guid then
                    obs.seen[unit] = nil
                elseif present == false and obs.seen[unit] then
                    pull.thornsDown = true
                    if pull.castSurvey and Context.SampleSignal then
                        Context:SampleSignal("phase", unit, obs.ids[1], guid)
                    end
                    if guid then
                        Timeline:Observe(obs.ids[1], API.Now(), "auraRemoved")
                    else
                        Timeline:Phase(pull, "slotRemoved", obs.ids[1], API.Now(), actor)
                    end
                    obs.done = true
                end
            end
        end
    end
end

-- The personal alert remains native. Sample only public presence transitions
-- during a capture. Failure to read the aura never constitutes removal.
local function SampleFungus(pull, present, expiry, now)
    if present == nil then
        if not pull.fungusUnknown then Trace("auraMiss", pull.fungusIDs[1], 1) end
        pull.fungusUnknown, pull.sampleAfter = true, now + 1
        return
    end
    pull.fungusUnknown, pull.sampleAfter = nil, nil
    if present ~= pull.fungusPresent then
        if present or pull.fungusPresent then
            Trace(present and "auraOn" or "auraOff", pull.fungusIDs[1],
                present and expiry and expiry - now or not present and pull.fungusAt and now - pull.fungusAt or nil, 1)
        end
        pull.fungusPresent, pull.fungusAt = present, now
    end
end

-- One producer per player spell. The public view delivers its own result
-- synchronously, regardless of listener order. Never cache by time or frame.
function Context:ObservePlayerAura(pull, obs)
    if pull ~= self.pull or pull.dead then return end
    local present, expiry
    if obs and not obs.unknown then
        present, expiry = obs.present, obs.ends
    end
    if pull.fungusIDs and self.capture then
        local now = API.Now()
        if not obs then
            if pull.sampleAfter and now < pull.sampleAfter then return end
            present, expiry = ReadAura("player", pull.fungusIDs)
        end
        SampleFungus(pull, present, expiry, now)
    end
end

-- Only gain edges after a known absence are evidence. A profile refresh,
-- a hidden aura or attaching mid-fight never creates a gain.
local gainSpells = { [3341]={ [1271351]=true, [1271352]=true }, [3348]={ [1270810]=true } }
local playerSamples = {
    [3346]={{1289435},{1289434}}, [3341]={{1271351},{1271352},{1271414},{1294914}},
    [3344]={{1258572}}, [3348]={{1315237},{1270810}}, [3339]={{1313330},{1291383}},
    [3349]={{1269603}},
}
local gainOnly = { [3341]={{1271351},{1271352}}, [3348]={{1270810}}, [3490]={{1293002}} }

function Context:ObserveGain(pull, id, present, initial)
    if pull ~= self.pull or pull.dead or not pull.gainSpells or not pull.gainSpells[id] then return end
    local old = pull.gains[id]
    pull.gains[id] = present
    if not initial and old == false and present == true then
        if pull.boss.boss == 3488 then
            Timeline:Observe(1296016, API.Now(), "success")
        elseif pull.boss.boss == 3487 and id == 1295651 then
            Timeline:Observe(id, API.Now(), "auraAdded")
        elseif pull.boss.boss == 3490 and id == 1293002 then
            if self.capture and self.Witness then self:Witness("self", pull.items.veil.id, 2) end
            Deep.veilImpact(pull, API.Now())
        else
            if id == 1270810 and pull.cueLast and API.UsesMana("player") then
                Deep.cueCall(pull, pull.items.dream, API.Now(), 4, 11)
            end
            Timeline:Phase(pull, "gain", id, API.Now())
        end
    end
end

local function ObservePlayer(pull, initial)
    local view = HUD.RaidView
    for _, ids in ipairs(pull.playerSamples) do
        local id = ids[1]
        if not pull.personalReads[id] then
            local obs = view and view.PlayerAuraSource and view:PlayerAuraSource(Context.snapshot, id, ids)
            if not obs then
                local present = ReadAura("player", ids)
                if pull.gainSpells then Context:ObserveGain(pull, id, present, initial) end
            elseif initial and pull.gainSpells and not obs.unknown then
                Context:ObserveGain(pull, id, obs.present, true)
            end
        end
    end
end

local bearAura, catAura = {1289137}, {1289136}
-- 只看本场首领槽。形态光环可能比模型事件晚到，持续存在或刷新不重开计时。
local function FormGain(pull, unit)
    local state = pull.phaseEvidence
    if state and bossUnits[state.member] and state.member ~= unit then return end
    local npc, guid = API.NPC(unit)
    if npc and npc ~= 250084 or API.ConfirmedDead(unit) then return end
    if state and state.member and state.member ~= (guid or unit) then return end
    -- 当前形态仍在时只查一次。切换瞬间两种光环重叠也不会来回重开。
    local current = state and state.form
    local cat = current == 1289136 and ReadAura(unit, catAura)
    if cat then return end
    local bear = ReadAura(unit, bearAura)
    if bear and current == 1289137 then return end
    local form = bear and 1289137 or current ~= 1289136 and ReadAura(unit, catAura) and 1289136
    if not form then return end
    local actor = Deep.phaseActor(pull, unit, npc, guid, true)
    if not actor or not API.Hostile(unit) then return end
    -- 中途重载时已有的光环没有可靠起点。
    if pull.recovered and not current then
        if not pull.initialForm then pull.initialForm = form end
        if pull.initialForm == form then return end
    end
    Trace("castShape", form, 0, 12)
    Timeline:Phase(pull, "formAura", form, API.Now(), actor)
end

local function PhaseEvent(pull, event, raw)
    if pull ~= Context.pull or pull.dead then return end
    if event == "CHAT_MSG_MONSTER_YELL" then
        -- Never inspect or retain chat arguments.
        Timeline:Phase(pull, "yell", nil, API.Now())
        return
    end
    local unit = API.Public(raw)
    if not observedUnits[unit] then return end
    local boss = pull.boss.boss
    if event == "UNIT_TARGET" then
        if Context.capture and bossUnits[unit] and API.Hostile(unit) then
            local npc, guid = API.NPC(unit)
            if not npc or npc == pull.boss.npc then Context:SampleSignal("target", unit, API.TargetPresent(unit), guid) end
        end
        return
    end
    local npc, guid = API.NPC(unit)
    if event == "UNIT_TARGETABLE_CHANGED" then
        local actor = guid and npc == pull.boss.npc and guid
        if not actor and not guid and not npc and unit == "boss1" and API.Level(unit) == -1 then
            actor = unit
        end
        if not actor or API.ConfirmedDead(unit) then return end
        local attackable = API.Attackable(unit)
        if attackable == false then
            if Context.capture then Deep.change("away",unit) end
            ClearSample(pull)
            ClearCheck(pull)
            Timeline:Phase(pull, "away", nil, API.Now(), actor)
        elseif attackable then
            if Context.capture then Deep.change("back",unit) end
            Timeline:Phase(pull, "return", nil, API.Now(), actor)
        end
        return
    end
    if pull.wild and unit == "boss1" and (pull.wild.forms and pull.wild.forms.formDue
        or pull.wild.chain and pull.wild.chain.formDue) then
        Deep.beastBinding(pull)
    end
    if not API.HostileBoss(unit) then return end
    if pull.wild then return Deep.wildModel(pull, unit, npc, guid, API.Now()) end
    local actor = Deep.phaseActor(pull, unit, npc, guid)
    if not actor then return end
    local now = API.Now()
    if boss == 3347 then
        if npc and npc ~= 250084 or API.ConfirmedDead(unit) then return end
        if pull.phaseEvidence and pull.phaseEvidence.member and pull.phaseEvidence.member ~= actor then return end
        if pull.lastModel == actor and now - pull.lastModelAt < .5 then return end
        pull.lastModel, pull.lastModelAt = actor, now
        local bear = ReadAura(unit, bearAura)
        local form = bear and 1289137 or ReadAura(unit, catAura) and 1289136
        Timeline:Phase(pull, "model", form, now, actor)
    else
        if Context.capture and Context.SampleSignal then Context:SampleSignal("model", unit, nil, guid) end
        Timeline:Phase(pull, "model", nil, now, actor)
    end
end

local function OnAura(pull, event, rawUnit, update)
    if Context.pull ~= pull then return end
    local unit = API.Public(rawUnit)
    if pull.items.cue1331089 and not pull.dead and observedUnits[unit] and not pull.legacy81 and not bossUnits[unit]
        and Deep.summitAdded(update, 1331089, 270765) and Context:Observes(pull.items.cue1331089) then
        local npc, guid = API.NPC(unit)
        if npc == 270765 and API.Hostile(unit) and not API.ConfirmedDead(unit) and not API.IdleAdd(unit) then
            Deep.claw(pull, guid)
        end
    end
    if pull.cueRules and update and not pull.dead then Deep.cueAura(pull, unit, update) end
    if pull.wild and event and not pull.dead and (unit == "player" or peers[unit] or unit == "boss1") then
        Deep.wildAdded(pull, unit, update)
    end
    local list, actor
    if unit == "player" then
        if pull.dead then return end
        if pull.playerSamples then ObservePlayer(pull, not event) end
        if pull.fungusIDs then
            local view = HUD.RaidView
            local obs = pull.sharedAuraID and view and view.PlayerAuraSource and view:PlayerAuraSource(Context.snapshot, pull.sharedAuraID)
            if not obs or not event then Context:ObservePlayerAura(pull, obs) end
        end
        list = pull.playerAuras
    elseif pull.boss.boss == 3347 and bossUnits[unit] and not pull.dead and pull.phaseSpells then
        FormGain(pull, unit)
    elseif peers[unit] and pull.deep and pull.deep.spiders and pull.deep.collect and Context.capture and not pull.dead then
        -- Diagnostic transitions only. A peer's poison must never trigger a personal warning.
        local d, now = pull.deep, API.Now()
        if now >= (d.lastPeer[unit] or 0) and API.IsPeer(unit) then
            d.lastPeer[unit] = now + .35
            local _, _, _, _, _, reason = ReadAura(unit, pull.playerSamples[1])
            if reason then Deep.aura(pull, unit, 1292328, -1) end
        end
    elseif peers[unit] and pull.deep and pull.deep.collect and Context.capture and pull.items.wounds and not pull.dead
        and not (pull.swapObserver and pull.swapObserver.enabled) then
        -- An enabled swap already samples the same unit in CheckTank.
        local tanks = Context.snapshot.otherTanks
        if tanks and #tanks == 1 and unit == tanks[1] and API.IsOtherTank(unit) then
            local _, _, _, _, _, reason = ReadAura(unit, pull.items.wounds.ids)
            if reason then Deep.aura(pull, unit, 1303673, -1) end
        end
    elseif #pull.peerAuras > 0 and peers[unit] and not pull.dead then
        CheckPeers(pull, unit, nil, update)
    elseif (#pull.bossAuras > 0 or #pull.auraAnchors > 0) and (bossUnits[unit] or
        unit == "target" or unit == "focus" or unit == "softenemy") then
        local npc, guid = API.NPC(unit)
        local exact = npc and npc == pull.boss.npc
        local allowed = exact
        if not npc then
            if pull.items.crystal or pull.items.wake then
                -- 晶化和苏醒只认本体。允许等级保密，公开的错误等级和其他成员仍拒绝。
                local level = not guid and API.Level(unit)
                allowed = not guid and (not level or level == -1) and
                    (unit == "boss1" and (pull.items.wake ~= nil or API.Hostile(unit))
                    or not bossUnits[unit] and API.Hostile(unit) and API.SameBoss(unit))
            else
                allowed = unit == "boss1" or pull.boss.name and API.Name(unit) == pull.boss.name
            end
        end
        if not bossUnits[unit] and (npc or not (pull.items.crystal or pull.items.wake)) and not API.Hostile(unit) then allowed = false end
        actor = allowed and (exact and guid or unit == "boss1" and unit) or nil
        if #pull.auraAnchors > 0 then CheckAnchors(pull, unit, actor, guid) end
        if allowed and (pull.items.crystal or pull.items.wake) then
            actor = actor or "boss1"
            for _, observer in ipairs(pull.bossAuras) do
                CheckAura(pull, observer, unit, actor, not pull.dead and API.Public(update))
            end
            return
        end
        if allowed then list = pull.bossAuras end
    end
    if list then
        for _, observer in ipairs(list) do CheckAura(pull, observer, unit, actor) end
    end
end

local function OnHealth(pull, _, rawUnit)
    if Context.pull ~= pull or pull.dead then return end
    local unit = API.Public(rawUnit)
    if unit ~= "boss1" and unit ~= "boss2" then return end
    if pull.deep and API.ConfirmedDead(unit) then Deep.spiderDeath(pull, unit) end
end

local function Includes(ids, value)
    if ids and value then
        for i = 1, #ids do if ids[i] == value then return true end end
    end
end

local function OnAdd(pull, event, rawUnit)
    if Context.pull ~= pull or pull.dead then return end
    if event == "PLAYER_TARGET_CHANGED" and pull.items.souls then HyjalUnitChanged(pull, event) end
    if event == "PLAYER_TARGET_CHANGED" and pull.items.fireball then Deep.forgetFireAlias(pull, event) end
    if event == "PLAYER_TARGET_CHANGED" and pull.deep and pull.deep.groundUnit == "target" then pull.deep.groundUnit = nil end
    local unit = event == "PLAYER_TARGET_CHANGED" and "target" or API.Public(rawUnit)
    if event == "PLAYER_TARGET_CHANGED" and not pull.items.souls and pull.namedUnit == "target" then Deep.lostTarget(pull) end
    if event == "PLAYER_TARGET_CHANGED" and pull.iconItem then Deep.dropIcon("target") end
    if event == "PLAYER_TARGET_CHANGED" and pull.checkUnit == "target" then ClearCheck(pull) end
    if Context.capture and event == "NAME_PLATE_UNIT_ADDED" then Deep.change(event,unit) end
    if pull.deep and unit == "target" and pull.deep.open.target then Deep.retire(pull, pull.deep.open.target) end
    if not observedUnits[unit] or not API.Hostile(unit) then return end
    local item = pull.add
    local npc, guid = API.NPC(unit)
    if pull.items.cue1331089 and npc == 270765 and not API.IdleAdd(unit) and not API.ConfirmedDead(unit) then
        Deep.claw(pull, guid)
    end
    if pull.items.fireball or event == "NAME_PLATE_UNIT_ADDED" and pull.targetItems then
        Deep.resumeLabel(pull, unit, npc, guid, true)
    end
    if pull.boss.boss == 3348 then
        if npc ~= pull.boss.npc and Context.capture and Context.SampleSignal then
            Context:SampleSignal("plate", unit, npc, guid)
        end
        return
    end
    if not item then
        if not pull.items.mist then return end
        -- The enemy becomes visible near the end of Beseech. Re-selecting
        -- a surviving add cannot validate another cast.
        if event == "NAME_PLATE_UNIT_ADDED" and npc == 257495 and guid and not pull.seenAdds[guid] then
            Deep.remember(pull, guid)
            if API.ConfirmedDead(unit) then return end
            local now = API.Now()
            pull.horrorAt = now
            if not MistWave(pull, now) and Timeline:Calibrate(pull, 1315307, nil, now, "newHorror") then
                Trace("castShape", 1315307, 0, 11)
                pull.horrorAt = nil
            end
        elseif event == "NAME_PLATE_UNIT_ADDED" and pull.items.mist and not guid and not npc then
            local now, s = API.Now(), pull.sample
            local anchor = s and s.id == 1315307 and s.at + s.span or pull.mistCast
            if not anchor or math.abs(now - anchor) > 1.25 then return end
            local level = API.Level(unit)
            if (not level or level > 0) and not API.ConfirmedDead(unit) then
                pull.horrorAt = now
                MistWave(pull, now)
            end
        end
        return
    end
    if item.key == "guard" and pull.deep and event == "PLAYER_TARGET_CHANGED" then
        -- Selecting a surviving guard says nothing about its spawn time.
        return Deep.guard(pull, unit, npc, guid)
    end
    if not (Includes(item.npcIDs, npc) or not npc and Includes(item.npcNames, API.Name(unit))) then
        if not npc and item.key == "guard" and pull.deep and event == "NAME_PLATE_UNIT_ADDED" then
            Deep.guard(pull, unit, npc, guid)
        end
        return
    end
    if guid and pull.seenAdds[guid] then return end
    if pull.deep and pull.deep.flying == false or API.ConfirmedDead(unit) then return end
    if pull.deep then Deep.proof(pull, 267197, 6, npc) end
    if guid then
        -- Only retain the most recent 64 distinct spawns in this pull.
        Deep.remember(pull, guid)
    end
    local now = API.Now()
    local previous = pull.signals[item.key]
    if item.key == "souls" and previous and not guid and event == "PLAYER_TARGET_CHANGED"
        and not (pull.tetherAt and not pull.tetherEstimated and pull.tetherAt > previous and now - pull.tetherAt <= 25) then
        -- 预估束缚只能排静音倒数。新引导、实际新身份和姓名板仍可确认下一波。
        return
    end
    if item.key == "souls" and pull.tetherAt and now - pull.tetherAt <= 25 then
        if previous and previous >= pull.tetherAt then return end
        if pull.soulDue then
            YUI.Monitor:CancelTask(pull, "raid.souls")
            pull.soulDue = nil
        end
        Timeline:Souls(pull, "spawn")
        Trace("castShape", item.id, now - pull.tetherAt, 8)
    end
    if previous and (item.key == "souls" or not guid) and now - previous < 5 then return end
    Signal(pull, item, "derived", item.duration, now)
    if Context.capture and Context.Witness then
        local target = item.id or item.key == "guard" and 267197
        if npc then Context:Witness("npc", target) else Context:Witness("unitName", target) end
    end
end

local function OnMessage(pull, event, raw, sender)
    if Context.pull ~= pull or pull.boss.boss ~= 1084 then return end
    local text, breath = API.Public(raw), pull.items.breath
    local readable = type(text) == "string" and text ~= ""
    local actor = API.Public(sender)
    Trace("onyMsg", messages[event], readable and 1 or 0, type(actor) == "string" and actor ~= "" and 1 or 0)
    if not breath or pull.dead then return end
    local boss = pull.boss.name
    if not boss or boss == "" then return end
    if actor and actor ~= "" and actor ~= boss then return end
    if not readable then
        if event == "CHAT_MSG_MONSTER_EMOTE" and _G.issecretvalue and _G.issecretvalue(raw) then
            Deep.emote(pull, true)
        end
        return
    end
    if pull.deep.flying == false then return end
    local named = actor == boss or text:sub(1, #boss) == boss
    local system = event == "CHAT_MSG_SYSTEM"
    local link = text:find("|Hspell:", 1, true)
    if link then
        -- Match identity and both delimiters in the same hyperlink. Generic
        -- system traffic additionally needs an independently named actor.
        local id, fields = text:match("^|Hspell:(%d+)([^|]*)|h[^|]+|h", link)
        if id ~= tostring(breath.id) or fields ~= "" and fields:sub(1, 1) ~= ":" then return end
        if system and not named then return end
    else
        local action = text:sub(1, #boss) == boss and text:sub(#boss + 1) or text
        action = action:gsub("^%%s%s*", ""):gsub("^%s+", ""):gsub("[%.!]+$", ""):gsub("！$", ""):gsub("。$", "")
        action = action:gsub("……$", ""):gsub("…$", "")
        if action ~= "深深地吸了一口气" and action ~= "深深地吸了一口氣"
            and action:lower() ~= "takes in a deep breath"
            and (system or not named or action == "" or action ~= breath.name) then return end
        if not named and system then return end
    end
    Trace("onyMatch", breath.id, messages[event], link and 1 or 0)
    Deep.emote(pull, false)
end

function Context:ClearHyjalCasts(pull)
    CancelWakeVoice(pull)
    pull.shotActor, pull.shotBlessingAt = nil, nil
    local phase = pull.phaseEvidence
    if phase and phase.away then phase.interruptedAway = phase.leftAt end
    pull.dreamSource, pull.breathSource = nil, nil
    if pull.dreamOpener then pull.dreamOpener, pull.dreamPairAt = nil, nil end
    if pull.moonWrath then
        if pull.moonDue then YUI.Monitor:CancelTask(pull, "raid.moon-wrath") end
        pull.moonWrath, pull.moonShown, pull.moonDue = {}, nil, nil
    end
    if pull.namedItem then Deep.clearTarget(pull) end
    if pull.wild then
        local s = pull.wild
        if s.plateAt then YUI.Monitor:CancelTask(pull, "raid.spirit") end
        s.plateAt, s.plateUnit, s.plateActor = nil, nil, nil
        s.yell, s.priorYell, s.knownAt, s.anonAt, s.anonUnit = nil, nil, nil, nil, nil
        s.anonPhase, s.anonSlot, s.anonPair = nil, nil, nil
        if s.sequence then Deep.clearChain(pull) end
        if pull.wild.forms then Timeline:BeastCancel(pull, API.Now()) end
        if s.chain and s.chain.formDue then Timeline:BeastCancel(pull, API.Now(), nil, nil, s.chain) end
        Deep.cancelWild(pull, API.Now())
    end
    pull.tideAt, pull.tideActor, pull.tidePace, pull.tideSeen, pull.tideUnit = nil, nil, nil, nil, nil
    if pull.sample then ClearSample(pull) end
    if pull.checkUnit then ClearCheck(pull) end
    if pull.hyjalBars then
        for unit in pairs(pull.hyjalBars) do Deep.retireHyjal(pull, unit) end
        pull.throwSeed = nil
        pull.throwActor, pull.throwCompleted = nil, nil
    end
end

function Context:AttachMechanics(pull, on)
    pull.units, pull.latest, pull.casts, pull.signals = {}, {}, {}, {}
    pull.risk = pull.items[riskKeys[pull.boss.boss]]
    pull.castNames = {}
    local boss = pull.boss.boss
    Deep.attach(pull, on)
    Deep.attachCues(pull)
    if boss == 3488 then
        pull.gainSpells, pull.gains = { [1295704]=true, [1295767]=true }, {}
    elseif boss == 3490 then
        pull.gainSpells, pull.gains = { [1293002]=true }, {}
        if not pull.playerSamples then pull.playerSamples, pull.personalReads = gainOnly[boss], {} end
    end
    if pull.boss.map == 2981 and not pull.boss.practice then
        if boss == 3342 then pull.moonWrath = {} end
        if boss == 3338 or boss == 3339 or boss == 3340 or boss == 3341 or boss == 3342 or boss == 3343 or boss == 3345 or boss == 3346 or boss == 3347
            or (boss == 3348 or boss == 3349) and Timeline.pull == pull then
            if boss ~= 3346 then on(pull, "PLAYER_TARGET_CHANGED", HyjalUnitChanged) end
            on(pull, "PLAYER_SOFT_ENEMY_CHANGED", HyjalUnitChanged)
            on(pull, "PLAYER_FOCUS_CHANGED", HyjalUnitChanged)
            on(pull, "NAME_PLATE_UNIT_REMOVED", HyjalUnitChanged)
        end
        pull.castSurvey = self.capture and self.SampleCast and castSurveys[boss]
        pull.playerSamples = self.capture and self.SampleAura and playerSamples[boss] or gainOnly[boss]
        if pull.playerSamples then pull.personalReads = {} end
        if Timeline.pull == pull and Timeline.Phase then
            pull.phaseSpells, pull.gainSpells = phaseSpells[boss], gainSpells[boss]
            if pull.gainSpells then pull.gains = {} end
            if boss == 3345 then on(pull, "UNIT_TARGETABLE_CHANGED", PhaseEvent)
            elseif boss == 3342 then on(pull, "CHAT_MSG_MONSTER_YELL", PhaseEvent)
            elseif boss == 3347 or boss == 3348 then on(pull, "UNIT_MODEL_CHANGED", PhaseEvent)
            elseif boss == 3349 then
                pull.wild = {}
                local fixate = Timeline.byID and Timeline.byID[1327369]
                if fixate and fixate[1] and fixate[1].spec.spiritLead and not pull.recovered then
                    pull.wild.platePeriod = fixate[1].observedPeriod
                    pull.wild.plates, pull.wild.plateCount = {}, 0
                    on(pull, "CHAT_MSG_MONSTER_YELL", Deep.spiritYell)
                    on(pull, "NAME_PLATE_UNIT_ADDED", Deep.spiritPlate)
                end
                local forms = Timeline.linked and Timeline.linked.forms
                if forms and forms.spec.formCast and forms.spec.formCast > 0 then
                    pull.wild.forms = forms
                    local chain = Timeline.byID and Timeline.byID[1269904]
                    if chain and chain[1] and chain[1].spec.blockCast and not pull.recovered then
                        pull.wild.chain = chain[1]
                        Index(pull, chain[1].spec.blockCast)
                    end
                    on(pull, "INSTANCE_ENCOUNTER_ENGAGE_UNIT", Deep.beastBinding)
                    on(pull, "UNIT_FLAGS", Deep.beastBinding, {moduleId=HUD.PRODUCT_ID, traceName="YHUD.Raid", unit="boss1"})
                end
                Index(pull, 1269150)
                for id in pairs(Deep.beast) do Index(pull, id) end
                on(pull, "UNIT_MODEL_CHANGED", PhaseEvent, {moduleId=HUD.PRODUCT_ID, traceName="YHUD.Raid", unit="boss1"})
            end
        end
        if self.capture and self.SampleSignal then
            if boss == 3338 or boss == 3342 then on(pull, "UNIT_TARGET", PhaseEvent) end
            if boss == 3348 then on(pull, "NAME_PLATE_UNIT_ADDED", OnAdd) end
        end
    end
    local fungus = pull.items.mycosis
    if fungus and VisualKind(fungus) == "aura" then pull.fungusIDs = fungus.ids or { fungus.id } end
    pull.playerAuras, pull.bossAuras, pull.peerAuras, pull.auraAnchors = {}, {}, {}, {}
    for _, item in ipairs(pull.boss.items) do
        local source = item.source
        if item.targetIcon and (pull.deep or item.targetDebuffs) then
            pull.iconItem = item
        end
        if item.castTarget and not item.personal and item.id ~= 1308207 then
            pull.targetItems = pull.targetItems or {}
            if item.targetSpans then
                for id in pairs(item.targetSpans) do
                    pull.targetItems[id] = item
                    Index(pull, id)
                end
            else
                pull.targetItems[item.id] = item
                Index(pull, item.id)
            end
        end
        if not item.raidCue and (source == "cast" or item.castIDs and source ~= "unavailable") then
            local ids = item.castIDs or item.ids or { item.id }
            for _, id in ipairs(ids) do
                local target = item
                if source == "aura" or source == "timeline" or source == "timer" then target = nil end
                Index(pull, id, target)
            end
        end
        if source == "bossAura" or source == "aura" and VisualKind(item) ~= "aura" then
            local group = source == "aura" and pull.playerAuras or pull.bossAuras
            if source == "aura" and pull.personalReads then pull.personalReads[item.id] = true end
            group[#group + 1] = { item = item, ids = item.ids or { item.id }, personal = source == "aura" }
        elseif source == "otherTank" or item.peerAuraIDs and not item.raidCue then
            local obs = { item = item, seen = {} }
            pull.peerAuras[#pull.peerAuras + 1] = obs
            if source == "otherTank" then
                obs.slots = { { tankSlot = 1, key = item.uid }, { tankSlot = 2, key = item.uid .. ":2" } }
                pull.swapObserver = obs
            elseif item.key == "rescue" then
                pull.rescueObserver, obs.actors = obs, {}
                if item.boss == 3348 and self.capture then obs.nextStudy = {} end
            end
        elseif source == "derived" then
            if item.edge == "addPresent" then pull.add, pull.seenAdds, pull.addOrder = item, {}, {} end
        end
    end
    if boss ~= 3491 and (pull.iconItem or pull.targetItems) then
        on(pull, "UNIT_TARGET", Deep.iconTurn, Deep.turnOptions)
    end
    if pull.items.souls then Index(pull, pull.items.souls.id) end
    if pull.phaseSpells then
        for id in pairs(pull.phaseSpells) do if not pull.casts[id] then Index(pull, id) end end
    end
    if pull.items.putrefaction then
        Index(pull, 1258974, pull.items.putrefaction)
    end
    if pull.boss.boss == 1084 then
        Index(pull, 1297517, pull.items.breath)
        -- Internal phase / timing observations have no alert or sound rows.
        Index(pull, 18435)
        Index(pull, 22686)
        Index(pull, 18431)
        for name in pairs(messages) do on(pull, name, OnMessage) end
    end
    if Timeline.pull == pull then
        for id in pairs(Timeline.byID) do Index(pull, id) end
        for id, records in pairs(Timeline.byAnchor) do
            for _, record in ipairs(records) do
                if record.spec.anchorEdge == "auraRemoved" then
                    pull.auraAnchors[#pull.auraAnchors + 1] = { ids = { id }, seen = {} }
                else
                    Index(pull, id)
                end
            end
        end
        for id in pairs(Timeline.byCancel) do Index(pull, id) end
    end
    if next(pull.casts) or pull.cueRules then
        -- Ambiguous names cannot select a mechanic. Do not cache event data.
        for id in pairs(pull.casts) do
            local name = API.SpellName(id)
            if pull.risk and id == pull.risk.id then pull.riskName = name end
            if name then
                if pull.castNames[name] == nil then pull.castNames[name] = id else pull.castNames[name] = false end
            end
        end
        for _, name in ipairs(castEvents) do on(pull, name, OnCast) end
    end
    if pull.boss.practice and pull.boss.practiceBuffs then
        on(pull, "UNIT_AURA", PracticeAura)
        on(pull, "PLAYER_TARGET_CHANGED", PracticeAura)
        on(pull, "INSTANCE_ENCOUNTER_ENGAGE_UNIT", PracticeAura)
        on(pull, "NAME_PLATE_UNIT_ADDED", PracticeAura)
    end
    local sharedIDs = pull.fungusIDs
    if boss == 3344 or boss == 3488 then pull.fieldAuraName = API.SpellName(boss == 3344 and 1258971 or 1296695) end
    pull.sharedAuraID = sharedIDs and #sharedIDs == 1 and sharedIDs[1] or nil
    if sharedIDs or pull.playerSamples or #pull.bossAuras > 0 or #pull.playerAuras > 0 or #pull.peerAuras > 0 or #pull.auraAnchors > 0
        or boss == 3347 and pull.phaseSpells or boss == 3485 or boss == 3344 or boss == 3345 or boss == 3488 or boss == 3490 then
        on(pull, "UNIT_AURA", OnAura)
        pull.attaching = true
        OnAura(pull, nil, "player")
        pull.attaching = nil
        if pull.swapObserver then self:RefreshTank(pull) end
        if #pull.bossAuras > 0 or #pull.auraAnchors > 0 then OnAura(pull, nil, "boss1") end
    end
    if boss == 3489 then on(pull, "UNIT_HEALTH", OnHealth) end
    if pull.items.mist or pull.items.cue1331089 then
        pull.seenAdds, pull.addOrder = {}, {}
        on(pull, "NAME_PLATE_UNIT_ADDED", OnAdd)
    end
    if pull.add then
        on(pull, "NAME_PLATE_UNIT_ADDED", OnAdd)
        on(pull, "PLAYER_TARGET_CHANGED", OnAdd)
    elseif boss == 3490 or pull.targetItems and boss ~= 3486 and boss ~= 3491 and not pull.items.cue1331089 then
        -- 已有小怪、图腾和寒嚎的姓名板入口各自处理，不覆盖原事件。
        on(pull, "NAME_PLATE_UNIT_ADDED", Deep.plateLabel)
    end
    pull.peerSpec = Deep.peerSpecs[boss]
    if pull.peerSpec then self:RefreshPeerTargets(pull) end
    if pull.deep then Deep.initial(pull) end
    if pull.cueRules and HUD.RaidField.Attach then HUD.RaidField.Attach(pull, on) end
end
